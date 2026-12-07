#!/usr/bin/env bash
#  tools/y8960test/build.sh -- assemble and pack y8960test.rom (SPDX: 0BSD)
set -eu
cd "$(dirname "$0")"
SJ=${SJASMPLUS:-/home/sysop/data/knightmare/tools/sjasmplus}
"$SJ" --nologo --lst=y8960test.lst --sym=y8960test.sym y8960test.asm
python3 pack.py bank0.bin y8960test.rom
sha1sum y8960test.rom
