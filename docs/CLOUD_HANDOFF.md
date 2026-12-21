# Continuing from the remote repository alone (cloud session handoff, 2026-12-21)

This is the entry point for a session that has only `github.com/muhanpong/MSX1_MiSTer` -- no
local PC, no Quartus, no ROM collection. It says what is where, what can be done there, what
cannot, and how to set the tools up. Reports to the user are in Korean; commits and docs in English.

## Branches

| Branch | What | State (2026-12-21) |
|---|---|---|
| `V9968_Geo3D` (default) | The main line: MSX2/MSX2++ core with HRA!'s V9968 VDP, Geo3D, Y8960 cartridge, MoonSound, MSX-AUDIO, turbo R | Latest release `v9968-20261207a` (rbf b6886f8). Board-tested up to `v9968-20261124a` |
| `nextz80_v9990` | V9958 core + V9990 (GFX9000) | Release `nextz80_v9990-20261124a` (450201f), board-OK |
| `nextz80` | V9958 known-good control. Frozen for VDP changes; VDP-independent features may be ported | 8 local commits (MSX-AUDIO add-on, JoyMega, 2026-11-10..13) are on `wip/nextz80-20261113`, not on `nextz80` |
| others (`opl4_scratch`, `cpuswap*`, `rz80`, ...) | Older experiments of other sessions | Not part of this handoff |

The upstream core was renamed `MiSTer-devel/MSX1_MiSTer` -> `MiSTer-devel/MSX_MiSTer` (core name
`MSX`, folder `games/MSX`). This fork still uses `MSX1` everywhere. It forked in 2025-04 and was
never merged back (about 700 commits apart); take single fixes by hand.

## Where the state is written down

- `Readme.md`, `docs/README_details.md` -- features, releases, known issues.
- `rtl/video/v9968/ORIGIN.md` -- which upstream V9968 commit (now 48d867f, v0.99.16) and every local change, with the reason.
- `rtl/peripheral/SOUND/y8960/upstream/UPSTREAM.md`, `rtl/peripheral/SOUND/y8960/y8960_cart.sv` (header) -- the Y8960 cartridge, imported at upstream a83d807.
- `tools/CreateMSXpack/PACKBUILDER.md` -- the pack builder page and its tests.
- `tools/y8960test/README.md` -- the Y8960 spec test ROM.
- `docs/handoff_*.md`, `docs/NEXT_PROMPT_*.md` -- older session handoffs (by date).

## Open work (in order)

1. **Done 2026-12-21 (sim only, not in an rbf yet).** **Y8960 PCM, A5h bit 0 is inverted** (a defect in the release): in the cartridge mode
   (`rtl/peripheral/turbor/turbor.sv`, input `pcm_cart`) bit 0 must mean 0 = double buffer,
   1 = single buffer, the other way round from the turbo R. Sources: upstream Y8960
   `src/tr_pcm/tr_pcm.v` (`ff_adda`), openMSX `src/memory/Y8960Cartridge.cc` (`Pcm::update`).
   Update `sim/turbor_pcm/run.sh` (add a buffered / unbuffered case for each mode).
2. **Done 2026-12-21 (sim only, not in an rbf yet), by the user's choice against the current
   upstream**: the cartridge from v0.9.17 (upstream 12bd170, 2026-11-22) and openMSX from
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
7. Waiting for board results from the user: rbf 20261207a in general, Y8960 CANCAN detection
   with a rebuilt FW pack, the Y8960 spec test ROM, Stadium Hero V9968 self-check ROMs (border
   colour), the V9990 Reset & Detach boot failure (plain OSD reset / V9990 off), the
   synthesized Nextor MegaFlashROM image with a VHD.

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
| `tools/y8960test`, `tools/vdptools` builds | sjasmplus, python3 | `SJASMPLUS=<path>` |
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
    `run_gates.sh` gave GATES PASS (all six) at 2192943 in about 45 minutes.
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
OUT=/tmp/gates sim/v9968_vram/run_gates.sh                        # GATES PASS (long)
```

## What a cloud session cannot do

- **rbf builds.** They need Quartus Prime Lite 17.0 with Cyclone V (`tools/sdram128/compile.sh`,
  `Q=<quartus/bin>`), about 7 GB installed and 16 GB of RAM; a build takes about 30 minutes.
  `download.altera.com` answered 403 to a plain request (2026-12-21), so an unattended install
  is not something to count on.
  Without it, stop at a sim-verified commit and leave the build to the local PC. Release rbf
  names: `releases/MSX1_<yyyymmdd><letter>_sdram128v9968_<commit>.rbf`.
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
