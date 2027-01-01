//  v9968_link -- the V9968's VRAM port onto sdram_tdm's V slot (2026-10-21, sdram128-study).
//
//  The V9968 (rtl/video/v9968, unmodified) runs on clk_vdp = 85.909 MHz and expects
//  vram_rdata_en exactly 8 of its clocks after vram_valid (ip_sdram on the cartridge;
//  its screen fetch samples the word a clock or so later, there is no ready).  One
//  TDM frame of sdram_tdm is 12 clk_sdram = 8 clk_vdp, and its V slot answers a
//  request seen on a frame boundary on the next boundary.  Both clocks come from one
//  PLL and share an edge every 23.28 ns (3 clk_sdram = 2 clk_vdp).  If
//    (a) every frame boundary is the clk_sdram edge 7.76 ns after a shared edge, and
//    (b) the V9968 issues its requests on shared edges, one clk_sdram before a boundary,
//  then the boundary samples vram_valid 7.76 ns after it was launched, and the V9968
//  samples the answer on its edge 3.88 ns after the next boundary -- the same edge on
//  which it sampled ip_sdram's rdata_en.  sdram_tdm has both words one clk_sdram before
//  that boundary, on the shared edge, and holds them: 11.64 ns to the V9968 (3.88 until
//  2026-12-31, when the second word was still awaited).  No added latency, no handshake:
//  v_req = vram_valid, vram_rdata_en = v_rvalid.
//
//  (a) v_go: clk_geo (clk_vdp / 2, same PLL, phase 0) rises exactly on the shared edges.
//      t_geo toggles there and clk_sdram takes it 7.76 ns later, so v_go = "the previous
//      clk_sdram edge was shared"; sdram_tdm starts its first frame on an edge where v_go
//      is high.  (Until 2026-12-31 a toggle on clk_vdp, half of whose edges are 3.88 ns
//      before the clk_sdram edge that takes them: the longest path of several fits.)
//  (b) the V9968's reset is released on a fixed TDM cycle, RELEASE_PH, after the
//      frames run; its timing generator then keeps the phase for ever (16-clock VRAM
//      slot period = 2 frames).  RELEASE_PH is found by sim/v9968_vram: 4 and 5 meet
//      the same clk_vdp edge and pass, the other ten are the negative controls.  4 is
//      a shared edge, 11.64 ns before the V9968 takes it (5: 3.88 ns).
//
//  Monitors (clk_sdram): mon_drop counts frame boundaries where v_req was up and the
//  V slot did not take it (refresh owned the slot); mon_mis counts boundaries where
//  v_req was not up but was up on the edge before or after (a request off the frame
//  grid).  Both must stay 0 in a working system.
module v9968_link #(
    parameter int RELEASE_PH = 0
) (
    input  wire        clk_sdram,
    input  wire        clk_vdp,
    input  wire        clk_geo,           // clk_vdp / 2, rises on the shared edges
    input  wire        rst,            // core reset, any domain (held for many clocks)
    input  wire        sdram_run,      // sdram_tdm's frames are running (clk_sdram)
    input  wire  [3:0] tdm_ph,
    output logic       v_go,
    output logic       vdp_reset_n,    // clk_vdp domain

    //  V9968 side (clk_vdp)
    input  wire [21:2] vram_address,
    input  wire        vram_write,
    input  wire        vram_valid,
    input  wire [31:0] vram_wdata,
    input  wire  [3:0] vram_wdata_mask,   // 1 = do not write that byte
    output logic [31:0] vram_rdata,
    output logic       vram_rdata_en,

    //  sdram_tdm V port (clk_sdram)
    output logic       v_req,
    output logic       v_we,
    output logic [19:0] v_addr,
    output logic [31:0] v_wdata,
    output logic [3:0] v_be,              // 1 = write that byte
    input  wire        v_grant,
    input  wire [31:0] v_rdata,
    input  wire        v_rvalid,

    output logic [15:0] mon_drop,
    output logic [15:0] mon_mis
);
    //  ── (a) the shared edge ───────────────────────────────────────────────
    logic t_geo = 1'b0;
    always_ff @(posedge clk_geo) t_geo <= ~t_geo;
    logic s1 = 1'b0, s2 = 1'b0, g1 = 1'b0, g2 = 1'b0;
    always_ff @(posedge clk_sdram) begin
        s1 <= t_geo; s2 <= s1;              // s1 != s2 in the second cycle after a shared edge
        g1 <= (s1 != s2); g2 <= g1;         // two more: the first cycle after the next one
    end
`ifdef V99_MUT_GO           // negative control: the frames start one clk_sdram early
    assign v_go = g1;
`else
    assign v_go = g2;
`endif

    //  ── (b) the V9968's reset ─────────────────────────────────────────────
    logic rel = 1'b0;
    always_ff @(posedge clk_sdram) begin
        if (rst || !sdram_run) rel <= 1'b0;
        else if (tdm_ph == 4'(RELEASE_PH)) rel <= 1'b1;
    end
    always_ff @(posedge clk_vdp) vdp_reset_n <= rel;
    //  clk_vdp phase within the 8-clock TDM frame, counted from the reset release:
    //  the frame boundary that samples v_req follows one fixed value of it (GRID_PH,
    //  measured in sim/v9968_replay).  Exposed for the benches.
    logic [2:0] ph = 3'd0;
    always_ff @(posedge clk_vdp) if (!vdp_reset_n) ph <= 3'd0; else ph <= ph + 3'd1;

    //  ── the port: wires both ways ─────────────────────────────────────────
    assign v_req   = vram_valid;
    assign v_we    = vram_write;
    assign v_addr  = vram_address;
    assign v_wdata = vram_wdata;
    assign v_be    = ~vram_wdata_mask;
    assign vram_rdata    = v_rdata;
    assign vram_rdata_en = v_rvalid;

    //  ── monitors ──────────────────────────────────────────────────────────
    logic req_d = 1'b0, req_dd = 1'b0, bnd_d = 1'b0;
    wire  bnd = (tdm_ph == 4'd11);          // this edge ends cycle 11: the V decision
    always_ff @(posedge clk_sdram) begin
        req_d <= v_req; req_dd <= req_d; bnd_d <= bnd;
        if (rst || !sdram_run) begin mon_drop <= '0; mon_mis <= '0; end
        else begin
            //  v_grant is registered on the boundary edge: look one edge later
            if (bnd_d && req_d && !v_grant && mon_drop != '1) mon_drop <= mon_drop + 1'b1;
            if (bnd_d && !req_d && (req_dd || v_req) && mon_mis != '1) mon_mis <= mon_mis + 1'b1;
        end
    end
endmodule
