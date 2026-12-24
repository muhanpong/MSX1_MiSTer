module msx_slots
(
   input                       clk,
   input                       clk_sdram,
   input                       clk_en,       // 3.58MHz - sound chips (pitch), chip-internal timing
   input                       clk_en_cpu,   // CPU rate (== clk_en unless turbo): PSG bus strobe + FDC
   input                       reset,
   //BASE                
   input                [15:0] cpu_addr,
   input                 [7:0] cpu_dout,
   output                [7:0] cpu_din,
   input                       cpu_wr,
   input                       cpu_rd,
   input                       cpu_mreq,
   input                       cpu_iorq,
   input                       cpu_m1,
   input                 [1:0] active_slot,
   output signed        [15:0] sound,
   input                 [3:0] opll_vol,          // 2 dB ladder, see vol_mul()
   input                 [3:0] scc_vol,
   input                 [1:0] scc_en,           // per-cartridge SCC mute (1 = audible)
   input                 [4:0] scc_ch_en,        // per-channel SCC mute (1 = audible), both carts
   input                      opll_mute,
   //RAM
   output               [26:0] ram_addr,
   output                [7:0] ram_din,
   input                 [7:0] ram_dout,
   output                      ram_rnw,
   output                      sdram_ce,
   output                      bram_ce,
   input                 [1:0] sdram_size,
   output               [26:0] flash_addr,
   output                [7:0] flash_din,
   output                      flash_req,
   input                       flash_ready,
   input                       flash_done,
   //Block device
   input                       img_mounted,
   input                [31:0] img_size,
   input                       img_readonly,
   output               [31:0] sd_lba,
   output                      sd_rd,
   output                      sd_wr,
   input                       sd_ack,
   input                [13:0] sd_buff_addr,
   input                 [7:0] sd_buff_dout,
   output                [7:0] sd_buff_din,
   input                       sd_buff_wr,
   //Config
   input  MSX::block_t         slot_layout[64],
   input  MSX::lookup_RAM_t    lookup_RAM[16],
   input  MSX::lookup_SRAM_t   lookup_SRAM[4],
   input  MSX::bios_config_t   bios_config,
   input  mapper_typ_t         selected_mapper[2],
   input  dev_typ_t            cart_device[2],
   input  dev_typ_t            msx_device,
   input                 [3:0] msx_dev_ref_ram[8],
   //SD CARD
   output             [7:0] d_to_sd,
   input              [7:0] d_from_sd,
   output                   sd_tx,
   output                   sd_rx,
   //DEBUG
   output                   debug_FDC_req,
   output                   sd_hold,
   input                    sd_ready,
   output                   debug_erase,
   output                   debug_scc_wr,
   // ASCII16X flash info (for SDRAM-based save/load)
   output logic       [1:0] flash16x_active,
   //  MSX-MIDI (FS-A1GT built-in): the serial pair and its interrupt
   output                   midi_int_n,
   input                    midi_rx,
   output                   midi_tx,
   output logic      [26:0] flash16x_base[2],
   output logic      [15:0] flash16x_size[2],
   // ASCII16X write-time capture (for change-log persistence)
   output                   flash16x_prog_we,
   // Turbo guard scoping: current memory access targets a ce_3m58-latched
   // device (SCC/SCC+ register window, FM-PAC memory-mapped OPLL).  See the
   // assign near the opll instance and the TURBO BUS GUARD block in msx.sv.
   output                   slow_dev,
   // Turbo OPLL write pacer (see the block near the opll instance): msx.sv
   // ANDs opll_pace_n into wait_n exactly like vdp_pace_n.
   input                    cpu_turbo,
   output                   msx_turbo_req,       // Panasonic 40H/41H asked for 5.37MHz
   output                   opll_pace_n,
   //  The current address decodes to slot 0-0 page 0, where every MSX keeps its main
   //  BIOS (turbo R BIOS overlay, rtl/peripheral/turbor).  Slot 0 unexpanded reads
   //  subslot 0.
   output                   main_rom0,
   output            [22:0] flash16x_prog_addr,
   output             [7:0] flash16x_prog_data,
   input                    midi_io_en,         // OSD "MIDI": I/O-only MSX-MIDI at E8h-EFh
   //  Y8960 Cartridge (ROM mapper "Y8960", rtl/peripheral/SOUND/y8960): its own chips'
   //  audio (SSG2, OPM), interrupt, the I/O ports it has switched on {timer B0h,
   //  OPM 7Eh, OPL2 C0h, OPLL 7Ch, SSG A0h}, and what the machine's chips need from it.
   output signed     [15:0] y8960_l,
   output signed     [15:0] y8960_r,
   output                   y8960_irq,
   output             [4:0] y8960_io_en,
   output                   y8960_opl2_sel,     // its OPL2 answers at C2h/C3h instead of C0h/C1h
   input                    y8960_pcm_io,       // its PCM takes A4h writes (no turbo R in the machine)
   output signed     [15:0] y8960_pcm,          // its PCM, master volume included
   output                   y8960_dout_io,      // the cartridge answers the current I/O read
   output                   y8960_present,      // a Y8960 is in a slot
   output                   y8960_ssg_mio_wr,   // 7FF0h/7FF1h write: main PSG address / data
   output                   y8960_opl2_mio_wr,  // 7FF2h/7FF3h write: MSX-AUDIO address / data
   output             [7:0] y8960_vol_ssg,      // mixer volumes, 128 = x1 (also with no cartridge); the
                                                // card's is 0 while the cartridge is muted
   output             [7:0] y8960_vol_opl2
);

assign flash16x_prog_we   = mapper_ascii16x_prog_we | mapper_yamanooto_prog_we;
// Edge-valid form of the same thing, for flash.sv's command-decode inhibit.
wire flash16x_prog_phase  = mapper_ascii16x_prog_phase | mapper_yamanooto_prog_phase;
assign flash16x_prog_addr = mapper_yamanooto_prog_we ? mapper_yamanooto_flash_addr
                                                       : mapper_ascii16x_addr[22:0];
assign flash16x_prog_data = cpu_dout;

// Per-source trim, then a WIDE sum that saturates.  The old one-line 16-bit add
// could already wrap silently when three loud sources coincided; scaling makes that
// more reachable, so the sum is done in 18 bits and clipped instead of wrapping.
// Multipliers are x/128: 128=0dB, 203=+4dB, 81=-4dB, 51=-8dB (same table the OPL4
// trim uses).  Entry 0 is 0dB so an untouched menu is bit-identical to before --
// x128>>>7 is exact, not an approximation.
// signed [9:0], not [8:0].  A signed 9-bit field tops out at 255, so a future
// "+8dB" entry (x322) would read as -190 -- a SIGN INVERSION of the whole channel
// that nothing downstream can detect.  msx.sv's psg_mul is UNSIGNED [8:0] (max
// 511) and would not have that problem, so the two "identical" tables did not
// actually have identical headroom.  Widen here rather than rely on a comment.
function automatic signed [9:0] vol_mul(input [3:0] v);
   // 2 dB ladder; labels are dB VS UNITY and the multipliers deliver them (max
   // error 0.03 dB).  Ring 0,-2,-4,-6,-8,0,+2,+4,+6,+8 (0 twice: down to -8, back through 0, up to +8).
   // Entry 0 = OSD power-on default = 0 dB = unity, unchanged for OPLL/SCC.
   case (v)
       4'd1: vol_mul = 10'sd102;   //  -2dB
       4'd2: vol_mul = 10'sd81;   //  -4dB
       4'd3: vol_mul = 10'sd64;   //  -6dB
       4'd4: vol_mul = 10'sd51;   //  -8dB
       4'd5: vol_mul = 10'sd128;   //   0dB
       4'd6: vol_mul = 10'sd161;   //  +2dB
       4'd7: vol_mul = 10'sd203;   //  +4dB
       4'd8: vol_mul = 10'sd255;   //  +6dB
       4'd9: vol_mul = 10'sd322;   //  +8dB
       default: vol_mul = 10'sd128;   //   0dB  <- entry 0 = OSD default / out of range
   endcase
