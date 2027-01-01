//  Launch-to-capture distance of the V9968 -> sdram_tdm crossing (2026-10-24).
//  For every frame-boundary edge (ps[11], where sdram_tdm takes v_req / v_addr / v_we /
//  v_wdata / v_be), the time since each source register last changed.  A set_max_delay
//  of 7.76 ns on these paths is valid only if no source ever changes closer than 7.76 ns
//  before a boundary edge that reads it (and none changes between that edge and the
//  previous one's 3.88 ns pair).  Bound into tb; observation only.
module edge_probe;
    realtime t_valid = -1e9, t_addr = -1e9, t_we = -1e9, t_wd = -1e9, t_mask = -1e9;
    realtime dmin_valid = 1e9, dmin_addr = 1e9, dmin_we = 1e9, dmin_wd = 1e9, dmin_mask = 1e9;
    longint  n_bound = 0, n_req = 0, n_launch_off = 0, n_launch = 0;
    logic        p_valid; logic [17:0] p_addr; logic p_we; logic [31:0] p_wd; logic [3:0] p_mask;
    `define VI tb.vdp9968.u_vram_interface
    always @(posedge tb.clk_vdp) begin
        #1;
        if (`VI.ff_vram_valid      !== p_valid) t_valid = $realtime;
        if (`VI.ff_vram_address    !== p_addr)  t_addr  = $realtime;
        if (`VI.ff_vram_write      !== p_we)    t_we    = $realtime;
        if (`VI.ff_vram_wdata      !== p_wd)    t_wd    = $realtime;
        if (`VI.ff_vram_wdata_mask !== p_mask)  t_mask  = $realtime;
        if (`VI.ff_vram_valid && !p_valid) begin
            n_launch++;
            //  shared edge: t mod 23.28 ns, both clocks rising together in the bench
            if ((longint'($realtime - 1) % 64'd23280) != 0) n_launch_off++;
        end
        p_valid = `VI.ff_vram_valid; p_addr = `VI.ff_vram_address; p_we = `VI.ff_vram_write;
        p_wd = `VI.ff_vram_wdata; p_mask = `VI.ff_vram_wdata_mask;
    end
    function automatic void upd(inout realtime m, input realtime t);
        realtime d = $realtime - t;
        if (d < m) m = d;
    endfunction
    //  ... and the time from a boundary edge to the next change of any of them (set_min_delay
    //  -3.88).  kept_10 is the control: the same from the edge before the boundary, the shared
    //  one, where they do change (0).
    realtime t_b11 = -1e9, t_b10 = -1e9, dmin_keep = 1e9, dmin_keep10 = 1e9;
    always @(posedge tb.clk_sdram) begin
        if (tb.dut.ps[11]) t_b11 = $realtime;
        if (tb.dut.ps[10]) t_b10 = $realtime;
    end
    always @(`VI.ff_vram_valid, `VI.ff_vram_address, `VI.ff_vram_write, `VI.ff_vram_wdata, `VI.ff_vram_wdata_mask) begin
        upd(dmin_keep, t_b11); #1; upd(dmin_keep10, t_b10);
    end
    final $display("EDGE kept ns: after the boundary %.2f (control, after the shared edge: %.2f)", dmin_keep/1000.0, dmin_keep10/1000.0);
    always @(posedge tb.clk_sdram) if (tb.dut.ps[11]) begin
        //  sampled before this edge's own updates: the value the boundary flops take
        n_bound++;
        if (`VI.ff_vram_valid) begin
            n_req++;
            upd(dmin_valid, t_valid); upd(dmin_addr, t_addr); upd(dmin_we, t_we);
            upd(dmin_wd, t_wd); upd(dmin_mask, t_mask);
        end else upd(dmin_valid, t_valid);
    end
    //  The other way (2026-12-31): v_rdata and v_rvalid into the V9968.  Time since each last
    //  changed at every clk_vdp edge, whether or not that edge uses it: 7.76 ns in MSX1.sdc is
    //  right only if none is ever less.  ord_any is the control: an ordinary clk_sdram
    //  register (dq_p) is seen 3.88 ns after a change.
    realtime t_rd = -1e9, t_rv = -1e9, t_or = -1e9, dmin_rd = 1e9, dmin_rv = 1e9, dmin_or = 1e9;
    longint  n_rd = 0; logic [31:0] p_rd; logic p_rv; logic [15:0] p_or;
    always @(posedge tb.clk_sdram) begin
        #1;
        if (tb.dut.v_rdata  !== p_rd) t_rd = $realtime;
        if (tb.dut.v_rvalid !== p_rv) t_rv = $realtime;
        if (tb.dut.dq_p     !== p_or) t_or = $realtime;
        p_rd = tb.dut.v_rdata; p_rv = tb.dut.v_rvalid; p_or = tb.dut.dq_p;
    end
    always @(posedge tb.clk_vdp) begin
        upd(dmin_rd, t_rd); upd(dmin_rv, t_rv); upd(dmin_or, t_or);
        if (tb.dut.v_rvalid) n_rd++;
    end
    //  the V9968's reset release: rel's rise to the clk_vdp edge that takes it
    realtime t_rel = -1e9, d_rel = -1.0;
    always @(posedge tb.link.rel) t_rel = $realtime;
    always @(posedge tb.clk_vdp) if (tb.link.rel && !tb.link.vdp_reset_n && d_rel < 0 && $realtime > t_rel) d_rel = $realtime - t_rel;
    //  the shared-edge detector: t_geo's change to the clk_sdram edge that takes it
    realtime t_tg = -1e9, dmin_tg = 1e9;
    logic p_tg;
    always @(posedge tb.clk_geo) begin #1; if (tb.link.t_geo !== p_tg) t_tg = $realtime; p_tg = tb.link.t_geo; end
    always @(posedge tb.clk_sdram) upd(dmin_tg, t_tg);
    final $display("EDGE release ns: rel %.2f | detector: t_geo %.2f", d_rel/1000.0, dmin_tg/1000.0);
    final $display("EDGE reads %0d | min launch->capture ns: v_rdata %.2f v_rvalid %.2f (ord_any %.2f)",
        n_rd, dmin_rd/1000.0, dmin_rv/1000.0, dmin_or/1000.0);
    final $display("EDGE boundaries %0d with-request %0d launches %0d off-shared-edge %0d | min launch->capture ns: valid %.2f addr %.2f we %.2f wdata %.2f mask %.2f",
        n_bound, n_req, n_launch, n_launch_off, dmin_valid/1000.0, dmin_addr/1000.0, dmin_we/1000.0, dmin_wd/1000.0, dmin_mask/1000.0);
endmodule
bind tb edge_probe u_edge_probe();
