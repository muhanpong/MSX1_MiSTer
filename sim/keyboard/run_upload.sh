#!/usr/bin/env bash
#  The keyboard tables from the machine pack into the core: see tb_kbd_upload.sv.
#  Also with the loader and keyboard of OLDREV, the last core without the character mode, on the
#  same packs; there a pack with the positional table FIRST must fail (the order matters).
#    sim/keyboard/run_upload.sh        core, old core, and mutants of the loader (must FAIL)
set -u
cd "$(dirname "$0")/../.."
OUT=${OUT:-$(mktemp -d "${TMPDIR:-/tmp}/kbdup.XXXXXX")}; mkdir -p "$OUT/packs"
OLDREV=${OLDREV:-6c62da09}
WORDS=$(python3 -B - "$OUT/packs" "${MACHINE:-Philips/Philips_NMS_8245}" "$OLDREV" <<'PY'
import base64, re, subprocess, sys
out, machine, oldrev = sys.argv[1:]
src = open('tools/CreateMSXpack/createMSXpack.py', encoding='utf-8').read()
g = {}
exec(src[:src.index('# Traverse the XML directory')], g)        # the pack tool's own record functions
xml = open(f'tools/CreateMSXpack/Computer/{machine}.xml', encoding='utf-8').read()
get = lambda tag: base64.b64decode(re.search(f'<{tag}>([^<]*)</{tag}>', xml)[1])
pos, chars = get('kbd_layout'), get('kbd_chars')
rec = bytes(g['create_MSX_block'](0, 0, {'type': 'KBD LAYOUT', 'count': 0}))
assert rec[12:15] == bytes(3), 'an old record is not kind 0'
P, C, E = rec + pos, bytes(g['create_MSX_kbd_chars'](chars)), bytes(g['create_MSX_config'](0))
odd = bytearray(rec); odd[12] = 7
U = bytes(odd) + bytes(range(255, -1, -1)) * 2
assert len(C) >= 2 * 528, 'the table needs two parts for the torn case'
packs = {'chars': C + P + E, 'plain': P + E, 'unknown': C + U + P + E, 'unklast': C + P + U + E, 'torn': C[:-528] + P + E, 'reversed': P + C + E}
def fill(text):
    t = bytearray(pos)
    for a, v in re.findall(r"9'h([0-9A-F]{3}) *: *kbd_keypad = 8'h([0-9A-F]{2});", text):
        if t[int(a, 16)] == 0xFF: t[int(a, 16)] = int(v, 16)
    return t
new = fill(open('rtl/peripheral/slots/memory_upload.sv').read())
old = fill(subprocess.check_output(['git', 'show', oldrev + ':rtl/peripheral/slots/memory_upload.sv'], text=True))
for n, d in packs.items():
    open(f'{out}/{n}.bin', 'wb').write(d)
    for sub, t in (('', new), ('old_', old)):
        open(f'{out}/{sub}{n}.pos.hex', 'w').write(''.join('%02X\n' % b for b in t))
open(f'{out}/chars.chr.hex', 'w').write(''.join('%04X\n' % int.from_bytes(chars[i:i+2], 'little') for i in range(0, len(chars), 2)))
print(len(chars) // 2)
PY
) || { echo "KBDUPLOAD RESULT FAIL (packs)"; exit 1; }
mkdir -p "$OUT/oldpacks"; cp "$OUT"/packs/*.bin "$OUT/packs/chars.chr.hex" "$OUT/oldpacks/"
for f in "$OUT"/packs/old_*.pos.hex; do b=$(basename "$f"); cp "$f" "$OUT/oldpacks/${b#old_}"; done

run() {  # name, loader, keyboard, dir, defines, extra plusargs
   local d=$OUT/$1; mkdir -p "$d"
   [ -x "$d/tb" ] || verilator --binary --timing -j 2 -Wno-fatal -Wno-lint -Wno-style -Wno-ENUMVALUE $5 --top-module tb_kbd_upload -Mdir "$d" -o tb \
      rtl/package.sv rtl/peripheral/slots/mapper_detect.sv sim/keyboard/spram_stub.sv "$2" "$3" sim/keyboard/tb_kbd_upload.sv > "$d/build.log" 2>&1 \
      || { grep -A3 '%Error' "$d/build.log" | head; echo "BUILD FAILED"; return; }
   "$d/tb" +dir="$4" +words="$WORDS" $6 2>&1 | grep -E "^(FAIL|KBDUPLOAD|chars|plain|unk|torn|reversed)"
}
U=rtl/peripheral/slots/memory_upload.sv; K=rtl/peripheral/keyboard.sv; fail=0
git show "$OLDREV:$U" > "$OUT/old_upload.sv"; git show "$OLDREV:$K" > "$OUT/old_keyboard.sv"
sed 's/ && !kbd_chars) ? kbd_keypad/) ? kbd_keypad/'                 $U > "$OUT/m_fill.sv"    # keypad fill on the characters
sed "s/^ *kbd_chars_valid *<= 1'b0;//"                               $U > "$OUT/m_stale.sv"   # the last machine's table stays
sed "s/kbd_we  <= ~kbd_skip;/kbd_we  <= 1'b1;/"                      $U > "$OUT/m_kind.sv"    # an unknown kind is loaded
sed "s/if (kbd_final) kbd_chars_valid/if (kbd_chars) kbd_chars_valid/" $U > "$OUT/m_torn.sv"  # valid on any part
run core "$U" "$K" "$OUT/packs" "" "" > "$OUT/core.txt" &
run old "$OUT/old_upload.sv" "$OUT/old_keyboard.sv" "$OUT/oldpacks" "-DOLDCORE" "" > "$OUT/old.txt" & wait
run old "$OUT/old_upload.sv" "$OUT/old_keyboard.sv" "$OUT/oldpacks" "-DOLDCORE" "+reversed" > "$OUT/oldrev.txt"
for m in fill stale; do run m_$m "$OUT/m_$m.sv" "$K" "$OUT/packs" "" "" > "$OUT/m_$m.txt" & done; wait
for m in kind torn; do run m_$m "$OUT/m_$m.sv" "$K" "$OUT/packs" "" "" > "$OUT/m_$m.txt" & done; wait
echo "== core"; cat "$OUT/core.txt"; grep -q "KBDUPLOAD PASS" "$OUT/core.txt" || fail=1
echo "== core $OLDREV, same packs"; cat "$OUT/old.txt"; grep -q "KBDUPLOAD PASS" "$OUT/old.txt" || fail=1
for m in oldrev m_fill m_stale m_kind m_torn; do
   if grep -q "KBDUPLOAD FAIL" "$OUT/$m.txt"; then echo "$m: caught ($(grep -m1 '^FAIL' "$OUT/$m.txt"))"; else echo "$m: NOT CAUGHT"; tail -3 "$OUT/$m.txt"; fail=1; fi
done
[ $fail = 0 ] && echo "KBDUPLOAD RESULT PASS" || echo "KBDUPLOAD RESULT FAIL"
exit $fail
