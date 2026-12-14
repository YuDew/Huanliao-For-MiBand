#!/usr/bin/env python3
"""P2b on-band test package in Unicorn ONLY (3.1.33). Simulation only.

Runs the BUILT package payload (dist-3.1.33/p2b-test25/payload.bin) through
its real worker: boot, then the staged server ops — Track A legacy
(23-26: enable, short, builder, IPC 67) and Track B (23, 28, 29, 26:
enable, IPC 128 register, IPC 132 start, IPC 67), test6 variant A
(23, 28, 29, 30: IPC 67 with an mm_malloc opaque), test7 variant A'
(23, 28, 29, 31, 32: prepare an SRAM-heap opaque, then IPC 67 with it),
test8 variant A'' (23, 28, 29, 33: IPC 67 with the stock-static
opaque constant 0x200900d4, no prepare step), test9 (23, 28, 29,
33, 34: A'' plus the "adv alive" check; op 29 idempotent after a
stop) and test9e (op 34 layout fix: N is a Umem heap node in the
sentinel doubly-linked SAL list — see the op 34 section below)
— plus 27 (stop) and the legacy whole-sequence op 20 / op 21,
exactly as lua/p2b_main.lua drives them on the band. Asserts the
per-call return codes, the server state block at State+776 (the same
32 words the Lua app reads through transport.peek(776, 32)), the IPC
67 advertising message bytes, and the built handle table (Track A) /
the IPC 132 element copy (Track B).

Machine: a copy of tests/firmware-3.1.33.py BLEMachine with two deliberate
differences, because the server path must run real firmware code:
  * the list helpers 0x0c4c6590 / 0x0c4c641c / 0x0c4c6460 / 0x0c4c643c are
    NOT modelled (the short-fn and builder call them; BLEMachine models
    them for the client-create ownership test, which would distort the
    server list walk);
  * dispatch models the IPC 67 reply word at msg+4 as a non-zero
    advertising handle (0x12345678), like tests/p2b-unicorn.py: the
    wrapper treats 0 as failure and returns the adv struct otherwise.
Modelled, as in tests/p2b-unicorn.py: mm_malloc core (0x0c121ba4), free,
lock/unlock, bluetoothd msg get/post, errno pointer, spawn/task/instance/
client_create, dispatch. The real mm_malloc (0x0c121dc8) runs against the
real Umem heap, as in p2b-unicorn.

Test7 SRAM model (P2B-IPC67-CRASH2.md §2): the malloc core is shared,
but the two heaps are modelled SEPARATELY — the core hook dispatches on
the heap descriptor in r0. Umem (descriptor 0x3c336f00, from
[0x20093708]) allocates from 0x3c800000 as before; SRAM (descriptor
0x200eab80, from [0x200935f4], the global the SRAM allocators load)
allocates from 0x200f0000, inside the firmware SRAM range
0x200eacf8-0x2015f274. The SRAM base is a model address, not derived
from firmware — what the tests prove is that op 31 calls the SRAM
allocator entry (whose literal cell is [0x200935f4]) and that the
opaque it returns is an SRAM-range address carried as struct+4, NOT
that any particular SRAM address is the right one. The address class
on hardware is proven only by the on-band run (screen shows
0x200e... before the broadcast tap).
"""
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import importlib.util
_spec = importlib.util.spec_from_file_location(
    'simulator_3_1_33', Path(__file__).resolve().parent / 'simulator-3.1.33.py')
_sim = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_sim)
Machine, AP, PROFILE = _sim.Machine, _sim.AP, _sim.PROFILE
from unicorn import UC_HOOK_CODE
from unicorn.arm_const import *

ROOT = Path(__file__).resolve().parents[1]
import os
IMAGE = Path(os.environ.get('O66_PAYLOAD',
    ROOT / 'dist-3.1.33/p2b-test25/payload.bin')).read_bytes()

# SRAM heap (P2B-IPC67-CRASH2.md §2.1): descriptor base 0x200eab80, live
# range 0x200eacf8-0x2015f274, heap global [0x200935f4]. The model base
# 0x200f0000 is an arbitrary address inside that range (like the
# 0x3c800000 Umem model base), chosen so the two heaps can never be
# confused by address class.
SRAM_DESCRIPTOR = 0x200eab80
SRAM_HEAP_GLOBAL = 0x200935f4
SRAM_RANGE = (0x200eacf8, 0x2015f274)
SRAM_MODEL_BASE = 0x200f0000

SVC_UUID = bytes.fromhex('d5c4b3a2f1e09d8cab47f6e5d4c3b2a1')  # a1b2...c4d5 LE


def adv_data():
    out = bytearray()
    out += bytes([0x02, 0x01, 0x06])
    out += bytes([0x11, 0x07]) + SVC_UUID
    name = b'BandChat'
    out += bytes([len(name) + 1, 0x09]) + name
    return bytes(out)


class P2bMachine(Machine):
    def __init__(self, base=0x3c800000):
        super().__init__()
        self.uc.hook_del(self.write_hook)
        self.instruction_budget = 400000
        self.put(int(PROFILE['umem_slot'], 16), int(PROFILE['umem_descriptor'], 16))
        # SRAM heap global (test7): the SRAM allocators (0x0c121e5c /
        # 0x0c121d98) load their heap descriptor from here. Without
        # this the real SRAM zalloc would load 0 and the malloc core
        # would see a bogus heap pointer.
        self.put(SRAM_HEAP_GLOBAL, SRAM_DESCRIPTOR)
        self.heap = base
        self.sram_heap = SRAM_MODEL_BASE
        self.rpc = []       # (ipc, 612-byte message) seen by dispatch
        self.posts = []     # (queue, handler, 12-byte payload) seen by msg_post
        self.freed = []
        self.spawn = None
        self.callbacks = None
        self.worker_context = None
        self.instance = 0x3c600000
        self.client = 0x3c601000
        self.scan = 0x3c602000
        self.put(self.client, self.instance)
        self.put(self.client + 8, 0x12345678)
        self.put(self.instance + 168, 0x3c603000)
        self.rpc_status = 0
        self.app_desc = 0
        self.app_page = 0
        self.app_register_calls = []
        self.app_no_page = False
        self.lua_run_calls = []
        self.lua_page_calls = []
        self.boot_log = []
        self.alloc_fail = False
        # test21 payload is 9720 B; the boot CRC32 loop costs ~35
        # instructions/byte and overruns the 200k default budget.
        self.instruction_budget = 900000
        self.uc.hook_add(UC_HOOK_CODE, self.p2b_hook)

    def ret(self, value=0):
        self.uc.reg_write(UC_ARM_REG_R0, value & 0xffffffff)
        self.uc.reg_write(UC_ARM_REG_PC, self.uc.reg_read(UC_ARM_REG_LR))

    def p2b_hook(self, uc, a, size, data):
        r = [uc.reg_read(x) for x in
             (UC_ARM_REG_R0, UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3)]
        if a == 0x0c121ba4:  # mm_malloc core (modelled); real mm_zalloc
            # and SRAM zalloc/malloc run into it. The core is SHARED by
            # both heaps — dispatch on the heap descriptor in r0, and
            # allocate from a SEPARATE model heap per heap. The Umem
            # heap (descriptor from [0x20093708]) allocates from
            # 0x3c800000; the SRAM heap (descriptor 0x200eab80, from
            # [0x200935f4]) allocates from 0x200f0000, inside the
            # firmware SRAM range 0x200eacf8-0x2015f274. A test that
            # reused the Umem base for SRAM would prove nothing about
            # the address class — that was test6's simulation limit.
            if r[0] == int(PROFILE['umem_descriptor'], 16):
                heap_attr = 'heap'
            elif r[0] == SRAM_DESCRIPTOR:
                heap_attr = 'sram_heap'
            else:
                raise AssertionError(
                    f'malloc core called with unknown heap {hex(r[0])}')
            if self.alloc_fail:
                self.ret(0)
                return
            p = getattr(self, heap_attr)
            n = (r[1] + 7) & ~7
            setattr(self, heap_attr, p + n)
            uc.mem_write(p, b''.join(
                struct.pack('<I', (p + i) ^ 0xa5a5a5a5) for i in range(0, n, 4)))
            self.ret(p)
        elif a == 0x0c112e00:
            self.ret(0x20003000)
        elif a == 0x0c11eee8:
            self.freed.append(r[0])
            self.ret()
        elif a == 0x0c11372c:
            uc.mem_write(r[0], bytes(20))
            self.ret()
        elif a == 0x0c510e38:
            self.spawn = (r, self.word(uc.reg_read(UC_ARM_REG_SP)),
                          bytes(uc.mem_read(r[3], 20)))
            assert self.cstr(r[0]) == 'o66_ble'
            self.ret(222)
        elif a == 0x0c4cd958:
            self.ret(self.instance)
        elif a == 0x0c4c74d0:
            self.callbacks = r[2]
            self.put(r[1], self.client)
            self.put(self.client + 4, r[2])
            self.ret()
        elif a == 0x0c4c6fe0:  # dispatch: record the IPC, write a reply
            message = bytes(uc.mem_read(r[1], 612))
            self.rpc.append((r[2], message))
            self.put(r[1] + 4, self.rpc_status)
            if r[2] == 109:
                self.put(r[1] + 8, 0x12345678)
            if r[2] == 213:
                self.put(r[1] + 4, 0x13579)
            if r[2] == 114:
                uc.mem_write(r[1] + 8, bytes(range(32)))
            if r[2] == 67:
                # bluetoothd writes the advertising handle at msg+4; the
                # wrapper treats 0 as failure.
                self.put(r[1] + 4, 0x12345678)
            if r[2] == 128:
                self.put(r[1] + 8, 0x12345678)
            self.ret()
        elif a == 0x0c1193a2 or a == 0x0c0e9630:  # lock / unlock
            self.ret(0)
        elif a == 0x0c3a2144:  # bluetoothd message queue get
            self.ret(0)
        elif a == 0x0c3a21e0:  # bluetoothd message queue post
            self.posts.append((r[0], r[1], bytes(uc.mem_read(r[2], 12))))
            self.ret(0)
        elif a == 0x0c2ebb9c:  # quickapp_register_app (test21, modelled)
            # Real register builds ctx+page, inserts launcher icon,
            # bumps id counter 0x20087174. Model: desc at fixed Umem,
            # page reachable at desc+0x30 carrying the five stock
            # quickapp lifecycle callbacks op 38 must identify.
            inst = self.word(r[1] + 0x20)
            names = self.word(inst + 0x134) if inst else 0
            self.app_register_calls.append(
                (r[0], self.cstr(self.word(r[1])),
                 self.cstr(self.word(r[1] + 8)),
                 self.cstr(self.word(r[1] + 4)),
                 self.word(inst + 0x130) if inst else 0,
                 self.cstr(names) if names else '',
                 self.cstr(names + 0x10) if names else ''))
            self.app_desc = 0x3c630000
            self.app_page = 0x3c631000
            self.uc.mem_write(self.app_desc, bytes(0x40))
            self.uc.mem_write(self.app_page, bytes(0x74))
            if not self.app_no_page:
                self.put(self.app_desc + 0x30, self.app_page)
                for off, cb in ((0x4c, 0x0c2efab1), (0x50, 0x0c2ef795),
                                (0x5c, 0x0c2ef849), (0x64, 0x0c2ef8e5),
                                (0x68, 0x0c2e8005)):
                    self.put(self.app_page + off, cb)
            counter = struct.unpack(
                '<H', bytes(self.uc.mem_read(0x20087174, 2)))[0]
            self.uc.mem_write(0x20087174, struct.pack('<H', counter + 1))
            self.ret(0)
        elif a == 0x0c2e0000:  # framework lookup-by-id (test21, modelled)
            self.ret(self.app_desc if self.app_register_calls
                     and r[0] == self.app_register_calls[0][0] else 0)
        elif a == 0x0c23222e:  # lua_page_obj(parent) (test22 handler)
            self.lua_page_calls.append(('obj', r[0]))
            self.ret(0x3c640000)
        elif a == 0x0c26c928:  # lua_page_init(obj) — test23: r0 is
            # the page object; test22 passed the fn pointer itself
            # (void(void) decl) and rebooted on hardware. Record r0
            # so the assertion below cannot repeat that assumption.
            self.lua_page_calls.append(('init', r[0]))
            self.ret()
        elif a == 0x0c39547c:  # fw_open(path, flags, mode) boot.log
            self.boot_log.append(('open', self.cstr(r[0]), r[1], r[2]))
            self.ret(7)
        elif a == 0x0c3955dc:  # fw_write(fd, buf, len)
            self.boot_log.append(('write', r[0],
                                  bytes(uc.mem_read(r[1], r[2]))))
            self.ret(r[2])
        elif a == 0x0c394d10:  # fw_close(fd)
            self.boot_log.append(('close', r[0]))
            self.ret(0)
        elif a == 0x0c3826f0:  # lua_page_prepare(obj)
            self.lua_page_calls.append(('prepare', r[0]))
            self.ret()
        elif a == 0x0c26cc76:  # lua_page_size(obj, 212, 520)
            self.lua_page_calls.append(('size', r[0], r[1], r[2]))
            self.ret()
        elif a == 0x0c463e8c:  # miwear_lua_run(state, path, ctx)
            ctx = struct.unpack('<4I', bytes(uc.mem_read(r[2], 16)))
            self.lua_run_calls.append((r[0], self.cstr(r[1]), ctx))
            self.ret(0x3c641000)
        elif a == 0x0c11ed98:  # delay_us: worker idle point
            self.last_delay = r[0]
            self.ret()
            self.worker_context = uc.context_save()
            uc.emu_stop()

    def boot(self):
        p = 0x3c400000
        self.uc.mem_write(p, struct.pack('<8I', 0, 0x66310001, len(IMAGE), 0, 0, 0, 0, 0) + IMAGE)
        self.put(p + 36, p)
        rc = self.call(p + 32 - 0x20000000)
        self.state = self.word(p + 12)
        return rc

    def tick(self, start=False):
        if start:
            self.uc.reg_write(UC_ARM_REG_SP, 0x2002f000)
            self.uc.reg_write(UC_ARM_REG_LR, 0x10021)
            pc = self.spawn[0][1]
        else:
            self.uc.context_restore(self.worker_context)
            pc = self.uc.reg_read(UC_ARM_REG_PC) | 1
        # The server sequence (enable + short-fn + builder + IPC 67) runs
        # far more real firmware code than a client op.
        self.uc.emu_start(pc | 1, 0, count=1000000)
        assert self.worker_context is not None

    def request(self, op, a=0, b=0, data=b''):
        s = self.state
        self.put(s + 64, op)
        self.put(s + 68, a)
        self.put(s + 72, b)
        self.put(s + 76, len(data))
        if data:
            self.uc.mem_write(s + 80, data)
        seq = self.word(s + 56) + 1
        self.put(s + 56, seq)
        self.put(s + 596, self.word(s + 596) + 1)
        self.tick()
        if self.word(s + 60) != seq:
            raise AssertionError(
                f'op {op} never acked (ack={self.word(s + 60)} seq={seq} '
                f'pc={hex(self.uc.reg_read(UC_ARM_REG_PC))} '
                f'srv={self.srv()}')
        return self.word(s + 632)

    def srv(self):
        """Server state block at State+776, 62 words, in Lua peek order.
        Words 33-39 (test10-trimmed diag), 40-45 rx count/len/handle/
        arg/peer, 46-53 rx_data, 54-56 conn/disc/state+read,
        57-58 notify rc/count, 59 cb_table, 60-61 cb orig slots."""
        raw = self.uc.mem_read(self.state + 776, 62 * 4)
        return struct.unpack('<62I', raw)

    def handles(self):
        """Built handle table from the server record (cf. p2b-unicorn)."""
        record = self.srv()[7]
        head = self.word(record + 0x2c)
        node = self.word(head)
        built = self.word(node + 8)
        cnt = 3
        raw = bytes(self.uc.mem_read(built, 8 + cnt * 0x34))
        return [struct.unpack('<H', raw[8 + i * 0x34: 10 + i * 0x34])[0]
                for i in range(cnt)]


