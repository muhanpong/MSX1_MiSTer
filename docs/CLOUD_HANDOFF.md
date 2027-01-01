# Continuing from the remote repository alone (cloud session handoff, 2026-12-21)

This is the entry point for a session that has only `github.com/muhanpong/MSX1_MiSTer` -- no
local PC, no ROM collection. It says what is where, what can be done there, what
cannot, and how to set the tools up. Reports to the user are in Korean; commits and docs in English.

## Branches

| Branch | What | State (2026-12-21) |
|---|---|---|
| `V9968_Geo3D` (default) | The main line: MSX2/MSX2++ core with HRA!'s V9968 VDP, Geo3D, Y8960 cartridge, MoonSound, MSX-AUDIO, turbo R | Latest rbf in `releases/`: 20261229a (d396997, partly board-tested: item 7 below). Latest GitHub release seen (2026-12-24): `v9968-20261207a` (rbf b6886f8); newer ones are for the user to publish. Board-tested up to `v9968-20261124a` |
| `nextz80_v9990` | V9958 core + V9990 (GFX9000) | Release `nextz80_v9990-20261124a` (450201f), board-OK |
| `nextz80` | V9958 known-good control. Frozen for VDP changes; VDP-independent features may be ported | 8 local commits (MSX-AUDIO add-on, JoyMega, 2026-11-10..13) are on `wip/nextz80-20261113`, not on `nextz80` |
| others (`opl4_scratch`, `cpuswap*`, `rz80`, ...) | Older experiments of other sessions | Not part of this handoff |

The upstream core was renamed `MiSTer-devel/MSX1_MiSTer` -> `MiSTer-devel/MSX_MiSTer` (core name
`MSX`, folder `games/MSX`). This fork still uses `MSX1` everywhere. It forked in 2025-04 and was
never merged back (about 700 commits apart); take single fixes by hand.

## Where the state is written down

- `Readme.md`, `docs/README_details.md` -- features, releases, known issues.
- `rtl/video/v9968/ORIGIN.md` -- which upstream V9968 commit (now 48d867f, v0.99.16) and every local change, with the reason.
- `rtl/peripheral/SOUND/y8960/upstream/UPSTREAM.md`, `rtl/peripheral/SOUND/y8960/y8960_cart.sv` (header) -- the Y8960 cartridge, imported at upstream 5ee9efb (2026-12-24, v0.9.23).
- `tools/CreateMSXpack/PACKBUILDER.md` -- the pack builder page and its tests.
- `tools/y8960test/README.md` -- the Y8960 spec test ROM.
- `docs/handoff_*.md`, `docs/NEXT_PROMPT_*.md` -- older session handoffs (by date).

## Open work (in order)

