# MSX2/MSX2++ for [MiSTer Board](https://github.com/MiSTer-devel/Main_MiSTer/wiki) (WIP)

[MiSTer-devel/MSX1_MiSTer](https://github.com/MiSTer-devel/MSX1_MiSTer)의 포크에 HRA!의 V9968 VDP와 Geo3D 3D 엔진을 얹은 **실험판**이다. 일반 V9958 코어는 `nextz80` 브랜치에 있다. 자세한 설명과 검증 기록은 [docs/README_details.md](docs/README_details.md).

## 바로 쓰기

1. `releases/MSX1v_20261229a_sdram128v9968_d396997.rbf`를 `_Computer/`에 복사한다.
2. 기계 팩·FW 팩을 넣는다([팩 만들기](#machine-and-fw-packs)).
3. SDRAM이 필요하다. 128MB 권장(실기 확인).

## 이 브랜치

- **V9968 VDP** — 모든 기계에서 V9968. VRAM 4MB(R#28–R#30 뱅크), 출력 31kHz. upstream v0.99.16 기준
- **주의** — v0.99.14부터 R#26/R#27은 쓰는 즉시 반영된다(줄 단위 래치 없음)
- **Geo3D v2.0.0** — 포트 9Dh/9Fh. OSD `Geo3D fill`을 HMMV로 하면 SCREEN 8에서 약 2배 빠르다. 데모 롬은 매퍼를 `ASCII16X`로 고른다
- **VDP 체크 툴 롬** — `releases/V9968_VDPTOOLS_20261124_688ab71.rom`. HRA!의 시험 프로그램 8종(MIT, © 2026 HRA!)을 메뉴에서 실행. A/Space 실행, B/ESC 복귀, 매퍼 auto. 소스는 `tools/vdptools/`
- **Y8960 카트리지** — hra1129의 [복합 음원 카트리지](https://github.com/hra1129/Y8960_Cartridge). `SLOT B`를 `Y8960`으로 고른다. BIOS `y8960bas.rom`은 **FW 팩에 넣어 두면 자동으로 올라간다**(팩 빌더가 `Y8960_BIOS`로 포함). OSD `Load Y8960 BIOS ROM(opt)`로 파일을 올리면 그것이 우선한다. **둘 다 없으면 슬롯이 비어 카트리지가 없는 것처럼 보인다**. BIOS는 [MSX Sound Suite Extension](https://github.com/madscient/MsxSoundSuiteExtension) 릴리스에 있으며 개인 사용만 허용돼 여기서 배포하지 않는다. 20261224a와 20261229a에서 이 카트리지의 OPM을 쓰는 타이틀을 실기로 확인
  - 카트리지의 SSG2·OPM·타이머·매퍼를 더하고, SSG1·OPLL·OPL2+ADPCM·SCC는 코어에 있는 PSG·OPLL·MSX-AUDIO·SCC가 맡는다
  - 꽂혀 있는 동안 `Audio Card`는 OSD 설정과 상관없이 MSX-AUDIO로 동작한다(MoonSound는 못 씀)
  - 없는 것: 채널별 팬, OPLL 음색 뱅크, OPL2 파형 선택, 시스템 컨트롤러의 플래시 갱신 기능(소프트웨어가 카트리지를 찾는 검출 부분은 있음)
  - turbo R가 아닌 기계에서도 카트리지의 turbo R PCM(A4h/A5h)이 동작한다. A4h/A5h는 쓰기만 되고 읽기는 응답하지 않는다
  - **20261229a부터** upstream v0.9.23: PCM의 틱이 turbo R와 같아져 재생이 약 0.3% 느려진다
  - **20261224a부터** upstream 2026-12-24판(`1a6e9f9`): `A5h`/`7FE1h`의 bit 0은 0 = 바로 출력, 1 = 다음 15.7kHz 틱까지 보류(전 판과 반대), `A4h`/`7FE0h`에 쓰면 카운터가 0부터 다시 센다. bit 1(MUTE)이 0이면 PCM만이 아니라 카트리지 소리 전체가 꺼진다. 단, 실물은 리셋 직후부터 무음이지만 이 코어는 **그 레지스터를 한 번 쓴 뒤부터** 적용한다. 본체 PSG, 본체나 다른 카트리지의 OPLL, 다른 슬롯의 SCC는 꺼지지 않는다. 실물용 타이틀은 `7FE1h`에 `02h`를 써야 소리가 난다
  - **20261223a부터** upstream v0.9.20: PCM을 `7FE0h`/`7FE1h`로 읽고 쓰기, OPL2+ADPCM 포트를 `7FFFh` bit 4로 C2h/C3h로 옮기기. BIOS v0.5.8의 `CALL PCM PLAY`(turbo R가 아닌 기계)에 필요하며, 재생에는 버퍼 비트의 뜻이 맞는 20261224a부터를 쓴다. 2026-12-20 이전의 HRA! 샘플(CANCAN 등)은 20261223a부터 카트리지를 찾지 못하니(실제 카트리지 v0.9.20 이후와 같음) 새 샘플을 쓴다
  - **스펙 테스터 롬** — `releases/Y8960_SPECTEST_20261224_d09eb91.rom`(1.2, 20개 항목). 1.1(`20261223`)은 20261224a에서 시험을 마친 뒤 카트리지를 무음으로 남기고, 1.0(`20261207`, 18개 항목)은 20261221a까지의 rbf용이라 그 뒤 판에서는 3번이 FAIL로 나온다. BIOS 대신 OSD `Load Y8960 BIOS ROM(opt)`에 올리면 부팅 때 항목별로(시스템 컨트롤러, 매퍼, RAM, SCC, OPL2·ADPCM, OPM, 타이머) PASS/FAIL을 보여 준다. BIOS 코드가 없는 새 코드라 자유롭게 배포 가능(0BSD). 소스는 `tools/y8960test/`
- **OSD** — `VDP command speed`(V9968/V9938), `R800 VDP access wait`(기본 8.66µs, 98h–9Bh에만)
- **upstream과 다른 점** — 항목과 이유는 `rtl/video/v9968/ORIGIN.md`

## 릴리스

| rbf | 내용 | 상태 |
|---|---|---|
| **20261229a** `d396997` | V9968 줄 플래그(FH)를 upstream 규칙으로: IE1을 끈 채 S#1로 줄을 기다리는 프로그램이 멈추지 않는다. Y8960 v0.9.23 | 실기 확인: Knightmare 224, ASO 224, SCREEN 8 3단 스크롤 시험, Y8960 OPM 타이틀, SCC 게임, 본체 FM 게임 (그 밖은 미확인) |
| 20261224a `d09eb91` | Y8960 upstream 2026-12-24판: PCM 버퍼 비트, 카운터 재시작, 카트리지 전체 무음 | 실기 확인: Y8960 OPM 타이틀, SCC 게임, 본체 FM 게임 (그 밖은 미확인) |
| 20261223a `76f0820` | Y8960 v0.9.20: PCM `7FE0h`/`7FE1h`, OPL2+ADPCM 포트 C2h/C3h 선택. 마스터 볼륨이 PCM에도 적용 | 실기 미확인 |
| 20261221a `c3ba45b` | Y8960 수정: PCM 버퍼 비트(A5h bit 0), ADPCM PCM_BSY 규칙 | 실기 미확인 |
| 20261207a `b6886f8` | V9968 v0.99.16, Y8960 검출(I/O 40h–42h)·FW 팩 BIOS·non-turbo-R PCM | 실기 미확인 |
| 20261124a `ec79e13` | V9968 v0.99.14, VRAM 4MB, Y8960 카트리지 | 128MB 실기 확인 (Y8960 미확인) |
| 20261113a `7e4e67a` | MSX-AUDIO 추가 | 실기 확인 |
| 20261111a `45b8fb3` | V9968 v0.99 | JoyMega 3버튼 결함 — 쓰지 말 것 |
| 20261029d `923140c` | OPL4 PCM engine3 | |

이전 파일도 `releases/`에 있다.

## 알려진 문제

- 32MB 보드는 기계 RAM이 최대 2MB다(4MB 팩도 2MB로 동작). 롬·RAM 영역: 128MB 보드 28MB, 64MB 32MB, 32MB 24MB
- MSX1 기계도 MSX2 팔레트로 나온다
- Y8960: ADPCM의 PCM_BSY는 카트리지 v0.9.16까지의 규칙(RESET 먼저: R#07에 A1h를 쓰면 0)을 따른다. 카트리지 v0.9.17부터는 Y8950과 같은 규칙(A1h를 쓰면 1)이라 다르다. 20261207a rbf는 Y8950 규칙이다

## 라이선스

V9968 RTL은 HRA!의 조건(**허가 없는 상업적 이용 금지**)을 따른다. Geo3D와 VDP 체크 툴의 시험 프로그램은 MIT. Y8960 스펙 테스터는 0BSD.

---

## Features

**Sound**
- **MoonSound (OPL4)** — FM + PCM, 2MB sample RAM. Needs `yrw801.rom` (FW pack) and a pack with the `MOONSOUND` record
- **MSX-AUDIO (Y8950)** — OSD `Audio Card`. Ports C0h/C1h. No BIOS ROM. Not together with MoonSound
- **Y8960 Cartridge** — hra1129's combo sound cart. `SLOT B` = `Y8960`; its BIOS `y8960bas.rom` (not included: personal use only) comes from the FW pack or the OSD row. Adds SSG2, OPM, timer, mapper and the system controller's detection ports; the core's PSG, OPLL, MSX-AUDIO and SCC play the rest. The Audio Card is MSX-AUDIO while it is in. Its turbo R PCM works on any machine. A spec test ROM (0BSD) is in `releases/`
- **turbo R PCM** — 8-bit PCM (ports A4h/A5h) on turbo R packs, and write-only on any other pack with a Y8960 in a slot. The BIOS `PCMPLY` plays samples from RAM; CTRL+STOP stops it. Not yet: playing from VRAM, recording (`PCMREC`). No OSD volume
- **SCC / SCC+** — IKASCC, two SCC+ at once
- **MIDI** — MSX-MIDI at E8h–EFh on any machine, μ·PACK in slot B, MT32-pi on the USER port
- **Mixer** — per-source volume ±8dB and mute, per-channel SCC mute (`Video & Audio settings`)

**CPU and machines**
- **turbo R** — FS-A1GT / FS-A1ST packs; R800 7.16 / 21.5 MHz; Z80 ↔ R800 by software or OSD
- **Z80 turbo** — 5.37 / 7.16 / 10.7 / 21.5 MHz
- **turbo R disk ROM** — built from your own dumps (WD2793 driver)

**Cartridges**
- **Mappers** — ASCII16-X (flash, up to 8MB), NEO-8 / NEO-16 (up to 64MB), Yamanooto. ASCII16-X and NEO are recognised by their header signature
- **ASCII16X entry** — ≤ 4MB without header = plain ASCII16; > 4MB or `ASCII16X` header at 10h = flash mapper
- **MegaFlashROM SCC+ SD** — slot A, with a `.VHD` SD image (Nextor)
- **Expanded slots** — four sub-slots per cartridge slot
- **Cheats** — `.gg` files

**Saves**
- **Flash carts** (ASCII16X / Yamanooto) save to `.sav`
- **SRAM Autosave** — saves when writes stop
- **SRAM.NVR** — one file for FM-PAC, GameMaster2, Halnote, turbo R SRAM and RTC. **Not in the packs: copy it to the SD card once and select it in the OSD (`SRAM(PAC/Turbo-R/...)`). Never overwrite one you already use.** Get an empty one from the pack builder or `createMSXpack.py`

**Input and misc**
- **JoyMega** — 3/6-button Mega Drive pad on the joystick port
- **Pad buttons** — spare buttons press Space, Return, F1 or Pause (`Define buttons`)
- **Pause** — on OSD open or by hotkey
- **Reset on ROM change** — `No` holds the machine while a ROM is swapped
- **From upstream** — FDD (DSK), cassette (CAS or audio in), RTC, PAL/NTSC, two cartridge slots

## Machine and FW packs

Build packs from your own ROM dumps:

- In a browser: [pack builder](https://muhanpong.github.io/MiSTer/packbuilder.html) (offline, no upload)
- Or: put the ROMs in `tools/CreateMSXpack/ROM/` and run `tools/CreateMSXpack/createMSXpack.py`

Copy the `.MSX` files to `games/MSX1/`. The FW pack carries the cartridge firmware (FM-PAC, GameMaster2, MegaFlashROM SCC+ SD, MoonSound `yrw801.rom`, optionally the Y8960 BIOS). Without a MegaFlashROM SCC+ SD image of your own, the builders make one from the official Nextor 2.1.4 kernel (Nextor licence: free, non-commercial only; `tools/CreateMSXpack/Nextor/`): Nextor on the SD card, no boot menu.

## Build

```
REV=MSX1_V9968 ASM=1 tools/sdram128/compile.sh      # V9968 build (Quartus 17.0, SEED=N)
tools/sdram128/compile.sh                           # plain V9958 build
```
