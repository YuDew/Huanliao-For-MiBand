#!/usr/bin/env python3
"""P2b server-gate experiment in Unicorn ONLY (3.1.33). Simulation only.

Replays the GATT-server call sequence against the real firmware bodies and
records, for each call, the return code and the state that changed:

  Track A (direct SAL):  enable -> short-fn (0x0c4cacf4) -> builder (0x0c4caf3c)
                         with a BandChat service table.
  Track B (IPC path):    IPC 128 register worker -> IPC 132 start worker
                         -> IPC 67 advertising-start wrapper.
  Track C (variants):    element-table variants through the builder, to
                         converge on the layout the builder accepts.

Modelled (same level as tests/firmware-3.1.33.py): mm_malloc, free,
pthread lock/unlock (single-threaded simulation, no contention), the
bluetoothd message queue get/post (records the post, returns success),
and dispatch (records the IPC, writes a modelled reply word).
Everything else -- list code, memcpy/memcmp, enable/short-fn/builder,
the IPC workers and the IPC 67 wrapper -- runs as real firmware code.

BandChat service UUID (from ~/workspace/mi-band-10-chat/PROTOCOL.md):
  a1b2c3d4-e5f6-47ab-8c9d-e0f1a2b3c4d5
  TX char ...c4d6, RX char ...c4d7 (128-bit UUIDs, stored little-endian,
  i.e. fully reversed, matching how the stack stores the base UUID).
"""
import importlib.util
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
_spec = importlib.util.spec_from_file_location(
    'firmware_3_1_33', Path(__file__).resolve().parent / 'firmware-3.1.33.py')
_fw = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_fw)
Machine, AP, PROFILE = _fw.Machine, _fw.AP, _fw.PROFILE
from unicorn import UC_HOOK_CODE, UcError
from unicorn.arm_const import *

ROOT = Path(__file__).resolve().parents[1]

# --- addresses (3.1.33, Thumb bit set where callable) -----------------------
ENABLE = 0x0c4caa14
SHORT_FN = 0x0c4cacf4          # SAL "add_elements" slot 0 (registers instance)
BUILDER = 0x0c4caf3c           # SAL builder (validates + builds attribute tables)
REG_WORKER = 0x0c4c788c        # bttool register worker -> IPC 128
START_WORKER = 0x0c4c79d8      # bttool start worker -> IPC 132
IPC67 = 0x0c4c7d84             # adv-start wrapper -> IPC 67
DISPATCHER = 0x0c4c8db4        # bt_socket_client_msg_process (events 277/278)
GATTS_PROCESS = 0x0c4ca660     # SAL gatts_process_message (submsgs 3/4)
QUEUE_GET = 0x0c3a211c         # modelled: queue object for send_response
DBG_LEVEL = 0x0c4d07d0         # modelled: debug level (logging off)
GET_ATTR = 0x0c4c68a4          # SAL get-attribute-value (read static store)
SET_ATTR = 0x0c4c6828          # SAL set-attribute-value (write static store)
MM_MALLOC = 0x0c121ba4
FREE = 0x0c11eee8
ERRNO_PTR = 0x0c112e00
LOCK = 0x0c1193a2
UNLOCK = 0x0c0e9630
MSG_GET = 0x0c3a2144
MSG_POST = 0x0c3a21e0
DISPATCH = 0x0c4c6fe0
CTX = 0x200c35f0               # global GATT-server context
SVC_UUID = bytes.fromhex('d5c4b3a2f1e09d8cab47f6e5d4c3b2a1')  # a1b2...c4d5 LE
TX_UUID = bytes.fromhex('d6c4b3a2f1e09d8cab47f6e5d4c3b2a1')   # ...c4d6 LE
RX_UUID = bytes.fromhex('d7c4b3a2f1e09d8cab47f6e5d4c3b2a1')   # ...c4d7 LE
# 16-bit UUID 0x2902 as a 128-bit UUID, little-endian (the order the stack
# stores UUIDs in, cf. the base-UUID constant table at 0x2c74cc98).
# Its first two bytes are the value 0x2902: the type-2 copier copies
# [elem+0x08] (u16) into the built entry, and the builder's validation
# reads it there as the descriptor's UUID16.
CCCD_UUID = bytes.fromhex('0229000000001000800000805f9b34fb')
BASE_UUID_PREFIX = bytes.fromhex('fb349b5f800000800010000000')