endfunction

// Mute is a separate control, not a ladder rung -- see the CONF_STR note in MSX1.sv.
//  The Y8960 Cartridge's mixer volumes (7FF7h SSG, 7FF8h OPLL, 7FFAh SCC, each times
//  its master 7FFEh) act on the machine's chips, which play its SSG1, OPLL and SCC
//  parts: OSD multiplier x volume / 128.  128 (no cartridge, or after reset) leaves
//  the OSD multiplier as it is -- x128 >>> 7 is exact.
wire [7:0] y8960_vol_opll, y8960_vol_scc;
//  The products are wires of their full width on purpose: inside a size cast the
//  multiply is self-determined, i.e. 10 bits, and 128 x 128 came out as 0 (both chips
//  silent in the first build of this).  sim/fullsys/yprobe reads these two registers.
logic signed [9:0]  opll_mul_q, scc_mul_q;
wire  signed [18:0] opll_mul_w = vol_mul(opll_vol) * $signed({1'b0, y8960_vol_opll});
wire  signed [18:0] scc_mul_w  = vol_mul(scc_vol)  * $signed({1'b0, y8960_vol_scc});
//  The cartridge's mute (A5h/7FE1h written with bit 1 = 0) on the machine's chips that
//  play its parts: the Audio Card, the SCC of its slot (a cartridge in the other slot
//  keeps its own), and the OPLL unless the machine or another cartridge has one too --
//  there is one chip for all, and theirs is not muted.  Not the PSG: the machine's own.
wire        y8960_cart_muted;
wire  [7:0] y8960_cart_vol_opl2;
wire  [1:0] y8960_slot       = {|(cart_device[1] & DEV_Y8960), |(cart_device[0] & DEV_Y8960)};
wire        opll_other       = |((msx_device | cart_device[1] | cart_device[0]) & DEV_OPL3);
logic       y8960_mute_opll  = 1'b0, y8960_mute_card = 1'b0;
logic [1:0] y8960_mute_scc   = 2'b00;
always_ff @(posedge clk) begin
   y8960_mute_card <= y8960_present & y8960_cart_muted;
   y8960_mute_opll <= y8960_present & y8960_cart_muted & ~opll_other;
   y8960_mute_scc  <= y8960_slot & {2{y8960_cart_muted}};
end
assign      y8960_vol_opl2   = y8960_mute_card ? 8'd0 : y8960_cart_vol_opl2;
always_ff @(posedge clk) begin
   opll_mul_q <= opll_mul_w[16:7];
   scc_mul_q  <= scc_mul_w[16:7];
end
wire signed [24:0] opll_scaled = (opll_mute | y8960_mute_opll) ? 25'sd0 : $signed(sound_opll) * opll_mul_q;
wire signed [24:0] scc_scaled  = $signed(scc_wave)   * scc_mul_q;
wire signed [24:0] cpsg_scaled = $signed(sound_psg)  * $signed({1'b0, y8960_vol_ssg});   // cartridge PSGs
// 19 bits, not 18: worst case is 51966 + 51966 + 32767 = 136699, which overflows
// an 18-bit signed sum and would wrap BEFORE the clamp could see it.
wire signed [18:0] snd_sum     = 19'($signed(opll_scaled) >>> 7)
                               + 19'($signed(scc_scaled)  >>> 7)
                               + 19'($signed(cpsg_scaled) >>> 7);
assign sound = (snd_sum > 19'sd32767)  ? 16'sh7FFF :
               (snd_sum < -19'sd32768) ? 16'sh8000 : 16'(snd_sum);
assign debug_FDC_req = FDC_req;

logic [7:0] mapper_slot[4];
wire mapper_en, mapper_rd, mapper_wr;
wire [7:0] slot_mapper_dout;
wire [7:0] yamanooto_dout = mapper_yamanooto_dout_en ? mapper_yamanooto_dout : 8'hFF;

assign mapper_en = (cpu_addr == 16'hFFFF & bios_config.slot_expander_en[active_slot] & mapper_mask[active_slot] & cpu_mreq );
assign mapper_rd =  mapper_en & cpu_rd;
//  A write to 0FFFFh in an expanded slot latches the subslot register and must
//  go NOWHERE ELSE: the expander decodes the address and the selected subslot's
//  memory is not written.  Without this term mem_unmaped stayed 0 for writes, so
//  sdram_ce/ram_rnw also committed the byte to memory -- for a page-3 RAM block
//  that is byte 3FFFh of whatever mapper segment is in page 3, silently rewritten
//  by every ENASLT/RDSLT/CALSLT (thousands per second under DOS 2) and read back
//  wrong the moment that same segment is viewed through page 0, 1 or 2.
//  Confirmed against openMSX by sentinel (peer session, 2026-09-20): a byte
//  planted under CPU 0FFFFh survived 10,619 FFFFh writes unchanged.
assign mapper_wr =  mapper_en & cpu_wr;
assign slot_mapper_dout  =  mapper_rd ? ~mapper_slot[active_slot] : 8'hFF;
always @(posedge clk) begin
   if (reset) begin
      mapper_slot[0] <= 8'h00;
      mapper_slot[1] <= 8'h00;
      mapper_slot[2] <= 8'h00;
      mapper_slot[3] <= 8'h00;
   end else begin
      if (mapper_en & cpu_wr )
         mapper_slot[active_slot] <= cpu_dout;
   end
end


mapper_typ_t        mapper;
device_typ_t        device;

wire          [1:0] block      = cpu_addr[15:14];
wire          [1:0] subslot    = mapper_slot[active_slot][(3'd2 * block) +:2];
wire          [5:0] layout_id  = {active_slot, subslot, block};
assign              main_rom0  = (layout_id == 6'd0);
wire          [3:0] ref_ram    = slot_layout[layout_id].ref_ram;
wire          [1:0] ref_sram   = slot_layout[layout_id].ref_sram;
wire          [1:0] offset_ram = slot_layout[layout_id].offset_ram;
wire                cart_num   = slot_layout[layout_id].cart_num;
wire                external   = slot_layout[layout_id].external;
assign              device     = slot_layout[layout_id].device;
assign              mapper     = selected_mapper[cart_num] == MAPPER_UNUSED 
                               & device == DEVICE_ROM 
                               & external                                     ? MAPPER_UNUSED : slot_layout[layout_id].mapper;                              
wire         [26:0] base_ram   = lookup_RAM[ref_ram].addr;
wire         [15:0] size       = lookup_RAM[ref_ram].size;  //16kB * size
wire                ram_ro     = lookup_RAM[ref_ram].ro;
wire         [17:0] base_sram  = lookup_SRAM[ref_sram].addr;
//  A ROM cart in slot B has no SRAM (memory_upload gives one only to slot A's ROM,
//  because both slots' ROM carts would otherwise share bank 0).  But memory_upload
//  does not ASSIGN slot B's ROM a ref_sram either, so its blocks inherit whatever
//  the previous record left there -- slot A's FM-PAC (1) or the machine's own SRAM
//  (3) -- and an ASCII8/16 game in slot B that enables "its" SRAM reads and writes
//  that device's instead.  No bank is free to point it at (an expanded slot B can
//  hold an FM-PAC in another sub-slot, on bank 2), so the rule is applied here,
//  where the size is used: in slot B only FM-PAC and GameMaster2 see an SRAM.
wire                sram_denied = external & cart_num & (mapper != MAPPER_FMPAC) & (mapper != MAPPER_GM2);
wire         [15:0] size_sram  = sram_denied ? 16'd0 : lookup_SRAM[ref_sram].size;

`ifndef KNOB
wire kanji_sdram_rq = device_kanji_ram_req;   // kanji.sv: rise one clk21m after the select
`else
wire kanji_sdram_rq = device_kanji_ram_ce;    // sim only: the request as before the fix
`endif
`ifndef KDLY
wire kanji_sel = device_kanji_ram_ce;
`else
//  sim only (sim/fullsys, -DKDLY): the address select one clk_sdram later than the
//  request it comes with -- the board's suspected IORQ race, made explicit.  The
//  clock is the bench's: msx.sv does not connect this module's clk_sdram port (it
//  is 0 here), and the first KDLY run, clocked by it, never selected the kanji
//  address at all.
logic kanji_sel_d = 1'b0;
always @(posedge tb.clk_sdram) kanji_sel_d <= device_kanji_ram_ce;
wire kanji_sel = device_kanji_ram_ce & kanji_sel_d;
`endif
assign ram_addr   = kanji_sel           ? device_kanji_addr                                   :
                                          (sram_cs ? 27'(base_sram) : base_ram) + mapper_addr ;

wire cart_ascii8  = mapper == MAPPER_ASCII8  | mapper == MAPPER_KOEI | mapper == MAPPER_WIZARDY;
wire cart_ascii16 = mapper == MAPPER_ASCII16 | mapper == MAPPER_RTYPE;
wire cart_neo8    = mapper == MAPPER_NEO8;
wire cart_neo16   = mapper == MAPPER_NEO16;

//  Split in two so the SRAM bound below can be taken from the address a mapper
//  actually produced.  Folding it into mapper_addr instead would make
//  mem_unmaped depend on mapper_addr and mapper_addr depend on mem_unmaped.
wire [26:0] mapper_addr = mem_unmaped ? 27'hDEAD : mapper_addr_raw;
wire [26:0] mapper_addr_raw =
                          mapper == MAPPER_NONE       ? 27'(mapper_none_addr)       :
                          mapper == MAPPER_RAM        ? 27'(mapper_ram_addr)        :
                          mapper == MAPPER_LINEAR     ? 27'(mapper_linear_addr)     :
                          mapper == MAPPER_OFFSET     ? 27'(mapper_offset_addr)     :
                          mapper == MAPPER_KONAMI     ? 27'(mapper_konami_addr)     :
                          mapper == MAPPER_KONAMI_SCC ? 27'(mapper_konami_scc_addr) :
                          mapper == MAPPER_FMPAC      ? 27'(fmpac_addr)             :
                          mapper == MAPPER_MFRSD1     ? 27'(mapper_mfrsd1_addr)     :
                          mapper == MAPPER_MFRSD2     ? 27'(mapper_mfrsd2_addr)     :
                          mapper == MAPPER_MUPACK     ? 27'(mapper_mupack_addr)     :
                          mapper == MAPPER_MFRSD3     ? 27'(mapper_mfrsd3_addr)     :
                          mapper == MAPPER_MSXDOS2    ? 27'(mapper_msxdos2_addr)    :
                          mapper == MAPPER_TRFDC      ? 27'(mapper_msxdos2_addr)    :   // turbo R disk ROM: same banked page 1, WD2793 regs alongside
                          mapper == MAPPER_PANASONIC  ? 27'(mapper_panasonic_addr)  :   // turbo R 3-3 firmware: 8 regions of 8kB over the whole space
                          mapper == MAPPER_HALNOTE    ? 27'(mapper_halnote_addr)    :
                          cart_ascii8                 ? 27'(mapper_ascii8_addr)     :
                          cart_ascii16                ? 27'(mapper_ascii16_addr)    :
                          mapper == MAPPER_ASCII16X   ? 27'(mapper_ascii16x_addr)   :
                          cart_neo8                   ? mapper_neo8_addr            :
                          cart_neo16                  ? mapper_neo16_addr           :
                          mapper == MAPPER_YAMANOOTO  ? 27'(mapper_yamanooto_addr)  :
                          mapper == MAPPER_Y8960      ? 27'(mapper_y8960_addr)      :
                          mapper == MAPPER_GM2        ? 27'(mapper_gm2_addr)        :
                                                        27'hDEAD                    ;

assign cpu_din          = mapper_ram_dout                        //IO
                        & mapper_mfrsd2_dout                     //IO
                        & mapper_mupack_dout                     //IO
                        & slot_mapper_dout                       //UNMAPPED
                        & mapper_mfrsd3_dout                     //UNMAPPED
                        & fm_pac_dout                            //UNMAPPED
                        & d_to_cpu_FDC                           //UNMAPPED
                        & scc_sound_dout                         //UNMAPPED
                        & yamanooto_dout                         //UNMAPPED
                        & y8960_dout                             //UNMAPPED + IO
                        & psg_dout                               //IO (cart PSG read, port 12H)
                        & flash_dout
                        & d_to_cpu_reset_status                  //IO
                        & d_to_cpu_midi                          //IO E9h (GT MSX-MIDI status)
                        & d_to_cpu_matsushita                    //IO 40H/41H
                        & mapper_panasonic_dout                  //UNMAPPED (turbo R 3-3 mapper read-back)
                        & (mem_unmaped  ? 8'hFF : ram_dout);

//  ~ffff_reg: the expander register at FFFF by its address, which is out a clk21m
//  before the strobe.  mem_unmaped also covers it (mapper_rd/mapper_wr), but those
//  are qualified by the strobe, and on the 128.86 MHz fit that gate settles after
//  the request (T80 MREQ_n 16.3 ns, NextZ80 15.3 ns, slow model): the controller's
//  first edge saw a request and an FFFF write landed on the page-3 segment's 3FFFh
//  (fullsys INJ_UNMAP; docs/evidence_20261018/field_race_ae02602.txt).  Same
//  decode as mapper_en without cpu_mreq, so the value of sdram_ce does not change.
//  The Y8960's block is its BIOS image padded with its RAM, so the loader marks it
//  read-only; the cartridge's mapper says which banks are RAM.
wire ram_wr_ok = ~ram_ro | (mapper == MAPPER_Y8960 & y8960_mem_writable);
wire ffff_reg = cpu_addr == 16'hFFFF & bios_config.slot_expander_en[active_slot] & mapper_mask[active_slot];
assign sdram_ce = (sdram_size != 2'd0 & ~sram_cs) & ((cpu_mreq & (cpu_rd | (cpu_wr & ram_wr_ok)) & mapper != MAPPER_UNUSED & ~mem_unmaped & ~ffff_reg) | kanji_sdram_rq | mapper_ascii16x_prog_we | mapper_yamanooto_prog_we);
assign bram_ce  = (sdram_size == 2'd0 | sram_cs)  & ((cpu_mreq & (cpu_rd | (cpu_wr & (ram_wr_ok | sram_cs))) & mapper != MAPPER_UNUSED & ~mem_unmaped) | device_kanji_ram_ce);
assign ram_rnw  = ~((sram_cs & sram_wr) | (~sram_cs & cpu_wr & cpu_mreq & ram_wr_ok) | mapper_ascii16x_prog_we | mapper_yamanooto_prog_we);

assign ram_din  = cpu_dout;

//  A device addresses its own SRAM and nothing else.  The pack hands each one a
//  base and a size; the address below is a plain add, so without this bound a
//  device that runs past its allocation walks straight into whichever one
//  follows -- and that corruption is then written back to the .sav and survives
//  the next boot.  Refuse the access instead, which reads FF and writes nothing.
//  size is in kB (memory_upload.sv:486 divides the pack's byte count by 1024).
wire [26:0] sram_bytes = 27'(size_sram) << 10;
wire        sram_over  = sram_cs & (mapper_addr_raw >= sram_bytes);

wire mem_unmaped = sram_over                | 
                   mapper_konami_unmaped     | 
                   mapper_konami_scc_unmaped |
                   fmpac_mem_unmaped         | 
                   mapper_mfrsd1_unmaped     | 
                   mapper_mfrsd3_unmaped     | 
                   mapper_ascii8_unmaped     | 
                   mapper_ascii16_unmaped    |
                   mapper_ascii16x_unmaped   |
                   mapper_neo8_unmaped       |
                   mapper_neo16_unmaped      |
                   mapper_yamanooto_unmaped  |
                   mapper_y8960_unmaped      |
                   mapper_msxdos2_unmaped    | 
                   mapper_halnote_unmaped    | 
                   mapper_panasonic_unmaped  | 
                   mapper_rd                 |
                   mapper_wr                 |
                   FDC_req                   |
                   flash_rq                  ;
                   
wire [3:0] mapper_mask = mapper_mfrd_mask;
wire sram_cs     = fmpac_sram_cs | gm2_sram_cs | ascii16_sram_cs | ascii8_sram_cs | halnote_sram_cs | panasonic_sram_cs;
wire sram_wr     = fmpac_sram_wr | gm2_sram_wr | ascii16_sram_wr | ascii8_sram_wr | halnote_sram_wr | panasonic_sram_wr;

//MAPPER NONE
wire [26:0] mapper_none_addr = 27'(cpu_addr[13:0]) + (27'(offset_ram) << 14);

//MAPPER LINEAR
wire [26:0] mapper_linear_addr = 27'(cpu_addr[15:0]) & ((27'(size) << 14)-27'd1);

//NONE 
wire [26:0] mapper_offset_addr  = 27'({(cpu_addr[15:14] - offset_ram),cpu_addr[13:0]});
//wire mapper_offset_unmaped      = cpu_addr[15:14] < offset_ram; //TODO podminit mapperem

wire [24:0] mapper_msxdos2_addr;
wire        mapper_msxdos2_unmaped;
mapper_msxdos2 msxdos2
(
   .rom_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_MSXDOS2 | mapper == MAPPER_TRFDC),
   .win_7ff0_only(mapper == MAPPER_TRFDC),
   .mem_unmaped(mapper_msxdos2_unmaped),
   .mem_addr(mapper_msxdos2_addr),
   .*
);

wire [24:0] mapper_panasonic_addr;
wire        mapper_panasonic_unmaped;
wire        panasonic_sram_cs, panasonic_sram_wr;
wire  [7:0] mapper_panasonic_dout;
mapper_panasonic panasonic
(
   .rom_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_PANASONIC),
   .sram_kb(size_sram),
   .mem_unmaped(mapper_panasonic_unmaped),
   .mem_addr(mapper_panasonic_addr),
   .sram_cs(panasonic_sram_cs),
   .sram_we(panasonic_sram_wr),
   .dout(mapper_panasonic_dout),
   .*
);

wire [24:0] mapper_halnote_addr;
wire        mapper_halnote_unmaped;
wire        halnote_sram_cs, halnote_sram_wr;
mapper_halnote halnote
(
   //.rom_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_HALNOTE),
   .mem_unmaped(mapper_halnote_unmaped),
   .mem_addr(mapper_halnote_addr),
   .sram_cs(halnote_sram_cs),
   .sram_we(halnote_sram_wr),
   .*
);

wire flash_rq;
wire [7:0] flash_dout;
// A cart that owns its own SDRAM region (not the shared MFRSD chip window): its
// erase must be clamped to that region and it reports the AMD manufacturer id.
wire own_flash_rq = (mapper_ascii16x_flash_rq | mapper_yamanooto_flash_rq)
                  & ~mapper_mfrsd0_flash_rq & ~mapper_mfrsd3_flash_rq;
flash flash 
(
   .clk(clk),
   .clk_sdram(clk_sdram),
   .addr(23'(mapper_mfrsd0_flash_rq   ? flash_mfrsd0_addr            :
             mapper_mfrsd3_flash_rq   ? flash_mfrsd3_addr            :
             mapper_ascii16x_flash_rq ? mapper_ascii16x_flash_addr   :
             mapper_yamanooto_flash_rq ? mapper_yamanooto_flash_addr :
                                        flash_mfrsd1_addr             )),
   .din(cpu_dout),
   .dout(flash_dout),
   .data_valid(flash_rq),
   .we(cpu_mreq & cpu_wr),
   // The mappers that run their own program FSM already know which write is
   // data; flash.sv must not decode those as command cycles (flash.sv data_phase).
   .data_phase(flash16x_prog_phase),
   .ce(((mapper_mfrsd3_flash_rq | mapper_mfrsd1_flash_rq | mapper_mfrsd0_flash_rq) & |(cart_device[cart_num] & DEV_FLASH)) |
       mapper_ascii16x_flash_rq | mapper_yamanooto_flash_rq),
   .sdram_addr(flash_addr),
   .sdram_din(flash_din),
   .sdram_req(flash_req),
   .sdram_ready(flash_ready),
   .sdram_done(flash_done),
   .sdram_offset((mapper_ascii16x_flash_rq | mapper_yamanooto_flash_rq) ? 27'(base_ram) : mfrsd_base_ram[0]),
   // AMD/Spansion id + CFI: both the ASCII16X cart and Yamanooto are AMD-family.
   .amd_family(own_flash_rq),
   // Bottom-boot is NOT a per-cart property here: openMSX models all three parts
   // with the same map -- 8 x 8KB then 127 x 64KB.  ASCII16X S29GL064S70TFI040,
   // Yamanooto S29GL064N90TFI04, MFRSD-SD M29W640GB.  Gating this on the ASCII16X
   // path alone is what left MFRSD scaling an 8KB sector index by 16 bits.
   .boot_sector(1'b1),
   // Region byte-size the erase may not exceed: the owning cart's own ROM area,
   // or the full 8MB chip window for the MFRSD paths (their region is 8MB).
   .erase_limit(own_flash_rq ? 27'(size) << 14 : 27'h800000),
   .debug_erase(debug_erase)
);


wire [26:0] mfrsd_base_ram[2];
wire [22:0] flash_mfrsd0_addr;
wire        mapper_mfrsd0_flash_rq;
mapper_mfrsd0 mfrsd0
(
   .cs(device == DEVICE_MFRSD0),
   .mfrsd_base_ram(mfrsd_base_ram),
   .flash_addr(flash_mfrsd0_addr),
   .flash_rq(mapper_mfrsd0_flash_rq),
   .*
);

wire  [3:0] mapper_mfrd_mask;
wire [26:0] mapper_mfrsd1_addr;
wire        mapper_mfrsd1_unmaped;
wire  [7:0] mfrsd_configReg; 
wire [22:0] flash_mfrsd1_addr;
wire        mapper_mfrsd1_flash_rq;
wire        mapper_mfrdsd1_sccMode, mapper_mfrdsd1_sccReq;
mapper_mfrsd1 mfrsd1
(
   .slot(active_slot),
   .cs(mapper == MAPPER_MFRSD1), 
   .din(cpu_dout),
   .configReg(mfrsd_configReg),
   .mfrsd_base_ram(mfrsd_base_ram[0]),
   .mapper_mask(mapper_mfrd_mask),
   .mem_addr(mapper_mfrsd1_addr),
   .mem_unmaped(mapper_mfrsd1_unmaped),
   .flash_addr(flash_mfrsd1_addr),
   .flash_rq(mapper_mfrsd1_flash_rq),
   .scc_mode(mapper_mfrdsd1_sccMode),
   .scc_req(mapper_mfrdsd1_sccReq),
   .*
);

wire [21:0] mapper_mfrsd2_addr;
wire  [7:0] mapper_mfrsd2_dout;
mapper_mfrsd2 mfrsd2
(
   .mapper_dout(mapper_mfrsd2_dout),
   .mem_addr(mapper_mfrsd2_addr),
   .en(|(cart_device[cart_num] & DEV_MFRSD2)),
   .*
);

wire [26:0] mapper_mfrsd3_addr;
wire [22:0] flash_mfrsd3_addr;
wire        mapper_mfrsd3_unmaped, mfrsd3_oe;
wire  [7:0] mapper_mfrsd3_dout;
wire        mapper_mfrsd3_flash_rq;
mapper_mfrsd3 mfrsd3
(
   .cs(mapper == MAPPER_MFRSD3), 
   .din(cpu_dout),
   .mem_addr(mapper_mfrsd3_addr),
   .flash_addr(flash_mfrsd3_addr),
   .mem_unmaped(mapper_mfrsd3_unmaped),
   .sd_tx(sd_tx),
   .sd_rx(sd_rx),
   .d_from_sd(d_from_sd),
   .mfrsd_base_ram(mfrsd_base_ram[0]),
   .configReg(mfrsd_configReg),
   .mapper_dout(mapper_mfrsd3_dout),
   .flash_rq(mapper_mfrsd3_flash_rq),
   .sd_hold(sd_hold),
   .sd_txdata(d_to_sd),
   .*
);

//  MU-PACK's 256kB memory mapper.  Its own instance, not mfrsd2's: every mapper sees
//  every FCh-FFh write (they are I/O), so sharing registers is not the problem -- the
//  SIZE is.  mfrsd2 is 512kB (32 blocks) and would send segments 16-31 outside a 256kB
//  region, where the real cartridge decodes 4 bits and wraps 16 to 0; the read-back's
//  upper bits (| ~(count-1)) differ as well.  Read-back is enabled wherever the pack
//  put the cartridge, and ANDs with the others like every mapper here.
wire [21:0] mapper_mupack_addr;
wire  [7:0] mapper_mupack_dout;
msx2_ram_mapper mupack_ram_mapper
(
   .en(|((cart_device[0] | cart_device[1]) & DEV_MUPACK_RAM)),
   .ram_block_count(8'd16),
   .mapper_dout(mapper_mupack_dout),
   .mapper_addr(mapper_mupack_addr),
   .*
);

//MAPPER MSX RAM
wire [21:0] mapper_ram_addr;
wire  [7:0] mapper_ram_dout;
msx2_ram_mapper msx2_ram_mapper
(
   .en(bios_config.MSX_typ == MSX2),
   .ram_block_count(bios_config.ram_size),
   .mapper_dout(mapper_ram_dout),
   .mapper_addr(mapper_ram_addr),
   .*
);

wire [24:0] mapper_konami_addr;
wire        mapper_konami_unmaped;
cart_konami konami
(
   .rom_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_KONAMI),
   .mem_unmaped(mapper_konami_unmaped),
   .mem_addr(mapper_konami_addr),
   .*
);

wire [24:0] mapper_ascii8_addr;
wire        mapper_ascii8_unmaped;
wire        ascii8_sram_cs, ascii8_sram_wr;
cart_ascii8 ascii8
(
   .rom_size(25'(size) << 14),
   .cpu_addr(cpu_addr),
   .din(cpu_dout),
   .cs(cart_ascii8),
   .mem_unmaped(mapper_ascii8_unmaped),
   .mem_addr(mapper_ascii8_addr),
   .sram_cs(ascii8_sram_cs),
   .sram_we(ascii8_sram_wr),
   .*
);

wire [24:0] mapper_ascii16_addr;
wire        mapper_ascii16_unmaped;
wire        ascii16_sram_cs, ascii16_sram_wr;
cart_ascii16 ascii16
(
   .rom_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(cart_ascii16),
   .mem_unmaped(mapper_ascii16_unmaped),
   .mem_addr(mapper_ascii16_addr),
   .sram_cs(ascii16_sram_cs),
   .sram_we(ascii16_sram_wr),
   .*
);

wire [26:0] mapper_neo8_addr, mapper_neo16_addr;
wire        mapper_neo8_unmaped, mapper_neo16_unmaped;
cart_neo #(.BANK16(0)) neo8
(
   .rom_size(27'(size) << 14),
   .din(cpu_dout),
   .cs(cart_neo8),
   .mem_unmaped(mapper_neo8_unmaped),
   .mem_addr(mapper_neo8_addr),
   .*
);
cart_neo #(.BANK16(1)) neo16
(
   .rom_size(27'(size) << 14),
   .din(cpu_dout),
   .cs(cart_neo16),
   .mem_unmaped(mapper_neo16_unmaped),
   .mem_addr(mapper_neo16_addr),
   .*
);

wire [24:0] mapper_ascii16x_addr;
wire        mapper_ascii16x_unmaped;
wire [22:0] mapper_ascii16x_flash_addr;
wire        mapper_ascii16x_flash_rq;
wire        mapper_ascii16x_prog_we;   // validated JEDEC byte-program data write -> SDRAM
wire        mapper_ascii16x_prog_phase;
cart_ascii16x ascii16x
(
   .rom_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_ASCII16X),
   .mem_unmaped(mapper_ascii16x_unmaped),
   .mem_addr(mapper_ascii16x_addr),
   .flash_addr(mapper_ascii16x_flash_addr),
   .flash_rq(mapper_ascii16x_flash_rq),
   .prog_we(mapper_ascii16x_prog_we),
   .prog_phase(mapper_ascii16x_prog_phase),
   .*
);

wire [24:0] mapper_yamanooto_addr;
wire        mapper_yamanooto_unmaped;
wire  [7:0] mapper_yamanooto_dout;
wire        mapper_yamanooto_dout_en;
wire        mapper_yamanooto_sccReq;
wire  [1:0] mapper_yamanooto_sccMode;
wire        mapper_yamanooto_wren;
wire [22:0] mapper_yamanooto_flash_addr;
wire        mapper_yamanooto_flash_rq;
wire        mapper_yamanooto_prog_we;   // validated JEDEC byte-program data write -> SDRAM
wire        mapper_yamanooto_prog_phase;
cart_yamanooto yamanooto
(
   .mem_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_YAMANOOTO),
   .mem_unmaped(mapper_yamanooto_unmaped),
   .mem_addr(mapper_yamanooto_addr),
   .cart_dout(mapper_yamanooto_dout),
   .cart_dout_en(mapper_yamanooto_dout_en),
   .scc_req(mapper_yamanooto_sccReq),
   .scc_mode(mapper_yamanooto_sccMode),
   .flash_wr_en(mapper_yamanooto_wren),
   .flash_addr(mapper_yamanooto_flash_addr),
   .flash_rq(mapper_yamanooto_flash_rq),
   .prog_we(mapper_yamanooto_prog_we),
   .prog_phase(mapper_yamanooto_prog_phase),
   .*
);

// ---------------------------------------------------------------------------------
// Y8960 Cartridge (github.com/hra1129/Y8960_Cartridge).  A ROM loaded with the
// "Y8960" mapper is its BIOS.  The cartridge brings SSG2, the OPM, a timer and its
// mapper; its SSG1, OPLL, OPL2 + ADPCM and SCC are the machine's PSG, OPLL, MSX-AUDIO
// and the slot's SCC (y8960_cart.sv).  One instance, held in reset while no such
// cartridge is in a slot.
// ---------------------------------------------------------------------------------
assign      y8960_present = |((cart_device[0] | cart_device[1]) & DEV_Y8960);
wire        y8960_cs      = mapper == MAPPER_Y8960;
wire  [4:0] y8960_bank;
wire        y8960_mem_cs, y8960_mem_writable;
wire  [7:0] y8960_cart_dout;
wire        y8960_cart_dout_en;
wire signed [23:0] y8960_al, y8960_ar;
wire        y8960_en_ssg, y8960_en_opll, y8960_en_opl2, y8960_en_opm, y8960_en_timer;
wire        y8960_scc_req, y8960_opll_mio_wr;

y8960_cart y8960
(
   .clk(clk),
   .reset(reset | ~y8960_present),
   .cpu_addr(cpu_addr),
   .cpu_din(cpu_dout),
   .cpu_iorq(cpu_iorq & ~cpu_m1),
   .cpu_mreq_cs(cpu_mreq & y8960_cs),
   .cpu_rd(cpu_rd),
   .cpu_wr(cpu_wr),
   .dout(y8960_cart_dout),
   .dout_en(y8960_cart_dout_en),
   .irq(y8960_irq),
   .mem_bank(y8960_bank),
   .mem_cs(y8960_mem_cs),
   .mem_writable(y8960_mem_writable),
   .scc_req(y8960_scc_req),
   .ssg_mio_wr(y8960_ssg_mio_wr),
   .opl2_mio_wr(y8960_opl2_mio_wr),
   .opll_mio_wr(y8960_opll_mio_wr),
   .vol_ssg(y8960_vol_ssg),
   .vol_opll(y8960_vol_opll),
   .vol_opl2(y8960_cart_vol_opl2),
   .vol_scc(y8960_vol_scc),
   .io_en_ssg(y8960_en_ssg),
   .io_en_opll(y8960_en_opll),
   .io_en_opl2(y8960_en_opl2),
   .io_opl2_sel(y8960_opl2_sel),
   .io_en_opm(y8960_en_opm),
   .io_en_timer(y8960_en_timer),
   .pcm_io(y8960_pcm_io),
   .pcm_out(y8960_pcm),
   .muted(y8960_cart_muted),
   .audio_l(y8960_al),
   .audio_r(y8960_ar),
   .audio_valid()
);

wire [26:0] mapper_y8960_addr    = {9'd0, y8960_bank, cpu_addr[12:0]};
//  Outside 4000h-BFFFh, in the SCC register bank (#63), and wherever the cartridge
//  itself answers the read (7FFFh), the block is not on the bus.
wire        mapper_y8960_unmaped = y8960_cs & cpu_mreq & (~y8960_mem_cs | y8960_cart_dout_en);
wire  [7:0] y8960_dout           = y8960_cart_dout_en ? y8960_cart_dout : 8'hFF;
assign      y8960_dout_io        = y8960_cart_dout_en & cpu_iorq;
assign      y8960_io_en          = {y8960_en_timer, y8960_en_opm, y8960_en_opl2, y8960_en_opll, y8960_en_ssg};

//  24-bit mixer output to the core's 16 bits.  The mixer carries a chip's 16-bit
//  sample in bits [23:8] at volume 128 (x1.0) and clips the sum itself, so the top
//  16 bits are the chips at their own level.
logic signed [15:0] y8960_l_r, y8960_r_r;
always_ff @(posedge clk) begin
   y8960_l_r <= y8960_present ? y8960_al[23:8] : 16'sd0;
   y8960_r_r <= y8960_present ? y8960_ar[23:8] : 16'sd0;
end
assign y8960_l = y8960_l_r;
assign y8960_r = y8960_r_r;

wire [20:0] mapper_konami_scc_addr;
wire        mapper_konami_scc_unmaped;
wire        mapper_konami_scc_sccReq;
wire  [1:0] mapper_konami_scc_sccMode;
cart_konami_scc konami_scc
(
   .mem_size(25'(size) << 14),
   .din(cpu_dout),
   .cs(mapper == MAPPER_KONAMI_SCC),
   .mem_unmaped(mapper_konami_scc_unmaped),
   .mem_addr(mapper_konami_scc_addr), 
   .sccDevice(|(cart_device[cart_num] & DEV_SCC2)) ,          // addressed cart
   .scc2_slot({|(cart_device[1] & DEV_SCC2), |(cart_device[0] & DEV_SCC2)}),  // per slot, like sccPlusChip
   .scc_req(mapper_konami_scc_sccReq),
   .scc_mode(mapper_konami_scc_sccMode),
   .*
);

wire        [7:0] scc_sound_dout;
wire signed [15:0] scc_wave;
scc_sound scc_sound
(
   .cs(mapper_konami_scc_sccReq | mapper_mfrdsd1_sccReq | mapper_yamanooto_sccReq | y8960_scc_req),
   .cpu_rd(cpu_rd),
   .cpu_wr(cpu_wr),
   .cpu_mreq(cpu_mreq),
   .cpu_addr(cpu_addr),
   .din(cpu_dout),
   .scc_dout(scc_sound_dout),
   // scc_en only reaches scc_sound's oe, and oe feeds nothing but the wave mix
   // (scc_sound.sv:23) -- muting here leaves register access and chip state alone.
   .oe({|(cart_device[1] & (DEV_SCC | DEV_SCC2)) & scc_en[1] & ~y8960_mute_scc[1],
        |(cart_device[0] & (DEV_SCC | DEV_SCC2)) & scc_en[0] & ~y8960_mute_scc[0]}),
   .wave(scc_wave),
   .sccPlusChip({|(cart_device[1] & DEV_SCC2), |(cart_device[0] & DEV_SCC2)}),
   // NOT gated on the *_sccReq strobes.  Those are only true during a bus cycle,
   // but IKASCC consumes i_SCCP_MODE continuously in its audio path, so a gated
   // value reads Compatible between accesses and ch5 then latches ch4's waveform
   // (IKASCC_player_s.v:309) -- the defect be52736 fixed for konami_scc, reached
   // by another route.  Yamanooto and konami_scc both emit a stable per-cart pair,
   // and for a given cart only one mapper is ever active so the others sit at
   // their reset 0; OR-ing them is therefore exact.
   // MFRSD is reached through its own SD-card menu, not the slot-B mapper
   // dropdown, so it only ever occupies cart 0 and {1'b0, ...} is correct for it.
   .sccPlusMode(mapper_yamanooto_sccMode | mapper_konami_scc_sccMode
                | {1'b0, mapper_mfrdsd1_sccMode}),
   .debug_scc_wr(debug_scc_wr),
   .*
);
wire [24:0] mapper_gm2_addr;
wire        gm2_sram_cs, gm2_sram_wr;
cart_gamemaster2 cart_gamemaster2
(
   .din(cpu_dout),
   .cs(mapper == MAPPER_GM2),
   .sram_we(gm2_sram_wr),
   .sram_cs(gm2_sram_cs),
   .mem_addr(mapper_gm2_addr),
   .*
);

wire  [7:0] fm_pac_dout;
wire [24:0] fmpac_addr;
wire        fmpac_req, fmpac_mem_unmaped, fmpac_sram_cs, fmpac_sram_wr;
wire  [1:0] fmpac_opll_io_enable, fmpac_opll_wr; 
cart_fm_pac fm_pac
(
   .din(cpu_dout),
   .mapper_dout(fm_pac_dout),  
   .cs(mapper == MAPPER_FMPAC),
   .sram_we(fmpac_sram_wr),
   .sram_cs(fmpac_sram_cs),
   .mem_unmaped(fmpac_mem_unmaped),
   .mem_addr(fmpac_addr),
   .opll_wr(fmpac_opll_wr),
   .opll_io_enable(fmpac_opll_io_enable),
   .*
);

wire opll_io_wr  = cpu_addr[7:1] == 7'b0111110 & cpu_iorq & ~cpu_m1 & cpu_wr; //7C - 7D
// FM-PAC memory-mapped OPLL pair 0x(7/B)FF4-5 as a COMBINATIONAL window —
// fmpac_opll_wr is registered one clk late in fm_pac.sv and misses the T80
// WAIT_n sample edge, so neither the guard scoping nor the pacer may use it
// for classification/arming.  (It stays the actual write strobe to the chip.)
wire fmpac_opll_win = (mapper == MAPPER_FMPAC) & cpu_mreq & cpu_addr[13:1] == 13'h1FFA;

//  -----------------------------------------------------------------------------
//  -- TURBO OPLL PACER
//  -----------------------------------------------------------------------------
// The bus guard fixes the WIDTH of one OPLL write; it cannot fix the GAP to
// the next one.  IKAOPLL (like the real YM2413) takes a CPU write into a
// single temporary latch (IKAOPLL_reg.v dbus_inlatch) and only commits it
// when the internal 18-slot rotation reaches the target register — up to
// 72 XIN cycles later.  The datasheet therefore demands 12 XIN after an
// address write and 84 XIN after a data write, and MSX-MUSIC drivers keep
// that spec with SOFTWARE delay loops — which shrink at turbo, so a second
// write clobbers the uncommitted latch and the music corrupts.
// This pacer enforces the spec in hardware, mirroring the VDP pacer: while
// the gap from the previous OPLL write has not elapsed, the write strobe to
// the chip is masked and msx.sv holds the CPU via opll_pace_n; once granted,
// the hold persists until one clk_en edge has passed with the strobe visible
// (= the capture guarantee the guard gives every slow window).  Gated on
// cpu_turbo, so stock stays bit-identical.  Music-register writes thus run
// at stock speed under turbo — exactly what the drivers' delay loops did.
localparam [9:0] OPLL_GAP_ADDR = 10'd72;    // 12 XIN * 6 clk21m
localparam [9:0] OPLL_GAP_DATA = 10'd504;   // 84 XIN * 6 clk21m

wire opll_win = opll_io_wr | (fmpac_opll_win & cpu_wr) | y8960_opll_mio_wr;   // any OPLL-bound write window
logic [9:0] opll_gap   = '0;
logic       opll_grant = 1'b0;
logic       opll_done  = 1'b0;   // chip-visible strobe has spanned a clk_en edge
logic       opll_a0    = 1'b0;   // A0 of the granted write, for the reload value
always @(posedge clk) begin
   if (reset) begin
      opll_gap <= '0; opll_grant <= 1'b0; opll_done <= 1'b0;
   end else if (~opll_win) begin
      // window closed: a granted+captured write starts the spec gap
      if (opll_grant & opll_done) opll_gap <= opll_a0 ? OPLL_GAP_DATA : OPLL_GAP_ADDR;
      else if (|opll_gap)         opll_gap <= opll_gap - 1'd1;
      opll_grant <= 1'b0;
      opll_done  <= 1'b0;
   end else begin
      if (~opll_grant) begin
         if (~|opll_gap) begin
            opll_grant <= 1'b1;
            opll_a0    <= cpu_addr[0];
         end else opll_gap <= opll_gap - 1'd1;
      end else if (clk_en & opll_wr_chip) opll_done <= 1'b1;
   end
end
// At stock the gate is forced open and pace_n forced released, so the chip
// sees exactly the ungated strobes.  The counter itself always runs, so a
// mid-tune speed switch keeps the pacing history.
wire opll_wr_gate = ~cpu_turbo | opll_grant;
wire opll_wr_chip = (opll_io_wr | fmpac_opll_wr[0] | fmpac_opll_wr[1] | y8960_opll_mio_wr) & opll_wr_gate;
assign opll_pace_n = ~(cpu_turbo & opll_win & ~(opll_grant & opll_done));

wire signed [15:0] sound_OPL_int, sound_OPL_EXT[2];
wire signed [15:0] sound_opll;
opll opll
(
   .rst(reset),
   .clk(clk),
   .cen(clk_en),
   .din(cpu_dout),
   .addr(cpu_addr[0]),
   //  [3] the Y8960 Cartridge: 7Ch/7Dh while its OPLL enabler (7FF6h) is set, or its 7FF4h/7FF5h
   .wr({4{opll_wr_gate}} & {(opll_io_wr & y8960_io_en[1]) | y8960_opll_mio_wr, opll_io_wr, (opll_io_wr & fmpac_opll_io_enable[1]) | fmpac_opll_wr[1] , (opll_io_wr & fmpac_opll_io_enable[0]) | fmpac_opll_wr[0]}),
   .cs({y8960_present, |(msx_device & DEV_OPL3), |(cart_device[1] & DEV_OPL3), |(cart_device[0] & DEV_OPL3)}),
   .sound(sound_opll)
);

//  -----------------------------------------------------------------------------
//  -- TURBO GUARD SCOPING
//  -----------------------------------------------------------------------------
// Memory-mapped destinations whose registers latch on ce_3m58 rather than the
// CPU rate — the only two families left in the design (device audit 20260825):
//   * SCC/SCC+ register windows: IKASCC samples freq/vol/mute/deform at
//     !mclkpcen_n (= ce_3m58_p).  Wave RAM is async and would be safe fast,
//     but the whole window stays slow — narrowing by cpu_addr[7] buys little
//     and interacts with the SCC+ ch5 remap.
//   * FM-PAC memory-mapped OPLL pair 0x(7/B)FF4-5: IKAOPLL phiM cen = clk_en.
//     Decoded here combinationally — fmpac_opll_wr is REGISTERED one clk late
//     in fm_pac.sv and must not be used for guard classification.
// The sccReq terms are strobe-gated; that is safe for the guard because its
// counter only advances while a strobe is low, so the classification is valid
// from the first counted cycle and constant across the window (address and
// mapper state are stable while the strobe is asserted).
// I/O cycles never consult this — msx.sv keeps ALL of them on the slow path.
//   * Y8960 Cartridge: its bus front end and chips take a write over several clk and
//     latch on the 3.58 MHz enable (SCC registers, 7FF0h-7FFFh, bank registers).  The
//     whole slot stays slow: the address alone decides it.
assign slow_dev = mapper_konami_scc_sccReq | mapper_mfrdsd1_sccReq | mapper_yamanooto_sccReq
                | fmpac_opll_win | y8960_cs;

wire        device_kanji_ram_ce;     // address select (ram_addr), bram_ce, the counters
wire        device_kanji_ram_req;    // SDRAM request: ram_ce, rise one clk21m later (kanji.sv)
wire [26:0] device_kanji_addr;
kanji kanji
(
   .addr(cpu_addr[7:0]),
   .din(cpu_dout),
   .cs(|(msx_device & DEV_KANJI)),
   .base_ram(lookup_RAM[msx_dev_ref_ram[0]].addr),
   .rom_size(lookup_RAM[msx_dev_ref_ram[0]].size),
   .mem_addr(device_kanji_addr),
   .ram_ce(device_kanji_ram_ce),
   .ram_req(device_kanji_ram_req),
   .*
);

wire [7:0] d_to_cpu_reset_status;
dev_reset_status dev_reset_status
(
   .cpu_addr(cpu_addr[7:0]),
   .cs(|(msx_device & DEV_RESET_STATUS)),
   .dout(d_to_cpu_reset_status),
   .*
);

wire [7:0] d_to_cpu_midi;
wire midi_gt  = |(msx_device & DEV_MIDI);
wire midi_mu  = |((cart_device[0] | cart_device[1]) & DEV_MIDI_EXT);
wire midi_ext = |(msx_device & DEV_MIDI_EXT);
dev_midi dev_midi
(
   .cpu_addr(cpu_addr[7:0]),
   //  Four ways in, one device (there is one MIDI OUT):
   //    GT     the FS-A1GT's built-in device (pack DEV_MIDI), always at E8h-EFh;
   //    MU     MU-PACK in a cart slot (subslot 2 carries DEV_MIDI_EXT): E2h-controlled;
   //    EXT    an E2h-controlled cartridge the machine pack declares;
   //    OSD    "MIDI" in the OSD, always at E8h-EFh (MIDI Interface 3).
   //  GT beats everything: a GT with MU-PACK chosen keeps its own device and E2h
   //  writes go nowhere.  Slot B still carries MU-PACK's ROM and mapper then (a 5
   //  saved on an ST, loaded on a GT; the menu cannot pick it on a GT).  Emptying
   //  slot B instead is not possible in one upload: the pack walks its SLOT records
   //  before its DEVICE records, so when slot B is filled the upload does not yet
   //  know the machine is a GT, and msx_device clears at every upload start --
   //  driving a second upload from it reloads forever.  Accepted as is.  MU-PACK beats the OSD row, which the menu hides while
   //  MU-PACK or GT is active.  EXT vs OSD is unchanged: the user asked for a
   //  device that is there, not one that waits for E2h.
   .cs(midi_gt | midi_mu | midi_ext | midi_io_en),
   .external(~midi_gt & (midi_mu | (midi_ext & ~midi_io_en))),
   .dout(d_to_cpu_midi),
   .int_n(midi_int_n),
   .midi_rx(midi_rx),
   .midi_tx(midi_tx),
   .*
);

wire [7:0] d_to_cpu_matsushita;
dev_matsushita dev_matsushita
(
   .cpu_addr(cpu_addr[7:0]),
   .cs(|(msx_device & DEV_MATSUSHITA)),
   .dout(d_to_cpu_matsushita),
   .turbo(msx_turbo_req),
   .*
);

wire signed [15:0] sound_psg;
wire  [7:0] psg_dout;
psg psg
(
   .cpu_addr(cpu_addr[7:0]),
   .cs({|(cart_device[1] & DEV_PSG), |(cart_device[0] & DEV_PSG)}),
   .sound(sound_psg),
   .dout(psg_dout),
   .*
);

always @(posedge clk) begin
    if (reset) begin
        flash16x_active <= 2'b00;
    end else if ((mapper == MAPPER_ASCII16X | mapper == MAPPER_YAMANOOTO) & cpu_mreq) begin
        flash16x_base[cart_num]   <= base_ram;
        flash16x_size[cart_num]   <= size;
        flash16x_active[cart_num] <= 1'b1;
    end
end

wire        FDC_req;
wire  [7:0] d_to_cpu_FDC;
// FDC on clk_en_cpu, NOT clk_en.  wd1793's `ce` port is documented as "ce at
// CPU clock rate" (wd1793.sv:28) and it EDGE-DETECTS the bus on that enable
// (wd1793.sv:271-387: old_wr/old_rd sampled under `if(ce)`, the write is only
// committed on the old_wr && !wre falling edge).  Unlike the SCC's level-based
// register capture, a single clock-enable edge inside the write window is NOT
// enough for it - it needs an edge with the strobe idle before AND after, i.e.
// a guaranteed idle gap, which WAIT_n fundamentally cannot create (WAIT_n can
// only lengthen the current cycle, never delay the next one's strobe).
// Clocking the whole wd1793 from the CPU rate keeps every CPU<->FDC timing
// RATIO identical to stock (bus handshake, watchdog, index counter and the
// main FSM all scale together), and is bit-identical when turbo is off.
// A dropped FDC write corrupts the user's disk image, so this one is not
// negotiable.
fdc fdc
(
   .clk(clk),
   .reset(reset),
   .clk_en(clk_en_cpu),
   .cs(device == DEVICE_FDC),
   .addr(cpu_addr[13:0]),
   .d_from_cpu(cpu_dout),
   .d_to_cpu(d_to_cpu_FDC),
   .output_en(FDC_req),
   .rd(cpu_rd & cpu_mreq),
   .wr(cpu_wr & cpu_mreq),
   .img_mounted(img_mounted),
   .img_size(img_size),
   .img_readonly(img_readonly),
   
   .sd_lba(sd_lba),
   .sd_rd(sd_rd),
   .sd_wr(sd_wr),
   .sd_ack(sd_ack),
   .sd_buff_addr(sd_buff_addr[8:0]),
   .sd_buff_dout(sd_buff_dout),
   .sd_buff_din(sd_buff_din),
   .sd_buff_wr(sd_buff_wr)
);

endmodule
