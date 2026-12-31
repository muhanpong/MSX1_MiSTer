//  Keyboard tables from the machine pack: memory_upload walks the KBD LAYOUT records and loads
//  the memories of keyboard.sv.  One machine after another, as a user changes packs:
//    chars     positional + character table        both in the memories, kbd_chars_valid
//    plain     a pack made before 2026-12-31       the positional table, no kbd_chars_valid
//    chars     again                               the character table is back
//    unknown   chars plus a record of kind 7       skipped, also as the last one (unklast)
//    torn      the last part of the table missing  no kbd_chars_valid: positional typing
//  OLDCORE: memory_upload.sv and keyboard.sv of the last core without the character mode, which
//  must still end up with the positional table (it loads every kind there; the last one wins).
//  Packs from tools/CreateMSXpack/createMSXpack.py's own functions, see run_upload.sh.
`timescale 1ns/1ps
module tb_kbd_upload;
   logic clk = 0;
   always #5 clk = ~clk;

   localparam int MEMSZ = 16384;
   logic  [7:0] mem [MEMSZ];
   logic [27:0] ddr3_addr;
   logic        ddr3_rd, ddr3_wr, ddr3_request, ddr3_ready = 1'b0;
   logic  [7:0] ddr3_dout = 8'hFF;
   int rdiv = 0;                       // ready is a periodic grant, as the DDR3 arbiter gives it
   always @(posedge clk) begin
      rdiv <= (rdiv == 3) ? 0 : rdiv + 1;
      ddr3_ready <= (rdiv == 3);
      if (ddr3_ready && ddr3_rd) ddr3_dout <= (ddr3_addr < MEMSZ) ? mem[ddr3_addr] : 8'hFF;
   end

   logic        ioctl_download = 0;
   logic [15:0] ioctl_index = 0;
   logic [26:0] ioctl_addr = 0;
   logic        kbd_request, kbd_we, reset_rq;
   logic  [7:0] kbd_din, kb_data;
   wire         valid;
`ifdef OLDCORE
   logic  [8:0] kbd_addr;
   assign valid = 1'b0;
`else
   logic [10:0] kbd_addr;
   logic        kbd_chars, kbd_chars_valid;
   assign valid = kbd_chars_valid;
`endif
   MSX::config_cart_t cart_conf[2];
   initial for (int i = 0; i < 2; i++) cart_conf[i] = '{default:'0};

   memory_upload dut (
      .hold_load(1'b0), .clk(clk), .reset_rq(reset_rq),
      .ioctl_download(ioctl_download), .ioctl_index(ioctl_index), .ioctl_addr(ioctl_addr),
      .rom_eject(1'b0), .reload(1'b0),
      .ddr3_addr(ddr3_addr), .ddr3_rd(ddr3_rd), .ddr3_wr(ddr3_wr),
      .ddr3_dout(ddr3_dout), .ddr3_ready(ddr3_ready), .ddr3_request(ddr3_request),
      .ram_addr(), .ram_din(), .ram_dout(8'h00), .ram_ce(),
      .sdram_ready(1'b1), .sdram_rq(), .bram_rq(),
      .kbd_request(kbd_request), .kbd_addr(kbd_addr), .kbd_din(kbd_din), .kbd_we(kbd_we),
`ifndef OLDCORE
      .kbd_chars(kbd_chars), .kbd_chars_valid(kbd_chars_valid),
`endif
      .sdram_size(2'd2), .load_sram(),
      .slot_layout(), .lookup_RAM(), .lookup_SRAM(), .bios_config(), .cart_conf(cart_conf),
      .rom_loaded(), .rom_big(), .cart_device(), .msx_device(), .msx_dev_ref_ram(), .pcm_rom_base()
   );
   keyboard kb (
      .clk(clk), .reset(1'b0), .ps2_key(11'd0), .kb_row(4'd0), .kb_data(kb_data), .ctrl_stop(),
      .kbd_addr(kbd_addr), .kbd_din(kbd_din), .kbd_we(kbd_we), .kbd_request(kbd_request)
`ifndef OLDCORE
      , .kbd_chars(kbd_chars), .kbd_chars_valid(kbd_chars_valid), .layout(4'd0), .kana(1'b0)
`endif
   );

   int errors = 0;
   logic  [7:0] want_pos [512];
   logic [15:0] want_chr [1024];

   task automatic load(input string dir, name, input logic want_valid, input int words);
      int n, bad_p = 0, bad_c = 0;
      string f = {dir, "/", name, ".bin"};
      int fd = $fopen(f, "rb");
      if (fd == 0) $fatal(1, "cannot open %s", f);
      for (int i = 0; i < MEMSZ; i++) mem[i] = 8'hFF;
      n = $fread(mem, fd); $fclose(fd);
      $readmemh({dir, "/", name, ".pos.hex"}, want_pos);
      ioctl_index = 16'd1; ioctl_download = 1; repeat (20) @(posedge clk);
      ioctl_addr = 27'(n); ioctl_download = 0;
      for (int t = 0; t < 20000 && !reset_rq; t++) @(posedge clk);
      for (int t = 0; t < 400000 && reset_rq; t++) @(posedge clk);
      if (reset_rq) begin errors++; $display("FAIL %s: the load does not end", name); end
      repeat (20) @(posedge clk);
      for (int i = 0; i < 512; i++) if (kb.kbd_ram.mem[i] !== want_pos[i]) bad_p++;
`ifndef OLDCORE
      for (int i = 0; i < words; i++) if (kb.chr_ram.mem[i] !== want_chr[i]) bad_c++;
`endif
      if (bad_p != 0) begin errors++; $display("FAIL %s: %0d bytes of the positional table", name, bad_p); end
      if (bad_c != 0) begin errors++; $display("FAIL %s: %0d words of the character table", name, bad_c); end
`ifndef OLDCORE
      if (valid !== want_valid) begin errors++; $display("FAIL %s: kbd_chars_valid %b, expected %b", name, valid, want_valid); end
`endif
      $display("%-8s %5d bytes: positional %s, characters %0d words, valid %b", name, n, bad_p == 0 ? "ok" : "BAD", words, valid);
   endtask

   initial begin
      string dir; int w;
      if (!$value$plusargs("dir=%s", dir) || !$value$plusargs("words=%d", w)) $fatal(1, "+dir= +words=");
      $readmemh({dir, "/chars.chr.hex"}, want_chr);
      repeat (10) @(posedge clk);
      if ($test$plusargs("reversed")) load(dir, "reversed", 1'b1, w);
      else begin
         load(dir, "chars",   1'b1, w);
         load(dir, "plain",   1'b0, 0);
         load(dir, "chars",   1'b1, w);
         load(dir, "unknown", 1'b1, w);
`ifndef OLDCORE
         load(dir, "unklast", 1'b1, w);
`endif
         load(dir, "torn",    1'b0, 0);
         load(dir, "chars",   1'b1, w);
      end
      if (errors == 0) $display("KBDUPLOAD PASS"); else $display("KBDUPLOAD FAIL (%0d)", errors);
      $finish;
   end
endmodule
