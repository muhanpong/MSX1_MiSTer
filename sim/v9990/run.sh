#!/usr/bin/env bash
# The V9990 RTL of this branch against the clock-exact model (cocotb).
#
#   sim/v9990/run.sh end|cmd|display|timing|io|all [jobs]
#   sim/v9990/run.sh one <module> <test>[,<test>...]
#
# The suite is upstream's (rampa069/v9990, sim/, commit 36170c5).  It is
# fetched, not copied here, because sim/ has no licence note; suite.patch
# brings its model to what openMSX measured on a real V9990 and
# test_v9990_end.py is ours.  Needs git, python3 and GHDL (or NVC).
#   V9990_RTL    RTL directory to test (default: rtl/video/v9990)
#   V9990_WORK   work directory (default: /tmp/v9990_sim)
#   V9990_VRAM_LAT=7 V9990_VRAM_GAP=1 V9990_VRAM_CACHE=4   about the SDRAM path
# Prints one RESULT line per part; the exit code is 1 if a part failed.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
export V9990_RTL=${V9990_RTL:-$ROOT/rtl/video/v9990}
W=${V9990_WORK:-/tmp/v9990_sim}; REV=36170c5648a9260969fc70155a5a83a5929620e2
mkdir -p "$W/log"
if [ ! -d "$W/up" ]; then
   git clone -q https://github.com/rampa069/v9990 "$W/up.tmp" && git -C "$W/up.tmp" checkout -q $REV \
      && git -C "$W/up.tmp" apply "$HERE/suite.patch" && mv "$W/up.tmp" "$W/up" || exit 2
fi
cp "$HERE/test_v9990_end.py" "$W/up/sim/tests/"
[ -x "$W/venv/bin/python" ] || { python3 -m venv "$W/venv" && "$W/venv/bin/pip" -q install -r "$W/up/sim/requirements.txt"; } || exit 2

part() {       # name module [tests]
   # The command sequences with a host as quick as an MSX (the default of the
   # suite, 600 clocks between accesses, takes several times as long).
   [ "$2" = test_v9990_cmd ] && export V9990_GAP=${V9990_GAP:-100}
   V9990_BUILD="$W/build/$1" timeout 3600 "$W/venv/bin/python" - "$@" > "$W/log/$1.log" 2>&1 <<PY
import sys
sys.path.insert(0, "$W/up/sim")
import runner
from cocotb_tools.check_results import get_results
n, f = get_results(runner.test(runner.build(), sys.argv[2], sys.argv[3].split(",") if len(sys.argv) > 3 else None))
n -= 1                                       # without zz_finish
print(f"RESULT {sys.argv[1]}: {n} tests, {f} failed")
sys.exit(f > 0 or n == 0)
PY
   local rc=$?
   grep '^RESULT' "$W/log/$1.log" || echo "RESULT $1: did not run, see $W/log/$1.log"
   return $rc
}
export -f part; export W

r() { printf 'render_%s,' "$@" | sed 's/,$//'; }
END="end1 test_v9990_end end_p1,lmcm16
end2 test_v9990_end end_p2,restart
end3 test_v9990_end end_b2,end_b4
end4 test_v9990_end end_b8,end_b16"
CMD="cmd1 test_v9990_cmd measured,cmd_p1,edge_p1,end0_p1,end1_p1
cmd2 test_v9990_cmd cmd_p2,edge_p2,end0_p2,cmd_b2,edge_b2,end0_b2
cmd3 test_v9990_cmd cmd_b4,end0_b4,cmd_b8,edge_b8,end0_b8
cmd4 test_v9990_cmd cmd_b16,edge_b16,end0_b16"
DISPLAY_="d1 test_v9990_display $(r b1_yjkp b1_yuvp b1_bd8_yae)
d2 test_v9990_display $(r p1_sda p1_sdb p1_sdab p2_sdab)
d3 test_v9990_display $(r b1_bp4 b1_bp2 b3_bp6 b1_bd8)
d4 test_v9990_display $(r b1_bd16 b1_yjk b1_yuv b3_scroll)
d5 test_v9990_display $(r b1_roll b7_bp4 b7_bp2 cursors)
d6 test_v9990_display $(r p1 p1_scroll p1_prio p1_roll)
d7 test_v9990_display $(r p2 p2_scroll p1_sprites p1_sprite_limit p2_sprites)
d8 test_v9990_display $(r b0_overscan b2_overscan b4_overscan pal)
d9 test_v9990_display $(r eo_pages c25m b5 b6)
d10 test_v9990_display $(r b5_dckm3 b6_cursors display_off cpu_writes)"
TIMING="t1 test_v9990_timing line_interrupt
t2 test_v9990_timing line_and_frame,status_bits,border_color
t3 test_v9990_timing high_scan
t4 test_v9990_timing display_area
t5 test_v9990_timing vertical_interrupt"
IO="io test_v9990_io
host test_v9990_host"

case "${1:-}" in
   one)     part one "$2" "$3"; exit ;;
   end)     L=$END ;;
   cmd)     L=$CMD ;;
   display) L=$DISPLAY_ ;;
   timing)  L=$TIMING ;;
   io)      L=$IO ;;
   all)     L="$END
$CMD
$TIMING
$IO
$DISPLAY_" ;;
   *) sed -n '2,16p' "$0"; exit 2 ;;
esac
echo "$L" | xargs -P "${2:-3}" -L 1 bash -c 'part "$@"' _ || exit 1
