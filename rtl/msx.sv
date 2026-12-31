module msx
(
   input                    reset,
   // Held for the whole memory_upload transfer even when the machine itself is not
   // reset (the "Reset on ROM change = No" path).  MoonSound runs on clk_sdram and
   // is not covered by msx_pause, so without this it keeps hammering SDRAM ch4
   // while megabytes stream into ch1.
   input                    reset_ms,
   //Clock
   input                    clk21m,
   input                    ce_10m7_p,
   input                    ce_3m58_p,
   input                    ce_3m58_n,
   input                    ce_cpu,            // turbo rate enable: PSG bus strobe, M1 wait pair, FDC
   input                    msx_pause,         // machine pause: freezes NextZ80 (T80s stops through ce_cpu)
   input                    r800_fast,         // OSD R800 ladder: 0 = 7.16 MHz (clk21m/3), 1 = unpaced
   input              [2:0] r800_vdpw,         // OSD: VDP access spacing while NextZ80 owns the bus
   input                    r800_set_stb,      // OSD "CPU (turbo R)" changed: select through the S1990
   input                    r800_set,
   output                   use_nz,            // NextZ80 owns the bus (-> MSX1.sv: ce_cpu at full rate)
   output                   cpu_paced_o,       // -> sdram_tdm: 0 = stock T80s (fixed deadline), 1 = handshaked
   input                    cpu_turbo,           // 1 while ce_cpu_* runs faster than ce_3m58_*
   input                    sdram_rdtog,         // flips once per completed SDRAM ch2 READ (P3 closed loop)
   input                    sdram_hit,           // level: this ch2 READ was answered from sdram.sv's word latch
   input                    sdram_busy,          // sdram_tdm: ch2 queue full behind this access -- hold a paced SDRAM write
   input              [2:0] cpu_speed_q,         // LATCHED speed, selects the guard limit
   input                    cpu_rate_ok,         // clock.sv has latched the rate the current bus owner wants (cpuswap SETTLE)
   output                   cpu_bus_idle,        // -> clock.sv: safe point to change speed
   output                   msx_turbo_req,       // Panasonic 40H/41H: software asked for 5.37MHz
   input                    turbor_en,           // OSD: turbo R features (rtl/peripheral/turbor)
   output                   turbor_pause,        // -> MSX1.sv msx_pause: turbo R hardware pause
   input                    ce_5m39_n,
   input                    ce_10hz,
   input                    probe_freeze,        // diagnostic: freeze vdp_regprobe ring (msx_pause)
   output            [23:0] probe_r2,
   output            [23:0] probe_r23,
   output            [23:0] probe_r0,
   output            [23:0] probe_r1,
   output            [23:0] probe_r9,
   output            [23:0] probe_r19,
   output            [15:0] probe_frame,
   input                    clk_sdram,
   input                    dma_active,
`ifdef MSX_V9968
   //  The V9968 build (plan S5): the VDP of MSX2 machines is the V9968 on clk_vdp
   //  (85.909 MHz = 4 x clk21m, same PLL).  Its VRAM is sdram_tdm's V port through
   //  v9968_link in MSX1.sv, whose aligned reset comes back here.  The video outputs
   //  below are then in clk_vdp (CLK_VIDEO = clk_vdp), the TMS9918 re-timed into it.
   input                    clk_vdp,
   input                    v99_reset_n,
   output            [21:2] v99_vram_address,
   output                   v99_vram_write,
   output                   v99_vram_valid,
   output            [31:0] v99_vram_wdata,
   output             [3:0] v99_vram_wdata_mask,
   input             [31:0] v99_vram_rdata,
   input                    v99_vram_rdata_en,
   output            [15:0] v99_late_cnt,      // stock-CPU VDP reads not answered within the cycle
   output                   v99_video,         // 1: the video below is the V9968's (31 kHz, 800x480)
   input              [1:0] v99_scanline,      // V9968 scanlines: 0 off, 1/2/3 = 25/50/75% (OSD, quasi-static)
   input                    v99_cmd_v9938,     // V9968 HS=0 command waits: 0 upstream, 1 V9938 (OSD, quasi-static)
   input                    v99_geo_hmmv,      // Geo3D flat rows as HMMV in SCREEN 8 (OSD, quasi-static)
   input                    clk_geo,           // 42.954 MHz = clk_vdp / 2, same PLL, phase 0 (Geo3D engine)
`endif
   //Video
   output             [7:0] R,
   output             [7:0] G,
   output             [7:0] B,
   output                   DE,
   output                   HS,
   output                   VS,
   output                   hblank,
   output                   vblank,
   output                   ce_pix,
   //I/O
   output signed     [15:0] audio_l,
   output signed     [15:0] audio_r,
   input  [           10:0] ps2_key,
   input             [15:0] joy0,
   input             [15:0] joy1,
   input              [1:0] joymega_en,   // [0] port A, [1] port B
   input                    joymega_six,  // 1: 6-button pad, 0: 3-button (both ports)
   //Cassete
   output                   cas_motor,
   input                    cas_audio_in,
   //MSX config
   input             [64:0] rtc_time,
   //  RTC settings memory, second port, for the SRAM file (nvram_backup bank 4)
   input              [5:0] rtc_nv_addr,
   input                    rtc_nv_we,
   input              [7:0] rtc_nv_din,
   output             [7:0] rtc_nv_dout,
   output                   rtc_mem_dirty,
   input MSX::bios_config_t bios_config,
   input MSX::user_config_t msxConfig,
   input  dev_typ_t         cart_device[2],
   input  dev_typ_t         msx_device,
   input              [3:0] msx_dev_ref_ram[8],
   input  mapper_typ_t      selected_mapper[2],
   input                    sram_save,
   input                    sram_load,
   //IOCTL
   input                    ioctl_download,
   input             [15:0] ioctl_index,
   input             [26:0] ioctl_addr,
   input                    ioctl_wr,
   input             [7:0]  ioctl_dout,
   input                    cheat_en_master,   // OSD: cheats Off/On (status[51])
   //SDRAM/BRAM
   output            [26:0] ram_addr,
   output             [7:0] ram_din,
   output                   ram_rnw,
   output                   sdram_ce,
   output                   bram_ce,
   input              [7:0] ram_dout,
   input              [1:0] sdram_size,
   input MSX::block_t       slot_layout[64],
   input MSX::lookup_RAM_t  lookup_RAM[16],
   input MSX::lookup_SRAM_t lookup_SRAM[4],
   //KBD
   input                    kbd_request,
   input             [10:0] kbd_addr,
   input              [7:0] kbd_din,
   input                    kbd_we,
   input                    kbd_chars,
   input                    kbd_chars_valid,
   input              [3:0] kbd_layout,       // OSD: 0 positional, else PC layout + 1
   output            [26:0] flash_addr,
   output             [7:0] flash_din,
   output                   flash_req,
   input                    flash_ready,
   input                    flash_done,
   //SD FDC
   input                    img_mounted,
   input             [31:0] img_size,
   input                    img_readonly,
   output            [31:0] sd_lba,
   output                   sd_rd,
   output                   sd_wr,
   input                    sd_ack,
   input             [13:0] sd_buff_addr,
   input              [7:0] sd_buff_dout,
   output             [7:0] sd_buff_din,
   input                    sd_buff_wr,
   output             [7:0] d_to_sd,
   input              [7:0] d_from_sd,
   output                   sd_tx,
   output                   sd_rx,
   input                    sd_ready,     // spi_divmmc idle flag: 0 = byte in flight
   // ASCII16X flash info
   output              [1:0] flash16x_active,
   output             [26:0] flash16x_base[2],
   output             [15:0] flash16x_size[2],
   output                    flash16x_prog_we,
   output             [22:0] flash16x_prog_addr,
   output              [7:0] flash16x_prog_data,
   // MoonSound PCM SDRAM interface (ch4)
   output             [26:0] pcm_sdram_addr,
   output                    pcm_sdram_req,
   output                    pcm_sdram_rnw,
   output              [7:0] pcm_sdram_din,
   input               [7:0] pcm_sdram_dout,
   input              [15:0] pcm_sdram_dout16,
   input              [15:0] pcm_sdram_dout16b,   // the pair's other word (ch4 BL2 word1), valid with dout16
   input                     pcm_sdram_ready,
   // PCM ROM base address in SDRAM (set by memory_upload)
   input              [26:0] pcm_rom_base,

   // MoonSound audio mute (debug)
   input                     pcm_mute,
   input                     fm_mute,
   input               [3:0] pcm_vol,
   input               [3:0] fm_vol,

   // MoonSound debug outputs (clk_sdram domain)
   output wire               dbg_pcm_valid,
   output wire               dbg_opl3_valid,
   output wire signed [15:0] dbg_pcm_level,
   output wire               dbg_new2,
   output wire [4:0]         dbg_keyon_count,
   output wire [4:0]         dbg_accum_cnt,
   output wire [9:0]         dbg_env_min,
   output wire               dbg_mem_nonzero,
   output wire               dbg_pcm_base_set,  // 1 if pcm_rom_base != default
   output wire        [23:0] dbg_slot_keyon,
   output wire        [23:0] dbg_slot_active,
   output wire        [23:0] dbg_slot_envlive,
   // vgmplay OPL-timer freeze detectors (sticky latches, clk21m)
   output logic              dbg_wait_stuck,
   output logic              dbg_irq_stuck,
   output logic              dbg_cpu_nom1,
   output logic              dbg_intack_stop,  // CPU not taking the asserted OPL IRQ
   output wire               dbg_ack_stopped,  // reg4 ack writes stopped (clk_sdram, from ymf278b_top)
   output logic              dbg_iff_stuck_off, // irq asserted while IFF1==0 (EI unreached)
   output logic              dbg_int_refused,   // irq asserted, IFF1==1, yet no INTA (T80 acceptance)
   output logic       [15:0] dbg_pc_snap,       // PC at the last IFF1-fall before green latched
   output logic       [15:0] dbg_pc_vec,        // PC of handler entry after the last INTA
   output logic       [15:0] dbg_pc_now,        // live PC (dark-freeze spin locator)
   // ── PC-trap forensics (DEBUG): where execution died ─────────────
   output logic       [15:0] dbg_trap_from,     // last opcode fetch before landing at 0000
   output logic       [15:0] dbg_trap_prev,     // the one before that
   output logic       [15:0] dbg_trap_sp,       // SP at the moment of the trap
   output logic       [15:0] dbg_trap_b10,      // Konami bank {b1,b0} snapshot at the trap
   output logic       [15:0] dbg_trap_b32,      // Konami bank {b3,b2} snapshot at the trap
   output logic       [15:0] dbg_trap_cnt,      // {escapes, bus strobes at freeze}
   output logic       [15:0] dbg_trap_bus,      // CPU address bus frozen at the trap
   output logic       [15:0] dbg_spin,          // consecutive opcode fetches AT 0038 = RST 38 spin
   //  MSX-MIDI (FS-A1GT built-in): the serial pair leaves the machine for
   //  MSX1.sv, which offers it on the HPS UART and on the USER port at once.
   output                    midi_tx,
   input                     midi_rx,
   output logic       [15:0] dbg_wait_ratio,    // P5: CPU T-states with WAIT_n low, per 65536 T-states
   output logic       [15:0] dbg_hit_ratio,     // P5: SDRAM reads answered by the read cache, per 65536 reads
   output logic       [15:0] dbg_a8_pc,         // PC of the last OUT (A8) -- who moved page 0
   output logic       [15:0] dbg_a8_vc,         // {value written to A8, write count}
   output logic       [15:0] dbg_ppi_a8,        // {PPI port A at the trap, PPI port A live}
   output logic       [15:0] dbg_a8r_vc,        // {last value read from port A8, #reads that returned 00}
   output logic       [15:0] dbg_a8r_pc,        // RAMPAGE ORIGIN: bus fetch addr right before the first fetch from unexecuted RAM
   output wire         [6:0] dbg_ppi_ctrl,      // jt8255 live ctrl word; bit4 = ISINA (1 = port A is an INPUT)
   output logic              dbg_ppi_ms,        // sticky: a PPI MODE-SET (AB write, bit7=1) was executed
   output logic              dbg_ppi_rv,        // sticky: ctrl was seen back at its RESET value (7'h1b) AFTER a mode-set
   output logic       [15:0] dbg_ab_vc,         // {last AB mode-set value written, mode-set count}
   output logic       [15:0] dbg_ab_pc,         // PC of that mode-set write
   output logic       [15:0] dbg_jmp0,          // BUS fetch addr right before the first post-boot fetch at 0000
   output logic       [15:0] dbg_im_i,          // {IM[1:0], 6'b0, I[7:0]} at last INTA
   output logic       [15:0] dbg_watch_pc,      // PC of last write to IM2 table byte 257
   output logic       [15:0] dbg_watch_dc,      // {written data, write count} for that byte
   output logic              dbg_int_ghost,     // fatal IFF1-fall had NO INTA (DI-death / ghost)
   input               [3:0] psg_vol,           // 2 dB ladder, see psg_mul below
   input               [3:0] opll_vol,
   input               [3:0] scc_vol,
   input               [1:0] scc_en,            // per-cartridge SCC mute (1 = audible)
   input               [4:0] scc_ch_en,         // per-channel SCC mute (1 = audible)
   input                     psg_mute,
   input                     opll_mute
);

