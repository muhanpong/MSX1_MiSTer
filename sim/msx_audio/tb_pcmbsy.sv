// PCM_BSY (status bit 0) on R#07 writes, through ymf278b_top in MSX-AUDIO mode (2026-12-21).
//   y8960_i = 0  the MSX-AUDIO card, a Y8950: START as written, so A1h / 81h set it
//   y8960_i = 1  a Y8960 Cartridge in a slot: RESET applies first, so A1h / 81h leave it 0
// status_export is what msx.sv serves for a C0h read (ms_st_cs).
`timescale 1ns/1ps
module tb;
    localparam int CLK_HZ = 128863636;
    logic clk = 0; always #3.88 clk = ~clk;
    logic [3:0] dv = 0; logic clk_opl3 = 0;
    always @(posedge clk) begin dv <= (dv == 8) ? 4'd0 : dv + 4'd1; clk_opl3 <= (dv < 4); end
    logic rst_n = 0, y8960 = 0;
    logic [7:0] io_port = 0, io_din = 0; logic io_wr = 0, io_rd = 0;
    wire  [7:0] io_dout, status; wire io_ack, irq_n;
    wire signed [15:0] al, ar; wire av;
    wire [21:0] m_addr; wire m_rd, m_wr; wire [7:0] m_d;

    ymf278b_top #(.CLK_HZ(CLK_HZ), .CLK_OPL3(14318182)) dut (
        .clk(clk), .clk_opl3(clk_opl3), .rst_n(rst_n),
        .io_port(io_port), .io_data_in(io_din), .io_wr(io_wr), .io_rd(io_rd),
        .io_data_out(io_dout), .io_ack(io_ack),
        .status_export(status), .status_rd_notify(1'b0),
        .mem_addr(m_addr), .mem_rd_req(m_rd), .mem_rd_data(8'h00), .mem_rd_data16(16'h0), .mem_rd_data16b(16'h0),
        .mem_rd_valid(1'b0), .mem_wr_req(m_wr), .mem_wr_data(m_d), .mem_busy(1'b0),
        .audio_left(al), .audio_right(ar), .audio_valid(av), .irq_n(irq_n),
        .pcm_mute(1'b0), .fm_mute(1'b0), .pcm_vol(4'd0), .fm_vol(4'd0),
        .audio_mode_i(1'b1), .y8960_i(y8960), .ya_sdram_i(1'b0), .adpcm_mute(1'b0), .adpcm_vol(4'd2),
        .dbg_pcm_valid(), .dbg_opl3_valid(), .dbg_pcm_level(), .dbg_new2(), .dbg_keyon_count(),
        .dbg_accum_cnt(), .dbg_env_min(), .dbg_mem_nonzero(), .dbg_pcm_base_set(), .dbg_slot_keyon(),
        .dbg_slot_active(), .dbg_slot_envlive(), .dbg_slot0_hdr_start(), .dbg_slot0_dyn_pos(),
        .dbg_slot0_dyn_env_vol(), .dbg_slot0_dyn_env_state(), .dbg_ack_stopped());

    task automatic iow(input [7:0] p, input [7:0] d);
        @(posedge clk); io_port <= p; io_din <= d; io_wr <= 1;
        @(posedge clk); io_wr <= 0;
        while (!io_ack) @(posedge clk);
        repeat (40) @(posedge clk);
    endtask
    task automatic rw(input [7:0] a, input [7:0] d); iow(8'hC0, a); iow(8'hC1, d); endtask

    int bad = 0;
    task automatic chk(input string what, input logic want);
        if (status[0] !== want) begin bad++; $display("BAD %s: status %02x, bit 0 %b (want %b)", what, status, status[0], want); end
        else $display("ok  %s: status %02x", what, status);
    endtask

    task automatic personality(input logic y, input string name);
        rst_n = 0; y8960 = y; repeat (200) @(posedge clk); rst_n = 1; repeat (2000) @(posedge clk);
        chk({name, " after reset"}, 1'b0);
        rw(8'h07, 8'hA0); chk({name, " A0h START + MEMORY DATA"}, 1'b1);
        rw(8'h07, 8'hA1); chk({name, " A1h START + RESET"}, ~y);
        rw(8'h07, 8'hA0); rw(8'h07, 8'h01); chk({name, " A0h then 01h RESET"}, 1'b0);
        rw(8'h07, 8'h81); chk({name, " 81h START + RESET (CPU)"}, ~y);
        rw(8'h07, 8'h80); chk({name, " 80h START (CPU)"}, 1'b1);
        rw(8'h07, 8'h00); chk({name, " 00h"}, 1'b0);
        rw(8'h07, 8'h21); chk({name, " 21h MEMORY DATA + RESET"}, 1'b0);
        rw(8'h07, 8'h01);
    endtask

    initial begin
        personality(1'b0, "Y8950 (MSX-AUDIO card)");
        personality(1'b1, "Y8960 in a slot");
        personality(1'b0, "Y8950 again");
        if (bad) $display("RESULT FAIL (%0d)", bad); else $display("RESULT PASS");
        $finish;
    end
endmodule
