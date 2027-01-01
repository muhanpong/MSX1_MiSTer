//============================================================================
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
//  more details.
//
//  You should have received a copy of the GNU General Public License along
//  with this program; if not, write to the Free Software Foundation, Inc.,
//  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
//
//============================================================================

module emu
(
   //Master input clock
   input         CLK_50M,

   //Async reset from top-level module.
   //Can be used as initial reset.
   input         RESET,

   //Must be passed to hps_io module
   inout  [48:0] HPS_BUS,

   //Base video clock. Usually equals to CLK_SYS.
   output        CLK_VIDEO,

   //Multiple resolutions are supported using different CE_PIXEL rates.
   //Must be based on CLK_VIDEO
   output        CE_PIXEL,

   //Video aspect ratio for HDMI. Most retro systems have ratio 4:3.
   //if VIDEO_ARX[12] or VIDEO_ARY[12] is set then [11:0] contains scaled size instead of aspect ratio.
   output [12:0] VIDEO_ARX,
   output [12:0] VIDEO_ARY,

   output  [7:0] VGA_R,
   output  [7:0] VGA_G,
   output  [7:0] VGA_B,
   output        VGA_HS,
   output        VGA_VS,
   output        VGA_DE,    // = ~(VBlank | HBlank)
   output        VGA_F1,
   output [1:0]  VGA_SL,
   output        VGA_SCALER, // Force VGA scaler
   output        VGA_DISABLE, // analog out is off

   input  [11:0] HDMI_WIDTH,
   input  [11:0] HDMI_HEIGHT,
   output        HDMI_FREEZE,
   output        HDMI_BLACKOUT,

`ifdef MISTER_FB
   // Use framebuffer in DDRAM
   // FB_FORMAT:
   //    [2:0] : 011=8bpp(palette) 100=16bpp 101=24bpp 110=32bpp
   //    [3]   : 0=16bits 565 1=16bits 1555
   //    [4]   : 0=RGB  1=BGR (for 16/24/32 modes)
   //
   // FB_STRIDE either 0 (rounded to 256 bytes) or multiple of pixel size (in bytes)
   output        FB_EN,
   output  [4:0] FB_FORMAT,
   output [11:0] FB_WIDTH,
   output [11:0] FB_HEIGHT,
   output [31:0] FB_BASE,
   output [13:0] FB_STRIDE,
   input         FB_VBL,
   input         FB_LL,
   output        FB_FORCE_BLANK,

`ifdef MISTER_FB_PALETTE
   // Palette control for 8bit modes.
   // Ignored for other video modes.
   output        FB_PAL_CLK,
   output  [7:0] FB_PAL_ADDR,
   output [23:0] FB_PAL_DOUT,
   input  [23:0] FB_PAL_DIN,
   output        FB_PAL_WR,
`endif
`endif

   output        LED_USER,  // 1 - ON, 0 - OFF.

   // b[1]: 0 - LED status is system status OR'd with b[0]
   //       1 - LED status is controled solely by b[0]
   // hint: supply 2'b00 to let the system control the LED.
   output  [1:0] LED_POWER,
   output  [1:0] LED_DISK,

   // I/O board button press simulation (active high)
   // b[1]: user button
   // b[0]: osd button
   output  [1:0] BUTTONS,

   input         CLK_AUDIO, // 24.576 MHz
   output [15:0] AUDIO_L,
   output [15:0] AUDIO_R,
   output        AUDIO_S,   // 1 - signed audio samples, 0 - unsigned
   output  [1:0] AUDIO_MIX, // 0 - no mix, 1 - 25%, 2 - 50%, 3 - 100% (mono)

   //ADC
   inout   [3:0] ADC_BUS,

   //SD-SPI
   output        SD_SCK,
   output        SD_MOSI,
   input         SD_MISO,
   output        SD_CS,
   input         SD_CD,

   //High latency DDR3 RAM interface
   //Use for non-critical time purposes
   output        DDRAM_CLK,
   input         DDRAM_BUSY,
   output  [7:0] DDRAM_BURSTCNT,
   output [28:0] DDRAM_ADDR,
   input  [63:0] DDRAM_DOUT,
   input         DDRAM_DOUT_READY,
   output        DDRAM_RD,
   output [63:0] DDRAM_DIN,
   output  [7:0] DDRAM_BE,
   output        DDRAM_WE,

   //SDRAM interface with lower latency
   output        SDRAM_CLK,
   output        SDRAM_CKE,
   output [12:0] SDRAM_A,
   output  [1:0] SDRAM_BA,
   inout  [15:0] SDRAM_DQ,
   output        SDRAM_DQML,
   output        SDRAM_DQMH,
   output        SDRAM_nCS,
   output        SDRAM_nCAS,
   output        SDRAM_nRAS,
   output        SDRAM_nWE,

`ifdef MISTER_DUAL_SDRAM
   //Secondary SDRAM
   //Set all output SDRAM_* signals to Z ASAP if SDRAM2_EN is 0
   input         SDRAM2_EN,
   output        SDRAM2_CLK,
   output [12:0] SDRAM2_A,
   output  [1:0] SDRAM2_BA,
   inout  [15:0] SDRAM2_DQ,
   output        SDRAM2_nCS,
   output        SDRAM2_nCAS,
   output        SDRAM2_nRAS,
   output        SDRAM2_nWE,
`endif

   input         UART_CTS,
   output        UART_RTS,
   input         UART_RXD,
   output        UART_TXD,
   output        UART_DTR,
   input         UART_DSR,

   // Open-drain User port.
   // 0 - D+/RX
   // 1 - D-/TX
   // 2..6 - USR2..USR6
   // Set USER_OUT to 1 to read from USER_IN.
   input   [6:0] USER_IN,
   output  [6:0] USER_OUT,

   input         OSD_STATUS
);

///////// Default values for ports not used in this core /////////
assign ADC_BUS  = 'Z;
//  MSX-MIDI leaves the machine on BOTH paths at once, because they cost the
//  same one wire and the user may have either:
//    * the HPS UART -- MiSTer's own MIDI link.  Set `uart_mode` to MIDI and the
//      HPS bridges this at 31250 baud to ALSA on the board (a software synth) or
//      over the network.  No adapter, nothing plugged in.
//    * the USER port -- pin 1 out / pin 0 in, the MiSTer MIDI pinout, for a
//      dongle to a real synthesiser, or an MT32-pi (sys/mt32pi.sv, below), which
//      also returns its audio over I2S on pins 2/4/5 and talks I2C on 0/3.
//  Receive merges the two: both lines idle HIGH, so an AND passes a start bit
//  from whichever is connected.  Talk on both at once and they collide -- that
//  is the user's choice to make, not something to arbitrate here.
//  The USER half comes from mt32pi, NOT from USER_IN[0] directly: with an MT32-pi
//  plugged in, pin 0 is its I2C SDA, and reading that as MIDI IN fed the 8251
//  garbage the moment software enabled the receive interrupt (Illusion City, MIDI
//  selected: command 37h has RTS, the game never reads E8h, the interrupt never
//  clears -- the opening never came up with the MT32-pi attached, 2026-09-27).
//  mt32pi hands back pin 0 when no MT32-pi answers, and its MIDI out pin when one does.
//  (UART_TXD used to be tied to 0, which holds the line in a permanent break.)
wire midi_tx, midi_rx, mt32_midi_rx;
assign UART_TXD = midi_tx;
//  MIDI IN is DISCONNECTED (2026-09-28, user decision): nothing on this core
//  needs to receive MIDI today, and the only thing the receiver has ever done
//  on hardware is stop the machine.  Twice: MT32-pi attached at boot (pin 0 =
//  its I2C SDA read as MIDI IN until detection, 2026-09-27) and MT32-pi hot-
//  plugged while Illusion City ran (same window, plus contact bounce, 2026-09-28,
//  overlay: RST38 spin saturated at 0038).  The game had RTS on (command 37h)
//  and never reads E8h, so one stray byte is a permanent RxRDY interrupt.  The
//  8251 receiver in midi.sv stays; its line is held idle-high here.  To bring
//  MIDI IN back, restore `UART_RXD & mt32_midi_rx` AND add a settle time after
//  any source change, or the hot-plug freeze comes back with it.
assign midi_rx  = 1'b1;
//  (was: assign midi_rx = UART_RXD & mt32_midi_rx;  -- both idle high, AND passes
//   a start bit from whichever is connected)
assign {UART_RTS, UART_DTR} = 0;

assign VGA_F1 = 0;
assign VGA_SCALER  = 0;
assign VGA_DISABLE = 0;
assign HDMI_FREEZE = 0;
assign HDMI_BLACKOUT = 0;

