#!/usr/bin/env python3
# pack.py bank0.bin y8960test.rom -- the 128 KB image: bank 0 = the code, every bank n gets
# the tag "Y8TAG", n, n^FFh, 5Ah at offset 1F00h; the rest is FFh.  (SPDX: 0BSD)
import sys
code = open(sys.argv[1], 'rb').read()
img = bytearray(b'\xFF' * 0x20000)
img[0:len(code)] = code
for n in range(16):
    o = n * 0x2000 + 0x1F00
    img[o:o + 8] = b'Y8TAG' + bytes([n, n ^ 0xFF, 0x5A])
open(sys.argv[2], 'wb').write(img)
