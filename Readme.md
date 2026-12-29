# MSX1/MSX2 for [MiSTer Board](https://github.com/MiSTer-devel/Main_MiSTer/wiki)

A fork of [MiSTer-devel/MSX1_MiSTer](https://github.com/MiSTer-devel/MSX1_MiSTer) that adds
MoonSound (YMF278B/OPL4), turbo R machines with an R800, a Z80 turbo, MSX-MIDI with
MT32-pi support, IKASCC-based SCC+, the ASCII16-X and NEO-8/16 mappers, expanded slots,
standard OSD cheats, extended saves, and a number of VDP accuracy fixes.

---

## 이 포크가 더한 것 / What this fork adds (summary)

**새로 생긴 것 / New**

- **MoonSound (OPL4)** — YMF278B FM + PCM 웨이브테이블 엔진, 2MB 샘플 RAM
  *YMF278B FM plus the PCM wavetable engine, with 2MB of sample RAM.*
- **V9990 (GFX9000)** — rampa069의 V9990 코어를 nextz80에 통합, VRAM 512 KB는 SDRAM, OSD로 On/Off (`nextz80_v9990` 브랜치)
  *rampa069's V9990 core on nextz80, 512 KB VRAM in SDRAM, OSD On/Off (branch `nextz80_v9990`).*
- **turbo R** — FS-A1GT / FS-A1ST 기계 팩, R800과 Z80 실행 중 전환(소프트웨어 또는 OSD), R800 7.16 / 21.5 MHz
  *FS-A1GT / FS-A1ST machine packs; the R800 and the Z80 switch at run time (by software or the OSD); R800 at 7.16 / 21.5 MHz.*
- **Z80 터보 / Z80 turbo** — 3.58 기본에 5.37 / 7.16 / 10.7 / 21.5 MHz 추가. 파나소닉 MSX2+ 방식 포트 토글도 지원
  *5.37 / 7.16 / 10.7 / 21.5 MHz on top of the stock 3.58, plus the Panasonic MSX2+ port toggle.*
- **turbo R 디스크 ROM 합성 / disk ROM synthesis** — MSX-DOS 2.30/2.31 커널과 WD2793 드라이버를 사용자 덤프에서 합성
  *The turbo R disk ROM (MSX-DOS 2.30/2.31 kernel + WD2793 driver), synthesized from your own dumps.*
- **MIDI / MT32-pi** — E8h-EFh MSX-MIDI(어느 기계에나), FS-A1GT 내장 MIDI, 슬롯 B의 μ·PACK, USER 포트 MT32-pi
  *An MSX-MIDI at E8h-EFh on any machine, the FS-A1GT's built-in one, μ·PACK in slot B, and an MT32-pi on the USER port.*
- **SCC+ 정상화 / SCC+ done right** — IKASCC 기반, ch4/ch5 별도 파형. 듀얼 SCC+ 연주 가능
  *IKASCC-based, separate ch4/ch5 waveforms; two SCC+ can play at once.*
- **NEO-8 / NEO-16 매퍼 / mappers** — 최대 64MB, 시그니처 자동 인식 + OSD 수동 선택
  *Up to 64MB, auto-detected by signature or picked by hand in the OSD.*
- **확장 슬롯 / Expanded slots** — 주 슬롯에 서브 슬롯 on/off, 넣을 기능 선택
  *Sub-slots on/off per primary slot, each sub-slot's device chosen in the menu.*
- **치트 / Cheats** — .gg 형식, 자동/수동 로딩
  *.gg format, automatic and manual loading.*
- **세이브 확장 / Extended saves** — ASCII16X와 Yamanooto 매퍼 세이브 지원. OSD의 ASCII16X 항목은 4MB 이하면 ASCII16, 4MB 초과나 ASCII16X 헤더면 ASCII16X. FM-PAC·GameMaster2·Halnote·turbo R 펌웨어 SRAM·RTC 설정은 **SRAM.NVR 파일 하나**에 저장 — **SRAM.NVR은 팩에 들어 있지 않으니 직접 한 번 복사**하고 OSD `SRAM(PAC/Turbo-R/...)`에서 고를 것. SRAM은 쓰기가 멈추면 자동 저장(`SRAM Autosave`)
  *Save support for the ASCII16X and Yamanooto mappers. The OSD's ASCII16X entry is plain ASCII16 up to 4MB, ASCII16X above 4MB or with an ASCII16X header. FM-PAC, GameMaster2, Halnote, turbo R firmware SRAM and the RTC settings are saved in **one file, SRAM.NVR** — **it is not part of the packs: copy it once yourself** and pick it in the OSD under `SRAM(PAC/Turbo-R/...)`. SRAM is saved automatically once writes stop (`SRAM Autosave`).*
- **Video & Audio settings** — 영상 설정과 같은 페이지에 음원별 게인 ±8dB, 뮤트, SCC 채널별 뮤트
  *On the same OSD page as the video settings: per-source gain (±8dB), mute, and per-channel SCC mute.*
- **일시정지 / Pause** — OSD 열림 또는 단축키, 화면에 ⏸ 표시
  *On OSD open or a hotkey, with an on-screen ⏸ indicator.*
- **JoyMega 패드 / JoyMega pad** — MSX 조이스틱 포트에 메가드라이브 6버튼 패드, openMSX와 같은 핀 8 위상 프로토콜
  *A 6-button Mega Drive pad on the MSX joystick port, on the same pin-8 phase protocol openMSX uses.*
- **패드 버튼 / Pad buttons** — 남는 버튼으로 Space·Return·F1을 누르거나 일시정지
  *Spare pad buttons press Space, Return or F1, or pause the machine.*
- **Reset on ROM change** — 롬을 바꿀 때 리셋 대신 기계를 멈춰 두는 선택
  *Hold the machine instead of resetting it while a ROM is swapped.*
- **OPL4 PCM engine3** — 새로 만든 PCM 엔진(20261030c부터 기본, V9968_Geo3D 브랜치와 같은 엔진). openMSX(`YMF278.cc`) 기준 골든 모델과 비트 단위 일치, PCM 2,815 → 1,291 ALM(128.86 MHz 빌드 기준). 이전 엔진은 `MSX1.qsf`의 `PCM_ENGINE3` 줄을 지우고 빌드
  *A rebuilt PCM engine (default from 20261030c, the same engine as on V9968_Geo3D): bit-exact with the openMSX-based golden model, 2,815 → 1,291 ALM for the PCM (128.86 MHz build). Remove the `PCM_ENGINE3` line in `MSX1.qsf` for the previous engine.*
- **OPL4 PCM 엔진 경량화 / Lighter OPL4 PCM engine** (engine2) — 슬롯 상태를 MLAB으로, 당시 전체 설계 31,934 → 29,637 ALM. 플롭 기준 엔진과 lockstep 검증, 실기 확인
  *Slot state in MLAB: the whole design went from 31,934 to 29,637 ALM at the time, verified in lockstep against the flop engine and confirmed on the board.*

**곁들여 고친 것 / Also fixed**

- VDP 버그 두 건 — Zanac EX 타이틀 깨짐, 뿌띠 까미용 공중부양
  *Two VDP bugs: Zanac EX title corruption, Putty Camiyon floating sprites.*
- OPL4·ASCII16X 쪽 수정으로 *Go Figure* 플레이 가능
  *OPL4 and ASCII16X fixes make Go Figure playable.*
- VDP 커맨드 엔진 타이밍을 실측 슬롯 맵으로 교체 (7개 명령 평균 오차 19.4% → 2.8%)
  *VDP command-engine timing replaced with a measured access-slot map (mean error over seven commands 19.4% → 2.8%).*
- MoonSound FM 음정을 YMF278B 샘플레이트로 (+7센트 어긋남 해소)
  *MoonSound FM at the YMF278B sample rate, removing a +7 cent detune.*
- 롬 로드 때 세이브 자동 로드가 리셋에 묻혀 안 되던 문제
  *The .sav auto-load on ROM load no longer gets lost inside the machine reset.*
- OPL4 웨이브 레지스터를 읽으면 쓴 값이 돌아옴 (전에는 reg 2·6 말고 0) — 읽고-고쳐-쓰는 곡 정지 루틴이 팬을 지우던 문제(*Neon Horizon*)
  *OPL4 wave registers read back what was written (all but reg 2 and 6 used to read 0), so a read-modify-write stop routine no longer wipes the pan (Neon Horizon).*
- R#9 LN 전환으로 화면이 끝나지 않는 프레임(오버스캔)에서도 스프라이트 표시 — 위 보더 첫 줄들, LN 1→0 전환 직후
  *Sprites in frames where an R#9 LN switch keeps the display from ending (overscan): on the first top-border lines and right after an LN 1→0 switch.*
- FW PACK 없이 켠 머신이 CONFIG·키보드 배치·`.sav` 자동 로드를 잃던 문제 (MoonSound 펌웨어 검색의 복귀 경로)
  *A machine started without an FW PACK lost its CONFIG, keyboard layout and `.sav` auto-load (the MoonSound firmware search's return path).*
- OPLL은 머신당 한 개 — 내장·슬롯 A·슬롯 B가 같은 7C/7D를 두 번 연주하던 문제
  *One OPLL per machine: built-in, slot A and slot B all share 7C/7D and used to play twice.*
- OSD 로드 중 OPL4 홀드가 플래시 카트 접근 뒤 풀리던 문제 (소스 수정, 실기 미확인)
  *The OPL4 hold during an OSD load dropped once a flash cart had been touched (fixed in source, not yet confirmed on the board).*

**릴리스 / Releases** — `releases/MSX1_20261124a_nextz80_v9990_450201f.rbf` (V9990 P1/P2 표시 중 명령 엔진 대기로 화면 찢어짐 수정, JoyMega OSD 옵션 status[55]; 실기 확인). 직전은 `MSX1_20261031b_nextz80_v9990_a62bef2.rbf`. nextz80 본선의 마지막은 `MSX1_20261030c_nextz80_dqcap_03894c0.rbf`. 이전 rbf는 `releases/`에 그대로 있다
*`releases/MSX1_20261124a_nextz80_v9990_450201f.rbf` (V9990: the command engine waits while a P1/P2 line is fetched, which fixes the torn picture; JoyMega OSD option at status[55]; confirmed on the board). The previous one is `MSX1_20261031b_nextz80_v9990_a62bef2.rbf`. The last nextz80 mainline rbf is `MSX1_20261030c_nextz80_dqcap_03894c0.rbf`. The earlier rbfs stay in `releases/`.*

아래는 항목별 상세 / Details below.

---

## What this fork adds

### MoonSound (YMF278B / OPL4)
Full OPL4 emulation — OPL3-compatible FM plus the PCM wavetable engine.

- Ports `0x7E/0x7F` (WAVE) and `0xC4-0xC7` (FM), `/WAIT` and `/INT` handled like the real cartridge
- 2MB sample RAM in addition to the wavetable ROM
- Wave registers read back what was written, as `regs[reg]` does in openMSX (software that
  reads, modifies and writes back the pan / LFO registers keeps them)
- Menu: `MoonSound On/Off`, `PCM Mute`, `FM Mute`, `PCM Volume`, `FM Volume` (2 dB steps), `Debug Overlay`
- Requires the `yrw801.rom` wavetable — supplied through the **FW PACK** (see below)
- The wavetable is loaded **only when the machine pack carries a `MOONSOUND` device record**
  (`<device typ="MOONSOUND" ...>` in the pack's XML). The OSD `MoonSound` switch alone does not
  load it: on a pack without the record the FM side plays but the PCM side reads an empty wave
  ROM, so PCM sound effects are missing or very weak. The debug overlay shows it — row 0
  (`ROM Base Set`) stays red.
  - Packs for the MSX2+ and turbo R machines (FS-A1FX / WX / GT / ST, HB-F1XV) already carry the record.
  - Plain MSX2 packs do not. `Computer/Panasonic/Panasonic FS-A1F basic MoonSound.xml` and
    `Computer/Sony/Sony_HB-F1XDmk2_MoonSound.xml` are the stock packs plus that one record;
    for any other pack, add the same `<device>` line to its XML and rebuild with `createMSXpack.py`.
  - The record occupies no slot (it sits outside `<primary>`): slot A and B stay free for cartridges.

The PCM engine is validated against a bit-exact golden harness derived from the openMSX
`YMF278.cc` model, and the FM side against Nuked-OPL3.

### OPL4 PCM engine3 (default from rbf 20261030c)
A from-scratch PCM engine (built in the `opl4_scratch` work, the same file as on the
V9968_Geo3D branch). Per 44.1 kHz frame a control pass reads the registers and computes
pitch, position, envelope, LFO and the sample addresses for all 24 slots at the frame edge,
and a data pass consumes the wave data at fixed slot times; memory requests go out as soon
as the control pass has them, so the SDRAM latency is hidden behind the lead.

- Bit-exact with the openMSX-based golden model (at 85.909 MHz: 23 of 24 scenarios; the
  last only overlaps the bench's next-frame register writes, a one-sample shift on hardware).
- A sample pair is an aligned 4-byte read; `sdram.sv` returns one word a request, so
  `rtl/msx.sv`'s ch4 bridge reads the pair as two words. Measured on this controller: no late
  fetch at the guaranteed load, and a Neon Horizon replay (wave upload included) identical to
  an ideal-memory run.
- A fetch that misses its time keeps the slot's previous sample and is counted (one sample
  of one voice); pitch and envelope keep running.
- The reg 6 write WAIT is openMSX's 28 master clocks.
- Previous engine (engine2, the MLAB engine below): remove the `PCM_ENGINE3` line in `MSX1.qsf`.
- Confirmed on the board 2026-10-30 (Neon Horizon: ROM and uploaded waves, loops).
- The withdrawn 20261030a had the right RTL and a wrong placement: `sdram.sv` captures
  `SDRAM_DQ` into five separate flops and only one of them sits in the IOE input register;
  with no input constraint the fitter put `ch4_saved_data[13]` 12 ns from its pin (13.6 ns,
  more than one 85.9 MHz period), so PCM samples and wave headers came back with bit 13 from
  the wrong cycle (wrong timbre, clicks at loop points) while the CPU channel was fine.
  `MSX1.sdc` now bounds the four capture flops (`set_max_delay`, ~10.5 ns required; this
  build 7.9 ns worst). Every nextz80 build should be checked the same way (TimeQuest
  `get_path -from SDRAM_DQ* -to *sdram|ch*_saved_data*`, slow model, all <= 10.5 ns).

### V9990 (GFX9000) — branch `nextz80_v9990`
rampa069's V9990 (E-VDP-III) core (`rtl/video/v9990/`, BSD-3, upstream 36170c5) on the nextz80
machine. OSD `V9990 (GFX9000)` Off/On (default Off: the core stays in reset, no port decode, no
SDRAM traffic). Ports `60h`-`6Fh`, the interrupt, and a WAIT handshake like MoonSound's.

- **VRAM** 512 KB in SDRAM (top 512 KB of the first 32 MB, `0x1F80000`) behind the core's
  4-line cache and `sdram.sv` ch5 (one 4-word line per read; posted writes). Priority after the
  CPU; the CPU's open-loop read deadline keeps 4 clocks of margin with the V9990 at full load.
- **Video**: the picture switches to the V9990 while its `R#8 DISP` is on, at the V9990's
  vertical blank; otherwise the MSX VDP. Same `CLK_VIDEO`, pixel clock 10.74 MHz: B0-B3, P1, P2
  at full resolution (B2 with uneven pixel widths); B4 shows 75 % and B7 50 % of the pixels;
  B5/B6 (25/31 kHz) not supported. No superimpose, no manual source select.
- **VRAM arbitration** (local change): while the pattern unit fetches a P1/P2 line the command
  engine waits (a transfer it has started still finishes). With the SDRAM latency the fetch
  needs nearly the whole line, and the round robin let a long LMMM burst make the line late:
  a torn band on the board (*Ninja-Kid II* V9990 port, area 24). The CPU keeps its turn.
  Commands issued during P1/P2 display now run mostly in the line gaps and the blanking.
- **As measured on a real V9990 by openMSX** (local change, no rbf yet): what each command
  leaves in its registers, PSET/ADVN stepping, the P1 write mask details, the line interrupt in
  the overscan modes and near the frame end, YJKP/YUVP, P1 layers off (SDA/SDB). List:
  [`rtl/video/v9990/README.md`](rtl/video/v9990/README.md); check: `sim/v9990/run.sh all`.
- **Not in the core**: a kanji ROM for CMMK. Open items are listed in
  [`docs/TODO_v9990.md`](docs/TODO_v9990.md).
- **Licence**: the V9990 core is BSD-3 (Copyright 2026 Ramon Martinez); the full text is under
  [Third-party licences](#third-party-licences). Its use here does not imply his endorsement.
- **Verified**: the V9990 3D demo and *Monkey Island 2* (NEO-16) on the board; the core's VRAM
  image equals the openMSX-checked model over a replayed demo trace in simulation.
- **Not yet**: an upload guard for the VRAM area (a pack + carts above 31.5 MB would overlap
  it on a 32 MB board); moving the VRAM above 32 MB on 64/128 MB boards.

### Z80 turbo
`Z80 Speed` on the OSD's `CPU` page: `3.58MHz` (stock), `5.37MHz (Panasonic)`, `7.16MHz`,
`10.7MHz`, `21.5MHz`. The Z80 is T80s on a single clock enable, so `21.5MHz` is one T-state
per `clk21m`.

- The Panasonic step also answers the switched I/O ports `0x40/0x41` a real Panasonic MSX2+
  uses, so software that probes for it sees the faster clock (not on a turbo R pack, whose
  own speed control is the R800)
- SCC and OPLL are paced so they stay correct at the higher clocks

### turbo R
A machine pack whose BIOS says turbo R (byte `002Dh` = 3) brings up the turbo R hardware:
the S1990 with its CPU switch (`E4h`/`E5h`), the `E6h` timer, the PCM, and the R800.
Any other pack gets none of it, whatever the OSD says.

- **CPU switching.** The Z80 (T80s) and the R800 (NextZ80) share the bus and hand over at
  run time, the way the S1990 does it: by software (`OUT E5h`, the BIOS `CHGCPU`) or from
  the OSD's `CPU (turbo R)`: `Auto` (software decides), `Force Z80`, `Force R800`. The OSD
  choice is applied when the menu closes. A popup says which CPU the machine has settled on.
- **Two CPU contexts (20261031a).** As on a real turbo R, each CPU keeps its own registers:
  a hand-over freezes the one deselected and the other resumes where *it* stopped; the first
  time the R800 is selected it starts at `0000h`, and the pack's own `CHGCPU`/`GETCPU` run
  (no BIOS stub). Software that switches with an `OTIR` to the S1990 and lets the frozen CPU
  finish it later (the GT BIOS itself, *Wonder Boy in Monster World*) now runs on the R800;
  before 20261031a the hand-over copied the state and such a program fell straight back to
  the Z80. The OSD's forced switch still copies the state (it lands at an arbitrary point).
- `R800 Speed`: `7.16MHz` or `21.5MHz`. `R800 VDP access wait` spaces R800 writes to the VDP
  the way a real turbo R does (`8.66us`, the default) -- without it R800 software that writes
  the VDP back to back drops data.
- The R800 is NextZ80 run at the R800's clock: fast, but not cycle-exact R800 timing.
- The `CPU` page shows the R800 rows only on a turbo R pack, and only the Z80 ladder on any
  other machine.
- **The turbo R's own I/O** (`rtl/peripheral/turbor/`, register tables in its `README.md`):
  the **PCM chip at A4h/A5h** (8-bit D/A, 15.7 kHz sample counter, BUFF/MUTE/FILT/SEL/SMPL,
  comparator read-back; MUTE silences *all* sound, as on the real machine, once A5h has been
  written), the **system timer at E6h/E7h** (16-bit up-counter at 3.579545 MHz / 14; a write
  clears it without moving the tick grid) and the **pause port A7h** (bit 0 pause-key state,
  toggling per press; writes: pause LED, hardware pause enable, turbo LED). **PCMPLY**, armed
  by the opcode fetch at BIOS 0186h, streams samples through that D/A while the CPU waits, at
  15.75 / 7.875 / 5.25 / 3.9375 kHz, and CTRL+STOP aborts it.
- **Provenance**: the R800 is OpenCores **NextZ80 v1.0** (Nicolae Dumitrache, 2011, LGPL 2.1
  or later), copied verbatim into `rtl/cpu/nextz80/`; the four patches in `patches/` (state
  load/export and swap point, `LD R,A` counting its own fetch, R800 `MULUB`/`MULUW`,
  block-repeat re-fetch) are applied into `patched/`, and `patches/check.sh` proves the two
  agree.
- Known gaps: the S1990's R800-**DRAM** mode is decoded but not wired (no current boot asks
  for it); the hand-over does not carry WZ (MEMPTR) or Q, so the undocumented flag bits 3/5
  may differ for the one instruction after a swap. Because the block follows the pack's
  `002Dh` byte, its BIOS hooks at 0180h–018Bh can no longer land on machines whose ROM has
  live code there (Daewoo CPC-300 / CPC-300E / CPC-400S, Canon V-8, Sanyo CF-2700 German).

#### Machine packs
Packs are built from your own ROM dumps with `tools/CreateMSXpack/createMSXpack.py`, or in a
browser with the offline pack builder: [`tools/CreateMSXpack/packbuilder.html`](tools/CreateMSXpack/packbuilder.html)
(hosted at <https://muhanpong.github.io/MiSTer/packbuilder.html>; see
[`PACKBUILDER.md`](tools/CreateMSXpack/PACKBUILDER.md)). The page reads a ROM folder or a
collection `.zip`, lists which ROMs each pack still needs, and makes no network request.

- `Panasonic FS-A1GT DOS2` (512KB, and 1/2/4MB RAM variants), `Panasonic FS-A1ST DOS2`
  (256KB, and 512KB/1/2/4MB variants), `Panasonic FS-A1GT DOS2-ILLUK` (the GT with the
  Korean *Illusion City* kanji font)
- The MSX-MIDI of the FS-A1GT and its Opening ROM are part of its pack

#### MSX-DOS 2 and the synthesized disk ROM
This core's floppy controller is a WD2793. The turbo R, like the Panasonic FS-A1 models
with a disk drive, uses a TC8566AF, so its own disk ROM cannot drive it. The turbo R packs
(all ten) carry a disk ROM synthesized from the machine's firmware -- its MSX-DOS
2.30/2.31 kernel -- and the WD2793 driver of a Sony HB-F1XD disk ROM:
`tools/turbor_diskrom/synth_diskrom.py`, also built inside the pack builder page. No ROM
content is in this repository; the tools patch your dumps and check the result's SHA-1.

The pack format also has an `MSXDOS2` block for the ASCII MSX-DOS 2.20 ROM, but no pack
uses it any more: with 2.20 active, *SD Snatcher* never runs its boot sector and *Illusion
City* corrupts its stack, so it was taken out of the 30 packs that carried it.

### SCC / SCC+ (IKASCC)
The SCC sound path is the die-shot-based IKASCC core, with the SCC+ extensions added.

- Real SCC, SCC-compatible, and SCC+ modes, with the private ch5 waveform RAM in SCC+
- Two SCC+ cartridges can play at once (one IKASCC per cart slot)
- Per-cartridge and per-channel mute in the audio menu

### Expanded slots
Each cartridge slot can be expanded into four sub-slots, each holding its own device:
`None / ROM / SCC / SCC+ / FM-PAC / GameMaster2` (GameMaster2 on slot A only).

- Bank and chip state is tracked per (slot, sub-slot)
- `SLOT A/B sub-slots` pages in the OSD select each sub-slot's device

### ASCII16-X mapper (large flash carts)
One `ASCII16X` menu entry covers both variants:

- ROM ≤ 4MB without an ASCII16X header → classic ASCII16 behaviour (SRAM, plain banking)
- ROM > 4MB, or any ROM with the `ASCII16X` signature at file offset 0x10 → ASCII16-X flash
  mapper laid out as a full 8MB chip, JEDEC/CFI command set (byte program and erase;
  buffer program `25h..29h` is not implemented)

This is what MSXdev entries such as *GoFigure* need.

### NEO-8 / NEO-16 mappers
openMSX's concept mappers with 12-bit bank registers (up to 64MB). Recognised by the
`ROM_NEO8` / `ROM_NE16` signature at file offset 16, or selected by hand from the mapper
dropdown -- a damaged signature cannot be told apart 8-from-16 by banking alone.

### Cheats
Standard MiSTer OSD cheat support using the common Kitrinx `.gg` format.

- `Cheats` menu populated automatically from the cheat database
- `Load Cheat` to load a `.gg` file manually
- `Cheats On/Off` master toggle
- 4-way set-associative BRAM lookup engine, capacity ~2048 codes

### Pause
- `Pause on OSD` — freeze the machine whenever the OSD is open
- `Pause` — hotkey-triggered pause with an on-screen ⏸ indicator

### JoyMega pad
A Mega Drive pad on the MSX joystick port. The MSX toggles pin 8 of the port
and the pad answers with a different slice of itself on each of eight phases,
which is how six buttons fit through a port built for two. Phases 5 and 7 differ
only in the direction lines, and that is what software looks at to tell a
6-button pad from a 3-button one.

`JoyMega Pad` in the menu puts one on port A, port B or both. With it off the
port behaves exactly as it did before, as a plain two-button joystick.

The phase table is transcribed from openMSX `src/input/JoyMega.cc`, and the
testbench checks the RTL against that source's own masks and shifts rather than
against a re-typed copy of itself. `JoyMega Buttons` picks a 6-button (default)
or a 3-button pad; openMSX picks 3-button when Mode is held as the pad is plugged
in, which has no meaning for a USB pad that is simply always there. The phase
steps only on a pin-8 edge that disagrees with it, as openMSX does, so the first
edge after the 1.5 ms timeout reads phase 0.

The triggers are read as the pad gives them; the R#15 pin 6/7 outputs are not
applied (nothing is wired to those pins). See
[`docs/joystick_pin67_outputs.md`](docs/joystick_pin67_outputs.md).

### Pad buttons
Buttons the MSX cannot reach through the joystick port do something else instead
of going to waste.

- `A` / `B` are the port's two triggers when JoyMega is off, and the pad's A and
  B when it is on; `C`, `Start`, `X`, `Y`, `Z`, `Mode` are JoyMega only
- `Space`, `Return`, `F1` press that key in the keyboard matrix
- `Pause` freezes the machine without opening the OSD
- Either pad can press any of them, and nothing is taken away from the keyboard

Assign them once with `Define buttons` in the main MiSTer menu. A pad that has
never been through it falls back to a sensible A/B/X/Start/L/Y/R/Select layout.
For anything past this list -- a different key, a two-button chord, autofire --
the firmware's own `Advanced` button map does it without a core change.

### MIDI and MT32-pi
- `MIDI` (`On`/`Off`): an I/O-only MSX-MIDI (8251 + 8254) at `E8h-EFh` on any machine.
  The FS-A1GT's built-in MSX-MIDI comes from its pack, and `SLOT B` → `MU-PACK` puts a
  μ·PACK (Bit2) in slot B with its own MSX-MIDI; the menu says which one is active.
- A machine pack can also declare the **E2h cartridge** kind (`MIDI_EXT`), which answers E2h
  alone until software enables it.
- MIDI OUT goes to the MiSTer's MIDI link (`UART`) and to the USER port at the same time.
  The transmit side is verified against openMSX's `midi-out-logger`, including real `.mid`
  streams and a strobe-width/phase sweep (an earlier bug sent a byte twice when a TxC edge
  fell inside the I/O strobe). MIDI IN is not connected at present (held idle-high): a stray
  byte on the receive line used to hang the machine on an RxRDY interrupt.
- An **MT32-pi** on the USER port gets its own `MT32-pi` page while it is detected:
  `Use MT32-pi`, `Show Info` (its LCD as an overlay), the default `Synth` (Munt /
  FluidSynth), `Munt ROM`, `SoundFont`, and `Reset Hanging Notes`. A popup shows the
  synth's mode when it changes, and notes still sounding after a machine reset are
  silenced.

### Reset on ROM change
`Reset on ROM change` (`Yes` by default). With `No` the machine is held, not reset, while a
new ROM is staged, so a mapper or ROM can be swapped under a running program. The slot,
sub-slot and mapper bank registers keep their old values across such a swap, which is why
`Yes` is the default; a flash cartridge (ASCII16X / Yamanooto) is always reset.

### Storage & saves
- `MegaFlashROM SCC+ SD` cartridge in slot A, with `Load SD card` mounting a `.VHD` image
  (Nextor-compatible FAT16, multi-partition images supported)
- `SRAM Save` / `SRAM Load`
- Flash saves for the ASCII16X and Yamanooto mappers: what the game programs into flash is
  persisted to a `.sav` (dirty-block tracking, so only changed 64KB blocks are written)
- `SRAM Autosave` — SRAM (the slot A `.sav` and `SRAM.NVR`) is saved automatically when the
  game's writes to it go quiet (~0.8 s), at the latest ~12.5 s after the first write, and at
  once before a ROM/pack load or an OSD reset. Opening the OSD does not save SRAM, so switching
  the option Off does not write first. Flash carts (ASCII16X / Yamanooto) still save when the
  OSD opens. With the option Off, only `SRAM Save` writes
- A blinking on-screen icon while a flash save is being written; a reset or a ROM load waits
  until any save has finished, so a save is never cut short
- A ROM cartridge in slot B has no SRAM; carts that save to SRAM belong in slot A

#### SRAM.NVR — FM-PAC, GameMaster2, machine SRAM, RTC settings
> **SRAM.NVR is NOT inside the machine / FW packs. Copy it to the board ONCE, by hand,
> then select it in the OSD under `SRAM(PAC/Turbo-R/...)`.**
> **Never copy a blank SRAM.NVR over one you already use — that erases your saves.**

- One 2 MB file holds the FM-PAC's PAC memory, GameMaster2, Halnote, the Panasonic
  (FS-A1ST / FS-A1GT) firmware SRAM and the RTC settings (SET SCREEN, SET BEEP, title, ...),
  one 64 kB entry each ([`docs/sram_images.md`](docs/sram_images.md)).
- Get an empty one from `createMSXpack.py` (written as `SRAM.NVR` next to the `MSX/` folder,
  deliberately not inside it), from the pack builder's **빈 SRAM.NVR 받기** button, or with
  `tools/sramimg/mk_sram_images.sh <dir>`. Put it anywhere on the SD card, e.g. `games/MSX1/`.
- Pick it once in the OSD: `SRAM(PAC/Turbo-R/...)`. The firmware remembers the choice
  (`config/MSX1.s1`) and mounts it at every core start. The firmware does not create or
  grow this file, so it has to be the full-size one.
- The save follows the device, not the slot: an FM-PAC saves to the same entry in slot A or
  B. With an FM-PAC (or GameMaster2) in both slots, only slot A's is saved.
- A `games/MSX1/boot1.vhd`, if present, is mounted on the same drive and takes precedence.

### Audio settings
A per-source mixer in the OSD, all on one 2 dB ladder (`0` .. `±8 dB`). It is on the
`Video & Audio settings` page, below the video rows.

- Volume, mute and (for SCC) per-channel mute for PSG, MSX-MUSIC, SCC, and MoonSound PCM/FM
- Labels are dB versus unity, so `+8dB` is a real +8 dB

### OPL4 PCM engine on MLAB (engine2)
The PCM slot state (header/dyn arrays, the per-slot register file by register byte) lives
in MLAB instead of flops. At the time of the change the whole design went from 31,934 to
29,637 ALM and u_pcm from 4,971 to 2,681. Validated in lockstep against the previous flop
engine with register writes injected on the exact edge a slot is dispatched and warm resets
during playback; four mutants that must fail do fail. Confirmed on the board. The MLAB clear
needs the reset held ≥ 24 clk, which every path into `reset_ms` satisfies by a factor of
ten — recorded in `tools/buildgate/landmines.tsv`.

### Verification and build gates
- **fullsys** (`sim/fullsys/`): the whole machine under Verilator (ghdl-converted VHDL),
  boots a pack, serves a `.sav`, traces branches
- **`sim/checkrun.sh`**: refuses a bench result unless the runner ran, reported every
  case, and a named negative control changes the failure count — a bench that cannot go
  red proves nothing
- **buildgate** (`tools/buildgate/`): `landmines.tsv` (what this project already learned,
  keyed by the files you touch) and `tools/check_pins.sh` (a new unconnected port fails;
  the intended ones are baselined); new Quartus warnings after map stop the build

### VDP accuracy
Several timing and behaviour fixes measured against real hardware and openMSX:

- Sprite pipeline restricted to display-area lines — removes ghost `S#0` collisions that
  made `ON SPRITE` traps fire continuously (sprites parked at Y=209 by `CLRSPR`)
- Real-chip vblank IRQ position, per-scanline VDP command throttling, positional `VR` flag
- `FH` (S#1 bit 0): the latch arms only while `IE1` is on; with `IE1` off the bit reads the
  R#19-line *level* (right border of the matched line to the next left border, as openMSX),
  and only for a match on a display line — software polls it that way for splits (*Unknown
  Reality*), and software parks R#19 on a vblank line expecting nothing from it (*Zanac-EX*).
  The level compares R#19 with the line plus the *current* R#23 (20261031b): *Unknown Reality*'s
  mirror scroller rewrites R#23/R#19 after each FH to aim at the next line, too late for the
  per-line R#23 latch the display uses (that latch stays, for *GoFigure*'s mid-line writes)
- Overscan frames — when an R#9 LN switch past the end line keeps the display from ending
  (*km224*, *ASO*), the next frame's top-border lines and the lines after an LN 1→0 switch
  show their sprites, matched line by line against an openMSX table
- Optional V9958 mode

---

# Features MSX1
- reference HW Philips SVG8020/00
- RAM 64kB in slot 3
- Sound YM2149(PSG)
- Support two cartridges
- Automatic cartridge mapper detection
- Manual select mapper: `none, ASCII8, ASCII16X, Konami, KonamiSCC, KOEI, linear64, R-TYPE, WIZARDRY, Yamanooto, NEO-8, NEO-16`
  - The `ASCII16X` entry is one menu item for two mappers: a ROM of 4MB or less is read as plain
    **ASCII16** (8-bit banks, optional SRAM); a ROM above 4MB, or any ROM whose header carries the
    `ASCII16X` signature (file offset 0x10), is read as **ASCII16X** (12-bit banks, flash chip, no SRAM).
    An ASCII16X cart is always laid out as a full 8MB flash chip, whatever the image size.
    Automatic detection honours the same signature at any size; `NEO-8`/`NEO-16` carry theirs too.
- Joystick.
- FDD support (VY0010). Use DSK image
- Cassette support: analog input or CAS emulation
- PAL/NTSC mode
- Load BIOS for experiments

## Memory limitations
- With SDRAM (any size): ROM images up to 8MB per cartridge slot
  (ASCII16X / Yamanooto flash carts are exactly 8MB; NEO-8/16 images up to 8MB today)
- Without SDRAM (BRAM fallback): small ROMs only, 64kB machine RAM

## ROM BIOS
Load them manually from the menu

# Features MSX2
- reference HW Philips SVG8240/00
- RAM in slot 3/2
- Sound YM2149(PSG)
- Video V9938 (V9958 selectable)
- Support two cartridges
- Cartridge emulation:
  - Slot A: `ROM, SCC, SCC+, FM-PAC, MegaFlashROM SCC+ SD, GameMaster2, FDC, Empty`
  - Slot B: `ROM, SCC, SCC+, FM-PAC, Empty, MU-PACK`
  - Either slot can instead be expanded into four sub-slots (see *Expanded slots* above)
- Automatic cartridge mapper detection
- Manual select mapper: `none, ASCII8, ASCII16X, Konami, KonamiSCC, KOEI, linear64, R-TYPE, WIZARDRY, Yamanooto, NEO-8, NEO-16`
  - The `ASCII16X` entry is one menu item for two mappers: a ROM of 4MB or less is read as plain
    **ASCII16** (8-bit banks, optional SRAM); a ROM above 4MB, or any ROM whose header carries the
    `ASCII16X` signature (file offset 0x10), is read as **ASCII16X** (12-bit banks, flash chip, no SRAM).
    An ASCII16X cart is always laid out as a full 8MB flash chip, whatever the image size.
    Automatic detection honours the same signature at any size; `NEO-8`/`NEO-16` carry theirs too.
- Selectable SRAM size (auto, 1kB-32kB, none)
- Joystick.
- FDD support.
- RTC support
- Cassette support: analog input or CAS emulation
- PAL/NTSC mode
- Load BIOS for experiments

## Memory limitations
- With SDRAM (any size): ROM images up to 8MB per cartridge slot
  (ASCII16X / Yamanooto flash carts are exactly 8MB; NEO-8/16 images up to 8MB today)
- Machine RAM comes from the machine pack — packs with 1MB / 2MB / 4MB memory mappers
  are provided (Sony HB-F1XDmk2, Panasonic FS-A1F, ...)
- Without SDRAM (BRAM fallback): small ROMs only, reduced machine RAM

## ROM BIOS
Copy bios files to Games/MSX1 folder or load them manually from the menu
- BIOS files use the `.MSX` file extension.
- Use the script `tools/CreateMSXPack/createMSXpack.py` to generate them.
- Refer to the XML files in the `Computer` and `Extension` directories to determine which BIOS ROM files are needed.
- Copy the required ROM files into the `tools/CreateMSXPack/ROM` directory.
- Then, run the `createMSXpack.py` script.
- The generated `.MSX` files will be located in the `tools/CreateMSXPack/MSX` directory.
- **`SRAM.NVR` (the save file for FM-PAC / GameMaster2 / machine SRAM / RTC) is written next
  to `MSX/`, not inside it. Copy it to the board once yourself and select it with
  `SRAM(PAC/Turbo-R/...)` in the OSD — see [SRAM.NVR](#sramnvr--fm-pac-gamemaster2-machine-sram-rtc-settings).**

### FW PACK (cartridge / extension firmware)
`Load FW PACK` supplies the firmware images used by the emulated cartridges and
extensions. Four packs are generated (`CART_FW_JP`, `CART_FW_EN`, and the `_2slot`
variants); they differ only in the FM-PAC ROM and the MegaFlashROM image.

| Extension | File | SHA1 |
|---|---|---|
| FM_PAC | `FM_PAC.ROM` (JP) / `FM_PAC_EN.ROM` (EN) | `9d789166e3caf28e4742fe933d962e99618c633d` / `6996489fcec52934b8beed87643cc33d02ecc301` |
| GM2 | `GM2.ROM` | `5c00f9e3a48411e08fac89b1dfdd2a6e95853919` |
| FDC | `VY010.ROM` | `8924e3e11eb1c8c1edcb7efa63c26d2bdc142473` |
| MEGA_FLASH_ROM | `mfrsd_nextor214.rom` | `411c6d8cb5c9085f4ab405d0f16f16706f30d77f` (an alternate dump is also accepted) |
| MOONSOUND | `yrw801.rom` | `32760893ce06dbe3930627755ba065cc3d8ec6ca` |
| MU_PACK | `mu-pack.rom` | `e88ca790ab58e7709cd99cbbb23ff7d33631b71f` |

The pack is all-or-nothing: `createMSXpack.py` refuses to build it if any listed ROM is
missing, so a FW PACK that exists always carries every extension. Place the ROMs in
`tools/CreateMSXPack/ROM/` and build with `createMSXpack.py`, or use `packbuilder.html`
in a browser, which shows which ROMs are still missing and accepts any of the listed
dumps for each entry.

Without an FW PACK the machine still boots, but MSX-MUSIC, MoonSound and the other
extensions above are absent — in practice the FW PACK is standard equipment.

# Features turbo R
- Packs `Panasonic FS-A1ST` / `FS-A1GT` (DOS2 variants; the pack's BIOS byte 002Dh selects turbo R)
- The packs need ROMs you supply: the slot 3-3 firmware ROM and your own disk-ROM dumps — `packbuilder.html` shows what is missing and synthesizes the disk ROM
- CPU: Z80 (T80s) and R800 (NextZ80) with run-time hand-over; `CPU` page: Auto / Force Z80 / Force R800, Z80 and R800 speed ladders, R800 VDP access wait
- S1990 modes Z80 and R800-ROM (R800-DRAM decoded, not wired)
- Slot 3-3 Panasonic firmware mapper with battery SRAM, built-in MSX-MIDI, kanji
- turbo R I/O: PCM chip A4h/A5h (with the PCMPLY hardware player), system timer E6h/E7h, pause port A7h
- Slot B may hold a MU-PACK (RAM/ROM mapper + MSX-MIDI)

# Third-party licences

## V9990 (E-VDP-III) core — `rtl/video/v9990/`

rampa069's V9990 core (upstream 36170c5), used in the rbf of the `nextz80_v9990` branch.

```
Copyright 2026 Ramon Martinez

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright
notice, this list of conditions and the following disclaimer in the
documentation and/or other materials provided with the distribution.

3. Neither the name of the copyright holder nor the names of its
contributors may be used to endorse or promote products derived from this
software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```
