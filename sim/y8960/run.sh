#!/bin/bash
# Unit bench of the Y8960 cartridge wrapper.
#   1. the cartridge answers core-style bus cycles (ports off after reset, SSG2 and
#      the OPM sound only after their enablers, register read-backs, mapper, the
#      strobes and volumes that go to the machine's own chips)
#   2. the core clocking (21.477 MHz, enable 1-in-6) gives the same chip outputs
#      as the upstream clocking (42.95 MHz, enable 1-in-12): see cmp_clocking.py
#   3. mutants of y8960_cart.sv that (1) must catch: the OPL2 port select (7FFFh bit 4)
#      lost, A4h/A5h taken on a turbo R too, the PCM without the master volume, the
#      PCM's registers at 7FE0h/7FE1h not selected
# usage: sim/y8960/run.sh [workdir]   (default workdir: $SCRATCH/y8960_sim, see tools/env.sh)
set -e
cd "$(dirname "$0")/../.."
. tools/env.sh
W=${1:-$SCRATCH/y8960_sim}
mkdir -p "$W"
Y=rtl/peripheral/SOUND/y8960
FILES=$(sed -n 's/.*qip_path) \(upstream[^ ]*\.v\) .*/\1/p' $Y/y8960.qip | sed "s|^|$Y/|")
for DIV in 6 12; do
   verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -DTB_DIV=$DIV \
      --top-module tb_y8960 -Mdir "$W/obj$DIV" -o tb \
      sim/y8960/tb_y8960.sv $Y/y8960_cart.sv $FILES > "$W/build$DIV.log" 2>&1 || { tail -30 "$W/build$DIV.log"; exit 1; }
   "$W/obj$DIV/tb" +out="$W/out$DIV.txt" $TBARGS | tee "$W/run$DIV.log" | grep -v "^ok "
done
python3 sim/y8960/cmp_clocking.py "$W/out6.txt" "$W/out12.txt" | tee "$W/cmp.log"
mutant() {   # name, sed script: RESULT FAIL wanted
   sed "$2" $Y/y8960_cart.sv > "$W/$1.sv"
   cmp -s "$W/$1.sv" $Y/y8960_cart.sv && { echo "mutant $1: no change"; return 1; }
   verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -DTB_DIV=6 --top-module tb_y8960 -Mdir "$W/obj_$1" -o tb \
      sim/y8960/tb_y8960.sv "$W/$1.sv" $FILES > "$W/build_$1.log" 2>&1 || { echo "mutant $1: build failed"; return 1; }
   "$W/obj_$1/tb" +out="$W/out_$1.txt" > "$W/run_$1.log"
   if grep -q "RESULT FAIL" "$W/run_$1.log"; then echo "mutant $1: caught ($(grep -c '^FAIL' "$W/run_$1.log"))"; else echo "mutant $1: NOT caught"; return 1; fi
}
mutant m_sel  's/opl2_sel <= bus_wdata\[4\];/opl2_sel <= 1'"'"'b0;/'
mutant m_io   's/bus_pcm_cs & (~bus_io | pcm_io)/bus_pcm_cs/'
mutant m_vol  's/vclip(master_volume)});/8'"'"'d128});/'
mutant m_mmio 's/bus_pcm_cs & (~bus_io | pcm_io)/bus_pcm_cs \& bus_io \& pcm_io/'
grep -q "CLOCKING PASS" "$W/cmp.log" && grep -q "RESULT PASS" "$W/run6.log" && grep -q "RESULT PASS" "$W/run12.log" && echo "Y8960 UNIT PASS"
