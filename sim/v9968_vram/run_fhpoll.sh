#!/usr/bin/env bash
#  FH must come with IE1 (R#0 bit4) off too: a program without interrupts sets R#19 and polls S#1,
#  the data book's screen split (10.7, line_demo.asm).  From 2026-10-29 to 2026-12-29 this core set
#  FH only with IE1 on, and such a program waited for ever.
#    sim/v9968_vram/run_fhpoll.sh        OUT=<dir>
#  PASS needs: FH comes in 6 of 6 frames at R#19's line, AND the mutant with that old rule never
#  sees it (the test can fail).
set -u
HERE=$(cd "$(dirname "$0")" && pwd); R=$HERE/../..
. "$R/tools/env.sh"   # TOOLS_PREFIX (Verilator 5) on the PATH, SCRATCH
O=${OUT:-$SCRATCH/v9968_fhpoll.$$}; rm -rf "$O"; mkdir -p "$O/mut"
cp $R/rtl/video/v9968/*.v "$O/mut/"
python3 - "$O/mut/vdp_cpu_interface.v" <<'P'
import sys
p = sys.argv[1]; s = open(p).read()
old = "else if( intr_line ) begin"
if s.count(old) != 1: sys.exit("mutant: anchor not found in vdp_cpu_interface.v (the set moved?)")
open(p, "w").write(s.replace(old, "else if( intr_line && ff_line_interrupt_enable ) begin", 1))
P
[ $? -eq 0 ] || { echo "RESULT FAIL: could not build the mutant"; exit 1; }
build() {  # name v9968-dir
    verilator --binary --timing -j 8 -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-DECLFILENAME -Wno-TIMESCALEMOD \
        -Wno-CASEINCOMPLETE -Wno-PINCONNECTEMPTY -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
        -GRELEASE_PH=4 --top-module tb -Mdir "$O/$1" -o tb \
        $R/rtl/peripheral/sdram_tdm.sv $R/sim/sdram_tdm/sdram_chk.sv $R/rtl/video/v9968_link.sv \
        $2/*.v $R/rtl/video/v9968_cmdwait.sv $HERE/tb_v9968_vram.sv > "$O/$1.build.log" 2>&1
    [ -x "$O/$1/tb" ] || { echo "RESULT FAIL: build $1: $(grep -m1 %Error "$O/$1.build.log")"; exit 1; }
}
build cur $R/rtl/video/v9968 & build mut "$O/mut" & wait
[ -x "$O/cur/tb" ] && [ -x "$O/mut/tb" ] || { echo "RESULT FAIL: build"; exit 1; }
for b in cur mut; do "$O/$b/tb" +m128=1 +fhpoll=6 > "$O/$b.log" 2>&1 & done; wait
c=$(grep 'FHPOLL RESULT' "$O/cur.log"); m=$(grep 'FHPOLL RESULT' "$O/mut.log")
echo "  current: ${c:-missing}"; echo "  mutant:  ${m:-missing}"
if echo "$c" | grep -q "came in 6 of 6 frames, 0 stuck, 0 at another line" && echo "$m" | grep -q "came in 0 of 6 frames"; then
    echo "RESULT PASS: FH comes with IE1 off (6/6), the old rule never sets it"
else
    echo "RESULT FAIL"
fi
