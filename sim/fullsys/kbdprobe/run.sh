#!/usr/bin/env bash
#  A PC keyboard layout on the whole machine: pack -> uploader -> keyboard -> PPI (mkkbdprobe.py).
#      sim/fullsys/prep.sh first.   sim/fullsys/kbdprobe/run.sh [pack.MSX]
#         env: OUT=<dir> MSX_PACK=<default pack>; an international machine with a character table
#  PASS needs German (OSD 3) right AND the same keys wrong with OSD 0 (Positional) and with a
#  pack that has no character table.  The key times (80 ms hold, 2 ms modifier lead) are cut
#  1:80 and 1:20 in a copy of msx.sv: 8 ms of machine time instead of 0.5 s.
set -u
cd "$(dirname "$0")/../../.."; . "$PWD/tools/env.sh"
PX=${1:-${MSX_PACK:-}}
[ -n "$PX" ] && [ -f "$PX" ] || { echo "$0: need a machine pack (argument 1 or MSX_PACK)" >&2; exit 2; }
OUT=${OUT:-$SCRATCH/kbdprobe}; mkdir -p "$OUT"; G=$PWD/sim/fullsys/gen
[ -s "$G/filelist.txt" ] || { echo "run sim/fullsys/prep.sh first" >&2; exit 2; }
python3 sim/fullsys/kbdprobe/mkkbdprobe.py "$OUT"
sed 's/^keyboard msx_key/keyboard #(.T_MOD(21_477 \/ 10), .T_HOLD(21_477)) msx_key/' rtl/msx.sv > "$OUT/msx_fast.sv"
[ "$(diff rtl/msx.sv "$OUT/msx_fast.sv" | grep -c '^>')" = 1 ] || { echo "RESULT FAIL: msx_key not found in msx.sv"; exit 1; }
sed "s#^rtl/msx.sv\$#$OUT/msx_fast.sv#" "$G/filelist.txt" > "$OUT/filelist.txt"
A="+kprobe=$OUT/kbd.hex +want=$OUT/want.hex +keys=$OUT/keys.txt +noturbor"
FILELIST=$OUT/filelist.txt XDEFS=-DXPROBE EXTRA="$A +kblayout=3" OUT=$OUT/m \
   sim/fullsys/run_preload.sh tdm128 "$PX" 30 > "$OUT/german.log" 2>&1
for r in "positional:+kblayout=0" "nochars:+kblayout=3 +nokbchars"; do
   "$OUT/m/v/tbmsx" "+pack=$PX" +ms=30 "+preload=$OUT/m/pre" $A ${r#*:} > "$OUT/${r%%:*}.log" 2>&1 &
done; wait
ok=1
for r in german:PASS positional:FAIL nochars:FAIL; do
   n=${r%%:*}; w=${r##*:}; got=$(grep -h '^XPROBE RESULT' "$OUT/$n.log" | tail -1)
   echo "$n: ${got:-no result} (want $w)"
   [ "$w" = PASS ] && grep -h 'BAD' "$OUT/$n.log"
   #  the controls must run to the end and be wrong, not crash
   case "$w:$got" in PASS:*"RESULT PASS"*) ;; FAIL:*"RESULT FAIL ("[0-9]*) ;; *) ok=0;; esac
done
[ $ok = 1 ] && echo "GATE PASS" || { echo "GATE FAIL"; exit 1; }
