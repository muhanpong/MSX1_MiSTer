#!/usr/bin/env bash
#  PSG ports A0h-A7h on the whole machine, as a turbo R and as an MSX2 (mkpsgprobe.py).
#      sim/fullsys/prep.sh first.   sim/fullsys/psgprobe/run.sh [pack.MSX]
#         env: OUT=<dir> MSX_PACK=<default pack>; any pack will do, the program replaces the BIOS
#  PASS needs both runs clean AND the mutant (the decode before 2026-12-31: A0h-A7h on every
#  machine, strobes from the address alone) to fail both.
set -u
cd "$(dirname "$0")/../../.."; . "$PWD/tools/env.sh"
PX=${1:-${MSX_PACK:-}}
[ -n "$PX" ] && [ -f "$PX" ] || { echo "$0: need a machine pack (argument 1 or MSX_PACK)" >&2; exit 2; }
OUT=${OUT:-$SCRATCH/psgprobe}; mkdir -p "$OUT"; G=$PWD/sim/fullsys/gen
[ -s "$G/filelist.txt" ] || { echo "run sim/fullsys/prep.sh first" >&2; exit 2; }
python3 sim/fullsys/psgprobe/mkpsgprobe.py "$OUT"
MSXSV=rtl/msx.sv; grep -q "^$MSXSV\$" "$G/filelist.txt" || { echo "RESULT FAIL: no $MSXSV in the file list"; exit 1; }
sed "s#^$MSXSV\$#$OUT/msx_mut.sv#" "$G/filelist.txt" > "$OUT/filelist_mut.txt"
sed -e 's/ & ~(turbor_en & a\[2\]))/)/' \
    -e 's/(a\[1:0\] == 2.b10 ? d_from_psg : 8.hFF)/d_from_psg/' \
    -e 's/(~psg_e & ~a\[0\] & (a\[1\] ? ~rd_n : ~wr_n))/(~psg_e \& ~a[0])/' \
    -e 's/(~psg_e & ~a\[1\] & ~wr_n)/(~psg_e \& ~a[1])/' "$MSXSV" > "$OUT/msx_mut.sv"
[ "$(diff "$MSXSV" "$OUT/msx_mut.sv" | grep -c '^>')" = 4 ] || { echo "RESULT FAIL: the mutant does not differ in 4 lines"; exit 1; }
one() {  # one <name> <file list>: build, then run it as a turbo R and as an MSX2
   FILELIST=$2 XDEFS=-DXPROBE EXTRA="+kprobe=$OUT/psg.hex +want=$OUT/want_tr.hex" OUT=$OUT/$1 \
      sim/fullsys/run_preload.sh tdm128 "$PX" 30 > "$OUT/$1.tr.log" 2>&1
   "$OUT/$1/v/tbmsx" "+pack=$PX" +ms=30 "+preload=$OUT/$1/pre" "+kprobe=$OUT/psg.hex" "+want=$OUT/want_msx2.hex" +noturbor > "$OUT/$1.msx2.log" 2>&1
}
one cur "$G/filelist.txt"
one mut "$OUT/filelist_mut.txt"
ok=1
for r in cur.tr:PASS cur.msx2:PASS mut.tr:FAIL mut.msx2:FAIL; do
   n=${r%%:*}; w=${r##*:}; got=$(grep -h '^XPROBE RESULT' "$OUT/$n.log" | tail -1)
   echo "$n: ${got:-no result} (want $w)"
   [ "$w" = PASS ] && grep -h 'BAD' "$OUT/$n.log"
   #  the mutant must run to the end and be wrong, not crash
   case "$w:$got" in PASS:*"RESULT PASS"*) ;; FAIL:*"RESULT FAIL ("[0-9]*) ;; *) ok=0;; esac
done
[ $ok = 1 ] && echo "GATE PASS" || { echo "GATE FAIL"; exit 1; }
