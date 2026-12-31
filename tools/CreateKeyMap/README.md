# Keyboard tables of the PC layouts

What the host keyboard types on the MSX, by character instead of by position: a PC layout gives
the character of a key, the machine's table the MSX key that types it. The core reads both
(`rtl/peripheral/keyboard.sv`); without a machine table, or with the OSD row on `Positional`,
a key is the MSX key at the same place, as before.

From `MiSTer-devel/MSX_MiSTer`, `tools/CreateKeyMap`, main of 2026-12-28 (GPL-3.0-or-later,
Copyright (c) 2024 Molekula). The PC layouts and the BIOS measurements are upstream's, unchanged.

| | |
|---|---|
| `core/kbd_tables.py` | makes everything below from `pc/` and `bios/`; format in its header |
| `core/kbd_pc.bin`, `rtl/peripheral/kbd_pc.mif` | the eight PC layouts, built into the core |
| `core/machine/*.bin`, `core/kbd_tables.json` | 29 machine tables and which machine has which |
| `pc/pc_layouts.py`, `pc/pc_layouts.json` | the PC layouts |
| `bios/*.json.xz` | what each key types, measured in the BIOS of 255 machines (xz-packed here) |

Changed here: the packed inputs, the names of this core's machine files (`VARIANTS`), and
`--xml` only adds `<kbd_chars>`; the positional `<kbd_layout>` stays ours.

    python3 tools/CreateKeyMap/core/kbd_tables.py --out /tmp/k --mif /tmp/k/kbd_pc.mif   # must equal the committed files
    python3 tools/CreateKeyMap/core/kbd_tables.py --out /tmp/k --mif /tmp/k/kbd_pc.mif \
            --xml tools/CreateMSXpack/Computer                                           # after adding a machine

## In a pack

`KBD LAYOUT` records of 512 bytes; header byte 12 is the kind, 13 the part, 14 the number of
parts. Kind 1 is the character table (2 parts at most today), kind 0 the positional table, which
is what every pack before 2026-12-31 has. Kind 0 comes last: a core that knows no kinds loads
each record as the positional table and keeps the last. So an old pack works in a new core
(positional only) and a new pack in an old core.

## Tests

    python3 -m unittest discover -s tools/CreateKeyMap/tests     # tables, machine names, OSD row
    sim/keyboard/run.sh                                          # every key of every layout on the matrix, 11 mutants
    sim/keyboard/run_upload.sh                                   # packs into the core, old packs, old core, 4 mutants
    sim/fullsys/kbdprobe/run.sh <pack.MSX>                       # German on the whole machine, 2 controls
    node tools/CreateMSXpack/test_allpacks_synth.js              # page = createMSXpack.py for all packs
