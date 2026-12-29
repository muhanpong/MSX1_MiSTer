#!/bin/bash
# Unit bench of the Y8960 cartridge wrapper.
#   1. the cartridge answers core-style bus cycles (ports off after reset, SSG2 and
#      the OPM sound only after their enablers, register read-backs, mapper, the
#      strobes and volumes that go to the machine's own chips)
#   2. the core clocking (21.477 MHz, enable 1-in-6) gives the same chip outputs
#      as the upstream clocking (42.95 MHz, enable 1-in-12): see cmp_clocking.py
#   3. mutants of y8960_cart.sv that (1) must catch: the OPL2 port select (7FFFh bit 4)
#      lost, A4h taken on a turbo R too, A5h (the mute) not taken there, the PCM without
#      the master volume, the PCM's registers at 7FE0h/7FE1h not selected, the mute not
#      applied to SSG2 / OPM, the mute from the reset on; and of upstream's tr_pcm.v: control bit 0 and the counter
#      restart as they were before 1a6e9f9, and the step of 1364 clocks, the restart while
#      recording (SEL) and the comparator as they were before v0.9.23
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
T=$Y/upstream/tr_pcm/tr_pcm.v
mutant() {   # name, sed script, file (default y8960_cart.sv): RESULT FAIL wanted
   local src=${3:-$Y/y8960_cart.sv} cart=$Y/y8960_cart.sv files=$FILES
   sed "$2" "$src" > "$W/$1.${src##*.}"
   cmp -s "$W/$1.${src##*.}" "$src" && { echo "mutant $1: no change"; return 1; }
   if [ "$src" = "$cart" ]; then cart=$W/$1.sv; else files=${FILES/"$src"/"$W/$1.v"}; fi
   verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -DTB_DIV=6 --top-module tb_y8960 -Mdir "$W/obj_$1" -o tb \
      sim/y8960/tb_y8960.sv "$cart" $files > "$W/build_$1.log" 2>&1 || { echo "mutant $1: build failed"; return 1; }
   "$W/obj_$1/tb" +out="$W/out_$1.txt" > "$W/run_$1.log"
   if grep -q "RESULT FAIL" "$W/run_$1.log"; then echo "mutant $1: caught ($(grep -c '^FAIL' "$W/run_$1.log"))"; else echo "mutant $1: NOT caught"; return 1; fi
}
mutant m_sel  's/opl2_sel <= bus_wdata\[4\];/opl2_sel <= 1'"'"'b0;/'
mutant m_io   's/bus_pcm_cs & (~bus_io | pcm_io | bus_address\[0\])/bus_pcm_cs/'
mutant m_a5   's/bus_pcm_cs & (~bus_io | pcm_io | bus_address\[0\])/bus_pcm_cs \& (~bus_io | pcm_io)/'
mutant m_vol  's/vclip(master_volume)});/8'"'"'d128});/'
mutant m_mmio 's/bus_pcm_cs & (~bus_io | pcm_io | bus_address\[0\])/bus_pcm_cs \& bus_io \& (pcm_io | bus_address[0])/'
mutant m_mute 's/muted ? 24'"'"'sd0 : mix_/1'"'"'b0 ? 24'"'"'sd0 : mix_/'
mutant m_arm  's/muted = mute_armed & ~pcm_mute_off/muted = ~pcm_mute_off/'
mutant m_buff 's/(ff_adda == 1'"'"'b1) ? ff_da1/(ff_adda == 1'"'"'b0) ? ff_da1/' "$T"
mutant m_cnt  's/^\t\t\tif( w_bus_write \&\& !bus_address \&\& !ff_sel ) begin/if( 1'"'"'b0 ) begin/' "$T"
mutant m_rec  's/^\t\t\tif( w_bus_write \&\& !bus_address \&\& !ff_sel ) begin/if( w_bus_write \&\& !bus_address ) begin/' "$T"
mutant m_step "s/ff_counter_low == 11'd1367/ff_counter_low == 11'd1363/" "$T"
mutant m_comp "s/w_hold_code\t= 8'd127 - ff_sample_hold/w_hold_code\t= ff_sample_hold/" "$T"
grep -q "CLOCKING PASS" "$W/cmp.log" && grep -q "RESULT PASS" "$W/run6.log" && grep -q "RESULT PASS" "$W/run12.log" && echo "Y8960 UNIT PASS"
