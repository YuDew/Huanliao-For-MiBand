#!/usr/bin/env python3
"""q66 (Band 11, 4.100.211) Unicorn checks. Simulation only --
this is NOT hardware proof.

Runs real firmware bodies for the cache-maintenance entries the
loader/bridge depend on, verifying the q66 controller-selector
semantics (0 = 0x07ffa000, 1 = 0x07ffc000, else no-op) and the
interior no-arg entries listed in profile cache_sync. Also runs
the barrier leaf. Controllers are modelled as plain RAM.
"""
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path.home() / '.local/lib/python3.12/site-packages'))
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import UC_ARM_REG_R1, UC_ARM_REG_R2
from unicorn.arm_const import UC_ARM_REG_LR, UC_ARM_REG_PC, UC_ARM_REG_R0, UC_ARM_REG_SP

ROOT = Path(__file__).resolve().parents[1]
FW = (Path.home() / 'workspace/user/files/'
      '69F7AA0C-C7B1-4274-84F2-421498363B02-vela_ap_Mi11.bin').read_bytes()
BASE = 0x0C0C0000
RET = 0x20000000
STACK = 0x20100000
CTRL_A = 0x07FFA000
CTRL_B = 0x07FFC000
CLEAN = 0x0C940165
INVALIDATE = 0x0C0C1801
BARRIER = 0x0C0CE677
# Interior no-arg entries from tools/target-profile-q66.json cache_sync.
CLEAN_A = 0x0C940175
CLEAN_B = 0x0C94016B
INV_A = 0x0C0C181F
INV_B = 0x0C0C1807


class Machine:
    def __init__(self):
        uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
        self.uc = uc
        uc.mem_map(BASE, 0xC00000)
        uc.mem_write(BASE, FW[:0xC00000])
        uc.mem_map(0x20000000, 0x200000)
        uc.mem_map(0x07FFA000, 0x4000)
        uc.mem_write(RET, struct.pack('<H', 0xE7FE))  # b .
        uc.reg_write(UC_ARM_REG_SP, STACK)

    def word(self, addr):
        return struct.unpack('<I', self.uc.mem_read(addr, 4))[0]

    def set_word(self, addr, value):
        self.uc.mem_write(addr, struct.pack('<I', value))

    def call(self, entry, r0=0):
        self.uc.reg_write(UC_ARM_REG_R0, r0)
        self.uc.reg_write(UC_ARM_REG_LR, RET | 1)
        self.uc.emu_start(entry, RET, count=1000)
        return self.uc.reg_read(UC_ARM_REG_R0)


class Q66Cache(unittest.TestCase):
    def test_clean_selector(self):
        m = Machine()
        m.call(CLEAN, 0)
        self.assertEqual(m.word(CTRL_A + 0x34), 1)
        self.assertEqual(m.word(CTRL_B + 0x34), 0)
        m = Machine()
        m.call(CLEAN, 1)
        self.assertEqual(m.word(CTRL_B + 0x34), 1)
        self.assertEqual(m.word(CTRL_A + 0x34), 0)
        m = Machine()
        m.call(CLEAN, 7)  # out of range: no-op, returns 0
        self.assertEqual(m.word(CTRL_A + 0x34), 0)
        self.assertEqual(m.word(CTRL_B + 0x34), 0)

    def test_clean_interior_entries_ignore_r0(self):
        # NSH exec does not control r0; the loader uses these.
        m = Machine()
        m.call(CLEAN_A, 0x1234)
        self.assertEqual(m.word(CTRL_A + 0x34), 1)
        m.call(CLEAN_B, 0x1234)
        self.assertEqual(m.word(CTRL_B + 0x34), 1)

    def test_invalidate_selector(self):
        # Controller enabled ([ctrl]&1): writes +0x38 and clears +0.
        m = Machine()
        m.set_word(CTRL_A, 1)
        m.call(INVALIDATE, 0)
        self.assertEqual(m.word(CTRL_A + 0x38), 1)
        self.assertEqual(m.word(CTRL_A), 1)
        self.assertEqual(m.word(CTRL_B + 0x38), 0)
        # Controller disabled: writes +4 and sets +0.
        m = Machine()
        m.set_word(CTRL_B, 0)
        m.call(INVALIDATE, 1)
        self.assertEqual(m.word(CTRL_B + 4), 1)
        self.assertEqual(m.word(CTRL_B), 1)

    def test_invalidate_interior_entries_ignore_r0(self):
        m = Machine()
        m.set_word(CTRL_A, 1)
        m.set_word(CTRL_B, 1)
        m.call(INV_A, 0x1234)
        self.assertEqual(m.word(CTRL_A + 0x38), 1)
        m.call(INV_B, 0x1234)
        self.assertEqual(m.word(CTRL_B + 0x38), 1)

    def test_barrier_returns(self):
        m = Machine()
        m.call(BARRIER, 0x1234)  # dsb/isb/bx lr; must simply return


