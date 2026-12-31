#!/usr/bin/env python3
"""The PC keyboard layouts on the whole machine: the program scans the matrix through the PPI and
lights the KANA / CODE LED through the PSG, the bench presses keys of a German PC keyboard.
   mkkbdprobe.py <dir>   -> kbd.hex (program, over the BIOS), want.hex, keys.txt
Expected for an international machine (C-BIOS), matrix as in the MSX2 Technical Handbook."""
import sys
code = bytearray((0xF3, 0x3E, 0x82, 0xD3, 0xAB)); want = []; keys = []
def out(p, v): code.extend((0x3E, v, 0xD3, p))
def wait(n): code.extend((0x01, n & 255, n >> 8, 0x0B, 0x78, 0xB1, 0x20, 0xFB))      # DEC BC / LD A,B / OR C / JR NZ
def phase(n, evs, rows=None):
    keys.extend((n, e) for e in evs); out(0x2E, n); wait(170)
    if rows is None: return
    for r in range(11):
        out(0xAA, 0x50 | r); code.extend((0xDB, 0xA9, 0xD3, 0x2F))
        want.append(rows.get(r, 0xFF))
def led(on): out(0xA0, 15); out(0xA1, 0x0F if on else 0x8F)
DN, SHIFT, ALTGR, Q, Y, K7 = 0x200, 0x12, 0x111, 0x15, 0x35, 0x3D
out(0xA0, 7); out(0xA1, 0xB8)                                   # port B is an output, as the BIOS sets it
led(False)
phase(1, [DN | Y], {5: 0x7F})                                   # the key beside T types z
phase(2, [Y, DN | ALTGR, DN | Q]); phase(3, [], {0: 0xFB, 6: 0xFE})   # AltGr+Q = @ = SHIFT+2
phase(4, [Q, ALTGR, DN | SHIFT, DN | K7]); phase(5, [], {2: 0xEF})    # Shift+7 = / : SHIFT is taken away
phase(6, [K7, SHIFT]); phase(7, [], {})                          # all released
led(True)
phase(8, [DN | Y], {5: 0xBF})                                   # KANA LED lit: by position, y
out(0x2E, 0x0F); code.extend((0x18, 0xFE))
assert len(code) < 0x300 and len(want) <= 64
d = sys.argv[1]
open(d + '/kbd.hex', 'w').write(''.join('%02x\n' % x for x in code))
open(d + '/want.hex', 'w').write(''.join('%02x ff\n' % x for x in want))
open(d + '/keys.txt', 'w').write(''.join('%d %03x\n' % k for k in keys))
