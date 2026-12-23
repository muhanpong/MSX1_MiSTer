#!/usr/bin/env bash
#  YPROBE: the Y8960 Cartridge through the whole machine (slot memory, enablers, SSG2
#  next to the main PSG, the PSG / MSX-AUDIO through 7FF0h-7FF3h, the forced MSX-AUDIO's
#  status, /INT and ADPCM RAM, mapper RAM mode, the slot's SCC, OPM).
#    y8960   slot A = stand-in BIOS, slot type Y8960 (9)          want PASS
#    msx2    as y8960, a machine without the turbo R features    want PASS
#            (I/O A4h/A5h are the cartridge's PCM only there)
#    plain   the same ROM, slot type ROM, mapper "none" (3)      want FAIL
#    fwpack  slot type Y8960, NO file on the slot's row, the BIOS in the FW PACK
#            ("Y8960_BIOS" record)                                want PASS
#    nobios  slot type Y8960, no file, no FW pack: the slot is empty   want FAIL
#  (the OSD offers Y8960 on SLOT B only; the upload row is the same for both slots,
#  and the probe code addresses slot 1.  sim/fullsys/ylog boots a real BIOS on B.)
#  Without a machine pack of your own: the C-BIOS MSX2 pack (tools/CreateMSXpack/createMSXpack.py
#  makes it from the ROMs in the repository) with RAMSUB=2, its RAM being in slot 3-2.
#  sim/fullsys/prep.sh first.   sim/fullsys/yprobe/run.sh [pack.MSX] [ms]   env: OUT=<dir> MSX_PACK=<default pack> RAMSUB=<n>
set -u
cd "$(dirname "$0")/../../.."
. "$PWD/tools/env.sh"          # MSX_PACK, the default machine pack (tools/env.sh)
PX=${1:-$MSX_PACK}
[ -n "$PX" ] && [ -f "$PX" ] || { echo "sim/fullsys/yprobe/run.sh: need a machine pack: give it as argument 1 or set MSX_PACK${PX:+ ($PX is not a file)}" >&2; exit 2; }
MS=${2:-60}
OUT=${OUT:-$SCRATCH/yprobe}; mkdir -p "$OUT"
python3 sim/fullsys/yprobe/mkyprobe.py > "$OUT/yprobe.hex"
python3 sim/fullsys/yprobe/mkyprobe.py rom "$OUT/y8960bios.rom"
python3 sim/fullsys/yprobe/mkyprobe.py fw "$OUT/y8960fw.bin"
run() { TYPA=$2 XDEFS="-DYPROBE" EXTRA="+kprobe=$OUT/yprobe.hex ${4:-}" OUT=$OUT/$1 \
           sim/fullsys/run_preload.sh tdm128 "$PX" "$MS" "$OUT/y8960bios.rom" "$3" > "$OUT/$1.log" 2>&1; }
#  fwpack / nobios: no ROM file (the ROM argument is empty), the FW pack is the sixth argument
runfw() { TYPA=9 XDEFS="-DYPROBE" EXTRA="+kprobe=$OUT/yprobe.hex" OUT=$OUT/$1 \
             sim/fullsys/run_preload.sh tdm128 "$PX" "$MS" "" 0 "$2" > "$OUT/$1.log" 2>&1; }
run y8960 9 0 &
run msx2 9 0 +noturbor &
run plain 0 3 &
runfw fwpack "$OUT/y8960fw.bin" &
runfw nobios "" &
wait
ok=1
for r in y8960:PASS msx2:PASS plain:FAIL fwpack:PASS nobios:FAIL; do
   n=${r%%:*}; want=${r##*:}
   got=$(grep -ho 'YPROBE RESULT [A-Z]*' "$OUT/$n.log" | tail -1 | awk '{print $3}')
   echo "== $n: ${got:-no result} (want $want)"
   grep -h 'BAD\|^YPROBE\|BUILD FAIL\|%Error' "$OUT/$n.log" | head -20
   [ "$got" = "$want" ] || ok=0
done
[ $ok = 1 ] && echo "RESULT PASS" || echo "RESULT FAIL"