//  -----------------------------------------------------------------------------
//  -- Audio MIX  (stereo; MoonSound is mixed in after instantiation below)
//  -----------------------------------------------------------------------------
// PSG Mute gates ay_ch_mix ALONE.  Only that is the PSG: keybeep is PPI port C bit 7
// and cas_audio_in is the tape, and both merely ride this same mix bus (as they do on
// real hardware).  Muting via psg_mul would have silenced all three.
//  Y8960 Cartridge (rtl/peripheral/SOUND/y8960).  Its SSG1 is this PSG, its OPL2 +
//  ADPCM the Audio Card as MSX-AUDIO; its mixer volumes (SSG 7FF7h, OPL2 7FF9h, each
//  times the master 7FFEh; 128 = x1, also with no cartridge) scale them.  Key click
//  and cassette input ride the PSG's mix bus but are not PSG: not scaled.
//  y8960_io_en = {timer B0h-B3h, OPM 7Eh-7Fh, OPL2 C0h-C1h, OPLL 7Ch-7Dh, SSG A0h-A3h}
wire signed [15:0] y8960_l, y8960_r;
wire               y8960_irq, y8960_dout_io, y8960_present, y8960_ssg_mio_wr, y8960_opl2_mio_wr;
wire         [4:0] y8960_io_en;
wire               y8960_opl2_sel;                 // 7FFFh bit 4: the OPL2 is at C2h/C3h
wire signed [15:0] y8960_pcm;                      // the cartridge's turbo R PCM
wire         [7:0] y8960_vol_ssg, y8960_vol_opl2;
wire        [17:0] ay_vol   = ay_ch_mix * y8960_vol_ssg;          // x128 >> 7 is exact
wire  [9:0] audioPSG = (psg_mute ? 10'd0 : ay_vol[16:7]) + {keybeep,5'b00000} + {(cas_audio_in & ~cas_motor),4'b0000};
// Internal PSG trim (x/128: 128=0dB, 203=+4dB, 81=-4dB, 51=-8dB).  audioPSG is
// UNSIGNED with silence at 0, so scaling it is a plain multiply -- no sign handling.
// Entry 0 is x128>>>7, exactly the old value, so an untouched menu is bit-identical.
// Clamped to 10 bits because +4dB can overflow the field `fm` expects.
logic [8:0] psg_mul;
// 2 dB ladder, true dB vs unity (mul 128).  Ring 0,-2,-4,-6,-8,0,+2,+4,+6,+8 (0 twice: down to -8, back through 0, up to +8).
// Entry 0 = 0 dB = unity is the power-on default, unchanged.
always_comb begin
   case (psg_vol)
       4'd1: psg_mul = 9'd102;   //  -2dB
       4'd2: psg_mul = 9'd81;   //  -4dB
       4'd3: psg_mul = 9'd64;   //  -6dB
       4'd4: psg_mul = 9'd51;   //  -8dB
       4'd5: psg_mul = 9'd128;   //   0dB
       4'd6: psg_mul = 9'd161;   //  +2dB
       4'd7: psg_mul = 9'd203;   //  +4dB
       4'd8: psg_mul = 9'd255;   //  +6dB
       4'd9: psg_mul = 9'd322;   //  +8dB
       default: psg_mul = 9'd128;   //   0dB  <- entry 0 = OSD default / out of range
   endcase
end
wire [18:0] psg_scl   = audioPSG * psg_mul;
wire [9:0]  psg_trim  = |psg_scl[18:17] ? 10'h3FF : psg_scl[16:7];
wire [16:0] fm       = {3'b00, psg_trim, 4'b0000};
wire [16:0] mono_mix = {cart_sound[15], cart_sound} + fm;
// Saturating compressor (same as original `compr[7:0]` lookup, inline)
// Index audio_mix[16:14]: 000→linear-pos, 111→linear-neg, others→clamp
wire signed [15:0] mono_audio =
    (mono_mix[16:14] == 3'b000) ? {1'b0, mono_mix[13:0], 1'b0} :
    (mono_mix[16:14] == 3'b111) ? {1'b1, mono_mix[13:0], 1'b0} :
    mono_mix[16] ? 16'sh8000 : 16'sh7FFF;
// MoonSound stereo mix wires — driven by the MoonSound block below
wire signed [15:0] ms_audio_l, ms_audio_r;
//  turbo R PCM: 8-bit unsigned D/A, 80h = silence, at 2^6 per step (full swing
//  +-8192, a little below the PSG's).  tr_mute_all is the PCM chip's MUTE bit,
//  which silences every sound source on a turbo R.
wire        [7:0] tr_pcm_dac;
wire              tr_mute_all;
//  PCMPLY player: parks the CPU (tr_pcm_busy) and drives the bus (tr_pcm_bus).
wire              tr_pcm_busy, tr_pcm_bus, tr_pcm_mreq_n, tr_pcm_rd_n;
wire       [15:0] tr_pcm_a;
wire              kb_ctrl_stop;
wire signed [7:0] tr_pcm_s = tr_pcm_dac ^ 8'h80;
wire signed [17:0] tr_pcm18 = {{4{tr_pcm_s[7]}}, tr_pcm_s, 6'b000000};
//  The Y8960's own PCM has the same scale (y8960_cart.sv).
wire signed [17:0] pcm18 = tr_pcm18 + $signed({{2{y8960_pcm[15]}}, y8960_pcm});
wire signed [17:0] mix_l = $signed({{2{mono_audio[15]}}, mono_audio}) + $signed({{2{ms_audio_l[15]}}, ms_audio_l}) + pcm18 + $signed({{2{y8960_l[15]}}, y8960_l});
wire signed [17:0] mix_r = $signed({{2{mono_audio[15]}}, mono_audio}) + $signed({{2{ms_audio_r[15]}}, ms_audio_r}) + pcm18 + $signed({{2{y8960_r[15]}}, y8960_r});
// Saturate 18-bit signed → 16-bit signed: clip only on real overflow
wire signed [15:0] sat_l = (mix_l[17:15] == 3'b000 || mix_l[17:15] == 3'b111) ? mix_l[15:0] : (mix_l[17] ? 16'sh8000 : 16'sh7FFF);
wire signed [15:0] sat_r = (mix_r[17:15] == 3'b000 || mix_r[17:15] == 3'b111) ? mix_r[15:0] : (mix_r[17] ? 16'sh8000 : 16'sh7FFF);
assign audio_l = tr_mute_all ? 16'sd0 : sat_l;
assign audio_r = tr_mute_all ? 16'sd0 : sat_r;

//  -----------------------------------------------------------------------------
//  -- T80 CPU
//  -----------------------------------------------------------------------------
wire [15:0] a;
wire [7:0] d_to_cpu, d_from_cpu;
wire [7:0] tr_dout;                                  // turbo R block (declared here: used by the read mux)
wire       tr_mem_ov, tr_io_sel, tr_main_rom0;
wire mreq_n, wr_n, m1_n, iorq_n, rd_n, rfrsh_n;
//  Two CPUs on one bus, handed over at run time without a reset (rtl/cpu/cpuswap):
//  T80s on clk21m/ce_cpu at every speed 3.58-21.5, and NextZ80 on clk21m through
//  nz_bus, standing in for the turbo R's R800.  The owner follows the S1990 CPU
//  bit (turbor.r800: OUT E4h/E5h, BIOS CHGCPU, or the OSD).  cpuswap_ctl waits for
//  the owner's swap point (between two instructions), freezes both cores, copies
//  the register file across (T80 REG layout) and flips the bus.  WZ/MEMPTR and Q
//  are not carried: flag bits 3/5 of the first instruction after a swap may differ.
//  Bench: rtl/cpu/cpuswap/sim (lockstep against a T80s-only reference, shared bus,
//  registered and SDRAM-like reads, WAIT, ~111k swaps per run).
wire        t_m1_n, t_mreq_n, t_iorq_n, t_rd_n, t_wr_n, t_rfsh_n;
wire [15:0] t_a;
wire  [7:0] t_do;
wire [211:0] t80_reg_t80, nz_xreg;
wire        t80_swappt, nz_swappt, t80_hold, nz_hold, t80_dirset, nz_load, swap_busy;
wire        tr_r800;                                 // S1990 CPU select (turbor, below)
T80s #(.Mode(0), .T2Write(1), .IOWait(1)) T80
(
   .RESET_n(~reset),
   .CLK(clk21m),
   .CEN(ce_cpu & ~t80_hold),
   .WAIT_n(wait_n),
   .INT_n(vdp_int_n & ms_int_n & midi_int_n),
   .NMI_n(1),
   .BUSRQ_n(1),
   .M1_n(t_m1_n),
   .MREQ_n(t_mreq_n),
   .IORQ_n(t_iorq_n),
   .RD_n(t_rd_n),
   .WR_n(t_wr_n),
   .RFSH_n(t_rfsh_n),
   .HALT_n(),
   .BUSAK_n(),
   .A(t_a),
   .DI(d_to_cpu),
   .DO(t_do),
   .REG(t80_reg_t80),
   .DIRSet(t80_dirset),
   .DIR(nz_xreg),
   .SWAPPT(t80_swappt)
);

//  NextZ80 does one bus access per enabled clk21m edge; nz_bus paces it to a
//  Z80-shaped bus: one masked clock after every advance (strobes fall between
//  M-cycles, so `req`, iowr one-shots and the SDRAM request edge re-arm, and the
//  address leads MREQ/RD by a full clk21m), at least one clock of visible strobe,
//  extended by WAIT.  RESET is tied off: the only way in is LOAD from T80s, and a
//  reset sample taken while frozen would otherwise survive the LOAD and restart
//  the core at 0000h on its first edge.
wire        nz_wr, nz_mreq, nz_iorq, nz_m1, nz_wait;
wire [15:0] nz_a;
wire  [7:0] nz_do;
wire        nzb_mreq_n, nzb_iorq_n, nzb_rd_n, nzb_wr_n, nzb_m1_n, nzb_rfsh_n;
NextZ80 NZ
(
   .DI(d_to_cpu),
   .DO(nz_do),
   .ADDR(nz_a),
   .WR(nz_wr),
   .MREQ(nz_mreq),
   .IORQ(nz_iorq),
   .HALT(),
   .M1(nz_m1),
   .CLK(clk21m),
   .RESET(1'b0),
   .INT(~(vdp_int_n & ms_int_n & midi_int_n)),
   .NMI(1'b0),
   .WAIT(nz_wait),
   .LOAD(nz_load),
   .LDIR(nz_ldir),
   .XREG(nz_xreg),
   .SWAPPT(nz_swappt)
);

//  R800 stage pacing.  A real R800 is clocked at 7.159 MHz, which is clk21m/3
//  exactly, so the slow rung is a /3 enable on nz_bus's advance and the fast rung
//  is no enable at all (every build up to 20260918d).  Gating `adv` rather than
//  the clock also WIDENS the strobes: nz_bus holds them visible until the advance,
//  so a bus cycle is 2-3 clk21m at 7.16 MHz where it was 1.
logic [1:0] nz_div = 2'd0;
always_ff @(posedge clk21m) nz_div <= (nz_div == 2'd2) ? 2'd0 : nz_div + 2'd1;
wire nz_ce = r800_fast | (nz_div == 2'd0);

nz_bus NZB
(
   .clk(clk21m),
   .ce(nz_ce),
   .reset(reset),
   .en(use_nz),
   .hold(nz_hold | reset),
   .pause(msx_pause),
   .load(nz_load),
   .wait_n(wait_n),
   .n_mreq(nz_mreq),
   .n_iorq(nz_iorq),
   .n_wr(nz_wr),
   .n_m1(nz_m1),
   .nz_wait(nz_wait),
   .vis(),
   .mreq_n(nzb_mreq_n),
   .iorq_n(nzb_iorq_n),
   .rd_n(nzb_rd_n),
   .wr_n(nzb_wr_n),
   .m1_n(nzb_m1_n),
   .rfsh_n(nzb_rfsh_n)
);

//  Real turbo R contexts: on a turbo R pack (turbor_en, the pack's own BIOS) each core
//  keeps its registers across hand-overs (cpuswap_ctl `indep`).  NextZ80's first entry
//  after reset gets an R800 reset image instead of the Z80's state -- a turbo R's R800
//  starts at 0000h the first time the S1990 selects it, and the BIOS is written for
//  that.  The OSD's forced switch keeps the old copy (`nz_copy`): it lands at an
//  arbitrary point of the program, where only a continuation of the same context is
//  safe.
//  Reset image, REG layout (T80.vhd): A=FF F=FF SP=FFFF PC=0000, IFF1/IFF2/IM/I/R = 0.
localparam logic [211:0] R800_RESET = {148'd0, 16'h0000, 16'hFFFF, 16'h0000, 16'h0000, 8'hFF, 8'hFF};
logic nz_fresh = 1'b1, nz_copy = 1'b0;
always_ff @(posedge clk21m) begin
   if (reset) begin
      nz_fresh <= 1'b1;
      nz_copy  <= 1'b0;
   end else begin
      if (nz_load) nz_fresh <= 1'b0;
      if (r800_set_stb)                nz_copy <= 1'b1;
      else if (~swap_busy & (tr_r800 == use_nz)) nz_copy <= 1'b0;   // that hand-over is done
   end
end
wire [211:0] nz_ldir = (turbor_en & nz_fresh & ~nz_copy) ? R800_RESET : t80_reg_t80;

cpuswap_ctl CPUSWAP
(
   .clk(clk21m),
   .reset(reset),
   .want_nz(tr_r800),
   .t80_swappt(t80_swappt),
   .nz_swappt(nz_swappt),
   .use_nz(use_nz),
   .t80_hold(t80_hold),
   .nz_hold(nz_hold),
   .t80_dirset(t80_dirset),
   .nz_load(nz_load),
   .busy(swap_busy),
   .rate_ok(cpu_rate_ok),
   .indep(turbor_en),
   .nz_fresh(nz_fresh),
   .copy(nz_copy)
);

//  The owner's strobes, forced idle while a hand-over is in progress: the frozen
//  T80s would otherwise hold the strobes of its interrupted fetch through the swap,
//  so `req` and the SDRAM request would not re-edge for the core that resumes.
//  Third master: the PCMPLY player (turbor) parks the CPU inside the 0186h fetch
//  and reads one sample per tick itself.  It takes the whole bus for the run, not
//  a read at a time, so the parked core's own strobes never re-edge underneath it.
assign mreq_n  = tr_pcm_bus ? tr_pcm_mreq_n : swap_busy | (use_nz ? nzb_mreq_n : t_mreq_n);
assign rd_n    = tr_pcm_bus ? tr_pcm_rd_n   : swap_busy | (use_nz ? nzb_rd_n   : t_rd_n);
assign iorq_n  = tr_pcm_bus | swap_busy | (use_nz ? nzb_iorq_n : t_iorq_n);
assign wr_n    = tr_pcm_bus | swap_busy | (use_nz ? nzb_wr_n   : t_wr_n);
assign m1_n    = tr_pcm_bus | swap_busy | (use_nz ? nzb_m1_n   : t_m1_n);
assign rfrsh_n = tr_pcm_bus | swap_busy | (use_nz ? nzb_rfsh_n : t_rfsh_n);
assign a          = tr_pcm_bus ? tr_pcm_a : (use_nz ? nz_a  : t_a);
assign d_from_cpu = use_nz ? nz_do : t_do;

//  Resume guard.  A T80s handed the bus resumes in T2 of the fetch it was frozen in
//  and latches DI on its next CEN -- at stock speed that can be one clk21m after the
//  bus reappears, long before a fresh SDRAM read is home.  So the pacers treat the
//  first bus cycle after any hand-over as a turbo cycle (bench: without this, a
//  stock-speed swap executes junk; `no resume grd` in sim/run.sh).
logic resume_guard = 1'b0, rg_seen = 1'b0;
always @(posedge clk21m) begin
   if (reset) begin
      resume_guard <= 1'b0;
      rg_seen      <= 1'b0;
   end else if (swap_busy) begin
      resume_guard <= 1'b1;
      rg_seen      <= 1'b0;
   end else if (resume_guard) begin
      if (~mreq_n | ~iorq_n) rg_seen      <= 1'b1;
      else if (rg_seen)      resume_guard <= 1'b0;
   end
end
//  Everything that used to key on cpu_turbo (bus guard, SDRAM closed loop, VDP / SD /
//  OPLL pacers) keys on this: NextZ80 always needs them, like T80s at turbo.
wire cpu_paced = cpu_turbo | use_nz | resume_guard;
assign cpu_paced_o = cpu_paced;

//  Forensics (the dbg_* readers below): the register file of whichever core is
//  actually running.  It used to be t80_reg_t80 unconditionally, which made every
//  PC, SP and spin reading a FROZEN T80s snapshot the moment software switched to
//  R800 -- and turbo R software switches constantly (CORER.SYS does it per BDOS
//  call; Illusion City settles in R800 about 12 s in).  Two captures were read as
//  live PCs before that was noticed.  NextZ80 exports the same T80 REG layout
//  through XREG, which is what the hand-over already copies, so selecting on
//  use_nz is all it takes.
wire [211:0] t80_reg = use_nz ? nz_xreg : t80_reg_t80;

//  -----------------------------------------------------------------------------
//  -- WAIT CPU
//  -----------------------------------------------------------------------------
// Hold the CPU (WAIT_n low) while a MoonSound register access is in flight, so
// the VGM driver's rapid back-to-back writes can't outrun the CDC/chip and drop.
// Only asserts during 0x7E/0x7F/0xC4-0xC7 access when moonsound_en; bounded by a
// safety timeout (ms_wait_cnt) so a lost ack cannot hang the CPU.
wire exwait_n = ~ms_io_pending;

// The MSX2 M1 wait pair (74LS74 equivalent).  It is clocked from ce_cpu, not
// ce_3m58_p: it is CPU-cycle logic, so it must scale WITH the CPU.  Left on
// ce_3m58_p it would stretch the single M1 wait into 2 or 3 CPU T-states in
// turbo, i.e. it would silently become a different machine.  On ce_cpu the
// whole CPU+wait subsystem is a pure time-scaling of the stock design, and with
// cpu_speed==0 (ce_cpu === ce_3m58_p) it is bit-identical to it.
logic wait_m1_n = 1'b0;
always @(posedge clk21m, negedge exwait_n, negedge u1_2_q) begin
   if (~exwait_n)
      wait_m1_n <= 1'b0;
   else if (~u1_2_q)
      wait_m1_n <= 1'b1;
   else if (ce_cpu)
      wait_m1_n <= m1_n;
end

logic u1_2_q = 1'b0;
always @(posedge clk21m, negedge exwait_n) begin
   if (~exwait_n)
      u1_2_q <= 1'b1;
   else if (ce_cpu)
      u1_2_q <= wait_m1_n;
end

//  -----------------------------------------------------------------------------
//  -- TURBO BUS GUARD
//  -----------------------------------------------------------------------------
// A turbo T-state is shorter than a 3.58MHz T-state, so a bus-transfer window
// can shrink below two hard limits that the rest of the machine silently
// assumes.  Both are fatal, not cosmetic:
//
//   (a) clk_en-gated capture.  IKASCC latches the SCC FREQ/VOL/deform registers
//       inside `if(!mclkpcen_n)` (= ce_3m58_p) and opll latches on .cen
//       (= ce_3m58_p).  A write window that contains no ce_3m58_p edge is
//       simply DROPPED -> SCC/OPLL music dies.  (SCC wave RAM is
//       RAMCTRL_ASYNC=1, jt49's register file runs on raw clk21m, and the FDC
//       runs on clk_en_cpu = ce_cpu which scales with the CPU, so those
//       three are already immune — device audit 20260825.)
//   (b) SDRAM ch2 read latency.  ch2 is OPEN LOOP - sdram.sv states plainly
//       "ch2 has NO handshake" and ch2_ready is left unconnected in MSX1.sv.
//       The CPU must not latch DI before the fixed ~24 clk_sdram (~6 clk21m)
//       consumption deadline, or it eats the PREVIOUS read's byte.  That exact
//       failure already cost this project the vgmplay freeze hunt.
//
// The guard holds WAIT_n until the current window has lasted at least
// GUARD_RD / GUARD_WR clk21m cycles AND has contained at least one ce_3m58_p,
// so from the peripheral side of the bus a turbo cycle is indistinguishable
// from a 3.58MHz one.  `req` is the core's own pre-existing bus-cycle wire, so
// this adds no new address decode and cannot miss a device.
//
// Deadlock-free: WAIT_n is only ever sampled in TState 2 (T80pa.vhd:169),
// ce_3m58_p is free-running (it stops only under msx_pause, which freezes
// ce_cpu_* too), and guard_cnt saturates.
//
// Thresholds are the clk21m counts that reproduce the STOCK 3.58MHz window
// lengths, so the invariant is exact rather than approximate:
//   at 3.58MHz a read window (RD_n low, T1n..T3n) is 12 clk21m
//   at 3.58MHz a write window (WR_n low, T2n..T3n) is  6 clk21m
// The CPU still needs ~1 T-state after the guard releases before it closes the
// window, hence 8/2 rather than 12/6 (measured: sim/tb_turbo_guard.sv).
// wr_n is still high at the T2 CEN_n edge on which a write is decided, so a
// write is first held with the read threshold and released on the next edge
// once wr_n has gone low - conservative in the safe direction.
// GUARD_RD is SPEED-DEPENDENT.  8 reproduces the stock 12-clk21m read window at
// /3 and /2, but at /4 a T-state is 4 clk21m and 8 is first satisfied a whole
// T-state late, stretching the window to 16 and throwing away most of the gain:
// measured 1.09x at /4 with 8, against 1.24x with 5 (and 1.50x unguarded).
// 5, 6 and 7 all give exactly the stock 12 at /4; 5 is taken as the midpoint of
// the safe plateau.  Re-sweep sim/tb_turbo_guard.sv if anything here changes --
// the "one constant fits every speed" property is gone.
localparam int GUARD_RD_DIV4 = 5;
localparam int GUARD_RD      = 8;
localparam int GUARD_WR      = 2;
// SCOPING (P2, 20260825).  The stock-width window + guaranteed-ce_3m58 pair
// is only needed where one of the two hard limits actually applies:
//   * limit (a) — ce_3m58-latched devices.  Memory-mapped: the SCC register
//     windows and the FM-PAC OPLL pair, decoded as `slow_dev` by msx_slots.
//     I/O: kept slow WHOLESALE (~iorq_n) — OPLL 0x7C/7D lives there, the VDP
//     has its own pacer anyway, and memory cycles dominate so the win from
//     auditing every port is negligible against the risk.
//   * limit (b) — SDRAM ch2 open-loop read latency.  Worst case measured from
//     sdram.sv: edge-detect(2) + ongoing burst(6) + emergency refresh(7) +
//     own ACTIVE->capture(5) ≈ 20 clk_sdram = 5 clk21m.  GUARD_RD_FAST = 5
//     releases at >=5 counted cycles; the CPU then needs >=1 more T-state
//     before it latches DI, so consumption lands at >=7 clk21m = 28 clk_sdram
//     after the strobe fell — 8 clk_sdram of margin over the worst case.
//     (BRAM reads have 1-clk latency and are trivially covered.)
// Everything else (plain ROM/RAM fetches — the overwhelming majority of bus
// cycles) drops the ce_3m58 requirement and runs at the fast floor.  Writes
// keep GUARD_WR on both paths: SDRAM write req edges are spaced >=3 T-states
// apart by Z80 M-cycle structure, which exceeds the ch2 queue-turnaround
// worst case at every speed.
// NOTE: the SDC multicycle on *sdram*ch2_* is justified by the WINDOW HEAD
// (addr-valid to strobe-fall is T80-fixed at >=1 T-state); this scoping only
// shortens the TAIL (WAIT release), so that constraint stays valid.
localparam int GUARD_RD_FAST = 5;

// ARM on the M-cycle (MREQ/IORQ), MEASURE on the transfer strobe (`req`).
// Under T80pa the two were separated in time -- it raised MREQ_n/IORQ_n a
// T-state before it asserted WR_n, and it sampled WAIT_n on the very edge that
// asserted WR_n, so a guard armed on `req` alone was one edge too late for
// every write and never stalled it.  T80s raises the M-cycle strobe and the
// transfer strobe on the SAME edge (measured: rtl/cpu/sim/tb_t80_contract.vhd),
// so that head start is gone.  Arming on the M-cycle is still right -- it is
// the earliest point the cycle is known -- but the counter now starts one
// T-state later than the thresholds below were tuned for, and TSTATE_CLKS
// gives that back.  Re-tuning the constants instead would have been wrong: what
// the slow devices need is a wall-clock window, and that has not changed.
//  Refresh is not a bus cycle for the guard's purposes.  T80s releases MREQ_n
//  during T3 and asserts it again for the refresh in T4, where T80pa held it low
//  continuously from T1 to T4.  Left in, that second assertion drops and
//  re-raises bus_cycle inside every M1, which resets guard_cnt and pulls WAIT_n
//  low again.  The CPU ignores it -- T80.vhd:1129 honours Wait_n at TState 2
//  only, and this is T4 -- but dbg_wait_ratio counts it, and that ratio is the
//  number P5 reads to decide whether a faster core would help at all.  A
//  measurement instrument that reports one spurious wait per M1 is worse than
//  none.  rfrsh_n excludes exactly that cycle and nothing else.
wire bus_cycle = ~(mreq_n & iorq_n) & rfrsh_n;
assign cpu_bus_idle = mreq_n & iorq_n;

// COUNT on the transfer strobe, which is a LEVEL.  It must NOT be `req`:
// msx.sv's `req` is a one-shot -- `iack` below latches one clk21m after it
// rises and holds it until the M-cycle ends, so `req` is high for exactly one
// cycle per bus cycle (that is what makes it usable as the V9938's REQ
// one-shot, and `rtc.vhd:132` depends on it too, so it must stay that way).
// Counting on it caps guard_cnt at 1, below both thresholds, and WAIT_n then
// never releases -- a hard hang on the first bus cycle in turbo.
wire bus_xfer = ~((iorq_n & mreq_n) | (wr_n & rd_n));

logic [4:0] guard_cnt = 5'd0;
logic       guard_ce  = 1'b0;
always @(posedge clk21m) begin
   if (reset | ~bus_cycle) begin
      guard_cnt <= 5'd0;
      guard_ce  <= 1'b0;
   end else if (bus_xfer) begin
      if (guard_cnt != 5'h1F) guard_cnt <= guard_cnt + 5'd1;
      if (ce_3m58_p)         guard_ce  <= 1'b1;
   end
end

// The interrupt-acknowledge cycle asserts IORQ_n ONLY -- RD_n and WR_n both
// stay high (T80.vhd:1165-1179 holds TState=1 for three ticks and
// T80pa.vhd:178-182 drops IORQ_n on the third, i.e. just before WAIT_n is
// sampled at TState 2).  So bus_cycle is 1 while bus_xfer is 0 and nothing can
// ever advance the counter: a SECOND, independent hang that surviving the fix
// above does not cure.  `mreq_n & rd_n & wr_n` is unique to that cycle -- any
// memory cycle has mreq_n=0 at that edge, and a real I/O cycle already has its
// strobe asserted by the time IORQ_n drops (T80pa.vhd:162-166).
//
// Do NOT reduce this to `(rd_n & wr_n)`: on a memory WRITE, T80pa asserts WR_n
// on the very edge at which it samples WAIT_n, so wr_n is still high there and
// the guard would release immediately.  Measured: minimum write window back to
// 2 clk21m with 1010 of 13131 write windows containing no ce_3m58_p at all.
//
// cpu_paced == 0 (stock speed, T80s, no hand-over just done) short-circuits the whole guard, so wait_n === wait_m1_n and
// the stock core is reproduced exactly.
wire slow_dev;   // from msx_slots: this memory access hits a ce_3m58-latched device
//  An I/O cycle is slow -- EXCEPT the one I/O read that is really a memory read:
//  the kanji ROM (D9h/DBh) answers from SDRAM through device_kanji_ram_ce, which
//  raises sdram_ce & ram_rnw inside an IORQ cycle.  On the slow path it got the
//  fixed I/O floor and no SDRAM completion handshake; at 3.58 MHz an IN cycle is
//  24 clk21m and the data was home by luck, on the R800 it was not and Illusion
//  City drew its kanji from stale words (board, 2026-09-23).  Route that read
//  through the fast closed loop (hs_done / sdram_hit) like any SDRAM read.
wire guard_slow  = (~iorq_n & ~(sdram_ce & ram_rnw)) | slow_dev;
wire [3:0] guard_rd   = (cpu_speed_q == 3'd1) ? GUARD_RD_DIV4[3:0] : GUARD_RD[3:0];
//  +2, and only on the SLOW path.
//
//  T80s holds the transfer strobe for less time than T80pa did -- measured at
//  /6, RD is 6 or 12 clk21m where T80pa's was 9, 12 or 15, because T80pa could
//  move a strobe on a half T-state and this one cannot.  guard_cnt counts while
//  bus_xfer is high, so a narrower strobe is a shorter count and every slow
//  window came out one step below the floor tb_turbo_guard asserts (10.7MHz
//  gave 10/4 against the required 12/6).
//
//  Two things were tried before this.  Scaling the pad with the T-state length
//  is the obvious reading of "it lost a T-state of strobe", and it is wrong in
//  both directions: at /4 it over-pads (the 1.2x throughput floor fell to
//  1.197) and at /1 it under-pads (21.5MHz still gave 11/5).  Padding the fast
//  path as well costs throughput for nothing -- that path's deadline is the
//  SDRAM ch2 consumption window, measured from the strobe, which did not move.
//  A flat +2 on the slow path alone meets every floor with margin to spare at
//  the low speeds and exactly at /1: 12/8, 15/9, 14/8, 12/6 for /4 /3 /2 /1.
//
//  What the slow devices actually need is a ce_3m58_p inside the window; the
//  12/6 figures are the stock-speed proxy the bench asserts for it, and
//  n_win_noce stays 0 at every speed here.
wire [4:0] guard_min  = guard_slow
    ? {1'b0, (wr_n ? guard_rd : GUARD_WR[3:0])} + 5'd2
    : {1'b0, (wr_n ? GUARD_RD_FAST[3:0] : GUARD_WR[3:0])};


// P3 (20260826): CLOSED-LOOP release for fast SDRAM reads.  The fixed
// GUARD_RD_FAST floor existed only to cover ch2's open-loop consumption
// deadline; sdram.sv now flips ch2_rdtog at every ch2 read-data capture, so
// the guard can release exactly when THIS read's data is home.  Protocol:
// latch the toggle on the first counted cycle of the window (the completion
// is >= 2 clk21m away, so the latch always wins the race), then a toggle
// change = data captured.  clk_sdram and clk21m are integer-related outputs
// of the same PLL, so the single-bit crossing is a timed synchronous path,
// and a TOGGLE (unlike ch2_ready's level) cannot be missed by the slower
// sampler.  guard_cnt saturation (15 clk21m = 64 clk_sdram, far beyond any
// legitimate latency) is a hang-proof watchdog only; if it ever fires the
// behavior degrades to the old open-loop timing, never to a stall.
wire hs_win = bus_xfer & sdram_ce & ram_rnw & ~guard_slow & cpu_paced;
logic hs_armed = 1'b0, hs_done = 1'b0, hs_tog0 = 1'b0;
always @(posedge clk21m) begin
   if (reset | ~hs_win) begin
      hs_armed <= 1'b0;
      hs_done  <= 1'b0;
   end else if (~hs_armed) begin
      hs_armed <= 1'b1;
      hs_tog0  <= sdram_rdtog;
   end else if (sdram_rdtog != hs_tog0) hs_done <= 1'b1;
end

// P4: CACHE HIT.  sdram.sv answers a ch2 read from its direct-mapped read
// cache (one 16-bit word per line) when the word is present.  No SDRAM access is
// issued, so sdram_rdtog does NOT flip and the closed loop above would sit on
// its 15-cycle watchdog -- ~700ns, eight times worse than the access it just
// saved.  sdram_hit is a LEVEL held for the whole request window (cleared when
// sdram_ce drops), not a toggle: the completion is immediate, so it cannot
// satisfy the ">= 2 clk21m away" assumption hs_tog0 relies on, and a
// one-clk_sdram pulse could be missed here.  It is asserted on the same
// clk_sdram edge that updates ch2_saved_a0, so sdram_hit high == sdram_dout
// valid, by construction.  Worst case it is seen one clk21m late (the
// request edge has to reach the clk_sdram domain first); that is still far
// inside what a real access costs.
//
// The ce_3m58 requirement protects only the slow set; dropping it on the fast
// path is what recovers the throughput (a fast read no longer waits up to a
// full 3.58MHz period for an edge it does not need).
wire guard_open  = guard_slow           ? (guard_ce & (guard_cnt >= guard_min)) :
                   ~wr_n                ? (guard_cnt >= guard_min) & ~(sdram_ce & sdram_busy) :  // fast write; sdram_tdm queue back-pressure
                   (sdram_ce & ram_rnw) ? (hs_done | sdram_hit | (&guard_cnt)) :  // fast SDRAM read: closed loop / latch hit
                                          (guard_cnt >= guard_min);                // fast BRAM/unmapped read
wire bus_guard_n = ~cpu_paced | ~bus_cycle | (mreq_n & rd_n & wr_n) | guard_open;

//  -----------------------------------------------------------------------------
//  -- P5: STALL / WORD-LATCH HIT RATIO (debug overlay)
//  -----------------------------------------------------------------------------
// Two ratios, each over a window of exactly 65536 events, so the count IS the
// per-65536 ratio and no divider is needed (0x8000 = 50%).  Both live in the
// clk21m domain and are consumed by debug_overlay through its usual two-stage
// sync, like the other 16-bit fields.
//
// dbg_wait_ratio: T-states in which tv80a inserts a wait, per 65536 T-states.
//   Sampled on ce_cpu -- with T80s there is one enable per T-state, so counting
//   on it counts T-states directly, which is what the ratio is meant to be.
//   (Under T80pa this sampled ce_cpu_n, the phase on which that wrapper latched
//   WAIT_n; the n phase no longer exists.)  This is the number that says
//   whether a faster core would help at all: a CPU already stalled most of the
//   time gains nothing from executing faster between stalls.
//
// dbg_hit_ratio: fast SDRAM reads answered from sdram.sv's read cache, per
//   65536 such reads.  One event per read window; NOT gated on cpu_turbo so it
//   can be read at stock speed too.
logic [15:0] sw_tot = 16'd0, sw_wait = 16'd0;
always @(posedge clk21m) begin
   if (reset) begin
      sw_tot <= 16'd0; sw_wait <= 16'd0; dbg_wait_ratio <= 16'd0;
   end else if (ce_cpu) begin
      sw_tot <= sw_tot + 16'd1;
      if (&sw_tot) begin
         dbg_wait_ratio <= sw_wait + {15'd0, ~wait_n};
         sw_wait        <= 16'd0;
      end else if (~wait_n) sw_wait <= sw_wait + 16'd1;
   end
end

wire  rd_win = bus_xfer & sdram_ce & ram_rnw;
logic rd_win_q = 1'b0, rd_win_hit = 1'b0;
logic [15:0] hr_tot = 16'd0, hr_hit = 16'd0;
always @(posedge clk21m) begin
   rd_win_q <= rd_win;
   if (reset) begin
      hr_tot <= 16'd0; hr_hit <= 16'd0; rd_win_hit <= 1'b0; dbg_hit_ratio <= 16'd0;
   end else begin
      if (rd_win & sdram_hit) rd_win_hit <= 1'b1;
      if (rd_win_q & ~rd_win) begin            // window closed: one SDRAM read done
         hr_tot <= hr_tot + 16'd1;
         if (&hr_tot) begin
            dbg_hit_ratio <= hr_hit + {15'd0, rd_win_hit};
            hr_hit        <= 16'd0;
         end else if (rd_win_hit) hr_hit <= hr_hit + 16'd1;
         rd_win_hit <= 1'b0;
      end
   end
end

//  -----------------------------------------------------------------------------
//  -- TURBO VDP PACER
//  -----------------------------------------------------------------------------
// The bus guard above fixes the WINDOW of one transfer, but not the GAP between
// consecutive ones.  A tight OTIR to port 0x98 hits the VDP ~2-3x more often at
// turbo, and both VDP paths swallow a missed slot silently:
//   - V9938 is driven by .REQ(req & vdp_en & vdp) with .ACK() UNCONNECTED, so a
//     request that arrives before the previous VRAM slot completed is simply
//     lost -> corrupted tiles/sprites, no hang.
//   - vdp18_cpuio schedules VRAM into CPU slots and needs a minimum strobe width.
// The VDP's own arbiter grants a CPU slot at worst every 7 units of 4 clk21m =
// 28 clk21m; at 3.58MHz the tightest pair of Z80 VDP accesses (OUT (C),r x2 =
// 12T) is 72 clk21m apart, which is why this never mattered before.
//
// vdp_gap enforces that minimum spacing, vdp_hold defers the one-shot the V9938
// samples, and vdp_stall holds the CPU meanwhile (plus, on MSX1, the vdp18_cpuio
// strobe-width minimum).  All three are ANDed with cpu_turbo, so at stock speed
// the expressions reduce to the original ones exactly.
// MSX1: vdp18_cpuio holds exactly ONE write-back byte (buffer_q, vdp18_cpuio.vhd:176-220);
// a second write while one is pending overwrites it AND desynchronises addr_q.  Access
// slots are one per 8 clk21m (vdp18_ctrl.vhd:368) but Graphics 1/2/Multicolor pattern
// fetches claim three of every four (vdp18_ctrl.vhd:150-186), so a CPU slot arrives once
// per 32 clk21m -- worse during the sprite phase.  12 did not cover it.
localparam [7:0] VDP_GAP18 = 8'd32;
localparam [7:0] VDP_GAP38 = 8'd32;   // MSX2: >= worst-case VRAM slot period (28)
//  R800 mode: a real turbo R does NOT let the R800 near the VDP at full speed --
//  it inserts a hardware wait, measured on openMSX's Panasonic_FS-A1GT at
//  8.66 us per `LD A,n / OUT (99h),A` pair (186 clk21m).  Two separate symptoms
//  say we are missing it:
//    - ASO's split-screen return block is 24 register writes.  On a real R800
//      they spread over 214 us (3.4 raster lines); on this core they take ~13 us
//      (0.2 lines), so the registers change at one point instead of across the
//      raster and the panel/field boundary comes out wrong.  openMSX reproduces
//      exactly our screen when a Z80 is run fast enough to compress the same
//      block, and reproduces the correct screen on a real R800 -- the landing
//      line is the same in both, so it is the SPACING that differs.
//    - Z80BENCH loses 2-3% of its OUT (98h) writes in R800 mode here and none on
//      T80s or on a real turbo R.  A request arriving before the previous VRAM
//      slot finished is dropped silently (see the .ACK() note above).
//  Both point at the same missing wait, so this is one change and two tests.
//  The default is the real machine's 186 (8.66 us, openMSX VDPIODelay: 98h-9Bh,
//  R800 only); 217 (10.1 us) was the value ASO's split screen needed before the
//  FH-synced ASO 224 patch -- this core's R800 runs the code around a register
//  block ~1.8x faster than a real R800, which moved the needed spacing up.
//  T80s keeps the old spacing: it loses nothing today, and slowing a Z80's VDP
//  writes is not what any real MSX2+ does.
//  OSD-selectable, because the value that works moves with how fast the code
//  around a register block runs and we cannot derive it -- entry 0 is the real
//  machine's 8.66 us.
logic [7:0] vdp_gap_r800;
`ifdef MSX_V9968
//  V9968 build (user, 2026-10-24): the V9968 path cannot drop a request (the CPU waits on
//  v99_pending), so the spacing is only about game timing -- ASO 224 still glitches at 8 us
//  here.  Entry 0 stays the turbo R's S1990 wait; the rest go down to none.
always_comb case (r800_vdpw)
   3'd0: vdp_gap_r800 = 8'd186;   //  8.66 us -- a real turbo R
   3'd1: vdp_gap_r800 = 8'd0;     //  none
   3'd2: vdp_gap_r800 = 8'd21;    //  1.0 us
   3'd3: vdp_gap_r800 = 8'd43;    //  2.0 us
   3'd4: vdp_gap_r800 = 8'd64;    //  3.0 us
   3'd5: vdp_gap_r800 = 8'd100;   //  4.7 us
   3'd6: vdp_gap_r800 = 8'd129;   //  6.0 us
   3'd7: vdp_gap_r800 = 8'd161;   //  7.5 us
endcase
`else
always_comb case (r800_vdpw)
   3'd0: vdp_gap_r800 = 8'd186;   //  8.66 us -- a real turbo R
   3'd1: vdp_gap_r800 = 8'd217;   // 10.1 us  -- restored ASO's band on 20260919b
   3'd2: vdp_gap_r800 = 8'd200;   //  9.3 us
   3'd3: vdp_gap_r800 = 8'd161;   //  7.5 us
   3'd4: vdp_gap_r800 = 8'd129;   //  6.0 us  -- off-core floor at a 10.74 MHz base
   3'd5: vdp_gap_r800 = 8'd232;   // 10.8 us
   3'd6: vdp_gap_r800 = 8'd254;   // 11.8 us
   3'd7: vdp_gap_r800 = 8'd100;   //  4.7 us
endcase
`endif
`ifndef MSX_V9968
wire  [7:0] vdp_gap_rld = use_nz ? vdp_gap_r800 : (vdp18 ? VDP_GAP18 : VDP_GAP38);
`else
//  V9968 build: the R800 keeps the turbo R's spacing; a turbo Z80 gets none -- VDP_GAP38
//  exists because the V9938 drops a request inside its slot period, and the V9968 path
//  cannot drop one (the CPU waits on v99_pending until v9968_bus has it)
wire  [7:0] vdp_gap_rld = use_nz ? vdp_gap_r800 : 8'd0;
`endif
wire        vdp_bus_all = ~iorq_n & m1_n & vdp_en & (~rd_n | ~wr_n);
`ifndef MSX_V9968
wire        vdp_bus     = vdp_bus_all;
`else
//  The spacing applies to 98h-9Bh only, as on a turbo R (openMSX VDPIODelay covers
//  98h-9Bh): 9Ch (extension lock) and Geo3D's 9Dh/9Fh still wait for the transaction
//  (v99_pending) but not 8.7 us per byte.
wire        vdp_bus     = vdp_bus_all & (a[7:2] == 6'b100110);
`endif

logic [7:0] vdp_gap   = 8'd0;
logic [2:0] vdp_hcnt  = 3'd0;         // ce_10m7_p ticks this strobe has spanned
logic       vdp_grant = 1'b0;
always @(posedge clk21m) begin
   if (reset) begin
      vdp_grant <= 1'b0;
      vdp_hcnt  <= 3'd0;
      vdp_gap   <= 8'd0;
   end
   else if (!vdp_bus) begin
      vdp_grant <= 1'b0;
      vdp_hcnt  <= 3'd0;
      if (|vdp_gap) vdp_gap <= vdp_gap - 1'd1;
   end
   else begin
      if (ce_10m7_p & ~&vdp_hcnt) vdp_hcnt <= vdp_hcnt + 1'd1;
      if (~vdp_grant & ~|vdp_gap) begin
         vdp_grant <= 1'b1;
         vdp_gap   <= vdp_gap_rld;
      end
      else if (|vdp_gap) vdp_gap <= vdp_gap - 1'd1;
   end
end
wire vdp_hold  = cpu_paced & vdp_bus & ~vdp_grant;

//  Release the pacer one clk21m AFTER the grant, not on it.
//
//  vdp_register.vhd:388-392 registers DBI on the clock edge that ends the cycle
//  REQ is asserted in, so the read data is one clk21m behind the grant:
//  vdp_grant registers at the end of cycle C, `req` pulses during C+1, DBI
//  updates at the end of C+1.  T80pa sampled WAIT_n mid-T2 and latched DI
//  mid-T3, which left two clk21m of slack and hid this.  T80s latches DI on the
//  T2->T3 edge, so at clk21m/2 the latch lands at C+2 and is still fine, but at
//  clk21m/1 it lands exactly on C+1 and takes DBI's pre-edge value -- the
//  PREVIOUS read's byte.  Silent: the timing looks correct and only the data is
//  wrong, and it needs back-to-back VDP access in turbo for vdp_grant to be the
//  last constraint to release, which is the case the pacer exists for.
//
//  One extra clk21m costs nothing measurable: the pacer already holds accesses
//  32 clk21m apart (VDP_GAP38), so this is 3% of a gap it is already enforcing.
logic vdp_grant_d = 1'b0;
always @(posedge clk21m) vdp_grant_d <= vdp_grant & vdp_bus;

`ifndef MSX_V9968
wire vdp_pace_n = ~(cpu_paced & vdp_bus & (~vdp_grant_d | (vdp18 & (vdp_hcnt < 3'd4))));
`else
//  V9968 build: a handshaked CPU waits on a V9968 access until the spacing pacer has
//  granted it (vdp_grant_d, as above) and the adapter says this cycle's transaction is
//  done (v9968_bus done: a level, see there).  The stock CPU never waits
//  (v99_late_cnt counts if it should have).
wire  [7:0] v99_rdata;        // v9968_bus / the V9968, instanced further down
wire        v99_int_n;
wire        v99_done;
wire v99_pending = vdp_bus_all & ~v99_done;
`ifndef V99_MUT_NOWAIT
wire vdp_pace_n  = ~(cpu_paced & ((vdp_bus & ~vdp_grant_d) | v99_pending));
`else   // negative control (sim/fullsys/vprobe): no wait for the transaction
wire vdp_pace_n  = ~(cpu_paced & (vdp_bus & ~vdp_grant_d));
`endif
`endif

wire opll_pace_n;   // turbo OPLL write pacer, from msx_slots (spec inter-write gaps)

//  ── MFRSD SD-card pacer ───────────────────────────────────────────────────
//  spi_divmmc takes 16 clk21m per byte and, while a transfer is running,
//  SILENTLY IGNORES a new request: rtl/peripheral/spi_divmmc.sv only looks at
//  tx/rx inside `if (counter[4])`, its idle state.  It publishes a `ready`
//  output for exactly this, and MSX1.sv left it unconnected -- so the SD path
//  has never had flow control.  It worked because the CPU could not issue reads
//  faster than 16 clk21m apart: mfrsd.sv:264 fires sd_rx from the rising edge of
//  cpu_rd and presents d_from_sd combinationally (mfrsd.sv:257), so a request
//  dropped for being early does not stall anything -- the CPU just reads the
//  PREVIOUS byte again.  Silent corruption, no hang, which is why it surfaces as
//  "the Nextor kernel cannot read the VHD's files or partitions" rather than as
//  a freeze.
//
//  At clk21m/1 the CPU finally outruns it.  Measured on hardware: fine at
//  10.7MHz, broken at 21.5MHz, and dropping the clock back restores it.  This is
//  not a T80s defect -- it is a latent one that the speed exposed.
//
//  20260916: the request side moved into mfrsd.sv (requests now WAIT for an idle
//  SPI instead of being dropped, reads AND writes); this only turns its
//  per-access hold into WAIT.  The bound covers the worst legitimate case -- a
//  byte still in flight when the access starts, then this access's own byte:
//  2 x 16 clk21m -- twice over, so a lost ready degrades instead of hanging.
wire sd_hold;                            // from msx_slots/mfrsd
logic [6:0] sd_pace_cnt = 7'd0;
always @(posedge clk21m) begin
   if (reset | ~sd_hold)             sd_pace_cnt <= 7'd0;
   else if (sd_pace_cnt != 7'd64)    sd_pace_cnt <= sd_pace_cnt + 7'd1;
end
//  cpu_turbo-gated like vdp_pace_n and bus_guard_n: at stock the CPU cannot
//  outrun a 16 clk21m byte, and turbo off has to stay bit-identical.
//  cpu_paced, not cpu_turbo: c49ad5f predates the T80s/NextZ80 hand-over, and the
//  R800 outruns spi_divmmc exactly as a turbo Z80 does (hardware: MFRSD partitions
//  lost at the 7.16 rung as well as at T80s 21.5).
wire sd_pace_n = ~(cpu_paced & sd_hold & (sd_pace_cnt != 7'd64));

//  NextZ80 reads from SDRAM go through the same closed loop as T80s at turbo
//  (hs_win / sdram_hit above, via cpu_paced): nz_bus gives the address a full
//  clk21m of lead over MREQ/RD, which is what the generic ch2 request timing needs,
//  so the A-Z80 request delay and clk_sdram pacer are not used.
//  M1 wait: the MSX2 74LS74 pair belongs to the Z80 T-state grid; the R800 has no
//  such wait and NextZ80 has no T-states, so it only sees the MoonSound hold.
wire wait_m1_eff_n = use_nz ? exwait_n : wait_m1_n;

//  `wait_core_n` is the machine's own pacing; the PCMPLY player both adds to it
//  (parking the CPU for a whole run) and obeys it for its own reads, so it must
//  see the pacing without its own term.
wire wait_core_n = wait_m1_eff_n & bus_guard_n & vdp_pace_n & opll_pace_n & sd_pace_n;
wire wait_n      = wait_core_n & ~tr_pcm_busy;


logic map_valid = 0;
wire ppi_en = ~ppi_n;
wire [1:0] slot;

always @(posedge reset, posedge clk21m) begin
    if (reset)
        map_valid = 0;
    else if (ppi_en)
        map_valid = 1;
end

assign slot =    ~map_valid         ? 2'b00         :
                  a[15:14] == 2'b00 ? ppi_out_a[1:0] :
                  a[15:14] == 2'b01 ? ppi_out_a[3:2] :
                  a[15:14] == 2'b10 ? ppi_out_a[5:4] :
                                      ppi_out_a[7:6] ;

//  -----------------------------------------------------------------------------
//  -- IO Decoder
//  -----------------------------------------------------------------------------
//  A0h-A7h, but only A0h-A3h on a turbo R (FS-A1ST / FS-A1GT: A4h-A7h are the PCM
//  and the pause port; an OUT (A4h) latched a PSG register number, an OUT (A5h) wrote it).
wire psg_n  = ~((a[7:3] == 5'b10100)   & ~iorq_n & m1_n & ~(turbor_en & a[2]));
wire ppi_n  = ~((a[7:3] == 5'b10101)   & ~iorq_n & m1_n);
wire vdp_en =   (a[7:3] == 5'b10011)   & ~iorq_n & m1_n ;
wire rtc_en =   (a[7:1] == 7'b1011010) & ~iorq_n & m1_n & bios_config.MSX_typ == MSX2;
//  Printer status, port 90h.  Every MSX has the port; this core never decoded it,
//  so a read fell through to the AND bus and came back FFh -- bit 1 set, which the
//  BIOS reads as BUSY.  LPTSTT (BIOS 00A8 -> 08E1) is `IN A,(90h) / RRCA / RRCA /
//  CCF / SBC A,A`, so a permanently-busy port makes any caller spin there forever:
//  Illusion City hangs on exactly that, at 08E4-08E7, with a black screen and no
//  VDP access for as long as you leave it.  openMSX returns 00h (bit 1 clear =
//  ready) with no printer attached, and so do we.  Writes (90h strobe, 91h data)
//  stay undecoded -- nothing reads them back, and dropping them is what a machine
//  with no printer on the cable does anyway.
wire prn_en =   (a[7:0] == 8'h90)      & ~iorq_n & m1_n;

//  Audio card (OSD "Audio Card"): MoonSound, MSX-AUDIO or none.  The MSX-AUDIO
//  borrows the MoonSound's OPL3, so they are one block with two personalities,
//  and the personality may only change while that block is in reset.  A change
//  of the OSD row therefore starts a reset of ~48 us (1023 clk21m; the PCM
//  register file needs >= 24 clk_sdram) and the new choice is taken in the
//  middle of it.
logic [1:0] card_q   = 2'd0;
logic [9:0] card_cnt = 10'd0;
wire        card_rst = (card_cnt != 10'd0);
//  A Y8960 Cartridge in a slot makes the card an MSX-AUDIO whatever the OSD says: the
//  cartridge's OPL2 + ADPCM is this card.  (The MoonSound is not available then; it
//  shares the OPL3.)
wire [1:0] card_sel = y8960_present ? 2'd1 : msxConfig.audio_card;
always_ff @(posedge clk21m) begin
    if (card_rst) begin
        card_cnt <= card_cnt - 10'd1;
        if (card_cnt == 10'd512) card_q <= card_sel;
    end else if (card_sel != card_q)
        card_cnt <= 10'd1023;
end
wire moonsound_en = (card_q == 2'd0);
wire msxaudio_en  = (card_q == 2'd1);
wire card_en      = moonsound_en | msxaudio_en;

// MoonSound: WAVE 0x7E/7F, FM 0xC4-0xC7
wire ms_wave_cs = moonsound_en & ~iorq_n & m1_n &
                  (a[7:0] == 8'h7E | a[7:0] == 8'h7F);
wire ms_fm_cs   = moonsound_en & ~iorq_n & m1_n &
                  (a[7:2] == 6'b11_0001);     // 0xC4-0xC7
// MSX-AUDIO: C0h status / register latch, C1h data.  C2h/C3h (a second module)
// stay undecoded.
//  With a Y8960 Cartridge the MSX-AUDIO is the cartridge's OPL2 + ADPCM: C0h/C1h
//  answer once the cartridge's enabler (7FFFh bit 0) is set, and 7FF2h/7FF3h in the
//  cartridge's slot write the same two registers (ma_mio; a[0] = data).  7FFFh bit 4
//  (cartridge v0.9.20) moves the ports to C2h/C3h.
wire ma_cs      = msxaudio_en & (~y8960_present | y8960_io_en[2]) & ~iorq_n & m1_n &
                  (a[7:1] == {6'b1100_00, y8960_present & y8960_opl2_sel});
wire ma_mio     = msxaudio_en & y8960_opl2_mio_wr;
//  the port the card sees: C0h/C1h, whichever pair or slot address was used
wire [7:0] ms_port = (ma_mio | ma_cs) ? {7'b1100_000, a[0]} : a[7:0];
wire ms_any_cs  = ms_wave_cs | ms_fm_cs | ma_cs;
wire ms_st_cs   = (ms_fm_cs | ma_cs) & ~a[0];   // status read: served directly

//  -----------------------------------------------------------------------------
//  -- 82C55 PPI
//  -----------------------------------------------------------------------------
wire [7:0] d_from_8255;
wire [7:0] ppi_out_a, ppi_out_c;
wire keybeep = ppi_out_c[7];
assign cas_motor =  ppi_out_c[4];
jt8255 PPI
(
   .rst(reset),
   .clk(clk21m),
   .addr(a[1:0]),
   .din(d_from_cpu),
   .dout(d_from_8255),
   .rdn(rd_n),
   .wrn(wr_n),
   .csn(ppi_n),
   .porta_din(8'h0),
   .portb_din(d_from_kb),
   .portc_din(8'h0),
   .porta_dout(ppi_out_a),
   .portb_dout(),
   .portc_dout(ppi_out_c),
   .dbg_ctrl(dbg_ppi_ctrl)
 );

//  -----------------------------------------------------------------------------
//  -- CPU data multiplex
//  -----------------------------------------------------------------------------
wire [7:0] ms_dout;   // driven by MoonSound block below

//  ----- Cheat engine: 4-way set-associative BRAM (capacity 2048), fed by standard .gg -----
//  BRAM-indexed lookup (no comparator cloud) — handles whole-game cheat sets (e.g. castlemore
//  222). HPS sends ONLY enabled cheats on ioctl index 255 as 16-byte records
//  [flags LE32][addr LE32][compare LE32][replace LE32]. We use addr (bytes 4,5) and the
//  replace value (byte 12) => freeze/POKE (flags/compare ignored; our cheats are pokes).
//  512 sets x 4 ways. slot = {gen[2:0], tag[6:0], value[7:0]} (18b). index=a[8:0], tag=a[15:9].
//  gen bump on each new download invalidates the previous set (no sweep/race).
//  Override at the d_to_cpu mux (memory reads). flash.sv / msx_slots / SDRAM untouched.
(* ramstyle = "M10K" *) logic [17:0] cheat_ram0 [512];
(* ramstyle = "M10K" *) logic [17:0] cheat_ram1 [512];
(* ramstyle = "M10K" *) logic [17:0] cheat_ram2 [512];
(* ramstyle = "M10K" *) logic [17:0] cheat_ram3 [512];
logic [17:0] cq0, cq1, cq2, cq3;       // registered reads at set index a[8:0]
logic [15:0] a_q;                      // address aligned with the registered read
logic [3:0]  cwe;                      // per-way write enable (loader)
logic [8:0]  cwaddr;
logic [17:0] cwdata;

always @(posedge clk21m) begin
   cq0 <= cheat_ram0[a[8:0]]; cq1 <= cheat_ram1[a[8:0]];
   cq2 <= cheat_ram2[a[8:0]]; cq3 <= cheat_ram3[a[8:0]];
   a_q <= a;
   if (cwe[0]) cheat_ram0[cwaddr] <= cwdata;
   if (cwe[1]) cheat_ram1[cwaddr] <= cwdata;
   if (cwe[2]) cheat_ram2[cwaddr] <= cwdata;
   if (cwe[3]) cheat_ram3[cwaddr] <= cwdata;
end

logic [2:0] cur_gen;                   // current generation (1..7, never 0)
wire [3:0]  chit;                      // slot: [17:15]=gen, [14:8]=tag, [7:0]=value
assign chit[0] = (cq0[17:15]==cur_gen) & (cq0[14:8]==a_q[15:9]);
assign chit[1] = (cq1[17:15]==cur_gen) & (cq1[14:8]==a_q[15:9]);
assign chit[2] = (cq2[17:15]==cur_gen) & (cq2[14:8]==a_q[15:9]);
assign chit[3] = (cq3[17:15]==cur_gen) & (cq3[14:8]==a_q[15:9]);
wire        cheat_hit   = |chit;
wire [7:0]  cheat_value = chit[0]?cq0[7:0] : chit[1]?cq1[7:0] : chit[2]?cq2[7:0] : cq3[7:0];
wire        cheat_act   = cheat_en_master & cheat_hit & (a==a_q) & ~mreq_n & rfrsh_n;

// loader: standard .gg via ioctl index 255 (16-byte records). addr @bytes 4,5 ; value @byte 12.
// HPS sends only enabled cheats; every record is inserted. gen bump on download start invalidates.
logic       cheat_dl_q;
logic [7:0] ld_lo, ld_hi;
logic [1:0] nextway [512];
integer     ni;
// Accept the standard cheats stream (ioctl 255) AND a manual OSD cheat file via "FC7,GG"
// (ioctl index 7): FC7 streams the picked .gg raw (byte-identical 16-byte records) and,
// being store_name=1, does NOT trigger cheats_init's 255 reset that would wipe it.
wire        cheat_dl = ioctl_download & ((ioctl_index[7:0]==8'd255) | (ioctl_index[5:0]==6'd7));
wire [8:0]  ld_set   = {ld_hi[0], ld_lo};   // index = addr[8:0]
wire [6:0]  ld_tag   = ld_hi[7:1];          // tag   = addr[15:9]

initial cur_gen = 3'd1;
always @(posedge clk21m) begin
   cheat_dl_q <= cheat_dl;
   cwe <= 4'b0000;
   if (cheat_dl & ~cheat_dl_q) begin                       // new download: bump gen, reset way ptrs
      cur_gen <= (cur_gen==3'd7) ? 3'd1 : cur_gen + 3'd1;
      for (ni=0; ni<512; ni=ni+1) nextway[ni] <= 2'd0;
   end
   if (cheat_dl & ioctl_wr) begin
      case (ioctl_addr[3:0])                               // byte position within the 16-byte .gg record
         4'd4:  ld_lo <= ioctl_dout;                       // addr[7:0]
         4'd5:  ld_hi <= ioctl_dout;                       // addr[15:8]
         4'd12: begin                                      // replace value -> insert into next way of the set
                  cwe             <= (4'b0001 << nextway[ld_set]);
                  cwaddr          <= ld_set;
                  cwdata          <= {cur_gen, ld_tag, ioctl_dout};
                  nextway[ld_set] <= nextway[ld_set] + 2'd1;
               end
         default: ;
      endcase
   end
end

assign d_to_cpu = rd_n              ? 8'hFF           :
                  tr_mem_ov | tr_io_sel ? tr_dout     :   // turbo R ports / BIOS overlay (off unless turbor_en)
                  vdp_en            ? d_to_cpu_vdp    :
                  rtc_en            ? d_from_rtc      :
                  prn_en            ? 8'h00           :   // printer: always ready

                  y8960_dout_io     ? d_from_slots    :   // Y8960 register read (SSG2 at A2h, OPM status, timer)
                  ~psg_n            ? (a[1:0] == 2'b10 ? d_from_psg : 8'hFF) :   // A2h only
                  ~ppi_n            ? d_from_8255     :
                  ms_any_cs               ? ms_dout   :
                  cheat_act         ? cheat_value     :   // standard .gg cheat override (memory reads)
                                    d_from_slots    ;
//  -----------------------------------------------------------------------------
//  -- Keyboard decoder
//  -----------------------------------------------------------------------------
wire [7:0] d_from_kb_raw;
wire [7:0] d_from_kb;
keyboard msx_key
(
   .reset(reset),
   .clk(clk21m),
   .ps2_key(ps2_key),
   .kb_row(ppi_out_c[3:0]),
   .kb_data(d_from_kb_raw),
   .ctrl_stop(kb_ctrl_stop),
   .kbd_addr(kbd_addr),
   .kbd_din(kbd_din),
   .kbd_we(kbd_we),
   .kbd_request(kbd_request),
   .kbd_chars(kbd_chars),
   .kbd_chars_valid(kbd_chars_valid),
   .layout(kbd_layout),
   .kana(~psg_iob[7])          // PSG port B bit 7 = 0: the KANA / CODE LED is lit
);

// Buttons past the second trigger press keys instead -- see joykey.sv.  Either
// pad can press any of them; the two are simply OR'd.
wire [7:0] joykey_mask;
joykey msx_joykey
(
   .btn   (joy0[14:12] | joy1[14:12]),
   .kb_row(ppi_out_c[3:0]),
   .mask  (joykey_mask)
);
assign d_from_kb = d_from_kb_raw & ~joykey_mask;

//  -----------------------------------------------------------------------------
//  -- Sound AY-3-8910
//  -----------------------------------------------------------------------------
wire [7:0] d_from_psg, psg_ioa, psg_iob;
// A Mega Drive pad on the port, if the menu asked for one.  joymega.sv wants
// the openMSX status order (up/down/left/right first), which is the reverse of
// the MiSTer direction bits, hence the swizzle.  Note it takes pin 8 raw: that
// line is the pad's phase clock, so the "pin 8 high releases everything" rule
// below must not be applied to it.
//
// The pad's B and C are what a Mega Drive pad puts on the MSX port's two
// triggers (phase 0 of joymega.sv), so they take joystick bits 4 and 5 -- the
// same two the plain path below uses.  That keeps fire on the same physical
// buttons whether JoyMega is on or off; wiring the pad's A to bit 4 instead
// would move fire every time the menu option is toggled.  The pad's A lands on
// bit 6 and is reachable only in JoyMega mode, which is where it exists.
wire [5:0] jm_a_dout, jm_b_dout;
joymega jm_a (.clk(clk21m), .reset(reset), .six(joymega_six), .pin8(psg_iob[4]),
              .btn({joy0[11:7], joy0[5], joy0[4], joy0[6], joy0[0], joy0[1], joy0[2], joy0[3]}),
              .dout(jm_a_dout));
joymega jm_b (.clk(clk21m), .reset(reset), .six(joymega_six), .pin8(psg_iob[5]),
              .btn({joy1[11:7], joy1[5], joy1[4], joy1[6], joy1[0], joy1[1], joy1[2], joy1[3]}),
              .dout(jm_b_dout));

wire [5:0] joy_a = joymega_en[0] ? jm_a_dout
                 : psg_iob[4]    ? 6'b111111
                 : {~joy0[5], ~joy0[4], ~joy0[0], ~joy0[1], ~joy0[2], ~joy0[3]};
wire [5:0] joy_b = joymega_en[1] ? jm_b_dout
                 : psg_iob[5]    ? 6'b111111
                 : {~joy1[5], ~joy1[4], ~joy1[0], ~joy1[1], ~joy1[2], ~joy1[3]};
// Pins 6/7 (triggers) are read as the pad gives them; the R#15 pin 6/7 outputs
// (IOB bits 0-3) are NOT applied.  On a real MSX those outputs are open-collector:
// writing 0 pulls the line low and the trigger reads "pressed".  Here the pad comes
// from USB and nothing is wired to pins 6/7, so there is nothing for the output to
// drive; openMSX does the same (its AND is under #if 0).  The earlier AND (2022) also
// had the bits crossed (pin 6 output gated trigger B).
// IF A REAL JOYSTICK PORT IS EVER WIRED (e.g. USER_IO instead of MIDI), restore it
// uncrossed -- port A: pin 6 = IOB[0] -> joy[4], pin 7 = IOB[1] -> joy[5];
// port B: IOB[2] -> joy[4], IOB[3] -> joy[5]:
//    joyA = joy_a & {psg_iob[1], psg_iob[0], 4'b1111};
//    joyB = joy_b & {psg_iob[3], psg_iob[2], 4'b1111};
// See docs/joystick_pin67_outputs.md.
wire [5:0] joyA = joy_a;
wire [5:0] joyB = joy_b;
assign psg_ioa = {cas_audio_in,1'b0, psg_iob[6] ? joyB : joyA};
wire [9:0] ay_ch_mix;

// PSG *bus strobe* generator, clocked from ce_cpu.  It needs TWO clock-enable
// edges inside the I/O window before it opens BDIR/BC1; the turbo bus guard only
// promises ONE ce_3m58_p, so on ce_3m58_p this circuit would stop emitting a
// strobe in turbo and every PSG write would be lost.  On ce_cpu it scales with
// the CPU and always fires.  The PSG *sound generator* (jt49_bus .clk_en below)
// stays on ce_3m58_p - that is what sets the pitch, and it must not move.
// jt49_bus decodes BDIR/BC1 on raw clk21m ("I/O cannot use clk_en"), so a
// shorter strobe is captured correctly.
logic u21_1_q = 1'b0;
always @(posedge clk21m,  posedge psg_n) begin
   if (psg_n)
      u21_1_q <= 1'b0;
   else if (ce_cpu)
      u21_1_q <= ~psg_n;
end

logic u21_2_q = 1'b0;
always @(posedge clk21m, posedge psg_n) begin
   if (psg_n)
      u21_2_q <= 1'b0;
   else if (ce_cpu)
      u21_2_q <= u21_1_q;
end

wire psg_e = !(!u21_2_q | ce_cpu) | psg_n;
//  Y8960 Cartridge: 7FF0h (address) / 7FF1h (data) in its slot write this PSG too.
//  jt49_bus takes BDIR/BC1 on raw clk21m, so the write strobe itself is enough.
//  Writes: A0h latches the register number, A1h writes it.  A read changes nothing
//  and only A2h answers (openMSX MSXPSG; upstream 577fff84).  The strobe came from the
//  address alone, so IN A,(A0h) latched and IN A,(A1h) wrote whatever was on the bus.
wire psg_bc   = (~psg_e & ~a[0] & (a[1] ? ~rd_n : ~wr_n)) | (y8960_ssg_mio_wr & ~a[0]);
wire psg_bdir = (~psg_e & ~a[1] & ~wr_n)                  |  y8960_ssg_mio_wr;
jt49_bus PSG
(
   .rst_n(~reset),
   .clk(clk21m),
   .clk_en(ce_3m58_p),
   .bdir(psg_bdir),
   .bc1(psg_bc),
   .din(d_from_cpu),
   .sel(0),
   .dout(d_from_psg),
   .sound(ay_ch_mix),
   .A(),
   .B(),
   .C(),
   .IOA_in(psg_ioa),
   .IOA_out(),
   .IOB_in(8'hFF),
   .IOB_out(psg_iob)
);

//  -----------------------------------------------------------------------------
//  -- RTC
//  -----------------------------------------------------------------------------
wire [7:0] d_from_rtc;
rtc rtc
(
   .clk21m(clk21m),
   .reset(reset),
   .setup(reset),
   .rt(rtc_time),
   .clkena(ce_10hz),
   .req(req & rtc_en),
   .ack(),
   .wrt(~wr_n),
   .adr(a),
   .dbi(d_from_rtc),
   .dbo(d_from_cpu),
   .nv_adr(rtc_nv_addr),
   .nv_we(rtc_nv_we),
   .nv_dbo(rtc_nv_din),
   .nv_dbi(rtc_nv_dout),
   .mem_dirty(rtc_mem_dirty)
);

//  -----------------------------------------------------------------------------
//  -- Video
//  -----------------------------------------------------------------------------
wire       VRAM_we_lo_vdp, VRAM_we_hi_vdp, vdp18, vdp ;
wire       vdp_int_n;
wire       midi_int_n;   // MSX-MIDI: timer / RxRDY, active low
wire [7:0] d_to_cpu_vdp;

assign vdp18          = bios_config.MSX_typ == MSX1;
assign vdp            = bios_config.MSX_typ == MSX2;

`ifndef MSX_V9968
//CPU access
assign d_to_cpu_vdp   = vdp18 ? d_from_vdp18                : d_from_vdp;
assign vdp_int_n      = vdp18 ? int_n_vdp18                 : int_n_vdp;

//Video access
assign R              = vdp18 ? R_vdp18                     : {R_vdp,R_vdp[5:4]};
assign G              = vdp18 ? G_vdp18                     : {G_vdp,G_vdp[5:4]};
assign B              = vdp18 ? B_vdp18                     : {B_vdp,B_vdp[5:4]};
assign HS             = vdp18 ? ~HS_n_vdp18                 : ~HS_n_vdp;
assign VS             = vdp18 ? ~VS_n_vdp18                 : ~VS_n_vdp;
assign DE             = vdp18 ? DE_vdp18                    : DE_vdp;
assign hblank         = vdp18 ? hblank_vdp18                : hblank_vdp_cor;
assign vblank         = vdp18 ? vblank_vdp18                : vblank_vdp;
assign ce_pix         = vdp18 ? ce_5m39_n                   : ~DHClk_vdp;

logic hblank_vdp_cor;
always @(posedge clk21m) begin
   if (hblank_vdp)
      hblank_vdp_cor <= 1'b1;
   else 
      if (DHClk_vdp & DLClk_vdp)
         hblank_vdp_cor <= 1'b0;
end
`else
//  V9968 build: the V9968 for every machine type, MSX1 included (no TMS9918 in this
//  build).  CPU data and interrupt are read in clk21m; video leaves in clk_vdp.
logic v99_int_n_21 = 1'b1;
assign d_to_cpu_vdp   = v99_rdata;
assign vdp_int_n      = v99_int_n_21;
`ifndef V99_MUT_NOINT
always @(posedge clk21m) v99_int_n_21 <= v99_int_n;
`endif  // V99_MUT_NOINT: negative control (sim/fullsys/vprobe), the interrupt never arrives

//  The V9968's video (clk_vdp, 31.4 kHz, 800x480 active, a pixel every 2 clocks).
//  Its syncs are active low; hblank = no DE on the line so far / after, vblank = a
//  line with no DE at all (registered at each hsync).
wire        v99_hs, v99_vs, v99_de;
wire  [7:0] v99_r, v99_g, v99_b;
logic       v99_ce = 1'b0, v99_line_de = 1'b0, v99_vb = 1'b1, v99_hs_q = 1'b1;
always @(posedge clk_vdp) begin
   v99_ce   <= ~v99_ce;
   v99_hs_q <= v99_hs;
   if (v99_de) v99_line_de <= 1'b1;
   if (v99_hs_q && !v99_hs) begin               // hsync falls: a line ended
      v99_vb      <= ~v99_line_de;
      v99_line_de <= 1'b0;
   end
end

assign R      = v99_r;
assign G      = v99_g;
assign B      = v99_b;
assign HS     = ~v99_hs;
assign VS     = ~v99_vs;
assign DE     = v99_de;
assign hblank = ~v99_de & ~v99_vb;
assign vblank = v99_vb;
assign ce_pix = v99_ce;
assign v99_video = 1'b1;
`endif


`ifndef MSX_V9968
//VRAM access
assign VRAM_address   = vdp18 ? {2'b00, VRAM_address_vdp18} : VRAM_address_vdp[15:0];
assign VRAM_we_lo     = vdp18 ? VRAM_we_vdp18               : VRAM_we_lo_vdp;
assign VRAM_we_hi     = vdp18 ? 1'b0                        : VRAM_we_hi_vdp;
assign VRAM_do        = vdp18 ? VRAM_do_vdp18               : VRAM_do_vdp;

// No DLClk gate: VRAM_we_n_vdp is only ever low for the two cycles after a
// grant, with address and data held, so ungated it writes the same byte twice
// -- harmless.  Gated, it dropped every write the command engine issues from
// its DOTSTATE "01" access slots (the DLClk=0 half of the dot) while the ACK
// still toggled: commands completed having written nothing.
assign VRAM_we_lo_vdp = ~VRAM_we_n_vdp & ~VRAM_address_vdp[16];
assign VRAM_we_hi_vdp = ~VRAM_we_n_vdp &  VRAM_address_vdp[16];
`endif

logic iack;
always @(posedge clk21m) begin
   if (reset) iack <= 0;
   else begin
      if (iorq_n  & mreq_n)
         iack <= 0;
      else
         if (req)
            iack <= 1;
   end
end
// vdp_hold (turbo only) defers this one-shot so two consecutive CPU VDP-port
// accesses can never land closer than one VRAM slot.  Zero at stock speed.
wire req = ~((iorq_n & mreq_n) | (wr_n & rd_n) | iack | vdp_hold);

`ifndef MSX_V9968
wire        int_n_vdp18;
wire  [7:0] d_from_vdp18;
wire  [7:0] R_vdp18, G_vdp18, B_vdp18;
wire        HS_n_vdp18, VS_n_vdp18, DE_vdp18, DLClk_vdp18, hblank_vdp18, vblank_vdp18, Blank_vdp18;
wire [13:0] VRAM_address_vdp18;
wire  [7:0] VRAM_do_vdp18;
wire        VRAM_we_vdp18;
vdp18_core #(.compat_rgb_g(0)) vdp_vdp18
(
   .clk_i(clk21m),
   .clk_en_10m7_i(ce_10m7_p),
   .reset_n_i(~reset),
   .csr_n_i(~(vdp_en & vdp18) | rd_n),
   .csw_n_i(~(vdp_en & vdp18) | wr_n),
   .mode_i(a[0]),
   .cd_i(d_from_cpu),
   .cd_o(d_from_vdp18),
   .int_n_o(int_n_vdp18),
   .vram_we_o(VRAM_we_vdp18),
   .vram_a_o(VRAM_address_vdp18),
   .vram_d_o(VRAM_do_vdp18),
   .vram_d_i(VRAM_di_lo),
   .border_i(msxConfig.border),
   .rgb_r_o(R_vdp18),
   .rgb_g_o(G_vdp18),
   .rgb_b_o(B_vdp18),
   .hsync_n_o(HS_n_vdp18),
   .vsync_n_o(VS_n_vdp18),
   .hblank_o(hblank_vdp18),
   .vblank_o(vblank_vdp18),
   .blank_n_o(DE_vdp18),
   .is_pal_i(msxConfig.video_mode == PAL)
);

wire        int_n_vdp;
wire  [7:0] d_from_vdp;
wire  [5:0] R_vdp, G_vdp, B_vdp;
wire        HS_n_vdp, VS_n_vdp, DE_vdp, DLClk_vdp, DHClk_vdp, Blank_vdp, hblank_vdp, vblank_vdp;
wire [16:0] VRAM_address_vdp;
wire  [7:0] VRAM_do_vdp;
wire        VRAM_we_n_vdp;
vdp vdp_vdp 
(
   .CLK21M(clk21m),
   .RESET(reset),
   .REQ(req & vdp_en & vdp),
   .ACK(),
   .WRT(~wr_n),
   .ADR(a),
   .DBI(d_from_vdp),
   .DBO(d_from_cpu),
   .INT_N(int_n_vdp),
   .PRAMOE_N(),
   .PRAMWE_N(VRAM_we_n_vdp),
   .PRAMADR(VRAM_address_vdp),
   .PRAMDBI({VRAM_di_hi, VRAM_di_lo}),
   .PRAMDBO(VRAM_do_vdp),
   .VDPSPEEDMODE(0),
   .CENTERYJK_R25_N(0),
   .PVIDEOR(R_vdp),
   .PVIDEOG(G_vdp),
   .PVIDEOB(B_vdp),
   .PVIDEODE(DE_vdp),
   .BLANK_O(Blank_vdp),
   .HBLANK(hblank_vdp),
   .VBLANK(vblank_vdp),
   .PVIDEOHS_N(HS_n_vdp),
   .PVIDEOVS_N(VS_n_vdp),
   .PVIDEOCS_N(),
   .PVIDEODHCLK(DHClk_vdp),
   .PVIDEODLCLK(DLClk_vdp),
   .DISPRESO(/*msxConfig.scandoubler*/ 0),
   .LEGACY_VGA(1),
   .RATIOMODE(3'b000),
   .NTSC_PAL_TYPE(msxConfig.video_mode == AUTO),
   .FORCED_V_MODE(msxConfig.video_mode == PAL),
   .BORDER(msxConfig.border),
   .VDP_ID(5'b00000 | msxConfig.vdp_id << 1)
);
`else
//  The V9968 (rtl/video/v9968) and the CPU bus adapter.  Its reset comes from
//  v9968_link (released on a fixed TDM cycle so its VRAM requests line up with the
//  V slot); the core reset holds the link.  Geo3D shares the host bus (below).
wire        v99_busy;
wire  [2:0] v99_bus_address;
wire        v99_bus_ioreq, v99_bus_write, v99_bus_valid, v99_bus_ready, v99_bus_rdata_en;
wire  [7:0] v99_bus_wdata, v99_bus_rdata;
//  The spacing pacer must gate the START of the transaction, not only the end of the CPU's
//  cycle (2026-11-05).  The adapter starts on the strobe's first edge, and the pacer only
//  held the CPU by WAIT after that, so the write was already in the V9968 while the CPU
//  waited out the gap: an R800 OTIR delivered its first two bytes ~1 us apart and the
//  rest 8.66 us apart.  WBML's lf_draw sends the 8 LFMC mask bytes that way without a TR
//  wait; the V9968 overwrote the second with the third... and the command never ended
//  (board: S#2 = 8Dh, lf_draw.ce spinning at 01EBh).  The V9938 path takes its request at
//  the grant, so it never had this.  Spaced ports (98h-9Bh) start once vdp_grant is up;
//  with no gap (stock T80) the grant comes one clk21m after the strobe.
wire        v99_io_cyc = vdp_en & (~rd_n | ~wr_n) & (~vdp_bus | vdp_grant);
v9968_bus v99_bus (
   .clk21m(clk21m), .clk_vdp(clk_vdp), .reset_n(v99_reset_n),
   .io_cyc(v99_io_cyc), .io_wr(~wr_n), .io_a(a[2:0]), .io_d(d_from_cpu),
   .rdata(v99_rdata), .busy(v99_busy), .done(v99_done), .late_cnt(v99_late_cnt),
   .bus_address(v99_bus_address), .bus_ioreq(v99_bus_ioreq), .bus_write(v99_bus_write),
   .bus_valid(v99_bus_valid), .bus_ready(v99_bus_ready), .bus_wdata(v99_bus_wdata),
   .bus_rdata(v99_bus_rdata), .bus_rdata_en(v99_bus_rdata_en)
);
logic [1:0] v99_scanline_v = 2'd0;           // OSD setting, re-registered on clk_vdp
always @(posedge clk_vdp) v99_scanline_v <= v99_scanline;
logic       v99_cmd_v9938_v = 1'b0;          // OSD setting, re-registered on clk_vdp
always @(posedge clk_vdp) v99_cmd_v9938_v <= v99_cmd_v9938;
//  Geo3D fill (OSD "Geo3D fill"): one-row HMMV instead of LINE for flat faces, only while the
//  V9968 is in SCREEN 8 (G7, 1 byte per pixel: {M5,M4,M3,M2,M1} = 11100); the engine also
//  requires LOP = IMP. Elsewhere LINE stays (in 2-pixel/byte modes HMMV cannot start or end
//  on an odd pixel).
logic       v99_geo_hmmv_v = 1'b0;
wire  [4:0] v99_screen_mode;
`ifndef V9968_UPSTREAM
always @(posedge clk_vdp) v99_geo_hmmv_v <= v99_geo_hmmv & (v99_screen_mode == 5'b11100);
`endif
wire [95:0] v99_cmd_wait;
v9968_cmdwait v99_cmdwait (.v9938(v99_cmd_v9938_v), .cmd_wait(v99_cmd_wait));
//  Geo3D (rtl/video/geo3d, MIT, Alex Moncks): ports 9Dh / 9Fh of the same host bus.  Its
//  accesses never reach the V9968 (bus_valid gated); ready / read data come from whichever
//  side owns the port.  The engine writes the V9968 command registers through ext_cmd_*.
wire        geo_hit, geo_ready, geo_rdata_en, geo_cmd_wr, geo_busy;
wire  [7:0] geo_rdata, geo_cmd_data;
wire  [5:0] geo_cmd_num;
wire        vdp_bus_ready, vdp_bus_rdata_en, vdp_ext_ce;
wire  [7:0] vdp_bus_rdata;
geo3d_bus #(.PORT_INDEX(3'd5), .PORT_DATA(3'd7)) u_geo3d (
   .clk(clk_vdp), .clk_eng(clk_geo), .reset_n(v99_reset_n),
   .bus_address(v99_bus_address), .bus_ioreq(v99_bus_ioreq), .bus_write(v99_bus_write),
   .bus_valid(v99_bus_valid), .bus_wdata(v99_bus_wdata),
   .hit(geo_hit), .bus_ready(geo_ready), .bus_rdata(geo_rdata), .bus_rdata_en(geo_rdata_en),
   .cmd_wr(geo_cmd_wr), .cmd_num(geo_cmd_num), .cmd_data(geo_cmd_data), .cmd_ce(vdp_ext_ce),
   .fill_hmmv(v99_geo_hmmv_v),
   .run_busy(geo_busy)
);
assign v99_bus_ready    = geo_hit ? geo_ready : vdp_bus_ready;
assign v99_bus_rdata_en = geo_rdata_en | vdp_bus_rdata_en;
assign v99_bus_rdata    = geo_rdata_en ? geo_rdata : vdp_bus_rdata;
vdp v9968 (
   .reset_n(v99_reset_n), .clk(clk_vdp), .initial_busy(1'b0),
   .bus_address(v99_bus_address), .bus_ioreq(v99_bus_ioreq), .bus_write(v99_bus_write),
   .bus_valid(v99_bus_valid & ~geo_hit), .bus_ready(vdp_bus_ready), .bus_wdata(v99_bus_wdata),
   .bus_rdata(vdp_bus_rdata), .bus_rdata_en(vdp_bus_rdata_en),
   .int_n(v99_int_n),
   .vram_address(v99_vram_address), .vram_write(v99_vram_write), .vram_valid(v99_vram_valid),
   .vram_wdata(v99_vram_wdata), .vram_wdata_mask(v99_vram_wdata_mask),
   .vram_rdata(v99_vram_rdata), .vram_rdata_en(v99_vram_rdata_en), .vram_refresh(),
   .display_hs(v99_hs), .display_vs(v99_vs), .display_en(v99_de),
   .display_r(v99_r), .display_g(v99_g), .display_b(v99_b),
   .force_highspeed(1'b0),
   .screen_mode(v99_screen_mode),
`ifndef V99_MUT_NOGEO_CMD
   .ext_cmd_wr(geo_cmd_wr), .ext_cmd_num(geo_cmd_num), .ext_cmd_data(geo_cmd_data), .ext_cmd_fill_span(1'b0), .ext_cmd_ce(vdp_ext_ce),
`else   // negative control (sim/fullsys/vprobe phase 6): the engine's command writes never arrive
   .ext_cmd_wr(1'b0), .ext_cmd_num(6'd0), .ext_cmd_data(8'd0), .ext_cmd_fill_span(1'b0), .ext_cmd_ce(vdp_ext_ce),
`endif
   .scanline_level(v99_scanline_v), .cmd_wait(v99_cmd_wait),
   .button(2'b00),
   .pulse0(), .pulse1(), .pulse2(), .pulse3(), .pulse4(), .pulse5(), .pulse6(), .pulse7()
);
`endif

//  DEBUG (MSX1.qsf VERILOG_MACRO, on by default): the JTAG diagnostic rings.  Off, they
//  are not built (evt_trace: ~330 ALM + 80 M10K, vdp_regprobe: ~170 ALM + 10 M10K in the
//  V9968 build) and the overlay's VDP-register rows read 0.
`ifdef DEBUG
//  Time-ordered event recorder for the nested-interrupt stack runaway (JTAG,
//  tools/dump_evtrace.tcl).  See rtl/evt_trace.sv.
evt_trace u_evtrace
(
   .clk(clk21m), .reset(reset), .pause(msx_pause),
   .pc(t80_reg[79:64]), .pc_bus(a), .sp(t80_reg[63:48]), .iff1(t80_reg[210]),
   .use_nz(use_nz), .vdp_int_n(vdp_int_n), .ms_int_n(ms_int_n),
   .mreq_n(mreq_n), .m1_n(m1_n), .iorq_n(iorq_n), .rd_n(rd_n), .wr_n(wr_n),
   .a_lo(a[7:0]), .d_wr(d_from_cpu), .d_rd(d_to_cpu)
);

vdp_regprobe u_regprobe (
   .clk(clk21m), .reset(reset),
   .a(a), .din(d_from_cpu),
   .wr_n(wr_n), .rd_n(rd_n), .iorq_n(iorq_n), .m1_n(m1_n),
   .vdp_en(vdp_en), .vblank(vblank), .hblank(hblank),
   .msx_pause(probe_freeze),
   .p_r2(probe_r2), .p_r23(probe_r23), .p_r0(probe_r0), .p_r1(probe_r1), .p_r9(probe_r9), .p_r19(probe_r19), .p_frame(probe_frame)
);
`else
assign probe_r2 = '0; assign probe_r23 = '0; assign probe_r0 = '0; assign probe_r1 = '0;
assign probe_r9 = '0; assign probe_r19 = '0; assign probe_frame = '0;
`endif

`ifndef MSX_V9968
wire [15:0] VRAM_address;
wire  [7:0] VRAM_do, VRAM_di_lo, VRAM_di_hi;
wire        VRAM_we_lo, VRAM_we_hi;
spram #(.addr_width(16),.mem_name("VRA2")) vram_lo
(
   .clock(clk21m),
   .address(VRAM_address),
   .wren(VRAM_we_lo),
   .data(VRAM_do),
   .q(VRAM_di_lo)
);
spram #(.addr_width(16),.mem_name("VRA3")) vram_hi
(
   .clock(clk21m),
   .address(VRAM_address),
   .wren(VRAM_we_hi),
   .data(VRAM_do),
   .q(VRAM_di_hi)
);
`else
//  V9968 build: no BRAM VRAM (the V9968's VRAM is in SDRAM)
`endif

wire         [7:0] d_from_slots;
wire signed [15:0] cart_sound;
msx_slots msx_slots
(
   .clk(clk21m),
   .clk_en(ce_3m58_p),      // audio / chip rate - NEVER changes
   .clk_en_cpu(ce_cpu),   // CPU rate - PSG bus strobe + FDC (see msx_slots.sv)
   .reset(reset),
   .cpu_addr(a),
   .cpu_din(d_from_slots),  
   .cpu_dout(d_from_cpu),
   .cpu_iorq(~iorq_n),
   .cpu_m1(~m1_n),
   .cpu_mreq(~mreq_n),
   .cpu_rd(~rd_n),
   .cpu_wr(~wr_n),
   .sound(cart_sound),
   .slow_dev(slow_dev),
   //  mfrsd.sv:231 -- high for exactly the SD-card data read window
   //  (sd_card_en & cpu_mreq & cpu_rd).  Named "debug_" there but it is the
   //  only signal that identifies the cycle the SD pacer has to hold.
   .sd_hold(sd_hold),
   .sd_ready(sd_ready),
   .cpu_turbo(cpu_paced),
   .opll_pace_n(opll_pace_n),
   .opll_vol(opll_vol),
   .scc_vol(scc_vol),
   .scc_en(scc_en),
   .scc_ch_en(scc_ch_en),
   .opll_mute(opll_mute),
   .ram_addr(ram_addr),
   .ram_din(ram_din),
   .ram_rnw(ram_rnw),
   .ram_dout(ram_dout),
   .sdram_ce(sdram_ce),
   .bram_ce(bram_ce),
   .sdram_size(sdram_size),
   .flash_addr(flash_addr),
   .flash_din(flash_din),
   .flash_req(flash_req),
   .flash_ready(flash_ready),
   .flash_done(flash_ready),
   .slot_layout(slot_layout),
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
   .active_slot(slot),
   .lookup_RAM(lookup_RAM),
   .lookup_SRAM(lookup_SRAM),
   .bios_config(bios_config),
   .cart_device(cart_device),
   .msx_device(msx_device),
   .msx_dev_ref_ram(msx_dev_ref_ram),
   .selected_mapper(selected_mapper),
   .sd_tx(sd_tx),
   .sd_rx(sd_rx),
   .d_to_sd(d_to_sd),
   .d_from_sd(d_from_sd),
   .flash16x_active(flash16x_active),
   .flash16x_base(flash16x_base),
   .flash16x_size(flash16x_size),
   .flash16x_prog_we(flash16x_prog_we),
   .flash16x_prog_addr(flash16x_prog_addr),
   .flash16x_prog_data(flash16x_prog_data),
   .msx_turbo_req(msx_turbo_req),
   .main_rom0(tr_main_rom0),
   //  MSX-MIDI.  These were added to msx_slots by e6e7e1c and never connected
   //  here, and this instance has no `.*` to cover for that: `midi_int_n` was
   //  therefore an undriven wire, which Quartus ties to GND -- INT asserted for
   //  ever, so the machine hung at its first EI, and midi_tx sat low on
   //  UART_TXD and USER_OUT.  Simulation could not see it (the MIDI benches
   //  drive dev_midi directly) and -Wno-UNDRIVEN hid it from the lint.
   .midi_int_n(midi_int_n),
   .midi_rx(midi_rx),
   .midi_tx(midi_tx),
   .midi_io_en(msxConfig.midi_io_en),
   .y8960_l(y8960_l),
   .y8960_r(y8960_r),
   .y8960_irq(y8960_irq),
   .y8960_io_en(y8960_io_en),
   .y8960_opl2_sel(y8960_opl2_sel),
   .y8960_pcm_io(~turbor_en),
   .y8960_pcm(y8960_pcm),
   .y8960_dout_io(y8960_dout_io),
   .y8960_present(y8960_present),
   .y8960_ssg_mio_wr(y8960_ssg_mio_wr),
   .y8960_opl2_mio_wr(y8960_opl2_mio_wr),
   .y8960_vol_ssg(y8960_vol_ssg),
   .y8960_vol_opl2(y8960_vol_opl2)
);

//  -----------------------------------------------------------------------------
//  -- MSX turbo R features (OSD): S1990 CPU switch + BIOS CHGCPU/GETCPU overlay,
//  -- E6h timer, A4h/A5h PCM, A7h pause key.  See rtl/peripheral/turbor/turbor.sv.
//  -----------------------------------------------------------------------------
//  tr_r800 selects the CPU (cpuswap_ctl above); the OSD sets it through set_stb,
//  which works with the turbo R features Off too (only the ports need them On).
logic tr_iow_q = 1'b0;
always @(posedge clk21m) tr_iow_q <= ~iorq_n & ~wr_n & m1_n;
wire  tr_iowr_stb = ~iorq_n & ~wr_n & m1_n & ~tr_iow_q;
wire  tr_dram, tr_pause_led, tr_turbo_led;
//  The player reads the caller's A/HL/BC out of whichever core owns the bus.
wire [211:0] cpu_reg_active = use_nz ? nz_xreg : t80_reg_t80;
turbor turbor
(
   .clk(clk21m),
   .reset(reset),
   .en(turbor_en),
   .ce_3m58(ce_3m58_p),
   .a(a),
   .din(d_from_cpu),
   .mreq_n(mreq_n),
   .iorq_n(iorq_n),
   .rd_n(rd_n),
   .m1_n(m1_n),
   .iowr_stb(tr_iowr_stb),
   .main_rom0(tr_main_rom0),
   .mem_ov(tr_mem_ov),
   .io_sel(tr_io_sel),
   .dout(tr_dout),
   .real_chgcpu(1'b1),        // turbor_en is only set for a turbo R pack: its own CHGCPU
   .set_stb(r800_set_stb),
   .set_r800(r800_set),
   .r800(tr_r800),
   .dram(tr_dram),
   .cpu_reg(cpu_reg_active),
   .ctrl_stop(kb_ctrl_stop),
   .pace_n(wait_core_n),
   .d_to_cpu(d_to_cpu),
   .pcm_busy(tr_pcm_busy),
   .pcm_bus_own(tr_pcm_bus),
   .pcm_a(tr_pcm_a),
   .pcm_mreq_n(tr_pcm_mreq_n),
   .pcm_rd_n(tr_pcm_rd_n),
   .pcm_dac(tr_pcm_dac),
   .mute_all(tr_mute_all),
   .ps2_key(ps2_key),
   .hw_pause(turbor_pause),
   .pause_led(tr_pause_led),
   .turbo_led(tr_turbo_led)
);


// =============================================================================
// MoonSound (YMF278B OPL4)
// clk_sdram is the master: 128.863620 MHz on the sdram128 branch (rtl/pll/pll_0002.v;
// it was 85.909 MHz).  Everything MoonSound derives from the clock takes it from
// SDRAM_HZ below -- the PCM frame (CLK_HZ) and the OPL3 divider.
// OPL3 clock: clk_sdram / OPL3_DIV = 14318182 Hz (/9 here, /6 at 85.909 MHz).
// PCM sample memory: connected to SDRAM ch4 via request/valid bridge
// =============================================================================
localparam int SDRAM_HZ = 128863620;   // must match the PLL's outclk_0
localparam int OPL3_HZ  = 14318182;
localparam int OPL3_DIV = (SDRAM_HZ + OPL3_HZ / 2) / OPL3_HZ;

// ─── OPL3 clock divider (clk_sdram / OPL3_DIV) ─────────────────────────────
//  It was a fixed /6, which at 128.86 MHz ran the OPL3 at 21.48 MHz: FM pitch,
//  sample rate and timers 1.5x (found 2026-10-13, measured in sim/fullsys).  An
//  odd divisor gives a 4/5 duty; the OPL3 core uses rising edges only (its
//  negedges are asynchronous resets).
logic [3:0] opl3_clk_div = 4'd0;
logic       clk_opl3 = 1'b0;
always_ff @(posedge clk_sdram) begin
    opl3_clk_div <= (opl3_clk_div == 4'(OPL3_DIV - 1)) ? 4'd0 : opl3_clk_div + 4'd1;
    clk_opl3     <= (opl3_clk_div <  4'(OPL3_DIV / 2));
end

// ─── CDC: CPU (clk21m) → ymf278b_top (clk_sdram) ───────────────────────────
// Toggle-synchronizer fires on the FALLING EDGE of wr_n only (once per CPU write).
// wr_n stays low for ~6 clk21m cycles (one T-state at 3.58 MHz on 21.47 MHz clock);
// firing every cycle would toggle ms_req_toggle 6×=even→CDC sees no net change→write dropped.
logic [7:0] ms_io_port_lat, ms_io_data_lat;
logic       ms_req_toggle;
logic       ms_rd_toggle;
logic [2:0] ms_req_sync;
logic [2:0] ms_rd_sync;
logic       ms_wr_n_prev;
logic       ms_rd_n_prev;
logic [7:0] ms_io_dout_lat;
// ── MoonSound I/O flow-control (WAIT_n handshake) ──────────────────────────
// The MSX VGM driver writes the YMF278 with fixed inter-write delays (no BUSY
// poll). When those writes come faster than our CDC+chip can absorb, accesses
// race and a write gets lost → the player hangs (confirmed: adding per-op delay
// on the player side avoids it).  Real MoonSound throttles the CPU via BUSY;
// re-create that: hold WAIT_n during a MoonSound I/O access until the chip acks.
logic       ms_ack_toggle = 1'b0;   // clk_sdram: flips on every ms_io_ack
logic [2:0] ms_ack_sync;            // clk21m: 3-FF sync of ms_ack_toggle
logic       ms_io_pending;          // clk21m: a MoonSound I/O is in flight → assert wait
logic [11:0] ms_wait_cnt;           // safety timeout so a lost ack can't hang the CPU.
                                    // MUST comfortably exceed the worst legitimate ack delay
                                    // (deferred mem-write ack = MEM_WRITE_DELAY(12µs) + engine
                                    // cpu-mem op under playback contention).  A PREMATURE timeout
                                    // releases the CPU while the op is still in flight → the next
                                    // I/O overlaps it → ack-toggle desync / latch corruption.
                                    // 4000 clk21m ≈ 186µs: ~15× the normal worst case.
logic [7:0] ms_status_hold = 8'h00; // clk21m: FM status frozen at the read's start edge, so a
                                    // read-consumed bit (NEW2 one-shot 0x02) is still present when
                                    // the T80 latches the byte at T3 (~700-980 ns later).

always_ff @(posedge clk21m) begin
    ms_wr_n_prev <= wr_n;
    ms_rd_n_prev <= rd_n;
    ms_ack_sync  <= {ms_ack_sync[1:0], ms_ack_toggle};
    if (reset) begin
        ms_req_toggle <= 1'b0;
        ms_rd_toggle  <= 1'b0;
        ms_wr_n_prev  <= 1'b1;
        ms_rd_n_prev  <= 1'b1;
        ms_io_pending <= 1'b0;
    end else begin
        if ((ms_any_cs | ma_mio) & ~wr_n & ms_wr_n_prev) begin
            // Falling edge of wr_n
            ms_io_port_lat <= ms_port;
            ms_io_data_lat <= d_from_cpu;
            ms_req_toggle  <= ~ms_req_toggle;
            ms_io_pending  <= 1'b1;        // hold CPU until this write is accepted
            ms_wait_cnt    <= 12'd4000;
        end
        if (ms_any_cs & ~rd_n & ms_rd_n_prev) begin
            if (ms_st_cs) begin
                // FM STATUS read (0xC4/0xC6): served DIRECTLY from the
                // continuously-synced status byte — no bridge round trip, no
                // WAIT, no request/response pairing to corrupt.  The IRQ
                // handler's status read is the one access that must NEVER
                // return stale data (a single stale bit6=0 sends vgmplay
                // down its no-EI OldHook exit = interrupts silently die).
                // Freeze the byte the CPU will latch. The notify below consumes the
                // NEW2 one-shot 0x02, and that clear comes back through the CDC in
                // ~130-240 ns — but the T80 samples IN data only at T3, ~700-980 ns
                // after rd_n falls.  Serving the LIVE status would hand the CPU the
                // post-consume 0x00, so a detect that requires "0x02 then 0x00"
                // (GoFigure gate 2: OUT C6,05 / OUT C7,03 / IN C4 / CP 2) always
                // failed.  Latching here matches real-chip read semantics.
                ms_status_hold <= ms_status_s2;
                ms_strd_toggle <= ~ms_strd_toggle;   // notify: consume NEW2 one-shot
            end else begin
                // Falling edge of rd_n — bridge read (wave ports + FM data port)
                ms_io_port_lat <= ms_port;
                ms_rd_toggle   <= ~ms_rd_toggle;
                ms_io_pending  <= 1'b1;    // hold CPU until read data is ready
                ms_wait_cnt    <= 12'd4000;
            end
        end
        // Release the wait when the chip acks (one access in flight at a time,
        // since the CPU is held), or after the safety timeout.
        if (ms_io_pending) begin
            if (ms_ack_sync[2] ^ ms_ack_sync[1]) ms_io_pending <= 1'b0;
            else if (ms_wait_cnt == 12'd0)        ms_io_pending <= 1'b0;
            else                                 ms_wait_cnt   <= ms_wait_cnt - 12'd1;
        end
    end
end

always_ff @(posedge clk_sdram) begin
    ms_req_sync <= {ms_req_sync[1:0], ms_req_toggle};
    ms_rd_sync  <= {ms_rd_sync[1:0],  ms_rd_toggle};
    
    // Latch the returned data from the MoonSound core when io_ack pulses
    if (ms_io_ack) begin
        ms_io_dout_lat <= ms_io_dout_raw;
        ms_ack_toggle  <= ~ms_ack_toggle;   // signal completion back to clk21m wait logic
    end
end

wire ms_io_wr_sdram = ms_req_sync[2] ^ ms_req_sync[1];
wire ms_io_rd_sdram = ms_rd_sync[2]  ^ ms_rd_sync[1];

// (slot-0 multi-probe removed — root cause found; see note further down.)
// ms_mem_addr / ms_mem_rd_valid are declared after the bridge below.
// REPURPOSED → ch4 READ-ADDRESS trace" further down.

// Direct FM-status path: continuous CDC of the live status byte into clk21m
// (bits change slowly; the handler cares about bit6 only), plus the
// status-read notification toggle into clk_sdram.
(* preserve *) reg [7:0] ms_status_s1, ms_status_s2;
always @(posedge clk21m) begin
    ms_status_s1 <= ms_status_export;
    ms_status_s2 <= ms_status_s1;
end
logic       ms_strd_toggle = 1'b0;
logic [2:0] ms_strd_sync;
always_ff @(posedge clk_sdram) ms_strd_sync <= {ms_strd_sync[1:0], ms_strd_toggle};
wire ms_status_rd_notify = ms_strd_sync[2] ^ ms_strd_sync[1];
wire [7:0] ms_status_export;

// ─── PCM memory ↔ SDRAM ch4 bridge (read + write) ───────────────────────────
// ymf278b_top outputs mem_addr[21:0] + mem_rd_req/mem_wr_req in clk_sdram domain.
// SDRAM ch4 uses edge-triggered req → ready handshake in clk_sdram domain.
wire [21:0] ms_mem_addr;
wire        ms_mem_rd_req;
wire        ms_mem_wr_req;
wire  [7:0] ms_mem_wr_data;

// The ch4 read-integrity canary that used to share this bridge is removed: it
// took the bridge in the cycle after it saw the engine idle, so an engine read
// request rising in that same cycle was masked and never answered (opl4_scratch
// lprobe, DESIGN.md section 9).  The engine drives the bridge directly.
wire [21:0] br_addr   = ms_mem_addr;
wire        br_rd_req = ms_mem_rd_req;
wire        br_wr_req = ms_mem_wr_req;

// Address: add PCM ROM base offset (set by memory_upload when loading yrw801.rom)
assign pcm_sdram_addr = pcm_rom_base + {5'd0, br_addr};
assign dbg_pcm_base_set = (pcm_rom_base != 27'h1800000);

// Read/Write bridge → SDRAM ch4
// SDRAM controller uses edge detection: ch4_req & ~ch4_req_1
// So pcm_sdram_req must stay HIGH long enough for the edge to be captured.
// State machine:
//   0: IDLE — wait for rising edge of ms_mem_rd_req or ms_mem_wr_req
//   1: ACTIVE — hold pcm_sdram_req HIGH, wait for ch4_ready to drop (req accepted)
//   2: WAIT — keep req HIGH (SDRAM is processing), wait for ch4_ready to rise (data ready)
//   3: DONE — deassert req, signal valid for 1 cycle
logic [1:0] pcm_state;
logic pcm_is_write;
logic br_rd_req_prev;
assign pcm_sdram_req = (pcm_state == 2'd1) || (pcm_state == 2'd2);
assign pcm_sdram_rnw = ~pcm_is_write;
assign pcm_sdram_din = ms_mem_wr_data;

always_ff @(posedge clk_sdram) begin
    if (reset) begin
        pcm_state <= 2'd0;
        pcm_is_write <= 1'b0;
        br_rd_req_prev <= 1'b0;
    end else begin
        br_rd_req_prev <= br_rd_req;
        case (pcm_state)
            2'd0: begin // IDLE — detect rising edge of read request
                if (br_rd_req && !br_rd_req_prev) begin
                    pcm_is_write <= 1'b0;
                    pcm_state <= 2'd1;
                end else if (br_wr_req) begin
                    pcm_is_write <= 1'b1;
                    pcm_state <= 2'd1;
                end
            end
            2'd1: begin // ACTIVE — req is HIGH, wait for SDRAM to accept (ready drops)
                if (!pcm_sdram_ready) pcm_state <= 2'd2;
            end
            2'd2: begin // WAIT — req still HIGH, wait for SDRAM to complete (ready rises)
                if (pcm_sdram_ready) pcm_state <= 2'd3;
            end
            2'd3: begin // DONE — deassert req, valid for 1 cycle
                pcm_state <= 2'd0;
            end
        endcase
    end
end

wire  [7:0] ms_mem_rd_data  = pcm_sdram_dout;
wire [15:0] ms_mem_rd_data16 = pcm_sdram_dout16;
wire        ms_mem_rd_valid = (pcm_state == 2'd3) && !pcm_is_write;
wire        ms_mem_busy     = (pcm_state != 2'd0);

// ─── slot-0 multi-probe REMOVED ────────────────────────────────────────────
// The 96-bit MPRB capture BRAM found the root cause (stale-pos loud read during
// the wave-change release window) and is no longer needed.  Removed so the build
// fits with systemRAM back at addr_width(18) (no M10K headroom).  Engine taps
// dbg_slot0_* remain exposed but unconnected at the ymf278b_top instance.

// ─── ch4 header-read integrity CHECKER (register-only, no BRAM) ─────────────
// The 122->123 onset glitch ("찍") happens ONLY on a NEW wave (= a header
// fetch); replay (no fetch) is clean — and the engine is sim-proven bit-exact.
// Suspect: the REAL SDRAM returns corrupt header bytes during the fetch (which
// coincides with the CPU register-write burst = ch2 contention).  This checker
// compares each ch4 read of wave-123's header words (@0x5C4..0x5CE) to their
// KNOWN yrw801.rom values and counts mismatches.  No BRAM (the CH4LOG BRAM at
// 96% M10K broke SDRAM_DQ IOB packing → flaky RAM → FDD/MFRSD dead).  Result on
// the debug overlay via dbg_env_min: GREEN(0)=header reads clean, RED(>0)=ch4
// read corruption under load = root cause confirmed.  Expected words (little-
// endian {byte[i+1],byte[i]}) from yrw801 wave 123 = 4c bc 46 07 6d f8 8e 00 f0 00 09 00.
logic [15:0] hdr_errs = 16'd0, hdr_bad = 16'd0, hdr_reads = 16'd0;
logic [15:0] hdr_exp;
wire hdr_in_win = ms_mem_rd_valid && (ms_mem_addr[21:4] == 18'h0005C)
                  && (ms_mem_addr[3:1] >= 3'd2) && !ms_mem_addr[0];
always_comb case (ms_mem_addr[3:1])
    3'd2:    hdr_exp = 16'hBC4C;   // @0x5C4: bits/startHi
    3'd3:    hdr_exp = 16'h0746;   // @0x5C6: startLo/loopHi
    3'd4:    hdr_exp = 16'hF86D;   // @0x5C8: loopLo/endHi
    3'd5:    hdr_exp = 16'h008E;   // @0x5CA: endLo/lfovib
    3'd6:    hdr_exp = 16'h00F0;   // @0x5CC: ar.d1r/dl.d2r
    3'd7:    hdr_exp = 16'h0009;   // @0x5CE: rc.rr/am
    default: hdr_exp = 16'h0000;
endcase
always_ff @(posedge clk_sdram) begin
    if (reset) begin hdr_errs <= 16'd0; hdr_bad <= 16'd0; hdr_reads <= 16'd0; end
    else if (hdr_in_win) begin
        if (hdr_reads != 16'hFFFF) hdr_reads <= hdr_reads + 16'd1;
        if (pcm_sdram_dout16 != hdr_exp) begin
            if (hdr_errs != 16'hFFFF) hdr_errs <= hdr_errs + 16'd1;
            hdr_bad <= pcm_sdram_dout16;
        end
    end
end

// ─── ch4 SAMPLE-onset read CHECKER (wave 123 startAddr 0x0CBC46) ────────────
// Header reads proved clean (99/0).  This checks the NEW wave's first SAMPLE
// reads (a HIGH address, different SDRAM row/bank than the header) — read at
// each re-attack (pos=0).  Compares words @0x0CBC46..0x0CBC50 to yrw801 values
// (32FE FE02 FC04 DAFF 0303 FD11).  smp_errs>0 == sample-onset read corruption.
logic [15:0] smp_errs = 16'd0, smp_bad = 16'd0, smp_reads = 16'd0;
logic [15:0] smp_exp;
wire smp_in_win = ms_mem_rd_valid && (ms_mem_addr[21:8] == 14'h0CBC)
                  && (ms_mem_addr[7:1] >= 7'h23) && (ms_mem_addr[7:1] <= 7'h28)
                  && !ms_mem_addr[0];
always_comb case (ms_mem_addr[7:1])
    7'h23:   smp_exp = 16'h32FE;
    7'h24:   smp_exp = 16'hFE02;
    7'h25:   smp_exp = 16'hFC04;
    7'h26:   smp_exp = 16'hDAFF;
    7'h27:   smp_exp = 16'h0303;
    7'h28:   smp_exp = 16'hFD11;
    default: smp_exp = 16'h0000;
endcase
always_ff @(posedge clk_sdram) begin
    if (reset) begin smp_errs <= 16'd0; smp_bad <= 16'd0; smp_reads <= 16'd0; end
    else if (smp_in_win) begin
        if (smp_reads != 16'hFFFF) smp_reads <= smp_reads + 16'd1;
        if (pcm_sdram_dout16 != smp_exp) begin
            if (smp_errs != 16'hFFFF) smp_errs <= smp_errs + 16'd1;
            smp_bad <= pcm_sdram_dout16;
        end
    end
end

// ─── ch4 (PCM) SDRAM round-trip latency probe (measurement build) ───────────
// Counts clk_sdram cycles each ch4 READ transaction is in flight (pcm_state
// non-idle), peak-held since reset.  Routed to the debug overlay via
// dbg_env_min so we can read the worst-case ch4 latency the PCM engine sees on
// real hardware — the number that decides whether slot drops come from SDRAM
// starvation.  Also peak-holds the max concurrent fetch backlog as a sanity bar.
logic [9:0] ms_ch4_rt = '0, ms_ch4_rt_max = '0;
always @(posedge clk_sdram) begin
    if (reset) begin
        ms_ch4_rt <= '0; ms_ch4_rt_max <= '0;
    end else if (pcm_state != 2'd0 && !pcm_is_write) begin
        if (ms_ch4_rt != 10'h3FF) ms_ch4_rt <= ms_ch4_rt + 1'b1;
    end else begin
        if (ms_ch4_rt > ms_ch4_rt_max) ms_ch4_rt_max <= ms_ch4_rt;
        ms_ch4_rt <= '0;
    end
end
// Expose the ACTIVE header-read CHECKER on the overlay (replaces the idle
// canary for the 122->123 onset investigation).  Play 122->123 (fetches the
// wave-123 header @0x5C4): GREEN(0) = header words read clean → corruption is
// NOT the header read; RED(>0) = ch4 returns corrupt header bytes under the
// wave-change contention = root cause.  Saturate to the 10-bit overlay field.
assign dbg_env_min = 10'd0;  // the canary error count it showed is gone (overlay: green stub)

// ─── ymf278b_top instance ────────────────────────────────────────────────────
wire        ms_io_ack;
wire  [7:0] ms_io_dout_raw;
wire signed [15:0] ms_out_l, ms_out_r;
wire        ms_audio_valid;
wire        ms_irq_n;      // MoonSound OPL Timer-1 IRQ (active-low) → Z80 /INT
// 2-FF CDC sync of the OPL irq (clk_opl3 domain) into clk21m (Z80 domain).
(* preserve *) reg ms_irq_n_s1 = 1'b1, ms_irq_n_sync = 1'b1;
always @(posedge clk21m) begin
    ms_irq_n_s1   <= ms_irq_n;
    ms_irq_n_sync <= ms_irq_n_s1;
end

// I/O-cycle deferral, ASSERT-AND-HOLD form (2026-06-11).  History:
//  * plain level wiring (ms_irq_n_sync directly) froze whenever the IRQ
//    asserted while the main loop executed OUT instructions (hardware-isolated
//    2026-06-08: NOP loop + 1130 Hz IRQ ran 2700+ clean interrupts; the same
//    loop doing PSG or FM OUTs froze) — the T80 race needs /INT to be STABLE
//    around I/O cycles.
//  * combinational masking (| (~iorq_n & m1_n), 2026-06-10) fixed OPL3 but
//    re-broke OPL4: it TOGGLES /INT twice around EVERY I/O cycle while the
//    irq is pending.  OPL4's otir wave uploads are back-to-back 12µs WAIT-held
//    OUTs, so the line bounced at exactly the poison moments — hardware showed
//    cyan (CPU stops taking the IRQ) + yellow (so no acks).
//  * now: defer only the INITIAL assertion to a non-I/O moment, then HOLD the
//    level until the software ack deasserts the irq.  No mid-I/O edges at all;
//    int-ack cycles see a rock-stable /INT.
logic ms_int_hold = 1'b0;
always @(posedge clk21m) begin
    if (ms_irq_n_sync | ~card_en)
        ms_int_hold <= 1'b0;                       // irq acked / disabled
    else if (iorq_n | ~m1_n)
        ms_int_hold <= 1'b1;                       // first non-I/O moment: assert, then hold
end
wire ms_int_n = ~ms_int_hold & ~y8960_irq;   // + the Y8960 Cartridge (OPM / timer interrupts)

// ═══ MoonSound freeze-diagnosis infrastructure ═══════════════════════════════
// Battle-tested during the 2026-06 vgmplay-OPL4 freeze hunt (detectors, T80
`ifdef DEBUG
// ── SignalTap embedded logic analyzer (JTAG) ────────────────────────────────
// Manual sld_signaltap instantiation so the whole thing is scriptable -- no
// .stp authoring.  The SignalTap GUI / quartus_stp discovers it over JTAG as
// an auto_signaltap instance; TRIGGER CONDITIONS ARE SET AT RUNTIME there, so
// nothing about the trigger is baked in here.  Canonical use for the Hi no
// Tori hunt: trigger on {a[7:0]==A8, ~iorq_n, ~wr_n, m1_n, d_from_cpu<=03},
// pre-trigger 90%, and read the full bus history of the fatal OUT.
// 48 bits x 16384 samples = 786Kb =~ 79 M10K (plenty free at 41% BRAM).
// Registered + (* preserve *): a combinational (* keep *) wire was silently
// optimised away (map.rpt: "assigned a value but never read"), so the .stp
// had no nodes to tap and Quartus inserted no analyzer at all.  A preserved
// REGISTER cannot be swept, and one cycle of capture latency is irrelevant.
// preserve stops merging/constant-folding; NOPRUNE is the one that stops a
// register with NO FANOUT being swept -- which is exactly this case, and why
// two builds produced no analyzer at all.
(* preserve, noprune *) logic [47:0] stp_data;
always_ff @(posedge clk21m) stp_data <= {
    2'b00,                                        // [47:46] spare
    ppi_out_a,                                    // [45:38] live slot map
    wait_n, m1_n, mreq_n, iorq_n, rd_n, wr_n,     // [37:32] strobes
    d_to_cpu,                                     // [31:24] what the CPU receives
    d_from_cpu,                                   // [23:16] what the CPU drives
    a                                             // [15:0]  address bus
};
// (analyzer instance now comes from MSX1.stp via the standard SignalTap flow)
`endif

// IFF/IM/I/PC forensics, IM2-table write watchpoint).  Compiled out by default;
// re-enable by defining DEBUG (see MSX1.qsf).
`ifdef DEBUG
logic        m1_dly;
logic        booted = 1'b0;   // see PC TRAP: the Z80 reset vector IS PC=0000
logic        iow_a8_d;       // OUT (A8) edge detect -- the slot-select snoop
logic  [7:0] a8_cnt = 8'd0;
logic        a8rd_d;                 // IN A,(A8) edge detect -- the readback snoop
logic  [7:0] a8r_zcnt = 8'd0;        // how many A8 reads came back 00
logic        a8r_zhit = 1'b0;        // sticky: rampage-origin trap armed once (see below)
logic  [7:0] a8r_val;                // d_to_cpu captured while the A8 read is ACTIVE (mux included)
logic [15:0] fadr_p1;                // BUS-based fetch address pipeline (not t80_reg --
logic        boot0_hit = 1'b0;       //  the reg PC lags at M1 start; the bus does not)
logic        iow_ab_d;               // AB mode-set write edge detect
`ifdef MSX_V9968
logic        vd_io_d = 1'b0, vd_go = 1'b0, vd_wr_q = 1'b0, vd_phase = 1'b0, vd_rw = 1'b0;
logic [7:0]  vd_port_q = 8'h00, vd_data_q = 8'h00, vd_rdval = 8'h00, vd_first = 8'h00, vd_rv = 8'h00;
logic [5:0]  vd_rn = 6'd0, vd_ind = 6'd0;
logic [7:0]  vd_r15 = 8'h00, vd_r17 = 8'h00, vd_r46 = 8'h00, vd_c44 = 8'h00, vd_s2 = 8'h00, vd_s2cnt = 8'h00, vd_fc = 8'h00, vd_fd = 8'h00;
logic [15:0] vd_pc46 = 16'h0000;
`endif
logic  [7:0] ab_cnt = 8'd0;
logic [15:0] pc_f1, pc_f2;
// ── Freeze detectors (clk21m) — latch (sticky) when a signal is stuck
// abnormally long, to diagnose the vgmplay OPL-timer freeze.  Exported to the
// debug overlay (video domain), readable WHILE the CPU is frozen, to tell:
//   dbg_wait_stuck : WAIT_n held low > ~760us  (normal M1/MoonSound wait << this)
//                    => CPU held in a wait state (WAIT deadlock)
//   dbg_irq_stuck  : ms_irq_n held low > ~6ms  (OPL flag never cleared)
//                    => OPL-IRQ storm (interrupt never deasserts)
//   dbg_cpu_nom1   : no M1 (opcode fetch) for > ~760us
//                    => CPU not advancing (halt/stuck), independent of WAIT
//   dbg_intack_stop: while the OPL irq is asserted (ms_irq_n_sync low), the CPU
//                    runs NO interrupt-acknowledge cycle (m1_n & iorq_n both low)
//                    for > ~760us => CPU is NOT taking the asserted interrupt
//                    (IFF disabled / spin), so the handler never acks.
logic [13:0] wait_cnt = 0, nom1_cnt = 0;
logic [16:0] irq_cnt  = 0;
logic [15:0] intack_cnt = 0;
//  Illusion City forensics (2026-09-20).  openMSX FS-A1GT reference: the game
//  DIs at 11.2078, zeroes ALL of page 0 at 5A36 (so 0038h reads 00), the VDP
//  asserts its IRQ 3.2 ms later while the vector is still 00, and only at 5ABE/
//  5AC1 does it write the real vector (C3 92 DD) before EI at 56D3.  The board
//  dies inside that window, so these say WHICH of the two ways it can die:
//    m38_pc    5ABE  -> the restore ran, so the vector was live when EI came
//              5A36/0 -> it never ran: the CPU left the DI region early
//    ack_iff0  != 0  -> an interrupt was accepted with IFF1 low through the whole
//                       8-clock window before it: the DI was not honoured.
//                       (One lookback tap does not work -- measured in
//                       rtl/cpu/cpuswap/sim: sample close and IFF1 is already
//                       cleared for this very acceptance, sample far and a legal
//                       acceptance just after EI reads the pre-EI 0.)
//    ack_clear       -> an acceptance happened while 0038h still read 00
logic [15:0] dbg_m38_pc   = 16'd0;   // PC of the last write to 0038h
logic [7:0]  iff1_hist    = 8'd0;    // IFF1, one clk21m per bit
logic [7:0]  ackiff0_cnt  = 8'd0;    // acceptances with IFF1 low 4 T earlier
logic        iff_at_ack   = 1'b0, ack_on_clear = 1'b0, m38_c3_seen = 1'b0;
logic        intack_d     = 1'b0;   // ~3ms threshold (> the ~880us Timer-1 period, so a
                               // CPU taking the IRQ once per overflow doesn't false-latch)
logic [15:0] iffoff_cnt = 0, refuse_cnt = 0;
logic        nzf_q = 1'b0, nzf_ack = 1'b0;                      // R800 fetch capture (rows 7-10, 12)
logic [15:0] nzf_last = 0, nzf_isr = 0, nzf_min = 16'hFFFF, nzf_max = 0, nzf_acks = 0, nzf_min_q = 0, nzf_max_q = 0, nzf_acks_q = 0;
logic [19:0] nzf_win = 0;
logic        iff1_d = 1'b0, ghost_arm = 1'b0, intack_seen = 1'b0;
logic        mreq_n_d = 1'b1, wr_n_d = 1'b1;
logic [15:0] addr_d;
logic [7:0]  data_d;
logic [7:0] dbg_m38 = 8'h00, dbg_m39 = 8'h00, dbg_m3a = 8'h00;   // IM1 vector bytes
always_ff @(posedge clk21m) begin
    if (reset) begin
        wait_cnt <= 0; irq_cnt <= 0; nom1_cnt <= 0; intack_cnt <= 0;
        iffoff_cnt <= 0; refuse_cnt <= 0;
        iff1_d <= 0; ghost_arm <= 0; intack_seen <= 0;
        dbg_m38_pc <= 0; iff1_hist <= 0; ackiff0_cnt <= 0;
        iff_at_ack <= 0; ack_on_clear <= 0; m38_c3_seen <= 0; intack_d <= 0;
        dbg_wait_stuck <= 0; dbg_irq_stuck <= 0; dbg_cpu_nom1 <= 0; dbg_intack_stop <= 0;
        dbg_iff_stuck_off <= 0; dbg_int_refused <= 0; dbg_int_ghost <= 0;
        dbg_spin <= 0; dbg_a8_pc <= 0; dbg_a8_vc <= 0; a8_cnt <= 0;
        dbg_a8r_vc <= 0; dbg_a8r_pc <= 0; a8r_zcnt <= 0; a8r_zhit <= 0;
        dbg_ppi_ms <= 0; dbg_ppi_rv <= 0; dbg_ab_vc <= 0; dbg_ab_pc <= 0; ab_cnt <= 0;
        dbg_jmp0 <= 0; fadr_p1 <= 0; boot0_hit <= 0;
    // *** PAUSE GATE (2026-09-01) -- this was the bug that made the first two
    // captures unreadable.  MSX1.sv:565 folds OSD-open and ROM-load into
    // msx_pause, and MSX1.sv:581 gates ce_cpu with it, so the CPU stops for
    // far longer than 760us EVERY time the user opens the OSD or loads a ROM.
    // Ungated, dbg_cpu_nom1 (sticky) latched on the very act of starting the
    // game and read as "the CPU halted" in every capture.  probe_freeze is
    // msx_pause; while it is high the CPU is not running, so nothing here may
    // count.
    end else if (!probe_freeze) begin
        if (wait_n)            wait_cnt <= 0;
        else if (~&wait_cnt)   wait_cnt <= wait_cnt + 1'b1;
        if (&wait_cnt)         dbg_wait_stuck <= 1'b1;

        if (ms_irq_n_sync)     irq_cnt <= 0;
        else if (~&irq_cnt)    irq_cnt <= irq_cnt + 1'b1;
        if (&irq_cnt)          dbg_irq_stuck <= 1'b1;

        if (~m1_n)             nom1_cnt <= 0;
        else if (~&nom1_cnt)   nom1_cnt <= nom1_cnt + 1'b1;
        if (&nom1_cnt)         dbg_cpu_nom1 <= 1'b1;

        if (~m1_n & ~iorq_n)   intack_cnt <= 0;   // int-ack cycle → CPU taking IRQ
        else if (ms_irq_n_sync) intack_cnt <= 0;  // irq not asserted → not relevant
        else if (~&intack_cnt) intack_cnt <= intack_cnt + 1'b1;
        if (&intack_cnt)       dbg_intack_stop <= 1'b1;

        // IFF1 split detectors: WHICH side refuses the asserted IRQ?
        //   iffoff: irq asserted while IFF1==0 for >3ms — an interrupt was
        //           accepted but software never re-enabled (EI unreached:
        //           vector fetch / handler-path problem).
        //   refuse: irq asserted while IFF1==1 yet NO int-ack for >3ms —
        //           the T80 declines an enabled, stably-asserted /INT
        //           (acceptance-condition bug: Prefix/SetEI/sampling).
        if (ms_irq_n_sync | t80_reg[210])  iffoff_cnt <= 0;
        else if (~&iffoff_cnt)             iffoff_cnt <= iffoff_cnt + 1'b1;
        if (&iffoff_cnt)                   dbg_iff_stuck_off <= 1'b1;

        // Acceptance-moment forensics.  IFF1 falls on BOTH interrupt
        // acceptance and a DI instruction, so classify the FATAL fall (the
        // one in force when the green latch fires):
        //   ghost_arm: set at each IFF1 fall, cleared by an INTA cycle.
        //   PINK = green latched while armed ⇒ the fatal fall had NO INTA
        //          (a DI-path death, or a true T80 ghost-accept).
        //   PINK off (green w/o arm) ⇒ the fatal fall WAS an acceptance ⇒
        //          INTA ran, then execution went somewhere that never EI'd —
        //          check dbg_pc_vec (the vector jump target) for corruption.
        iff1_d <= t80_reg[210];
        if (iff1_d && !t80_reg[210]) begin
            // (row 7 now carries dbg_m38_pc -- see the Illusion City block)
            ghost_arm <= 1'b1;
        end else if (~m1_n & ~iorq_n) begin
            ghost_arm <= 1'b0;                      // INTA seen → real acceptance
        end
        if (&iffoff_cnt && ghost_arm) dbg_int_ghost <= 1'b1;

        // Vector-target capture: after each INTA sequence, the first M1 with
        // iorq high is the handler entry fetch — latch the PC there (frozen
        // once green latches).  Direct check for IM2 vector corruption.
        intack_seen <= (~m1_n & ~iorq_n) ? 1'b1
                     : (intack_seen && !(~m1_n & iorq_n)) ? intack_seen : 1'b0;
        if (intack_seen && ~m1_n && iorq_n && !dbg_iff_stuck_off) begin
            dbg_pc_vec <= t80_reg[79:64];
            // (row 10 now carries the acceptance fields -- Illusion City block)
        end
        //  DI-honoured test: IFF1 four T-states before each acceptance.
        iff1_hist <= {iff1_hist[6:0], t80_reg[210]};
        intack_d  <= ~m1_n & ~iorq_n;
        if ((~m1_n & ~iorq_n) & ~intack_d) begin
            iff_at_ack <= |iff1_hist;
            if ((iff1_hist == 8'd0) && ~&ackiff0_cnt) ackiff0_cnt <= ackiff0_cnt + 8'd1;
            if (dbg_m38 == 8'h00) ack_on_clear <= 1'b1;
        end

        //  R800 (NextZ80) opcode fetches, taken from the shared bus (t80_reg is the idle
        //  T80's in R800 mode): every M1 memory read is a fetch at PC.  Over a window of
        //  2^20 clk21m (48.8 ms) keep the lowest / highest fetch address and count INTAs;
        //  also the first fetch after an INTA (handler entry).  Shown on rows 7-10 and 12
        //  when use_nz (ASO 224 hang on V9968, 2026-10-23: where does the R800 loop?).
        nzf_q <= ~m1_n & ~mreq_n;
        if (~m1_n & ~mreq_n & ~nzf_q) begin
            nzf_last <= a;
            if (a < nzf_min) nzf_min <= a;
            if (a > nzf_max) nzf_max <= a;
            if (nzf_ack) begin nzf_isr <= a; nzf_ack <= 1'b0; end
        end
        if ((~m1_n & ~iorq_n) & ~intack_d) begin nzf_ack <= 1'b1; if (~&nzf_acks) nzf_acks <= nzf_acks + 16'd1; end
        nzf_win <= nzf_win + 20'd1;
        if (&nzf_win) begin
            nzf_min_q <= nzf_min; nzf_max_q <= nzf_max; nzf_acks_q <= nzf_acks;
            nzf_min <= 16'hFFFF; nzf_max <= 16'h0000; nzf_acks <= 16'd0;
        end

        dbg_pc_now <= use_nz ? nzf_last : t80_reg[79:64];             // row 9
        if (use_nz) dbg_pc_vec <= nzf_isr;                            // row 8
        //  {use_nz, r800, dram, 5'b0, byte@0038} and {byte@0039, byte@003A}
        dbg_pc_snap  <= use_nz ? nzf_min_q : dbg_m38_pc;              // row 7
        dbg_im_i     <= use_nz ? nzf_max_q : {iff_at_ack, ack_on_clear, m38_c3_seen, 5'd0, ackiff0_cnt};  // row 10
        dbg_watch_pc <= {use_nz, tr_r800, tr_dram, 5'd0, dbg_m38};
        dbg_watch_dc <= use_nz ? nzf_acks_q : {dbg_m39, dbg_m3a};     // row 12

        // ── PC TRAP ──────────────────────────────────────────────────────────
        // A Konami-mapper game executes in 4000-BFFF and calls BIOS in page 0
        // constantly, so "PC left the cart window" is NOT a fault.  The fault
        // signature we want is the crash-reboot: an opcode fetch AT 0000.
        // When that happens, freeze the two preceding opcode-fetch PCs, the SP,
        // and the mapper banks.  Sticky (first death wins) so the reboot loop
        // that follows cannot overwrite the evidence.
        //
        // *** `booted` is not optional. ***  The Z80's own reset vector is
        // PC=0000, so WITHOUT this gate the very first opcode fetch after
        // power-on arms the trap and the latch freezes on boot values -- which
        // is exactly what the 2026-09-01 capture showed: noM1 asserted (a real
        // halt) but trap_from/prev/SP/banks all 0000, the evidence spent at
        // power-on.  `booted` goes high once the PC leaves page-0 low memory,
        // so only a POST-boot return to 0000 counts, and the death counter
        // becomes a true death count instead of boot+deaths.
        //
        // Banks are mirrored off the bus rather than read out of konami_scc, so
        // this costs nothing outside this diag block and cannot perturb the
        // mapper: 5000/7000/9000/B000 are its four bank registers.
        m1_dly <= m1_n;
        if (m1_dly & ~m1_n & iorq_n) begin        // start of an opcode fetch
            pc_f2 <= pc_f1;
            pc_f1 <= t80_reg[79:64];
            if (t80_reg[79:64] >= 16'h0100) booted <= 1'b1;
            // Mode-1 (soft-reboot) origin capture, BUS-based.  Both hardware
            // trials returned trap_prev = 0000, which t80_reg's PC timing at M1
            // start can explain; the address BUS at M1 is the fetch address
            // itself, no pipeline ambiguity.  First post-boot fetch of 0000
            // latches the PREVIOUS fetch address = who jumped to zero.
            if (booted && a == 16'h0000 && !boot0_hit) begin
                boot0_hit <= 1'b1;
                dbg_jmp0  <= fadr_p1;
            end
            // RAMPAGE-ORIGIN TRAP (peer design), same bus-based scheme with a
            // range compare.  Legitimate execution in this game never fetches
            // from C000-E67F or E800-F37F (460k PC samples x 2 machines, zero
            // hits -- sampling evidence, not proof).  The first post-boot M1
            // fetch inside those holes latches the PREVIOUS fetch address:
            // where execution came FROM when it first stepped onto data RAM.
            // Variant-independent (works for wedge, zombie, CHGET landing and
            // soft-reboot alike, mapped or unmapped page 0).  Reading protocol:
            //   latched addr in cart 4000-BFFF -> the ROM jumped/fell through
            //   latched addr in BIOS          -> rampage came via BIOS
            //   latched addr in RAM           -> already rampaging earlier
            // Lives in dbg_a8r_pc (the retired first-00-read latch), lime row.
            if (booted && !a8r_zhit &&
                ((a >= 16'hC000 && a < 16'hE680) ||
                 (a >= 16'hE800 && a < 16'hF380))) begin
                a8r_zhit   <= 1'b1;
                dbg_a8r_pc <= fadr_p1;
            end
            fadr_p1 <= a;
            // RST 38 SPIN.  An unmapped read returns FFH (msx_slots.sv:211) and
            // FFH is RST 38, so a page-0 that stops pointing at the BIOS turns
            // every fetch into "RST 38" and the CPU spins at 0038 pushing 0039
            // forever, walking SP through all of RAM.  In normal IM1 operation
            // 0038 is fetched once per interrupt and the JP there leaves
            // immediately, so requiring the PREVIOUS fetch to have been 0038 too
            // makes this read exactly 0 on a healthy machine.
            if (t80_reg[79:64] == 16'h0038 && pc_f1 == 16'h0038 && ~&dbg_spin) begin
                dbg_spin <= dbg_spin + 16'd1;
                if (dbg_spin == 16'd0)           // FIRST increment = death instant
                    dbg_trap_bus <= t80_reg[63:48];   // SP (T80.vhd:259 layout)
            end
        end
        // ── 20260901e: the PC==0000 / noM1 arming captured only zeros in every
        // trial (armed at power-on, then at pause).  The six trap rows are
        // REPURPOSED as an A8 TRANSACTION RING (last 3 transactions, newest
        // first), and the bus row becomes SP-at-spin-start.  Row map:
        //   trap_from  = tx0 PC        trap_prev = tx0 {value, 7'b0, is_write}
        //   trap_SP    = tx1 PC        trap_b10  = tx1 {value, 7'b0, is_write}
        //   trap_b32   = tx2 PC        trap_cnt  = tx2 {value, 7'b0, is_write}
        //   trap_bus   = SP latched at the FIRST spin increment
        // The wedge stops all A8 traffic, so the ring freezes at death by
        // itself and reconstructs the fatal sequence: a legitimate page-0
        // RDSLT reads A8 (R@01FD, value=live map) before RDPRIM writes it, so
        //   [R(D4) -> W@F382(01)] = A clobbered between read and OUT
        //   [no preceding R]      = flow entered F380 without the prologue
        // SP at spin start names the neighbourhood the rampage stack lived in:
        // F0xx = still the legitimate RDSLT context, anything else = rampage.
        if (dbg_spin == 16'd0 && ~mreq_n) begin end  // (keep synthesis quiet: no-op)

        // OUT (A8) SNOOP -- the decisive one.  Page 0 can only stop pointing at
        // the BIOS if something writes the PPI slot-select port, so latch WHO
        // did it.  The peer's ROM contains no `D3 A8` at all, so:
        //   PC in the BIOS  -> garbage flow re-entered BIOS (e.g. mid-ENASLT)
        //   PC in RAM       -> data bytes executed as code
        //   count == 0 yet dbg_ppi_a8 changed -> NOBODY wrote it: core bug.
        iow_a8_d <= ~iorq_n & ~wr_n & m1_n & (a[7:0] == 8'hA8);
        if ((~iorq_n & ~wr_n & m1_n & (a[7:0] == 8'hA8)) & ~iow_a8_d) begin
            // ring push: WRITE started
            dbg_trap_b32 <= dbg_trap_sp;   dbg_trap_cnt  <= dbg_trap_b10;
            dbg_trap_sp  <= dbg_trap_from; dbg_trap_b10  <= dbg_trap_prev;
            dbg_trap_from <= t80_reg[79:64];
            dbg_trap_prev <= {d_from_cpu, 7'b0, 1'b1};
            dbg_a8_pc <= t80_reg[79:64];
            dbg_a8_vc[15:8] <= d_from_cpu;
            if (~&a8_cnt) a8_cnt <= a8_cnt + 8'd1;
        end
        dbg_a8_vc[7:0]  <= a8_cnt;
        dbg_ppi_a8[7:0] <= ppi_out_a;        // live, for comparison
        dbg_ppi_a8[15:8] <= 8'h00;           // trap snapshot retired (ring build)

        // IN A,(A8) READBACK SNOOP.  The BIOS builds the new slot map with
        //     A = (IN A,(A8) & C) | B
        // so a readback of 00 makes correct BIOS arithmetic synthesise 01..03 --
        // and 01 is the self-erasing map that unmaps page-3 RAM under RDPRIM.
        // Our PPI can produce exactly that 00: msx.sv wires porta_din to 8'h0 and
        // jt8255.v:219 returns `isin_a ? porta_din : latch_a`, so ANY read taken
        // while port A is programmed as an INPUT reads 00 (and ctrl resets to
        // 7'h1b, i.e. port A = input).  jt8255 also clears latch_a on a mode-set
        // write.  This snoop decides whether that path is actually taken.
        // Sampled on the FALLING edge: jt8255's dout is REGISTERED, so it is only
        // settled after `read` has been high for a cycle.
        // Capture d_to_cpu, not d_from_8255: d_to_cpu is what the CPU actually
        // receives, so a fault ANYWHERE on the read path (PPI, mux, override)
        // is caught, not just one inside the PPI.  It must be sampled WHILE the
        // read is active -- the mux moves off the PPI the moment rd_n rises --
        // so a8r_val shadows it every active cycle and the falling edge then
        // evaluates the final driven value.
        a8rd_d <= ~iorq_n & ~rd_n & m1_n & (a[7:0] == 8'hA8);
        if (~iorq_n & ~rd_n & m1_n & (a[7:0] == 8'hA8)) a8r_val <= d_to_cpu;
        if (a8rd_d & ~(~iorq_n & ~rd_n & m1_n & (a[7:0] == 8'hA8))) begin
            // ring push: READ completed
            dbg_trap_b32 <= dbg_trap_sp;   dbg_trap_cnt  <= dbg_trap_b10;
            dbg_trap_sp  <= dbg_trap_from; dbg_trap_b10  <= dbg_trap_prev;
            dbg_trap_from <= t80_reg[79:64];
            dbg_trap_prev <= {a8r_val, 7'b0, 1'b0};
            dbg_a8r_vc[15:8] <= a8r_val;
            if (a8r_val == 8'h00) begin
                if (~&a8r_zcnt) a8r_zcnt <= a8r_zcnt + 8'd1;
                // (the first-00-read PC latch is retired: it read 0474 -- the
                //  boot signature -- in every trial, healthy and fatal alike.
                //  dbg_a8r_pc is REPURPOSED as the rampage-origin trap below.)
            end
        end
        dbg_a8r_vc[7:0] <= a8r_zcnt;

        // PPI MODE-SET WITNESS.  jt8255's ctrl word alone cannot tell
        //   "the BIOS wrote 82h and something later reverted it"   (reset glitch)
        // from
        //   "the 82h write never landed"                            (eaten at boot)
        // and those are different bugs with different fixes.  This sticky bit says
        // whether a mode-set ever executed.  It lives in the SYNCHRONOUS diag block,
        // so -- unlike jt8255's asynchronous reset -- a sub-cycle glitch on `reset`
        // cannot clear it.  That asymmetry is exactly what makes it a witness:
        //   ISINA=1 & ms=1 -> 82h ran, then the PPI lost it   = reset glitch
        //   ISINA=1 & ms=0 -> 82h never took effect           = eaten at boot
        iow_ab_d <= ~iorq_n & ~wr_n & m1_n & (a[7:0] == 8'hAB);
        if ((~iorq_n & ~wr_n & m1_n & (a[7:0] == 8'hAB)) & ~iow_ab_d & d_from_cpu[7]) begin
            dbg_ppi_ms       <= 1'b1;
            dbg_ab_vc[15:8]  <= d_from_cpu;
            dbg_ab_pc        <= t80_reg[79:64];
            if (~&ab_cnt) ab_cnt <= ab_cnt + 8'd1;
        end
        dbg_ab_vc[7:0] <= ab_cnt;

        // THE FINISH BIT.  A sub-cycle glitch on `reset` is invisible to every
        // clocked counter here, and its ISINA evidence can even be laundered if
        // rampage code happens to rewrite AB afterwards.  But its PERSISTENT
        // effect -- ctrl back at the reset value 7'h1b -- is sampled by the very
        // next clock.  Armed only after a mode-set has run, so the legitimate
        // reset-to-0428 window can never trip it.  (A rampage WRITE of 9BH also
        // lands ctrl on 1b and trips this -- the AB snoop's count/PC tells the
        // two apart.)
        if (dbg_ppi_ms && dbg_ppi_ctrl == 7'h1b) dbg_ppi_rv <= 1'b1;

        // WRITE WATCHPOINT on the IM2 table's 257th byte ({I+1, 0x00}) — the
        // byte found corrupted (0x10-0x13) in the freeze forensics.  Captures
        // WHO writes it: PC + data + count.  The legitimate init value is the
        // entry byte (I+1); only captures of OTHER values are interesting, but
        // count all writes so the init shows up as count=1.
        //  Repurposed 2026-09-20 (the IM2-table hunt it was built for is closed):
        //  the two watch rows now answer "which CPU is running, and how far has the
        //  boot got".  A turbo R game rewrites the IM1 vector at 0038h from the BIOS
        //  handler to its own, so those three bytes date the machine:
        //     08 D9 F5  early boot     C3 3C 0C  BIOS ISR     C3 CD E6  game ISR
        //  (values measured on openMSX FS-A1ST/GT running Illusion City).
        if (~mreq_n_d & mreq_n & ~wr_n_d) begin   // end of a memory write cycle
            if (addr_d == 16'h0038) begin
                dbg_m38    <= data_d;
                dbg_m38_pc <= t80_reg[79:64];
                if (data_d == 8'hC3) m38_c3_seen <= 1'b1;
            end
            if (addr_d == 16'h0039) dbg_m39 <= data_d;
            if (addr_d == 16'h003A) dbg_m3a <= data_d;
        end
        mreq_n_d <= mreq_n;
        wr_n_d   <= wr_n;
        addr_d   <= a;
        data_d   <= d_from_cpu;

        if (~m1_n & ~iorq_n)               refuse_cnt <= 0;
        else if (ms_irq_n_sync | ~t80_reg[210]) refuse_cnt <= 0;
        else if (~&refuse_cnt)             refuse_cnt <= refuse_cnt + 1'b1;
        if (&refuse_cnt)                   dbg_int_refused <= 1'b1;
`ifdef MSX_V9968
        //  V9968 command diagnostics (WBML title hang, 2026-11-05).  Rows 22/23/24/27/28 of
        //  the DEBUG overlay are repurposed in this build (later assignments win):
        //    row 22 {FCh, FDh}  last mapper writes for pages 0 and 1
        //    row 23 {last S#2 read, S#2 reads since the last R#46 write (sat 255)}
        //    row 24 {last R#46 value, R#44 writes since that R#46 (sat 255)}
        //    row 27 {R#15, R#17}  as the CPU last set them (99h pairs and 9Bh)
        //    row 28 PC of the last R#46 write
        //  Bus snoop only: 99h pairs (a 99h read resets the pairing), 9Bh through R#17
        //  (auto-increment unless bit 7).
        vd_io_d <= ~iorq_n & m1_n & (~wr_n | ~rd_n);
        if (~iorq_n & m1_n & ~rd_n & (a[7:0] == 8'h99)) vd_rdval <= d_to_cpu;
        if ((~iorq_n & m1_n & (~wr_n | ~rd_n)) & ~vd_io_d) begin
            vd_wr_q <= ~wr_n; vd_port_q <= a[7:0]; vd_data_q <= d_from_cpu; vd_go <= 1'b1;
        end else vd_go <= 1'b0;
        if (vd_io_d & ~(~iorq_n & m1_n & (~wr_n | ~rd_n)) & ~vd_wr_q & (vd_port_q == 8'h99)) begin
            vd_phase <= 1'b0;
            if (vd_r15[3:0] == 4'd2) begin
                vd_s2 <= vd_rdval;
                if (~&vd_s2cnt) vd_s2cnt <= vd_s2cnt + 8'd1;
            end
        end
        if (vd_go & vd_wr_q) begin
            case (vd_port_q)
            8'h99: if (!vd_phase) begin vd_first <= vd_data_q; vd_phase <= 1'b1; end
                   else begin
                       vd_phase <= 1'b0;
                       if (vd_data_q[7]) begin vd_rw <= 1'b1; vd_rn <= vd_data_q[5:0]; vd_rv <= vd_first; end
                   end
            8'h9B: begin vd_rw <= 1'b1; vd_rn <= vd_ind; vd_rv <= vd_data_q;
                         if (!vd_r17[7]) vd_ind <= vd_ind + 6'd1; end
            8'hFC: vd_fc <= vd_data_q;
            8'hFD: vd_fd <= vd_data_q;
            default: ;
            endcase
        end else vd_rw <= 1'b0;
        if (vd_rw) begin
            if (vd_rn == 6'd15) vd_r15 <= vd_rv;
            if (vd_rn == 6'd17) begin vd_r17 <= vd_rv; vd_ind <= vd_rv[5:0]; end
            if (vd_rn == 6'd46) begin vd_r46 <= vd_rv; vd_c44 <= 8'd0; vd_s2cnt <= 8'd0; vd_pc46 <= use_nz ? nzf_last : t80_reg[79:64]; end
            if (vd_rn == 6'd44 && ~&vd_c44) vd_c44 <= vd_c44 + 8'd1;
        end
        dbg_a8_pc  <= {vd_fc, vd_fd};
        dbg_a8_vc  <= {vd_s2, vd_s2cnt};
        dbg_a8r_vc <= {vd_r46, vd_c44};
        dbg_ab_vc  <= {vd_r15, vd_r17};
        dbg_ab_pc  <= vd_pc46;
`endif
    end
end
`else
assign dbg_wait_stuck    = 1'b0;
assign dbg_irq_stuck     = 1'b0;
assign dbg_cpu_nom1      = 1'b0;
assign dbg_intack_stop   = 1'b0;
assign dbg_iff_stuck_off = 1'b0;
assign dbg_int_refused   = 1'b0;
assign dbg_int_ghost     = 1'b0;
assign dbg_pc_snap       = '0;
assign dbg_pc_vec        = '0;
assign dbg_pc_now        = '0;
assign dbg_im_i          = '0;
assign dbg_watch_pc      = '0;
assign dbg_watch_dc      = '0;
assign dbg_trap_from     = '0;
assign dbg_trap_prev     = '0;
assign dbg_trap_sp       = '0;
assign dbg_trap_b10      = '0;
assign dbg_trap_b32      = '0;
assign dbg_trap_cnt      = '0;
assign dbg_trap_bus      = '0;
assign dbg_spin          = '0;
assign dbg_a8_pc         = '0;
assign dbg_a8_vc         = '0;
assign dbg_ppi_a8        = '0;
assign dbg_a8r_vc        = '0;
assign dbg_a8r_pc        = '0;
assign dbg_ppi_ms        = 1'b0;
assign dbg_ppi_rv        = 1'b0;
assign dbg_ab_vc         = '0;
assign dbg_ab_pc         = '0;
assign dbg_jmp0          = '0;
`endif

ymf278b_top #(
    //  sdram128-study: clk_sdram is 128.863620 MHz on this branch (rtl/pll/
    //  pll_0002.v), and the PCM engine derives its frame and PIPE from this.
    //  It was a literal 85909090, so the first 128.86 MHz builds ran the engine
    //  unpipelined with a 1948-cycle frame.  A real design should take it from
    //  one place with the PLL setting.
    .CLK_HZ   (SDRAM_HZ),
    .CLK_OPL3 (14318182)
) u_moonsound (
    .clk          (clk_sdram),
    .clk_opl3     (clk_opl3),
    .rst_n        (~(reset_ms | card_rst)),
    .io_port      (ms_io_port_lat),
    .io_data_in   (ms_io_data_lat),
    .io_wr        (ms_io_wr_sdram),
    .io_rd        (ms_io_rd_sdram),
    .io_data_out  (ms_io_dout_raw),
    .io_ack       (ms_io_ack),
    .status_export(ms_status_export),
    .status_rd_notify(ms_status_rd_notify),
    .mem_addr     (ms_mem_addr),
    .mem_rd_req   (ms_mem_rd_req),
    .mem_rd_data  (ms_mem_rd_data),
    .mem_rd_data16(ms_mem_rd_data16),
    .mem_rd_data16b(pcm_sdram_dout16b),
    .mem_rd_valid (ms_mem_rd_valid),
    .mem_wr_req   (ms_mem_wr_req),
    .mem_wr_data  (ms_mem_wr_data),
    .mem_busy     (ms_mem_busy),
    .audio_left   (ms_out_l),
    .audio_right  (ms_out_r),
    .audio_valid  (ms_audio_valid),
    .irq_n        (ms_irq_n),
    .pcm_mute       (pcm_mute),
    .fm_mute        (fm_mute),
    .pcm_vol        (pcm_vol),
    .fm_vol         (fm_vol),
    //  MSX-AUDIO: the ADPCM shares the PCM mute and trim rows of the OSD.
    .audio_mode_i     (msxaudio_en),
    .y8960_i        (y8960_present),      // the Y8960's PCM_BSY rule on the card's ADPCM
    .ya_sdram_i     (dbg_pcm_base_set),   // the pack reserved the MoonSound area: 256 KB sample RAM there
    .adpcm_mute     (pcm_mute),
    .adpcm_vol      (pcm_vol),
    .dbg_pcm_valid  (dbg_pcm_valid),
    .dbg_opl3_valid (dbg_opl3_valid),
    .dbg_pcm_level  (dbg_pcm_level),
    .dbg_new2       (dbg_new2),
    .dbg_keyon_count(dbg_keyon_count),
    .dbg_accum_cnt  (dbg_accum_cnt),
    .dbg_env_min    (),                 // measurement build: dbg_env_min driven by ch4 latency probe
    .dbg_mem_nonzero(dbg_mem_nonzero),
    .dbg_pcm_base_set(),  // generated locally via assign
    .dbg_slot_keyon (dbg_slot_keyon),
    .dbg_slot_active(dbg_slot_active),
    .dbg_slot_envlive(dbg_slot_envlive),
    .dbg_slot0_hdr_start    (),
    .dbg_slot0_dyn_pos      (),
    .dbg_slot0_dyn_env_vol  (),
    .dbg_slot0_dyn_env_state(),
    .dbg_ack_stopped(dbg_ack_stopped)
);

// Gate audio to zero when MoonSound disabled
//  the Y8960 Cartridge's OPL2 volume on the card's output (128 = x1: exact)
wire signed [24:0] ms_vol_l = $signed(ms_out_l) * $signed({1'b0, y8960_vol_opl2});
wire signed [24:0] ms_vol_r = $signed(ms_out_r) * $signed({1'b0, y8960_vol_opl2});
assign ms_audio_l = card_en ? 16'(ms_vol_l >>> 7) : 16'sh0;
assign ms_audio_r = card_en ? 16'(ms_vol_r >>> 7) : 16'sh0;

// Read data back to the CPU: FM status (0xC4/0xC6) comes straight from the
// live synced byte; everything else from the bridge latch.
assign ms_dout = ms_st_cs  ? ms_status_hold :
                 ms_any_cs ? ms_io_dout_lat : 8'h00;

endmodule