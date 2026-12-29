# V9990 (E-VDP-III)

`v9990_*.vhd` come from rampa069/v9990 (https://github.com/rampa069/v9990),
commit 36170c5 (2026-10-16), under its 3-Clause BSD License (see the file headers),
with the changes below.
`v9990_vram_bram.vhd` is the upstream block-RAM VRAM (512 KB; not used here, the VRAM is in SDRAM).
Local changes:
- **What openMSX measured on a real V9990** (its `doc/internal/v9990-*`, November and
  December 2026; the upstream core is modelled on openMSX before that).  Checked by
  `sim/v9990/run.sh`; the RTL without the changes fails it.
  - `v9990_cmd.vhd`: what a command leaves in SX, SY, DX, DY, NY, BD and BX; PSET, ADVN,
    POINT, CMMK (no kanji ROM: DY only) and STOP step the registers; NX 0 = 4096; the first
    step of LINE is max(NX, 2) / 2 - 1; LMMV steps SY; BD is cleared by a write to
    R#48 / R#49; R#53 / R#54 read SX.  P1: the 16-bit data output register to both VRAM
    chips (WM set for the other layer writes what it held), LMMV takes FC bits 7-0 on both
    layers, the last byte of LMCM.
  - `v9990_raster.vhd`: the line interrupt in the overscan modes counts from the first line
    of the normal display (+14 NTSC, +41 PAL), and never comes in the last 4 lines of a frame.
  - `v9990_bitmap.vhd`: YJKP / YUVP (R#13 bit 5 with BYJK / BYUV: palette pixels).
  - `v9990_pattern.vhd`, `v9990_core.vhd`: SDA / SDB (R#22 bits 7, 6), a P1 layer off.
- `v9990_cmd.vhd`, not from a measurement: LMCM in 16 bpp gives the low and then the high
  byte of each pixel (it never ended before; openMSX does not have it), and R#52 written
  while a command runs starts the new command after the VRAM access under way (the old
  one could go on instead).
- `v9990_vram_cache.vhd`: posted writes (ports `w_room` / `w_post`).  When the
  wrapper's queue has room a write is acked the next clock, like the block RAM,
  instead of waiting for the memory; the 3D demo's full-screen LMMV went from
  12.4 ms to 9.2-9.6 ms on the SDRAM path (8.9 ms with ideal block RAM).  With `w_room` low the original
  m_req / m_ack write path is used.