assign AUDIO_S = 1;
// Silence audio while paused (CPU is frozen but MoonSound runs on clk_sdram and would
// otherwise sustain/howl; PSG holds a DC level). Covers OSD pause and DMA save/load.
//  The MT32-pi's I2S audio is added 1:1 (user's choice, 2026-09-27) and saturated:
//  a plain 16-bit add, as the X68000 core does it, wraps a loud peak to the
//  opposite rail.  Saturation changes nothing below full scale.
wire signed [15:0] mt32_i2s_l, mt32_i2s_r;
function automatic signed [15:0] sat16(input signed [16:0] v);
   sat16 = (v > 17'sd32767) ? 16'sd32767 : (v < -17'sd32768) ? -16'sd32768 : v[15:0];
endfunction
assign AUDIO_L = msx_pause ? 16'sd0 : sat16(audio_l + mt32_i2s_l);
assign AUDIO_R = msx_pause ? 16'sd0 : sat16(audio_r + mt32_i2s_r);
assign AUDIO_MIX = 0;

assign LED_POWER = 0;
assign LED_USER = vsd_sel & sd_act;
assign LED_DISK  = {1'b1, ~vsd_sel & sd_act};
assign BUTTONS = 0;

localparam VDNUM = 6;

MSX::user_config_t msxConfig;
MSX::bios_config_t bios_config;
MSX::config_cart_t cart_conf[2];
MSX::block_t       slot_layout[64];
MSX::lookup_RAM_t  lookup_RAM[16];
MSX::lookup_SRAM_t lookup_SRAM[4];

wire             forced_scandoubler;
wire      [21:0] gamma_bus;
wire       [1:0] buttons;
// hps_io drives [127:0]; we only ever took the low 64 and had run out -- bits
// 49,50,52,53,63 were all that remained.  Widening costs nothing (the upper bits
// are already generated) and gives the audio trims room.
wire     [127:0] status;
//  MT32-pi (sys/mt32pi.sv) -- declared here because the menu mask, the info
//  channel and the audio sum all read them before the instance further down.
wire        mt32_use_n    = status[25];       // "Use MT32-pi": 0 = Yes
wire  [1:0] mt32_info_sel = status[54:53];    // No / Yes / LCD on / LCD auto
wire  [7:0] mt32_mode, mt32_rom, mt32_sf;
wire        mt32_newmode, mt32_available;
wire        mt32_lcd_en, mt32_lcd_pix, mt32_lcd_update;
wire  [7:0] R_mt, G_mt, B_mt;
logic [1:0] mt32_av_s = 2'b00;                // mt32_available, into clk21m
wire        mt32_avail_s = mt32_av_s[1];
wire      [10:0] ps2_key;
wire      [24:0] ps2_mouse;
// hps_io delivers up to 32 buttons, but only the low 16 are worth taking: the
// firmware sends the upper half of the word conditionally, and the framework's
// own documentation stops at twelve buttons.  Bits 4..11 are the Mega Drive pad
// (joymega.sv), 12..14 press keys (joykey.sv) and 15 is Pause, a core function
// that never reaches the machine.
wire      [31:0] joy0_all, joy1_all;
wire      [15:0] joy0 = joy0_all[15:0];
wire      [15:0] joy1 = joy1_all[15:0];
wire             ioctl_download;
wire      [15:0] ioctl_index;
wire             ioctl_wr;
wire      [26:0] ioctl_addr;
wire       [7:0] ioctl_dout;
wire      [31:0] sd_lba[0:VDNUM-1];
wire [VDNUM-1:0] sd_rd;
wire [VDNUM-1:0] sd_wr;
wire [VDNUM-1:0] sd_ack;
wire      [13:0] sd_buff_addr;
wire       [7:0] sd_buff_dout;
wire       [7:0] sd_buff_din[0:VDNUM-1];
wire             sd_buff_wr;
wire [VDNUM-1:0] img_mounted;
wire      [63:0] img_size;   // 64-bit: SD images can exceed 4GiB (sd_card/hps_io are 64-bit)
wire             img_readonly;
wire      [15:0] sdram_sz;
wire      [64:0] rtc;

//[0]     RESET
//[2:1]   Aspect ratio
//[4:3]   Scanlines
//[6:5]   Scale
//[7]     Vertical crop
//[8]     Tape input
//[9]     Tape rewind
//[10]    Reset & Detach
//[11]    MSX type
//[12]    MSX1 VideoMode 
//[14:13] MSX2 VideoMode
//[16:15] MSX2 RAM Size
//[19:17] SLOT A CART TYPE
//[23:20] ROM A TYPE MAPPER
//[25:24] RESERVA
//[28:26] SRAM SIZE 
//[31:29] SLOT B CART TYPE
//[35:32] ROM B TYPE MAPPER (msx_config.sv).  35 was also the Geo3D fill until 2026-12-31
//[37:36] CPU SPEED (turbo)
//[38]    BORDER
//[48]    DEBUG OVERLAY
//[45]    free here since 2026-11-12, NOT to be used: MoonSound Off/On in the V9958 and V9990
//        cores, which share MSX1.CFG
//[50:49] AUDIO CARD: 0 MoonSound, 1 MSX-AUDIO, 2 None.  Was OPL4 PCM VOLUME
//        (2-bit) until 2026-08: a .CFG that old boots with a stale choice here,
//        which the row shows and the user can change.
//[51]    CHEATS
//[55]    JoyMega Buttons, 0 = 6-button.  It was on [17] for one build (20261111a), which is
//        bit 0 of SLOT A CART TYPE: the two options changed each other.
//[53:52] free (was OPL4 FM VOLUME, 2-bit)
//[56:54] OPL4 PCM VOLUME (5 steps, first entry = default)
//[58:56] Z80 SPEED (was OPL4 FM VOLUME [59:57] until 2026-08)
//[59]    V9968 build: Geo3D flat rows in SCREEN 8, 0 = LINE (upstream), 1 = HMMV.  The board's
//        .CFG has a stale 1 here (see [50:49])
//[61:60] SCC Slot A/B mute   (never used before, so saved .CFG read 0 = On)
//[63:62] PSG / MSX-MUSIC mute (same: 0 = not muted)
//[71]    SLOT A sub-slots On/Off (expanded cart slot)
//[72]    SLOT B sub-slots On/Off
//[84:73] SLOT A sub-slot 0..3 device, 3 bits each (None,ROM,SCC,SCC+,FM-PAC,GameMaster2)
//[96:85] SLOT B sub-slot 0..3 device, 3 bits each (GameMaster2 never on B)
//[127]   V9968 build: VDP command speed at HS=0, 0 = V9968 (upstream), 1 = V9938 (v9968_cmdwait)
//[117]   PC KEYBOARD, 0 = by position, 1 = US layout.  "Turbo R features" until 2026-09-28,
//        so an old .CFG may carry a 1; the turbo R hardware now follows the loaded
//        pack: bios_config.ver == 3.
`include "build_id.v" 
localparam CONF_STR = {
   "MSX1;",
   //  Entry 1 is not a menu row -- the OSD draws from entry 2 (menu.cpp,
   //  `int i = 2`) -- it is where the firmware looks for SS/UART/MIDI.  The
   //  firmware shows a UART setting for a core only when `uart_speeds[0]` is set
   //  (user_io.cpp: `uart_mode = UIO_GETUARTFLG || uart_speeds[0]`, and hps_io
   //  does not answer 0x28), so UART needs a speed or the menu never appears;
   //  MIDI with no speed defaults to 31250.  With this, System > UART mode = MIDI
   //  starts MiSTer's MIDI link for this core and the framework routes it:
   //  FluidSynth, MUNT, USB MIDI to a real synth, or the network.  Without it the
   //  MSX-MIDI stream reached UART_TXD and nothing on the HPS was listening.
   "UART31250,MIDI;",
   "FC1,MSX,Load ROM PACK,30000000;",
   "FC2,MSX,Load FW  PACK,32000000;",
   CONF_STR_SLOT_A,
   CONF_STR_EXPAND_A,
   CONF_STR_SUBSLOT_A,
   "H7H3FS3,ROM,Load,30C00000;",       // slot-level copy; the sub-slot page has its own (msx_config.sv)
   CONF_STR_MAPPER_A,
   CONF_STR_SRAM_SIZE_A,
   "-;",
   CONF_STR_SLOT_B,
   CONF_STR_EXPAND_B,
   CONF_STR_SUBSLOT_B,
   // Deliberately F, NOT FS.  The S would set `opensave`, and user_io.cpp:2937
   // mounts the companion <rom>.sav with a HARDCODED drive index 0 -- there is only
   // ever ONE save image and it is on VD0.  Adding S to slot B therefore does not
   // give slot B a save, it STEALS VD0 from slot A: loading any slot-B ROM unmounts
   // <romA>.sav, and the end-of-upload load_sram then reads <romB>.sav into slot A's
   // SRAM / flash region, after which the next SRAM Save writes slot A's data into
   // <romB>.sav.  Both files are destroyed.  Verified against the firmware source
   // and reachable in the DEFAULT configuration.  Slot B saving needs a firmware
   // answer, not a CONF_STR flag.
   "H8H4F4,ROM,Load,33000000;",        // slot-level copy; the sub-slot page has its own (msx_config.sv)
   //  SLOT B = Y8960: the same file index, named for what it takes.  The BIOS cannot
   //  ship with the core; it comes from the FW PACK ("Y8960_BIOS", built from your own
   //  y8960bas.rom) and a file loaded on this row replaces it.  With neither the upload
   //  skips the row and the slot stays empty (software finds the cartridge by its "AB"
   //  header).  Shown in place of the row above (never both), so the rows below do not move.
   "hEF4,ROM,Load Y8960 BIOS ROM(opt),33000000;",
   CONF_STR_MAPPER_B,
   //  Disabled (D6), not hidden (H6), since 2026-10-05: with no SRAM the rows below
   //  stay in place, greyed, and Enter on them does nothing (Main_MiSTer menu.cpp:
   //  a D row keeps its menumask bit and acts only `if (p && !d)`).  Hidden, they
   //  vanished and an OSD driver counting Down presses (misterclaw) could not know
   //  where SRAM Save was without knowing mask 6 -- one row off is SRAM Load,
   //  which overwrites the SRAM.  The separator is plain for the same layout.
   "-;",
   //  SRAM Save moved 38 -> 11 on 2026-10-05 so that 38:36 is one free run for the
   //  R800 VDP wait dial (below), which used to sit on 77:75 -- INSIDE slot A's
   //  sub-slot fields [75:73]/[78:76] (msx_config.sv).  An R button stores 0, and
   //  bit 11 had never been assigned (board MSX1.CFG reads 0).
   "D6R[11],SRAM Save;",
   "D6R[39],SRAM Load;",
   // Autosave.  SRAM (the slot A .sav and the SRAM file) is saved when the CPU's
   // writes to it go quiet, or at once before a download or a reset button
   // (nvram_backup, 2026-10-04) -- opening the OSD to switch this Off no longer
   // saves first.  Flash carts (ASCII16X / Yamanooto) still save when the OSD
   // opens: flash_dirtysave acts only when something was programmed since the
   // last save (dirty_new), so browsing the menu does not rewrite the .sav.
   // Default Off; bit 52 measured zero in the shipped MSX1.CFG (2026-09-05 audit).
   "D6O[52],SRAM Autosave,Off,On;",
   "-;",
   "C,Cheats;",
   "FC7,GG,Load Cheat;",
   "O[51],Cheats,On,Off;",
   "h1-;",
   "h1S5,DSK,Mount Drive A:;",
   "SC4,VHD,Load SD card;",
   // The SRAM file (VD1): FM-PAC, GameMaster2, Halnote, Panasonic firmware SRAM
   // and the RTC settings, one 64 kB entry each (docs/sram_images.md).  The pack
   // tools make an empty one next to the machine packs; the firmware remembers
   // the pick in config/MSX1.s1 and mounts it at every core start.  An SC mount
   // is opened without O_CREAT and never grows, so the file must already exist.
   // Label width: the row prints as " <label> *.NVR" and an OSD row holds 29
   // characters (256 px - 22 px title stripe, 8 px font; Main_MiSTer osd.cpp /
   // menu.cpp) -- this one is 28.  "...FILE" did not fit: the extension was cut.
   // No commas inside a label: substrcpy (user_io.cpp) splits fields on every
   // ',', so "SRAM(PAC,Turbo-R,...)" would have shown as "SRAM(PAC".
   "SC1,NVR,SRAM(PAC/Turbo-R/...);",
   "-;",
   "O[8],Tape Input,File,ADC;",
   "H0F5,CAS,Cas File,31600000;",
   "H0T9,Tape Rewind;",
   "-;",
   //  One page for video and audio since 2026-10-05 (user request): the audio rows
   //  below kept their status bits, only their page prefix moved P2 -> P1, so a
   //  saved MSX1.CFG keeps every setting.  They follow the video rows in CONF_STR
   //  order, after an "Audio:" label.  Page 2 is now unused.
   "P1,Video & Audio settings;",
   "h2P1O[14:13],Video mode,AUTO,PAL,NTSC;",
   "H2P1O[12],Video mode,PAL,NTSC;",
   "P1O[2:1],Aspect ratio,Original,Full Screen,[ARC1],[ARC2];",
   "P1O[5:3],Scandoubler Fx,None,HQ2x-320,HQ2x-160,CRT 25%,CRT 50%,CRT 75%;",
   "P1O[7:6],Scale,Normal,V-Integer,Narrower HV-Integer,Wider HV-Integer;",
   "P1O[40],Vertical Crop,No,Yes;",
`ifndef MSX_V9968
   //  ESE VDP only: the V9968 build ignores both bits (msx.sv ifndef MSX_V9968)
   "P1O[41],Border,No,Yes;",
   "P1O[42],V9958,No,Yes;",
`else
   //  V9968 build: normal-speed (HS=0) VDP commands at the V9938's speed, for software that
   //  times the VDP (Go Figure: "Abnormal fast VDP").  Never used before, so saved .CFG = 0.
`ifndef V9968_UPSTREAM
   //  custom-build options (the upstream build, V9968_UPSTREAM, has neither feature)
   "P1O[127],VDP command speed,V9968,V9938;",
   //  Geo3D draws flat faces row by row; in SCREEN 8 a row can be one HMMV instead of a LINE
   //  (about 2.7x faster on the V9968).  Bit 59 since 2026-12-31; it was 35, the top bit of slot
   //  B's Mapper type (O[35:32], msx_config.sv): HMMV added 8 to the mapper, and the mappers from
   //  R-TYPE on switched HMMV on.  59 was the top bit of an OPL4 FM volume until 2026-08 and the
   //  board's .CFG has a 1 there: this can come up at HMMV once.  Not 45: that is MoonSound
   //  Off/On in the V9958 and V9990 cores, which share MSX1.CFG.
   "P1O[59],Geo3D fill (SCREEN 8),LINE,HMMV;",
`endif
`endif
   //  How long the CPU is held between two VDP port accesses while NextZ80 owns
   //  the bus.  A real turbo R waits 8.66 us; this core used to wait 1.49 us,
   //  which compressed ASO's 24-write split-screen block from 3.4 raster lines
   //  into 0.2 and cost 2-3% of Z80BENCH's characters outright.  10.1 us restored
   //  both, so it is entry 0, but the needed value moves with how fast the code
   //  around the block runs -- hence a dial rather than a constant.  Entry 0 is
   //  the real machine's own 8.66 us: 10.1 restored the band but left the top
   //  sprites clipped and the bottom 2-3 lines flashing, which is the signature
   //  of a block that runs LONG (24 writes x 10.1 = 3.8 lines against the real
   //  3.4), so the honest value is also the likely right one.  10.1 is entry 1,
   //  one click away.  Bits 75-77 have never been assigned (board .CFG reads them
   //  0, so entry 0 it is).  [2026-10-05: that was wrong -- 75:73/78:76 were slot A's
   //  sub-slot 0/1 device fields since 2026-08-26, so the dial and the sub-slot
   //  page wrote each other's bits (seen on hardware: Sub-slot 0 read 7 with the
   //  dial at 10.8us).  The dial now lives on 38:36; see below.]
   //  T80s is unaffected: it keeps the 32 clk21m spacing and loses nothing.
   //  "R800 VDP wait" moved to the CPU page (P6) on 2026-09-28, and to bits 38:36 on
   //  2026-10-05 (out of the sub-slot fields).  36/37 were the CPU turbo dial before
   //  bef9f91 moved it to 58:56, so an old CFG can start this dial at 1 or 2.
   "-;",
   //  MIDI: an I/O-only MSX-MIDI (the "MIDI Interface 3" kind -- no ROM, no
   //  memory slot) at E8h-EFh, on any machine.  An I/O device, so it sits with
   //  the joystick adapter rather than under Audio.  The FS-A1GT's built-in one
   //  is declared by its machine pack and does not need this.  Off by default:
   //  a device that always answers E8h-EFh changes what MIDI-aware software
   //  does, which is right when the user plugged one in and wrong otherwise.
   //  Hidden while the MIDI is fixed by the machine (menumask 9): the FS-A1GT's
   //  built-in device (10) or MU-PACK in slot B.  The line that replaces it says
   //  which, so the row does not just vanish.
   "H9O[24],MIDI,Off,On;",
   "h9HA-,MIDI: MU-PACK (Slot B) active;",
   "hA-,MIDI: FS-A1GT built-in active;",
   //  MT32-pi page, shown only while one answers on the USER port (menumask 'F' =
   //  mt32_available; "h" = hide while the bit is 0, H/h BEFORE P -- see the OPL4
   //  note).  Layout and option lists follow the X68000 core.  Bits: 25 and 54:53
   //  are holes whose saved value on the user's MSX1.CFG is 0; 120-126 are ABOVE
   //  the highest bit this core had used (119) -- hps_io and the firmware carry
   //  128, but that range has not been seen working on the board here yet.  The
   //  free holes below 119 (49, 50, 55, 59, all taken since) hold stale 1s in that CFG, and the
   //  MT32-pi reads Synth/ROM/SoundFont continuously, so a stale 1 there would
   //  silently reconfigure the user's synth on every boot.
   "hFP5,MT32-pi;",
   "hFP5-;",
   "hFP5O[25],Use MT32-pi,Yes,No;",
   "hFP5O[54:53],Show Info,No,Yes,LCD-On(non-FB),LCD-Auto(non-FB);",
   "hFP5-;",
   "hFP5-,Default Config:;",
   "hFP5O[120],Synth,Munt,FluidSynth;",
   "hFP5O[122:121],Munt ROM,MT-32 v1,MT-32 v2,CM-32L;",
   "hFP5O[125:123],SoundFont,0,1,2,3,4,5,6,7;",
   "hFP5-;",
   "hFP5R[126],Reset Hanging Notes;",
   "-;",
   "O[16:15],JoyMega Pad,Off,Port A,Port B,Both;",
   "O[55],JoyMega Buttons,6,3;",
   //  What the host keyboard types: by position (the key where the MSX has it), or the character
   //  of a PC layout (rtl/peripheral/keyboard.sv; the pack carries the machine's character table).
   //  The ROM holds eight layouts in the order of tools/CreateKeyMap/core/kbd_tables.json; the row
   //  offers the first one, by the user's choice (2026-12-31): one bit.  All eight need four bits
   //  in a row, and there are none left but the SCC channel mutes 69:65.
   //  117 was "Turbo R features" until 2026-09-28: an old .CFG may bring this up at US.
   "O[117],PC keyboard,Positional,US;",
   "O[43],Pause on OSD,No,Yes;",
   "T[44],Pause;",
   "-;",
   // Mask prefixes are <action><index> and the action loop runs before anything
   // else with no second pass (see the note by the OPL4 rows), so the prefix comes
   // FIRST and before the page letter: "HDP6O[..]" is hide(H) on mask 'D' = 13,
   // inside page 6.  "hD" shows the row only while the mask bit is 1.  The mask
   // decoder is hardware-confirmed (20260919a with D/E, 20260927 with h7/h8/hF).
   //  CPU page (P6; P1-P5 are taken).  The rows differ by PACK through mask 'D' =
   //  the loaded BIOS is a turbo R (memory_upload latches byte 002Dh of the slot
   //  0-0 page-0 ROM): a plain MSX gets the Z80 ladder only; a turbo R gets the
   //  CPU choice, both ladders and the R800 VDP access wait.  Same status bits as
   //  before (58:56, 70, 119:118; the VDP wait moved 77:75 -> 38:36 on 2026-10-05),
   //  so a saved CFG keeps its meaning.
   //  Retired here: the OSD-global "Turbo R features" (117), which on an FS-A1F
   //  overlaid 002Dh with 03 and made Z80BENCH call it a turbo R (2026-09-28); and
   //  masks D/E that hid the unused ladder under Force Z80/R800 -- all 16 mask bits
   //  were taken and the pack-class bit matters more.  An unused ladder now just
   //  shows.  The R800 entries: 7.16 MHz is clk21m/3 = the real R800 clock (the
   //  THROUGHPUT is still NextZ80's, ~920% vs a real 575%); 21.5 is NextZ80 let
   //  loose.  Auto is what a real turbo R does (powers up as a Z80, the BIOS or
   //  the game moves it with CHGCPU); Force Z80/R800 stay for hand tests.
   "P6,CPU;",
   "HDP6O[58:56],Z80 Speed,3.58MHz,5.37MHz (Panasonic),7.16MHz,10.7MHz,21.5MHz;",
   "hDP6O[119:118],CPU (turbo R),Auto,Force Z80,Force R800;",
   "hDP6O[58:56],Z80 Speed,3.58MHz,5.37MHz (Panasonic),7.16MHz,10.7MHz,21.5MHz;",
   "hDP6O[70],R800 Speed,7.16MHz,21.5MHz;",
`ifdef MSX_V9968
   "hDP6O[38:36],R800 VDP access wait,8.66us (real),None,1.0us,2.0us,3.0us,4.7us,6.0us,7.5us;",
`else
   "hDP6O[38:36],R800 VDP access wait,8.66us (real),10.1us,9.3us,7.5us,6.0us,10.8us,11.8us,4.7us;",
`endif
   "P1-;",
   "P1-,Audio:;",
   //  Audio order (2026-10-05, user request): PSG, MSX-MUSIC | SCC | MoonSound,
   //  each source's Mute right above its Volume.  Row order only -- every status
   //  bit is the same, so a saved MSX1.CFG keeps all settings.
   // Mutes are their own rows, not an 11th rung on the gain ladder: mute is the
   // most-used control on this page (10 presses away at the end of a ladder), and
   // a separate toggle keeps the trim while muted.  SCC needs no Mute row of its
   // own: both slots off IS SCC muted.
   "P1O[62],PSG Mute,Off,On;",
   "P1O[100:97],PSG Volume,0dB,-2dB,-4dB,-6dB,-8dB,0dB,+2dB,+4dB,+6dB,+8dB;",
   "P1O[63],MSX-MUSIC Mute,Off,On;",
   "P1O[104:101],MSX-MUSIC Volume,0dB,-2dB,-4dB,-6dB,-8dB,0dB,+2dB,+4dB,+6dB,+8dB;",
   "P1-;",
   // Per-cartridge SCC mute.  Applied to scc_sound's oe, which feeds only the
   // wave mix -- register access and chip state are untouched.
   // Worded as Mute/Off,On like every other row in this block.  As "SCC Slot A:
   // On,Off" it sat between two Mute rows with the polarity flipped, so a column
   // of Off,Off,On,On all meant "audible".  The bit is unchanged: 0 = audible.
   "P1O[60],SCC Slot A Mute,Off,On;",
   "P1O[61],SCC Slot B Mute,Off,On;",
   "P1O[108:105],SCC Volume,0dB,-2dB,-4dB,-6dB,-8dB,0dB,+2dB,+4dB,+6dB,+8dB;",
   // ---- diagnostics (SCC_DIAG) --------------------------------------------
   // Per-CHANNEL mute, both cartridges at once; combine with the two slot rows
   // above to isolate any one voice ("slot A, ch3 only" = mute slot B and the
   // other four channels).  Applied inside IKASCC at its summer, so the muted
   // channel's registers, wave RAM, position counter and multiplier keep
   // running -- muting one voice cannot alter the other four, which is what
   // makes this usable as a measurement tool.
   // Bits [69:65] were picked by reading the board's own /media/fat/config/
   // MSX1.CFG: they are the free bits that are also ZERO there, so they come up
   // audible on a machine that has never seen this build.  49/50/55/59 were
   // free too but carry stale 1s in that file.
   // No menumask: index 13 is the next free one and it failed on hardware
   // (see the OPL4 note below), so these rows are never hidden.
   //  Kept with the SCC rows they qualify (2026-10-05).
   `ifdef SCC_DIAG
   "P1O[65],SCC Ch1 Mute,Off,On;",
   "P1O[66],SCC Ch2 Mute,Off,On;",
   "P1O[67],SCC Ch3 Mute,Off,On;",
   "P1O[68],SCC Ch4 Mute,Off,On;",
   "P1O[69],SCC Ch5 Mute,Off,On;",
   `endif
   "P1-;",
   //  One card at a time: the MSX-AUDIO borrows the MoonSound's OPL3.  Entry 0 is
   //  MoonSound, so a fresh .CFG keeps what the core did before this row.
   "P1O[50:49],Audio Card,MoonSound,MSX-AUDIO,None;",
   // The OPL4 rows are indented and carry the OPL4 prefix because "FM" alone was
   // ambiguous: OPLL is what everyone calls FM sound, but fm_mute gates the
   // MoonSound OPL3 side and never touches the OPLL.
   // They are NOT hidden when MoonSound is off, but the reason recorded here used
   // to be wrong and is worth correcting.  An "HD" (menumask[13]) hide was tried in
   // d504712, made all four vanish in BOTH states, and was blamed on index 13 being
   // out of range.  It is not: menu.cpp's index decoder is user_io_status_bits(),
   // which maps '0'-'9' to 0-9 and 'A'-'V' to 10-41, so 'D' is 13, and hdmask comes
   // from spi_uio_cmd16 so bits 0-15 are all live.  The actual fault was the prefix
   // ORDER.  menu.cpp:1960 runs `while (p[0]=='H'||'D'||'h'||'d') {...; p+=2;}`
   // and only THEN looks at 'P' -- there is no second H/D pass afterwards.  The
   // attempt wrote "P2HDO[46]", so p[0] was 'P', the mask loop never ran, and the
   // leftover "HD" corrupted the option parse.  Every working hide in this core puts
   // H first: "H2P1O[12]", "h7HBP3O[23:20]", "H7H3FS3".  Written "HDP2O[46]" it
   // would work, and menumask 13/14/15 are all still free.
   // Labels are dB VS UNITY, matching the PSG/OPLL/SCC rows above (0dB = no gain).
   // They used to be offsets from the shipping default, so "0dB" was really -3.98 dB
   // and "+8dB" was really +4.01.  Fixed by moving the VALUES to the names, not by
   // renaming the steps: FM "+8dB" is mul 322 = a real +8 dB.  Entry 0 = default.
   "P1O[46], PCM/ADPCM Mute,Off,On;",
   "P1O[112:109], PCM/ADPCM Volume,0dB,-2dB,-4dB,-6dB,-8dB,0dB,+2dB,+4dB,+6dB,+8dB;",
   "P1O[47], Card FM Mute,Off,On;",
   "P1O[116:113], Card FM Volume,+4dB,+6dB,+8dB,0dB,-2dB,-4dB,-6dB,-8dB,0dB,+2dB;",
   "-;",
   "O[64],Reset on ROM change,Yes,No;",
   "O[48],Debug Overlay,Off,On;",
   "-;",
   "T[0],Reset;",
   "R[10],Reset & Detach ROM Cartridge;",					
   "R[0],Reset and close OSD;",
   // Button names for the firmware's "Define buttons" flow.  get_btn()
   // (Main_MiSTer input.cpp) scans CONF_STR from index 2, so this must not sit
   // at 0/1 -- the same rule that hid the Cheats "C" token.  Plain "J", NOT
   // "J1": the 1 sets joy_force, which locks the keyboard into joystick
   // emulation and would steal the cursor keys from MSX software.  The stock
   // MSX_MiSTer core spells it "J,Fire 1,Fire 2;" for the same reason.
   // Name n lands on joystick_0[4+n].  4..11 are the Mega Drive pad; 4 and 5 are
   // its B and C because those are the two the MSX port reads as triggers, so
   // they stay the MSX's two triggers with JoyMega off as well.  12..14 press
   // keys (joykey.sv) and 15 is Pause.
   // Twelve names is also where the framework's own documented ceiling sits,
   // and it keeps every button inside the low 16 bits of the joystick word.
   "J,Fire 1 (B),Fire 2 (C),A,Start,X,Y,Z,Mode,Space,Return,F1,Pause;",
   // Default map for a pad that has never been through "Define buttons".
   // map_joystick() only recognises the base names (A B X Y L R Select Start),
   // so the readable names above would otherwise map to nothing; a blank entry
   // means "no default".  A and B stay on the pad's A and B because that is the
   // plain-MSX two-trigger case, which is what most software uses.
   "jn,A,B,X,Start,L,Y,R,Select,,,,;",
   //  Event channel, not a menu row: user_io.cpp:2640 scans the CONF_STR from
   //  index 2 for a token starting with I and prints its info_n-th field when the
   //  core pulses info_req.  hps_io clears info_n on the read, so one pulse is one
   //  message.  Used for "the CPU has settled in X", debounced -- CORER.SYS swaps
   //  CPU per BDOS call and an undebounced popup would be unreadable.
   //  It MUST sit after the last menu row.  menu.cpp draws rows with a loop that has
   //  no branch for I, but picks the selected one with a loop that counts every token
   //  whose first letter is >= 'A' -- so an I in the middle shifts every row below it
   //  by one (20260920d: Enter on "Reset" toggled "Debug overlay").
   "I,CPU: Z80,CPU: R800,",
   //  3..14: the MT32-pi's mode after it changes (Show Info = Yes)
   "MT32-pi: SoundFont #0,MT32-pi: SoundFont #1,MT32-pi: SoundFont #2,MT32-pi: SoundFont #3,",
   "MT32-pi: SoundFont #4,MT32-pi: SoundFont #5,MT32-pi: SoundFont #6,MT32-pi: SoundFont #7,",
   "MT32-pi: MT-32 v1,MT32-pi: MT-32 v2,MT32-pi: CM-32L,MT32-pi: Unknown mode;",
   "V,v",`BUILD_DATE 
};

//  hps_io takes 16 and all sixteen are live (menu.cpp reads hdmask through
//  spi_uio_cmd16), so 13/14/15 are free -- see the note on the OPL4 rows for why
//  the one attempt at 13 failed.  [12:7] = expanded-slot menu masks (H7..HC).
wire [15:0] status_menumask;
wire [1:0] sdram_size;
assign status_menumask[0] = msxConfig.cas_audio_src == CAS_AUDIO_ADC;
assign status_menumask[1] = fdc_enabled;
assign status_menumask[2] = bios_config.use_FDC;
assign status_menumask[3] = ROM_A_load_hide;
assign status_menumask[4] = ROM_B_load_hide;
assign status_menumask[5] = sram_A_select_hide;
// H6 hides SRAM Save / SRAM Load.  A flash cartridge has no SRAM region at all --
// its persistence goes through flash_dirtysave -- so the size sum is 0 and the
// buttons would be hidden, leaving the user no way to trigger a save.  ASCII16X
// was already excepted for exactly this reason; Yamanooto needs the same, or its
// newly-wired flash write path is unreachable from the UI.
assign status_menumask[7]  = slotA_classic_hide;   // slot A expanded -> hide its one-device line
assign status_menumask[8]  = slotB_classic_hide;
//  9/10 used to be subA/subB_page_hide, which are only ever ~7/~8; the sub-slot
//  pages now test h7/h8 and these two carry the MIDI rows (assigned below, next to
//  msx_device).
assign status_menumask[11] = mapper_A_hide;        // 'B': no ROM sub-slot -> Mapper/SRAM entries hidden
assign status_menumask[12] = mapper_B_hide;        // 'C'
assign status_menumask[13] = pack_turbor;                  // 'D': the loaded pack is a turbo R (CPU page rows)
assign status_menumask[14] = status[31:29] == 3'd6 & ~status[72];  // 'E': SLOT B = Y8960 (not expanded) -> its BIOS row
assign status_menumask[15] = mt32_avail_s;                 // 'F': an MT32-pi answers -> show its page
//  Auto shows BOTH: the two ladders are independent knobs and in Auto both are live,
//  each applying while its own core has the bus.
assign status_menumask[6] = (lookup_SRAM[0].size + lookup_SRAM[1].size + lookup_SRAM[2].size + lookup_SRAM[3].size == 0)
                          & (cart_conf[0].selected_mapper != MAPPER_ASCII16X)
                          & (cart_conf[0].selected_mapper != MAPPER_YAMANOOTO)
                          & (cart_conf[1].selected_mapper != MAPPER_ASCII16X)
                          & (cart_conf[1].selected_mapper != MAPPER_YAMANOOTO);
assign sdram_size         = sdram_sz[15] ? sdram_sz[1:0] : 2'b00;

hps_io #(.CONF_STR(CONF_STR),.VDNUM(VDNUM)) hps_io
(
   .clk_sys(clk21m),
   .HPS_BUS(HPS_BUS),
   .EXT_BUS(),
   .gamma_bus(gamma_bus),
   .forced_scandoubler(forced_scandoubler),
   .buttons(buttons),
   .status(status),
   .status_menumask(status_menumask),
   .info_req(info_req),
   .info(info),
   .ps2_key(ps2_key),
   .ps2_mouse(ps2_mouse),
   .joystick_0(joy0_all),
   .joystick_1(joy1_all),
   .ioctl_download(ioctl_download),
   .ioctl_index(ioctl_index),
   .ioctl_wr(ioctl_wr),
   .ioctl_addr(ioctl_addr),
   .ioctl_dout(ioctl_dout),
   .img_mounted(img_mounted),
   .img_size(img_size),
   .img_readonly(img_readonly),
   .sd_lba(sd_lba),
   .sd_rd(sd_rd),
   .sd_wr(sd_wr),
   .sd_ack(sd_ack),
   .sd_buff_addr(sd_buff_addr),
   .sd_buff_dout(sd_buff_dout),
   .sd_buff_din(sd_buff_din),
   .sd_buff_wr(sd_buff_wr),
   .sdram_sz(sdram_sz),
   .RTC(rtc)
);

/////////////////   CONFIG   /////////////////
wire [5:0] mapper_A, mapper_B;
wire       reload, sram_A_select_hide, fdc_enabled, ROM_A_load_hide, ROM_B_load_hide;
wire       slotA_classic_hide, slotB_classic_hide, subA_page_hide, subB_page_hide, mapper_A_hide, mapper_B_hide;

msx_config msx_config 
(
   .clk(clk21m),
   .reset(reset),
   .bios_config(bios_config),
   .HPS_status(status),
   .scandoubler(scandoubler),
   .sdram_size(sdram_size),
   .cart_conf(cart_conf),
   .reload(reload),
   .rom_loaded(rom_loaded),
   .rom_big(rom_big),
   .sram_A_select_hide(sram_A_select_hide),
   .slotA_classic_hide(slotA_classic_hide),
   .slotB_classic_hide(slotB_classic_hide),
   .subA_page_hide(subA_page_hide),
   .subB_page_hide(subB_page_hide),
   .mapper_A_hide(mapper_A_hide),
   .mapper_B_hide(mapper_B_hide),
   .ROM_A_load_hide(ROM_A_load_hide),
   .ROM_B_load_hide(ROM_B_load_hide),
   .fdc_enabled(fdc_enabled),
   .msxConfig(msxConfig)
);

/////////////////   CLOCKS   /////////////////
wire clk21m, clk_sdram, locked_sdram;
wire ce_10m7_p, ce_10m7_n, ce_5m39_p, ce_5m39_n, ce_3m58_p, ce_3m58_n, ce_10hz;
// CPU turbo (the old status[37:36] dial is gone: 58:56 since bef9f91, and 38:36
// is the R800 VDP wait since 2026-10-05).
// Bound by name into `clock clock (.*)` below.
// Panasonic FS-A1FX/WX/WSX expose the turbo on I/O 40H/41H (dev_matsushita).
// The port can only RAISE the speed: if the OSD already asks for something
// faster than 5.37MHz, software turning "turbo on" must not slow the machine
// down.  Speeds are encoded in ascending frequency order, so this is a max().
wire        msx_turbo_req;          // from msx.sv <- msx_slots <- dev_matsushita
//  Speed index, three bits now: 0=3.58 1=5.37 2=7.16 3=10.7 4=21.5.  The two
//  higher labels the menu offers are NextZ80 territory and clamp to 4 here --
//  T80s tops out at clk21m/1 and there is nothing above it to select.
//  msx_turbo_req is the Panasonic port's software turbo request; it still only
//  bumps a machine sitting at stock, and it still bumps it to 5.37.
//  Moved off O[37:36]: the field needs three bits and 38 is SRAM Save.  56-58
//  were picked by reading the board's own /media/fat/config/MSX1.CFG rather than
//  by looking for gaps in the source -- a bit that is unused in the RTL can still
//  hold a 1 left by an older build, and 49/50/55/59 do exactly that (measured
//  0x...  bits 49,50,55,59 = 1).  56/57/58 are 0 there, so an un-updated CFG
//  lands on speed 0 = 3.58 MHz, which is the safe default.
wire  [2:0] cpu_speed_sel = (status[58:56] > 3'd4) ? 3'd4 : status[58:56];
//  ...but NOT on a turbo R.  The GT/ST packs declare DEV_MATSUSHITA because the
//  machine really does carry the switched device on 40H/41H (firmware switch,
//  kanji) -- what it does NOT carry is the 5.37 MHz turbo: a turbo R changes
//  CPUs instead.  Its firmware still writes 41H, so bit 0 landed in the turbo
//  request and Z80BENCH measured a GT pack's Z80 at 5.36 MHz with the OSD set to
//  3.58 (board, 2026-09-20).  Gate the request on turbo R features being off, so
//  an MSX2+ Panasonic pack keeps the port turbo and a turbo R pack does not.
//  turbo R hardware (S1990 E4h/E5h, BIOS CHGCPU/GETCPU overlay, E6h timer, A4h/A5h
//  PCM, A7h pause -- rtl/peripheral/turbor) follows the PACK, not an OSD switch:
//  memory_upload reads byte 002Dh of the BIOS that lands in slot 0-0 page 0, and 3
//  is a turbo R.  Until 2026-09-28 this was status[117], OSD-global, and with it On
//  an FS-A1F reported itself as a turbo R to Z80BENCH (002Dh overlaid with 03).
wire        pack_turbor  = (bios_config.ver == 8'h03);
wire        turbor_en    = pack_turbor;
wire  [2:0] cpu_speed_osd = (msx_turbo_req & ~turbor_en & cpu_speed_sel == 3'd0) ? 3'd1 : cpu_speed_sel;

//  Two CPUs, one bus, no reset between them (rtl/cpu/cpuswap, msx.sv): T80s at
//  every speed, NextZ80 as the turbo R's R800.  While NextZ80 owns the bus the
//  CPU-rate enable runs at full rate: ce_cpu still clocks the PSG bus strobe, the
//  M1 wait pair and the FDC, and NextZ80's I/O cycles are only as long as the bus
//  guard makes them.  clock.sv changes rate at a bus-idle point, as for any speed
//  step.  Back on T80s the OSD speed returns the same way.
wire        use_nz;                 // from msx.sv: NextZ80 owns the bus
wire        cpu_paced;              // from msx.sv: 0 = stock T80s (sdram_tdm learns its T-state grid)
`ifdef MSX_V9968
//  The V9968 build (plan S5): msx.sv's V9968 VRAM port -> v9968_link -> sdram_tdm's V slot.
wire [21:2] v99_vram_address; wire v99_vram_write, v99_vram_valid, v99_vram_rdata_en;
wire [31:0] v99_vram_wdata, v99_vram_rdata; wire [3:0] v99_vram_wdata_mask;
wire        v99_reset_n, v99_go, v99_tdm_run, v99_video;
//  "Scandoubler Fx" (status[5:3]) drives the V9968's own scanlines in this build: the
//  scandoubler is off (31 kHz), so video_mixer's CRT modes would do nothing.  None and
//  HQ2x -> off, CRT 25/50/75% -> 1/2/3.
wire  [1:0] v99_scanline = (status[5:3] == 3'd3) ? 2'd1 :
                           (status[5:3] == 3'd4) ? 2'd2 :
                           (status[5:3] == 3'd5) ? 2'd3 : 2'd0;
wire        v99_cmd_v9938 = status[127];   // OSD: HS=0 command waits of the V9938 (v9968_cmdwait)
wire        v99_geo_hmmv  = status[59];    // OSD: Geo3D flat rows as HMMV in SCREEN 8 (35 until 2026-12-31: slot B's mapper)
wire  [3:0] v99_tdm_ph;
wire        v99_req, v99_we, v99_grant, v99_rvalid;
wire [19:0] v99_addr; wire [31:0] v99_wdata, v99_rdata; wire [3:0] v99_be;
wire [15:0] v99_late_cnt, v99_mon_drop, v99_mon_mis;
`else
wire        v99_video = 1'b0;
`endif
wire  [2:0] cpu_speed = use_nz ? 3'd4 : cpu_speed_osd;
wire        cpu_turbo;              // driven by clock.sv from the latched speed
wire  [2:0] cpu_speed_q;            // latched speed, back out of clock.sv
wire        cpu_bus_idle;           // from msx.sv, gates the speed latch
wire        ce_cpu;
//  MSX_V9968 (build option): the V9968 VDP runs on clk_vdp = 85.909080 MHz, 2/3 of
//  clk_sdram and 4 x clk21m, from the same VCO at phase 0 (rtl/pll_v9968.v).
wire clk_vdp;
wire clk_geo;
`ifdef MSX_V9968
pll_v9968 pll
(
   .refclk(CLK_50M),
   .rst(0),
   .outclk_0(clk_sdram), //128.863620
   .outclk_1(clk21m),    //21.477270
   .outclk_2(clk_vdp),   //85.909080
   .outclk_3(clk_geo),   //42.954540 = clk_vdp / 2, phase 0 (Geo3D engine; unused until it is wired)
   .locked(locked_sdram)
);
`else
assign clk_vdp = 1'b0;
assign clk_geo = 1'b0;
pll pll
(
   .refclk(CLK_50M),
   .rst(0),
   .outclk_0(clk_sdram), //128.863620 (the comment used to say 85.909090)
   .outclk_1(clk21m),    //21.477270
   .locked(locked_sdram)
);
`endif

clock clock
(
	.*
);


/////////////////    RESET   /////////////////
// "Reset on ROM change" (O[64], default Yes) -- when set to No the machine is held
// rather than reset while memory_upload streams, so a mapper or ROM can be swapped
// under a running program.  The hold is essential: reset_rq is what keeps the CPU
// off the bus while SDRAM and the slot layout change underneath it, so dropping it
// outright would be a genuine hazard, not a cosmetic one.  msx_pause already gates
// every CPU clock enable and is used the same way by the nvram DMA.
// Power-on is unaffected either way -- RESET covers it.
// Caveat, and it is why the default is Yes: across a no-reset swap the slot/subslot
// select registers and the mapper's own bank registers keep their old values.
// S3 (OPEN): `flash16x_active`/`base`/`size` (msx_slots.sv) are cleared ONLY by
// reset, and flash_dirtysave reads flash16x_base LIVE, so across a no-reset swap
// of a flash cart the next .sav DMA can point at the departed cart's SDRAM region.
// 042cc0d tried to guard this with `& ~|flash16x_active` HERE, meaning to refuse
// the no-reset path -- but the no-reset path is decided by reset_raw, so the term
// only dropped this hold: after one flash-cart access every later upload ran with
// the CPU unpaused and the OPL4 live, and S3 was not prevented either
// (sim/run_uphold.sh T2/T3/T2c).  Removed.  Forcing a reset instead would break
// what the toggle promises; S3 wants a narrow fix -- release a cart's base only
// when the upload replaces that cart's slot, touching the restore decision alone
// (not save, autosave or dirty capture, which a still-inserted cart needs).
wire upload_hold = reset_rq & status[64];
// msx_pause freezes the CPU clock enables, but MoonSound runs on clk_sdram and is
// held only by `reset`.  With the toggle at No it would keep issuing SDRAM ch4
// traffic while memory_upload streams megabytes into ch1 -- and a FW PACK upload
// moves pcm_rom_base under a live PCM fetch.  This core has twice been bitten by
// sustained multi-channel SDRAM pressure, so keep the OPL4 in reset for the whole
// transfer regardless of the toggle.  It loses its state, which is the right
// trade against corrupting the transfer.
wire reset_ms = reset | upload_hold;

// ---- a save in progress outranks the reset buttons (2026-09-08) ----------------
// See rtl/save_guard.sv for why, and sim/tb_save_guard.sv for the cases it holds.
//  nvbak_guard: the BRAM SRAM saves (slot A cart .sav, FM-PAC, GM2, machine SRAM).
//  nvbak_dma_active covers only nvram_backup's flash path, which is disabled
//  (`1'b0 &` in nvram_backup.sv), so until 2026-10-04 no SRAM save was guarded:
//  a reset or an upload could cut one half-written, and an upload could start
//  with a save still queued and turn it into a write of the fresh fill pattern.
wire saving = nvbak_dma_active | dump_active | nvbak_guard;   // declared further down, as msx_pause does
wire reset_now, hold_load;
// One pulse when the OSD opens (option O[52]), for flash_dirtysave only (it gates
// itself on dirty_new).  The SRAM saves are written on write since 2026-10-04.
reg autosave_osd_q;
always @(posedge clk21m) autosave_osd_q <= OSD_STATUS;
wire autosave = status[52] & OSD_STATUS & ~autosave_osd_q;
save_guard u_save_guard
(
   .clk       (clk21m),
   .saving    (saving),
   .reset_btn (status[0] | status[10]),   // RESET (power-on) deliberately excluded
   .reset_now (reset_now),
   .hold_load (hold_load)
);

//  `reset` used to be this expression straight out of hps_io: RESET and status[64]
//  are HPS-written and asynchronous to clk21m, so both the WIDTH and the RELEASE
//  EDGE of the machine reset depended on where the fitter happened to place a
//  register three levels down (SEED 6 missed recovery by -0.255 ns on
//  status[64] -> u_pcm).  Two consequences on hardware: a sub-clk21m glitch resets
//  jt8255 (asynchronous) without the CPU (synchronous) noticing -- port A reverts
//  to an input and every IN A,(A8) then reads 00, the self-erasing slot map
//  (see the PPI witness in msx.sv) -- and different modules leave reset on
//  different edges, which is what an intermittent boot looks like.
//  So: two flops into clk21m, then a 63-cycle stretch (~3 us).  Every consumer
//  (msx, msx_config, nvram_backup, flash_dirtysave, the PPI counter, cpu_applied)
//  runs on clk21m, so all they see is a clean, wider pulse that ends on a clk21m
//  edge; MoonSound's reset_ms is derived from this one and keeps its behaviour.
wire reset_raw = RESET | reset_now | (reset_rq & ~status[64]);
reg  [1:0] rst_meta = 2'b11;
reg  [5:0] rst_hold = 6'h3F;
always @(posedge clk21m) begin
   rst_meta <= {rst_meta[0], reset_raw};
   if (rst_meta[1])       rst_hold <= 6'h3F;
   else if (|rst_hold)    rst_hold <= rst_hold - 6'd1;
end
wire reset = rst_meta[1] | (|rst_hold);

//  OSD "CPU (turbo R)": applied through the S1990 (turbor set_stb) when the menu is
//  closed and the choice differs from the last one applied, so software (OUT E5h,
//  CHGCPU) can still switch between OSD visits.  Re-applied after every reset: the
//  S1990 comes out of reset on the Z80.
//  CPU-settled notifier.  use_nz flips hundreds of times a second under software
//  that wraps its BDOS calls in CHGCPU, so the popup only fires once the CPU has
//  stayed put for ~1.5 s -- which is exactly the moment worth seeing (Illusion City
//  settles into R800 about 12 s in; CORER.SYS's per-call flutter never qualifies).
logic        info_req = 1'b0;
logic  [7:0] info;
logic        cpu_seen = 1'b0;
logic [24:0] cpu_hold = 25'd0;
//  Two sources share the one info channel: the CPU notifier and the MT32-pi's mode
//  change.  Each raises a pending flag and a single sender pulses info_req with at
//  least one low clock between pulses -- hps_io latches `info` on the rising edge.
logic        cpu_pend = 1'b0, mt32_pend = 1'b0;
logic  [7:0] cpu_info;
logic  [1:0] mt32_nm_s = 2'b00;
logic        mt32_nm_q = 1'b0;
always @(posedge clk21m) begin
   info_req <= 1'b0;
   if (use_nz != cpu_seen) begin            // still moving: restart the timer
      cpu_seen <= use_nz;
      cpu_hold <= 25'd0;
   end else if (~&cpu_hold) begin
      cpu_hold <= cpu_hold + 25'd1;
      if (&cpu_hold[24:1] & ~cpu_hold[0]) begin   // one pulse, ~1.5 s after settling
         cpu_info <= use_nz ? 8'd2 : 8'd1;        // "I," field 2 = R800, 1 = Z80
         cpu_pend <= 1'b1;
      end
   end

   //  mt32_newmode / mt32_available live in CLK_AUDIO (mt32pi's I2C slave).
   //  mode/rom/sf are written on the same edge as the toggle and are stable by
   //  the time the toggle has crossed two flops.
   mt32_nm_s <= {mt32_nm_s[0], mt32_newmode};
   mt32_av_s <= {mt32_av_s[0], mt32_available};
   mt32_nm_q <= mt32_nm_s[1];
   if ((mt32_nm_s[1] ^ mt32_nm_q) && mt32_info_sel == 2'd1) mt32_pend <= 1'b1;

   if (~info_req) begin
      if (cpu_pend) begin
         info <= cpu_info; info_req <= 1'b1; cpu_pend <= 1'b0;
      end else if (mt32_pend) begin
         info <= (mt32_mode == 8'hA2)                      ? 8'd3 + {5'd0, mt32_sf[2:0]} :
                 (mt32_mode == 8'hA1 && mt32_rom == 8'd0)  ? 8'd11 :
                 (mt32_mode == 8'hA1 && mt32_rom == 8'd1)  ? 8'd12 :
                 (mt32_mode == 8'hA1 && mt32_rom == 8'd2)  ? 8'd13 : 8'd14;
         info_req <= 1'b1; mt32_pend <= 1'b0;
      end
   end
end

//  -----------------------------------------------------------------------------
//  -- MT32-pi on the USER port (sys/mt32pi.sv, after the X68000 core)
//  -----------------------------------------------------------------------------
//  "Use MT32-pi = No" holds its MIDI line idle rather than disconnecting it, so the
//  synth stays detected and the page stays in the menu.  With no MT32-pi at all the
//  mute is 0 and pin 1 is the plain MIDI OUT it always was.
wire mt32_mute  = mt32_available & mt32_use_n;
wire mt32_reset = status[126] | reset;        // "Reset Hanging Notes", or the machine's

//  Hanging notes after a machine reset: the MT32-pi keeps sounding whatever was
//  on when the MSX went away.  ~50 ms after reset is released, bit-bang All Sound
//  Off (CC 78h) and All Notes Off (CC 7Bh) on all 16 channels into the MT32-pi's
//  line only.  8N1 at 31250 baud = 687 clk21m per bit (+0.04 %).
reg        inj_act = 1'b0;
reg        inj_txd = 1'b1;
reg  [6:0] inj_idx;
reg  [3:0] inj_bitn;
reg  [9:0] inj_div;
reg [20:0] inj_dly = 21'd0;
wire [7:0] inj_byte = (inj_idx[2:0] == 3'd0) ? {4'hB, inj_idx[6:3]} :
                      (inj_idx[2:0] == 3'd1) ? 8'h78 :
                      (inj_idx[2:0] == 3'd2) ? 8'h00 :
                      (inj_idx[2:0] == 3'd3) ? {4'hB, inj_idx[6:3]} :
                      (inj_idx[2:0] == 3'd4) ? 8'h7B :
                                               8'h00;
always @(posedge clk21m) begin : mt32_quiet
   reg old_r;
   old_r <= reset;
   if (reset) begin
      inj_act <= 1'b0;
      inj_txd <= 1'b1;
      inj_dly <= 21'd0;
   end else begin
      if (old_r) inj_dly <= 21'd1073864;            // 50 ms
      if (|inj_dly) begin
         inj_dly <= inj_dly - 1'd1;
         if (inj_dly == 21'd1) begin
            inj_act <= 1'b1; inj_idx <= 7'd0; inj_bitn <= 4'd0; inj_div <= 10'd0; inj_txd <= 1'b1;
         end
      end
      if (inj_act) begin
         if (inj_idx[2:0] >= 3'd6) begin             // 6 bytes per channel, skip 6 and 7
            inj_idx <= inj_idx + 1'd1;
            if (&inj_idx) inj_act <= 1'b0;
         end else begin
            inj_div <= inj_div + 1'd1;
            if (inj_div == 10'd686) begin
               inj_div <= 10'd0;
               case (inj_bitn)
                  4'd0:    inj_txd <= 1'b0;
                  4'd9:    inj_txd <= 1'b1;
                  default: inj_txd <= inj_byte[inj_bitn - 1'd1];
               endcase
               if (inj_bitn == 4'd9) begin
                  inj_bitn <= 4'd0;
                  inj_idx  <= inj_idx + 1'd1;
                  if (&inj_idx) inj_act <= 1'b0;
               end else inj_bitn <= inj_bitn + 1'd1;
            end
         end
      end else if (!(|inj_dly)) inj_txd <= 1'b1;
   end
end

mt32pi mt32pi
(
   .CLK_AUDIO(CLK_AUDIO),
   .CLK_VIDEO(CLK_VIDEO),
   .CE_PIXEL(CE_PIXEL),
   .VGA_VS(VGA_VS),
   .VGA_DE(VGA_DE),
   .USER_IN(USER_IN),
   .USER_OUT(USER_OUT),
   .reset(mt32_reset),
   .midi_tx((inj_act ? inj_txd : midi_tx) | mt32_mute),
   .midi_rx(mt32_midi_rx),
   .mt32_i2s_r(mt32_i2s_r),
   .mt32_i2s_l(mt32_i2s_l),
   .mt32_available(mt32_available),
   .mt32_mode_req(status[120]),
   .mt32_rom_req(status[122:121]),
   .mt32_sf_req({5'd0, status[125:123]}),
   .mt32_mode(mt32_mode),
   .mt32_rom(mt32_rom),
   .mt32_sf(mt32_sf),
   .mt32_newmode(mt32_newmode),
   .mt32_lcd_en(mt32_lcd_en),
   .mt32_lcd_pix(mt32_lcd_pix),
   .mt32_lcd_update(mt32_lcd_update)
);

//  LCD overlay: always on (Show Info = LCD-On), or for 2 s after each LCD update
//  (LCD-Auto).  Drawn before video_mixer, so like the X68000's it is meant for
//  the direct video path ("non-FB").
reg        mt32_lcd_on = 1'b0;
reg [25:0] mt32_lcd_to = 26'd0;
always @(posedge CLK_VIDEO) begin
   reg old_update;
   old_update <= mt32_lcd_update;
   if (|mt32_lcd_to) mt32_lcd_to <= mt32_lcd_to - 1'd1;
   if (mt32_info_sel == 2'd2)      mt32_lcd_on <= 1'b1;
   else if (mt32_info_sel != 2'd3) mt32_lcd_on <= 1'b0;
   else begin
      if (~|mt32_lcd_to) mt32_lcd_on <= 1'b0;
      if (old_update ^ mt32_lcd_update) begin
         mt32_lcd_on <= 1'b1;
         mt32_lcd_to <= 26'd42954544;            // 2 s of clk21m
      end
   end
end
wire mt32_lcd = mt32_lcd_on & mt32_lcd_en;
assign {R_mt, G_mt, B_mt} = mt32_lcd ? {{2{mt32_lcd_pix}}, R_ovl[7:2], {2{mt32_lcd_pix}}, G_ovl[7:2], {2{mt32_lcd_pix}}, B_ovl[7:2]}
                                     : {R_ovl, G_ovl, B_ovl};

wire [1:0] cpu_sel = status[119:118];        // 0 Auto, 1 Force Z80, 2 Force R800
reg  [1:0] cpu_applied = 2'd0;
reg        r800_set_stb = 1'b0;
always @(posedge clk21m) begin
   r800_set_stb <= 1'b0;
   if (reset) cpu_applied <= 2'd0;
   else if (~OSD_STATUS && cpu_sel != cpu_applied) begin
      cpu_applied <= cpu_sel;
      if (cpu_sel != 2'd0) r800_set_stb <= 1'b1;   // Auto never forces
   end
end

///////////////// Computer /////////////////
wire  [7:0] R, G, B, cpu_din, cpu_dout;
wire  [7:0] R_ovl, G_ovl, B_ovl;           // video after debug overlay
wire        dbg_pcm_valid, dbg_opl3_valid;
wire signed [15:0] dbg_pcm_level;
wire        dbg_new2;
wire [4:0]  dbg_keyon_count;
wire [4:0]  dbg_accum_cnt;
wire [9:0]  dbg_env_min;
wire        dbg_mem_nonzero;
wire        dbg_pcm_base_set;
wire [23:0] dbg_slot_keyon;
wire [23:0] dbg_slot_active;
wire [23:0] dbg_slot_envlive;
wire        dbg_wait_stuck;
wire        dbg_irq_stuck;
wire        dbg_cpu_nom1;
wire        dbg_intack_stop;
wire        dbg_ack_stopped;
wire        dbg_iff_stuck_off;
wire        dbg_int_refused;
wire [15:0] dbg_pc_snap;
wire [15:0] dbg_pc_vec;
wire [15:0] dbg_pc_now;
wire [15:0] dbg_trap_from, dbg_trap_prev, dbg_trap_sp, dbg_trap_b10, dbg_trap_b32, dbg_trap_cnt, dbg_trap_bus;
wire [15:0] dbg_spin, dbg_a8_pc, dbg_a8_vc, dbg_ppi_a8;
wire [15:0] dbg_wait_ratio, dbg_hit_ratio;   // from msx (.* auto-bind): P5 stall / latch-hit ratios
wire [15:0] dbg_a8r_vc, dbg_a8r_pc;
wire  [6:0] dbg_ppi_ctrl;   // from msx (.* auto-bind): jt8255 live ctrl word
wire        dbg_ppi_ms;     // from msx (.* auto-bind): a mode-set write was executed
wire        dbg_ppi_rv;     // from msx (.* auto-bind): ctrl reverted to 1b after a mode-set
wire [15:0] dbg_ab_vc, dbg_ab_pc;  // from msx (.* auto-bind): AB mode-set bus snoop
wire [15:0] dbg_jmp0;              // from msx (.* auto-bind): who jumped to 0000
// PPI reset-pulse counter.  jt8255 has an ASYNCHRONOUS reset while T80pa's is
// SYNCHRONOUS, so a `reset` pulse shorter than one clk21m resets the PPI and is
// invisible to the CPU -- port A reverts to an INPUT (ctrl=7'h1b) and every
// IN A,(A8) then reads porta_din = 00.  This counter is CLOCKED, so it can only
// see pulses at least a cycle wide; the ctrl word itself is the reliable witness.
// Held out of `reset` on purpose -- it must survive the event it is counting.
reg  [6:0] ppi_rstcnt = 7'd0;   // 7 bits: the white row gives its low bits away to ms/rv flags
reg        ppi_rst_d  = 1'b0;
always @(posedge clk21m) begin
   if (RESET) begin ppi_rstcnt <= 7'd0; ppi_rst_d <= 1'b0; end
   else begin
      ppi_rst_d <= reset;
      if (reset & ~ppi_rst_d & ~&ppi_rstcnt) ppi_rstcnt <= ppi_rstcnt + 7'd1;
   end
end
wire [15:0] dbg_ppi_ctl = {dbg_ppi_ms, dbg_ppi_rv, dbg_ppi_ctrl, ppi_rstcnt};
wire [15:0] dbg_im_i;
wire [15:0] dbg_watch_pc;
wire [15:0] dbg_watch_dc;
wire        dbg_int_ghost;

// Audio trims for the msx instance, which connects by `.*` -- these are wired by
// name, not in its port list.  4 steps each; entry 0 is exactly unity.
wire  [3:0] psg_vol  = status[100:97];
wire  [3:0] opll_vol = status[104:101];
wire  [3:0] scc_vol  = status[108:105];
wire  [1:0] scc_en   = ~status[61:60];   // menu is On,Off so 0 = enabled
// Per-channel SCC mute, 1 = audible.  Diagnostics only: without SCC_DIAG the
// CONF_STR rows are gone and this folds to a constant, costing nothing.
`ifdef SCC_DIAG
wire  [4:0] scc_ch_en = ~status[69:65];
`else
wire  [4:0] scc_ch_en = 5'b11111;
`endif
wire  [3:0] kbd_layout = {3'd0, status[117]};   // 0 = positional, else PC layout + 1 (1 = US)
wire        psg_mute = status[62];
wire        opll_mute= status[63];
wire [15:0] cpu_addr;
wire signed [15:0] audio_l, audio_r;
wire        hsync, vsync, blank_n, hblank, vblank, ce_pix;
wire        cpu_wr, cpu_rd, cpu_mreq, cpu_iorq, cpu_m1;
wire [26:0] ram_addr;
wire  [7:0] ram_din, ram_dout;
wire        ram_rnw, sdram_ce, bram_ce;
wire        sd_tx, sd_rx;
//  spi_divmmc's busy/idle flag.  It was left unconnected until 20260913 and
//  nothing throttled the CPU against it; see the pacer in rtl/msx.sv.
wire        sd_ready;
wire  [7:0] d_to_sd, d_from_sd;

dev_typ_t    cart_device[2];
dev_typ_t    msx_device;
//  menumask 10 ('A'): the machine pack is an FS-A1GT (declares the built-in MSX-MIDI).
//  menumask  9 ('9'): the MIDI is fixed by the machine -- GT, or MU-PACK chosen in a
//  classic (non-expanded) slot B, which is what msx_slots gives the MIDI to.
wire midi_pack_gt = |(msx_device & DEV_MIDI);
assign status_menumask[10] = midi_pack_gt;
assign status_menumask[9]  = midi_pack_gt | (status[31:29] == 3'd5 & ~status[72]);
wire   [3:0] msx_dev_ref_ram[8];
mapper_typ_t selected_mapper[2];
assign selected_mapper[0] = cart_conf[0].selected_mapper;
assign selected_mapper[1] = cart_conf[1].selected_mapper;
// Pause logic: flash DMA, OSD-open (if option enabled), or manual toggle (T[44])
reg pause_toggle = 1'b0;
reg status44_prev = 1'b0;
reg joypause_prev = 1'b0;
wire joy_pause = joy0[15] | joy1[15];   // "Pause" button of either pad
always @(posedge clk21m) begin
   status44_prev <= status[44];
   joypause_prev <= joy_pause;
   if ((~status44_prev & status[44]) | (~joypause_prev & joy_pause)) pause_toggle <= ~pause_toggle;
end
// flash_changelog (A: ASCII16X change-log engine) ch1 master + CPU pause
// reuses the dump_* mux wires (ch1 + VD0)
wire        dump_active, dump_save, nvbak_dma_save;
wire [26:0] dump_sdram_addr;
wire        dump_sdram_req, dump_sdram_rnw;
wire  [7:0] dump_sdram_din;
wire        flash16x_prog_we;
wire [22:0] flash16x_prog_addr;
wire  [7:0] flash16x_prog_data;
wire        log_clear;
wire [23:0] probe_r2, probe_r23, probe_r0, probe_r1, probe_r9, probe_r19;
wire [15:0] probe_frame;
wire turbor_pause;   // turbo R hardware pause: A7h bit 1 + the Pause key (rtl/peripheral/turbor)
wire msx_pause = nvbak_dma_active | dump_active | (status[43] & OSD_STATUS) | pause_toggle | upload_hold | turbor_pause;

wire [17:0] sram_addr;
wire  [7:0] sram_dout;
wire        sram_we;
//  nvram_backup bank 4 is the RTC settings memory, addressed at 18'h20000 (bit 17
//  is beyond the 64 kB SRAM BRAM).  Its 1 kB entry holds the 64 nibbles once and
//  copies after that; only the first 64 bytes of a load are written.
wire  [7:0] sram_bram_dout, rtc_nv_dout;
wire        rtc_mem_dirty;
wire  [5:0] rtc_nv_addr = sram_addr[5:0];
wire        rtc_nv_we   = sram_we & sram_addr[17] & (sram_addr[9:6] == 4'd0);
reg         sram_rtc_q;
always @(posedge clk21m) sram_rtc_q <= sram_addr[17];      // both ports answer one clock later
assign      sram_dout   = sram_rtc_q ? rtc_nv_dout : sram_bram_dout;

msx MSX
(
   .midi_tx(midi_tx),
   .midi_rx(midi_rx),
   // ce_10m7_p / ce_5m39_n are NOT pause-gated: their only consumers inside
   // msx.sv are the vdp18 core and ce_pix (video timing/pixel stream).  The
   // V9938 path was never gated (CLK21M direct), so on MSX2 machines the
   // display already free-runs during pause; ungating these aligns vdp18
   // machines with that, keeps the scaler fed (a paused CPU means VRAM is
   // static, so the picture is the same frozen image), and lets the pause
   // symbol overlay render/decay on MSX1 machines (A4 review HIGH-1).
   .ce_10m7_p(ce_10m7_p),
   .ce_3m58_p(ce_3m58_p & ~msx_pause),
   .ce_3m58_n(ce_3m58_n & ~msx_pause),
   // T80s' clock enable and the CPU-rate enable of the PSG bus strobe, the M1
   // wait pair and the FDC; NextZ80 is frozen by msx_pause through nz_bus.
   .ce_cpu   (ce_cpu    & ~msx_pause),
   .msx_pause(msx_pause),
   .r800_set_stb(r800_set_stb),
   .r800_set (cpu_sel == 2'd2),
   .r800_fast(status[70]),
   .r800_vdpw(status[38:36]),
   .use_nz   (use_nz),
   .cpu_paced_o(cpu_paced),
`ifdef MSX_V9968
   .clk_vdp(clk_vdp), .v99_reset_n(v99_reset_n),
   .v99_vram_address(v99_vram_address), .v99_vram_write(v99_vram_write), .v99_vram_valid(v99_vram_valid),
   .v99_vram_wdata(v99_vram_wdata), .v99_vram_wdata_mask(v99_vram_wdata_mask),
   .v99_vram_rdata(v99_vram_rdata), .v99_vram_rdata_en(v99_vram_rdata_en),
   .v99_late_cnt(v99_late_cnt), .v99_video(v99_video), .v99_scanline(v99_scanline), .v99_cmd_v9938(v99_cmd_v9938), .v99_geo_hmmv(v99_geo_hmmv), .clk_geo(clk_geo),
`endif
   .cpu_turbo(cpu_turbo),
   .cpu_speed_q(cpu_speed_q),
   .cpu_bus_idle(cpu_bus_idle),
   .cpu_rate_ok(cpu_speed_q == cpu_speed),   // cpuswap holds SETTLE until the CE rate matches the new owner
   .msx_turbo_req(msx_turbo_req),
   .turbor_en(turbor_en),
   .turbor_pause(turbor_pause),
   .sdram_rdtog(sdram_rdtog),
   .sdram_hit(sdram_hit),
   .sdram_busy(sdram_busy),
   .ce_5m39_n(ce_5m39_n),
   .ce_10hz  (ce_10hz   & ~msx_pause),
   .probe_freeze(msx_pause),
   .probe_r2(probe_r2), .probe_r23(probe_r23), .probe_r0(probe_r0), .probe_r1(probe_r1), .probe_r9(probe_r9), .probe_r19(probe_r19), .probe_frame(probe_frame),
   .HS(hsync),
   .DE(blank_n),
   .VS(vsync),
   .cas_motor(motor),
   .cas_audio_in(msxConfig.cas_audio_src == CAS_AUDIO_FILE  ? CAS_dout : tape_in),
   .rtc_time(rtc),
   .rtc_nv_addr(rtc_nv_addr),
   .rtc_nv_we(rtc_nv_we),
   .rtc_nv_din(sd_buff_dout),
   .rtc_nv_dout(rtc_nv_dout),
   .rtc_mem_dirty(rtc_mem_dirty),
   .dma_active(nvbak_dma_active),
   .sram_save(status[11]),
   .sram_load(status[39]),
   .ioctl_addr(ioctl_addr[26:0]),
   .img_mounted(img_mounted[5]),
   .img_size(img_size[31:0]),   // msx (FDC floppy) port is 32-bit; floppies are small
   .img_readonly(img_readonly),
   .sd_rd(sd_rd[5]),
   .sd_wr(sd_wr[5]),
   .sd_ack(sd_ack[5]),
   .sd_lba(sd_lba[5]),
   .sd_buff_addr(sd_buff_addr),
   .sd_buff_dout(sd_buff_dout),
   .sd_buff_din(sd_buff_din[5]),
   .sd_buff_wr(sd_buff_wr),
   .slot_layout(slot_layout),
   .lookup_RAM(lookup_RAM),
   .lookup_SRAM(lookup_SRAM),
   .bios_config(bios_config),
   .cart_device(cart_device),
   .msx_device(msx_device),
   .msx_dev_ref_ram(msx_dev_ref_ram),
   .selected_mapper(selected_mapper),
   .flash_addr(flash_addr),
   .flash_din(flash_din),
   .flash_req(flash_req),
   .flash_ready(flash_ready),
   .flash_done(flash_done),
   .d_to_sd(d_to_sd),
   .d_from_sd(d_from_sd),
   .sd_tx(sd_tx),
   .sd_rx(sd_rx),
   .sd_ready(sd_ready),
   .flash16x_active(flash16x_active),
   .flash16x_base(flash16x_base),
   .flash16x_size(flash16x_size),
   .flash16x_prog_we(flash16x_prog_we),
   .flash16x_prog_addr(flash16x_prog_addr),
   .flash16x_prog_data(flash16x_prog_data),
   // MoonSound PCM SDRAM
   .pcm_sdram_addr(pcm_sdram_addr),
   .pcm_sdram_req(pcm_sdram_req),
   .pcm_sdram_rnw(pcm_sdram_rnw),
   .pcm_sdram_din(pcm_sdram_din),
   .pcm_sdram_dout(pcm_sdram_dout),
   .pcm_sdram_dout16(pcm_sdram_dout16),
   .pcm_sdram_dout16b(pcm_sdram_dout16b),
   .pcm_sdram_ready(pcm_sdram_ready),
   .pcm_rom_base(pcm_rom_base),
   // MoonSound mute / debug
   .pcm_mute       (status[46]),
   .fm_mute        (status[47]),
   .pcm_vol        (status[112:109]),
   .fm_vol         (status[116:113]),
   .dbg_pcm_valid  (dbg_pcm_valid),
   .dbg_opl3_valid (dbg_opl3_valid),
   .dbg_pcm_level  (dbg_pcm_level),
   .dbg_new2       (dbg_new2),
   .dbg_keyon_count(dbg_keyon_count),
   .dbg_accum_cnt  (dbg_accum_cnt),
   .dbg_env_min    (dbg_env_min),
   // Off / Port A / Port B / Both is already a per-port bit pair, so the menu
   // value is the enable pair unchanged.
   .joymega_en(status[16:15]),
   .joymega_six(~status[55]),          // 0 (default) = 6-button pad
   .cheat_en_master(~status[51]),   // global "Cheats On/Off" (O[51], default On=0): gates ALL cheats (standard+FC7), non-destructive
   .*
);

//////////////////   SD   ///////////////////
wire sdclk;
wire sdmosi;
wire vsdmiso;
wire sdmiso = vsd_sel ? vsdmiso : SD_MISO;

reg vsd_sel = 0;
always @(posedge clk21m) if(img_mounted[4]) vsd_sel <= |img_size;

assign SD_CS   = vsd_sel;
assign SD_SCK  = sdclk  & ~vsd_sel;
assign SD_MOSI = sdmosi & ~vsd_sel;

reg sd_act;

always @(posedge clk21m) begin
    reg old_mosi, old_miso;
    integer timeout = 0;

    old_mosi <= sdmosi;
    old_miso <= sdmiso;

    sd_act <= 0;
    if(timeout < 1000000) begin
        timeout <= timeout + 1;
        sd_act <= 1;
    end

    if((old_mosi ^ sdmosi) || (old_miso ^ sdmiso)) timeout <= 0;
end

//////////////////   SPI   ///////////////////
spi_divmmc spi
(
   .clk_sys(clk21m),
   .tx(sd_tx),
   .rx(sd_rx),
   .din(d_to_sd),
   .dout(d_from_sd),
   .ready(sd_ready),

   .spi_ce(1'b1),
   .spi_clk(sdclk),
   .spi_di(sdmiso),
   .spi_do(sdmosi)
);

sd_card sd_card
(
    .*,
    .clk_sys(clk21m),
    .img_mounted(img_mounted[4]),
    .img_size(img_size),
    .sd_lba(sd_lba[4]),
    .sd_rd(sd_rd[4]),
    .sd_wr(sd_wr[4]),
    .sd_ack(sd_ack[4]),
    .sd_buff_addr(sd_buff_addr),
    .sd_buff_dout(sd_buff_dout),
    .sd_buff_din(sd_buff_din[4]),
    .sd_buff_wr(sd_buff_wr),
    
    .clk_spi(clk_sdram),
    .sdhc(1),
    .sck(sdclk),
    .ss(~vsd_sel),
    .mosi(sdmosi),
    .miso(vsdmiso)
);

/////////////////  VIDEO  /////////////////
logic [9:0] vcrop;
logic wide;
wire  vcrop_en, vga_de;
wire  [1:0] ar;

`ifdef MSX_V9968
assign CLK_VIDEO   = clk_vdp;     // the TMS9918 is re-timed into it in msx.sv
`else
assign CLK_VIDEO   = clk21m;
`endif
assign VGA_SL      = status[5:3] > 2 ? status[4:3] - 2'd2 : 2'd0;
assign vcrop_en    = status[40];
assign ar          = status[2:1];
//  the V9968's video is 31 kHz already: no scan doubler, no 240-line crop
wire scandoubler = (status[5:3] || forced_scandoubler) && !v99_video;

always @(posedge CLK_VIDEO) begin
	vcrop <= 0;
	wide <= 0;
	if (v99_video) ;
	else if(HDMI_WIDTH >= (HDMI_HEIGHT + HDMI_HEIGHT[11:1]) && !scandoubler) begin
		if(HDMI_HEIGHT == 480)  vcrop <= 240;
		if(HDMI_HEIGHT == 600)  begin vcrop <= 200; wide <= vcrop_en; end
		if(HDMI_HEIGHT == 720)  vcrop <= 240;
		if(HDMI_HEIGHT == 768)  vcrop <= 256; // NTSC mode has 250 visible lines only!
		if(HDMI_HEIGHT == 800)  begin vcrop <= 200; wide <= vcrop_en; end
		if(HDMI_HEIGHT == 1080) vcrop <= 10'd216;
		if(HDMI_HEIGHT == 1200) vcrop <= 240;
	end
	else if(HDMI_WIDTH >= 1440 && !scandoubler) begin
		// 1920x1440 and 2048x1536 are 4:3 resolutions and won't fit in the previous if statement ( width > height * 1.5 )
		if(HDMI_HEIGHT == 1440) vcrop <= 240;
		if(HDMI_HEIGHT == 1536) vcrop <= 256;
	end
end

video_freak video_freak
(
	.*,
	.VGA_DE_IN(vga_de),
   .VGA_VS(vsync),
	.ARX((!ar) ? (wide ? 12'd340 : 12'd400) : (ar - 1'd1)),
	.ARY((!ar) ? 12'd300 : 12'd0),
	.CROP_SIZE(vcrop_en ? vcrop : 10'd0),
	.CROP_OFF(0),
	.SCALE(status[6:5])
);

`ifdef MSX_V9968
localparam int OVL_V2X = 1;     // 31 kHz 800x480 video: the overlay counts every 2nd pixel/line
`else
localparam int OVL_V2X = 0;
`endif
debug_overlay #(.V2X(OVL_V2X)) u_overlay (
   .CLK_VIDEO      (CLK_VIDEO),
   .ce_pix         (ce_pix),
   .hblank         (hblank),
   .vblank         (vblank),
   .R_in           (R),
   .G_in           (G),
   .B_in           (B),
   .R_out          (R_ovl),
   .G_out          (G_ovl),
   .B_out          (B_ovl),
   .en             (status[48]),
   // pause symbol overlay (docs/pause_overlay_design.md §5) — independent of en/status[48]
   .pause_in       (msx_pause),
   // saves only -- the boot-time .sav auto-LOAD also raises the dma-active pair,
   // and a save icon flashing on every ROM load reads as a malfunction.
   .saving_in      (nvbak_dma_save | dump_save),
   .osd_in         (OSD_STATUS),
   .key_tgl_in     (ps2_key[10]),
   .mouse_tgl_in   (ps2_mouse[24]),
   .joy0_in        (joy0[5:0]),
   .joy1_in        (joy1[5:0]),
   .probe_r2       (probe_r2),
   .probe_r23      (probe_r23),
   .probe_r0       (probe_r0),
   .probe_r1       (probe_r1),
   .probe_r9       (probe_r9),
   .probe_r19      (probe_r19),
   .probe_frame    (probe_frame),
   .dbg_pcm_valid  (dbg_pcm_valid),
   .dbg_opl3_valid (dbg_opl3_valid),
   .dbg_mem_nonzero(dbg_mem_nonzero),
   .dbg_interp_nonzero(dbg_pcm_base_set),
   .dbg_pcm_level  (dbg_pcm_level),
   .dbg_new2       (dbg_new2),
   .dbg_keyon_count(dbg_keyon_count),
   .dbg_accum_cnt  (dbg_accum_cnt),
   .dbg_env_min    (dbg_env_min),
   .dbg_slot_keyon (dbg_slot_keyon),
   .dbg_slot_active(dbg_slot_active),
   .dbg_slot_envlive(dbg_slot_envlive),
   .dbg_wait_stuck (dbg_wait_stuck),
   .dbg_irq_stuck  (dbg_irq_stuck),
   .dbg_cpu_nom1   (dbg_cpu_nom1),
   .dbg_intack_stop(dbg_intack_stop),
   .dbg_ack_stopped(dbg_ack_stopped),
   .dbg_iff_stuck_off(dbg_iff_stuck_off),
   .dbg_int_refused(dbg_int_refused),
   .dbg_pc_snap(dbg_pc_snap),
   .dbg_pc_vec(dbg_pc_vec),
   .dbg_pc_now(dbg_pc_now),
   .dbg_trap_from(dbg_trap_from),
   .dbg_trap_prev(dbg_trap_prev),
   .dbg_trap_sp(dbg_trap_sp),
   .dbg_trap_b10(dbg_trap_b10),
   .dbg_trap_b32(dbg_trap_b32),
   .dbg_trap_cnt(dbg_trap_cnt),
   .dbg_trap_bus(dbg_trap_bus),
   .dbg_spin(dbg_spin),
   .dbg_wait_ratio(dbg_wait_ratio),
   .dbg_hit_ratio(dbg_hit_ratio),
   .dbg_a8_pc(dbg_a8_pc),
   .dbg_a8_vc(dbg_a8_vc),
   .dbg_ppi_a8(dbg_ppi_a8),
   .dbg_a8r_vc(dbg_a8r_vc),
   .dbg_a8r_pc(dbg_a8r_pc),
   .dbg_ppi_ctl(dbg_ppi_ctl),
   .dbg_ab_vc(dbg_ab_vc),
   .dbg_ab_pc(dbg_ab_pc),
   .dbg_jmp0(dbg_jmp0),
   .dbg_im_i(dbg_im_i),
   .dbg_watch_pc(dbg_watch_pc),
   .dbg_watch_dc(dbg_watch_dc),
   .dbg_int_ghost(dbg_int_ghost)
);

video_mixer #(.GAMMA(0)) video_mixer
(
   .CLK_VIDEO(CLK_VIDEO),
   .hq2x(~status[5] & (status[4] ^ status[3])),
   .scandoubler(scandoubler),
   .gamma_bus(gamma_bus),
   .ce_pix(ce_pix),
   .R(R_mt),
   .G(G_mt),
   .B(B_mt),
   .HSync(hsync),
   .VSync(vsync),
   
   .HBlank(hblank),
   .VBlank(vblank),

   .HDMI_FREEZE(),
   .freeze_sync(),

   .CE_PIXEL(CE_PIXEL),
   .VGA_R(VGA_R),
   .VGA_G(VGA_G),
   .VGA_B(VGA_B),
   .VGA_VS(VGA_VS),
   .VGA_HS(VGA_HS),
   .VGA_DE(vga_de)
);

/////////////////  Tape In   /////////////////
wire tape_adc, tape_adc_act, tape_in;

assign tape_in = tape_adc_act & tape_adc;

ltc2308_tape #(.ADC_RATE(120000), .CLK_RATE(21477272)) tape
(
   .clk(clk21m),
   .ADC_BUS(ADC_BUS),
   .dout(tape_adc),
   .active(tape_adc_act)
);

/////////////////  LOAD PACK   /////////////////

wire upload_ram_ce, upload_sdram_rq, upload_bram_rq, upload_ram_ready, reset_rq;
wire nvbak_dma_active;
wire nvbak_guard;

wire  [7:0] upload_ram_din, config_msx;
wire [26:0] upload_ram_addr;
wire  [7:0] kbd_din;
wire [10:0] kbd_addr;
wire        kbd_request, kbd_we, kbd_chars, kbd_chars_valid;
wire        load_sram;
wire  [1:0] rom_loaded;
wire  [1:0] rom_big;
memory_upload memory_upload(
    .clk(clk21m),
    .reset_rq(reset_rq),
    // ch1 gives an upload priority over the save DMA (see the ch1_din mux below),
    // so starting one mid-save would starve the engine that is writing the .sav.
    // The file is already staged in DDR3 at this point; deferring costs nothing.
    .hold_load(hold_load),
    .ioctl_download(ioctl_download),
    .ioctl_index(ioctl_index),
    .ioctl_addr(ioctl_addr),
    .rom_eject(status[10]),
    .reload(reload),
    .ddr3_addr(ddr3_addr_download),
    .ddr3_rd(ddr3_rd_download),
    .ddr3_wr(),
    .ddr3_dout(ddr3_dout),
    .ddr3_ready(ddr3_ready),
    .ddr3_request(ddr3_request_download),
    .ram_addr(upload_ram_addr),
    .ram_din(upload_ram_din),
    .ram_dout(),
    .ram_ce(upload_ram_ce),
    .sdram_ready(upload_ram_ready),
    .sdram_rq(upload_sdram_rq),
    .bram_rq(upload_bram_rq),
    .kbd_request(kbd_request),
    .kbd_addr(kbd_addr),
    .kbd_din(kbd_din),
    .kbd_we(kbd_we),
    .kbd_chars(kbd_chars),
    .kbd_chars_valid(kbd_chars_valid),
    .sdram_size(sdram_size),
    .slot_layout(slot_layout),
    .lookup_RAM(lookup_RAM),
    .lookup_SRAM(lookup_SRAM),
    .bios_config(bios_config),
    .cart_conf(cart_conf),
    .rom_loaded(rom_loaded),
    .rom_big(rom_big),
    .cart_device(cart_device),
    .msx_device(msx_device),
    .msx_dev_ref_ram(msx_dev_ref_ram),
    .load_sram(load_sram),
    .pcm_rom_base(pcm_rom_base)
);

wire [27:0] ddr3_addr, ddr3_addr_download, ddr3_addr_cas;
wire  [7:0] ddr3_dout, ddr3_din_download;
wire        ddr3_rd, ddr3_rd_download, ddr3_rd_cas, ddr3_wr_download, ddr3_ready, ddr3_request_download;

assign ddr3_addr = ddr3_request_download ? ddr3_addr_download : ddr3_addr_cas ;
assign ddr3_rd   = ddr3_request_download ? ddr3_rd_download   : ddr3_rd_cas   ;
assign DDRAM_CLK = clk21m;

ddram buffer
(
   .DDRAM_CLK(clk21m),
   .addr(ddr3_addr),
   .dout(ddr3_dout),
   .din(),
   .we(),
   .rd(ddr3_rd),
   .ready(ddr3_ready),
   .reset(reset),
   .*
);

assign ram_dout = sdram_ce ? sdram_dout :
                  bram_ce  ? bram_dout  :
                             8'hFF;

wire         sdram_busy;
wire         sdram_ready, sdram_rdtog, sdram_hit, sdram_rnw, dw_sdram_we, dw_sdram_ready, flash_ready, flash_req, flash_done;
wire  [26:0] sdram_addr;
wire  [24:0] dw_sdram_addr;
wire  [26:0] flash_addr;
wire   [7:0] sdram_dout, bram_dout, dw_sdram_din, flash_din;

// SDRAM ch1: mux between ROM upload and nvram_backup SDRAM DMA
wire  [7:0] nvbak_sdram_dout;
wire [26:0] nvbak_sdram_addr;
wire        nvbak_sdram_req, nvbak_sdram_rnw;
wire  [7:0] nvbak_sdram_din;
wire        upload_active = upload_ram_ce & upload_sdram_rq;

//  The CPU's SDRAM ch2 request is the raw decode for both cores: T80s leads MREQ
//  with its address, and nz_bus gives NextZ80 a full clk21m of address lead.
wire ch2_req_cpu = sdram_ce;
`ifdef MSX_V9968
v9968_link #(.RELEASE_PH(4)) v99_link (       // RELEASE_PH 4: sim/v9968_vram (4 and 5 are the same clk_vdp edge)
   .clk_sdram(clk_sdram), .clk_vdp(clk_vdp), .clk_geo(clk_geo), .rst(reset), .sdram_run(v99_tdm_run),
   .tdm_ph(v99_tdm_ph), .v_go(v99_go), .vdp_reset_n(v99_reset_n),
   .vram_address(v99_vram_address), .vram_write(v99_vram_write), .vram_valid(v99_vram_valid),
   .vram_wdata(v99_vram_wdata), .vram_wdata_mask(v99_vram_wdata_mask),
   .vram_rdata(v99_vram_rdata), .vram_rdata_en(v99_vram_rdata_en),
   .v_req(v99_req), .v_we(v99_we), .v_addr(v99_addr), .v_wdata(v99_wdata), .v_be(v99_be),
   .v_grant(v99_grant), .v_rdata(v99_rdata), .v_rvalid(v99_rvalid),
   .mon_drop(v99_mon_drop), .mon_mis(v99_mon_mis));
`endif
// log_clear: pulse on new ROM staging start -> reset change-log journal per game
reg         upload_active_q;
always @(posedge clk21m) upload_active_q <= upload_active;
assign      log_clear = upload_active & ~upload_active_q;

// MoonSound PCM SDRAM ch4 wires
wire [26:0] pcm_sdram_addr;
wire        pcm_sdram_req;
wire        pcm_sdram_rnw;
wire  [7:0] pcm_sdram_din;
wire  [7:0] pcm_sdram_dout;
wire [15:0] pcm_sdram_dout16;
wire [15:0] pcm_sdram_dout16b;   // the read's other word in its aligned pair (BL2 word1)
wire        pcm_sdram_ready;

// PCM ROM base address in SDRAM — driven by memory_upload when loading yrw801.rom
wire [26:0] pcm_rom_base;

//  sdram128 study: the fixed-slot controller (rtl/peripheral/sdram_tdm.sv,
//  docs/sdram_tdm_design.md).  No V9968 yet: the VRAM port is idle (v_en = 0),
//  which also leaves its bank to general data.  The instance keeps the name
//  `sdram`; MSX1.sdc's ch2 exceptions name sdram_tdm:sdram.
sdram_tdm sdram
(
   .init(~locked_sdram),
   .clk(clk_sdram),
   .mode128(sdram_size == 2'd3), .mode64(sdram_size == 2'd2),
`ifdef MSX_V9968
   .v_en(1'b1), .v_go(v99_go), .tdm_ph(v99_tdm_ph), .tdm_run(v99_tdm_run), .cpu_paced(cpu_paced),
   .v_req(v99_req), .v_we(v99_we), .v_addr(v99_addr), .v_wdata(v99_wdata), .v_be(v99_be),
   .v_grant(v99_grant), .v_rdata(v99_rdata), .v_rvalid(v99_rvalid),
`else
   .v_en(1'b0), .v_go(1'b1), .tdm_ph(), .tdm_run(), .cpu_paced(cpu_paced), .v_req(1'b0), .v_we(1'b0), .v_addr(20'd0), .v_wdata(32'd0), .v_be(4'd0),
   .v_grant(), .v_rdata(), .v_rvalid(),
`endif

   .ch1_dout(nvbak_sdram_dout),
   .ch1_din (upload_active ? upload_ram_din  : dump_active ? dump_sdram_din  : nvbak_sdram_din),
   .ch1_addr(upload_active ? upload_ram_addr : dump_active ? dump_sdram_addr : nvbak_sdram_addr),
   .ch1_req (upload_active ? upload_active   : dump_active ? dump_sdram_req  : nvbak_sdram_req),
   .ch1_rnw (upload_active ? 1'b0            : dump_active ? dump_sdram_rnw  : nvbak_sdram_rnw),
   .ch1_ready(upload_ram_ready),

   .ch2_dout(sdram_dout),
   .ch2_din(ram_din),
   .ch2_addr(ram_addr),
   .ch2_req(ch2_req_cpu),
   .ch2_rnw(ram_rnw),
   .ch2_ready(sdram_ready),
   .ch2_rdtog(sdram_rdtog),
   .ch2_hit(sdram_hit), .ch2_busy(sdram_busy),

   .ch3_addr(flash_addr),
   .ch3_dout(),
   .ch3_din(flash_din),
   .ch3_req(flash_req),
   .ch3_rnw(0),
   .ch3_ready(flash_ready),
   .ch3_done(flash_done),

   // ch4: MoonSound PCM reads/writes
   .ch4_addr(pcm_sdram_addr),
   .ch4_dout(pcm_sdram_dout),
   .ch4_dout16(pcm_sdram_dout16),
   .ch4_dout16b(pcm_sdram_dout16b),
   .ch4_din(pcm_sdram_din),
   .ch4_req(pcm_sdram_req),
   .ch4_rnw(pcm_sdram_rnw),
   .ch4_ready(pcm_sdram_ready),
   .*
);

// systemRAM addr_width 16: reclaims ~192 M10K. Verified safe (HW autoload OK) —
// machine-ROM PACK and MSX main RAM route to SDRAM (msx_slots sdram_ce when
// sdram_size!=0); BRAM serves only SRAM (sram_cs, <=64KB). The earlier autoload
// regression was the F1/store_name conf bug (fixed: FC1), NOT this width.
dpram #(.addr_width(16)) systemRAM
(
   .clock(clk21m),
   .address_a(18'(upload_bram_rq ? upload_ram_addr : ram_addr)          ),
   .wren_a( upload_bram_rq ? upload_ram_ce         : bram_ce & ~ram_rnw ),
   .data_a( upload_bram_rq ? upload_ram_din        : ram_din            ),
   .q_a(bram_dout),
   .address_b(sram_addr),
   .wren_b(sram_we & ~sram_addr[17]),
   .data_b(sd_buff_dout),
   .q_b(sram_bram_dout)
);

///////////////// NVRAM BACKUP ////////////////
wire  [1:0] flash16x_active;
// Which cart the flash persistence engines serve.  The firmware mounts exactly one
// companion <rom>.sav, always on drive 0 (user_io.cpp: `if (opensave)
// user_io_file_mount(buf, 0, 1)`), so only one flash cart can ever be persisted --
// there is no second VD to give slot B.  Pick slot B only when it is the sole flash
// cart; with a flash cart in both slots slot A keeps the engine exactly as before,
// because we cannot tell which of the two the single mounted .sav belongs to.
wire        flash16x_sel = flash16x_active[1] & ~flash16x_active[0];
wire [26:0] flash16x_base[2];
wire [15:0] flash16x_size[2];


// EXPERIMENT: VD0 (auto-mounted <rom>.sav) is muxed between nvram_backup and the
// flash_dump_test module. nvram drives nv_sd_*; dump drives dump_sd_*; dump wins
// while dump_active.  VD1 (the SRAM file, SC1) passes through nvram unchanged.
// VD2/VD3 are unused since 2026-10-04: every SRAM but slot A's ROM .sav lives in
// the one SRAM file on VD1 (docs/sram_images.md).
wire [31:0] nv_sd_lba[0:1];
wire  [1:0] nv_sd_rd, nv_sd_wr;
wire  [7:0] nv_sd_buff_din[0:1];
wire [31:0] dump_sd_lba;
wire        dump_sd_wr, dump_sd_rd;
wire  [7:0] dump_sd_buff_din;

assign sd_lba[0]      = dump_active ? dump_sd_lba      : nv_sd_lba[0];
assign sd_lba[1]      = nv_sd_lba[1];
assign sd_lba[2]      = 32'd0;
assign sd_lba[3]      = 32'd0;
assign sd_rd[3:1]     = {2'b00, nv_sd_rd[1]};
assign sd_rd[0]       = dump_active ? dump_sd_rd       : nv_sd_rd[0];
assign sd_wr[3:1]     = {2'b00, nv_sd_wr[1]};
assign sd_wr[0]       = dump_active ? dump_sd_wr       : nv_sd_wr[0];
assign sd_buff_din[0] = dump_active ? dump_sd_buff_din : nv_sd_buff_din[0];
assign sd_buff_din[1] = nv_sd_buff_din[1];
assign sd_buff_din[2] = 8'h00;
assign sd_buff_din[3] = 8'h00;

nvram_backup nvram_backup
(
   .clk(clk21m),
   .reset(reset),
   .lookup_SRAM(lookup_SRAM),
   .load_req(status[39] | load_sram),
   .save_req(status[11]),
   .upload_busy(reset_rq),
   //  Autosave on write.  `flush`: a file download (a ROM / pack about to replace
   //  the layout) or a reset button -- save what is dirty now, and save_guard
   //  holds the load or the reset until it is written (nvram_backup `guard`).
   .autosave_en(status[52]),
   .cpu_wr(bram_ce & ~ram_rnw & ~upload_bram_rq),
   .cpu_wr_addr(ram_addr[17:0]),
   .rtc_dirty(rtc_mem_dirty),
   .flush(ioctl_download | status[0] | status[10]),
   .img_mounted(img_mounted[1:0]),
   .img_readonly(img_readonly),
   .img_size(img_size),
   .sd_lba(nv_sd_lba),
   .sd_rd(nv_sd_rd),
   .sd_wr(nv_sd_wr),
   .sd_ack(sd_ack[1:0]),
   .sd_buff_addr(sd_buff_addr),
   .sd_buff_dout(sd_buff_dout),
   .sd_buff_din(nv_sd_buff_din),
   .ram_addr(sram_addr),
   .ram_dout(sram_dout),
   .ram_we(sram_we),
   .flash16x_active(flash16x_active[flash16x_sel]),
   .flash16x_base(flash16x_base[flash16x_sel]),
   .flash16x_size(flash16x_size[flash16x_sel]),
   .sdram_req (nvbak_sdram_req),
   .sdram_rnw (nvbak_sdram_rnw),
   .sdram_addr(nvbak_sdram_addr),
   .sdram_din (nvbak_sdram_din),
   .sdram_dout(nvbak_sdram_dout),
   .sdram_ready(upload_ram_ready),
   .dma_active(nvbak_dma_active),
   .dma_save(nvbak_dma_save),
   .guard(nvbak_guard)
);

// ---- ASCII16X DIRTY-BLOCK engine (64KB dirty bitmap -> dump dirty blocks -> VD0 .sav) ----
// SAVE=status[11], LOAD=status[39]|load_sram. Gated on flash16x_active. Reuses the
// dump_* ch1/VD0 mux wires (cl_active==dump_active). Captures prog_we at 64KB
// granularity (0 M10K bitmap); SAVE reads real data from SDRAM -> no overflow.
flash_dirtysave flash_dirtysave
(
   .clk(clk21m),
   .reset(reset),
   .flash16x_active(flash16x_active[flash16x_sel]),
   .flash16x_base(flash16x_base[flash16x_sel]),
   .flash16x_size(flash16x_size[flash16x_sel]),
   .prog_we(flash16x_prog_we),
   .prog_addr(flash16x_prog_addr),
   .save_req(status[11]),
   .save_req_auto(autosave),
   .load_req(status[39] | load_sram),
   .upload_active(upload_active),
   .log_clear(log_clear),
   .img_mounted(img_mounted[0]),
   .img_readonly(img_readonly),
   .img_size(img_size),
   .sdram_addr(dump_sdram_addr),
   .sdram_req(dump_sdram_req),
   .sdram_rnw(dump_sdram_rnw),
   .sdram_din(dump_sdram_din),
   .sdram_dout(nvbak_sdram_dout),
   .cl_active(dump_active),
   .cl_save(dump_save),
   .sd_lba(dump_sd_lba),
   .sd_rd(dump_sd_rd),
   .sd_wr(dump_sd_wr),
   .sd_ack(sd_ack[0]),
   .sd_buff_addr(sd_buff_addr),
   .sd_buff_din(dump_sd_buff_din),
   .sd_buff_dout(sd_buff_dout),
   .sd_buff_wr(sd_buff_wr)
);

///////////////// CAS EMULATE /////////////////
wire ioctl_isCAS, buff_mem_ready, motor, CAS_dout, play, rewind;
logic cas_load = 0;
always @(posedge clk21m) begin
   logic ioctl_download_last; 
   if (~ioctl_isCAS & ioctl_download_last )  begin
      cas_load <= 1'b1;
   end
   ioctl_download_last <= ioctl_isCAS;         
end

assign play         = ~motor & cas_load;
assign ioctl_isCAS  = ioctl_download & (ioctl_index[5:0] == 6'd5);
assign rewind       = status[9] | ioctl_isCAS | reset;

tape cass 
(
   .clk(clk21m),
   .ce_5m3(ce_5m39_p),
   .cas_out(CAS_dout),
   .ram_a(ddr3_addr_cas),
   .ram_di(ddr3_dout),
   .ram_rd(ddr3_rd_cas),
   .buff_mem_ready(ddr3_ready),
   .play(play),
   .rewind(rewind)
);

endmodule
