#!/usr/bin/env bash
#  The keyboard in character mode (PC layouts): every character key on every level and every
#  dead-key pair of the eight PC layouts, each on one machine's table, on the whole matrix,
#  every clock.  See tb_keyboard_char.sv; vectors from tools/CreateKeyMap/core/kbd_tables.py.
#
#    sim/keyboard/run.sh              the core's keyboard.sv, then the mutants, which must FAIL
#    sim/keyboard/run.sh file.sv      one keyboard.sv only
set -u
cd "$(dirname "$0")/../.."
OUT=${OUT:-$(mktemp -d "${TMPDIR:-/tmp}/keyboard.XXXXXX")}; mkdir -p "$OUT"

#  The positional table the machine files carry: the pack's 512 bytes with the holes the loader
#  fills (memory_upload.sv kbd_keypad), read from the RTL so that the two cannot drift apart.
python3 -B - "$OUT/pos.bin" <<'PY' || exit 1
import base64, glob, re, sys
tab = {re.search(r'<kbd_layout>([^<]*)<', open(f, encoding='utf-8').read())[1].strip()
       for f in glob.glob('tools/CreateMSXpack/Computer/*/*.xml') if '<kbd_layout>' in open(f, encoding='utf-8').read()}
assert len(tab) == 1, f'{len(tab)} positional tables'
t = bytearray(base64.b64decode(tab.pop())); assert len(t) == 512
fill = re.findall(r"9'h([0-9A-F]{3}) *: *kbd_keypad = 8'h([0-9A-F]{2});", open('rtl/peripheral/slots/memory_upload.sv').read())
assert len(fill) > 10
for a, v in fill:
    if t[int(a, 16)] == 0xFF: t[int(a, 16)] = int(v, 16)
open(sys.argv[1], 'wb').write(t)
PY
python3 -B tools/CreateKeyMap/core/kbd_tables.py --out "$OUT/gen" --mif "$OUT/kbd_pc.mif" --posmap "$OUT/pos.bin" \
   --tb "$OUT/tb" > "$OUT/gen.log" 2>&1 || { tail -5 "$OUT/gen.log"; echo "KEYBOARD RESULT FAIL (tables)"; exit 1; }
cmp "$OUT/kbd_pc.mif" rtl/peripheral/kbd_pc.mif || { echo "KEYBOARD RESULT FAIL (rtl/peripheral/kbd_pc.mif is not the generator's)"; exit 1; }

one() {  # name, keyboard.sv -> the layouts side by side; returns 0 when all of them pass
   local d=$OUT/$1 n=0 bad=0 l t v
   mkdir -p "$d"
   verilator --binary --timing -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style --top-module keyboard_char_tb -Mdir "$d" \
      sim/keyboard/spram_stub.sv "$2" sim/keyboard/tb_keyboard_char.sv > "$d/build.log" 2>&1 \
      || { grep -A3 '%Error' "$d/build.log" | head -20; echo "  $1: BUILD FAILED"; return 2; }
   while read -r l t v; do
      ( timeout 300 "$d/Vkeyboard_char_tb" +rom="$OUT/tb/kbd_pc.hex" +pos="$OUT/tb/kbd_pos.hex" +tab="$OUT/tb/$t" \
           +vec="$OUT/tb/$v" +layout="$l" 2>&1 | grep -E "PASS|FAIL" > "$d/$v.res" ) &
      n=$((n+1)); [ $((n % ${JOBS:-3})) = 0 ] && wait
   done < "$OUT/tb/pairs.txt"
   wait
   while read -r l t v; do
      grep -q "^PASS" "$d/$v.res" && ! grep -q FAIL "$d/$v.res" || bad=$((bad+1))
      [ "${QUIET:-0}" = 1 ] || head -4 "$d/$v.res" | sed "s|^|  |; s|\$| ($v)|"
   done < "$OUT/tb/pairs.txt"
   echo "  $1: $((n-bad)) of $n layouts pass"
   [ $bad = 0 ] && [ $n -ge 8 ]
}

if [ $# -ge 1 ]; then one given "$1"; r=$?; [ $r = 0 ] && echo "KEYBOARD RESULT PASS" || echo "KEYBOARD RESULT FAIL"; exit $r; fi
fail=0
one core rtl/peripheral/keyboard.sv || fail=1

mut() {  # name, sed expression: a copy with one thing broken must not pass
   sed -E "$2" rtl/peripheral/keyboard.sv > "$OUT/$1.sv"
   cmp -s "$OUT/$1.sv" rtl/peripheral/keyboard.sv && { echo "  $1: the mutant changes nothing"; fail=1; return; }
   QUIET=1 one "$1" "$OUT/$1.sv"; case $? in 0) echo "  $1: NOT CAUGHT"; fail=1;; 2) fail=1;; esac
}
MUTANTS=${MUTANTS:-1}
if [ "$MUTANTS" = 1 ]; then
mut nolead   "/S_MODS: begin/,/end/ s/T_MOD_C/22'd0/"              # key together with its modifiers
mut noaltgr  "s/altgr && lay_altgr, shift_l/1'b0, shift_l/"        # the AltGr level
mut nocomp   "s/if \(pc_dead_v && rom_q/if (1'b0 \&\& rom_q/"      # dead keys of the PC layout
mut nodead   "s/if \(ram_q\[13:11\] != 3'd0\)/if (1'b0)/"          # dead keys of the machine
mut nohold   "/S_UP:/,/end/ s/held == T_HOLD_C/1'b1/"              # shortest press
mut graph    "s/!row_pos\[6\]\[2\] \|\| //"                        # GRAPH held: by position
mut nokana   "s/ \|\| kana\)/)/"                                   # KANA lit: by position
mut jis      "s/lay_jis && ev_code/1'b0 \&\& ev_code/"             # C12 of a JIS keyboard
mut repeat   "s/if \(ev_down && last_v/if (1'b0 \&\& last_v/"      # autorepeat dropped
mut novalid  "s/ && kbd_chars_valid;/;/"                           # a machine without a table
mut ctrlstop "s/ & ~row_pos\[7\]\[4\];/;/"                         # CTRL + STOP
fi
[ $fail = 0 ] && echo "KEYBOARD RESULT PASS" || echo "KEYBOARD RESULT FAIL"
exit $fail
