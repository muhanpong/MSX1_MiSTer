#!/usr/bin/env bash
#  V9968 on sdram_tdm's V slot (plan S2): every RELEASE_PH 0..11 on the 128 MB map,
#  one release slot must pass (the others are the negative controls).  The V9968's reset is
#  taken by the next clk_vdp edge, 1.5 clk_sdram apart, so a slot is one phase or two
#  neighbours: 4 and 5 are the same edge.
#  OUT=<dir>  MS=<ms of display after the CPU test, 20 to judge>  P=<jobs>
set -u
HERE=$(cd "$(dirname "$0")" && pwd); R=$HERE/../..
. "$R/tools/env.sh"   # TOOLS_PREFIX (Verilator 5) on the PATH, SCRATCH
O=${OUT:-$SCRATCH/v9968_vram.$$}; mkdir -p "$O"
build() {  # name ph defines...
    local n=$1 ph=$2; shift 2
    rm -rf "$O/$n"; mkdir -p "$O/$n"
    verilator --binary --timing -j "${J:-4}" -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-DECLFILENAME -Wno-TIMESCALEMOD \
        -Wno-CASEINCOMPLETE -Wno-PINCONNECTEMPTY -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-UNOPTFLAT \
        "$@" ${XDEF:-} -GRELEASE_PH=$ph --top-module tb -Mdir "$O/$n" -o tb \
        $R/rtl/peripheral/sdram_tdm.sv $HERE/../sdram_tdm/sdram_chk.sv $R/rtl/video/v9968_link.sv \
        $R/rtl/video/v9968/*.v $R/rtl/video/v9968_cmdwait.sv $HERE/tb_v9968_vram.sv > "$O/$n.build.log" 2>&1
    [ -x "$O/$n/tb" ] || echo "BUILD FAIL $n: $(grep -m2 %Error "$O/$n.build.log")"
}
for ph in $(seq 0 11); do while [ $(jobs -rp | wc -l) -ge "${P:-12}" ]; do wait -n; done; build p$ph $ph & done; wait
for ph in $(seq 0 11); do echo "p$ph"; done | xargs -P "${P:-12}" -I{} sh -c "'$O'/{}/tb +m128=1 +ms=${MS:-0} +bytes=${BYTES:-1024} > '$O'/{}.log 2>&1"
pass=""
for ph in $(seq 0 11); do
    r=$(grep -h "RESULT" "$O/p$ph.log"); echo "  ph $ph: $r | $(grep -h 'latency\|bad latency\|link:' "$O/p$ph.log" | tr -s ' ' | tr '\n' ' ' | cut -c1-200)"
    echo "$r" | grep -q PASS && pass="$pass $ph"
done
echo "passing RELEASE_PH:${pass:- none}"
[ "$pass" = " 4 5" ] && echo "RESULT PASS: one release slot (4 and 5)" || echo "RESULT FAIL: phases passing:${pass:- none} (want 4 5)"
#  Until plan S3 (refresh of the VRAM's chip) the V slot drops requests on refresh
#  frames and the passing phase still fails on data; build with
#  XDEF=-DTDM_SIM_NO_VCHIP_REFRESH to see S2 alone (the SDRAM model then reports the
#  missing refresh of chip 1 -- expected in that mode).
