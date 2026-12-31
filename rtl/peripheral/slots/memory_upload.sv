module memory_upload
(
   input                       clk,
   output                      reset_rq,
   input                       ioctl_download,
   input                [15:0] ioctl_index,
   input                [26:0] ioctl_addr,
   input                       rom_eject,
   input                       reload,
   // Hold the staging FSM off while a .sav DMA owns SDRAM ch1 (MSX1.sv `saving`).
   // The pulse is latched, not dropped: the file is already in DDR3, so the load
   // simply starts when the save finishes.
   input                       hold_load,
   output logic         [27:0] ddr3_addr,
   output logic                ddr3_rd,
   output logic                ddr3_wr,
   input                 [7:0] ddr3_dout,
   input                       ddr3_ready,
   output                      ddr3_request,

   output logic         [26:0] ram_addr,
   output                [7:0] ram_din,
   input                 [7:0] ram_dout,
   output                      ram_ce,
   input                       sdram_ready,
   output                      sdram_rq,
   output                      bram_rq,
   output logic                kbd_request,
   output logic         [10:0] kbd_addr,
   output logic          [7:0] kbd_din,
   output logic                kbd_we,
   output logic                kbd_chars,         // this upload is the character table (PC keyboard layouts)
   output logic                kbd_chars_valid,   // the machine has one, and it is complete
   input                 [1:0] sdram_size,
   output logic                load_sram,
   output MSX::block_t         slot_layout[64],
   output MSX::lookup_RAM_t    lookup_RAM[16],
   output MSX::lookup_SRAM_t   lookup_SRAM[4],
   output MSX::bios_config_t   bios_config,
   input  MSX::config_cart_t   cart_conf[2],
   output                [1:0] rom_loaded,
   output                [1:0] rom_big,      // slot A/B ROM > 4MB (8-bit-bank ASCII16 tops out at 4MB => must be ASCII16X)
   output dev_typ_t            cart_device[2],
   output dev_typ_t            msx_device,
   output                [3:0] msx_dev_ref_ram[8],
   output logic         [26:0] pcm_rom_base
);
   /*verilator tracing_off*/
   logic [26:0] ioctl_size [4];
   logic        load;
   logic [27:0] save_addr;

   always @(posedge clk) begin
      logic ioctl_download_last;
      load <= 0;
      if (~ioctl_download & ioctl_download_last )  begin
         case(ioctl_index[5:0])
            6'd1: begin ioctl_size[0] <= ioctl_addr; load <= 1; end
            6'd2: begin ioctl_size[1] <= ioctl_addr; load <= 1; end
            6'd3: begin ioctl_size[2] <= ioctl_addr; load <= 1; end
            6'd4: begin ioctl_size[3] <= ioctl_addr; load <= 1; end
            default: ;
         endcase
      end
      if (rom_eject) begin
         ioctl_size[2] <= 0;
         ioctl_size[3] <= 0; 
         //load <= 1;
      end
      if (reload) load <= 1;
      ioctl_download_last <= ioctl_download;
   end

   logic load_defer;
   always @(posedge clk) begin
      if (load & hold_load)  load_defer <= 1'b1;
      else if (~hold_load)   load_defer <= 1'b0;
   end
   wire load_go = (load | load_defer) & ~hold_load;
   

   assign rom_loaded = {|ioctl_size[3],|ioctl_size[2]};
   assign rom_big    = {ioctl_size[3] > 27'h400000, ioctl_size[2] > 27'h400000};

   typedef enum logic [3:0] {STATE_IDLE, STATE_CLEAN, STATE_READ_CONF, STATE_READ_CONF2, STATE_CHECK_CONFIG, STATE_FILL_RAM, STATE_FILL_RAM2, STATE_STORE_SLOT_CONFIG, STATE_FIND_ROM, STATE_FILL_KBD, STATE_ERROR} state_t;

   // ---- MSX numeric keypad (matrix rows 9 and 10) ------------------------
   // All 44 machine packs ship the *same* 512-byte keymap, and it leaves the
   // keypad unmapped -- so patching rtl/peripheral/kbd.mif alone is not enough:
   // STATE_FILL_KBD below overwrites the whole table from the pack.  Fill the
   // keypad in here too, but only where the pack itself says 0xFF, so a pack
   // that *does* define those keys (Sony_HB-F1XV_128KB) still wins.
   // Values are lifted verbatim from that pack; format is {row[3:0], col[3:0]}.
   function [7:0] kbd_keypad(input [8:0] a);
      case (a)
         9'h07C : kbd_keypad = 8'h90;  // keypad *
         9'h079 : kbd_keypad = 8'h91;  // keypad +
         9'h14A : kbd_keypad = 8'h92;  // keypad /   (E0 4A)
         9'h070 : kbd_keypad = 8'h93;  // keypad 0
         9'h069 : kbd_keypad = 8'h94;  // keypad 1
         9'h072 : kbd_keypad = 8'h95;  // keypad 2
         9'h07A : kbd_keypad = 8'h96;  // keypad 3
         9'h06B : kbd_keypad = 8'h97;  // keypad 4
         9'h073 : kbd_keypad = 8'hA0;  // keypad 5
         9'h074 : kbd_keypad = 8'hA1;  // keypad 6
         9'h06C : kbd_keypad = 8'hA2;  // keypad 7
         9'h075 : kbd_keypad = 8'hA3;  // keypad 8
         9'h07D : kbd_keypad = 8'hA4;  // keypad 9
         9'h07B : kbd_keypad = 8'hA5;  // keypad -
         9'h07E : kbd_keypad = 8'hA6;  // keypad ,  <- ScrollLock (no PC key for it;
                                       //    NumLock 0x77 is unusable: the Pause
                                       //    sequence makes hps_io emit a plain 0x77
                                       //    press whose release comes back as 0x377,
                                       //    so the bit would latch stuck-down)
         9'h071 : kbd_keypad = 8'hA7;  // keypad .
         9'h15A : kbd_keypad = 8'h77;  // keypad Enter (E0 5A) -> alias of RET
         9'h06A : kbd_keypad = 8'h14;  // JIS yen  (also in the reference pack)
         9'h051 : kbd_keypad = 8'h25;  // JIS ro            -> the _ (ro) key
         9'h013 : kbd_keypad = 8'h64;  // JIS katakana/hiragana -> CODE (kana)
         9'h011 : kbd_keypad = 8'h62;  // left Alt          -> GRAPH (right Alt is AltGr in a PC layout)
         9'h114 : kbd_keypad = 8'h61;  // right Ctrl        -> CTRL
         default: kbd_keypad = 8'hFF;
      endcase
   endfunction
   state_t state;
   logic  [7:0] conf[16];
   //  KBD LAYOUT records: conf[12] = kind.  0 (every pack before 2026-12-31): the positional
   //  table, 512 bytes.  1: part conf[13] of conf[14] (512 bytes each, at most 4) of the
   //  machine's character table.  Any other kind is read and dropped.  A core without the
   //  character mode loads every kind as the positional table, so the pack has that one last.
   wire         kbd_rec_chars = conf[12] == 8'd1 && conf[13] < 8'd4;
   logic        kbd_skip;
   logic        kbd_ph = 1'b0;  // byte fetched, write under way
   logic        kbd_final;       // the character table's last part
   logic  [7:0] fw_conf[8];
   logic  [2:0] pattern;
   logic  [1:0] subslot;   
   logic  [3:0] ref_ram;
   assign reset_rq = ! (state == STATE_IDLE | state == STATE_ERROR);
   
   
   wire [8:0] fill_poss = 9'(ram_addr - lookup_RAM[ref_ram].addr);
   assign ram_din = pattern == 3'd0 ? ddr3_dout :
                    pattern == 3'd1 ? 8'hFF     :
                    pattern == 3'd2 ? 8'h00     :
                    pattern == 3'd3 ? fill_poss[8] ? fill_poss[1] ? 8'hff : 8'h00 : fill_poss[1] ? 8'h00 : 8'hff :
                    pattern == 3'd4 ? fill_poss[8] ? fill_poss[0] ? 8'h00 : 8'hff : fill_poss[0] ? 8'hff : 8'h00 :  //Tested 8245
                    pattern == 3'd5 ? fill_poss[7] ? 8'hff : 8'h00                                               :
                                    8'hFF;
   wire [3:0] curr_conf = config_typ_t'(conf[3][7:4]);
   always @(posedge clk) begin
      logic  [5:0] block_num;
      logic  [3:0] config_head_addr;
      logic [24:0] data_size;
      logic [24:0] sram_size;
      logic  [1:0] ref_sram;
      mapper_typ_t mapper;
      device_typ_t mem_device;
      data_ID_t    data_id;
      logic [7:0]  mode;
      logic [7:0]  param;
      logic [3:0]  slotSubslot;
      logic [26:0] rec_base;      // ram_addr of the current ROM record's first byte
      logic        rec_bios;      // that record is slot 0-0 and maps page 0: the main BIOS
      logic        refAdd;
      logic [26:0] sram_addr;
      logic [26:0] save_ram_addr;
      logic  [3:0] cart_slot_expander_en;
      logic        external;
      logic        ms_reserve_pending;   // (legacy, unused) — replaced by ms_zerofill_active below
      logic        ms_zerofill_active;   // after yrw801, fill the 2MB custom-wave RAM with 0x00 (match openMSX clearRam: empty slots = silent, not garbage)
      logic        ms_zerofill_jump;     // one-shot: snap ram_addr to the FIXED custom-RAM base (pcm_rom_base+0x200000) before zero-filling, regardless of where the yrw801 fill ended
      logic        x16_pat_pending;     // switch `pattern` to 0xFF on the NEXT pass: ram_din follows `pattern` combinationally, so switching it in the pass that issues the last image byte writes 0xFF over that byte
      logic        x16_done;            // this ROM's 8MB padding has been (or need not be) started: stops the end-of-fill from owing it twice
      logic [24:0] x16_pad;             // ASCII16X: bytes of 0xFF padding still owed so the cart occupies a FULL 8MB flash chip (an image shorter than the chip must still be erasable/programmable in its top sectors)
      ddr3_wr   <= 1'b0;
      load_sram <= 1'b0;
      if (ram_ce) begin
         ram_ce <= 1'b0;
         // MoonSound: after the yrw801 ROM (2MB) is written, jump the allocator past
         // the full 4MB YMF278 wave map (ROM 0..0x1FFFFF + custom RAM 0x200000..0x3FFFFF)
         // so subsequent uploads don't land on the custom-wave region the PCM engine
         // writes at pcm_rom_base + ms_mem_addr.
         if (ms_reserve_pending)    begin ram_addr <= pcm_rom_base + 27'h400000; ms_reserve_pending <= 1'b0; end
         else if (ms_zerofill_jump) begin ram_addr <= pcm_rom_base + 27'h200000; ms_zerofill_jump   <= 1'b0; end
         else                             ram_addr <= ram_addr + 1'd1;
      end
      if (ddr3_ready & ddr3_rd) begin ddr3_rd <= 1'b0; ddr3_addr <= ddr3_addr + 1'd1; end
      //  (The restart block used to sit HERE, above the FSM.  `load` is a one-clock
      //  pulse and it arrives whenever a download ends -- machine pack, FW pack, a
      //  cart ROM -- or the OSD config changes, so it can land in the middle of a
      //  running upload.  With the block above the case, any register the FSM
      //  assigned in that same clock kept the FSM's value: `state` went on from
      //  where it was while ddr3_addr/ram_addr/block_num were already back at 0, the
      //  next header read missed its "MSX" signature, and the upload ENDED -- the
      //  machine was released on a half-written SDRAM.  OSD Reset cannot repair that;
      //  only another, undisturbed upload does.  Bench (real FS-A1GT pack, second
      //  load injected at 300 points): 36 corrupt products before, 0 after.  It is
      //  at the end of this always block now.)
      if (ddr3_ready & ~ddr3_rd) begin
         case(state)
            STATE_ERROR,
            STATE_IDLE: begin
               ddr3_request     <= 1'd0;
            end
            STATE_CLEAN: begin
               ddr3_request  <= 1'd1;
               slot_layout[block_num].mapper   <= MAPPER_UNUSED;
               slot_layout[block_num].device   <= DEVICE_NONE;
               slot_layout[block_num].external <= 1'b0;
               block_num                       <= block_num + 1'd1;
               if (block_num == 63) begin
                  state      <= STATE_READ_CONF;
                  block_num  <= 0;
               end else begin
                  block_num  <= block_num + 1'd1;
               end
            end
            STATE_READ_CONF: begin
               subslot <= 2'd0; 
               state   <= STATE_READ_CONF2;
               if (save_addr == 0) begin
                  if (ddr3_addr >= 28'(ioctl_size[0])) begin
                     state     <= STATE_IDLE;
                     load_sram <= 1'b1;
                  end else begin
                     ddr3_rd    <= 1'b1;
                  end
               end else begin
                  ddr3_rd       <= 1'b1;
               end
            end
            STATE_READ_CONF2: begin
               config_head_addr <= config_head_addr + 4'd1;              
               ddr3_rd          <= 1'b1;
               conf[config_head_addr] <= ddr3_dout;         
               if (config_head_addr == 4'b1111) begin
                  state <= STATE_CHECK_CONFIG;
                  ddr3_rd          <= 1'd0;
                  config_head_addr <= 4'd0;
               end
            end
            STATE_CHECK_CONFIG: begin
               state <= STATE_IDLE;
               data_size <= 25'd0;
               sram_size <= 25'd0;
               external  <= 1'd0;
               if ({conf[0],conf[1],conf[2]} == {"M","S","X"}) begin
                  state <= STATE_FILL_RAM;
                  x16_done <= 1'b0;
                  x16_pat_pending <= 1'b0;
                  slotSubslot <= conf[3][3:0];
                  $display("CONF slot: %d subslot: %d (expand subslot: %d) mem_dev:%02X ram_size:%04X device:%02X mapper:%02X mode:%0x-%x-%x-%x param:%x-%x-%x-%x pattern:%02X", conf[3][3:2], conf[3][1:0], subslot, conf[4], {conf[6],conf[5]}, conf[7], conf[8], conf[9][7:6],conf[9][5:4],conf[9][3:2],conf[9][1:0], conf[10][7:6],conf[10][5:4],conf[10][3:2],conf[10][1:0],conf[11]);
                  case(curr_conf)
                     CONFIG_SLOT_A,
                     CONFIG_SLOT_B: begin
                        //if (cart_conf[curr_conf == CONFIG_SLOT_B].typ != CART_TYP_EMPTY) begin
                        if (cart_mapper != MAPPER_UNUSED | cart_mem_device != DEVICE_NONE ) begin
                           //mapper      <= cart_conf[curr_conf == CONFIG_SLOT_B].selected_mapper;
                           $display("  CONFIG CART %d selected mapper:%d stored mapper:%d", curr_conf == CONFIG_SLOT_B, cart_conf[curr_conf == CONFIG_SLOT_B].selected_mapper, cart_mapper);
                           mapper      <= cart_mapper;
                           mem_device  <= cart_mem_device;
                           mode        <= cart_mode;
                           param       <= cart_param;
                           data_id     <= cart_rom_id;
                           external    <= 1'd1;
                           if (cart_rom_id == ROM_ROM) begin
                              // Slot A ONLY, and that is deliberate.  lookup_SRAM[0] is both the
                              // save target (VD0, the single .sav the firmware mounts) AND the
                              // runtime BRAM allocation read back through slot_layout[].ref_sram.
                              // Letting slot B take index 0 as well makes this write fire twice:
                              // the second one wins, both slots' slot_layout point at index 0, and
                              // slot A's cart then reads and writes SLOT B's buffer.  An earlier
                              // attempt to enable slot B saving did exactly that and turned an
                              // inert gap into live mutual corruption.
                              if (curr_conf == CONFIG_SLOT_A) begin
                                 sram_size <= 25'({cart_sram_size, 10'd0});
                                 ref_sram  <= 2'd0;
                              end
                           end else begin
                              sram_size   <= 25'({cart_sram_size, 10'd0});
                              ref_sram <= curr_conf == CONFIG_SLOT_A ? 2'd1 : 2'd2;   
                           end  
                           slotSubslot <= {conf[3][3:2], subslot};
                           case(cart_rom_id)
                              ROM_NONE: ;                          
                              ROM_ROM: begin
                                 if (ioctl_size[curr_conf == CONFIG_SLOT_A ? 2 : 3] > 0) begin                           
                                    save_addr <= ddr3_addr;   
                                    // Slot B moved 0x1100000 -> 0x3000000 (above the 9MB FW PACK at 0x2000000).
                                    // The old 5MB gap meant an 8MB slot-A cart ended at 0x1400000 and
                                    // trampled 3MB of slot B's staging.  Slot A now has 10MB to CAS at
                                    // 0x1600000.  This constant and the CONF_STR load address in MSX1.sv
                                    // must ALWAYS move together -- that is exactly how the FW PACK
                                    // relocation went wrong before (see the note further down).
                                    ddr3_addr <= curr_conf == CONFIG_SLOT_A ? 28'hC00000 : 28'h3000000 ;    //ROM Store
                                    data_size <= ioctl_size[curr_conf == CONFIG_SLOT_A ? 2 : 3][24:0];
                                    // An ASCII16-X cart IS an 8MB flash chip: reserve the whole chip and
                                    // 0xFF-fill ("erased") whatever the image does not cover, so the game
                                    // can erase/program its save sectors at the TOP of the chip.  Without
                                    // this a short image (e.g. GoFigure 0x7DC000) has its top-sector
                                    // programs suppressed by the rom_size bound and the save silently fails.
                                    //  Y8960 Cartridge: the image is the 128 KB BIOS (banks #0-15); RAM banks
                                    //  #16-31 follow it.  Same padding, to 256 KB.
                                    x16_pad <= ((cart_mapper == MAPPER_ASCII16X | cart_mapper == MAPPER_YAMANOOTO)
                                                & ioctl_size[curr_conf == CONFIG_SLOT_A ? 2 : 3][24:0] < 25'h800000)
                                             ? 25'h800000 - ioctl_size[curr_conf == CONFIG_SLOT_A ? 2 : 3][24:0]
                                             : (cart_mapper == MAPPER_Y8960
                                                & ioctl_size[curr_conf == CONFIG_SLOT_A ? 2 : 3][24:0] < 25'h40000)
                                             ? 25'h40000 - ioctl_size[curr_conf == CONFIG_SLOT_A ? 2 : 3][24:0]
                                             : 25'd0;
                                 end else if (cart_mapper == MAPPER_Y8960) begin
                                    // Y8960 Cartridge with no file on its OSD row: its BIOS comes
                                    // from the FW PACK ("Y8960_BIOS", 128 KB), like MU-PACK's ROM.
                                    // A pack without the record leaves FIND_ROM through the same
                                    // "not found" exits as any other firmware: the slot stays empty.
                                    // The RAM banks (#16-31) follow it: pad to 256 KB.
                                    data_id   <= ROM_Y8960;
                                    save_addr <= ddr3_addr;
                                    ddr3_addr <= 28'h2000000;      // FW Store base, as the default: arm below
                                    ddr3_rd   <= 1'b1;
                                    state     <= STATE_FIND_ROM;
                                 end else begin
                                    // No file for this ROM row.  Skip just this subslot and
                                    // keep walking -- an expanded slot may have devices in
                                    // the subslots after it.  (Was: abort to READ_CONF.)
                                    if (subslot < 2'd3) begin
                                       subslot <= subslot + 1'd1;
                                       state   <= STATE_CHECK_CONFIG;
                                    end else begin
                                       subslot <= 0;
                                       state   <= STATE_READ_CONF;
                                    end
                                 end
                              end
                              ROM_RAM: begin
                                 data_size <= 25'({cart_ram_size,14'h0});
                                 pattern   <= 3'd1;       
                              end
                              default: begin
                                 save_addr <= ddr3_addr;
                                 ddr3_addr <= 28'h2000000;                                                           //FW Store base (must match MSX1.sv conf_str "FW PACK,32000000" + lines 283/353)
                                 ddr3_rd   <= 1'b1;                                                                  //Prefetch
                                 state     <= STATE_FIND_ROM;
                              end
                           endcase
                           // Expand the primary when a subslot != 0 is occupied (how MFRSD
                           // has always done it) OR when the user asked for it in the OSD.
                           // The second term matters even with ONLY subslot 0 filled: on MSX
                           // "slot 1" and "slot 1-0" are different addresses.  Without the
                           // expander the BIOS leaves EXPTBL bit7 clear, 0xFFFF is not a
                           // subslot register, and the device answers as plain slot 1 -- not
                           // what "sub-slots: On" asked for, and the wrong slot byte for
                           // RDSLT/CALSLT and for anything that sweeps subslots.
                           if (subslot != 0 | cart_conf[curr_conf == CONFIG_SLOT_B].expanded) begin
                              cart_slot_expander_en <= cart_slot_expander_en | 4'b0001 << conf[3][3:2];
                              $display("    Enabled Expanded slot");
                           end
                        end else begin
                           // Empty subslot.  An expanded slot stays expanded even if every
                           // subslot is None -- that is still a different slot layout.
                           if (cart_conf[curr_conf == CONFIG_SLOT_B].expanded)
                              cart_slot_expander_en <= cart_slot_expander_en | 4'b0001 << conf[3][3:2];
                           if (subslot < 2'd3) begin
                              subslot <= subslot + 1'd1;
                              state <= STATE_CHECK_CONFIG;
                           end else begin
                              subslot <= 0;
                              state <= STATE_READ_CONF;
                           end
                        end
                     end
                     CONFIG_KBD_LAYOUT: begin
                         $display("  LOAD KBD LAYOUT");
                         kbd_addr    <= kbd_rec_chars ? {conf[13][1:0], 9'd0} : 11'd0;
                         kbd_chars   <= kbd_rec_chars;
                         kbd_skip    <= conf[12] != 8'd0 && !kbd_rec_chars;
                         kbd_final   <= kbd_rec_chars && {1'b0, conf[13]} + 9'd1 == {1'b0, conf[14]};
                         kbd_request <= conf[12] == 8'd0 || kbd_rec_chars;
                         ddr3_rd   <= 1'b1;
                         state     <= STATE_FILL_KBD;
                     end
                     CONFIG_CONFIG: begin
                        bios_config.slot_expander_en <= conf[4][3:0] | cart_slot_expander_en;
                        bios_config.MSX_typ          <= MSX_typ_t'(conf[4][5:4]);
                        state                        <= STATE_READ_CONF;
                        $display("  STORE CONFIG  MSX:%d SLOT_EXPANDER:%x (%x %x)",MSX_typ_t'(conf[4][5:4]), conf[4][3:0] | cart_slot_expander_en, conf[4][3:0], cart_slot_expander_en);
                     end
                     CONFIG_DEVICE: begin
                        $display("  ADD DEVICE ID: %d",conf[7]);
                        msx_device                    <= msx_device | 1 << conf[7];
                        msx_dev_ref_ram[conf[7][2:0]] <= ref_ram;
                        data_size                     <= {conf[5][2:0], conf[6],14'h0};
                        sram_size                     <= 25'd0;
                        data_id                       <= ROM_ROM;
                        mode                          <= 0;
                        // MOONSOUND: no inline ROM → search Extension firmware pack
                        if (conf[7] == 8'd3 && {conf[5][2:0], conf[6]} == 11'd0) begin
                           data_id   <= ROM_MOONSOUND;
                           save_addr <= ddr3_addr;
                           ddr3_addr <= 28'h2000000;   // FW Store base (relocated 0x300000->0x2000000: 9MB region overflowed into slotA@0xC00000, clobbering yrw801's upper ~1MB)
                           ddr3_rd   <= 1'b1;
                           state     <= STATE_FIND_ROM;
                        end
                     end
                     CONFIG_SLOT_INTERNAL: begin
                        $display("  SLOT INTERNAL");
                        mapper      <= mapper_typ_t'(conf[8]);
                        mem_device  <= device_typ_t'(conf[4]);
                        data_size   <= {conf[5][2:0], conf[6],14'h0};
                        //  sdram128: on a 32 MB board the machine's RAM mapper is at most
                        //  2 MB (128 x 16 kB); 4 MB is for 64 MB boards and up.  sdram_tdm
                        //  keeps 24-32 MB for the V9968's VRAM, and the largest machine (4 MB
                        //  + MoonSound + two 8 MB carts) reaches 24.42 MB (sim/run_upload32.sh).
                        //  The mapper then mirrors at 2 MB, as the 2 MB packs do.
                        if (data_ID_t'(conf[4]) == ROM_RAM && sdram_size == 2'd1
                            && {conf[5][2:0], conf[6]} > 11'd128) begin
                           data_size <= 25'h200000;
                           $display("     RAM capped at 2 MB on a 32 MB board (pack asks %0d x 16 kB)", {conf[5][2:0], conf[6]});
                        end
                        sram_size   <= 25'({conf[12], 10'd0});
                        ref_sram    <= 3;
                        data_id     <= data_ID_t'(conf[4]);
                        mode        <= conf[9];
                        param       <= conf[10];
                        pattern     <= conf[11][2:0]; //2'd3;
                        if(conf[7] != 8'hFF) begin
                           $display("     ADD DEVICE ID: %d",conf[7]);
                           msx_device                    <= msx_device | 1 << conf[7];
                           msx_dev_ref_ram[conf[7][2:0]] <= ref_ram;
                        end
                        if (device_typ_t'(conf[4]) == DEVICE_FDC) bios_config.use_FDC <= 1'b1;
                        if (data_ID_t'(conf[4]) == ROM_RAM) begin
                           if (sdram_size == 2'd1 && {conf[5][2:0], conf[6]} > 11'd128) begin
                              if (bios_config.ram_size < 8'd128) bios_config.ram_size <= 8'd128;   // the cap above
                           end else if (bios_config.ram_size < conf[6]) begin
                              bios_config.ram_size <= conf[6];
                           end
                        end
                     end
                     default: ;
                  endcase
               end
            end
            STATE_FILL_KBD: begin
               if (kbd_ph) begin
                  kbd_ph <= 1'b0;
                  kbd_we <= 1'b0;
                  kbd_addr[8:0] <= kbd_addr[8:0] + 9'd1;
                  if (kbd_addr[8:0] == 9'h1FF) begin
                     kbd_request <= 0;
                     if (kbd_final) kbd_chars_valid <= 1'b1;
                     state <= STATE_READ_CONF;
                  end
               end else begin
                  kbd_din <= (ddr3_dout == 8'hFF && !kbd_chars) ? kbd_keypad(kbd_addr[8:0]) : ddr3_dout;
                  kbd_we  <= ~kbd_skip;
                  kbd_ph  <= 1'b1;
                  if (kbd_addr[8:0] != 9'h1FF) begin
                     ddr3_rd <= 1'b1;
                  end
               end
            end
            STATE_FIND_ROM: begin
               config_head_addr <= config_head_addr + 4'd1;              
               ddr3_rd          <= 1'd1;
               fw_conf[config_head_addr[2:0]] <= ddr3_dout;         
               if (config_head_addr == 4'd7) begin
                  config_head_addr <= 4'd0;
                  if ({fw_conf[0],fw_conf[1],fw_conf[2]} == {"M","S","X"}) begin
                     if (data_ID_t'(fw_conf[4]) == data_id) begin
                        data_size <= {fw_conf[5][2:0], fw_conf[6],14'h0};
                        if (data_id == ROM_Y8960)
                           x16_pad <= (25'h40000 > {fw_conf[5][2:0], fw_conf[6],14'h0})
                                    ? 25'h40000 - {fw_conf[5][2:0], fw_conf[6],14'h0} : 25'd0;   // RAM banks #16-31
                        // Skip rest of 16-byte FW header.  +7 (NOT +8): the
                        // state machine itself is gated on (ddr3_ready & ~ddr3_rd),
                        // so STATE_FILL_RAM consumes one extra DDR3 read between
                        // here and the first FILL_RAM2 byte-write.  +7 lands us
                        // on the last header-pad byte; STATE_FILL_RAM's prefetch
                        // then advances to the actual data byte 0 (= yrw801[0])
                        // which STATE_FILL_RAM2 captures into SDRAM.  Verified
                        // by BASIC dump showing 40 18 .. at SDRAM[0..] (yrw801
                        // first bytes) with +7, and 18 00 .. (shifted by 1)
                        // with +8.
                        ddr3_addr <= ddr3_addr + 28'd7;
                        state     <= STATE_FILL_RAM;
                        $display("        FILL FW ROM size:%X", {fw_conf[5][2:0], fw_conf[6],14'h0});
                     end else begin          
                        if ((ddr3_addr - 28'h2000000 + (28'({fw_conf[5],fw_conf[6]}) << 14) + 28'd8) >= 28'(ioctl_size[1])) begin
                           ddr3_addr <= save_addr - 28'd1;
                           save_addr <= 28'd0;   // Leave the excursion.  Two things have to
                                                 // happen here, and neither did before:
                                                 //  - clear the flag, because STATE_READ_CONF's
                                                 //    end-of-pack test, and the load_sram pulse
                                                 //    inside it, are gated on save_addr == 0;
                                                 //  - restore one byte LOW, because this path
                                                 //    re-enters STATE_READ_CONF directly while
                                                 //    the success path comes back through
                                                 //    STATE_FILL_RAM, which spends one prefetch.
                                                 //    Without the -1 the next record is read
                                                 //    from save_addr+1, the "MSX" magic misses
                                                 //    and STATE_CHECK_CONFIG drops to IDLE.
                                                 //    Same one-deep pipeline as the FW header
                                                 //    skip being +7 and not +8, above.
                           state <= STATE_READ_CONF;                                                           //not find skip load
                        end else begin
                           ddr3_addr <= ddr3_addr + (28'({fw_conf[5],fw_conf[6]}) << 14) + 28'd8;              //not usable next header
                        end
                     end
                  end else begin
                     // Havarie. sem jsme se dostali chybou
                     ddr3_addr <= save_addr - 28'd1;
                     save_addr <= 28'd0;   // As above.  This is the path a machine with no
                                           // firmware pack loaded takes: an empty store has
                                           // no magic where a header was expected.  Without
                                           // the two corrections every record after the
                                           // device was silently dropped -- no CONFIG, so
                                           // the VDP stayed MSX1, and no .sav auto-load.
                     state <= STATE_READ_CONF;
                  end
               end
            end
            STATE_FILL_RAM: begin
               if (~ram_ce) begin
                  logic [26:0] curr_ram_addr;
                  state <= STATE_FILL_RAM2;
                  if (bram_rq) sram_addr <= ram_addr;
                  sdram_rq <= 0;
                  bram_rq  <= 0;
                  
                  curr_ram_addr = (save_ram_addr != 27'd0) ? save_ram_addr : ram_addr;
                  
                  if (save_ram_addr != 27'd0) begin
                     ram_addr <= save_ram_addr;
                     save_ram_addr <= 27'd0;
                  end
                  if (data_size != 25'd0) begin
                     refAdd                   <= 1'b1; // Add reference po ulozeni
                     lookup_RAM[ref_ram].addr <= curr_ram_addr;
                     lookup_RAM[ref_ram].size <= 16'((data_size + x16_pad) >> 14);   // incl. ASCII16X 8MB chip padding
                     $display("           FILL RAM ID:%d addr:%x size:%d kB (save:%x)",ref_ram, curr_ram_addr, 16'(data_size[24:14])*16, save_ram_addr);
                     case(data_id)
                        ROM_RAM: begin
                           lookup_RAM[ref_ram].ro   <= 1'd0;
                        end
                        ROM_MOONSOUND: begin
                           lookup_RAM[ref_ram].ro   <= 1'd1;
                           pattern                  <= 3'd0;
                           ddr3_rd                  <= 1'd1;
                           pcm_rom_base             <= 27'(curr_ram_addr); // Capture SDRAM base for PCM engine
                        end
                        default: begin
                           lookup_RAM[ref_ram].ro   <= 1'd1;
                           pattern                  <= 3'd0; 
                           ddr3_rd                  <= 1'd1;       //Prefetch
                        end
                     endcase
                     //  The machine class comes from the BIOS itself, not from the pack
                     //  header: byte 002Dh of the ROM that lands in slot 0-0 page 0
                     //  (0 MSX1, 1 MSX2, 2 MSX2+, 3 turbo R).  MSX1.sv keys the turbo R
                     //  hardware (S1990, E6h timer, PCM) and the CPU menu on it.  First
                     //  such record wins; a mirror or a later page-0 record cannot
                     //  overwrite it.  mode[1:0] != 0 = this record is mapped at page 0.
                     rec_base <= curr_ram_addr;
                     rec_bios <= (slotSubslot == 4'd0) && (mode[1:0] != 2'd0) && (bios_config.ver == 8'hFF);
                     sdram_rq                 <= sdram_size != 0;
                     bram_rq                  <= sdram_size == 0;
                  end else 
                     if (sram_size != 25'd0) begin
                        lookup_SRAM[ref_sram].addr <= 18'(sram_addr);
                        lookup_SRAM[ref_sram].size <= 16'(sram_size[24:10]);
                        //  Which device this SRAM is, for the image layout (package.sv
                        //  SRAM_KIND_*).  Bank 0 is the slot A ROM cart and stays raw.
                        lookup_SRAM[ref_sram].kind <= (ref_sram == 2'd0)              ? MSX::SRAM_KIND_RAW     :
                                                      (mapper == MAPPER_FMPAC)         ? MSX::SRAM_KIND_FMPAC   :
                                                      (mapper == MAPPER_GM2)           ? MSX::SRAM_KIND_GM2     :
                                                      (mapper == MAPPER_HALNOTE)       ? MSX::SRAM_KIND_HALNOTE :
                                                      (mapper == MAPPER_PANASONIC && sram_size[24:10] == 15'd32) ? MSX::SRAM_KIND_PAN32 :
                                                      (mapper == MAPPER_PANASONIC)     ? MSX::SRAM_KIND_PAN16   :
                                                                                         MSX::SRAM_KIND_RAW;
                        pattern       <= 3'd1; 
                        data_size     <= sram_size;
                        sram_size     <= 25'd0;
                        bram_rq       <= 1'b1;
                        data_id       <= ROM_RAM;
                        if (~bram_rq) ram_addr <= sram_addr;
                        if (sdram_size != 0) save_ram_addr <= ram_addr;
                        $display("           FILL SRAM ID: %d addr:%x size:%d kB (save:%x)",ref_sram, ~bram_rq ? sram_addr : ram_addr, sram_size[24:10], save_ram_addr);
                     end else state <= STATE_STORE_SLOT_CONFIG;
               end
            end
            STATE_FILL_RAM2: begin
               if (sdram_ready & ~ram_ce) begin
                  data_size  <= data_size - 25'd1;
                  ram_ce     <= 1;
                  if (x16_pat_pending) begin       // this pass issues the first padding byte
                     pattern         <= 3'd1;
                     x16_pat_pending <= 1'b0;
                  end
                  if (rec_bios && bios_config.ver == 8'hFF && (ram_addr - rec_base) == 27'h2D) begin
                     bios_config.ver <= ram_din;      // the byte going to memory at 002Dh
                     $display("           BIOS 002Dh = %02x (0 MSX1 1 MSX2 2 MSX2+ 3 turbo R)", ram_din);
                  end
                  if (data_size == 25'd1 && data_id == ROM_MOONSOUND && ~ms_zerofill_active) begin
                     // yrw801 ROM just finished.  Fill the 2MB custom-wave RAM with
                     // 0x00 so empty/unloaded custom slots read as silence — matching
                     // openMSX powerUp() clearRam() (ram.clear(0)).  Without this the
                     // custom RAM holds leftover SDRAM garbage, so unused custom waves
                     // play noise on hardware while openMSX is silent.
                     //
                     // CRITICAL: snap ram_addr to the FIXED custom-RAM base
                     // (pcm_rom_base+0x200000) via ms_zerofill_jump — do NOT just
                     // continue from wherever the yrw801 fill ended.  The yrw801 fill
                     // can end BELOW base+0x200000 (short / multi-segment FW load), and
                     // "continuing" would zero the TOP of the ROM region.  That zeroed
                     // ROM samples whose startAddr sits just under 0x200000 (e.g. wave
                     // 489 @0x1a458f: openMSX plays it, MiSTer went silent).  The fill
                     // ends naturally at base+0x400000, restoring the old 4MB reserve.
                     data_size          <= 25'h200000;   // 2MB
                     pattern            <= 3'd2;          // 0x00
                     data_id            <= ROM_RAM;       // → no ddr3 prefetch during fill
                     ms_zerofill_active <= 1'b1;
                     ms_zerofill_jump   <= 1'b1;          // next ram_ce snaps ram_addr to pcm_rom_base+0x200000
                  end else if (data_size == 25'd1 && x16_pad != 25'd0) begin
                     // ASCII16X: the image is written; keep filling contiguously with
                     // 0xFF up to the full 8MB chip.  data_id<=ROM_RAM stops the ddr3
                     // prefetch (line ~463) exactly like the MoonSound zero-fill does.
                     data_size <= x16_pad;
                     x16_pat_pending <= 1'b1;    // 0xFF = erased flash, from the next byte on
                     data_id   <= ROM_RAM;
                     x16_pad   <= 25'd0;
                     x16_done  <= 1'b1;
                  end else if (data_size == 25'd1 && x16_late_pad != 25'd0 && ~x16_done) begin
                     // The same padding, owed LATE: mapper_detect has only now seen the
                     // whole header, and it says ASCII16X for an image that the menu (or
                     // the size) had resolved to plain ASCII16 -- the OSD "ASCII16X"
                     // entry on a <= 4MB cart.  The early decision above ran before the
                     // first byte was written and could not know.  Same fill, same
                     // 0xFF, and the recorded size grows to the full chip.
                     data_size                <= x16_late_pad;
                     x16_pat_pending          <= 1'b1;
                     data_id                  <= ROM_RAM;
                     x16_done                 <= 1'b1;
                     lookup_RAM[ref_ram].size <= 16'((x16_cur_size + x16_late_pad) >> 14);
                  end else if (data_size == 25'd1) begin
                     // End of fill (a normal ROM/RAM fill, or the custom-RAM zero-fill).
                     state    <= STATE_FILL_RAM;
                     ms_zerofill_active <= 1'b0;
                     if (save_addr > 0) begin
                        ddr3_addr <= save_addr; //restore
                        save_addr <= 28'd0;
                        if (curr_conf  == CONFIG_SLOT_A | curr_conf  == CONFIG_SLOT_B) begin
                           // "this row loaded the slot's ROM file" -- true for classic
                           // typ==ROM and for an expanded slot's ROM/SCC subslot alike.
                           if (cart_rom_id == ROM_ROM) begin
                              mapper <= cart_mapper;
                              if (cart_mapper == MAPPER_NONE) begin
                                 param <= detect_param;
                                 mode  <= detect_mode;
                              end
                           end
                        end
                     end
                  end else begin
                     if (data_id != ROM_RAM) ddr3_rd <= 1'b1;
                  end
               end
            end
            STATE_STORE_SLOT_CONFIG: begin
               if (curr_conf  == CONFIG_SLOT_A | curr_conf  == CONFIG_SLOT_B) begin
                  cart_device[curr_conf == CONFIG_SLOT_B] <= cart_device[curr_conf == CONFIG_SLOT_B] | conf_device;
               end
               $display("              FINAL mode:%0x-%x-%x-%x param:%x-%x-%x-%x", conf[9][7:6],conf[9][5:4],conf[9][3:2],conf[9][1:0], conf[10][7:6],conf[10][5:4],conf[10][3:2],conf[10][1:0]);
               if (mode[1:0] != 2'd0) begin
                  $display("              STORE block 0 mapper:%d mode:%d param:%d mem_device:%d", mapper, mode[1:0], param[1:0], mem_device);
                  slot_layout[{slotSubslot,2'd0}].mapper      <= mode[1:0] == 2'd1 ? slot_layout[{slotSubslot,param[1:0]}].mapper  :
                                                                 mode[1:0] == 2'd2 ? mapper                                        :
                                                                                     MAPPER_UNUSED                                 ;

                  slot_layout[{slotSubslot,2'd0}].device      <= mode[1:0] == 2'd2 ? mem_device                                    :
                                                                 mode[1:0] == 2'd3 ? mem_device                                    :
                                                                                     DEVICE_NONE                                   ;

                  slot_layout[{slotSubslot,2'd0}].ref_ram     <= mode[1:0] == 2'd1 ? slot_layout[{slotSubslot,param[1:0]}].ref_ram : data_id == ROM_NONE ? 4'd0 : ref_ram;
                  slot_layout[{slotSubslot,2'd0}].offset_ram  <= mode[1:0] == 2'd1 ? slot_layout[{slotSubslot,param[1:0]}].offset_ram : param[1:0];
                  slot_layout[{slotSubslot,2'd0}].cart_num    <= curr_conf == CONFIG_SLOT_B;
                  slot_layout[{slotSubslot,2'd0}].ref_sram    <= ref_sram;
                  slot_layout[{slotSubslot,2'd0}].external    <= external;
               end
               if (mode[3:2] != 2'd0) begin
                  $display("              STORE block 1 mapper:%d mode:%d param:%d mem_device:%d", mapper, mode[3:2], param[3:2], mem_device);
                  slot_layout[{slotSubslot,2'd1}].mapper      <= mode[3:2] == 2'd1 ? slot_layout[{slotSubslot,param[3:2]}].mapper  :
                                                                 mode[3:2] == 2'd2 ? mapper                                        :
                                                                                     MAPPER_UNUSED                                 ;

                  slot_layout[{slotSubslot,2'd1}].device      <= mode[3:2] == 2'd2 ? mem_device                                    :
                                                                 mode[3:2] == 2'd3 ? mem_device                                    :
                                                                                     DEVICE_NONE                                   ;

                  slot_layout[{slotSubslot,2'd1}].ref_ram     <= mode[3:2] == 2'd1 ? slot_layout[{slotSubslot,param[3:2]}].ref_ram : data_id == ROM_NONE ? 4'd0 : ref_ram;
                  slot_layout[{slotSubslot,2'd1}].offset_ram  <= mode[3:2] == 2'd1 ? slot_layout[{slotSubslot,param[3:2]}].offset_ram : param[3:2];
                  slot_layout[{slotSubslot,2'd1}].cart_num    <= curr_conf == CONFIG_SLOT_B;
                  slot_layout[{slotSubslot,2'd1}].ref_sram    <= ref_sram;
                  slot_layout[{slotSubslot,2'd1}].external    <= external;
               end
               if (mode[5:4] != 2'd0) begin
                  $display("              STORE block 2 mapper:%d mode:%d param:%d mem_device:%d", mapper, mode[5:4], param[5:4],mem_device);
                  slot_layout[{slotSubslot,2'd2}].mapper      <= mode[5:4] == 2'd1 ? slot_layout[{slotSubslot,param[5:4]}].mapper  :
                                                                 mode[5:4] == 2'd2 ? mapper                                        :
                                                                                     MAPPER_UNUSED                                 ;

                  slot_layout[{slotSubslot,2'd2}].device      <= mode[5:4] == 2'd2 ? mem_device                                    :
                                                                 mode[5:4] == 2'd3 ? mem_device                                    :
                                                                                     DEVICE_NONE                                   ;

                  slot_layout[{slotSubslot,2'd2}].ref_ram     <= mode[5:4] == 2'd1 ? slot_layout[{slotSubslot,param[5:4]}].ref_ram : data_id == ROM_NONE ? 4'd0 : ref_ram;
                  slot_layout[{slotSubslot,2'd2}].offset_ram  <= mode[5:4] == 2'd1 ? slot_layout[{slotSubslot,param[5:4]}].offset_ram : param[5:4];
                  slot_layout[{slotSubslot,2'd2}].cart_num    <= curr_conf == CONFIG_SLOT_B;
                  slot_layout[{slotSubslot,2'd2}].ref_sram    <= ref_sram;
                  slot_layout[{slotSubslot,2'd2}].external    <= external;
               end
               if (mode[7:6] != 2'd0) begin
                  $display("              STORE block 3 mapper:%d mode:%d param:%d mem_device:%d", mapper, mode[7:6], param[7:6], mem_device);
                  slot_layout[{slotSubslot,2'd3}].mapper      <= mode[7:6] == 2'd1 ? slot_layout[{slotSubslot,param[7:6]}].mapper  :
                                                                 mode[7:6] == 2'd2 ? mapper                                        :
                                                                                     MAPPER_UNUSED                                 ;

                  slot_layout[{slotSubslot,2'd3}].device      <= mode[7:6] == 2'd2 ? mem_device                                        :
                                                                 mode[7:6] == 2'd3 ? mem_device                                        :
                                                                                     DEVICE_NONE                                   ;

                  slot_layout[{slotSubslot,2'd3}].ref_ram     <= mode[7:6] == 2'd1 ? slot_layout[{slotSubslot,param[7:6]}].ref_ram : data_id == ROM_NONE ? 4'd0 : ref_ram;
                  slot_layout[{slotSubslot,2'd3}].offset_ram  <= mode[7:6] == 2'd1 ? slot_layout[{slotSubslot,param[7:6]}].offset_ram : param[7:6];
                  slot_layout[{slotSubslot,2'd3}].cart_num    <= curr_conf == CONFIG_SLOT_B;
                  slot_layout[{slotSubslot,2'd3}].ref_sram    <= ref_sram;
                  slot_layout[{slotSubslot,2'd3}].external    <= external;
               end
               state <= STATE_READ_CONF;
               ref_ram <= ref_ram + 4'(refAdd);
               refAdd  <= 1'b0;

               if (curr_conf == CONFIG_SLOT_A | curr_conf == CONFIG_SLOT_B) begin
                  if (subslot < 2'd3) begin
                     subslot <= subslot + 1'd1;
                     state <= STATE_CHECK_CONFIG;
                  end else begin
                     subslot <= 0;
                  end
             
               end              
            end
            default: ;
         endcase
      end
      //  LAST in the block on purpose: a restart must win over whatever the FSM
      //  assigned this same clock.
      if (load_go) begin
         state <= STATE_CLEAN;
         kbd_request           <= 1'b0;
         kbd_we                <= 1'b0;
         kbd_ph                <= 1'b0;
         kbd_chars             <= 1'b0;
         kbd_chars_valid       <= 1'b0;
         ram_ce                <= 1'b0;
         ddr3_request          <= 1'b0;
         ddr3_addr             <= 0;
         ram_addr              <= 27'd0;
         sram_addr             <= 27'd0;
         save_ram_addr         <= 27'd0;
         block_num             <= 6'd0;
         config_head_addr      <= 4'd0;
         ref_ram               <= 4'd0;
         ddr3_rd               <= 1'd0;        
         save_addr             <= 0;
         refAdd                <= 1'b0;
         subslot               <= 2'd0; 
         cart_slot_expander_en <= 4'd0;
         cart_device           <= '{0, 0};
         // msx_device is OR-accumulated as the config records are walked, so it MUST
         // be cleared here or its bits survive into the NEXT machine pack.
         //
         // PROVEN on hardware 2026-08-30: without this, a Sony HB-F1XV pack reported
         // itself to software as "MSX2+ (Panasonic)" and ran at 5.36 MHz -- Z80BENCH
         // v1.4.2 screenshot, machine selector showing SONY_HB-F1XV1MB_NOLOGO.  The
         // leaked DEV_MATSUSHITA answers I/O 41H bit2, so anything that probes the
         // Panasonic turbo (Z80BENCH, MGSDRV, Tales of Popolon, Hi no Tori's 60Hz
         // patch) switches itself to 5.37 MHz on a machine that has no turbo.
         //
         // An earlier revert of this line (1b57fd4) was a mistake: the crashes blamed
         // on it were software that had been riding that false turbo and genuinely
         // cannot run at 3.58.  See docs/TODO_msx_device_leak.md.
         msx_device            <= '0;
         bios_config.ram_size  <= 8'h00;
         bios_config.use_FDC   <= 1'b0;
         bios_config.ver       <= 8'hFF;   // unknown until the BIOS record is read
         rec_bios              <= 1'b0;
         lookup_SRAM[0].size   <= 16'd0;
         lookup_SRAM[1].size   <= 16'd0;
         lookup_SRAM[2].size   <= 16'd0;
         lookup_SRAM[3].size   <= 16'd0;
         lookup_SRAM[0].kind   <= MSX::SRAM_KIND_RAW;
         lookup_SRAM[1].kind   <= MSX::SRAM_KIND_RAW;
         lookup_SRAM[2].kind   <= MSX::SRAM_KIND_RAW;
         lookup_SRAM[3].kind   <= MSX::SRAM_KIND_RAW;
         pcm_rom_base          <= 27'h1800000;  // default, overwritten when yrw801.rom is loaded
         ms_reserve_pending    <= 1'b0;
         ms_zerofill_active    <= 1'b0;
         ms_zerofill_jump      <= 1'b0;
         x16_pad               <= 25'd0;
         x16_done              <= 1'b0;
         x16_pat_pending       <= 1'b0;
      end
   end

mapper_typ_t detect_mapper;
wire [3:0] detect_offset;
wire [7:0] detect_mode, detect_param;
mapper_detect mapper_detect 
(
   .clk(clk),
   .rst(state == STATE_READ_CONF | state == STATE_CHECK_CONFIG),   // per subslot: an SCC+ RAM fill before the ROM must not pollute the counters
   .data(ddr3_dout),
   .wr(ram_ce),
   .rom_size(ioctl_size[curr_conf == CONFIG_SLOT_A ? 2'd2 : 2'd3]),
   .mapper(detect_mapper),
   .offset(detect_offset),
   .mode(detect_mode),
   .param(detect_param)
);

mapper_typ_t cart_mapper;
device_typ_t cart_mem_device;
dev_typ_t    conf_device;
data_ID_t    cart_rom_id;
logic  [7:0] cart_sram_size, cart_mode, cart_param, cart_ram_size;
// ASCII16X padding owed once the header is known (see the end-of-fill branch).
wire [24:0] x16_cur_size = ioctl_size[curr_conf == CONFIG_SLOT_A ? 2'd2 : 2'd3][24:0];
wire        x16_late     = (curr_conf == CONFIG_SLOT_A | curr_conf == CONFIG_SLOT_B)
                         & cart_rom_id == ROM_ROM & cart_mapper == MAPPER_ASCII16X
                         & x16_cur_size != 25'd0 & x16_cur_size < 25'h800000;
wire [24:0] x16_late_pad = x16_late ? 25'h800000 - x16_cur_size : 25'd0;

cart_confDecoder cart_decoder
(
   .typ(cart_conf[curr_conf == CONFIG_SLOT_B].typ),
   .selected_mapper(cart_conf[curr_conf == CONFIG_SLOT_B].selected_mapper),
   .detected_mapper(detect_mapper),
   .selected_sram_size(cart_conf[curr_conf == CONFIG_SLOT_B].selected_sram_size),
   .subslot(subslot),
   .expanded(cart_conf[curr_conf == CONFIG_SLOT_B].expanded),
   .sub_dev(cart_conf[curr_conf == CONFIG_SLOT_B].subslot_dev[subslot]),
   .mapper(cart_mapper), 
   .mem_device(cart_mem_device),
   .rom_id(cart_rom_id),
   .sram_size(cart_sram_size),
   .ram_size(cart_ram_size),
   .mode(cart_mode),
   .param(cart_param),
   .device(conf_device)
);

endmodule

module cart_confDecoder
(
   input  cart_typ_t   typ,
   input  mapper_typ_t selected_mapper,
   input  mapper_typ_t detected_mapper,
   input  logic  [7:0] selected_sram_size,
   input         [1:0] subslot,
   input               expanded,     // OSD "SLOT x sub-slots: On" -- typ is ignored, sub_dev rules
   input subslot_dev_t sub_dev,      // = cart_conf.subslot_dev[subslot]
   output mapper_typ_t mapper, 
   output device_typ_t mem_device,
   output data_ID_t    rom_id,
   output logic  [7:0] sram_size,
   output logic  [7:0] ram_size,
   output logic  [7:0] mode,
   output logic  [7:0] param,
   output dev_typ_t device
);
mapper_typ_t rom_mapper;
dev_typ_t rom_device;

// The OSD "ASCII16X" entry resolves to plain ASCII16 for a ROM of 4MB or less (the size
// rule in msx_config.sv), so a cart whose header says ASCII16X would be read as the
// 8-bit-bank, SRAM-capable mapper with no flash behind it.  The header wins over that
// one resolved choice -- and only over it: every other selection is the user's.
wire promote_x16 = selected_mapper == MAPPER_ASCII16 && detected_mapper == MAPPER_ASCII16X;
assign rom_mapper = (selected_mapper == MAPPER_AUTO || promote_x16) ? detected_mapper : selected_mapper;

// Yamanooto is a flat primary-slot cartridge (no subslot expander chip on the real
// board): one 8MB flash the user loads a ROM image into, plus an SCC-I and a PSG.
// See docs/yamanooto_spec.md S6.
assign rom_device = rom_mapper == MAPPER_KONAMI_SCC ? DEV_SCC                             :
                    rom_mapper == MAPPER_YAMANOOTO  ? (DEV_SCC2 | DEV_PSG | DEV_FLASH)    :
                                                      DEV_NONE ;     


assign                                        {mapper             , mem_device    , rom_id             , mode  , param , sram_size          , ram_size,   device               } = 
   // ---- expanded cart slot: each subslot carries the OSD-chosen device ----------
   // `typ` is ignored here (its menu is hidden while the slot is expanded).  Values
   // are copied from the classic rows below.  ROM and SCC consume the slot's one ROM
   // file, SCC+ is 128KB RAM + SCC-I, FM-PAC / GameMaster2 come from the FW PACK.
   // msx_config has already enforced "at most one file consumer and at most one
   // SRAM-bearing device (FM-PAC/GM2 share ref_sram) per slot".
   expanded & sub_dev == SUB_ROM               ? {rom_mapper         , DEVICE_NONE   , ROM_ROM            , 8'hAA , 8'hE4 , selected_sram_size , 8'd0    ,   rom_device           } :
   expanded & sub_dev == SUB_SCC               ? {MAPPER_KONAMI_SCC  , DEVICE_NONE   , ROM_ROM            , 8'hAA , 8'h00 , 8'd0               , 8'd0    ,   DEV_SCC              } :
   expanded & sub_dev == SUB_SCC2              ? {MAPPER_KONAMI_SCC  , DEVICE_NONE   , ROM_RAM            , 8'hAA , 8'h00 , 8'd0               , 8'd8    ,   DEV_SCC2             } :
   expanded & sub_dev == SUB_FMPAC             ? {MAPPER_FMPAC       , DEVICE_NONE   , ROM_FMPAC          , 8'h08 , 8'h00 , 8'd8               , 8'd0    ,   DEV_OPL3             } : //4000 - 7FFF
   expanded & sub_dev == SUB_GM2               ? {MAPPER_GM2         , DEVICE_NONE   , ROM_GM2            , 8'hAA , 8'h00 , 8'd8               , 8'd0    ,   DEV_NONE             } :
   expanded                                    ? {MAPPER_UNUSED      , DEVICE_NONE   , ROM_NONE           , 8'h00 , 8'h00 , 8'd0               , 8'd0    ,   DEV_NONE             } :
   // ---- classic (non-expanded) cart slot: one device, chosen by typ ---------------
   typ == CART_TYP_ROM    & subslot == 2'd0 ? {rom_mapper         , DEVICE_NONE   , ROM_ROM            , 8'hAA , 8'hE4 , selected_sram_size , 8'd0    ,   rom_device           } :
   typ == CART_TYP_SCC    & subslot == 2'd0 ? {MAPPER_KONAMI_SCC  , DEVICE_NONE   , ROM_ROM            , 8'hAA , 8'h00 , 8'd0               , 8'd0    ,   DEV_SCC              } :
   typ == CART_TYP_SCC2   & subslot == 2'd0 ? {MAPPER_KONAMI_SCC  , DEVICE_NONE   , ROM_RAM            , 8'hAA , 8'h00 , 8'd0               , 8'd8    ,   DEV_SCC2             } :
   typ == CART_TYP_FM_PAC & subslot == 2'd0 ? {MAPPER_FMPAC       , DEVICE_NONE   , ROM_FMPAC          , 8'h08 , 8'h00 , 8'd8               , 8'd0    ,   DEV_OPL3             } : //4000 - 7FFF
   typ == CART_TYP_MFRSD  & subslot == 2'd0 ? {MAPPER_NONE        , DEVICE_MFRSD0 , ROM_MFRSD          , 8'hAA , 8'h00 , 8'd0               , 8'd0    ,   DEV_FLASH            } :
   typ == CART_TYP_MFRSD  & subslot == 2'd1 ? {MAPPER_MFRSD1      , DEVICE_NONE   , ROM_NONE           , 8'hAA , 8'h00 , 8'd0               , 8'd0    ,   DEV_SCC2 | DEV_FLASH } :
   typ == CART_TYP_MFRSD  & subslot == 2'd2 ? {MAPPER_MFRSD2      , DEVICE_NONE   , ROM_RAM            , 8'hAA , 8'h00 , 8'd0               , 8'd32   ,   DEV_MFRSD2 | DEV_PSG } :
   typ == CART_TYP_MFRSD  & subslot == 2'd3 ? {MAPPER_MFRSD3      , DEVICE_NONE   , ROM_NONE           , 8'hAA , 8'h00 , 8'd0               , 8'd0    ,   DEV_FLASH            } :
   typ == CART_TYP_GM2    & subslot == 2'd0 ? {MAPPER_GM2         , DEVICE_NONE   , ROM_GM2            , 8'hAA , 8'h00 , 8'd8               , 8'd0    ,   DEV_NONE             } :
   typ == CART_TYP_FDC    & subslot == 2'd0 ? {MAPPER_NONE        , DEVICE_FDC    , ROM_FDC            , 8'h08 , 8'h00 , 8'd0               , 8'd0    ,   DEV_NONE             } :
   // MU-PACK (Bit2/ASCII BM-117), openMSX extensions/mu-PACK.xml: subslot 1 is its own
   // 256kB memory mapper (16 blocks; the mapper keeps only the low 4 segment bits), subslot 2
   // is mu-pack.rom at 4000h from the FW pack plus the E2h-controlled MSX-MIDI.  Subslots 0
   // and 3 stay empty; an occupied subslot != 0 is what expands the slot (see the walk).
   // DEV_MIDI_EXT is on BOTH rows: the ROM row is dropped when the FW pack has no
   // MU_PACK, and the MIDI must survive that -- MIDRY /I5 drives the 8251 through E2h
   // with no ROM at all.  The mapper row always loads (RAM, no firmware needed).
   // Y8960 Cartridge (SLOT B entry 6): the slot's ROM file is its BIOS image (banks
   // #0-15, padded to 256 KB for the RAM banks), mapper and devices fixed.  Its SCC is
   // the slot's SCC.  No file -> the row is skipped like ROM's: an empty slot.
   typ == CART_TYP_Y8960  & subslot == 2'd0 ? {MAPPER_Y8960       , DEVICE_NONE   , ROM_ROM            , 8'hAA , 8'h00 , 8'd0               , 8'd0    ,   DEV_Y8960 | DEV_SCC  } :
   typ == CART_TYP_MUPACK & subslot == 2'd1 ? {MAPPER_MUPACK      , DEVICE_NONE   , ROM_RAM            , 8'hAA , 8'h00 , 8'd0               , 8'd16   ,   DEV_MUPACK_RAM | DEV_MIDI_EXT } :
   typ == CART_TYP_MUPACK & subslot == 2'd2 ? {MAPPER_NONE        , DEVICE_NONE   , ROM_MUPACK         , 8'h08 , 8'h00 , 8'd0               , 8'd0    ,   DEV_MIDI_EXT         } :
   /*typ == CART_TYP_EMPTY*/                  {MAPPER_UNUSED      , DEVICE_NONE   , ROM_NONE           , 8'h00 , 8'h00 , 8'd0               , 8'd0    ,   DEV_NONE             } ;

endmodule