def element(handle_off, copier_type, uuid, attr_type, props=0,
            field_20=0, val_flag=0, val_len=0, val_ptr=0,
            read_fn=0, write_fn=0):
    """One 56-byte source element (see P2B-UNICORN.md for the layout).

    Corrected layout (see P2B-WRITE-PATH.md): +0x28 is the READ-HANDLER
    function pointer and +0x2c the WRITE-HANDLER function pointer -- NOT a
    length. The length lives only at +0x30 (with the data pointer at +0x34).
    Putting a length at +0x2c would make the dispatcher (event 278) call
    that length as code.

    +0x00 u16 handle offset | +0x04 u8 copier type (0x10/2/4)
    +0x08 16-byte UUID      | +0x14 u16 uuid16 (CCCD: 0x2902)
    +0x18 u8 attribute type (0/1 service, 3 characteristic, 4 descriptor)
    +0x1c u16 properties   | +0x20 u16 (same, belt & braces)
    +0x24 u8 value flag (0 = static value, != 0 = handler-backed)
    +0x28 u32 read-handler fn ptr | +0x2c u32 write-handler fn ptr
    +0x30 u32 value length | +0x34 u32 value pointer
    """
    assert len(uuid) == 16
    e = bytearray(56)
    struct.pack_into('<H', e, 0x00, handle_off)
    e[0x04] = copier_type
    e[0x08:0x18] = uuid
    # NB: +0x14 is UUID bytes 12..13, not a separate field. Do NOT overwrite
    # it: for a 16-bit UUID the validation reads the descriptor's UUID16 from
    # the built entry, which the type-2 copier fills from [elem+0x08].
    e[0x18] = attr_type
    struct.pack_into('<H', e, 0x1c, props)
    struct.pack_into('<H', e, 0x20, field_20 if field_20 else props)
    e[0x24] = val_flag
    struct.pack_into('<I', e, 0x28, read_fn)
    struct.pack_into('<I', e, 0x2c, write_fn)
    struct.pack_into('<I', e, 0x30, val_len)
    struct.pack_into('<I', e, 0x34, val_ptr)
    return bytes(e)


def bandchat_elements(variant='base'):
    """3-element BandChat service: service, TX char (write+notify), CCCD."""
    svc_type = 1 if variant == 'svc1' else 0
    props = 0x10 if variant == 'notify-only' else 0x18  # write|notify
    els = [
        element(0, 0x10, SVC_UUID, svc_type),
        element(1, 0x10, TX_UUID, 3, props=props),
        element(2, 2, CCCD_UUID, 4),
    ]
    return b''.join(els)


def bandchat_elements_rx_handler(handler_addr):
    """5-element BandChat service for the write-receive tests: TX+CCCD+RX
    +CCCD. Both characteristics are handler-backed (flag +0x24 = 1): the
    TX read handler is at +0x28, the RX write handler at +0x2c. The same
    stub is used for both; the offset (r2) tells them apart."""
    return b''.join([
        element(0, 0x10, SVC_UUID, 0),
        element(1, 0x10, TX_UUID, 3, props=0x18,
                val_flag=1, read_fn=handler_addr),
        element(2, 2, CCCD_UUID, 4),
        element(3, 0x10, RX_UUID, 3, props=0x18,
                val_flag=1, write_fn=handler_addr),
        element(4, 2, CCCD_UUID, 4),
    ])


def bandchat_elements_rx_static(val_len, val_ptr):
    """5-element BandChat service with a static-value RX (flag +0x24 = 0):
    the builder mallocs a val_len-byte value buffer and copies val_ptr's
    data into it; a central's write is then memcpy'd into that buffer by
    gatts submsg 4 (Track A only)."""
    return b''.join([
        element(0, 0x10, SVC_UUID, 0),
        element(1, 0x10, TX_UUID, 3, props=0x18),
        element(2, 2, CCCD_UUID, 4),
        element(3, 0x10, RX_UUID, 3, props=0x18,
                val_len=val_len, val_ptr=val_ptr),
        element(4, 2, CCCD_UUID, 4),
    ])


def adv_data():
    """Legacy advertising packet: flags + complete 128-bit UUID list + name."""
    out = bytearray()
    out += bytes([0x02, 0x01, 0x06])                 # flags: LE general
    out += bytes([0x11, 0x07]) + SVC_UUID            # complete 128-bit UUIDs
    name = b'BandChat'
    out += bytes([len(name) + 1, 0x09]) + name       # complete local name
    return bytes(out)


