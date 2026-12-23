#!/usr/bin/env bash
#  sim/fullsys/yprobe/spectest.sh -- tools/y8960test/y8960test.rom through the whole machine:
#  the ROM's own INIT, on a stand-in BIOS (mkspecbios.py).  RESULT PASS: it prints ALL PASS.
#    sim/fullsys/yprobe/spectest.sh [pack.MSX] [ms]   env: ROM=<file> OUT=<dir> RAMSUB=<n> EXTRA=<plusargs>
#  Packs and RAMSUB as in run.sh; EXTRA=+noturbor for a machine without the turbo R features.
set -u
cd "$(dirname "$0")/../../.."; . "$PWD/tools/env.sh"
PACK=${1:-${MSX_PACK:?pack}}; MS=${2:-400}; OUT=${OUT:-$SCRATCH/spectest}; mkdir -p "$OUT"
python3 sim/fullsys/yprobe/mkspecbios.py > "$OUT/bios.hex"
TYPA=9 XDEFS="-DYPROBE" EXTRA="+kprobe=$OUT/bios.hex ${EXTRA:-}" OUT=$OUT/m \
   sim/fullsys/run_preload.sh tdm128 "$PACK" "$MS" "${ROM:-tools/y8960test/y8960test.rom}" 0 > "$OUT/log" 2>&1
python3 sim/fullsys/yprobe/mkspecbios.py text "$OUT/log" | tee "$OUT/text"
grep -q "^ALL PASS" "$OUT/text" && echo "RESULT PASS" || { echo "RESULT FAIL ($OUT/log)"; exit 1; }
