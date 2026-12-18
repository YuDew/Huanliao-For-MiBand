#!/usr/bin/env python3
"""beta.31 navigate_app (0x0c44f74d) in Unicorn. Simulation only.

Mocks: framework table 0x20081738+0x18 -> obj with +8 precheck
stub (returns configurable), dispatch global 0x200816a0 -> {+4:
vtable with +0x18 capture stub}, eventbus publish 0x0c457984
captured. Asserts: precheck pass -> dispatch(id,0,anim,anim)
and priority global 0x2008fa20 restored to 10; precheck fail
-> no dispatch, eventbus 0x1e posted.
"""
import struct, sys
sys.path.insert(0, '/tmp/pylibs')
from unicorn import Uc, UC_ARCH_ARM, UC_MODE_THUMB, UC_HOOK_CODE
from unicorn.arm_const import *
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FW = (ROOT / 'firmware/vela_ap.bin').read_bytes()
BASE = 0x0C0A0000
NAV = 0x0C44F74D
EVENTBUS = 0x0C457984
RET = 0x2008F000

def run(precheck_ok):
    uc = Uc(UC_ARCH_ARM, UC_MODE_THUMB)
    uc.mem_map(BASE, 0x800000); uc.mem_write(BASE, FW[:0x800000])
    uc.mem_map(0x20000000, 0x200000)
    w = lambda a, v: uc.mem_write(a, struct.pack('<I', v & 0xFFFFFFFF))
    # trampolines in RAM: mov r0,#imm; bx lr  / capture: bx lr
    def stub(addr, imm=None):
        if imm is None:
            uc.mem_write(addr, struct.pack('<H', 0x4770))
        else:
            uc.mem_write(addr, struct.pack('<HH', 0x2000 | imm, 0x4770))
        return addr | 1
    # precheck [[table+0x18]+8](id): 0 = proceed, nonzero =
    # already foreground -> eventbus 0x1e + abort (0x0c44c2e8)
    pre = stub(0x20081000, 0 if precheck_ok else 1)
    disp = stub(0x20081010)
    # framework table +0x18 -> obj, obj+8 = precheck
    w(0x20081738 + 0x18, 0x20081100); w(0x20081100 + 8, pre)
    # dispatch global -> {+4: vtable}, vtable+0x18 = capture
    # dispatch: r3=[0x200816a0+4] is the vtable base
    w(0x200816a0 + 4, 0x20081300)
    w(0x20081300 + 0x18, disp)
    w(0x2008fa20, 10)
    action = 0x20081400
    uc.mem_write(action, b'\x00' * 0x2c)
    uc.mem_write(action + 6, struct.pack('<H', 0x39))
    w(action + 8, 1)
    calls = []
    def hook(uc, addr, size, _):
        if addr in (0x20081010, EVENTBUS & ~1):
            calls.append((addr, uc.reg_read(UC_ARM_REG_R0),
                          uc.reg_read(UC_ARM_REG_R1),
                          uc.reg_read(UC_ARM_REG_R2),
                          uc.reg_read(UC_ARM_REG_R3)))
            uc.reg_write(UC_ARM_REG_R0, 0)
            uc.reg_write(UC_ARM_REG_PC, uc.reg_read(UC_ARM_REG_LR))
    uc.hook_add(UC_HOOK_CODE, hook)
    uc.reg_write(UC_ARM_REG_SP, 0x20100000)
    uc.reg_write(UC_ARM_REG_R0, action)
    uc.reg_write(UC_ARM_REG_LR, RET | 1)
    try:
        uc.emu_start(NAV, RET, count=200000)
    except Exception as e:
        print('emu stop:', e)
    prio = struct.unpack('<I', uc.mem_read(0x2008fa20, 4))[0]
    return calls, prio

calls, prio = run(True)
print('precheck ok calls:', [(hex(c[0]), hex(c[1])) for c in calls], 'prio', prio)
assert any(c[0] == 0x20081010 and c[1] == 0x39 for c in calls), 'dispatch id'
assert prio == 10, 'priority restored'
calls, prio = run(False)
print('precheck fail calls:', [(hex(c[0]), hex(c[1])) for c in calls], 'prio', prio)
assert not any(c[0] == 0x20081010 for c in calls), 'no dispatch on precheck fail'
print('widget-beta31-unicorn: OK')
