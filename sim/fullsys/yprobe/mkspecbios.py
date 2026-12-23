#!/usr/bin/env python3
"""A stand-in BIOS (0000h, 512 bytes) that runs tools/y8960test's INIT in fullsys: the
characters go to port 2Fh, where tb_msx.sv -DYPROBE prints them (as "BAD" bytes: its own
list is mkyprobe.py's), and phase 0Fh ends the run.  Prints the hex for +kprobe=.
  mkspecbios.py             the hex
  mkspecbios.py text <log>  the characters of a run, as text
  RAMSUB=<n>                the subslot of slot 3 with the RAM, as in mkyprobe.py"""
import os, re, sys
if sys.argv[1:2] == ['text']:
    b = [int(m.group(1), 16) for m in re.finditer(r'yprobe: byte \d+ = ([0-9a-f]{2})', open(sys.argv[2]).read())]
    print(bytes(b).decode('latin1').replace('\r', '')); sys.exit()
c = bytearray(0x200)
def at(a, *v): c[a:a + len(v)] = bytes(v)
at(0x000, 0xF3, 0xC3, 0x40, 0x01)                       # di / jp 0140h (002Dh stays 0)
at(0x024, 0xC9)                                         # ENASLT: page 2 is slot 1 already
at(0x038, 0xFB, 0xC9)                                   # interrupt: return
at(0x06C, 0xC9)                                         # INITXT
at(0x09F, 0xC3, 0x90, 0x01)                             # CHGET: the ROM is done
at(0x0A2, 0xD3, 0x2F, 0xC9)                             # CHPUT: out (2Fh),a
at(0x138, 0xDB, 0xA8, 0xC9)                             # RSLREG
s = [0x3E, 0x82, 0xD3, 0xAB, 0x3E, 0x06, 0xD3, 0xE4, 0x3E, 0x60, 0xD3, 0xE5,   # PPI; turbo R: Z80
     0x3E, 0xF0, 0xD3, 0xA8, 0x3E, int(os.environ.get('RAMSUB', '0')) * 0x50, 0x32, 0xFF, 0xFF,
     0x31, 0x00, 0xF0, 0xED, 0x56, 0x3E, 0xD4, 0xD3, 0xA8,                     # page 3 RAM, 1-2 slot 1
     0x21, 0xC1, 0xFC, 0x06, 0x08, 0x36, 0x00, 0x23, 0x10, 0xFB,               # EXPTBL, SLTTBL = 0
     0x2A, 0x02, 0x40, 0x11, 0x90, 0x01, 0xD5, 0xE9]                           # call the ROM's INIT
at(0x140, *s); assert 0x140 + len(s) <= 0x190
at(0x190, 0x3E, 0x0F, 0xD3, 0x2E, 0x18, 0xFE)           # out (2Eh),0Fh
print('\n'.join('%02x' % x for x in c))
