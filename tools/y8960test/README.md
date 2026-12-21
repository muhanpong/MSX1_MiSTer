# y8960test -- a spec test ROM for the Y8960 Cartridge

SPDX-License-Identifier: 0BSD. Written from scratch from the cartridge's public description
(github.com/hra1129/Y8960_Cartridge: doc/spec/system_controller.md, ioport.txt,
memory_map.txt) and openMSX's `Y8960Cartridge` model; it contains nothing of the
cartridge's BIOS (y8960bas.rom, personal use only), so it may be shared freely.

## Use

`y8960test.rom` (128 KB) goes where the cartridge's BIOS goes:

- MiSTer MSX core (V9968 build): SLOT B type Y8960, OSD "Load Y8960 BIOS ROM(opt)" =
  y8960test.rom (a file there wins over the FW pack's BIOS).
- openMSX: `-cart y8960test.rom -romtype Y8960Cartridge` (a turbo R; openMSX 22.0-244 crashes
  with any Y8960 ROM on the MSX2 machines tried, NMS 8250 / HB-F1XV, even an empty one).

At boot its INIT prints one line per test, PASS / FAIL (+ 3 bytes: got, want, where),
then "Press a key to continue booting".  The results also stay in RAM at C000h:
"Y8RS", count, one byte per test (1 pass, 2 fail, 3 n/a).

## Tests

| # | line | what |
|---|---|---|
| 1 | SysCtl 40h id 80h | switched I/O: 40h <- 80h reads 7Fh; 81h does not |
| 2 | SysCtl 41h/42h board 02h | 41h FFh before selection, <- 02h reads FDh, 42h FFh, <- 03h deselects |
| 3 | 7FFFh I/O enabler 2 | readable, bits 0/1/2/7 only (78h -> 00h, 7Dh -> 05h, FFh -> 87h) |
| 4 | ROM banks 0-15 | region 8000h, bank register 9000h, each bank's tag |
| 5 | bank number 6 bits | 32-47, 64+n, C5h show bank n |
| 6 | regions 6000h/A000h | 7000h / B000h switch their own region only |
| 7 | RAM read-only normal mode | bank 16 is not writable without RAM mode |
| 8 | RAM mode banks 16-31 | 48FBh bit 0, bank registers 48FCh-48FFh; 16 banks distinct; data still there in normal mode |
| 9 | SCC wave RAM (bank 3Fh) | 9800h-987Fh write / read |
| 10 | ports closed when off | C0h, 7Fh, B2h read FFh with the enablers off |
| 11 | OPL2 status 06h | status & 07h = 06h (the MSX-AUDIO detection) |
| 12 | OPL2 timer1 (C0h/C1h) | T1 flag and IRQ come, R#04 80h clears them |
| 13 | OPL2 timer1 (7FF2h/3h) | the same, registers written through memory |
| 14 | ADPCM RAM 256KB | 4 bytes at 00000h, 10000h, 20000h, 30000h, 3FFFCh: no folding |
| 15 | PCM_BSY Y8960 rule | R#07 A0h sets PCM_BSY, A1h clears it (RESET first; a Y8950 sets it) |
| 16 | OPM timer A (7Eh/7Fh) | timer A flag, reset by reg 14h |
| 17 | OPM timer A (7FFBh/Ch) | the same through memory |
| 18 | MSX-TIMER counter 0 | B0h-B3h: registers read back, flag at terminal count 10, count stays 10, B2h clears |

Not tested: OPLL, SSG and the mixer registers are write-only.

## Checked

openMSX 22.0-244, Panasonic FS-A1GT: 18 / 18 PASS.  Negative controls, the same image as
`-romtype KonamiSCC`: 12 FAIL (only the bank, SCC and closed-port tests pass), as `ASCII8`:
16 FAIL.

Test 15 and openMSX (2026-12-21): 22.0-244 is between openMSX 913003062 (22.0-219, PCM_BSY
takes RESET first on a Y8960) and 749125099 (22.0-253, START as written again, as the cartridge
does from v0.9.17). By its source (not run), openMSX from 22.0-253 fails test 15 at the A1h
check (detail `01 01 02`). The core keeps the earlier rule by choice and passes it
(`sim/msx_audio/run_pcmbsy.sh`).

Build: `./build.sh` (sjasmplus, python3).
