#!/usr/bin/env bash
#  tools/y8960test/build.sh -- assemble and pack y8960test.rom (SPDX: 0BSD)
set -eu
cd "$(dirname "$0")"
. ../env.sh                     # SJASMPLUS: the assembler (tools/env.sh)
[ -n "$SJASMPLUS" ] || { echo "sjasmplus not found: put it on the PATH or set SJASMPLUS" >&2; exit 1; }
"$SJASMPLUS" --nologo --lst=y8960test.lst --sym=y8960test.sym y8960test.asm
python3 pack.py bank0.bin y8960test.rom
sha1sum y8960test.rom