# register_widgets 0x0c6ae1a9: stub package at +0x0c, header slot
# app+0x3c (constructed 0), framework table 0x20084ec4, lookup via
# [[table+0x1c]+0x0c](package), total u16 at table+0x0e.
REG_WIDGETS = 0x0C6AE1A9
TABLE = 0x20084EC4
SUB = 0x20082000
APP = 0x20082200
PKG = 0x20082300
STUB = 0x20082400
DESC = 0x20082500
SUBIDS = 0x20082600
OUT = 0x20082700
ARENA = 0x20090000
APP_ID = 0x39
WSTUBS = {0x0C351724: 'malloc', 0x0C350D10: 'realloc',
          0x0C6E6F1A: 'hashmap', 0x0C34CD2C: 'free'}


class WidgetSim:
    def __init__(self):
        uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
        self.uc = uc
        uc.mem_map(BASE, 0xC00000)
        uc.mem_write(BASE, FW[:0xC00000])
        uc.mem_map(0x20000000, 0x200000)
        self.arena = ARENA
        self.realloc_ptrs = []
        w = lambda a, v: uc.mem_write(a, struct.pack('<I', v & 0xFFFFFFFF))
        self.w = w
        w(TABLE + 0x1C, SUB)
        tramp = 0x20082800
        uc.mem_write(tramp, struct.pack('<HHI', 0x4800, 0x4770, APP))
        w(SUB + 0x0C, tramp | 1)
        uc.mem_write(PKG, b'com.bandchat.chat\x00')
        w(APP + 0x3C, 0)  # q66: no flash callback in the slot
        bx = 0x20082900
        uc.mem_write(bx, struct.pack('<H', 0x4770))
        d = [APP_ID << 16, (APP_ID << 16) | 1, 0, 1, SUBIDS, 0,
             bx | 1, bx | 1, bx | 1, bx | 1, bx | 1, bx | 1, 0, 0]
        for i, v in enumerate(d):
            w(DESC + i * 4, v)
        w(STUB + 0x0C, PKG)
        w(OUT, DESC)
        uc.reg_write(UC_ARM_REG_SP, STACK)
        uc.mem_write(RET, struct.pack('<H', 0xE7FE))
        uc.hook_add(UC_HOOK_CODE, self.hook)

    def alloc(self, n):
        p = self.arena
        size = (max(n, 16) + 15) & ~15
        self.arena += size
        self.uc.mem_write(p, b'\x00' * size)
        return p

    def hook(self, uc, addr, size, _):
        kind = WSTUBS.get(addr)
        if not kind:
            return
        r0 = uc.reg_read(UC_ARM_REG_R0)
        if kind == 'malloc':
            uc.reg_write(UC_ARM_REG_R0, self.alloc(r0))
        elif kind == 'realloc':
            self.realloc_ptrs.append(r0)
            # Model realloc as in-place growth for the append case.
            uc.reg_write(UC_ARM_REG_R0, r0)
        elif kind == 'hashmap':
            uc.reg_write(UC_ARM_REG_R0, self.alloc(0x20))
        else:
            uc.reg_write(UC_ARM_REG_R0, 0)
        uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))

    def word(self, addr):
        return struct.unpack('<I', self.uc.mem_read(addr, 4))[0]

    def run(self):
        uc = self.uc
        uc.reg_write(UC_ARM_REG_R0, STUB)
        uc.reg_write(UC_ARM_REG_R1, OUT)
        uc.reg_write(UC_ARM_REG_R2, 1)
        uc.reg_write(UC_ARM_REG_LR, RET | 1)
        uc.emu_start(REG_WIDGETS, RET, count=10000)


class Q66WidgetRegister(unittest.TestCase):
    def test_fresh_register(self):
        sim = WidgetSim()
        sim.run()
        header = sim.word(APP + 0x3C)
        self.assertTrue(header)
        count = struct.unpack('<H', sim.uc.mem_read(header, 2))[0]
        self.assertEqual(count, 1)
        self.assertEqual(sim.word(header + 8), DESC)
        total = struct.unpack('<H', sim.uc.mem_read(TABLE + 0x0E, 2))[0]
        self.assertEqual(total, 1)
        self.assertEqual(sim.realloc_ptrs, [])

    def test_append_register_reallocs_header_not_flash(self):
        sim = WidgetSim()
        sim.run()
        header = sim.word(APP + 0x3C)
        sim.run()  # second registration appends via realloc(header)
        self.assertEqual(sim.realloc_ptrs, [header])
        count = struct.unpack('<H', sim.uc.mem_read(header, 2))[0]
        self.assertEqual(count, 2)
        total = struct.unpack('<H', sim.uc.mem_read(TABLE + 0x0E, 2))[0]
        # Firmware adds the NEW header count to total on append
        # (1 + 2 = 3), not just the appended count; bridge only
        # registers fresh (header 0), where total increments by 1.
        self.assertEqual(total, 3)


