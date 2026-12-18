#!/usr/bin/env python3
"""beta.23 widget registration in Unicorn (3.1.33). Simulation only.

Reproduces the beta.16 reboot mechanism and validates the fix
against the real firmware bodies:
  register_widgets 0x0c471e2d, inquire count 0x0c4717c9,
  inquire array 0x0c471a41, inquire total 0x0c47166d.
Modelled: mm_malloc/realloc/free/hashmap_new (arena allocator;
realloc records its pointer), package lookup (subtable +0xc).
The app object is built exactly as quickapp_register_app +
register_pages leave it: +0x34 = 0x0c2e922d callback.
  Case A (beta.16): slot left as callback -> register_widgets
    realloc()s the flash pointer (the on-band reboot).
  Case B (beta.23): slot cleared first -> fresh header alloc,
    descriptor appended, inquire count/array/total see it,
    get_name/get_preview callbacks return sane strings.
"""
import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, '/tmp/pylibs')
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import *

ROOT = Path(__file__).resolve().parents[1]
FW = (ROOT / 'firmware/vela_ap.bin').read_bytes()
BASE = 0x0C0A0000
TABLE = 0x20081738
SUB = 0x20082000
APP = 0x20082200
SENT = 0x20082100
PKG = 0x20082300
STUB = 0x20082400
DESC = 0x20082500
SUBIDS = 0x20082600
OUT = 0x20082700
ARENA = 0x20090000
STACK = 0x20100000
APP_ID = 0x39
CALLBACK_SLOT = 0x0C2E922D  # what quickapp leaves in app+0x34
REG_WIDGETS = 0x0C471E2D
INQ_COUNT = 0x0C4717C9
INQ_ARRAY = 0x0C471A41
INQ_TOTAL = 0x0C47166D
STUBS = {0x0C121DC8: 'malloc', 0x0C1225E4: 'realloc',
         0x0C451FD4: 'hashmap', 0x0C11EEE8: 'free',
         0x0C4E1208: 'memcpy'}