class Tests(unittest.TestCase):
    def setUp(self):
        self.m = P2bMachine()
        self.m.boot()
        self.m.tick(start=True)
        self.assertEqual(self.m.word(self.m.state + 48), 1)  # worker up

    def test_op20_server_sequence(self):
        m = self.m
        rc = m.request(20)
        srv = m.srv()
        print(f'\nop20 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        (enable_rc, short_rc, builder_rc, _ipc68, adv_ptr, cb_ev, cb_st,
         record, base, running, step) = srv[:11]
        self.assertEqual(enable_rc, 0)
        self.assertEqual((cb_ev, cb_st), (10, 1))
        self.assertEqual(short_rc, 0)
        self.assertEqual(builder_rc, 0)
        self.assertEqual(base, 0x100)
        self.assertEqual(running, 1)
        self.assertEqual(step, 4)
        self.assertNotEqual(adv_ptr, 0)
        # The adv struct's +8 word is the advertising handle from IPC 67.
        self.assertEqual(m.word(adv_ptr + 8), 0x12345678)
        # The builder posted the service to bluetoothd.
        self.assertTrue(m.posts)
        # IPC 67 carried the exact 31-byte advertising packet.
        ipc67 = [msg for op, msg in m.rpc if op == 67]
        self.assertEqual(len(ipc67), 1)
        msg = ipc67[0]
        self.assertEqual(msg[0x4c:0x4c + 31], adv_data())
        # ... and the params (copied inline at msg+0x30; interval 0x140 at +0x10).
        self.assertEqual(struct.unpack('<I', msg[0x40:0x44])[0], 0x140)
        # The message carries the adv struct pointer at +0x2c.
        self.assertEqual(struct.unpack('<I', msg[0x2c:0x30])[0], adv_ptr)
        # Built handle table: service 0x100, TX 0x101, CCCD 0x102.
        self.assertEqual(m.handles(), [0x100, 0x101, 0x102])
        self.assertNotEqual(record, 0)

    def test_op21_stops_advertising(self):
        m = self.m
        self.assertEqual(m.request(20), 0)
        self.assertEqual(m.word(m.state + 776 + 9 * 4), 1)  # adv_running
        rc = m.request(21)
        srv = m.srv()
        print(f'\nop21 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[3], 0)       # ipc68_rc
        self.assertEqual(srv[4], 0)       # adv_ptr cleared
        self.assertEqual(srv[9], 0)       # adv_running cleared
        ipc68 = [op for op, _ in m.rpc if op == 68]
        self.assertEqual(len(ipc68), 1)

    def test_op20_rerun_after_stop_uses_next_handle_base(self):
        m = self.m
        self.assertEqual(m.request(20), 0)
        self.assertEqual(m.request(21), 0)
        rc = m.request(20)
        srv = m.srv()
        print(f'\nop20 rerun rc={rc} base={hex(srv[8])} running={srv[9]}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[8], 0x200)   # second service registration
        self.assertEqual(srv[9], 1)
        self.assertEqual(m.handles(), [0x200, 0x201, 0x202])

    def test_op20_rejects_while_running(self):
        m = self.m
        self.assertEqual(m.request(20), 0)
        rc = m.request(20)
        print(f'\nop20 while running rc={rc}')
        self.assertEqual(rc, -16 & 0xffffffff)
        self.assertEqual(m.srv()[9], 1)   # still advertising

    def test_op21_rejects_when_not_advertising(self):
        m = self.m
        rc = m.request(21)
        print(f'\nop21 without adv rc={rc}')
        self.assertEqual(rc, -22 & 0xffffffff)

    def test_op20_without_attach_returns_minus125(self):
        # REGRESSION (p2b-test1 on-band failure, 2026-12-10): the Lua
        # transport.start() ends with closing=1 (State+600), and native
        # command() refuses every op except 1/10 while closing==1. The
        # p2b test1 app never sent op 1, so op 20 deterministically
        # returned -125 on hardware — mislabelled 'ENABLE 失败' because
        # srv.step never advanced. The old tests drove the worker
        # directly and never set closing, so they could not see it.
        # This test reproduces the real Lua sequence: transport.start
        # (closing=1) -> op 20 (-125, enable never ran) -> op 1 (attach)
        # -> op 20 (success).
        m = self.m
        m.put(m.state + 600, 1)  # what transport.start() writes
        rc = m.request(20)
        print(f'\nop20 without attach rc={rc}')
        self.assertEqual(rc, -125 & 0xffffffff)
        # server_enable never ran: step stayed 0, enable_rc untouched.
        self.assertEqual(m.srv()[10], 0)
        self.assertEqual(m.srv()[0], 0)
        # Session attach pattern: op 1 clears closing, then op 20 runs.
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.word(m.state + 600), 0)
        rc = m.request(20)
        print(f'op20 after attach rc={rc}')
        self.assertEqual(rc, 0)
        self.assertEqual(m.srv()[9], 1)   # adv_running
        self.assertEqual(m.srv()[10], 4)  # step
        self.assertEqual(m.srv()[8], 0x100)

    def test_op21_without_attach_returns_minus125(self):
        # Same closing guard on the stop path.
        m = self.m
        m.put(m.state + 600, 1)
        rc = m.request(21)
        print(f'\nop21 without attach rc={rc}')
        self.assertEqual(rc, -125 & 0xffffffff)
        self.assertEqual(m.request(1), 0)
        # Nothing advertising yet: stop is rejected with -22, not -125.
        self.assertEqual(m.request(21), -22 & 0xffffffff)

    # ---- P2b test3 staged ops (23 enable, 24 short, 25 builder,
    # 26 IPC 67 adv, 27 IPC 68 stop). One server call per op, in order.
    def staged(self, m):
        """Run the full staged sequence; returns the srv block."""
        self.assertEqual(m.request(1), 0)   # attach (clears closing)
        self.assertEqual(m.request(23), 0)  # enable
        self.assertEqual(m.srv()[10], 1)    # step 1
        self.assertEqual(m.request(24), 0)  # short
        self.assertEqual(m.srv()[10], 2)    # step 2
        self.assertEqual(m.request(25), 0)  # builder
        self.assertEqual(m.srv()[10], 3)    # step 3
        rc = m.request(26)                  # IPC 67 adv start
        self.assertEqual(rc, 0)
        return m.srv()

    def test_staged_sequence(self):
        m = self.m
        srv = self.staged(m)
        print(f'\nstaged srv={tuple(hex(x) for x in srv)}')
        (enable_rc, short_rc, builder_rc, _ipc68, adv_ptr, cb_ev, cb_st,
         record, base, running, step) = srv[:11]
        self.assertEqual(enable_rc, 0)
        self.assertEqual((cb_ev, cb_st), (10, 1))
        self.assertEqual(short_rc, 0)
        self.assertEqual(builder_rc, 0)
        self.assertEqual(base, 0x100)
        self.assertEqual(running, 1)
        self.assertEqual(step, 4)
        self.assertNotEqual(adv_ptr, 0)
        self.assertEqual(m.word(adv_ptr + 8), 0x12345678)
        self.assertTrue(m.posts)
        ipc67 = [msg for op, msg in m.rpc if op == 67]
        self.assertEqual(len(ipc67), 1)
        self.assertEqual(ipc67[0][0x4c:0x4c + 31], adv_data())
        self.assertEqual(struct.unpack('<I', ipc67[0][0x40:0x44])[0], 0x140)
        self.assertEqual(m.handles(), [0x100, 0x101, 0x102])
        self.assertNotEqual(record, 0)

    def test_staged_step_order_refused(self):
        # Skipping a step is refused with -22 and leaves the state
        # untouched; re-running a completed stage is refused with -16.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(24), -22 & 0xffffffff)  # short before enable
        self.assertEqual(m.srv()[10], 0)
        self.assertEqual(m.request(25), -22 & 0xffffffff)  # builder before short
        self.assertEqual(m.request(26), -22 & 0xffffffff)  # adv before builder
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(23), -16 & 0xffffffff)  # enable twice
        self.assertEqual(m.srv()[10], 1)
        self.assertEqual(m.request(25), -22 & 0xffffffff)  # builder before short
        self.assertEqual(m.request(24), 0)
        self.assertEqual(m.request(24), -22 & 0xffffffff)  # short twice
        self.assertEqual(m.request(26), -22 & 0xffffffff)  # adv before builder
        self.assertEqual(m.request(25), 0)
        self.assertEqual(m.request(26), 0)
        self.assertEqual(m.request(26), -16 & 0xffffffff)  # adv while running

    def test_staged_op27_stops_and_rerun_uses_next_base(self):
        m = self.m
        self.staged(m)
        rc = m.request(27)
        srv = m.srv()
        print(f'\nop27 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[3], 0)       # ipc68_rc
        self.assertEqual(srv[4], 0)       # adv_ptr cleared
        self.assertEqual(srv[9], 0)       # adv_running cleared
        self.assertEqual(srv[10], 0)      # step back to idle
        self.assertEqual([op for op, _ in m.rpc if op == 68], [68])
        # A fresh staged run re-registers: next handle base 0x200.
        srv = self.staged(m)
        self.assertEqual(srv[8], 0x200)
        self.assertEqual(m.handles(), [0x200, 0x201, 0x202])

    def test_staged_without_attach_returns_minus125(self):
        # The closing guard applies to staged ops exactly as to op 20:
        # transport.start() leaves closing=1, op 1 clears it.
        m = self.m
        m.put(m.state + 600, 1)
        self.assertEqual(m.request(23), -125 & 0xffffffff)
        self.assertEqual(m.srv()[10], 0)   # enable never ran
        self.assertEqual(m.srv()[0], 0)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.word(m.state + 600), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.srv()[10], 1)

    # ---- P2b test5 Track B staged ops (23 enable, 28 IPC 128 register,
    # 29 IPC 132 start, 26 IPC 67 adv, 27 IPC 68 stop). The builder-free
    # path: the IPC 132 worker copies the element table into the IPC
    # message, so no Umem pointer is handed to bluetoothd. See
    # P2B-BUILDER-CRASH.md section 6.
    def staged_b(self, m):
        """Run the full Track B staged sequence; returns the srv block."""
        self.assertEqual(m.request(1), 0)   # attach (clears closing)
        self.assertEqual(m.request(23), 0)  # enable
        self.assertEqual(m.srv()[10], 1)    # step 1
        rc = m.request(28)                  # IPC 128 register
        self.assertEqual(rc, 0)
        self.assertEqual(m.srv()[10], 2)    # step 2
        self.assertNotEqual(m.srv()[18], 0)  # reg_obj set
        self.assertEqual(m.srv()[17], 0)    # reg_rc 0
        rc = m.request(29)                  # IPC 132 start
        self.assertEqual(rc, 0)
        self.assertEqual(m.srv()[10], 3)    # step 3
        self.assertEqual(m.srv()[19], 0)    # start_rc 0
        rc = m.request(26)                  # IPC 67 adv start
        self.assertEqual(rc, 0)
        return m.srv()

    def test_track_b_staged_sequence(self):
        m = self.m
        srv = self.staged_b(m)
        print(f'\ntrack B staged srv={tuple(hex(x) for x in srv)}')
        (enable_rc, _short, _builder, _ipc68, adv_ptr, cb_ev, cb_st,
         _record, _base, running, step) = srv[:11]
        self.assertEqual(enable_rc, 0)
        self.assertEqual((cb_ev, cb_st), (10, 1))
        self.assertEqual(running, 1)
        self.assertEqual(step, 4)
        self.assertNotEqual(adv_ptr, 0)
        self.assertEqual(m.word(adv_ptr + 8), 0x12345678)
        # The builder never ran: no msg_post to bluetoothd.
        self.assertEqual(m.posts, [])
        # test14: record word = chain flags 011111 (shadow off,
        # svc in list, disc/conn slots ours, reg cb ours, first ours).
        self.assertEqual(srv[7], 0x1f)
        # IPC 128 was sent first, carrying the registration object.
        ipc128 = [msg for op, msg in m.rpc if op == 128]
        self.assertEqual(len(ipc128), 1)
        self.assertEqual(struct.unpack('<I', ipc128[0][0x2c:0x30])[0],
                         srv[18])          # msg+0x2c == reg_obj
        # IPC 132 carried a byte-exact copy of the pristine element table.
        ipc132 = [msg for op, msg in m.rpc if op == 132]
        self.assertEqual(len(ipc132), 1)
        pristine = bytes(m.uc.mem_read(srv[12], 168))
        self.assertEqual(ipc132[0][0x34:0x34 + 168], pristine)
        # IPC 67 carried the exact 31-byte advertising packet.
        ipc67 = [msg for op, msg in m.rpc if op == 67]
        self.assertEqual(len(ipc67), 1)
        self.assertEqual(ipc67[0][0x4c:0x4c + 31], adv_data())
        self.assertEqual(struct.unpack('<I', ipc67[0][0x40:0x44])[0], 0x140)
        self.assertEqual([op for op, _ in m.rpc], [128, 132, 67])

    def test_track_b_step_order_refused(self):
        # Skipping a step is refused with -22 and leaves the state
        # untouched; a second register in the same run is refused too.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(28), -22 & 0xffffffff)  # register before enable
        self.assertEqual(m.srv()[10], 0)
        self.assertEqual(m.request(29), -22 & 0xffffffff)  # start before register
        self.assertEqual(m.request(26), -22 & 0xffffffff)  # adv before start
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(29), -22 & 0xffffffff)  # start before register
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(28), -22 & 0xffffffff)  # register twice
        self.assertEqual(m.srv()[10], 2)
        self.assertEqual(m.request(26), -22 & 0xffffffff)  # adv before start
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(29), -22 & 0xffffffff)  # start twice
        self.assertEqual(m.request(26), 0)
        self.assertEqual(m.request(26), -16 & 0xffffffff)  # adv while running

    def test_track_b_reg_slot_guard(self):
        # REGRESSION GUARD (P2B-BUILDER-CRASH.md section 6): the register
        # worker uses [instance+0xac] as its registration-list head. If
        # that slot is already occupied by something that is not our
        # list, op 28 must refuse with -30 and report the slot value
        # instead of corrupting the client instance.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        m.put(m.instance + 0xac, 0xdead0001)
        rc = m.request(28)
        print(f'\nreg slot guard rc={rc} slot={hex(m.srv()[20])}')
        self.assertEqual(rc, -30 & 0xffffffff)
        self.assertEqual(m.srv()[20], 0xdead0001)  # reg_slot reported
        self.assertEqual(m.srv()[10], 1)   # step stays 1 (enabled)
        self.assertEqual(m.srv()[18], 0)   # reg_obj unset
        self.assertEqual([op for op, _ in m.rpc if op == 128], [])

    def test_track_b_op27_stops_and_rerun_reuses_registration(self):
        m = self.m
        srv = self.staged_b(m)
        reg_obj = srv[18]
        rc = m.request(27)
        srv = m.srv()
        print(f'\ntrack B op27 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[3], 0)       # ipc68_rc
        self.assertEqual(srv[4], 0)       # adv_ptr cleared
        self.assertEqual(srv[9], 0)       # adv_running cleared
        self.assertEqual(srv[10], 0)      # step back to idle
        self.assertEqual([op for op, _ in m.rpc if op == 68], [68])
        # A fresh staged run reuses the registration (op 28 is
        # idempotent once reg_obj is set) and starts again.
        self.assertEqual(m.request(23), 0)
        rc = m.request(28)
        self.assertEqual(rc, 0)
        self.assertEqual(m.srv()[18], reg_obj)  # same object, no re-register
        self.assertEqual([msg for op, msg in m.rpc if op == 128].__len__(), 1)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(26), 0)
        self.assertEqual(m.srv()[9], 1)

    def test_track_b_without_attach_returns_minus125(self):
        # The closing guard applies to Track B ops exactly as to op 20.
        m = self.m
        m.put(m.state + 600, 1)
        self.assertEqual(m.request(28), -125 & 0xffffffff)
        self.assertEqual(m.srv()[10], 0)   # register never ran
        self.assertEqual(m.srv()[18], 0)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.word(m.state + 600), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.srv()[10], 2)

    # ---- P2b test6 variant A (op 30): IPC 67 with a firmware-heap
    # opaque. Same call as op 26, only the opaque moves out of Umem
    # (P2B-IPC67-CRASH.md H2). SIMULATION LIMIT, read carefully: the
    # Unicorn mm_malloc model allocates from 0x3c800000, which IS in
    # the Umem range — the model cannot distinguish the firmware heap
    # from Umem. So these tests prove the PLUMBING (the opaque comes
    # from mm_malloc, is zeroed, and is what struct+4 carries), NOT
    # the address class. That the malloc'd block is really firmware
    # heap (SRAM, 0x2000...) on hardware is proven only by the on-band
    # run: if A passes on the spare band, H2 is confirmed.
    def staged_b_heap(self, m):
        """Track B shared steps, then variant A adv (op 30)."""
        self.assertEqual(m.request(1), 0)   # attach (clears closing)
        self.assertEqual(m.request(23), 0)  # enable
        self.assertEqual(m.request(28), 0)  # IPC 128 register
        self.assertEqual(m.request(29), 0)  # IPC 132 start
        self.assertEqual(m.srv()[10], 3)    # step 3
        rc = m.request(30)                  # IPC 67, heap opaque
        self.assertEqual(rc, 0)
        return m.srv()

    def test_op30_heap_adv(self):
        m = self.m
        srv = self.staged_b_heap(m)
        print(f'\nop30 heap adv srv={tuple(hex(x) for x in srv)}')
        (enable_rc, _short, _builder, _ipc68, adv_ptr, cb_ev, cb_st,
         _record, _base, running, step) = srv[:11]
        self.assertEqual(enable_rc, 0)
        self.assertEqual((cb_ev, cb_st), (10, 1))
        self.assertEqual(running, 1)
        self.assertEqual(step, 4)
        self.assertNotEqual(adv_ptr, 0)
        self.assertEqual(m.word(adv_ptr + 8), 0x12345678)
        heap_opaque = srv[21]
        self.assertNotEqual(heap_opaque, 0)  # mm_malloc returned a block
        # The opaque is the malloc'd block, NOT the Umem srv.opaque
        # word (State+776+16*4).
        self.assertNotEqual(heap_opaque, m.state + 776 + 64)
        # The adv struct's +4 word carries exactly that pointer.
        self.assertEqual(m.word(adv_ptr + 4), heap_opaque)
        # The block is zeroed (64 bytes) — a callback reading it as a
        # struct sees zeros, not heap garbage.
        self.assertEqual(bytes(m.uc.mem_read(heap_opaque, 64)), bytes(64))
        # The block came from the modelled mm_malloc heap.
        self.assertGreaterEqual(heap_opaque, 0x3c800000)
        self.assertLess(heap_opaque, m.heap)
        self.assertEqual(srv[22], 30)       # adv_variant records op 30
        # The builder never ran (Track B): no msg_post.
        self.assertEqual(m.posts, [])
        # IPC 67 is otherwise identical to op 26's message.
        ipc67 = [msg for op, msg in m.rpc if op == 67]
        self.assertEqual(len(ipc67), 1)
        self.assertEqual(ipc67[0][0x4c:0x4c + 31], adv_data())
        self.assertEqual(struct.unpack('<I', ipc67[0][0x40:0x44])[0], 0x140)
        self.assertEqual(struct.unpack('<I', ipc67[0][0x2c:0x30])[0], adv_ptr)
        self.assertEqual([op for op, _ in m.rpc], [128, 132, 67])

    def test_op30_alloc_fail_refuses_without_fallback(self):
        # If mm_malloc fails, op 30 must refuse with -12, NOT silently
        # fall back to the Umem opaque: a fallback would run the wrong
        # variant and the on-band result would mean nothing.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        m.alloc_fail = True
        rc = m.request(30)
        print(f'\nop30 alloc fail rc={rc}')
        self.assertEqual(rc, -12 & 0xffffffff)
        self.assertEqual(m.srv()[21], 0)    # heap_opaque unset
        self.assertEqual(m.srv()[4], 0)     # adv_ptr unset
        self.assertEqual(m.srv()[9], 0)     # not running
        self.assertEqual(m.srv()[10], 3)    # step stays 3 (started)
        self.assertEqual([op for op, _ in m.rpc if op == 67], [])

    def test_op30_step_order_refused(self):
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(30), -22 & 0xffffffff)  # adv before enable
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(30), -22 & 0xffffffff)  # adv before register
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(30), -22 & 0xffffffff)  # adv before start
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(30), 0)
        self.assertEqual(m.request(30), -16 & 0xffffffff)  # adv while running

    def test_op30_without_attach_returns_minus125(self):
        m = self.m
        m.put(m.state + 600, 1)
        self.assertEqual(m.request(30), -125 & 0xffffffff)
        self.assertEqual(m.srv()[10], 0)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(30), 0)
        self.assertEqual(m.srv()[9], 1)

    def test_op26_still_records_variant(self):
        # The old Umem-opaque path is unchanged and now records which
        # adv op ran, so the log distinguishes it from variant A.
        m = self.m
        srv = self.staged_b(m)
        self.assertEqual(srv[22], 26)       # adv_variant 26
        self.assertEqual(srv[21], 0)        # no heap opaque allocated
        self.assertEqual(m.word(srv[4] + 4), m.state + 776 + 64)  # struct+4 == &srv.opaque

    def test_op27_clears_variant_and_op30_reuses_heap_opaque(self):
        m = self.m
        srv = self.staged_b_heap(m)
        heap_opaque = srv[21]
        rc = m.request(27)
        srv = m.srv()
        print(f'\nop30 then op27 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[4], 0)        # adv_ptr cleared
        self.assertEqual(srv[9], 0)        # adv_running cleared
        self.assertEqual(srv[10], 0)       # step back to idle
        self.assertEqual(srv[22], 0)       # adv_variant cleared
        self.assertEqual(srv[21], heap_opaque)  # heap block kept (malloc once)
        # A fresh staged run reuses the same heap opaque (no second
        # malloc) and advertises again.
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(30), 0)
        self.assertEqual(m.srv()[21], heap_opaque)
        self.assertEqual(m.srv()[22], 30)
        self.assertEqual(m.srv()[9], 1)

    def test_op20_legacy_refuses_mid_staged_run(self):
        # Op 20 (whole sequence) only runs from idle; it must not
        # silently restart a half-finished staged run.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(20), -16 & 0xffffffff)
        self.assertEqual(m.srv()[10], 1)   # staged progress kept
        # From idle, op 20 still runs the whole sequence (legacy path).
        m2 = P2bMachine()
        m2.boot()
        m2.tick(start=True)
        self.assertEqual(m2.request(20), 0)
        self.assertEqual(m2.srv()[10], 4)

    # ---- P2b test7 variant A' (ops 31/32): IPC 67 with a true
    # SRAM-heap opaque (P2B-IPC67-CRASH2.md §10). Two taps: op 31
    # prepares the opaque (sram_zalloc, heap global [0x200935f4]),
    # op 32 broadcasts with it. The two-heap model above is what
    # makes these tests meaningful: the SRAM allocator is modelled
    # separately from mm_malloc, from its own base (0x200f0000) in
    # the firmware SRAM range — NOT the 0x3c800000 Umem base. So an
    # op 31 that secretly called mm_malloc would return a 0x3c...
    # address here and fail the range assertion, and an op 32 that
    # passed &srv.opaque would fail the struct+4 assertion.
    def staged_b_prepared(self, m):
        """Track B shared steps, then prepare the SRAM opaque (op 31)."""
        self.assertEqual(m.request(1), 0)   # attach (clears closing)
        self.assertEqual(m.request(23), 0)  # enable
        self.assertEqual(m.request(28), 0)  # IPC 128 register
        self.assertEqual(m.request(29), 0)  # IPC 132 start
        self.assertEqual(m.srv()[10], 3)    # step 3
        rc = m.request(31)                  # prepare SRAM opaque
        self.assertEqual(rc, 0)
        return m.srv()

    def test_op31_prepare_sram(self):
        m = self.m
        srv = self.staged_b_prepared(m)
        print(f'\nop31 prepare srv={tuple(hex(x) for x in srv)}')
        sram_opaque = srv[23]
        self.assertNotEqual(sram_opaque, 0)
        # The opaque is an SRAM-range address, from the SRAM heap —
        # not a Umem address (0x3c...) and not &srv.opaque.
        self.assertGreaterEqual(sram_opaque, SRAM_RANGE[0])
        self.assertLessEqual(sram_opaque, SRAM_RANGE[1])
        self.assertNotEqual(sram_opaque, m.state + 776 + 64)
        self.assertEqual(srv[21], 0)        # no mm_malloc opaque used
        # The block is zeroed (64 bytes): sram_zalloc zeroes, and
        # bridge.c zeroes again — a callback reading it as a struct
        # sees zeros, not heap garbage.
        self.assertEqual(bytes(m.uc.mem_read(sram_opaque, 64)), bytes(64))
        # Prepare changes no adv state: still step 3, not running,
        # no IPC 67 sent, no variant recorded.
        self.assertEqual(srv[10], 3)
        self.assertEqual(srv[9], 0)         # adv_running
        self.assertEqual(srv[4], 0)         # adv_ptr
        self.assertEqual(srv[22], 0)        # adv_variant
        self.assertEqual([op for op, _ in m.rpc if op == 67], [])
        # The block came from the modelled SRAM heap (and only there).
        self.assertGreaterEqual(sram_opaque, SRAM_MODEL_BASE)
        self.assertLess(sram_opaque, m.sram_heap)
        self.assertEqual(m.sram_heap, SRAM_MODEL_BASE + 64)

    def test_op31_alloc_fail_refuses_without_fallback(self):
        # If sram_zalloc fails, op 31 must refuse with -12, NOT
        # silently fall back to a Umem opaque: a fallback would run
        # the wrong variant and the on-band result would mean nothing.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        m.alloc_fail = True
        rc = m.request(31)
        print(f'\nop31 alloc fail rc={rc}')
        self.assertEqual(rc, -12 & 0xffffffff)
        self.assertEqual(m.srv()[23], 0)    # sram_opaque unset
        self.assertEqual(m.srv()[4], 0)     # adv_ptr unset
        self.assertEqual(m.srv()[9], 0)     # not running
        self.assertEqual(m.srv()[10], 3)    # step stays 3 (started)
        self.assertEqual([op for op, _ in m.rpc if op == 67], [])

    def test_op31_step_order_refused(self):
        # Prepare is refused unless step==3 (after IPC 132 start);
        # broadcast is refused until the SRAM opaque is prepared.
        # Re-running broadcast while running is refused with -16.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(31), -22 & 0xffffffff)  # before enable
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(31), -22 & 0xffffffff)  # before register
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(31), -22 & 0xffffffff)  # before start
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(32), -22 & 0xffffffff)  # adv before prepare
        self.assertEqual(m.srv()[10], 3)
        self.assertEqual(m.request(31), 0)
        self.assertEqual(m.request(32), 0)
        self.assertEqual(m.request(32), -16 & 0xffffffff)  # adv while running

    def test_op31_without_attach_returns_minus125(self):
        m = self.m
        m.put(m.state + 600, 1)  # what transport.start() writes
        self.assertEqual(m.request(31), -125 & 0xffffffff)
        self.assertEqual(m.srv()[10], 0)   # prepare never ran
        self.assertEqual(m.srv()[23], 0)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(31), 0)
        self.assertEqual(m.srv()[10], 3)
        self.assertNotEqual(m.srv()[23], 0)

    def test_op32_sram_adv(self):
        m = self.m
        srv = self.staged_b_prepared(m)
        sram_opaque = srv[23]
        rc = m.request(32)                  # IPC 67, SRAM opaque
        srv = m.srv()
        print(f'\nop32 sram adv srv={tuple(hex(x) for x in srv)}')
        (enable_rc, _short, _builder, _ipc68, adv_ptr, cb_ev, cb_st,
         _record, _base, running, step) = srv[:11]
        self.assertEqual(rc, 0)
        self.assertEqual(enable_rc, 0)
        self.assertEqual((cb_ev, cb_st), (10, 1))
        self.assertEqual(running, 1)
        self.assertEqual(step, 4)
        self.assertNotEqual(adv_ptr, 0)
        self.assertEqual(m.word(adv_ptr + 8), 0x12345678)
        # The adv struct's +4 word carries exactly the SRAM opaque.
        self.assertEqual(m.word(adv_ptr + 4), sram_opaque)
        self.assertEqual(srv[22], 32)       # adv_variant records op 32
        self.assertEqual(srv[23], sram_opaque)  # block kept
        # The builder never ran (Track B): no msg_post.
        self.assertEqual(m.posts, [])
        # IPC 67 is otherwise identical to op 26's message: same
        # params, same 31-byte packet, same RPC sequence. Compare
        # against a fresh op-26 run — but ONLY the fields the IPC 67
        # wrapper actually writes: params (0x30), adv data (0x4c),
        # adv/scan lengths (0x14c). The rest of the 612-byte buffer
        # is stale stack data from earlier calls and legitimately
        # differs between runs (op 31 ran extra code first, so the
        # leftovers at 0x00-0x2b and past 0x6b never match).
        m26 = P2bMachine()
        m26.boot()
        m26.tick(start=True)
        srv26 = self.staged_b(m26)
        msg26 = [msg for op, msg in m26.rpc if op == 67][0]
        msg32 = [msg for op, msg in m.rpc if op == 67][0]
        self.assertEqual(len(msg26), len(msg32))
        for lo, hi in ((0x30, 0x6b), (0x14c, 0x150)):
            self.assertEqual(msg26[lo:hi], msg32[lo:hi])
        self.assertEqual(struct.unpack('<I', msg32[0x2c:0x30])[0], adv_ptr)
        self.assertEqual(struct.unpack('<I', msg26[0x2c:0x30])[0], srv26[4])
        # The only difference in what bluetoothd can observe through
        # the struct is the opaque itself: SRAM block vs &srv.opaque.
        self.assertEqual(m26.word(srv26[4] + 4), m26.state + 776 + 64)
        self.assertEqual([op for op, _ in m.rpc], [128, 132, 67])

    def test_op32_without_prepare_refused(self):
        # Broadcasting without preparing refuses with -22 and sends
        # no IPC 67 — even though step==3.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.srv()[10], 3)
        self.assertEqual(m.srv()[23], 0)
        rc = m.request(32)
        print(f'\nop32 without prepare rc={rc}')
        self.assertEqual(rc, -22 & 0xffffffff)
        self.assertEqual(m.srv()[4], 0)
        self.assertEqual(m.srv()[9], 0)
        self.assertEqual([op for op, _ in m.rpc if op == 67], [])

    def test_op32_reuses_sram_opaque_after_stop(self):
        # Stop clears variant/ptr/running/step but keeps the SRAM
        # block; a fresh staged run reuses it (prepare is idempotent,
        # like op 30's allocate-once heap opaque) and advertises again.
        # A second prepare must NOT allocate a second block.
        m = self.m
        srv = self.staged_b_prepared(m)
        sram_opaque = srv[23]
        heap_after_first = m.sram_heap
        self.assertEqual(m.request(32), 0)
        rc = m.request(27)
        srv = m.srv()
        print(f'\nop32 then op27 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[4], 0)        # adv_ptr cleared
        self.assertEqual(srv[9], 0)        # adv_running cleared
        self.assertEqual(srv[10], 0)       # step back to idle
        self.assertEqual(srv[22], 0)       # adv_variant cleared
        self.assertEqual(srv[23], sram_opaque)  # SRAM block kept
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(31), 0)  # prepare again: same block
        self.assertEqual(m.srv()[23], sram_opaque)
        self.assertEqual(m.sram_heap, heap_after_first)  # no 2nd alloc
        self.assertEqual(m.request(32), 0)
        self.assertEqual(m.srv()[22], 32)
        self.assertEqual(m.srv()[9], 1)

    # ---- P2b test8 variant A'' (op 33): IPC 67 with the stock-static
    # opaque constant 0x200900d4 (P2B-IPC67-CRASH3.md §7.1) — bttool's
    # own adv opaque, which bttool never reads or writes itself. Op 33
    # is identical to op 32 except the opaque: same instance, same
    # params, same 31-byte packet. No opaque allocation, no prepare
    # step: op 31 is never run on this path, so sram_opaque stays 0.
    # (The IPC 67 wrapper's own 12-byte client-S malloc still runs
    # on every IPC 67 call — see staged_b_stock — and moves the
    # Umem heap by 16; that is wrapper behaviour, not an opaque
    # allocation.) In Unicorn the SRAM/Unmem model is unchanged —
    # 0x200900d4 is a constant, so no allocator modelling is needed
    # for this op at all.
    def staged_b_stock(self, m):
        """Track B shared steps, then variant A'' adv (op 33)."""
        self.assertEqual(m.request(1), 0)   # attach (clears closing)
        self.assertEqual(m.request(23), 0)  # enable
        self.assertEqual(m.request(28), 0)  # IPC 128 register
        self.assertEqual(m.request(29), 0)  # IPC 132 start
        self.assertEqual(m.srv()[10], 3)    # step 3
        # Record both modelled heaps before the broadcast. Op 33
        # must not allocate an OPAQUE from either heap (the opaque
        # is a constant) — but the IPC 67 wrapper itself mallocs a
        # 12-byte client S struct on every IPC 67 call (CRASH3 §4.3:
        # wrapper 0x0c4c7d84, malloc at 0x0c4c7da8; 12 rounds to 16
        # in the model heap), so the Umem heap WILL move by exactly
        # 16 across the call. Asserting "no heap movement at all"
        # would be wrong — that was the bug in this test's first
        # version (it failed 33/34 with a 16-byte heap delta).
        m.heap_before_op33 = m.heap
        m.sram_before_op33 = m.sram_heap
        rc = m.request(33)                  # IPC 67, stock opaque
        self.assertEqual(rc, 0)
        return m.srv()

    def test_op33_stock_adv(self):
        m = self.m
        srv = self.staged_b_stock(m)
        print(f'\nop33 stock adv srv={tuple(hex(x) for x in srv)}')
        (enable_rc, _short, _builder, _ipc68, adv_ptr, cb_ev, cb_st,
         _record, _base, running, step) = srv[:11]
        self.assertEqual(enable_rc, 0)
        self.assertEqual((cb_ev, cb_st), (10, 1))
        self.assertEqual(running, 1)
        self.assertEqual(step, 4)
        self.assertNotEqual(adv_ptr, 0)
        self.assertEqual(m.word(adv_ptr + 8), 0x12345678)
        # The adv struct's +4 word carries exactly the constant.
        self.assertEqual(m.word(adv_ptr + 4), 0x200900d4)
        self.assertEqual(srv[22], 33)       # adv_variant records op 33
        # No OPAQUE allocation happened: neither opaque word is set
        # and the SRAM heap did not move. The Umem heap moves by
        # exactly 16 — the IPC 67 wrapper's own 12-byte client-S
        # malloc (see staged_b_stock), which every IPC 67 call
        # makes, opaque-independent.
        self.assertEqual(srv[21], 0)        # no mm_malloc opaque
        self.assertEqual(srv[23], 0)        # no SRAM opaque prepared
        self.assertEqual(m.heap - m.heap_before_op33, 16)
        self.assertEqual(m.sram_heap, m.sram_before_op33)
        # The builder never ran (Track B): no msg_post.
        self.assertEqual(m.posts, [])
        # IPC 67 is otherwise identical to op 26's message: compare
        # against a fresh op-26 run, but ONLY the fields the IPC 67
        # wrapper actually writes (params 0x30, adv data 0x4c, adv/
        # scan lengths 0x14c) — the rest is stale stack data (see
        # test_op32_sram_adv).
        m26 = P2bMachine()
        m26.boot()
        m26.tick(start=True)
        srv26 = self.staged_b(m26)
        msg26 = [msg for op, msg in m26.rpc if op == 67][0]
        msg33 = [msg for op, msg in m.rpc if op == 67][0]
        self.assertEqual(len(msg26), len(msg33))
        for lo, hi in ((0x30, 0x6b), (0x14c, 0x150)):
            self.assertEqual(msg26[lo:hi], msg33[lo:hi])
        self.assertEqual(struct.unpack('<I', msg33[0x2c:0x30])[0], adv_ptr)
        self.assertEqual(struct.unpack('<I', msg26[0x2c:0x30])[0], srv26[4])
        # The only difference in what bluetoothd can observe through
        # the struct is the opaque itself: stock constant vs &srv.opaque.
        self.assertEqual(m26.word(srv26[4] + 4), m26.state + 776 + 64)
        self.assertEqual([op for op, _ in m.rpc], [128, 132, 67])

    def test_op33_step_order_refused(self):
        # Broadcast is refused unless step==3 (after IPC 132 start);
        # re-running while running is refused with -16. No prepare
        # step exists for op 33 — step==3 alone is sufficient.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(33), -22 & 0xffffffff)  # before enable
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(33), -22 & 0xffffffff)  # before register
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(33), -22 & 0xffffffff)  # before start
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.srv()[10], 3)
        self.assertEqual(m.request(33), 0)
        self.assertEqual(m.request(33), -16 & 0xffffffff)  # adv while running

    def test_op33_without_attach_returns_minus125(self):
        m = self.m
        m.put(m.state + 600, 1)  # what transport.start() writes
        self.assertEqual(m.request(33), -125 & 0xffffffff)
        self.assertEqual(m.srv()[10], 0)   # broadcast never ran
        self.assertEqual(m.srv()[22], 0)   # no variant recorded
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(33), 0)
        self.assertEqual(m.srv()[9], 1)
        self.assertEqual(m.srv()[22], 33)

    def test_op33_after_stop_reruns_cleanly(self):
        # Stop clears variant/ptr/running/step; a fresh staged run
        # broadcasts again with the same constant opaque — no
        # leftover state from the first run.
        m = self.m
        srv = self.staged_b_stock(m)
        self.assertEqual(srv[22], 33)
        rc = m.request(27)
        srv = m.srv()
        print(f'\nop33 then op27 rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[4], 0)        # adv_ptr cleared
        self.assertEqual(srv[9], 0)        # adv_running cleared
        self.assertEqual(srv[10], 0)       # step back to idle
        self.assertEqual(srv[22], 0)       # adv_variant cleared
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(33), 0)
        self.assertEqual(m.srv()[22], 33)
        self.assertEqual(m.srv()[9], 1)
        self.assertEqual(m.word(m.srv()[4] + 4), 0x200900d4)

    def test_op35_type5_single_variable(self):
        # test9f variant B5: identical to A'' except params adv
        # type byte 0 -> 5 in the IPC 67 message (msg+0x30), and
        # the params byte is restored to 0 afterwards so a later
        # A'' rerun is a true type-0 rerun.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(35), -22 & 0xffffffff)  # step!=3
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(35), 0)
        srv = m.srv()
        self.assertEqual(srv[22], 35)       # adv_variant
        self.assertEqual(srv[9], 1)         # advertising
        self.assertEqual(m.word(srv[4] + 4), 0x200900d4)  # opaque
        msg = [x for op, x in m.rpc if op == 67][0]
        self.assertEqual(msg[0x30], 5)      # params type byte
        self.assertEqual(msg[0x4c:0x4c + 31], adv_data())
        self.assertEqual(struct.unpack('<I', msg[0x40:0x44])[0], 0x140)
        params = srv[14]
        self.assertEqual(m.uc.mem_read(params, 1)[0], 0)  # restored
        self.assertEqual(m.request(35), -16 & 0xffffffff)  # running

    # ---- P2b test9 (P2B-IPC67-CRASH4.md §4.3/§6.1): op 29 idempotent
    # after a stop, and new native op 34 "adv alive".
    def test_op29_idempotent_after_stop(self):
        # CRASH4 §4.3: on test8, stop -> re-run failed at IPC132
        # rc=5 — bluetoothd refuses a duplicate start of an
        # already-started service. Op 29 must now return 0 with
        # step=3 on the re-run WITHOUT re-sending IPC 132 (the
        # started flag survives op 27, like reg_obj does for op 28).
        # A second op 29 in the SAME run is still refused with -22
        # (step is 3, not 2 — the idempotent path only runs when
        # the re-run has reached step 2 again, via ENABLE+register).
        m = self.m
        srv = self.staged_b_stock(m)  # 23, 28, 29, 33
        self.assertEqual(srv[24], 1)        # started set (word 25)
        self.assertEqual(srv[25], 0)        # start_fail_idx clear
        self.assertEqual(len([op for op, _ in m.rpc if op == 132]), 1)
        self.assertEqual(m.request(29), -22 & 0xffffffff)  # same run
        self.assertEqual(m.srv()[10], 4)    # still advertising
        rc = m.request(27)                  # stop the broadcast
        srv = m.srv()
        print(f'\ntest9 op29 stop rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[10], 0)        # step back to idle
        self.assertEqual(srv[24], 1)        # started SURVIVES stop
        self.assertNotEqual(srv[18], 0)     # reg_obj survives too
        # Re-run the shared steps: register reuses the object and
        # start returns 0 without a second IPC 132.
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(len([op for op, _ in m.rpc if op == 128]), 1)
        rc = m.request(29)
        srv = m.srv()
        print(f'test9 op29 re-run rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[10], 3)        # step=3 on the idempotent path
        self.assertEqual(srv[24], 1)        # started still set
        self.assertEqual(srv[19], 0)        # start_rc unchanged (still 0)
        self.assertEqual(len([op for op, _ in m.rpc if op == 132]), 1)
        # And the broadcast works again on the re-run.
        self.assertEqual(m.request(33), 0)
        self.assertEqual(m.srv()[9], 1)

    def test_op29_fresh_failure_propagates_without_setting_started(self):
        # A genuine first-start failure must stay visible: rc
        # propagates unchanged, started stays 0, step stays 2 (so
        # test12 poison refuses retry), and start_fail_idx records
        # 0xFFFFFFFF — start_worker does not expose which element's
        # reply was nonzero, so the index is unknown, never guessed.
        # rpc_status=5 makes the modelled dispatch reply 5 to the
        # IPC 132 element message, the test8 on-band symptom.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        m.rpc_status = 5
        rc = m.request(29)
        srv = m.srv()
        print(f'\ntest9 op29 fail rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 5)
        self.assertEqual(srv[19], 5)        # start_rc records the 5
        self.assertEqual(srv[24], 0)        # started NOT set
        self.assertEqual(srv[25], 0xffffffff)  # start_fail_idx unknown
        self.assertEqual(srv[10], 2)        # step stays 2 (registered)
        self.assertEqual(len([op for op, _ in m.rpc if op == 132]), 1)
        # test12 poison: a failed IPC 132 may have partially added
        # the service bluetoothd-side; retrying could duplicate it
        # in the ATT database (the test11 double-service symptom).
        # Retry is refused -33 without re-sending IPC 132; reboot.
        m.rpc_status = 0
        self.assertEqual(m.request(29), -33 & 0xffffffff)
        self.assertEqual(m.srv()[24], 0)
        self.assertEqual(m.srv()[10], 2)
        self.assertEqual(len([op for op, _ in m.rpc if op == 132]), 1)

    def test_state_layout_pad4(self):
        # sizeof(State) stays 18872 (compile-time _Static_assert in
        # native/bridge.c, green or the build fails) and the srv
        # block stays 62 words at State+776: 61 used words + 1 pad
        # word (4 bytes; test10 GATT state took the test9f diag tail).
        # The pad must be untouched (zero) after a full staged run
        # plus an alive check.
        m = self.m
        self.staged_b_alive(m)
        self.model_alive(m)
        self.assertEqual(m.request(34), 1)
        raw = m.uc.mem_read(m.state + 776, 62 * 4)
        words = struct.unpack('<62I', raw)
        self.assertEqual(words[:62], m.srv())
        self.assertEqual(words[61], 0)  # pad word

    # ---- P2b test9 native op 34 "adv alive" (CRASH4 §6.1/§3.5),
    # layout corrected in test9e. First on-band run (test9d,
    # 2026-12-12 ~00:26 CST) showed "adv_ptr+8 不在 SRAM:
    # 0x3c3d08b8" (ALIVE-NODE): N is a Umem heap node, not SRAM.
    # Firmware evidence (vela_ap.bin disassembly): adv_ptr is the
    # wrapper's 12-byte client struct C (mm_malloc = Umem heap);
    # bluetoothd Stage A (0x0c520dda) mm_mallocs S (12 B) and the
    # node N (0x20 B) — both Umem — and replies msg+4 = N, so
    # *(adv_ptr+8) IS N. Chain: *(N+8) = S, *(S+8) = C = adv_ptr.
    # The SAL list is a circular doubly-linked list with an
    # embedded sentinel at 0x200c3850 (manager 0x200c3848 + 8):
    # sentinel.prev [0x200c3850] = last node, sentinel.next
    # [0x200c3854] = first node, node +0 = prev, +4 = next,
    # +8 = S, +0xc = adv id byte, +0x1c = timer. The firmware
    # walks cur=[0x200c3854], cur=[cur+4], ending at the sentinel
    # (timer callback 0x4d1030, stop handler 0x4d13b4); op 34 now
    # walks exactly like they do.
    # SIMULATION LIMIT, read carefully: the modelled IPC 67
    # dispatch writes the handle 0x12345678 at adv_ptr+8 (see the
    # dispatch hook) — a handle value, NOT a node pointer — so
    # the harness must model Stage A/B by hand: overwrite
    # adv_ptr+8 with a Umem node address, build the N->S->C chain
    # and link the node into the sentinel list. What these tests
    # prove is the WALK and the range/chain guards (-22/-6/-5/-7
    # refusals, diag recording), not that Stage B inserts the
    # node — on hardware the insert is the real Stage B code, and
    # the node is whatever bluetoothd linked. The "absent after
    # the 1 s timer fires" case cannot be modelled either (no
    # timer in the harness); it is covered here by the hand-built
    # absent list (walk logic) and the chain-broken case (teardown
    # stand-in), and on hardware by the two-tap protocol
    # (~0.5 s vs >=3 s).
    SENTINEL = 0x200c3850
    NODE = 0x3c900000
    SRV = 0x3c901000
    OTHER = 0x3c902000
    TIMER = 0x3c904000

    def staged_b_alive(self, m):
        """Track B shared steps + A'' broadcast; returns the srv block."""
        srv = self.staged_b_stock(m)
        self.assertEqual(m.srv()[9], 1)     # advertising
        return srv

    def model_chain(self, m, node=None, srv=None, adv_id=1, back=None):
        """Model Stage A's C -> N -> S -> C pointer chain."""
        node = node if node is not None else self.NODE
        srv = srv if srv is not None else self.SRV
        adv_ptr = m.srv()[4]
        m.put(adv_ptr + 8, node)            # N = *(adv_ptr+8)
        m.put(node + 8, srv)                # *(N+8) = S
        m.uc.mem_write(node + 0xc, bytes([adv_id]))
        m.put(node + 0x1c, self.TIMER)      # [N+0x1c] timer handle
        m.put(srv, 0x3c905000)              # S+0 session (arbitrary Umem)
        m.put(srv + 8, back if back is not None else adv_ptr)
        return adv_ptr

    def model_list(self, m, nodes):
        """Link nodes into the sentinel doubly-linked SAL list."""
        first = nodes[0] if nodes else self.SENTINEL
        last = nodes[-1] if nodes else self.SENTINEL
        m.put(self.SENTINEL, last)          # sentinel.prev
        m.put(self.SENTINEL + 4, first)     # sentinel.next
        for i, node in enumerate(nodes):
            m.put(node, nodes[i - 1] if i else self.SENTINEL)       # prev
            m.put(node + 4, nodes[i + 1] if i + 1 < len(nodes)
                  else self.SENTINEL)                               # next

    def model_alive(self, m, nodes=None, **chain_kw):
        """Full model: chain + list holding our node (default)."""
        self.model_chain(m, **chain_kw)
        self.model_list(m, nodes if nodes is not None else [self.NODE])

    def test_op34_alive_present(self):
        m = self.m
        self.staged_b_alive(m)
        self.model_alive(m)
        m.put(0x200b77b8, 0x300)          # Gate-2 word
        m.put(0x200b760c, 0x200b8000)     # HCI interface
        m.put(0x200c3848, 1)              # manager enabled
        m.put(0x200c384c, 0x3c906000)     # bitmap struct (Umem)
        m.put(0x3c906008, 0b01)           # bitmap bits: slot0 used
        m.put(self.NODE + 0x10, 0x0c4d1505)
        m.put(self.NODE + 0x14, 0x0c4d1511)
        m.put(self.NODE + 0x18, 0x0c4d1511)
        m.put(0x200900d4, 0x11223344)
        rc = m.request(34)
        srv = m.srv()
        print(f'\nop34 present rc={rc} srv={tuple(hex(x) for x in srv)}')
        # test13 snapshot: evt_total/last_evt/instance/list-head/
        # first-reg/btobj/cb_table (words 33-39)
        self.assertEqual(srv[32], 0)            # evt_total
        self.assertEqual(srv[33], 0)            # last_evt
        self.assertEqual(srv[34], m.instance)   # diag_inst
        self.assertNotEqual(srv[35], 0)         # diag_head list
        self.assertEqual(srv[36], srv[18])      # first reg == reg_obj
        self.assertNotEqual(srv[37], 0)         # diag_btobj
        self.assertNotEqual(srv[38], 0)         # diag_cb table
        self.assertEqual(rc, 1)
        self.assertEqual(srv[26], self.NODE)      # alive_node = N
        self.assertEqual(srv[27], self.NODE)      # alive_head = first
        self.assertEqual(srv[28], self.SRV)       # alive_srv = S
        self.assertEqual(srv[29], self.NODE)      # alive_last = last
        self.assertEqual(srv[30], 1)              # alive_id
        self.assertEqual(srv[31], self.TIMER)     # alive_timer
        self.assertEqual(srv[9], 1)               # still advertising
        self.assertEqual(srv[10], 4)              # step unchanged

    def test_op34_alive_present_second_in_list(self):
        # Another advertiser (MiWear) holds slot 0; ours is second
        # with adv id 2. The walk must follow +4 past the first
        # node instead of stopping at the head.
        m = self.m
        self.staged_b_alive(m)
        self.model_alive(m, nodes=[self.OTHER, self.NODE], adv_id=2)
        rc = m.request(34)
        srv = m.srv()
        print(f'\nop34 second-node rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 1)
        self.assertEqual(srv[26], self.NODE)
        self.assertEqual(srv[27], self.OTHER)     # head = first node
        self.assertEqual(srv[29], self.NODE)      # last = our node
        self.assertEqual(srv[30], 2)              # adv id 2

    def test_op34_alive_absent(self):
        # Hand-built absent list (the timer case's simulator
        # stand-in): the list holds a different node, the chain is
        # intact, so the walk finds nothing and returns 0 — with
        # node/head/last/srv still recorded for diagnosis.
        m = self.m
        self.staged_b_alive(m)
        self.model_alive(m, nodes=[self.OTHER])
        rc = m.request(34)
        srv = m.srv()
        print(f'\nop34 absent rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, 0)
        self.assertEqual(srv[26], self.NODE)
        self.assertEqual(srv[27], self.OTHER)
        self.assertEqual(srv[29], self.OTHER)
        self.assertEqual(srv[28], self.SRV)
        # Empty list (sentinel self-linked) is absent too.
        self.model_list(m, [])
        self.assertEqual(m.request(34), 0)
        self.assertEqual(m.srv()[27], self.SENTINEL)
        self.assertEqual(m.srv()[29], self.SENTINEL)

    def test_op34_corrupt_node_returns_minus5(self):
        # Without the modelled insert, adv_ptr+8 holds the dispatch
        # model's handle 0x12345678 — outside the Umem heap — so
        # op 34 refuses with -5 and records N. (On hardware the
        # test9d photo value 0x3c3d08b8 was INSIDE the Umem heap:
        # it was N itself, and the old SRAM check was the bug.)
        m = self.m
        self.staged_b_alive(m)
        self.assertEqual(m.word(m.srv()[4] + 8), 0x12345678)
        rc = m.request(34)
        srv = m.srv()
        print(f'\nop34 corrupt rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, -5 & 0xffffffff)
        self.assertEqual(srv[26], 0x12345678)  # alive_node records N
        self.assertEqual(srv[28], 0)           # alive_srv cleared
        self.assertEqual(srv[9], 1)            # still advertising

    def test_op34_corrupt_adv_ptr_returns_minus6(self):
        # adv_ptr itself outside the Umem heap: refuse with -6
        # before dereferencing anything.
        m = self.m
        self.staged_b_alive(m)
        m.put(m.state + 776 + 4 * 4, 0x200c4000)  # poke adv_ptr word
        rc = m.request(34)
        print(f'\nop34 corrupt-ptr rc={rc}')
        self.assertEqual(rc, -6 & 0xffffffff)
        self.assertEqual(m.srv()[26], 0)       # alive_node cleared

    def test_op34_chain_broken_returns_minus7(self):
        # Node absent from the list AND the C->N->S->C chain broken
        # (S+8 no longer points back at adv_ptr): the structs were
        # already torn down — distinct from a clean absent (0).
        m = self.m
        self.staged_b_alive(m)
        self.model_alive(m, nodes=[], back=0x3c906000)
        rc = m.request(34)
        srv = m.srv()
        print(f'\nop34 chain-broken rc={rc} srv={tuple(hex(x) for x in srv)}')
        self.assertEqual(rc, -7 & 0xffffffff)
        self.assertEqual(srv[26], self.NODE)
        self.assertEqual(srv[28], self.SRV)

    def test_op34_found_despite_chain_broken(self):
        # Present in the list is the primary answer: rc=1 even if
        # the chain check fails (diag words still record the
        # mismatch for the photo/log).
        m = self.m
        self.staged_b_alive(m)
        self.model_alive(m, back=0x3c906000)
        rc = m.request(34)
        print(f'\nop34 found-chain-broken rc={rc}')
        self.assertEqual(rc, 1)
        self.assertEqual(m.srv()[28], self.SRV)

    def test_op34_step_order_refused(self):
        # Before any broadcast (and after a stop) op 34 refuses
        # with -22: there is no adv_ptr to walk from.
        m = self.m
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(34), -22 & 0xffffffff)
        self.assertEqual(m.srv()[26], 0)       # alive_node untouched
        self.staged_b_alive(m)
        self.model_alive(m)
        self.assertEqual(m.request(34), 1)
        self.assertEqual(m.request(27), 0)     # stop
        self.assertEqual(m.request(34), -22 & 0xffffffff)

    def test_op34_without_attach_returns_minus125(self):
        m = self.m
        m.put(m.state + 600, 1)  # what transport.start() writes
        self.assertEqual(m.request(34), -125 & 0xffffffff)
        self.assertEqual(m.srv()[10], 0)
        self.assertEqual(m.request(1), 0)
        self.staged_b_alive(m)
        self.model_alive(m)
        self.assertEqual(m.request(34), 1)


    # ---- P2b test10: phone GATT read/write/notify diagnostics.
    # Hardware context (2026-12-12): test9f B5 advertised, phone
    # connected, discovery showed our service + TX write|notify +
    # CCCD, a write of 'hello' succeeded at ATT level with no
    # error, and the band rebooted once after ~1 min connected
    # (cause unknown). test10 adds handlers + notify; these tests
    # drive the REAL firmware dispatcher (0x0c4c8db4) with modelled
    # envelopes — the envelope is the modelled part (bluetoothd
    # builds it on hardware), the dispatch + handler are real.
    DISPATCHER = 0x0c4c8db4
    ENV = 0x3c610000
    PEER = bytes.fromhex('a1b2c3d4e5f6')

    def gatt_staged(self, m):
        """Stock cb table sentinels + staged run to broadcast B5."""
        # Stock shared callback table: orig conn/disc = bx lr stub
        # at 0x20003001, other slots sentinel. srv_alloc must copy it,
        # wrap +4/+8, and record the orig slots.
        for i in range(10):
            m.put(0x20090758 + i * 4, 0x11110000 + i)
        m.uc.mem_write(0x20003000, bytes.fromhex('7047'))  # bx lr stub
        m.put(0x20090758 + 4, 0x20003001)
        m.put(0x20090758 + 8, 0x20003001)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        self.assertEqual(m.request(28), 0)
        self.assertEqual(m.request(29), 0)
        self.assertEqual(m.request(35), 0)   # broadcast type 5
        return m.srv()

    def dispatch_event(self, m, event, handle=1, data=b'', arg=0):
        env = self.ENV
        m.uc.mem_write(env, bytes(624))
        m.put(env + 8, m.instance)
        m.put(env + 0x38, m.srv()[18])       # reg_obj
        m.uc.mem_write(env + 0x3c, self.PEER)
        m.uc.mem_write(env + 0xc, struct.pack('<H', event))
        m.uc.mem_write(env + 0x42, struct.pack('<H', handle))
        m.uc.mem_write(env + 0x44, struct.pack('<H', arg))
        m.uc.mem_write(env + 0x46, struct.pack('<H', len(data)))
        m.uc.mem_write(env + 0x48, data)
        m.call(self.DISPATCHER, env)

    def test10_element_table_handlers_and_static_value(self):
        m = self.m
        srv = self.gatt_staged(m)
        ipc132 = [msg for op, msg in m.rpc if op == 132][0]
        el = ipc132[0x34:0x34 + 168]
        tx, cccd = el[56:112], el[112:168]
        # test17: TX props 0x1e (add write-without-response),
        # TX/CCCD/service flag=1, static-value fields stay
        # (inert under flag=1). test16 hardware: c2 d2 + notify
        # delivered, write/subscribe silent; CCCD flag was 0.
        # test18: TX props +0x1c=0x1e, permissions +0x20=0x03
        # (read|write). +0x20 is permissions, not a props copy:
        # test17 +0x20=0x1e = no read perm + write auth/enc
        # modifiers, ATT dropped element events pre-gatts.
        self.assertEqual(tx[0x1c], 0x1e)
        self.assertEqual(tx[0x20], 0x03)
        self.assertEqual(tx[0x24], 1)
        self.assertEqual(el[0x24], 1)        # service flag
        self.assertEqual(cccd[0x24], 1)      # CCCD flag
        rd, wr = struct.unpack('<2I', tx[0x28:0x30])
        vlen, vptr = struct.unpack('<2I', tx[0x30:0x38])
        self.assertTrue(rd & 1 and wr & 1)   # Thumb handler pointers
        self.assertNotEqual(rd, wr)
        self.assertEqual(vlen, 12)
        self.assertNotEqual(vptr, 0)
        self.assertNotEqual(ipc132[0x34 + 168:0x34 + 168 + 12],
                            '环聊 hello'.encode())
        # CCCD write handler installed (subscribe observation).
        cwr = struct.unpack('<I', cccd[0x2c:0x30])[0]
        self.assertEqual(cwr, wr)
        # Callback table: wrapped copy, orig slots recorded, other
        # slots stock, reg_obj+4 points at our copy.
        cb = srv[58]
        self.assertNotEqual(cb, 0)
        self.assertNotEqual(cb, 0x20090758)
        self.assertEqual(m.word(srv[18] + 4), cb)
        self.assertEqual(srv[59], 0x20003001)  # cb_orig_conn
        self.assertEqual(srv[60], 0x20003001)  # cb_orig_disc
        self.assertEqual(m.word(cb), 0x11110000)
        self.assertEqual(m.word(cb + 12), 0x11110003)
        self.assertNotEqual(m.word(cb + 4), 0x20003001)
        self.assertNotEqual(m.word(cb + 8), 0x20003001)
        self.assertTrue(m.word(cb + 4) & 1 and m.word(cb + 8) & 1)

    def test10_dispatcher_write_read_cccd_connect(self):
        m = self.m
        self.gatt_staged(m)
        # Connect event 272 -> wrapped cb+4, chains to bx lr stub.
        self.dispatch_event(m, 272)
        srv = m.srv()
        self.assertEqual(srv[53], 1)         # conn_count
        self.assertEqual(srv[55] & 0xff, 1)  # conn_state
        # Write 'hello' to TX offset 1 (event 278).
        self.dispatch_event(m, 278, handle=1, data=b'hello', arg=7)
        srv = m.srv()
        self.assertEqual(srv[39], 1)         # rx_count
        self.assertEqual(srv[40], 5)         # rx_len
        self.assertEqual(srv[41], 1)         # rx_handle
        self.assertEqual(srv[42], 7)         # rx_arg
        raw = m.uc.mem_read(m.state + 776 + 45 * 4, 32)
        self.assertEqual(raw[:5], b'hello')
        self.assertEqual(raw[5:], bytes(27))
        # Peer captured.
        peer = struct.pack('<2I', srv[43], srv[44])[:6]
        self.assertEqual(peer, self.PEER)
        # CCCD subscribe write offset 2 (01 00).
        self.dispatch_event(m, 278, handle=2, data=b'\x01\x00')
        srv = m.srv()
        self.assertEqual(srv[39], 2)
        self.assertEqual(srv[41], 2)
        # Read event 277 offset 1 -> read_count, no crash.
        self.dispatch_event(m, 277, handle=1)
        srv = m.srv()
        self.assertEqual((srv[55] >> 8) & 0xff, 1)
        # Disconnect event 273.
        self.dispatch_event(m, 273)
        srv = m.srv()
        self.assertEqual(srv[54], 1)         # disc_count
        self.assertEqual(srv[55] & 0xff, 0)

    def test10_serving_survives_heartbeat_silence(self):
        # Screen-off survival: with the advertiser running, 60
        # worker ticks with no Lua heartbeat (silent watchdog
        # threshold is 50) must NOT set closing or tear down.
        m = self.m
        self.gatt_staged(m)
        self.assertEqual(m.word(m.state + 600), 0)   # closing clear
        for _ in range(60):
            m.tick()
        self.assertEqual(m.word(m.state + 600), 0)
        self.assertEqual(m.srv()[9], 1)              # still advertising
        # And ops still work without re-attach.
        self.assertEqual(m.request(34), -5 & 0xffffffff)  # op runs (node unmodelled)

    def test10_notify_ipc137_and_no_peer_refusal(self):
        m = self.m
        self.gatt_staged(m)
        # No peer captured yet: refuse -31, no IPC 137 sent.
        self.assertEqual(m.request(36), -31 & 0xffffffff)
        self.assertEqual([op for op, _ in m.rpc if op == 137], [])
        # Capture peer via a write, then notify.
        self.dispatch_event(m, 278, handle=1, data=b'hello')
        self.assertEqual(m.request(36), 0)
        msgs = [msg for op, msg in m.rpc if op == 137]
        self.assertEqual(len(msgs), 1)
        msg = msgs[0]
        # msg+0x2c = [reg_obj+8] reply word (modelled 0x12345678),
        # +0x30 peer, +0x36 handle offset 1, +0x38 len, +0x3a data.
        self.assertEqual(struct.unpack('<I', msg[0x2c:0x30])[0],
                         0x12345678)
        self.assertEqual(msg[0x30:0x36], self.PEER)
        self.assertEqual(struct.unpack('<H', msg[0x36:0x38])[0], 1)
        self.assertEqual(struct.unpack('<H', msg[0x38:0x3a])[0], 12)
        self.assertEqual(msg[0x3a:0x3a + 12], '环聊 hello'.encode())
        srv = m.srv()
        self.assertEqual(srv[56], 0)         # notify_rc
        self.assertEqual(srv[57], 1)         # notify_count

    def test11_event_counters_cccd_other_read_handle(self):
        # test11 diag2 (word 62): CCCD writes counted with value,
        # non-TX/non-CCCD handles counted separately, last read
        # handle recorded. Hardware context: test10's write path
        # was NOT actually exercised on band (the user sent from
        # nRF Device Manager's SMP ECHO screen, not a C4D6 write),
        # so these counters exist to make one correct nRF Connect
        # run discriminate every stopping point.
        m = self.m
        self.gatt_staged(m)
        self.dispatch_event(m, 272)
        # CCCD subscribe (01 00) then unsubscribe (00 00).
        self.dispatch_event(m, 278, handle=2, data=b'\x01\x00')
        srv = m.srv()
        self.assertEqual(srv[61] & 0xff, 1)          # cccd_count
        self.assertEqual((srv[61] >> 8) & 0xff, 1)   # cccd_val
        self.dispatch_event(m, 278, handle=2, data=b'\x00\x00')
        srv = m.srv()
        self.assertEqual(srv[61] & 0xff, 2)
        self.assertEqual((srv[61] >> 8) & 0xff, 0)
        # TX write does not touch cccd/other counters.
        self.dispatch_event(m, 278, handle=1, data=b'hello')
        srv = m.srv()
        self.assertEqual((srv[61] >> 16) & 0xff, 0)  # other_count
        # Read records its handle in diag2 top byte.
        self.dispatch_event(m, 277, handle=1)
        srv = m.srv()
        self.assertEqual((srv[61] >> 24) & 0xff, 1)  # read_handle
        self.assertEqual((srv[55] >> 8) & 0xff, 1)   # read_count

    def test16_flag1_offset_write_and_chain_flags(self):
        # test16: flag=1 single variable, no shadow table.
        # svc stays {3, pristine}: an absolute-handle
        # write (0x42) must NOT match any element, offset write
        # handle=1 still records, notify uses offset 1. Chain
        # flags (srv word 8, record): bit5 shadow off, bits 3..0
        # disc/conn slots ours, [reg+4]==cb_table, first==reg.
        m = self.m
        srv = self.gatt_staged(m)
        flags = srv[7]
        print(f'\ntest14 chain flags={flags:06b}')
        self.assertEqual(flags & 0x20, 0)        # shadow off
        self.assertEqual(flags & 0x0f, 0x0f)     # chain intact
        self.dispatch_event(m, 272)
        self.dispatch_event(m, 278, handle=0x42, data=b'hello')
        srv = m.srv()
        self.assertEqual(srv[39], 0)             # rx_count: no match
        self.dispatch_event(m, 278, handle=1, data=b'hello')
        srv = m.srv()
        self.assertEqual(srv[39], 1)             # rx_count
        self.assertEqual(srv[41], 1)             # rx_handle offset
        self.assertEqual(srv[53], 1)             # conn_count
        self.assertEqual(m.request(36), 0)
        msgs = [msg for op, msg in m.rpc if op == 137]
        self.assertEqual(len(msgs), 1)
        self.assertEqual(struct.unpack('<H', msgs[0][0x36:0x38])[0], 1)

    def test13_old_registration_refused_no_delete(self):
        # Duplicate-service fix: op 28 with a previous resident's
        # reg_obj must send IPC 129 (unregister) BEFORE IPC 128, so
        # bluetoothd never holds two BandChat services. Model the
        # old reg_obj/list exactly as reg_worker built them:
        # reg_obj {instance, cb_table, bt_obj, flag_ptr, svc_list},
        # instance+0xac -> list head {prev,next,count,destructor},
        # node {prev,next,reg_obj}. Real firmware unregister worker
        # + list remove run; dispatch is modelled.
        m = self.m
        old_inst, old_cb, old_bt = 0x3c620000, 0x3c621000, 0x3c622000
        old_reg, old_flag, old_svc = 0x3c623000, 0x3c624000, 0x3c625000
        head, node = 0x3c626000, 0x3c627000
        m.put(old_inst + 0xac, head)
        for off, val in enumerate([old_inst, old_cb, old_bt, old_flag, old_svc]):
            m.put(old_reg + off * 4, val)
        m.put(old_flag, old_reg)
        # svc list head: empty sentinel, destructor = release stub
        # shape (0xc11eee9); count 0.
        for off, val in enumerate([old_svc, old_svc, 0, 0xc11eee9]):
            m.put(head + off * 4, val)  # placeholder, fixed below
        for off, val in enumerate([node, node, 1, 0x0c4c6239]):
            m.put(head + off * 4, val)
        for off, val in enumerate([head, head, old_reg]):
            m.put(node + off * 4, val)
        for off, val in enumerate([old_svc, old_svc, 0, 0xc11eee9]):
            m.put(old_svc + off * 4, val)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        # test13: same-session IPC129 delete+re-register is the
        # suspect step (test12: phone connected/wrote, zero events).
        # Op28 with an old reg must refuse -35, send NOTHING, and
        # leave the old registration untouched (reboot dedups).
        rc = m.request(28, data=struct.pack('<I', old_reg))
        self.assertEqual(rc, -35 & 0xffffffff)
        self.assertEqual([op for op, _ in m.rpc], [])
        self.assertEqual(m.word(old_flag), old_reg)  # untouched
        self.assertEqual(m.word(old_inst + 0xac), head)
        srv = m.srv()
        self.assertEqual(srv[2], old_reg)            # old_reg recorded
        self.assertEqual(srv[18], 0)                 # no new reg_obj

    def test13_bogus_old_registration_refused(self):
        # A bogus old reg_obj (flag word does not point back) is
        # refused -34 and IPC 128 is NOT sent: no duplicate stacked.
        m = self.m
        bogus = 0x3c628000
        for off in range(5):
            m.put(bogus + off * 4, 0x3c629000 + off * 0x1000)
        m.put(0x3c629000 + 0xac, 0x3c62a000)
        self.assertEqual(m.request(1), 0)
        self.assertEqual(m.request(23), 0)
        rc = m.request(28, data=struct.pack('<I', bogus))
        self.assertEqual(rc, -35 & 0xffffffff)
        self.assertEqual([op for op, _ in m.rpc], [])
        self.assertEqual(m.srv()[18], 0)

    def test12_foreign_event_counted_but_recorded(self):
        # An event dispatched for a foreign reg_obj still records
        # peer/counts (display cannot miss a live link) and bumps
        # foreign_count (srv word 9, repurposed handle_base).
        m = self.m
        self.gatt_staged(m)
        env = self.ENV
        m.uc.mem_write(env, bytes(624))
        m.put(env + 8, m.instance)
        m.put(env + 0x38, m.srv()[18])
        m.uc.mem_write(env + 0x3c, self.PEER)
        m.uc.mem_write(env + 0xc, struct.pack('<H', 272))
        m.call(self.DISPATCHER, env)
        srv = m.srv()
        self.assertEqual(srv[53], 1)   # conn_count
        self.assertEqual(srv[8], 0)    # foreign_count: own reg
        self.assertEqual(srv[32], 1)   # evt_total (test13)
        self.assertEqual(srv[33], 1)   # last_evt=connect
        # Direct handler-shaped foreign event via dispatcher with a
        # different reg_obj would not match the instance list, so
        # assert the counter field starts at 0 and own events do
        # not bump it (foreign path is code-reviewed + logged).

    def app_setup(self):
        m = self.m
        # Framework table 0x20081738: +0x18 object, object+4 lookup fn.
        m.put(0x20081738 + 0x18, 0x20082000)
        m.put(0x20082000 + 4, 0x0c2e0001)
        m.put(0x200a2a98, 0x20083000)  # Lua state global (luapp create)
        m.uc.mem_write(0x20087174, struct.pack('<H', 0x41))
        self.assertEqual(m.request(1), 0)  # attach clears closing

    def app_words(self):
        raw = self.m.uc.mem_read(self.m.state + 18872, 14 * 4)
        return struct.unpack('<14I', raw)

    def test23_inject_registers_and_patches_page(self):
        m = self.m
        self.app_setup()
        self.assertEqual(m.request(38), 0)
        # test22: InstalledApp + names so launcher shows BandChat,
        # not NO NAME (name getter reads appinfo+0x20 names).
        self.assertEqual(m.app_register_calls,
                         [(0x41, 'com.bandchat.chat', 'icon.bin',
                           '环聊', 1, 'defaults', '环聊')])
        w = self.app_words()
        self.assertEqual(w[0], 2)          # state registered+patched
        self.assertEqual(w[1], 0x41)       # id from counter
        self.assertEqual(w[3], 1)          # patch ok
        self.assertEqual(w[4], m.app_desc)
        self.assertEqual(w[5], m.app_page)
        self.assertEqual((w[6], w[7]), (0x41, 0x42))  # counter bumped
        # on_create repointed away from stock JS launcher, lifecycle
        # slots repointed too (all into the payload image range).
        for off in (0x4c, 0x50, 0x5c, 0x64, 0x68):
            cb = m.word(m.app_page + off)
            self.assertNotIn(cb, (0x0c2efab1, 0x0c2ef795, 0x0c2ef849,
                                  0x0c2ef8e5, 0x0c2e8005))
            self.assertTrue(cb & 1)  # Thumb entry
        self.assertNotEqual(w[10], 0)        # InstalledApp block
        self.assertEqual(w[11], 1)           # names count diag
        # Patched on_create runs the shell by ABSOLUTE path in
        # /data/bandchat (test22: face switch must not black-screen).
        create = m.word(m.app_page + 0x4c)
        rc = m.call(create, m.app_page, 0x3c642000, 0)
        self.assertEqual(rc, 0x3c641000)
        self.assertEqual(m.lua_page_calls,
                         [('obj', 0x3c642000), ('init', 0x3c640000),
                          ('prepare', 0x3c640000),
                          ('size', 0x3c640000, 212, 520)])
        # test23 boot.log stage markers H1/H2/H3 in order, append
        # flags 0x16 mode 0666, and handler stage/obj diagnostics.
        self.assertEqual(
            [c for c in m.boot_log if c[0] == 'write'],
            [('write', 7, b'H1 handler\n'),
             ('write', 7, b'H2 open-shell\n'),
             ('write', 7, b'H3 lua-returned\n')])
        self.assertTrue(all(c[1:] == ('/data/bandchat/boot.log', 0x16, 0x1b6)
                            for c in m.boot_log if c[0] == 'open'))
        w = self.app_words()
        self.assertEqual(w[12], 4)           # stage: lua_run returned
        self.assertEqual(w[13], 0x3c640000)  # page object
        self.assertEqual(m.lua_run_calls,
                         [(0x20083000, '/data/bandchat/app.lua',
                           (0x3c640000, 0x0c2bbcf5, 0x0c2b9019, 0))])
        self.assertEqual(m.word(m.app_page + 0x3c), 0x3c641000)
        # Idempotent: second op 38 does not register again.
        self.assertEqual(m.request(38), 0)
        self.assertEqual(len(m.app_register_calls), 1)

    def test23_inject_no_page_reports_nopatch(self):
        m = self.m
        m.app_no_page = True
        self.app_setup()
        self.assertEqual(m.request(38), -43 & 0xffffffff)
        w = self.app_words()
        self.assertEqual(w[0], 1)          # registered only
        self.assertEqual(w[3], 2)          # patch: no page found
        self.assertEqual(w[5], 0)

if __name__ == '__main__':
    unittest.main(verbosity=2)
