// Unit bench of y8960_cart: drives the cartridge with core-style bus cycles and
// records the outputs of the two chips it brings (SSG2, OPM) once per 3.58 MHz enable.
//   -DTB_DIV=N clock enables per chip clock (6 = core clocking at 21.477 MHz,
//              12 = upstream clocking at 42.95 MHz); bus timing scales with it
//   +out=FILE  per-enable chip outputs (text)
`timescale 1ns/1ps
module tb_y8960;
   int DIV;
   string outname;
   logic clk = 0, reset = 1;
   always #5 clk = ~clk;

   logic [15:0] a = 0; logic [7:0] d = 0;
   logic iorq = 0, mreq = 0, rd = 0, wr = 0;
   wire [7:0] dout; wire dout_en, irq;
   wire [4:0] mem_bank; wire mem_cs, mem_writable;
   wire scc_req, ssg_mio_wr, opl2_mio_wr, opll_mio_wr;
   wire [7:0] vol_ssg, vol_opll, vol_opl2, vol_scc;
   wire io_en_ssg, io_en_opll, io_en_opl2, io_en_opm, io_en_timer;
   wire signed [23:0] al, ar; wire av;
   wire io_opl2_sel; logic pcm_io = 1; wire signed [15:0] pcm_out; wire muted;

   y8960_cart #(.ENABLE_DIV(`TB_DIV)) dut (
      .clk, .reset, .cpu_addr(a), .cpu_din(d), .cpu_iorq(iorq), .cpu_mreq_cs(mreq), .cpu_rd(rd), .cpu_wr(wr),
      .dout, .dout_en, .irq, .mem_bank, .mem_cs, .mem_writable,
      .scc_req, .ssg_mio_wr, .opl2_mio_wr, .opll_mio_wr, .vol_ssg, .vol_opll, .vol_opl2, .vol_scc,
      .io_en_ssg, .io_en_opll, .io_en_opl2, .io_en_opm, .io_en_timer, .io_opl2_sel, .pcm_io, .pcm_out, .muted,
      .audio_l(al), .audio_r(ar), .audio_valid(av));

   // time unit of the stimulus: one chip clock (DIV clk cycles).  Bus cycles start
   // right after an enable pulse, so both clockings place them in the same chip clock.
   task automatic ticks(input int n); repeat (n * DIV) @(posedge clk); endtask
   longint tclk = 0;
   always @(posedge clk) tclk <= tclk + 1;
   int errors = 0;
   task automatic busw(input bit io, input [15:0] adr, input [7:0] dat);
      @(posedge clk); while (!dut.enable) @(posedge clk);
      a <= adr; d <= dat; iorq <= io; mreq <= ~io; wr <= 1;
      ticks(2);
      wr <= 0; iorq <= 0; mreq <= 0;
      ticks(2);
   endtask
   task automatic busr(input bit io, input [15:0] adr, output [7:0] dat, output bit en);
      @(posedge clk); while (!dut.enable) @(posedge clk);
      a <= adr; iorq <= io; mreq <= ~io; rd <= 1;
      ticks(2);
      dat = dout; en = dout_en;
      rd <= 0; iorq <= 0; mreq <= 0;
      ticks(2);
   endtask
   task automatic expect_rd(input bit io, input [15:0] adr, input bit en, input [7:0] mask, input [7:0] val, input string what);
      logic [7:0] v; bit e;
      busr(io, adr, v, e);
      if (e !== en || (en && (v & mask) !== (val & mask))) begin
         errors++; $display("FAIL %s: addr %04x en=%0d data=%02x (want en=%0d %02x mask %02x)", what, adr, e, v, en, val, mask);
      end else $display("ok   %s: en=%0d data=%02x", what, e, v);
   endtask
   task automatic iow(input [7:0] p, input [7:0] v); busw(1, {8'h00, p}, v); endtask
   task automatic regw(input [7:0] p, input [7:0] r, input [7:0] v); iow(p, r); ticks(12); iow(p + 8'd1, v); ticks(84); endtask

   task automatic expect_pcm(input int want, input string what);
      ticks(24);     // the volume stage takes a few clocks (y8960_cart.sv)
      if (int'(pcm_out) != want) begin errors++; $display("FAIL %s: PCM %0d (want %0d)", what, pcm_out, want); end
      else $display("ok   %s: PCM %0d", what, pcm_out);
   endtask
   //  up to just after a tick of the PCM's own 15.70 kHz counter (1368 clocks of 21.48 MHz, a V9958 line; 1364 before v0.9.23)
   task automatic pcm_tick(); do @(posedge clk); while (!(dut.u_tr_pcm.enable && dut.u_tr_pcm.w_counter_low_end)); ticks(1); endtask

   // per-enable record of the two chips the cartridge brings
   int fo; longint nrec = 0;
   longint nz_ssg = 0, nz_opm = 0, nz_mix = 0;
   logic [11:0] ssg0; bit ssg0_set = 0;
   always @(posedge clk) if (!reset && dut.enable) begin
      $fdisplay(fo, "%0d %0d %0d %0d", dut.ssg2_l, dut.ssg2_r, dut.opm_l, dut.opm_r);
      nrec++;
      if (!ssg0_set) begin ssg0 = dut.ssg2_l; ssg0_set = 1; end
      if (dut.ssg2_l != ssg0) nz_ssg++;
      if (dut.opm_l != 0)     nz_opm++;
   end
   always @(posedge clk) if (av && (al != 0 || ar != 0)) nz_mix++;
   //  the cartridge's mute (A5h/7FE1h bit 1 = 0): nothing may come out of it
   longint bad_mute = 0;
   always @(posedge clk) if (!reset && muted && (al != 0 || ar != 0)) bad_mute++;
   task automatic expect_mute(input bit want, input string what);
      ticks(2);
      if (muted !== want) begin errors++; $display("FAIL mute, %s: %0d (want %0d)", what, muted, want); end
      else $display("ok   mute, %s: %0d", what, muted);
   endtask

   longint m_ssg, m_opm;
   task automatic phase(input string name, input bit want_ssg, want_opm, input bit strict);
      bit g_ssg = (nz_ssg != m_ssg), g_opm = (nz_opm != m_opm);
      if ((want_ssg && !g_ssg) || (want_opm && !g_opm) || (strict && (g_ssg != want_ssg || g_opm != want_opm))) begin
         errors++; $display("FAIL phase %s: ssg2 %0d opm %0d", name, g_ssg, g_opm);
      end else $display("ok   phase %s: ssg2 %0d opm %0d", name, g_ssg, g_opm);
      m_ssg = nz_ssg; m_opm = nz_opm;
   endtask
   //  a strobe that must be 1 (or 0) while the CPU holds the given memory cycle
   //  which: 0 SCC request, 1 PSG write, 2 MSX-AUDIO write, 3 OPLL write
   task automatic strobe(input string what, input [15:0] adr, input bit is_wr, input bit want, input int which);
      logic sig;
      @(posedge clk); a <= adr; d <= 8'h00; mreq <= 1; wr <= is_wr; rd <= ~is_wr;
      repeat (2) @(posedge clk); #1;
      sig = (which == 0) ? scc_req : (which == 1) ? ssg_mio_wr : (which == 2) ? opl2_mio_wr : opll_mio_wr;
      if (sig !== want) begin errors++; $display("FAIL %s at %04x: %0d (want %0d)", what, adr, sig, want); end
      else $display("ok   %s at %04x: %0d", what, adr, sig);
      mreq <= 0; wr <= 0; rd <= 0; ticks(2);
   endtask

   initial begin
      DIV = `TB_DIV;
      if (!$value$plusargs("out=%s", outname)) outname = "y8960.txt";
      fo = $fopen(outname, "w");
      repeat (64) @(posedge clk); reset <= 0;
      ticks(40000);                               // chip reset sequences
      m_ssg = nz_ssg; m_opm = nz_opm;

      // ---- I/O ports are off after reset: writes must not reach the chips ----
      regw(8'hA0, 8'h10, 8'h55); regw(8'hA0, 8'h18, 8'h0C); regw(8'hA0, 8'h17, 8'h3E);
      regw(8'h7E, 8'h20, 8'hC7); regw(8'h7E, 8'h08, 8'h08);
      ticks(60000);
      phase("ports off", 0, 0, 1);
      expect_rd(1, 16'h007F, 0, 0, 0, "7Fh read, port off");
      expect_rd(0, 16'h7FFF, 1, 8'hFF, 8'h00, "7FFFh enabler read");
      if (io_en_ssg | io_en_opll | io_en_opl2 | io_en_opm | io_en_timer) begin errors++; $display("FAIL io_en after reset"); end
      if (vol_ssg !== 8'd128 || vol_opll !== 8'd128 || vol_opl2 !== 8'd128 || vol_scc !== 8'd128) begin
         errors++; $display("FAIL volumes after reset: %0d %0d %0d %0d", vol_ssg, vol_opll, vol_opl2, vol_scc);
      end

      // ---- enablers ----
      busw(0, 16'h7FF6, 8'h01);
      busw(0, 16'h7FFF, 8'h83);
      expect_rd(0, 16'h7FFF, 1, 8'hFF, 8'h83, "7FFFh = 83");
      if (!(io_en_ssg & io_en_opll & io_en_opl2 & io_en_timer) | io_en_opm) begin errors++; $display("FAIL io_en after 7FF6/7FFF"); end

      // ---- 7FFFh bit 4, OPL2_SEL (cartridge v0.9.20); bits 6, 5 and 3 read 0 ----
      if (io_opl2_sel) begin errors++; $display("FAIL OPL2_SEL set after 7FFFh = 83"); end
      busw(0, 16'h7FFF, 8'h68); expect_rd(0, 16'h7FFF, 1, 8'hFF, 8'h00, "7FFFh <- 68h (v0.9.20 samples' check)");
      busw(0, 16'h7FFF, 8'h6D); expect_rd(0, 16'h7FFF, 1, 8'hFF, 8'h05, "7FFFh <- 6Dh (v0.9.20 samples' check)");
      busw(0, 16'h7FFF, 8'hFF); expect_rd(0, 16'h7FFF, 1, 8'hFF, 8'h97, "7FFFh <- FFh");
      if (!io_opl2_sel) begin errors++; $display("FAIL OPL2_SEL not set by 7FFFh bit 4"); end
      busw(0, 16'h7FFF, 8'h83);
      if (io_opl2_sel) begin errors++; $display("FAIL OPL2_SEL not cleared"); end

      // ---- turbo R PCM: 7FE0h/7FE1h (v0.9.20) and I/O A4h/A5h ----
      //  Control bit 0 since 1a6e9f9: 0 = at once, 1 = held to the next tick (before: the reverse)
      begin
         logic [7:0] v; bit e; int n, seen; longint t0, t1;
         expect_pcm(0, "PCM after reset (muted)");
         expect_mute(0, "after reset, the register not written yet");
         expect_rd(0, 16'h7FE1, 1, 8'h1F, 8'h00, "7FE1h after reset");
         busw(0, 16'h7FE1, 8'h02); expect_rd(0, 16'h7FE1, 1, 8'h7F, 8'h02, "7FE1h reads back");
         expect_mute(0, "7FE1h = 02h");
         busw(0, 16'h7FE0, 8'h47); expect_pcm((8'h47 - 127) * 64, "BUFF 0: at once");
         busw(0, 16'h7FE1, 8'h03); pcm_tick(); pcm_tick();
         busw(0, 16'h7FE0, 8'hC7); expect_pcm((8'h47 - 127) * 64, "BUFF 1: before the tick");
         pcm_tick();               expect_pcm((8'hC7 - 127) * 64, "BUFF 1: after the tick");
         busw(0, 16'h7FFE, 8'd64); ticks(2); expect_pcm((8'hC7 - 127) * 32, "master volume 64");
         busw(0, 16'h7FFE, 8'd128); ticks(2);
         busw(0, 16'h7FE0, 8'hFF); pcm_tick(); expect_pcm(128 * 64, "FFh, the largest step");
         busw(0, 16'h7FE0, 8'h00); pcm_tick(); expect_pcm(-127 * 64, "00h, the smallest");
         //  7FE0h: a 2-bit counter that a write restarts (1a6e9f9), the ticks keep their phase
         seen = 0; t0 = 0; t1 = 0;
         busr(0, 16'h7FE0, v, e); n = v;
         for (int i = 0; i < 4; i++) begin
            pcm_tick(); if (i == 0) t0 = tclk; if (i == 3) t1 = tclk;
            busr(0, 16'h7FE0, v, e); n = (n + 1) & 3;
            if (e && v == 8'(n)) seen++;
         end
         if (seen != 4) begin errors++; $display("FAIL 7FE0h counter: %0d of 4 steps", seen); end
         else $display("ok   7FE0h counts");
         pcm_tick(); busr(0, 16'h7FE0, v, e); if (v == 0) begin pcm_tick(); busr(0, 16'h7FE0, v, e); end
         n = v; busw(0, 16'h7FE0, 8'h80); busr(0, 16'h7FE0, v, e);
         if (n == 0 || v != 0) begin errors++; $display("FAIL 7FE0h written: counter %0d -> %0d (want 0)", n, v); end
         else $display("ok   a write to 7FE0h restarts the counter (%0d -> 0)", n);
         //  v0.9.23: not while recording (SEL, bit 3), where the value written is the comparator's
         busw(0, 16'h7FE1, 8'h0A);
         do begin pcm_tick(); busr(0, 16'h7FE0, v, e); end while (v == 0);
         n = v; busw(0, 16'h7FE0, 8'h40); busr(0, 16'h7FE0, v, e);
         if (v != 8'(n)) begin errors++; $display("FAIL 7FE0h written with SEL = 1: counter %0d -> %0d (want it to run on)", n, v); end
         else $display("ok   with SEL = 1 a write leaves the counter (%0d)", n);
         //  the comparator (bit 7): 1 = the value written is not above the sampled level.  SEL = 1:
         //  the input, none here (level 0 = code 127).  SEL = 0: the D/A's own output, so always 1
         ticks(24); expect_rd(0, 16'h7FE1, 1, 8'h80, 8'h80, "comparator, 40h against no input");
         busw(0, 16'h7FE0, 8'h80); ticks(24); expect_rd(0, 16'h7FE1, 1, 8'h80, 8'h00, "comparator, 80h against no input");
         busw(0, 16'h7FE1, 8'h02); busw(0, 16'h7FE0, 8'hC7); ticks(24);
         expect_rd(0, 16'h7FE1, 1, 8'h80, 8'h80, "comparator, the D/A against itself");
         if (t1 - t0 != 3 * 1368 * DIV / 6) begin errors++; $display("FAIL PCM tick: %0d clk for 3 (want %0d)", t1 - t0, 3 * 1368 * DIV / 6); end
         else $display("ok   PCM tick = %0d clk", (t1 - t0) / 3);
         //  I/O: writes only, and only when the machine has no turbo R PCM
         busw(0, 16'h7FE1, 8'h02);
         iow(8'hA4, 8'h20); expect_pcm((8'h20 - 127) * 64, "A4h, no turbo R in the machine");
         expect_rd(1, 16'h00A5, 0, 0, 0, "A5h does not answer a read");
         expect_rd(1, 16'h00A4, 0, 0, 0, "A4h does not answer a read");
         pcm_io <= 0;
         iow(8'hA4, 8'hE0); expect_pcm((8'h20 - 127) * 64, "A4h on a turbo R: the machine's own PCM");
         iow(8'hA5, 8'h00); expect_mute(1, "A5h = 00h on a turbo R"); expect_pcm(0, "A5h = 00h on a turbo R");
         iow(8'hA5, 8'h02); expect_mute(0, "A5h = 02h on a turbo R");
         expect_rd(0, 16'h7FE1, 1, 8'h7F, 8'h02, "7FE1h is the register A5h writes");
         busw(0, 16'h7FE0, 8'h90); expect_pcm((8'h90 - 127) * 64, "7FE0h still works on a turbo R");
         pcm_io <= 1;
         //  a RAM bank at 6000h in RAM mode hides the registers
         busw(0, 16'h4FFB, 8'h01); busw(0, 16'h4FFD, 8'h12);
         busw(0, 16'h7FE0, 8'h10); expect_pcm((8'h90 - 127) * 64, "7FE0h is RAM under a RAM bank");
         expect_rd(0, 16'h7FE1, 0, 0, 0, "7FE1h does not answer under a RAM bank");
         busw(0, 16'h4FFD, 8'h01); busw(0, 16'h4FFB, 8'h00);
         busw(0, 16'h7FE1, 8'h00); expect_pcm(0, "muted again");
      end

      // ---- SSG2 (A0h-A2h, registers 10h..) ----
      regw(8'hA0, 8'h10, 8'h55); regw(8'hA0, 8'h11, 8'h00); regw(8'hA0, 8'h18, 8'h0C); regw(8'hA0, 8'h17, 8'h3E);
      regw(8'hA0, 8'h2C, 8'd40);
      iow(8'hA0, 8'h10); ticks(12);
      expect_rd(1, 16'h00A2, 1, 8'hFF, 8'h55, "SSG2 R#0 read at A2h");
      iow(8'hA0, 8'h00); ticks(12);
      expect_rd(1, 16'h00A2, 0, 0, 0, "SSG1 R#0 read at A2h (the main PSG's)");
      ticks(60000);
      phase("SSG2", 1, 0, 1);
      regw(8'hA0, 8'h18, 8'h00);
      ticks(2000);

      // ---- OPM (7Eh-7Fh) ----
      busw(0, 16'h7FFF, 8'h87);
      regw(8'h7E, 8'h20, 8'hC7); regw(8'h7E, 8'h28, 8'h4A); regw(8'h7E, 8'h30, 8'h00);
      regw(8'h7E, 8'h40, 8'h01); regw(8'h7E, 8'h60, 8'h00); regw(8'h7E, 8'h80, 8'h1F);
      regw(8'h7E, 8'hA0, 8'h00); regw(8'h7E, 8'hC0, 8'h00); regw(8'h7E, 8'hE0, 8'h0F);
      regw(8'h7E, 8'h08, 8'h08);
      ticks(60000);
      begin       // muted by the last write above: the chip runs, nothing comes out; then bit 1 lets it out
         longint n0, o0;
         n0 = nz_mix; o0 = nz_opm;
         expect_mute(1, "OPM playing");
         if (o0 == 0 || n0 != 0) begin errors++; $display("FAIL muted: OPM samples %0d, mixer samples %0d", nz_opm, n0); end
         else $display("ok   muted: the OPM plays (%0d), the output stays 0", nz_opm);
         busw(0, 16'h7FE1, 8'h02);
         ticks(60000);
         if (nz_mix == n0) begin errors++; $display("FAIL unmuted: the output stays 0"); end
         else $display("ok   unmuted: the output moves");
      end
      phase("OPM", 0, 1, 0);
      expect_rd(1, 16'h007F, 1, 8'h00, 8'h00, "OPM status at 7Fh");
      regw(8'h7E, 8'h08, 8'h00);
      ticks(20000);

      // ---- what goes to the machine's chips ----
      strobe("PSG write strobe",           16'h7FF0, 1, 1, 1);
      strobe("PSG write strobe",           16'h7FF1, 1, 1, 1);
      strobe("PSG strobe on a read",       16'h7FF1, 0, 0, 1);
      strobe("MSX-AUDIO write strobe",     16'h7FF3, 1, 1, 2);
      strobe("OPLL write strobe",          16'h7FF4, 1, 1, 3);
      strobe("OPLL strobe elsewhere",      16'h7FF6, 1, 0, 3);
      strobe("SCC request, bank 2 not 63", 16'h9800, 0, 0, 0);
      busw(0, 16'h7FF6, 8'h01);
      busw(0, 16'h9000, 8'h3F);
      strobe("SCC request, bank 2 = 63",   16'h9800, 0, 1, 0);
      strobe("SCC request at 9900h (pan)", 16'h9900, 1, 0, 0);
      a <= 16'h9800; mreq <= 1; @(posedge clk); #1;
      if (mem_cs) begin errors++; $display("FAIL bank 63 at 8000h still selects the memory"); end
      mreq <= 0;

      // ---- mixer volumes: chip x master, above 128 counts as 128 ----
      busw(0, 16'h7FF7, 8'd64); busw(0, 16'h7FF8, 8'd32); busw(0, 16'h7FF9, 8'd200); busw(0, 16'h7FFA, 8'd0);
      busw(0, 16'h7FFE, 8'd64); ticks(2);
      if (vol_ssg !== 8'd32 || vol_opll !== 8'd16 || vol_opl2 !== 8'd64 || vol_scc !== 8'd0) begin
         errors++; $display("FAIL volumes: ssg %0d opll %0d opl2 %0d scc %0d", vol_ssg, vol_opll, vol_opl2, vol_scc);
      end else $display("ok   volumes: ssg %0d opll %0d opl2 %0d scc %0d", vol_ssg, vol_opll, vol_opl2, vol_scc);
      busw(0, 16'h7FFE, 8'd128);

      // ---- mapper: RAM mode, bank registers ----
      busw(0, 16'h9000, 8'h02);
      busw(0, 16'h4FFB, 8'h01);
      busw(0, 16'h4FFE, 8'h13);
      a <= 16'h8123; mreq <= 1; @(posedge clk); #1;
      if (mem_bank !== 5'h13 || !mem_cs || !mem_writable) begin errors++; $display("FAIL RAM mode bank2: bank %0d cs %0d wr %0d", mem_bank, mem_cs, mem_writable); end
      else $display("ok   RAM mode bank 13h at 8000h is writable");
      a <= 16'h4123; @(posedge clk); #1;
      if (mem_bank !== 5'h00 || !mem_cs || mem_writable) begin errors++; $display("FAIL bank0: bank %0d cs %0d wr %0d", mem_bank, mem_cs, mem_writable); end
      else $display("ok   bank 0 at 4000h is read-only");
      a <= 16'h0123; @(posedge clk); #1;
      if (mem_cs) begin errors++; $display("FAIL page 0 selected"); end
      mreq <= 0;
      busw(0, 16'h4FFD, 8'h3F);
      strobe("SCC request, RAM mode bank 1 = 63", 16'h7800, 0, 1, 0);

      // ---- MSX-TIMER period: counts the cartridge's 42.95 MHz system clock, i.e.
      //  (compare + 1) * 1024 system clocks at resolution 0 = (N+1)*1024*DIV/12 clk here,
      //  whatever clk the bench (or the core) runs at.  Measured between two /INT edges
      //  in repeat mode, the flag cleared in between (B2h).
      begin
         longint t1, t2, want; int n = 5;
         iow(8'hB0, 8'h00); iow(8'hB1, 8'h81);          // counter 0: irq on, reso 0, repeat
         iow(8'hB0, 8'h01); iow(8'hB1, 8'(n));          // compare
         iow(8'hB0, 8'h02); iow(8'hB1, 8'h03);          // clear + count
         t1 = 0; t2 = 0;
         fork
            begin
               @(posedge irq); t1 = tclk;
               iow(8'hB2, 8'h01);
               @(posedge irq); t2 = tclk;
            end
            begin ticks(20 * (n + 1) * 1024 / 12); end
         join_any
         disable fork;
         iow(8'hB0, 8'h02); iow(8'hB1, 8'h00); iow(8'hB2, 8'h0F);
         want = longint'(n + 1) * 1024 * DIV / 12;
         if (t2 == 0 || t2 - t1 != want) begin
            errors++; $display("FAIL timer period: %0d clk (want %0d)", t2 - t1, want);
         end else $display("ok   timer period: %0d clk = %0d system clocks", t2 - t1, (t2 - t1) * 12 / DIV);
      end

      if (nz_mix == 0) begin errors++; $display("FAIL mixer output stayed zero"); end
      if (bad_mute != 0) begin errors++; $display("FAIL output while muted: %0d clocks", bad_mute); end
      $display("records %0d  mixer nonzero %0d  errors %0d", nrec, nz_mix, errors);
      if (errors == 0) $display("RESULT PASS"); else $display("RESULT FAIL");   // a ternary of strings printed as a number
      $fclose(fo);
      $finish;
   end
endmodule