# start_worker 0x0c46bb21 (IPC139): packs the 56-byte source
# elements into 0x24-byte wire records. Dispatch 0x0c46abd8 and
# list-add 0x0c466514 and the memcpy veneer 0x0c7213f0 (which
# jumps to a low-RAM alias Unicorn does not model) are modelled.
START_WORKER = 0x0C46BB21
DISPATCH = 0x0C46ABD8
LIST_ADD = 0x0C466514
SRV_UUID = bytes.fromhex('d5c4b3a2f1e09d8cab47f6e5d4c3b2a1')
TX_UUID = bytes.fromhex('d6c4b3a2f1e09d8cab47f6e5d4c3b2a1')
CCCD_UUID = bytes.fromhex('0229000000001000800000805f9b34fb')


def element(off, typ, uuid, attr, props, perm, flag):
    e = bytearray(56)
    struct.pack_into('<H', e, 0, off)
    e[4] = typ
    e[8:24] = uuid
    e[0x18] = attr
    struct.pack_into('<H', e, 0x1C, props)
    struct.pack_into('<H', e, 0x20, perm)
    e[0x24] = flag
    struct.pack_into('<I', e, 0x28, 0x20083001)  # read handler
    struct.pack_into('<I', e, 0x2C, 0x20083011)  # write handler
    return bytes(e)


class Q66StartWorker(unittest.TestCase):
    def test_ipc139_packing(self):
        uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
        uc.mem_map(BASE, 0xC00000)
        uc.mem_write(BASE, FW[:0xC00000])
        uc.mem_map(0x20000000, 0x200000)
        captured = {}

        def hook(uc, addr, size, _):
            if addr == DISPATCH:
                msg = uc.reg_read(UC_ARM_REG_R1)
                captured['ipc'] = uc.reg_read(UC_ARM_REG_R2)
                captured['msg'] = bytes(uc.mem_read(msg, 0x2C4))
                uc.mem_write(msg + 0x0C, b'\x00')  # reply status ok
                uc.reg_write(UC_ARM_REG_R0, 0)
                uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))
            elif addr == 0x0C7213F0:  # memcpy veneer
                dst, src, n = (uc.reg_read(UC_ARM_REG_R0),
                               uc.reg_read(UC_ARM_REG_R1),
                               uc.reg_read(UC_ARM_REG_R2))
                uc.mem_write(dst, bytes(uc.mem_read(src, n)))
                uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))
            elif addr == LIST_ADD:
                captured['list_add'] = (uc.reg_read(UC_ARM_REG_R0),
                                        uc.reg_read(UC_ARM_REG_R1))
                uc.reg_write(UC_ARM_REG_R0, 0)
                uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))

        uc.hook_add(UC_HOOK_CODE, hook)
        instance, reg, svc, elems = 0x20084000, 0x20084100, 0x20084200, 0x20084300
        w = lambda a, v: uc.mem_write(a, struct.pack('<I', v))
        w(reg + 0, instance)
        w(reg + 8, 0x20084400)      # bluetoothd object
        w(reg + 0x10, 0x20084500)   # service list
        table = (element(0, 0x10, SRV_UUID, 0, 0, 0, 1)
                 + element(1, 0x10, TX_UUID, 3, 0x1E, 0x03, 1)
                 + element(2, 2, CCCD_UUID, 4, 0, 0x03, 1))
        uc.mem_write(elems, table)
        w(svc + 0, 3)
        w(svc + 4, elems)
        uc.mem_write(RET, struct.pack('<H', 0xE7FE))
        uc.reg_write(UC_ARM_REG_SP, STACK)
        uc.reg_write(UC_ARM_REG_R0, reg)
        uc.reg_write(UC_ARM_REG_R1, svc)
        uc.reg_write(UC_ARM_REG_LR, RET | 1)
        uc.emu_start(START_WORKER, RET, count=100000)
        self.assertEqual(uc.reg_read(UC_ARM_REG_R0), 0)
        self.assertEqual(captured['ipc'], 139)
        msg = captured['msg']
        # msg+0x3c bluetoothd object, +0x40 zero, +0x44 count,
        # wire records at +0x48 stride 0x24.
        self.assertEqual(struct.unpack_from('<I', msg, 0x3C)[0], 0x20084400)
        self.assertEqual(struct.unpack_from('<I', msg, 0x44)[0], 3)
        for i, (off, typ, uuid, attr, props, perm, flag) in enumerate([
                (0, 0x10, SRV_UUID, 0, 0, 0, 1),
                (1, 0x10, TX_UUID, 3, 0x1E, 0x03, 1),
                (2, 2, CCCD_UUID, 4, 0, 0x03, 1)]):
            rec = msg[0x48 + i * 0x24:0x48 + (i + 1) * 0x24]
            self.assertEqual(rec[0], typ)
            self.assertEqual(rec[4:20], uuid)
            self.assertEqual(struct.unpack_from('<H', rec, 0x14)[0], off)
            self.assertEqual(rec[0x16], attr)
            self.assertEqual(rec[0x17], flag)
            self.assertEqual(struct.unpack_from('<I', rec, 0x18)[0], props)
            self.assertEqual(struct.unpack_from('<I', rec, 0x1C)[0], perm)
        self.assertEqual(captured['list_add'], (0x20084500, svc))


if __name__ == '__main__':
    unittest.main(verbosity=2)