class ServerMachine(Machine):
    def __init__(self, base=0x3c800000):
        super().__init__()
        self.uc.hook_del(self.write_hook)
        self.instruction_budget = 400000
        self.put(int(PROFILE['umem_slot'], 16), int(PROFILE['umem_descriptor'], 16))
        self.heap = base
        self.rpc = []        # (ipc, 612-byte message) seen by dispatch
        self.posts = []      # (queue, handler, 12-byte payload) seen by msg_post
        self.freed = []
        self.callbacks = []  # (event, status) recorded by the enable callback
        # enable callback stub at 0x3c700000: records (r0, r1) then bx lr.
        stub = struct.pack(
            '<5H', 0x4a02, 0x6010, 0x3204, 0x6011, 0x4770) + b'\xbf\x00' \
            + struct.pack('<I', 0x3c700100)
        self.uc.mem_write(0x3c700000, stub)
        self.cb_addr = 0x3c700001
        self.cb_record = 0x3c700100
        # write/read handler stub at 0x3c700400: records
        # (r0, r1, r2, r3, [sp+8], [sp+12]) at 0x3c700200 then bx lr,
        # preserving the callee-saved r4/r5. The two stack words are the
        # handler's 5th/6th arguments (the dispatcher and gatts both pass
        # extra arguments on the stack). Encodings verified with capstone.
        stub = struct.pack(
            '<12H', 0xb430, 0x4c05, 0x6020, 0x6061, 0x60a2, 0x60e3,
            0x9d02, 0x6125, 0x9d03, 0x6165, 0xbc30, 0x4770) \
            + struct.pack('<I', 0x3c700200)
        self.uc.mem_write(0x3c700400, stub)
        self.handler_stub = 0x3c700401
        self.handler_record = 0x3c700200
        self.uc.hook_add(UC_HOOK_CODE, self.server_hook)

    def ret(self, value=0):
        self.uc.reg_write(UC_ARM_REG_R0, value & 0xffffffff)
        self.uc.reg_write(UC_ARM_REG_PC, self.uc.reg_read(UC_ARM_REG_LR))

    def server_hook(self, uc, a, size, data):
        r = [uc.reg_read(x) for x in
             (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)]
        if a == MM_MALLOC:
            assert r[0] == int(PROFILE['umem_descriptor'], 16), hex(r[0])
            p = self.heap
            n = (r[1] + 7) & ~7
            self.heap += n
            uc.mem_write(p, b''.join(
                struct.pack('<I', (p + i) ^ 0xa5a5a5a5) for i in range(0, n, 4)))
            self.ret(p)
        elif a == ERRNO_PTR:
            self.ret(0x20003000)
        elif a == FREE:
            self.freed.append(r[0])
            self.ret()
        elif a == LOCK or a == UNLOCK:
            self.ret(0)  # single-threaded: no contention
        elif a == MSG_GET:
            self.ret(0)  # bluetoothd message queue exists
        elif a == QUEUE_GET:
            # send_response's queue lookup (0x0c3a211c) really allocates a
            # 20-byte queue struct and registers it with bluetoothd; here
            # it returns a fixed queue handle, so send_response's envelope
            # build and its msg_post call still run as real firmware code.
            self.ret(0x3c610000)
        elif a == DBG_LEVEL:
            self.ret(0)  # debug logging off: gatts NULL-callback paths skip
        elif a == MSG_POST:
            self.posts.append((r[0], r[1], bytes(uc.mem_read(r[2], 12))))
            self.ret(0)
        elif a == DISPATCH:
            message = bytes(uc.mem_read(r[1], 612))
            self.rpc.append((r[2], message))
            self.put(r[1] + 4, 0)  # reply status word: success
            if r[2] == 128:
                self.put(r[1] + 8, 0x12345678)  # IPC 128 reply word (handle)
            if r[2] == 67:
                # bluetoothd writes the advertising handle at msg+4; the
                # wrapper treats 0 as failure and returns the struct pointer
                # otherwise. The real handle value is unknown; any non-zero
                # value exercises the same wrapper path.
                self.put(r[1] + 4, 0x12345678)
            self.ret(0)

    def call_stack(self, pc, args, stack_args=()):
        """Machine.call plus stack arguments (for the IPC 67 wrapper)."""
        for i, v in enumerate(stack_args):
            self.put(0x2001f000 + 4 * i, v)
        return self.call(pc, *args)

    def word(self, a):
        return struct.unpack('<I', self.uc.mem_read(a, 4))[0]

    def ctx_enabled(self):
        return self.uc.mem_read(CTX, 1)[0]

    def callback_args(self):
        return (self.word(self.cb_record), self.word(self.cb_record + 4))

    def handler_args(self):
        """(r0, r1, r2, r3, stack[0], stack[4]) recorded by the handler stub."""
        return tuple(self.word(self.handler_record + 4 * i) for i in range(6))

    def clear_handler_args(self):
        self.uc.mem_write(self.handler_record, bytes(24))


