//  turbor PCM ports in three configurations (2026-12-07):
//    turbo R   (en=1):             A4h/A5h answer reads, MUTE = 0 mutes the whole machine
//    cartridge (en=0, pcm_cart=1): the Y8960's PCM -- writes and playback only, reads do not
//                                  answer, MUTE (0 after reset) silences the PCM alone
//    off       (en=0, pcm_cart=0): A4h/A5h do nothing
`timescale 1ns/1ps
module tb;
   logic clk = 0; always #23.28 clk = ~clk;          // 21.477 MHz
   logic reset = 1, en = 0, pcm_cart = 0;
   logic [2:0] div = 0; logic ce = 0;
   always @(posedge clk) begin div <= (div == 5) ? 0 : div + 1; ce <= (div == 5); end
   logic [15:0] a = 0; logic [7:0] din = 0;
   logic iorq_n = 1, rd_n = 1, mreq_n = 1, m1_n = 1, iowr = 0;
   wire io_sel, mute_all, mem_ov; wire [7:0] dout, pcm_dac;
   turbor dut (.clk(clk), .reset(reset), .en(en), .pcm_cart(pcm_cart), .ce_3m58(ce),
      .a(a), .din(din), .mreq_n(mreq_n), .iorq_n(iorq_n), .rd_n(rd_n), .m1_n(m1_n),
      .iowr_stb(iowr), .main_rom0(1'b0), .mem_ov(mem_ov), .io_sel(io_sel), .dout(dout),
      .set_stb(1'b0), .set_r800(1'b0), .r800(), .dram(), .pcm_dac(pcm_dac), .mute_all(mute_all),
      .cpu_reg(212'd0), .ctrl_stop(1'b0), .pace_n(1'b1), .d_to_cpu(8'hFF),
      .pcm_busy(), .pcm_bus_own(), .pcm_a(), .pcm_mreq_n(), .pcm_rd_n(),
      .ps2_key(11'd0), .hw_pause(), .pause_led(), .turbo_led());
   task automatic out(input [7:0] p, input [7:0] v);
      @(negedge clk); a = {8'h00, p}; din = v; iorq_n = 0; iowr = 1;
      @(negedge clk); iowr = 0; repeat (3) @(negedge clk); iorq_n = 1; repeat (4) @(negedge clk);
   endtask
   task automatic inp(input [7:0] p, output logic sel);
      @(negedge clk); a = {8'h00, p}; iorq_n = 0; rd_n = 0; @(negedge clk); sel = io_sel;
      iorq_n = 1; rd_n = 1; repeat (2) @(negedge clk);
   endtask
   int bad = 0;
   task automatic chk(input string what, input logic [7:0] got, input logic [7:0] want);
      if (got !== want) begin bad++; $display("BAD %s: %02h (want %02h)", what, got, want); end
      else $display("ok  %s: %02h", what, got);
   endtask
   logic s;
   task automatic run(input logic e, input logic pc, input string name, input [7:0] w_dac_unmuted,
                      input [7:0] w_dac_muted, input logic w_sel, input logic w_mute_all);
      en = e; pcm_cart = pc; reset = 1; repeat (4) @(negedge clk); reset = 0; repeat (4) @(negedge clk);
      out(8'hA4, 8'hC0);                        // after reset, MUTE = 0 (not yet written)
      chk({name, " D/A before A5h written"}, pcm_dac, w_dac_muted == 8'hEE ? 8'h80 : 8'h80);
      out(8'hA5, 8'h02);                        // MUTE off, no BUFF
      out(8'hA4, 8'h33);
      chk({name, " D/A unmuted"}, pcm_dac, w_dac_unmuted);
      chk({name, " mute_all unmuted"}, {7'd0, mute_all}, 8'd0);
      out(8'hA5, 8'h00);                        // MUTE on
      chk({name, " D/A muted"}, pcm_dac, w_dac_muted);
      chk({name, " mute_all muted"}, {7'd0, mute_all}, {7'd0, w_mute_all});
      inp(8'hA5, s);
      chk({name, " A5h read answers"}, {7'd0, s}, {7'd0, w_sel});
      inp(8'hA4, s);
      chk({name, " A4h read answers"}, {7'd0, s}, {7'd0, w_sel});
   endtask
   initial begin
      //                       unmuted  muted   reads  mute_all
      run(1'b1, 1'b0, "turboR", 8'h33,  8'h33,  1'b1,  1'b1);   // MUTE: the whole machine
      run(1'b0, 1'b1, "cart",   8'h33,  8'h80,  1'b0,  1'b0);   // MUTE: the PCM alone
      run(1'b0, 1'b0, "off",    8'h80,  8'h80,  1'b0,  1'b0);
      run(1'b1, 1'b1, "both",   8'h33,  8'h33,  1'b1,  1'b1);   // turbo R wins
      if (bad) $display("RESULT FAIL (%0d)", bad); else $display("RESULT PASS");
      $finish;
   end
endmodule
