#!/usr/bin/env bash
#  The distances MSX1.sdc allows between clk_vdp and clk_sdram (set_max_delay 7.76 both ways),
#  measured on the running V9968: no register of the crossing may change less than 7.76 ns before
#  an edge that samples it (edge_probe.sv).  The control is the read hand-over as it was until
#  2026-12-31 (TDM_MUT_VLATE), whose words and strobe rise 3.88 ns before the V9968's edge.
#  The V9968's reset release (rel) has the same rule: 11.64 ns with RELEASE_PH 4, 3.88 with the
#  5 used until then (the control build has both).
#  The other side (set_min_delay -3.88): the request registers stand still for 3.88 ns or more
#  after the edge that samples them; after the shared edge they do not (control).
#  A third build starts the frames one clk_sdram early (V99_MUT_GO): it must not pass either.
#  OUT=<dir>
set -u
HERE=$(cd "$(dirname "$0")" && pwd); R=$HERE/../..
. "$R/tools/env.sh"
O=${OUT:-$SCRATCH/v9968_edge.$$}; mkdir -p "$O"
build() {
    local n=$1; shift; rm -rf "$O/$n"
    verilator --binary --timing -j "${J:-4}" -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-DECLFILENAME -Wno-TIMESCALEMOD \
        -Wno-CASEINCOMPLETE -Wno-PINCONNECTEMPTY -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
        "$@" --top-module tb -Mdir "$O/$n" -o tb \
        $R/rtl/peripheral/sdram_tdm.sv $HERE/../sdram_tdm/sdram_chk.sv $R/rtl/video/v9968_link.sv \
        $R/rtl/video/v9968/*.v $R/rtl/video/v9968_cmdwait.sv $HERE/tb_v9968_vram.sv $HERE/edge_probe.sv > "$O/$n.build.log" 2>&1
    [ -x "$O/$n/tb" ] || echo "BUILD FAIL $n: $(grep -m2 %Error "$O/$n.build.log")"
}
build new -GRELEASE_PH=4 & build old -DTDM_MUT_VLATE -GRELEASE_PH=5 & wait
build go -DV99_MUT_GO -GRELEASE_PH=4
for n in new old go; do "$O/$n/tb" +m128=1 +ms=20 +bytes=1024 > "$O/$n.log" 2>&1 & done; wait
fail=0
for n in new old; do
    echo "$n: $(grep -h 'VRAM RESULT' "$O/$n.log")"; grep -h EDGE "$O/$n.log" | sed 's/^/  /'
    grep -q "VRAM RESULT PASS" "$O/$n.log" || { echo "  FAIL: $n does not run"; fail=1; }
done
far() {   # every distance of the crossing is there and >= 7.76
    local v; v=$(grep -h EDGE "$O/$1.log" | grep -oE '(v_rdata|v_rvalid|rel|t_geo|valid|addr|we|wdata|mask) [0-9.]+' | sort -u)
    [ "$(echo "$v" | wc -l)" -eq 9 ] && echo "$v" | awk '$2+0 < 7.759 {bad=1} END{exit bad}'
}
kept() {  # $1 = after the boundary | shared edge:   the request registers stand still for 3.88 ns
    grep -h 'EDGE kept' "$O/$1.log" | grep -oE "$2:? [0-9.]+" | awk '{v=$NF} END{exit !(NR==1 && v+0 >= 3.879)}'
}
kept new boundary || { echo "  FAIL: a request register changes less than 3.88 ns after the edge that samples it"; fail=1; }
kept new "shared edge" && { echo "  FAIL: the shared edge also keeps them (control broken)"; fail=1; }
far new || { echo "  FAIL: a register of the crossing changes less than 7.76 ns before its sampling edge"; fail=1; }
grep -q 'EDGE release ns: rel 3.88' "$O/old.log" || { echo "  FAIL: RELEASE_PH 5 is not the 3.88 ns release (negative control broken)"; fail=1; }
echo "go:  $(grep -hm1 'VRAM RESULT' "$O/go.log")"; grep -h EDGE "$O/go.log" | sed 's/^/  /'
grep -q "VRAM RESULT PASS" "$O/go.log" && far go && { echo "  FAIL: frames one clk_sdram early pass (negative control broken)"; fail=1; }
far old && { echo "  FAIL: the old hand-over passes (negative control broken)"; fail=1; }
[ $fail -eq 0 ] && echo "RESULT PASS: 7.76 ns both ways, the old hand-over has 3.88" || echo "RESULT FAIL"
exit $fail
