#!/usr/bin/env bash
#  PCM_BSY (status bit 0) on R#07 writes through ymf278b_top in MSX-AUDIO mode, for both
#  personalities: the MSX-AUDIO card (y8960_i = 0, a Y8950: START as written) and a Y8960
#  Cartridge in a slot (y8960_i = 1: RESET first, A1h / 81h leave it 0).
#    sim/msx_audio/run_pcmbsy.sh     OUT=<dir>
#  Two mutants of y8950_addon.sv must FAIL:
#    mprev  START as written for both (the rule before 2026-12-21)
#    mboth  RESET first for both (the MSX-AUDIO card would lose the Y8950 rule)
set -u
HERE=$(cd "$(dirname "$0")" && pwd); R=$HERE/../..
. "$R/tools/env.sh"
O=${OUT:-$SCRATCH/msx_audio_pcmbsy.$$}; mkdir -p "$O"
Y=$R/rtl/peripheral/SOUND/ymf278b_fpga/rtl
SRC=$R/rtl/peripheral/SOUND/msx_audio/y8950_addon.sv
FILES=$(grep -o 'ymf278b_fpga/rtl/[^]]*' $R/rtl/sound/sound.qip | sed "s#ymf278b_fpga/rtl#$Y#" | grep -v "leds.sv")
build() {  # name y8950_addon source
    verilator --binary --timing -j 8 -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-CASEINCOMPLETE -Wno-TIMESCALEMOD \
        -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-UNOPTFLAT -Wno-IMPLICIT +define+PCM_ENGINE3 \
        --top-module tb -Mdir "$O/$1" -o tb $FILES $Y/opl3/modules/misc/src/leds.sv \
        "$2" "$HERE/tb_pcmbsy.sv" > "$O/$1.log" 2>&1
    [ -x "$O/$1/tb" ] || { echo "RESULT FAIL: build $1: $(grep -m3 %Error "$O/$1.log")"; exit 1; }
}
mutant() {  # name old new
    python3 - "$SRC" "$O/$1.sv" "$2" "$3" <<'P'
import sys
s = open(sys.argv[1]).read()
if s.count(sys.argv[3]) != 1: sys.exit("mutant anchor not found once: " + sys.argv[3])
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
P
    [ $? -eq 0 ] || { echo "RESULT FAIL: mutant $1 could not be made"; exit 1; }
    build "$1" "$O/$1.sv"
}
RULE='st[0] <= c_data[7] & ~(y8960 & c_data[0]);'
build cur "$SRC"
mutant mprev "$RULE" 'st[0] <= c_data[7];'
mutant mboth "$RULE" 'st[0] <= c_data[7] & ~c_data[0];'
c=$("$O/cur/tb" | tee "$O/cur.txt" | grep RESULT)
p=$("$O/mprev/tb" | tee "$O/mprev.txt" | grep RESULT)
b=$("$O/mboth/tb" | tee "$O/mboth.txt" | grep RESULT)
echo "current: $c"; grep BAD "$O/cur.txt"
echo "mprev:   $p (must FAIL)"; grep BAD "$O/mprev.txt"
echo "mboth:   $b (must FAIL)"; grep BAD "$O/mboth.txt"
[[ $c == "RESULT PASS" && $p == RESULT\ FAIL* && $b == RESULT\ FAIL* ]] && echo "GATE PASS" || echo "GATE FAIL"
