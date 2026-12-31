#!/usr/bin/env python3
"""PSG port decode as a program sees it, on a turbo R (PSG at A0h-A3h only, PCM at A4h / A5h)
and on any other machine (A4h-A7h mirror A0h-A3h).  Expected: openMSX MSXPSG / FS-A1GT.xml.
   mkpsgprobe.py <dir>   -> psg.hex (program, over the BIOS), want_tr.hex, want_msx2.hex"""
import sys
code = bytearray(); want = {'tr': [], 'msx2': []}
def out(p, v): code.extend((0x3E, v, 0xD3, p))
def rep(tr, msx2=None):                          # OUT (2Fh),A
    code.extend((0xD3, 0x2F)); want['tr'].append(tr); want['msx2'].append(tr if msx2 is None else msx2)
def inp(p, a=0x03): code.extend((0x3E, a, 0xDB, p))   # LD A,<what a stray latch would take> / IN A,(p)
code.extend((0xF3,))                             # DI
out(0xA0, 2); out(0xA1, 0x44); out(0xA0, 3); out(0xA1, 0x05)
out(0xA0, 2); inp(0xA2); rep(0x44)
out(0xA0, 3); inp(0xA2); rep(0x05)
out(0xA5, 0x03)                                  # PCM on; elsewhere: register 3 <- 03
out(0xA0, 3); inp(0xA2); rep(0x05, 0x03)
out(0xA0, 3); out(0xA1, 0x05); out(0xA0, 2)
out(0xA4, 0x03)                                  # a PCM sample; elsewhere: latch register 3
inp(0xA2); rep(0x44, 0x05)
out(0xA0, 2)
inp(0xA0); rep(0xFF); inp(0xA2); rep(0x44)       # a read of A0h / A1h / A3h: FFh, and nothing changes
inp(0xA1); rep(0xFF); inp(0xA2); rep(0x44)
inp(0xA3); rep(0xFF); inp(0xA2); rep(0x44)
code.extend((0x3E, 0x03, 0xDB, 0xA4))            # IN A,(A4h): the PCM counter; elsewhere FFh
inp(0xA2); rep(0x44)
inp(0xA6); rep(0xFF, 0x44)                       # the mirror of A2h
out(0x2E, 0x0F); code.extend((0x18, 0xFE))
assert len(code) < 0x180
d = sys.argv[1]
open(d + '/psg.hex', 'w').write(''.join('%02x\n' % x for x in code))
for k, v in want.items(): open(d + '/want_%s.hex' % k, 'w').write(''.join('%02x ff\n' % x for x in v))