class Sim:
    def __init__(self, clear_slot):
        uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
        self.uc = uc
        uc.mem_map(BASE, 0x800000)
        uc.mem_write(BASE, FW[:0x800000])
        uc.mem_map(0x20000000, 0x200000)
        self.arena = ARENA
        self.realloc_ptrs = []
        w = lambda a, v: uc.mem_write(a, struct.pack('<I', v & 0xFFFFFFFF))
        self.w = w
        # framework table + subtable (lookup-by-package stubbed
        # through a tiny thumb trampoline returning APP)
        w(TABLE + 0x18, SUB)
        w(TABLE, SENT)
        tramp = 0x20082800
        uc.mem_write(tramp, struct.pack('<HHI', 0x4800, 0x4770, APP))
        w(SUB + 0x0C, tramp | 1)
        # app list: sentinel <-> app
        w(SENT + 4, APP)
        w(APP + 0, SENT)
        w(APP + 4, SENT)
        w(APP + 8, PKG)
        uc.mem_write(PKG, b'com.bandchat.chat\x00')
        uc.mem_write(APP + 0x10, struct.pack('<H', APP_ID))
        w(APP + 0x34, 0 if clear_slot else CALLBACK_SLOT)
        # descriptor exactly as bridge.c builds it (callbacks
        # point at a thumb bx-lr; name/preview at string fns)
        bx = 0x20082900
        uc.mem_write(bx, struct.pack('<H', 0x4770))
        name_fn = 0x20082910
        uc.mem_write(name_fn, struct.pack('<HHI', 0x4800, 0x4770, 0x20082920))
        uc.mem_write(0x20082920, '环聊'.encode() + b'\x00')
        prev_fn = 0x20082930
        uc.mem_write(prev_fn, struct.pack('<HHI', 0x4800, 0x4770, 0x20082940))
        uc.mem_write(0x20082940, b'/resource/app/media/widget_dark21.bin\x00')
        d = [3 | (0x12 << 8) | (APP_ID << 16), (APP_ID << 16) | 1,
             0, 1, SUBIDS, 0, bx | 1, bx | 1, bx | 1, bx | 1,
             name_fn | 1, prev_fn | 1, 0, 0]
        for i, v in enumerate(d):
            w(DESC + i * 4, v)
        w(STUB + 8, PKG)
        w(OUT, DESC)
        uc.hook_add(UC_HOOK_CODE, self.hook)

    def alloc(self, n):
        p = self.arena
        self.arena += (max(n, 16) + 15) & ~15
        self.uc.mem_write(p, b'\x00' * ((max(n, 16) + 15) & ~15))
        return p

    def hook(self, uc, addr, size, _):
        kind = STUBS.get(addr)
        if not kind:
            return
        r0 = uc.reg_read(UC_ARM_REG_R0)
        if kind == 'malloc':
            uc.reg_write(UC_ARM_REG_R0, self.alloc(r0))
        elif kind == 'realloc':
            self.realloc_ptrs.append(r0)
            uc.reg_write(UC_ARM_REG_R0, self.alloc(uc.reg_read(UC_ARM_REG_R1)))
        elif kind == 'hashmap':
            uc.reg_write(UC_ARM_REG_R0, self.alloc(0x20))
        elif kind == 'memcpy':
            n = uc.reg_read(UC_ARM_REG_R2)
            uc.mem_write(r0, bytes(uc.mem_read(uc.reg_read(UC_ARM_REG_R1), n)))
        else:
            uc.reg_write(UC_ARM_REG_R0, 0)
        uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))

    def call(self, fn, r0=0, r1=0, r2=0):
        uc = self.uc
        uc.reg_write(UC_ARM_REG_SP, STACK)
        uc.reg_write(UC_ARM_REG_R0, r0)
        uc.reg_write(UC_ARM_REG_R1, r1)
        uc.reg_write(UC_ARM_REG_R2, r2)
        uc.reg_write(UC_ARM_REG_LR, 0x20082F00 | 1)
        uc.emu_start(fn, 0x20082F00, count=200000)
        return uc.reg_read(UC_ARM_REG_R0)

    def u32(self, a):
        return struct.unpack('<I', self.uc.mem_read(a, 4))[0]

    def u16(self, a):
        return struct.unpack('<H', self.uc.mem_read(a, 2))[0]


class WidgetBeta23(unittest.TestCase):
    def test_beta16_reallocs_flash_callback(self):
        s = Sim(clear_slot=False)
        s.call(REG_WIDGETS, STUB, OUT, 1)
        self.assertEqual(s.realloc_ptrs, [CALLBACK_SLOT])

    def test_beta23_cleared_slot_registers_and_enumerates(self):
        s = Sim(clear_slot=True)
        s.call(REG_WIDGETS, STUB, OUT, 1)
        self.assertEqual(s.realloc_ptrs, [])
        header = s.u32(APP + 0x34)
        self.assertTrue(0x20080000 <= header < 0x20200000)
        self.assertEqual(s.u16(header), 1)
        self.assertEqual(s.u32(header + 8), DESC)
        self.assertEqual(s.u16(TABLE + 0x0E), 1)
        self.assertEqual(s.call(INQ_TOTAL), 1)
        self.assertEqual(s.call(INQ_COUNT, APP_ID), 1)
        buf = 0x20082A00
        self.assertEqual(s.call(INQ_ARRAY, APP_ID, buf, 4), 1)
        self.assertEqual(s.u32(buf), DESC)
        # descriptor fields the add-page reads
        self.assertEqual(s.uc.mem_read(DESC, 1)[0], 3)
        self.assertEqual(s.u16(DESC + 2), APP_ID)
        self.assertEqual(s.u32(DESC + 4), (APP_ID << 16) | 1)
        name = s.call(s.u32(DESC + 0x28), 0)
        self.assertEqual(bytes(s.uc.mem_read(name, 7)), '环聊'.encode() + b'\x00')
        prev = s.call(s.u32(DESC + 0x2C), 0)
        self.assertTrue(bytes(s.uc.mem_read(prev, 10)).startswith(b'/resource/'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