0. **Y8960 v0.9.20/21 done 2026-12-23, in rbf 20261223a**: PCM at 7FE0h/7FE1h
   (upstream's tr_pcm replaces the `pcm_cart` mode of turbor.sv), OPL2_SEL (7FFFh bit 4). Upstream
   checked that day: Y8960 2228ece (v0.9.21), V9968 48d867f (v0.99.16, nothing new). openMSX
   follows the Y8960 up to v0.9.19.
   **Upstream 1a6e9f9 (2026-12-24) taken the same day, in rbf 20261224a (board: item 7):** A5h/7FE1h bit 0 is
   0 = output at once, 1 = hold to the next 15.7 kHz step (the reverse of v0.9.21 and of item 1),
   a write to A4h/7FE0h restarts the counter, and bit 1 = 0 mutes the whole cartridge. The mute
   is by the user's choice not upstream's: there it holds from the reset on, here only once
   A5h/7FE1h has been written (`mute_armed`, y8960_cart.sv), because BIOS v0.5.7 and older
   software never write it. On a turbo R the I/O write to A5h now
   reaches the cartridge too, A4h still does not. The machine's chips that play the cartridge's
   parts are muted in msx_slots.sv: the card, the SCC of its slot, the OPLL if it is the only one.
   BIOS v0.5.8, published 2026-12-26, writes 7FE1h = 03h in its INIT and plays with A5h = 03h, the
   buffer rule of 20261224a (20261223a has the reverse); read in the ROM, not run.
   **Taken 2026-12-29, in rbf 20261229a (board: item 7):** Y8960 v0.9.23 (5ee9efb), only `tr_pcm.v`: the PCM step
   is 1368 clocks instead of 1364, a write to A4h restarts the counter only with SEL (bit 3) = 0,
   the comparator (bit 7) compares D/A codes. And `vdp_cpu_interface.v` is upstream's V9968 file
   again: FH is set with IE1 off too (`rtl/video/v9968/ORIGIN.md`, last section). V9968 upstream
   was still 48d867f on 2026-12-26.

1. **Done 2026-12-21, in rbf 20261221a; reversed again by upstream 1a6e9f9, see item 0.** **Y8960 PCM, A5h bit 0 is inverted** (a defect in the release): in the cartridge mode
   (`rtl/peripheral/turbor/turbor.sv`, input `pcm_cart`) bit 0 must mean 0 = double buffer,
   1 = single buffer, the other way round from the turbo R. Sources: upstream Y8960
   `src/tr_pcm/tr_pcm.v` (`ff_adda`), openMSX `src/memory/Y8960Cartridge.cc` (`Pcm::update`).
   Update `sim/turbor_pcm/run.sh` (add a buffered / unbuffered case for each mode).
2. **Done 2026-12-21, in rbf 20261221a (board check pending), by the user's choice against the
   current upstream**: the cartridge from v0.9.17 (upstream 12bd170, 2026-11-22) and openMSX from
   749125099 (22.0-253) take START as written again, the Y8950's rule; test 15 passed on openMSX
   22.0-244, between 913003062 and that revert. Kept here: RESET first with a Y8960 in a slot
   (`y8960_i` into `ymf278b_top`, `sim/msx_audio/run_pcmbsy.sh`).
   **Y8960 PCM_BSY rule**: `rtl/peripheral/SOUND/msx_audio/y8950_addon.sv` line ~211 sets
   PCM_BSY from R#07 START as written (the Y8950). With a Y8960 in a slot, RESET applies
   first: writing A1h must leave it 0. Needs a mode input; the MSX-AUDIO card keeps the Y8950
   rule. `tools/y8960test` test 15 checks it (openMSX passes it, the core is expected to fail).
3. **Y8950 ADPCM EOS** (MSX-AUDIO and Y8960): compare `y8950_addon.sv` with openMSX 250fa81 --
   reading: EOS with the last byte, then wrap to the start with two dummy reads; writing: EOS
   92-104 cycles after the last byte.
4. **V9990 overscan line interrupt** (`nextz80_v9990`): openMSX 34dfa23 -- in B0/B2/B4 the IL
   counts from the first line of the normal display (41 lines later PAL, 14 NTSC).
5. Readme links: `MiSTer-devel/MSX1_MiSTer` -> `MiSTer-devel/MSX_MiSTer`.
6. Decisions for the user: OPLL rhythm in opposite phase (Y8960 v0.9.18) -- only while a Y8960
   is in a slot (as openMSX does) or not at all; whether to rename the fork to `MSX`.
7. Report from the user, 2026-12-24: a title that takes the Y8960's OPM was silent with the
   cartridge in slot B. The cause was in the title, not here: it looked for the cartridge by
   `7FFFh` <- 78h reading 00h, which reads 10h since v0.9.20 (OPL2_SEL, bit 4), so it never set
   the enabler, and MoonSound is off while a Y8960 is in a slot. With 68h / 00h instead (and
   87h / 87h) it sounds. Same in full-machine
   simulation, a stand-in BIOS image in the slot (with no image at all the slot is empty and
   nothing answers: `sim/fullsys/yprobe/run.sh`, `nobios`): 40h device 80h reads 7Fh, 78h -> 10h, 68h -> 00h, 87h -> 87h,
   OPM timer A at 800 = 4.004 ms, `audio_l` 7761 with the enabler at 04h and 0 with it at 00h.
   **Board, 2026-12-25, rbf 20261224a (the user): that title plays, SCC games and games on the
   machine's own FM play.** Machine packs and slots were not said.
   **Board, 2026-12-29, rbf 20261229a (the user): Knightmare 224 and ASO 224 run (the FH rule), a
   three-band SCREEN 8 scroll test (line interrupts, scroll, page and bank changed per band) runs,
   and the three of 20261224a still do.**
   Still waiting for, on 20261229a: a stable HDMI picture over a longer time; Y8960 sound with BIOS
   v0.5.7 on a machine that is not a turbo R (`CALL MUSIC`; the mute must not hold); `CALL PCM PLAY` with
   BIOS v0.5.8 on a machine that is not a turbo R (the user: later); the spec test 1.2
   (`releases/Y8960_SPECTEST_20261224_d09eb91.rom`: 15, 19 and 20 expected to PASS); and, as their
   code changed too, the turbo R's own PCM, MSX-AUDIO and MoonSound titles without the Y8960.
   Older: Stadium Hero V9968 self-check ROMs (border colour), the V9990 Reset & Detach boot
   failure (plain OSD reset / V9990 off), the synthesized Nextor MegaFlashROM image with a VHD.
8. **After rbf 20261229a (2026-12-31): built as 20261231a (6cb1c2f3, SEED 56), sent to the user, not
   board-tested, not in `releases/` yet.** From the review of upstream
   `MiSTer-devel/MSX_MiSTer` (main 5c2ea97d, 2026-12-28; 672 commits this fork does not have, taken one by one):
   - `sys/ascal.vhd` is upstream's 811fc6e5 (50825d25 "shorten the long timing paths" + 811fc6e5): the HDMI
     clock missed in 9 of 25 V9968 fits. Same picture, three HDMI clocks later: `sim/ascal/run.sh`.
     The rest of `sys/` stays (upstream's new hps_io changes `ioctl_addr` at the end of a download).
   - PSG: A0h-A3h only on a turbo R (an OUT to the PCM ports A4h / A5h also hit the PSG), and a read
     changes nothing (upstream 577fff84): `sim/fullsys/psgprobe/run.sh`.
   - RTC: no date carry at noon in 12 hour mode, CR in every block, block 1 reads back (upstream
     17194499, 0f08067e; own code): `sim/run_rtc.sh`.
   - The two CPU contexts of a turbo R, from `nextz80_v9990` (ed6e878, board-OK there since 20261031a):
     `rtl/cpu/cpuswap/sim/indep/run.sh`.
   PSG and RTC are the same on `nextz80_v9990` and `nextz80` and still to be taken there, with the
   interlace field flag (`VGA_F1`, upstream 71350cd9, 5daa4e59) and the VBLANK line with R#18
   (9b4e1ae4, to be reproduced first).
9. **For the rbf after 20261231a, in the source, in no rbf yet:**
   - PC keyboard layouts (upstream's `keyboard.sv` and `tools/CreateKeyMap`, main of 2026-12-28): a key
     types the character of the PC layout, whatever keys the machine needs for it. Eight layouts; the
     machine's table comes in the pack (`<kbd_chars>`), so it needs packs made after 2026-12-31. Old packs
     and old cores keep working: `tools/CreateKeyMap/README.md`, "In a pack". By position as before when
     the OSD row is at 0. Left Alt = GRAPH, right Ctrl = CTRL and the JIS ro and kana keys are new in both
     modes (`memory_upload.sv kbd_keypad`). On the whole machine: `sim/fullsys/kbdprobe/run.sh <pack>`.
     **The OSD row `PC keyboard` offers `Positional,US`** (status 117), by the user's choice: one bit is
     what there was. The other seven layouts stay in the ROM and can be offered by a wider field, but no
     free bits in a row are left: that needs the SCC channel mutes (69:65).
     To publish with that rbf, not before: `packbuilder.html` to `muhanpong.github.io` (`stable`) and
     `releases/MSX_Pack_Forge.html`.
   - Geo3D fill moved from status 35 to 59: 35 was the top bit of slot B's mapper. Not 45, which is
     MoonSound in the V9958 and V9990 cores: all three are `MSX1` and share `MSX1.CFG`.
   - 59 and 117 may hold a 1 from old options, so both rows can come up set after the update: look once.
   - Status bits left: only 45, and that one is not usable. The next option has to replace one.
   - **Timing of clk_sdram and clk_vdp** (the user's OK, 2027-01-01): the arbiter picks in one clock and
     issues in the next, the V9968 gets its words, its reset and the shared-edge mark with 7.76 to
     11.64 ns instead of 3.88, the loader's data has two clocks. What, why, and the controls:
     `docs/sdram_tdm_design.md` 16. `MSX1.sdc` now has exceptions that are only right for this frame and
     these clocks: `sim/v9968_vram/run_edge.sh` (in `run_gates.sh`) measures them; run it after any change
     to the frame, the PLL or `RELEASE_PH`. Seeds: "rbf builds in the cloud" below. Not board-tested:
     everything uses the SDRAM, so look at the boot, a large ROM, V9968 titles and MoonSound.
   - Open, found on the way: `sim/fullsys/vprobe/run.sh` wants `mut_nowait` (a turbo Z80 that does not wait
     for the V9968) to FAIL, but with the C-BIOS MSX2 pack it passes, on the code before the timing
     work (c9879e35) as well. In October (FS-A1FX pack) one wrong byte gave it away. The probe needs a
     phase that reads port 98h back to back at 21.48 MHz; until then it does not prove the wait.

Facts worth knowing before touching the V9968:
- Its line interrupt window is screen lines -1..233 whatever the mode (`vdp_timing_control_ssg.v`
  `ff_line_interrupt_mask`); openMSX / a real V9958 run until the line counter reset (60 Hz
  212 lines: 0..244; 50 Hz: up to 255).
- 4 MB VRAM: R#28 CPU bank, R#29 [3:0] BG / [7:4] sprites, R#30 [3:0] source / [7:4]
  destination; writable only with Port#4 lock = 0 and V58 = 0. The G6/G7 interleave applies
  inside a bank and is off with SP3 (R#20 bit 3).
- The core's VRAM reads use one 16-bit SDRAM in BL=2 (`rtl/peripheral/sdram_tdm.sv`, ps 10/11),
  the same scheme HRA! prepares for the Tang Primer 25K.

## What a cloud session can do

| Work | Tools | Notes |
|---|---|---|
| RTL edits, Verilator benches and gates | verilator >= 5.020 (`--timing`), make, g++ | Every bench writes to `$OUT` (pass `OUT=/tmp/...`; the defaults point at `/data/_claude/tmp`) |
| CPU benches (`rtl/cpu/cpuswap/sim/run.sh`) | + GHDL (4.x or 6), sjasmplus | `GHDL=`, `SJASMPLUS=` |
| Pack builder page and its tests (`tools/CreateMSXpack/test_*.sh/js`) | node, `playwright-core`, a Chromium | `NODE_PATH=<dir with playwright-core>`, `CHROME=<chromium binary>`; stand-in ROMs, no ROM store needed |
| Whole-machine benches (`sim/fullsys/yprobe/run.sh`, `spectest.sh`: the Y8960 spec test ROM) | + GHDL 6 for `sim/fullsys/prep.sh` | no BIOS needed: `python3 createMSXpack.py` in a copy of `tools/CreateMSXpack` makes the C-BIOS packs; `RAMSUB=2 .../yprobe/run.sh "MSX2 - C-BIOS.MSX"` |
| `tools/y8960test`, `tools/vdptools` builds | sjasmplus, python3 | `SJASMPLUS=<path>` |
| rbf builds (`tools/sdram128/compile.sh`) | Quartus 17.0.2 Lite in a Docker image | "rbf builds in the cloud" below |
| Docs, Readme, release notes | | |

Setup. Checked on 2026-12-21 from a clean clone (Verilator 5.052, GHDL 6.0, node 24, sjasmplus
1.24.1, playwright-core 1.66.1): quick checks a-d below PASS.
- **Ubuntu 24.04 or later**: apt gives Verilator 5.020 (the minimum: `--timing`) and GHDL 4.1.
  **Ubuntu 22.04's apt is too old** (Verilator 4.038, GHDL 1.0, node 12): build Verilator >= 5.020
  and GHDL from source there.
- **Node >= 20** (playwright-core needs it): from NodeSource or nvm, not apt (24.04's apt node is 18).
- sjasmplus needs its submodules (`--recursive`), else `LuaBridge/LuaBridge.h` is missing.
- Found in a cloud session on 2026-12-21 (Ubuntu 24.04, 4 cores, 16 GB, root):
  - **apt's Verilator 5.020 runs a-d but not `run_gates.sh`**: every gate stops at its build,
    `sim/sdram_tdm/sdram_chk.sv:88: Unsupported tristate construct`. Verilator 5.052 from source
    builds and passes them (`git clone --depth 1 -b v5.052 https://github.com/verilator/verilator`;
    apt `autoconf flex bison help2man libfl-dev`; `autoconf && ./configure --prefix=<dir> && make
    -j && make install`, about 6 minutes on 4 cores). With it and the compile cap below,
    `run_gates.sh` gave GATES PASS (all six it had then) at 2192943 in about 45 minutes.
  - **apt's GHDL 4.1 declares `alu_q` twice in the T80s netlist**, so `rtl/cpu/cpuswap/sim/run.sh`
    and `sim/fullsys/prep.sh` (hence `tools/check_pins.sh`) fail. GHDL 6.0.0's release tarball
    works: `https://github.com/ghdl/ghdl/releases/download/v6.0.0/ghdl-mcode-6.0.0-ubuntu24.04-x86_64.tar.gz`.
    Delete `sim/fullsys/gen/` after switching GHDL.
  - **gawk**: the cpuswap bench uses `strtonum`; Ubuntu's default awk is mawk (`apt install gawk`).
  - **16 GB is not enough for `sim/v9968_vram/run.sh` as it is**: it builds its 12 phases at once
    with `-j 4` each (48 compilers at about 400 MB), and the OOM killer takes compilers, which
    shows as build failures. Without editing the scripts: Verilator's makefile runs
    `$(OBJCACHE) $(CXX)`, so `OBJCACHE=<script>` where the script takes one of N `flock` slots
    and then `exec ccache "$@"` caps the compiles (N = 8 was fine).
  - `tools/check_pins.sh`: `tools/pinmissing_baseline.txt` is sorted in another locale and `comm`
    stops the script (`set -e`) here; compare the two lists sorted with `LC_ALL=C`.
  - `deb.nodesource.com` and `cdn.playwright.dev` may be closed to the session; a preinstalled
    node >= 20, `npm i playwright-core` and an existing Chromium (`CHROME=`) are enough.
  - Stopping a bench through the process group of whatever started it can miss it: here
    `run_gates.sh` had a group of its own, ran on and wrote into the next run's `OUT`. Start a
    long bench with `setsid` and stop it by that session, and give each run its own `OUT`.
```
sudo apt-get install -y verilator ghdl build-essential python3 git cmake          # 24.04+
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash - && sudo apt-get install -y nodejs
git clone --depth 1 --recursive --shallow-submodules https://github.com/z00m128/sjasmplus && make -C sjasmplus -j && export SJASMPLUS=$PWD/sjasmplus/sjasmplus
mkdir -p ~/pw && (cd ~/pw && npm i playwright-core playwright && npx playwright install chromium)
export NODE_PATH=~/pw/node_modules CHROME=$(ls -d ~/.cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell | head -1)
```
Paths: the scripts take every tool and scratch location from `tools/env.sh` (sourced, not run),
which finds the original PC's set-up when it is there and uses the PATH and `$TMPDIR` anywhere
else. No other tracked script hard-codes a path of that PC (checked 2026-12-21).

| Variable | Default here (original PC) | Default elsewhere |
|---|---|---|
| `TOOLS_PREFIX` (put first in PATH) | `/home/linuxbrew/.linuxbrew/bin` (Verilator 5) | nothing: the PATH as it is |
| `SCRATCH` (big output; `OUT=` still wins) | `/data/_claude/tmp` | `$TMPDIR` or `/tmp` |
| `SJASMPLUS` | the original PC's sjasmplus | `sjasmplus` on the PATH |
| `Q` (Quartus bin) | Quartus Prime Lite 17.0 | where `quartus_sh` is on the PATH |
| `MSX_PACK` (sim/fullsys machine pack) | the original PC's FS-A1GT 2 MB pack | none: the probes ask for one |

Set `SJASMPLUS`, `Q` or `MSX_PACK` to an empty value to say there is none; the scripts that need
it stop with a message. Check `verilator --version` yourself: it must be 5.020 or later.

Quick checks that need nothing outside the repo:
```
OUT=/tmp/tpcm sim/turbor_pcm/run.sh                               # GATE PASS
tools/y8960test/build.sh                                          # prints the ROM's sha1
(cd tools/CreateMSXpack && TMPDIR=/tmp ./test_fwpack_all.sh)      # RESULT PASS: every FW pack
(cd tools/CreateMSXpack && node test_dragdrop.js $PWD/packbuilder.html)   # RESULT PASS
node tools/CreateMSXpack/test_allpacks_synth.js                   # ALLPACKS RESULT PASS: page = Python, every pack
python3 tools/confstr/check_status_overlap.py                     # STATUS BITS: PASS
python3 -m unittest discover -s tools/CreateKeyMap/tests          # OK
OUT=/tmp/kb sim/keyboard/run.sh; OUT=/tmp/kbu sim/keyboard/run_upload.sh   # KEYBOARD / KBDUPLOAD RESULT PASS
OUT=/tmp/gates sim/v9968_vram/run_gates.sh                        # GATES PASS (long)
```

## rbf builds in the cloud

Done on 2026-12-21 for rbf 20261221a (4 cores, 16 GB, root, Docker installed but not running).
Intel's own downloads were not usable: `download.altera.com` answers 403 and the paths tried on
`downloads.intel.com` lead to its 404 page. The community image `theypsilon/quartus-lite-c5:17.0.2`
on Docker Hub (not from Intel) has Quartus Prime Lite 17.0.2 Build 602 with Cyclone V; digest
`sha256:42e6c06da3af486f9cfea74acb5c1af9b63a77d0f16e3bf093215216e209b7ad`, 3 GB to download, 8.3 GB
unpacked, no login. Docker Hub limits anonymous pulls per address and hour, and the address is
shared: on `TOOMANYREQUESTS` try again later.
```
(setsid dockerd > /tmp/dockerd.log 2>&1 < /dev/null &); sleep 10      # again after a container restart
docker pull theypsilon/quartus-lite-c5:17.0.2
mkdir -p ~/qshim /tmp/qtmp && cat > ~/qshim/_q <<'EOF'
#!/usr/bin/env bash
P=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
exec docker run --rm --network none -v "$P:$P" -v /tmp/qtmp:/tmp/qtmp -w "$PWD" -e HOME=/tmp -e REV \
   --entrypoint "/opt/intelFPGA_lite/quartus/bin/$(basename "$0")" theypsilon/quartus-lite-c5:17.0.2 "$@"
EOF
chmod +x ~/qshim/_q; for t in map fit sta asm sh; do ln -sf _q ~/qshim/quartus_$t; done
cp -a MSX1_MiSTer s42 && cd s42 && mkdir -p output_files       # one copy of the project per seed
TMPDIR=/tmp/qtmp Q=~/qshim REV=MSX1_V9968 ASM=1 SEED=42 tools/sdram128/compile.sh
```
- `TMPDIR` must be a directory the wrapper mounts: `check_timing.sh` passes a `mktemp` file to
  `quartus_sta`.
- Two seeds at once fit in 16 GB (about 2 GB each in map, up to 4 GB seen in fit): map 8 minutes,
  fit 33. `compile.sh` refuses to start while it sees another Quartus; run the second one under
  `unshare -p -f --mount-proc`.
- Quartus rewrites `MSX1.qpf` in the copy: build in a copy, never commit that.
- **A change anywhere can change how the SDRAM controller is synthesised.** 9f156fd (Y8960 PCM
  volume as a one-step multiply) left `sdram_tdm.sv` untouched, but the map report had it at 1036
  ALUTs instead of 1115, and 10 seeds out of 10 failed, 7 of them in clk_sdram. With the multiply
  in two registered steps (76f0820) it is at 1105 and SEED 44 passes: rbf 20261223a, +0.046 ns,
  all four corners pass. The margin stays thin: 41, 42, 43, 47 and 48 fail (-0.064 to -0.490 ns),
  mostly on the HDMI and V9968 clocks. The previous release's code passes at 42 and 43 of 41-44.
  At d09eb91 SEED 44, the first one tried, passes: rbf 20261224a, +0.084 ns, Slow -40 C +0.004 ns.
  At d396997 one seed of nine meets all four corners: SEED 49, rbf 20261229a, +0.043 ns, Slow -40 C
  +0.082 ns. 43 and 48 pass the default corner (+0.016, +0.000) but miss Slow -40 C on the HDMI
  clock (-0.175, -0.133); 41, 42, 44, 45, 46 and 47 fail (-0.029 to -0.649), all in clk_vdp, 41 and
  47 also in clk_sdram hold.
  So when seeds that used to pass fail by tenths of a ns: compare `|sdram_tdm:sdram|` in
  "Resource Utilization by Entity" of the two map reports (map alone, 9 minutes) and fit the
  previous release at the same seed before trying more seeds.
- At 6cb1c2f3 one seed of twelve meets all four corners: SEED 56, rbf 20261231a, +0.100 ns, Slow -40 C
  +0.010, Fast +0.770 / +0.801. SEED 50 has +0.073 at Slow 100 C but -0.041 at Slow -40 C: no rbf.
  The other ten (44, 46, 48, 49, 51-55, 57) miss by 0.007 to 0.728 ns in clk_sdram or clk_vdp. With the
  new `ascal.vhd` the HDMI clock has +0.618 to +0.917 ns (Slow 100 C) in all twelve.
- **With the timing work of 2026-12-31 (item 9) four seeds of five meet all four corners** (smallest setup
  slack of the four): 44 +0.092, 46 +0.081, 52 +0.049, 56 +0.015; 51 misses by 0.048 ns in MoonSound's
  mixer (`pc_r_sel` -> `pc_r_mul`, clk_sdram). Of the same five only 56 passed at 6cb1c2f3. 44 and 51
  were fitted with the final `MSX1.sdc`, the other three without its last rule (`set_min_delay`), which
  only drops a hold check. What is left is mostly the SDRAM pins (+0.05 to +0.11, hardly moves with the
  seed), the wire `dq_n` -> `dq_n2` (56) and MoonSound's multipliers.
- Judge hold as well as setup, in all four corners: two fits met every setup and missed hold by 0.1 to 0.5 ns.
- At c3ba45b: SEED 41 -0.009 ns (clk_vdp, V9968 screen mode path: no rbf), SEED 42 +0.009 ns.
  `check_timing.sh` judges the default corner only (Slow 100 C); run the other three before a release. SEED 42 in the others: Slow -40 C
  setup -0.091 ns (HDMI clock), both Fast corners pass. Whether earlier releases met Slow -40 C is
  not recorded here.
- Release rbf names, from 20261221a on: the core name tells the VDP -- `MSX1v_` for a core with the
  V9968, `MSX1n_` for one with the V9990: `releases/MSX1v_<yyyymmdd><letter>_sdram128v9968_<commit>.rbf`.
  Files up to 20261207a keep their `MSX1_` names.

## What a cloud session cannot do

- **GitHub releases.** Creating, editing or deleting one answers 403 ("not permitted for this
  session type", 2026-12-22); pushing commits works. Hand the user the notes and the rbf's path.
- **Board tests.** Only the user can run them; ask only when the result decides something.
- **Anything needing copyrighted images**: machine BIOS ROMs and packs (`sim/fullsys` boots a
  real pack), `y8960bas.rom` (personal use only, never commit it), game traces with original
  assets, openMSX runs with real machines (C-BIOS works without ROMs). openMSX as an oracle
  needs a build from source plus the user's system ROMs.
- **Pages** (`muhanpong/muhanpong.github.io`, branch `stable`, `MiSTer/packbuilder.html`) needs
  push rights to that repository. Every `packbuilder.html` change goes there too.

## Working rules

- Commit as `-c user.name=muhanpong -c user.email=muhanpong@naver.com` (never `git config`).
- Ask before pushing and before asking for a board run.
- Every change gets a check that fails without it (a mutant or the previous file); report the
  numbers with their negative control.
- Wait for a process by its PID or a result file, never `until ! pgrep -f "<text>"` (it matches
  its own command line).
- The V9968 RTL carries HRA!'s terms (no sale or commercial use without written permission);
  free releases with the headers and `ORIGIN.md` kept are fine.