class TestP2B(unittest.TestCase):
    SCRATCH = 0x3c610000

    def build_service(self, m, elements):
        """Write elements + service struct {count, ptr} at scratch."""
        els = self.SCRATCH
        m.uc.mem_write(els, elements)
        svc = self.SCRATCH + 0x1000
        m.put(svc, len(elements) // 56)
        m.put(svc + 4, els)
        return svc, els

    def run_builder(self, elements, shared_array=False):
        """Fresh machine: enable -> short-fn -> builder. Returns a report.

        The short-fn overwrites elements[0] with the record pointer, so by
        default the builder gets a struct pointing at a *separate identical
        copy* of the array. With shared_array=True the builder gets the same
        (clobbered) array, to document the clobbering effect.
        """
        m = ServerMachine()
        rc_e = m.call(ENABLE, m.cb_addr)
        els_a = self.SCRATCH
        m.uc.mem_write(els_a, elements)
        n = len(elements) // 56
        rc_s = m.call(SHORT_FN, 0x3c600000, els_a, n)
        record = m.word(els_a) if rc_s == 0 else 0
        if shared_array:
            svc = self.SCRATCH + 0x1000
            m.put(svc, n)
            m.put(svc + 4, els_a)
        else:
            els_b = self.SCRATCH + 0x800
            m.uc.mem_write(els_b, elements)
            svc = self.SCRATCH + 0x1000
            m.put(svc, n)
            m.put(svc + 4, els_b)
        rc_b = m.call(BUILDER, record, svc) if rc_s == 0 else -1
        info = {'enable': rc_e, 'short': rc_s, 'builder': rc_b,
                'record': record, 'posts': len(m.posts)}
        if record:
            info['handle_base'] = m.word(record + 4)
        if m.posts:
            q, h, payload = m.posts[0]
            info['post_handler'] = h
            t20 = struct.unpack('<I', payload[0:4])[0] - 8
            cnt = struct.unpack('<H', payload[8:10])[0]
            info['t20'] = t20
            info['t20_count'] = cnt
            raw20 = bytes(m.uc.mem_read(t20, 8 + cnt * 0x20))
            info['t20_entries'] = [
                raw20[8 + i * 0x20: 8 + (i + 1) * 0x20] for i in range(cnt)]
            head = m.word(record + 0x2c)
            node = m.word(head)
            built = m.word(node + 8) if node else 0
            info['built'] = built
            if built:
                raw34 = bytes(m.uc.mem_read(built, 8 + cnt * 0x34))
                info['built_entries'] = [
                    raw34[8 + i * 0x34: 8 + (i + 1) * 0x34]
                    for i in range(cnt)]
                info['built_handles'] = [
                    struct.unpack('<H', e[0:2])[0]
                    for e in info['built_entries']]
        return m, info

    def test_track_a_enable_add_elements(self):
        m, info = self.run_builder(bandchat_elements())
        print(f'\nenable rc={info["enable"]} short rc={info["short"]} '
              f'builder rc={info["builder"]} posts={info["posts"]}')
        print(f'record={hex(info["record"])} '
              f'handle_base={hex(info.get("handle_base", 0))}')
        self.assertEqual(info['enable'], 0)
        self.assertEqual(info['short'], 0)
        self.assertEqual(info['builder'], 0)
        self.assertEqual(info['posts'], 1)
        self.assertEqual(info['post_handler'], 0x0c3ad8c1)
        print(f'  0x20-table at {hex(info["t20"])} count={info["t20_count"]}')
        for i, e in enumerate(info['t20_entries']):
            print(f'  entry{i} {e.hex(" ")}')
        print(f'  built table at {hex(info["built"])} '
              f'handles={[hex(h) for h in info["built_handles"]]}')
        for i, e in enumerate(info['built_entries']):
            print(f'  built{i} {e.hex(" ")}')
        # Handles must be the base (0x100) plus the element offsets 0,1,2.
        self.assertEqual(info['built_handles'], [0x100, 0x101, 0x102])
        # The 0x20-table entries carry the attribute types and the UUIDs:
        # +0x00 handle, +0x04..0x13 UUID (16 bytes), +0x14 attribute type,
        # +0x18 properties. (Offsets verified against the observed bytes.)
        self.assertEqual(info['t20_entries'][0][0x04:0x14], SVC_UUID)
        self.assertEqual(info['t20_entries'][1][0x04:0x14], TX_UUID)
        self.assertEqual(info['t20_entries'][2][0x04:0x14],
                         bytes.fromhex('fb349b5f800000800010000002290000'))
        self.assertEqual(info['t20_entries'][0][0x14], 0)
        self.assertEqual(info['t20_entries'][1][0x14], 3)
        self.assertEqual(info['t20_entries'][2][0x14], 4)
        self.assertEqual(struct.unpack('<I', info['t20_entries'][1][0x18:0x1c])[0],
                         0x18)
        # Built (0x34) entries carry the UUIDs verbatim at +0x08..0x17.
        self.assertEqual(info['built_entries'][0][0x08:0x18], SVC_UUID)
        self.assertEqual(info['built_entries'][1][0x08:0x18], TX_UUID)

        # Shared-array variant: the short-fn clobbers elements[0] with the
        # record pointer; document what the builder then does.
        _, info2 = self.run_builder(bandchat_elements(), shared_array=True)
        print(f'\nshared-array: builder rc={info2["builder"]} '
              f'handles={[hex(h) for h in info2.get("built_handles", [])]} '
              f'posts={info2["posts"]}')


    def test_track_b_ipc_register_start_adv(self):
        m = ServerMachine()
        ctx = 0x3c620000
        flag = 0x3c620800
        m.put(flag, 0)
        rc = m.call(REG_WORKER, ctx, flag, 0x20090758)
        obj = m.word(flag)
        print(f'\nIPC128 worker rc={rc} object={hex(obj)} '
              f'rpc={[(ipc, len(msg)) for ipc, msg in m.rpc]}')
        self.assertEqual(rc, 0)
        self.assertNotEqual(obj, 0)
        self.assertEqual([ipc for ipc, _ in m.rpc], [128])
        _, msg128 = m.rpc[0]
        print(f'  IPC128 msg+0x2c (object)={msg128[0x2c:0x30].hex(" ")}')

        els = bandchat_elements()
        svc, els_ptr = self.build_service(m, els)
        rc = m.call(START_WORKER, obj, svc)
        print(f'IPC132 worker rc={rc} rpc={[ipc for ipc, _ in m.rpc]}')
        self.assertEqual(rc, 0)
        self.assertEqual([ipc for ipc, _ in m.rpc], [128, 132])
        _, msg132 = m.rpc[1]
        print(f'  IPC132 msg+0x2c={msg132[0x2c:0x30].hex(" ")} '
              f'msg+0x30={msg132[0x30:0x34].hex(" ")}')
        sent = msg132[0x34:0x34 + len(els)]
        print(f'  IPC132 elements match={sent == els} '
              f'first32={sent[:32].hex(" ")}')
        self.assertEqual(sent, els)

        # IPC 67 adv start: params (0x1c, bttool defaults), adv data, no
        # scan response. Stack args: scan-rsp ptr, scan-rsp len, opaque.
        params = self.SCRATCH + 0x2000
        m.uc.mem_write(params, bytes(0x1c))
        m.put(params + 0x10, 0x140)  # advertising interval 200 ms
        adv = adv_data()
        adv_ptr = self.SCRATCH + 0x2100
        m.uc.mem_write(adv_ptr, adv)
        opaque = self.SCRATCH + 0x2200
        rc = m.call_stack(IPC67, (0x3c600000, params, adv_ptr, len(adv)),
                          (0, 0, opaque))
        print(f'IPC67 wrapper rc={hex(rc)} rpc={[ipc for ipc, _ in m.rpc]}')
        self.assertEqual([ipc for ipc, _ in m.rpc], [128, 132, 67])
        self.assertNotEqual(rc, 0)
        _, msg67 = m.rpc[2]
        print(f'  IPC67 msg+0x2c (struct)={msg67[0x2c:0x30].hex(" ")}')
        print(f'  IPC67 params={msg67[0x30:0x4c].hex(" ")}')
        # IPC 67 layout as the wrapper builds it (verified against the
        # recorded message): adv data at +0x4c, its u16 length at +0x14c,
        # scan-rsp at +0x14e, its u16 length at +0x24e.
        got_adv = msg67[0x4c:0x4c + len(adv)]
        print(f'  IPC67 adv match={got_adv == adv} adv={got_adv.hex(" ")}')
        print(f'  IPC67 adv_len={struct.unpack("<H", msg67[0x14c:0x14e])[0]} '
              f'scan_len={struct.unpack("<H", msg67[0x24e:0x250])[0]}')
        self.assertEqual(got_adv, adv)
        self.assertEqual(struct.unpack('<H', msg67[0x14c:0x14e])[0], len(adv))
        # The wrapper returns the 12-byte struct; struct+8 = msg+4 (handle).
        struct_ptr = rc
        print(f'  adv struct at {hex(struct_ptr)} '
              f'struct+4={hex(m.word(struct_ptr + 4))} '
              f'struct+8={hex(m.word(struct_ptr + 8))}')
        self.assertEqual(m.word(struct_ptr + 4), opaque)
        self.assertEqual(m.word(struct_ptr + 8), 0x12345678)

    def test_track_d_double_enable_and_notify(self):
        # Double enable: the stock server may already be enabled by MiWear.
        m = ServerMachine()
        rc1 = m.call(ENABLE, m.cb_addr)
        cb1 = m.callback_args()
        rc2 = m.call(ENABLE, m.cb_addr)
        cb2 = m.callback_args()
        print(f'\ndouble enable: rc1={rc1} cb1={cb1} rc2={rc2} cb2={cb2} '
              f'ctx[0]={m.ctx_enabled()}')
        self.assertEqual((rc1, rc2), (0, 0))
        self.assertEqual(cb1, (10, 1))
        self.assertEqual(cb2, (10, 1))

        # send_notification: build the service first, then notify on the TX
        # characteristic (offset 1) with a fake connection object. The SAL
        # side validates the handle against the registered service and posts
        # a notification message (handler 0x0c3a9f41) to bluetoothd; the
        # modelled msg_post always accepts, so rc=0 here proves the SAL side
        # builds and queues the notification -- it does NOT prove delivery
        # to a peer, which needs a real connection (hardware only).
        m2, info = self.run_builder(bandchat_elements())
        self.assertEqual(info['builder'], 0)
        data = self.SCRATCH + 0x3000
        m2.uc.mem_write(data, b'hello-bandchat')
        rc = m2.call_stack(0x0c4cb1f8,
                           (info['record'], 0x3c600000, 1, data),
                           (len(b'hello-bandchat'),))
        print(f'send_notification offset=1 (TX): rc={rc} '
              f'posts={len(m2.posts)}')
        self.assertEqual(rc, 0)
        self.assertEqual(m2.posts[1][1], 0x0c3a9f41)
        # Offsets 0 (service) and 2 (CCCD) are registered handles -> rc 0;
        # offset 9 (handle 0x109, not registered) -> rc 1, no new post.
        for off, want in ((0, 0), (2, 0), (9, 1)):
            before = len(m2.posts)
            rc = m2.call_stack(0x0c4cb1f8,
                               (info['record'], 0x3c600000, off, data),
                               (len(b'hello-bandchat'),))
            print(f'send_notification offset={off}: rc={rc} '
                  f'posts={len(m2.posts)}')
            self.assertEqual(rc, want)
            self.assertEqual(len(m2.posts), before + (1 if want == 0 else 0))

    def test_track_c_builder_variants(self):
        variants = {
            'base (svc0, write|notify, CCCD)': bandchat_elements(),
            'svc1': bandchat_elements('svc1'),
            'notify-only (0x10)': bandchat_elements('notify-only'),
            'no CCCD (2 elements)': b''.join([
                element(0, 0x10, SVC_UUID, 0),
                element(1, 0x10, TX_UUID, 3, props=0x18),
            ]),
            'no CCCD, TX+RX': b''.join([
                element(0, 0x10, SVC_UUID, 0),
                element(1, 0x10, TX_UUID, 3, props=0x18),
                element(2, 0x10, RX_UUID, 3, props=0x18),
            ]),
            # Each notify characteristic must be followed by its CCCD
            # before the next characteristic (the CCCD clears the
            # notify flag the builder tracks); this one should pass.
            'TX+CCCD+RX+CCCD': b''.join([
                element(0, 0x10, SVC_UUID, 0),
                element(1, 0x10, TX_UUID, 3, props=0x18),
                element(2, 2, CCCD_UUID, 4),
                element(3, 0x10, RX_UUID, 3, props=0x18),
                element(4, 2, CCCD_UUID, 4),
            ]),
            # CCCD after both characteristics: the second characteristic
            # is seen while the notify flag is still set -> expect 1.
            'TX+RX+CCCD': b''.join([
                element(0, 0x10, SVC_UUID, 0),
                element(1, 0x10, TX_UUID, 3, props=0x18),
                element(2, 0x10, RX_UUID, 3, props=0x18),
                element(3, 2, CCCD_UUID, 4),
            ]),
        }
        for name, els in variants.items():
            _, info = self.run_builder(els)
            print(f'\nvariant {name!r}: enable={info["enable"]} '
                  f'short={info["short"]} builder={info["builder"]} '
                  f'posts={info["posts"]} '
                  f'handles={[hex(h) for h in info.get("built_handles", [])]}')

    # --- Track E: write-receive path (P2B-WRITE-PATH.md) -------------------
    def build_track_a(self, m, elements, short_arg2=0):
        """Track A setup with an explicit short-fn arg2. Returns the record.

        arg2 is the per-service callback-table pointer (see
        P2B-WRITE-PATH.md): pass 0 for a NULL table (safe: gatts submsgs
        3/4 do not use the table), never a small integer.
        """
        rc_e = m.call(ENABLE, m.cb_addr)
        self.assertEqual(rc_e, 0)
        els_a = self.SCRATCH
        m.uc.mem_write(els_a, elements)
        n = len(elements) // 56
        rc_s = m.call(SHORT_FN, 0x3c600000, els_a, short_arg2)
        self.assertEqual(rc_s, 0)
        record = m.word(els_a)
        els_b = self.SCRATCH + 0x800
        m.uc.mem_write(els_b, elements)
        svc = self.SCRATCH + 0x1000
        m.put(svc, n)
        m.put(svc + 4, els_b)
        rc_b = m.call(BUILDER, record, svc)
        self.assertEqual(rc_b, 0)
        return record

    def build_track_b(self, m, elements):
        """Track B setup (reg + start workers). Returns (ctx, regobj)."""
        ctx = 0x3c620000
        flag = 0x3c620800
        m.put(flag, 0)
        rc = m.call(REG_WORKER, ctx, flag, 0x20090758)
        self.assertEqual(rc, 0)
        obj = m.word(flag)
        svc, _ = self.build_service(m, elements)
        rc = m.call(START_WORKER, obj, svc)
        self.assertEqual(rc, 0)
        return ctx, obj

    def test_track_e_dispatcher_write_read(self):
        """Track E1/E2: dispatcher events 278 (WRITE) / 277 (READ), Track B.

        The IPC envelope is the modelled part (it is what bluetoothd
        would send); the dispatcher, the table walk and the handler call
        are real firmware code. The handler stub records its arguments.
        """
        m = ServerMachine()
        ctx, obj = self.build_track_b(
            m, bandchat_elements_rx_handler(m.handler_stub))
        env = self.SCRATCH + 0x3000
        data = b'hello'
        m.uc.mem_write(env, bytes(624))
        m.put(env + 8, ctx)
        m.uc.mem_write(env + 0x3c, bytes.fromhex('112233445566'))
        m.put(env + 0x38, obj)
        # WRITE to the RX offset (3), length 5, word 0x4444.
        m.uc.mem_write(env + 0xc, struct.pack('<H', 278))
        m.uc.mem_write(env + 0x42, struct.pack('<H', 3))
        m.uc.mem_write(env + 0x44, struct.pack('<H', 0x4444))
        m.uc.mem_write(env + 0x46, struct.pack('<H', len(data)))
        m.uc.mem_write(env + 0x48, data)
        m.call(DISPATCHER, env)
        args = m.handler_args()
        print(f'\n ev278 WRITE: handler='
              f'{tuple(hex(a) for a in args)}')
        self.assertEqual(
            args, (obj, env + 0x3c, 3, env + 0x48, len(data), 0x4444))
        # The dispatcher compares [env+0x42] against the element handle
        # OFFSETS (0..4), not the absolute handles: the absolute RX handle
        # 0x103 and an unregistered offset 9 must NOT fire the handler.
        for bad in (0x103, 9):
            m.clear_handler_args()
            m.uc.mem_write(env + 0x42, struct.pack('<H', bad))
            m.call(DISPATCHER, env)
            print(f' ev278 [env+0x42]={hex(bad)}: handler='
                  f'{m.handler_args()}')
            self.assertEqual(m.handler_args(), (0, 0, 0, 0, 0, 0))
        # READ on the TX offset (1): handler at element +0x28. The 4th
        # argument is the full 32-bit word at [env+0x44], not a u16.
        m.uc.mem_write(env + 0xc, struct.pack('<H', 277))
        m.uc.mem_write(env + 0x42, struct.pack('<H', 1))
        m.put(env + 0x44, 0x12345678)
        m.call(DISPATCHER, env)
        args = m.handler_args()
        print(f' ev277 READ: handler={tuple(hex(a) for a in args[:4])}')
        self.assertEqual(args[:4], (obj, env + 0x3c, 1, 0x12345678))

    def test_track_e_gatts_write_read(self):
        """Track E3: gatts submsg 4 (WRITE) / 3 (READ), Track A.

        The gatts envelope is the modelled part (its sender inside the
        stack is unrecovered); the probe, the lookup, the ATT ack
        (send_response, real code, queue-get modelled) and the handler
        call are real firmware code.
        """
        m = ServerMachine()
        record = self.build_track_a(
            m, bandchat_elements_rx_handler(m.handler_stub), short_arg2=0)
        self.assertEqual(m.word(record + 0x28), 0)  # NULL callback table
        # The builder copied the handler pointers into the built table.
        head = m.word(record + 0x2c)
        built = m.word(m.word(head) + 8)
        e_tx = bytes(m.uc.mem_read(built + 8 + 1 * 0x34, 0x34))
        e_rx = bytes(m.uc.mem_read(built + 8 + 3 * 0x34, 0x34))
        print(f'\n built TX read-handler='
              f'{hex(struct.unpack("<I", e_tx[0x24:0x28])[0])} '
              f'RX write-handler='
              f'{hex(struct.unpack("<I", e_rx[0x28:0x2c])[0])}')
        self.assertEqual(struct.unpack('<I', e_tx[0x24:0x28])[0],
                         m.handler_stub)
        self.assertEqual(struct.unpack('<I', e_rx[0x28:0x2c])[0],
                         m.handler_stub)
        # WRITE to RX handle 0x103, data 'hello', request key 0x1234.
        msg = self.SCRATCH + 0x3000
        data = b'hello'
        m.uc.mem_write(msg, bytes(256))
        m.uc.mem_write(msg, bytes([4]))
        m.put(msg + 4, 0x3c600000)
        m.uc.mem_write(msg + 0xa, struct.pack('<H', 0x103))
        m.put(msg + 0xc, 0x1234)
        m.uc.mem_write(msg + 0x10, struct.pack('<H', 0))
        m.uc.mem_write(msg + 0x12, struct.pack('<H', len(data)))
        m.uc.mem_write(msg + 0x14, data)
        before = len(m.posts)
        m.call(GATTS_PROCESS, msg)
        args = m.handler_args()
        print(f' submsg4 WRITE: handler={tuple(hex(a) for a in args)} '
              f'posts={len(m.posts) - before}')
        self.assertEqual(
            args, (record, msg + 4, 3, msg + 0x14, len(data), 0))
        # The ATT ack (send_response, empty value) is posted BEFORE the
        # handler runs, to handler 0x0c3add1d.
        self.assertEqual(len(m.posts), before + 1)
        self.assertEqual(m.posts[-1][1], 0x0c3add1d)
        # READ on TX handle 0x101, request key 0x5678.
        m.uc.mem_write(msg, bytes([3]))
        m.uc.mem_write(msg + 0xa, struct.pack('<H', 0x101))
        m.put(msg + 0xc, 0x5678)
        m.call(GATTS_PROCESS, msg)
        args = m.handler_args()
        print(f' submsg3 READ: handler={tuple(hex(a) for a in args[:4])}')
        self.assertEqual(args[:4], (record, msg + 4, 1, 0x5678))

    def test_track_e_gatts_static_value_write(self):
        """Track E4: flag==0 RX with a 512-byte value buffer (Track A).

        A 600-byte write is clamped to the 512-byte capacity, stored in
        the built value buffer, and read back through the SAL
        get-attribute-value API (0x0c4c68a4); set-attribute-value
        (0x0c4c6828) overwrites part of it. This is the polling route for
        a handler-less RX.
        """
        m = ServerMachine()
        buf = self.SCRATCH + 0x5000
        m.uc.mem_write(buf, bytes(512))
        record = self.build_track_a(
            m, bandchat_elements_rx_static(512, buf), short_arg2=0)
        msg = self.SCRATCH + 0x3000
        data = bytes(i & 0xff for i in range(600))
        m.uc.mem_write(msg, bytes(1024))
        m.uc.mem_write(msg, bytes([4]))
        m.put(msg + 4, 0x3c600000)
        m.uc.mem_write(msg + 0xa, struct.pack('<H', 0x103))
        m.put(msg + 0xc, 0x1234)
        m.uc.mem_write(msg + 0x10, struct.pack('<H', 0))
        m.uc.mem_write(msg + 0x12, struct.pack('<H', len(data)))
        m.uc.mem_write(msg + 0x14, data)
        before = len(m.posts)
        m.call(GATTS_PROCESS, msg)
        clamped = struct.unpack('<H', bytes(m.uc.mem_read(msg + 0x12, 2)))[0]
        print(f'\n static WRITE 600B: clamped len={clamped} '
              f'posts={len(m.posts) - before}')
        self.assertEqual(clamped, 512)
        self.assertEqual(len(m.posts), before + 1)
        dst = self.SCRATCH + 0x4000
        len_ptr = self.SCRATCH + 0x4300  # past the 512-byte dst buffer
        m.put(len_ptr, 600)
        rc = m.call(GET_ATTR, record, 3, dst, len_ptr)
        got_len = m.word(len_ptr)
        got = bytes(m.uc.mem_read(dst, got_len))
        print(f' get-attr-value: rc={rc} len={got_len} match={got == data[:512]}')
        self.assertEqual(rc, 0)
        self.assertEqual(got_len, 512)
        self.assertEqual(got, data[:512])
        src2 = self.SCRATCH + 0x4200
        m.uc.mem_write(src2, b'0123456789')
        rc = m.call(SET_ATTR, record, 3, src2, 10)
        self.assertEqual(rc, 0)
        m.put(len_ptr, 600)
        rc = m.call(GET_ATTR, record, 3, dst, len_ptr)
        got = bytes(m.uc.mem_read(dst, m.word(len_ptr)))
        print(f' after set-attr-value: rc={rc} head={got[:10]!r}')
        self.assertEqual(rc, 0)
        self.assertEqual(got[:10], b'0123456789')
        self.assertEqual(got[10:512], data[10:512])

    def test_short_fn_arg2_is_a_callback_table(self):
        """The short-fn's arg2 is a callback-table pointer, NOT a count.

        Control (arg2=0, NULL table): a connection-state event (gatts
        submsg 2) is delivered to no table and returns normally. Fault
        (arg2=3, the value the old Track A code passed as a count): the
        same event dereferences [3+4] and the emulator faults with an
        unmapped read -- on hardware that is a HardFault/reboot.
        """
        msg = self.SCRATCH + 0x3000
        for arg2, expect_fault in ((0, False), (3, True)):
            m = ServerMachine()
            self.build_track_a(m, bandchat_elements(), short_arg2=arg2)
            m.uc.mem_write(msg, bytes(64))
            m.uc.mem_write(msg, bytes([2]))
            m.uc.mem_write(msg + 4, bytes.fromhex('112233445566'))
            m.uc.mem_write(msg + 0xc, bytes([2]))  # state = connected
            faulted = False
            try:
                m.call(GATTS_PROCESS, msg)
            except UcError as e:
                faulted = True
                print(f'\n arg2={arg2}: faulted as predicted: {e}')
            print(f' arg2={arg2}: faulted={faulted}')
            self.assertEqual(faulted, expect_fault)


if __name__ == '__main__':
    unittest.main(verbosity=2)
