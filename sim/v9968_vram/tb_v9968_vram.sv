`timescale 1ps/1ps
//  The real V9968 (rtl/video/v9968, unmodified) on sdram_tdm's V slot through v9968_link,
//  over the checking SDRAM model (sim/sdram_tdm/sdram_chk.sv).  2026-10-21, plan S2.
//
//  clk_sdram 7.760 ns, clk_vdp 11.640 ns, both rising at t = 0: they share an edge every
//  23.28 ns, as the PLL's outputs do.  A CPU task drives the V9968's bus: SCREEN 5,
//  display on, VRAM written through port 98h and read back, so the VRAM port carries
//  screen and sprite fetches, CPU reads and writes, and VDP-command-cache traffic.
//
//  Checks (every one counted; RESULT PASS needs all):
//    lat   every vram_rdata_en sampled exactly 8 clk_vdp after the request was (ip_sdram's
//          contract); histogram printed
//    data  the read word against a shadow of every byte written through the port (bytes
//          never written are not compared; count of compared bytes printed)
//    order every read answered, none unanswered at the end, no rdata_en without a read
//    drop / mis: v9968_link's monitors (request not taken / request off the frame grid)
//    cpu   the bytes read back through port 98h equal what was written
//  +ph=N is not a run-time knob: RELEASE_PH is a parameter, see run.sh (-GRELEASE_PH=N).
module altddio_out #(parameter extend_oe_disable = "OFF", intended_device_family = "",
    invert_output = "OFF", lpm_hint = "", lpm_type = "", oe_reg = "", power_up_high = "OFF",
    parameter int width = 1)
  (input [width-1:0] datain_h, datain_l, input outclock, output [width-1:0] dataout,
   input aclr, aset, oe, outclocken, sclr, sset);
    assign dataout = outclock ? datain_h : datain_l;
endmodule

module tb #(parameter int RELEASE_PH = 0);
    logic clk_sdram = 1, clk_vdp = 1, clk_geo = 1;     // rising together every 23.28 ns, as the PLL outputs
    always #3880 clk_sdram = ~clk_sdram;
    always #5820 clk_vdp   = ~clk_vdp;
    always #11640 clk_geo  = ~clk_geo;

    int m128 = 1, ms = 3, nbytes = 4096, cmd = 0, hs = 0, scr = 5;
    initial begin
        void'($value$plusargs("m128=%d", m128));
        void'($value$plusargs("ms=%d", ms));
        void'($value$plusargs("bytes=%d", nbytes));
        void'($value$plusargs("cmd=%d", cmd));
        void'($value$plusargs("hs=%d", hs));      // V9968 high-speed command mode (force_highspeed)
        void'($value$plusargs("scr=%d", scr));    // SCREEN 5, 7 or 8
        void'($value$plusargs("scan=%d", scan));  // scanline_level 0..3 (MSX1 core change)
        void'($value$plusargs("sp3=%d", sp3));    // R#20 SP3 (sprite mode 3) in the +cmd=3 test
        void'($value$plusargs("demo=%d", demo));  // +cmd=3 with SUPER CAT's exact registers (oracle trace), overrides below
        void'($value$plusargs("r1=%h", r1)); void'($value$plusargs("r20=%h", r20)); void'($value$plusargs("r21=%h", r21));
        void'($value$plusargs("r25=%h", r25)); void'($value$plusargs("r8=%h", r8));
        void'($value$plusargs("sat=%s", satf)); void'($value$plusargs("satms=%d", satms));   // SP3 sprite test: SAT bytes -> 10000h, display on
        void'($value$plusargs("satpre=%d", satpre));
        void'($value$plusargs("ct55=%d", ct55));
        void'($value$plusargs("offat=%d", offat));
        void'($value$plusargs("wl=%d", wl));
        void'($value$plusargs("lnsw=%d", lnsw));
        void'($value$plusargs("aso=%d", aso));
        void'($value$plusargs("pollpad=%d", pollpad));
        void'($value$plusargs("ie1=%d", ie1)); void'($value$plusargs("disp=%d", disp)); void'($value$plusargs("ie1off=%d", ie1off)); void'($value$plusargs("fhoff=%d", fhoff)); void'($value$plusargs("fhpoll=%d", fhpoll));   // +fhoff=N: IE1 off, VBLANK IRQ handler reads S#1 first (Knightmare 224 v2)
        void'($value$plusargs("ie1line=%h", ie1line)); void'($value$plusargs("ie1r9=%h", ie1r9)); void'($value$plusargs("ie1dly=%d", ie1dly));
        void'($value$plusargs("bank=%d", bank));
        void'($value$plusargs("wb=%d", wb)); void'($value$plusargs("wbent=%d", wbent)); void'($value$plusargs("wbgap=%d", wbgap)); void'($value$plusargs("wbhr=%d", wbhr)); void'($value$plusargs("wbhrlag=%d", wbhrlag));
        void'($value$plusargs("hsr=%d", hsr));
        void'($value$plusargs("tput=%d", tput)); void'($value$plusargs("tpn=%d", tpn));
        void'($value$plusargs("mix=%d", mix)); void'($value$plusargs("mixrep=%d", mixrep)); void'($value$plusargs("iogap=%d", iogap));
        void'($value$plusargs("ovs=%d", ovs)); void'($value$plusargs("ovsln=%d", ovsln)); void'($value$plusargs("ovscmd=%d", ovscmd));   // +ovs=N trials of Shaolin's overscan + display-off + HMMV/HMMM; +ovsln=0 control (no LN=0); +ovscmd=HMMMs per trial   // +ie1line=D2 +ie1r9=80: ASO's second split (line 210, 212 lines); +ie1dly=clk_vdp from int_n to the S#1 read
        void'($value$plusargs("rpl=%s", rplf)); void'($value$plusargs("rplscale=%d", rplscale));   // +rplscale=P: event times x P/100 (R800 runs ~1.8x openMSX between I/O)   // +rpl=<file>: replay an oracle window (tools: aso_win.txt), paced, reads not forced   // +ie1=N: ASO 224's first in-game wait, line IRQ taken as int_n (no polling); +disp=1 control: display on   // +aso: extra clk_vdp per S#1 poll (moves the read phase against the line match)        // >0: ASO 224's per-frame line-IRQ loop for that many frames
        void'($value$plusargs("lr_sx=%d", lr_sx)); void'($value$plusargs("lr_sy=%d", lr_sy));      // +lr_*: one LRMM with these
        void'($value$plusargs("lr_vx=%d", lr_vx)); void'($value$plusargs("lr_vy=%d", lr_vy));      //  start/vectors (SUPER CAT frames)      // >=0: km224's overscan trick: 212 lines, R#9 LN=0 written at screen line lnsw (0 = never: control)          // 0..6: the seven V9938-referenced workloads of rtl/video/VDP/sim/tb_vdpcmd7.vhd    // >=0: display on 20 ms, then R#1=00 lands offat clk_vdp after the selector's (phase 2, sub 0) edge, then the LRMM      // 1: sprite colour table 0FE00h..0FFFFh = 55h and SAT 10000h..1007Fh = 0 (the oracle's VRAM at the hang)  // 1: write the SAT bytes before the command, no display change (replay's exact state)
    end

    //  ── SDRAM controller + model ──────────────────────────────────────────
    wire [15:0] DQ; wire [12:0] A; wire [1:0] BA;
    wire nCS, nWE, nRAS, nCAS, CKE, SCLK, DQML, DQMH;
    logic init = 1;
    wire v_go, v_req, v_we, v_grant, v_rvalid;
    wire [19:0] v_addr; wire [31:0] v_wdata, v_rdata; wire [3:0] v_be, tdm_ph;
    wire [7:0] cd [4];
    sdram_tdm #(.CACHE_LINES(1024)) dut (
        .init(init), .clk(clk_sdram), .mode128(m128[0]), .mode64(1'b0), .v_en(1'b1),
        .v_go(v_go), .tdm_ph(tdm_ph), .tdm_run(), .cpu_paced(1'b1),
        .SDRAM_DQ(DQ), .SDRAM_A(A), .SDRAM_DQML(DQML), .SDRAM_DQMH(DQMH), .SDRAM_BA(BA),
        .SDRAM_nCS(nCS), .SDRAM_nWE(nWE), .SDRAM_nRAS(nRAS), .SDRAM_nCAS(nCAS), .SDRAM_CKE(CKE),
        .SDRAM_CLK(SCLK),
        .ch1_addr(27'd0), .ch1_dout(cd[0]), .ch1_din(8'd0), .ch1_req(1'b0), .ch1_rnw(1'b1), .ch1_ready(),
        .ch2_addr(27'd0), .ch2_dout(cd[1]), .ch2_din(8'd0), .ch2_req(1'b0), .ch2_rnw(1'b1), .ch2_ready(),
        .ch2_rdtog(), .ch2_hit(), .ch2_busy(),
        .ch3_addr(27'd0), .ch3_dout(cd[2]), .ch3_din(8'd0), .ch3_req(1'b0), .ch3_rnw(1'b1), .ch3_ready(),
        .ch3_done(),
        .ch4_addr(27'd0), .ch4_dout(cd[3]), .ch4_dout16(), .ch4_din(8'd0), .ch4_req(1'b0), .ch4_rnw(1'b1), .ch4_ready(),
        .v_req(v_req), .v_we(v_we), .v_addr(v_addr), .v_wdata(v_wdata), .v_be(v_be),
        .v_grant(v_grant), .v_rdata(v_rdata), .v_rvalid(v_rvalid)
    );
`ifdef ONECHIP
    sdram_chk #(.NCHIP(1), .COLS(512)) chip2 (
`else
    sdram_chk #(.NCHIP(2), .COLS(1024)) chip2 (
`endif
        .clk(SCLK), .dq(DQ), .a(A), .ba(BA), .ncs(nCS),
        .nras(nRAS), .ncas(nCAS), .nwe(nWE), .fpga_oe(dut.dq_oe_o));

    //  ── link + V9968 ──────────────────────────────────────────────────────
    wire        vdp_reset_n;
    wire [21:2] vram_address; wire vram_write, vram_valid, vram_rdata_en;
    wire [31:0] vram_wdata, vram_rdata; wire [3:0] vram_wdata_mask;
    wire [15:0] mon_drop, mon_mis;
    v9968_link #(.RELEASE_PH(RELEASE_PH)) link (
        .clk_sdram(clk_sdram), .clk_vdp(clk_vdp), .clk_geo(clk_geo), .rst(init), .sdram_run(dut.run),
        .tdm_ph(tdm_ph), .v_go(v_go), .vdp_reset_n(vdp_reset_n),
        .vram_address(vram_address), .vram_write(vram_write), .vram_valid(vram_valid),
        .vram_wdata(vram_wdata), .vram_wdata_mask(vram_wdata_mask),
        .vram_rdata(vram_rdata), .vram_rdata_en(vram_rdata_en),
        .v_req(v_req), .v_we(v_we), .v_addr(v_addr), .v_wdata(v_wdata), .v_be(v_be),
        .v_grant(v_grant), .v_rdata(v_rdata), .v_rvalid(v_rvalid),
        .mon_drop(mon_drop), .mon_mis(mon_mis));

    logic [2:0] bus_address = 0; logic bus_ioreq = 0, bus_write = 0, bus_valid = 0;
    logic [7:0] bus_wdata = 0; wire bus_ready, bus_rdata_en; wire [7:0] bus_rdata;
    string satf = ""; int satms = 50, satpre = 0, ct55 = 0, offat = -1, wl = -1, lnsw = -1, lr_sx = -1, lr_sy = 0, lr_vx = 0, lr_vy = 0, aso = 0, pollpad = 0, ie1 = 0, disp = 0, ie1off = 0, fhoff = 0, ie1line = 'h68, ie1r9 = 'h00, ie1dly = 400, ovs = 0, ovsln = 1, ovscmd = 64, fhpoll = 0;
    int wb = 0, wbent = 10000, wbgap = 8660, wbhr = 0, wbhrlag = 1000;   // +wb: WBML band splits (ns)
    int hsr = 1;                           // +hsr=0: R#20 HS off in +tput=2/3
    int tput = 0, tpn = 12;                // +tput=1: command throughput in G7 (see below)
    int bank = 0;                          // +bank=1: the 4 MB VRAM banks (R#28) through the whole V path
    int mix = 0, mixrep = 1, iogap = 40;   // +mix=N: N bytes to 98h (10000h) while the command runs; +iogap: clk_vdp after each OUT
    string rplf = ""; int rplscale = 100;
    int scan = 0, sp3 = 0, demo = 0, r1 = 0, r20 = 8'h1F, r21 = 8'h3A, r25 = 3, r8 = 8;
    wire d_hs, d_en; wire [7:0] d_r, d_g, d_b;
    //  scanlines: the sum of r+g+b over displayed pixels per line parity (lines counted
    //  at each hsync fall); the ratio dim/bright parity should be 1 - scan/4
    longint sl_sum [2]; int sl_par = 0; logic d_hs_q = 1'b1;
    always @(posedge clk_vdp) begin
        d_hs_q <= d_hs;
        if (d_hs_q && !d_hs) sl_par <= sl_par ^ 1;
        if (d_en) sl_sum[sl_par] += d_r + d_g + d_b;
    end
    final if (sl_sum[0] + sl_sum[1] > 0)
        $display("SCANLINE level %0d: line sums %0d / %0d, ratio %.3f (want %.3f)", scan, sl_sum[0], sl_sum[1],
                 real'(sl_sum[0] < sl_sum[1] ? sl_sum[0] : sl_sum[1]) / real'(sl_sum[0] < sl_sum[1] ? sl_sum[1] : sl_sum[0]),
                 1.0 - scan / 4.0);
    //  command waits (vdp_command.v): +w=a,b,...(12, order hmmc ymmm hmmm hmmv lmmc lmcm lmmm
    //  lmmv line srch pset point) or +v9938=1 for rtl/video/v9968_cmdwait.sv's table; default 40s
    logic [95:0] cmdw; int v9938 = 0; int cmp = 0, cmpdisp = 1, mskt = 0, mskv = 0, r27v = 0, spx = -1, sp3x = -1, r26v = 0, g5 = 0, stt = 0, sttline = 10; string sttregs = "", sttvram = ""; wire [95:0] cmdw_tab;
    v9968_cmdwait u_cw (.v9938(1'b1), .cmd_wait(cmdw_tab));
    initial begin
        string ws; int vals [12]; int n = 0, v = 0; bit any = 0;
        cmdw = {12{8'd40}};
        void'($value$plusargs("v9938=%d", v9938)); void'($value$plusargs("cmp=%d", cmp)); void'($value$plusargs("mskt=%d", mskt)); void'($value$plusargs("mskv=%d", mskv)); void'($value$plusargs("r27v=%d", r27v)); void'($value$plusargs("spx=%d", spx)); void'($value$plusargs("sp3x=%d", sp3x)); void'($value$plusargs("g5=%d", g5)); void'($value$plusargs("stt=%d", stt)); void'($value$plusargs("sttline=%d", sttline)); void'($value$plusargs("sttregs=%s", sttregs)); void'($value$plusargs("sttvram=%s", sttvram)); void'($value$plusargs("r26v=%d", r26v)); void'($value$plusargs("cmpdisp=%d", cmpdisp));
        if (v9938) cmdw = cmdw_tab;
        if ($value$plusargs("w=%s", ws)) begin
            foreach (ws[i]) begin
                if (ws[i] >= "0" && ws[i] <= "9") begin v = v * 10 + (ws[i] - "0"); any = 1; end
                else if (any) begin vals[n++] = v; v = 0; any = 0; end
            end
            if (any) vals[n++] = v;
            for (int i = 0; i < 12; i++) cmdw[95 - 8*i -: 8] = 8'(vals[i]);
        end
    end
    wire v_int_n;
    vdp vdp9968 (
        .reset_n(vdp_reset_n), .clk(clk_vdp), .initial_busy(1'b0),
        .bus_address(bus_address), .bus_ioreq(bus_ioreq), .bus_write(bus_write), .bus_valid(bus_valid),
        .bus_ready(bus_ready), .bus_wdata(bus_wdata), .bus_rdata(bus_rdata), .bus_rdata_en(bus_rdata_en),
        .int_n(v_int_n),
        .vram_address(vram_address), .vram_write(vram_write), .vram_valid(vram_valid),
        .vram_wdata(vram_wdata), .vram_wdata_mask(vram_wdata_mask),
        .vram_rdata(vram_rdata), .vram_rdata_en(vram_rdata_en), .vram_refresh(),
        .display_hs(d_hs), .display_vs(), .display_en(d_en), .display_r(d_r), .display_g(d_g), .display_b(d_b),
        .force_highspeed(hs != 0),
        .ext_cmd_wr(1'b0), .ext_cmd_num(6'd0), .ext_cmd_data(8'd0), .ext_cmd_fill_span(1'b0), .ext_cmd_ce(),
        .scanline_level(2'(scan)), .cmd_wait(cmdw),
        .button(2'b00),
        .pulse0(), .pulse1(), .pulse2(), .pulse3(), .pulse4(), .pulse5(), .pulse6(), .pulse7());

    `define SSG vdp9968.u_timing_control.u_ssg
    //  +ppm=<prefix> +ppmt0=<ms> +ppmn=<frames>: palette output (before upscan) of whole frames as PPM,
    //  x = screen dot -16..255 at two samples per dot (phases 4 and 12), lines 0..211.
    string ppmpre = ""; int ppmt0 = 0, ppmn = 0; bit pcap = 0; int pframe = -1;
    logic [23:0] pbuf [212][544];
    always @(posedge clk_vdp) if (pcap) begin
        automatic int y = $signed(vdp9968.w_screen_pos_y); automatic int x = $signed(vdp9968.w_screen_pos_x[13:4]);
        automatic logic [3:0] ph = vdp9968.w_screen_pos_x[3:0];
        if (y >= 0 && y < 212 && x >= -16 && x < 256 && (ph == 4 || ph == 12))
            pbuf[y][(x + 16) * 2 + (ph == 12)] = {vdp9968.w_vdp_r, vdp9968.w_vdp_g, vdp9968.w_vdp_b};
    end
    initial begin
        void'($value$plusargs("ppm=%s", ppmpre)); void'($value$plusargs("ppmt0=%d", ppmt0)); void'($value$plusargs("ppmn=%d", ppmn));
        if (ppmpre != "") begin
            wait ($time >= 64'(ppmt0) * 64'd1_000_000_000);
            for (int f = 0; f < ppmn; f++) begin
                int fd;
                wait (vdp9968.w_screen_pos_y == 10'h3FF); wait (vdp9968.w_screen_pos_y == 10'd0);
                pframe = f; pcap = 1; wait (vdp9968.w_screen_pos_y == 10'd212); pcap = 0;
                fd = $fopen($sformatf("%s_%03d.ppm", ppmpre, f), "wb");
                $fwrite(fd, "P6\n544 212\n255\n");
                for (int y = 0; y < 212; y++) for (int x = 0; x < 544; x++) $fwrite(fd, "%c%c%c", pbuf[y][x][23:16], pbuf[y][x][15:8], pbuf[y][x][7:0]);
                $fclose(fd);
                $display("PPM frame %0d at %0.1f ms", f, real'($time) / 1e9);
            end
        end
    end
    int aso_f = 0; logic f_q = 0;
    //  every line-match pulse and every FH clear while +aso runs (why a wait missed its FH)
    logic lh_q = 0;
    always @(posedge clk_vdp) if (aso > 0) begin
        if (`SSG.ff_intr_line) $display("ASO   match: screen %0d R#19=%02h R#23=%02h v_count %0d t=%0t", $signed(`SSG.w_screen_pos_y),
                                         vdp9968.u_cpu_interface.reg_interrupt_line, vdp9968.reg_vertical_offset, `SSG.ff_v_count, $time);
        lh_q <= vdp9968.u_cpu_interface.ff_line_interrupt;
        if (lh_q && !vdp9968.u_cpu_interface.ff_line_interrupt) $display("ASO   FH cleared at screen %0d t=%0t", $signed(`SSG.w_screen_pos_y), $time);
    end
    //  stale status read: an S#1 read that clears FH while the latched status byte (one
    //  clock old) still shows FH=0 -- the CPU sees 0 and the flag is gone.
    int stale_fh = 0;
    always @(posedge clk_vdp) if (vdp9968.u_cpu_interface.w_read && vdp9968.u_cpu_interface.ff_port1
                                  && vdp9968.u_cpu_interface.ff_status_register_pointer == 4'd1
                                  && vdp9968.u_cpu_interface.ff_line_interrupt
                                  && !vdp9968.u_cpu_interface.ff_status_register[0]) begin
        stale_fh++; $display("ASO   STALE S#1 read cleared FH unseen t=%0t", $time);
    end
    always @(posedge clk_vdp) begin
        f_q <= vdp9968.u_cpu_interface.ff_frame_interrupt;
        if (aso > 0 && vdp9968.u_cpu_interface.ff_frame_interrupt && !f_q) begin
            aso_f++;
            $display("ASO F raised at screen line %0d (v_count %0d), LN=%0d", $signed(`SSG.w_screen_pos_y), `SSG.ff_v_count, vdp9968.reg_212lines_mode);
        end
    end
    //  ── VRAM port checker (clk_vdp) ───────────────────────────────────────
    //  4 MB (16 banks), on every board map (the 32 MB map's upper 2 MB is on bank 3 rows 01)
    logic [7:0] shadow [0:4194303];
    bit         known  [0:4194303];
    function automatic int sh(input int a); return a; endfunction
    longint kv = 0;                               // clk_vdp edge count
    longint q_k[$]; int q_a[$];
    int nrd = 0, nwr = 0, nbyte_cmp = 0, bad_lat = 0, bad_data = 0, bad_order = 0, noans = 0;
    int lat_hist[0:31];
    always @(posedge clk_vdp) begin
        kv++;
        if (vdp_reset_n) begin
            //  a read whose answer is past due and did not come: the V slot did not take it
            //  (refresh, link mon_drop); counted, not matched against a later answer
            while (q_k.size() != 0 && kv - q_k[0] > 8 && !(vram_rdata_en && kv - q_k[0] == 8)) begin
                void'(q_k.pop_front()); void'(q_a.pop_front()); noans++;
            end
            if (vram_rdata_en) begin
                if (q_k.size() == 0) begin
                    bad_order++;
                    if (bad_order <= 5) $display("TB ERR t=%0t rdata_en with no read outstanding", $time);
                end else begin
                    longint k0; int a; int d;
                    k0 = q_k.pop_front(); a = q_a.pop_front();
                    d = int'(kv - k0);
                    lat_hist[d > 31 ? 31 : d]++;
                    if (d != 8) begin
                        bad_lat++;
                        if (bad_lat <= 5) $display("TB ERR t=%0t read %05h answered %0d clk_vdp after its request (want 8)", $time, a*4, d);
                    end
                    for (int b = 0; b < 4; b++)
                        if (known[sh(a*4+b)]) begin
                            nbyte_cmp++;
                            if (vram_rdata[b*8 +: 8] !== shadow[sh(a*4+b)]) begin
                                bad_data++;
                                if (bad_data <= 5) $display("TB ERR t=%0t read %06h byte %0d = %02h, written %02h", $time, a*4, b, vram_rdata[b*8 +: 8], shadow[sh(a*4+b)]);
                            end
                        end
                end
            end
            if (vram_valid) begin
                if (vram_write) begin
                    nwr++;
                    for (int b = 0; b < 4; b++)
                        if (!vram_wdata_mask[b]) begin
                            shadow[sh({vram_address, 2'b00} + b)] = vram_wdata[b*8 +: 8];
                            known [sh({vram_address, 2'b00} + b)] = 1;
                        end
                end else begin
                    nrd++; q_k.push_back(kv); q_a.push_back(int'(vram_address));
                end
            end
        end
    end

    //  ── V-slot occupancy per TDM frame (plan S3, measurement 2) ─────────────
    //  At each frame boundary: did the V9968 request?  Runs of busy frames, and per
    //  7.8125 us window (84 frames) the number of idle frames, from the first display
    //  frame on (mon_on).  An idle frame is where the VRAM chip may refresh.
    bit  mon_on = 0;
    longint fr_n = 0, fr_idle = 0, run_busy = 0, run_max = 0, win_fr = 0, win_idle = 0, win_min = 1000, win_n = 0, win0 = 0;
    int  run_hist [0:9];          // busy-run length: 0,1,2,3,4-7,8-15,16-31,32-63,64-127,128+
    always @(posedge clk_sdram) if (mon_on && dut.run && tdm_ph == 4'd11) begin
        fr_n++; win_fr++;
        if (v_req) run_busy++;
        else begin
            int b;
            fr_idle++; win_idle++;
            b = run_busy < 4 ? int'(run_busy) : run_busy < 8 ? 4 : run_busy < 16 ? 5 : run_busy < 32 ? 6 : run_busy < 64 ? 7 : run_busy < 128 ? 8 : 9;
            run_hist[b]++;
            if (run_busy > run_max) run_max = run_busy;
            run_busy = 0;
        end
        if (win_fr == 84) begin
            if (win_idle == 0) win0++;
            if (win_idle < win_min) win_min = win_idle;
            win_n++; win_fr = 0; win_idle = 0;
        end
    end

    //  ── CPU bus (clk_vdp) ─────────────────────────────────────────────────
    int cpu_bad = 0, cpu_n = 0;
    //  CPU bus timing (plan S5, the adapter): clk_vdp from valid to the accepting edge
    //  (bus_ready), and from acceptance to bus_rdata_en on reads, per port
    int acc_max [8], rd_max [8], acc_n [8], rd_n [8];
    int rd_hist [0:15];
    task automatic io(input logic wr, input logic [2:0] port, input logic [7:0] d, output logic [7:0] q);
        @(negedge clk_vdp);
        bus_ioreq = 1; bus_address = port; bus_write = wr; bus_wdata = d; bus_valid = 1;
        begin
            int w = 0;
            do begin @(posedge clk_vdp); w++; end while (!bus_ready && w < 20000);
            if (w > acc_max[port]) acc_max[port] = w; acc_n[port]++;
            if (!bus_ready) begin
                //  the V9968 waits for a VRAM answer without a time limit: a read the port
                //  never answered (or answered off its time) hangs its bus for ever
                $display("TB ERR t=%0t bus_ready stuck low 20000 clk_vdp (a VRAM read never answered?) reads %0d, answered-late %0d, not answered %0d",
                         $time, nrd, bad_lat, noans);
                $display("V9968 VRAM RESULT FAIL (hung)");
                $finish;
            end
        end
        @(negedge clk_vdp); bus_valid = 0;
        q = 8'hxx;
        if (!wr) begin
            int w = 0;
            do begin @(posedge clk_vdp); w++; end while (!bus_rdata_en && w < 2000);
            q = bus_rdata;
            if (w > rd_max[port]) rd_max[port] = w; rd_n[port]++;
            rd_hist[w / 8 > 15 ? 15 : w / 8]++;
        end
        repeat (4) @(posedge clk_vdp);
        @(negedge clk_vdp); bus_ioreq = 0;
        repeat (iogap) @(posedge clk_vdp);      // a turbo-R800 OUT pair is ~0.5 us apart; 40 clk_vdp = 0.47 us (+iogap)
    endtask
    task automatic wreg(input int r, input logic [7:0] v);
        logic [7:0] q; io(1, 3'd1, v, q); io(1, 3'd1, 8'h80 | r[7:0], q);
    endtask
    task automatic set_addr(input logic [16:0] a, input bit wr);
        logic [7:0] q;
        wreg(14, {5'd0, a[16:14]});
        io(1, 3'd1, a[7:0], q);
        io(1, 3'd1, {2'b00, a[13:8]} | (wr ? 8'h40 : 8'h00), q);
    endtask

    //  +tput helpers: one VDP command, timed from the edge after the R#46 write to CE = 0
    task automatic cmd1(input logic [7:0] r30, input int sx, sy, dx, dy, nx, ny,
                        input logic [7:0] col, arg, cmd, output realtime d);
        realtime t0; int w;
        wreg(30, r30);
        wreg(32, 8'(sx)); wreg(33, 8'(sx >> 8)); wreg(34, 8'(sy)); wreg(35, 8'(sy >> 8));
        wreg(36, 8'(dx)); wreg(37, 8'(dx >> 8)); wreg(38, 8'(dy)); wreg(39, 8'(dy >> 8));
        wreg(40, 8'(nx)); wreg(41, 8'(nx >> 8)); wreg(42, 8'(ny)); wreg(43, 8'(ny >> 8));
        wreg(44, col); wreg(45, arg); wreg(46, cmd);
        t0 = $realtime; w = 0;
        while (vdp9968.u_command.ff_command_execute && w < 40000000) begin @(posedge clk_vdp); w++; end
        if (w >= 40000000) begin $display("TPUT: a command did not finish (cmd %02h)", cmd); $finish; end
        d = $realtime - t0;
    endtask
    task automatic cmdt(input string nm, input int n, input logic [7:0] r30, input int sx, sy, dx, dy, nx, ny,
                        input logic [7:0] col, arg, cmd);
        realtime d, mn, mx, sm; mn = 1e18; mx = 0; sm = 0;
        for (int r = 0; r < n; r++) begin
            cmd1(r30, sx, sy, dx, dy, nx, ny, col, arg, cmd, d);
            sm += d; if (d < mn) mn = d; if (d > mx) mx = d;
            repeat (3571 + r * 977) @(posedge clk_vdp);
        end
        $display("TPUT %s: n %0d  min %0.2f us (%0d clk)  mean %0.2f us  max %0.2f us (%0d clk)", nm, n,
                 mn / 1e6, int'(mn / 11640), sm / n / 1e6, mx / 1e6, int'(mx / 11640));
    endtask
    //  n bytes of one bank through port 98h reads, as a hex string
    task automatic rdbank(input string nm, input int bk, input logic [16:0] a, input int n);
        logic [7:0] q; string s; s = "";
        wreg(28, 8'(bk)); set_addr(a, 0);
        for (int k = 0; k < n; k++) begin io(0, 3'd0, 8'h00, q); s = {s, $sformatf("%02h ", q)}; end
        $display("TPUT read %s (bank %0d, %05h): %s", nm, bk, a, s);
    endtask

    //  +wb helpers (WBML V9968's band splits): an I/O at an absolute time; a port #1 pair
    task automatic io_at(input realtime tt, input logic wr, input logic [2:0] port, input logic [7:0] d, output logic [7:0] q);
        if ($realtime < tt) #(tt - $realtime);
        io(wr, port, d, q);
    endtask
    //  per output dot of one line: the palette inputs, as runs of {bg enable, page, y group,
    //  (x6 - dot) mod 64} and the dots where a sprite pixel is on
    task automatic wbline(input int ln);
        logic [9:0] last; int run, st; string sp; int d;
        last = '1; run = 0; st = 0; sp = "";
        wait (vdp9968.w_screen_pos_y == 10'(ln));
        while (vdp9968.w_screen_pos_y == 10'(ln)) begin
            @(posedge clk_vdp);
            if (vdp9968.w_screen_pos_x[3:0] == 4'd8) begin
                logic [9:0] c; logic [7:0] b;
                d = $signed(vdp9968.w_screen_pos_x[13:4]);
                b = vdp9968.w_screen_mode_display_color;
                c = {vdp9968.w_screen_mode_display_color_en, b[7], b[6], 1'b0, 6'(b[5:0] - 6'(d))};
                if (!vdp9968.w_screen_mode_display_color_en) c[8:0] = '0;
                if (vdp9968.w_sprite_display_color_en && vdp9968.w_sprite_display_color != 0) sp = {sp, $sformatf("%0d ", d)};
                if (c == last) run++;
                else begin
                    if (run > 0) $display("WB line %0d dots %0d..%0d: en %0d page %0d ygrp %0d shift %0d", ln, st, st + run - 1, last[9], last[8], last[7], last[5:0]);
                    last = c; run = 1; st = d;
                end
            end
        end
        if (run > 0) $display("WB line %0d dots %0d..%0d: en %0d page %0d ygrp %0d shift %0d", ln, st, st + run - 1, last[9], last[8], last[7], last[5:0]);
        $display("WB line %0d sprite dots: %s", ln, sp);
    endtask

    //  +wb=3|4 helpers: a handler's I/O list ({write, port, data}) from the next FH pulse, the
    //  first I/O +wbent ns after it and the rest +wbgap ns apart; the bank-aware line dump
    //  (VRAM byte = {bank, page, y group, x mod 32})
    task automatic wbseq(input string nm, input logic [11:0] ops [$]);
        realtime t0; logic [7:0] q;
        @(posedge vdp9968.w_intr_line);
        t0 = $realtime + wbent * 1000.0;
        foreach (ops[i]) begin
            io_at(t0 + i * wbgap * 1000.0, ops[i][11], ops[i][10:8], ops[i][7:0], q);
            if (ops[i][11] && ops[i][10:8] == 3'd1 && ops[i][7])
                $display("WB %s: R#%0d written at line %0d dot %0d", nm, ops[i][5:0], vdp9968.w_screen_pos_y, $signed(vdp9968.w_screen_pos_x[13:4]));
        end
    endtask
    task automatic wbline2(input int ln);
        logic [9:0] last; int run, st; string sp; int d;
        last = '1; run = 0; st = 0; sp = "";
        wait (vdp9968.w_screen_pos_y == 10'(ln));
        while (vdp9968.w_screen_pos_y == 10'(ln)) begin
            @(posedge clk_vdp);
            if (vdp9968.w_screen_pos_x[3:0] == 4'd8) begin
                logic [9:0] c; logic [7:0] b;
                d = $signed(vdp9968.w_screen_pos_x[13:4]);
                b = vdp9968.w_screen_mode_display_color;
                c = {vdp9968.w_screen_mode_display_color_en, 1'b0, b[7], b[6], b[5], 5'(b[4:0] - 5'(d))};
                if (!vdp9968.w_screen_mode_display_color_en) c[8:0] = '0;
                if (vdp9968.w_sprite_display_color_en && vdp9968.w_sprite_display_color != 0) sp = {sp, $sformatf("%0d ", d)};
                if (c == last) run++;
                else begin
                    if (run > 0) $display("WB2 line %0d dots %0d..%0d: en %0d bank %0d page %0d ygrp %0d shift %0d", ln, st, st + run - 1, last[9], last[7], last[6], last[5], last[4:0]);
                    last = c; run = 1; st = d;
                end
            end
        end
        if (run > 0) $display("WB2 line %0d dots %0d..%0d: en %0d bank %0d page %0d ygrp %0d shift %0d", ln, st, st + run - 1, last[9], last[7], last[6], last[5], last[4:0]);
        $display("WB2 line %0d sprite dots: %s", ln, sp);
    endtask

    logic [7:0] pat [0:65535];
    initial begin
        logic [7:0] q;
        int runs = 0;
        repeat (20) @(posedge clk_sdram);
        init = 0;
        wait (dut.run); $display("TB t=%0t sdram_tdm running", $time);
        wait (vdp_reset_n); $display("TB t=%0t V9968 out of reset", $time);
        repeat (2000) @(posedge clk_vdp);
        //  SCREEN 5, 212 lines, display on, sprites on, name table 0, sprite tables at 7600h/7A00h
        wreg(0, scr == 8 ? 8'h0E : scr == 7 ? 8'h0A : 8'h06); wreg(1, 8'h60); wreg(2, 8'h1F); wreg(5, 8'hEF); wreg(11, 8'h00);
        //  +bank=1: R#28 (CPU bank) through the link and sdram_tdm.  Banks 0, 1, 9, 15 get a
        //  4-byte pattern each at 01230h, then each is read back; all four distinct on every
        //  board map (banks 8-15 = the upper 2 MB: bank 3 rows 01 on a 32 MB board).
        //  Negative control: +bank=2 leaves the bank at 0 for the reads (must FAIL).
        if (bank > 0) begin
            automatic int bad = 0;
            automatic int banks [4] = '{0, 1, 9, 15};
            io(1, 3'd4, 8'h00, q);             // Port#4: LockExtReg = 0
            wreg(21, 8'h00);                   // V58 = 0: extended mode
            foreach (banks[i]) begin
                wreg(28, 8'(banks[i])); set_addr(17'h01230, 1);
                for (int k = 0; k < 4; k++) io(1, 3'd0, 8'(banks[i] * 16 + k + 1), q);
            end
            foreach (banks[i]) begin
                automatic int src = banks[i];
                wreg(28, bank == 2 ? 8'd0 : 8'(banks[i])); set_addr(17'h01230, 0);
                for (int k = 0; k < 4; k++) begin
                    io(0, 3'd0, 8'h00, q);
                    if (q !== 8'(src * 16 + k + 1)) begin
                        $display("BANKBAD bank %0d byte %0d exp %02h got %02h", banks[i], k, 8'(src * 16 + k + 1), q);
                        bad++;
                    end
                end
            end
            //  (no string ternaries in $display: Verilator prints them as numbers)
            $display("BANK m128=%0d: %0d bad of 16 (banks 0 1 9 15)", m128, bad);
            if (bad == 0) $display("BANK RESULT PASS"); else $display("BANK RESULT FAIL");
            $finish;
        end
        //  +tput=1: command throughput in GRAPHIC7 (SCREEN 8), HS = 1, display and sprites on,
        //  212 lines, extended mode -- WBML V9968's setup (R#0 = 0Eh, R#20 = 1Fh, R#21 = 0).
        //  Time from the edge after the R#46 write to CE = 0 (vdp9968.u_command.ff_command_execute),
        //  each case TPN times at different points of the frame.  Build with -DCHK_UNWRITTEN_ZERO.
        //    A  HMMM 256 x 8,   bank 0 page 1 -> bank 0 page 0
        //    B  HMMM 256 x 256, bank 3 page 0 -> bank 0 page 0
        //    C  HMMM 256 x 256, bank 0 page 1 -> bank 0 page 0   (same size, one bank: the control)
        //    D  LFMM 8 characters of 8 x 8, font in bank 5 at 0, TIMP, to bank 0
        //    E  the same LFMM with the font in bank 0 (30000h)       (the control)
        //  +wb=1|2: WBML V9968's band splits (knightmare-v2's request, 2026-11-24).  G7, R#0 = 1Eh
        //  (IE1), R#20 = 1Fh, R#21 = 0, R#25 = 02h (MSK), R#9 = 80h, interrupts through Port#4.
        //  VRAM byte = {page, y group, x mod 64}; "shift" printed per run is (x6 - output dot)
        //  mod 64, so a change of page / R#23 / R#26 / R#27 shows as a new run.  Two SP3
        //  attribute tables (A at FA00h: single dots at X 64/84/104/124 on planes 0/16/32/48;
        //  B at FC00h: X 160/180/200/220), all on lines 20-35.
        //   wb=1: line 22, band (R#2 3Fh, R#23 0, R#26 0, R#27 0, table A) -> game (1Fh, 30h, 05h, 03h, table B)
        //   wb=2: line 214, game -> lower band (3Fh, A0h, 0, 0); R#9 LN = 0 is written at line 205
        //   +wbent ns from the FH pulse to the first I/O; +wbgap ns between I/Os (internal V9968:
        //   8660); +wbhr=1: cartridge -- HR wait (0 then 1) before the eight scroll I/Os, which
        //   then start +wbhrlag ns after HR rises.
        //  +wb=3|4: WBML V9968's band splits through the BG bank (knightmare-v2's second request).
        //  Same registers as +wb=1|2.  VRAM byte = {bank, page, y group, x mod 32} in banks 0 and 1.
        //  SP3 tables: A (FA00h, R#5 F4h): plane 0 at X 64, plane 1 hidden, plane 2 at X 100;
        //  B (FC00h, R#5 F8h): plane 0 at X 160, plane 1 at X 200, plane 2 hidden with X 220 --
        //  so a line chosen by A's Y but drawn with B's X shows dots at 160 and 220.
        //   wb=3 (A): FH 19: IN P4, P4=2, R#29=01, R#2, R#23, R#26, R#27 (game), R#19=22;
        //             FH 22: R#5=F8h, P4=2, R#19=23, first byte 00h; FH 23: 9Dh, P4=2, R#19=87
        //   wb=4 (B): FH 214: IN P4, P4=2, R#19=215, first byte 01h; FH 215: 9Dh, P4=2, R#19=223
        if (wb == 3 || wb == 4) begin
            iogap = 0;
            io(1, 3'd4, 8'h00, q);
            wreg(0, 8'h1E); wreg(1, 8'h40); wreg(8, 8'h08); wreg(9, 8'h80); wreg(7, 8'h00);
            wreg(20, 8'h1F); wreg(21, 8'h00); wreg(25, 8'h02); wreg(15, 8'h02);
            wreg(11, 8'h01); wreg(6, 8'h1E); wreg(29, 8'h00); wreg(30, 8'h00);
            for (int bk = 0; bk < 2; bk++) begin
                wreg(28, 8'(bk));
                for (int pg = 0; pg < 2; pg++)
                    for (int g = 0; g < 3; g++) begin
                        automatic int y0 = g == 0 ? 4 : g == 1 ? 17 : 65;
                        automatic int ny = g == 0 ? 8 : 11;
                        automatic logic [16:0] a = {pg[0], 8'(y0), 8'h00};
                        set_addr(a, 1);
                        for (int i = 0; i < ny * 256; i++) io(1, 3'd0, {bk[0], pg[0], g == 2, 5'(i)}, q);
                    end
            end
            wreg(28, 8'd0);
            for (int r = 0; r < 16; r++) begin
                set_addr(17'h0F000 + 17'(128 * r), 1);
                io(1, 3'd0, 8'h20, q); for (int i = 1; i < 8; i++) io(1, 3'd0, 8'h00, q);
            end
            for (int tb = 0; tb < 2; tb++) begin
                set_addr(tb ? 17'h0FC00 : 17'h0FA00, 1);
                for (int p = 0; p < 16; p++) begin
                    automatic int on = tb ? (p == 0 || p == 1) : (p == 0 || p == 2);
                    automatic int y = on ? 19 : 400;
                    automatic int x = tb ? (p == 0 ? 160 : p == 1 ? 200 : 220) : (p == 0 ? 64 : p == 2 ? 100 : 130);
                    io(1, 3'd0, 8'(y), q); io(1, 3'd0, 8'(y >> 8), q); io(1, 3'd0, 8'd16, q); io(1, 3'd0, 8'h00, q);
                    io(1, 3'd0, 8'(x), q); io(1, 3'd0, 8'(x >> 8), q); io(1, 3'd0, 8'd16, q); io(1, 3'd0, 8'h00, q);
                end
            end
            if (wb == 3) begin wreg(2, 8'h3F); wreg(23, 8'h00); wreg(26, 8'h00); wreg(27, 8'h00); wreg(5, 8'hF4); wreg(19, 8'd19); end
            else         begin wreg(2, 8'h1F); wreg(23, 8'h30); wreg(26, 8'h05); wreg(27, 8'h03); wreg(5, 8'hF8); wreg(19, 8'd214); end
            wait (vdp9968.w_screen_pos_y == 10'd240); wait (vdp9968.w_screen_pos_y == 10'd2);
            io(0, 3'd4, 8'h00, q); io(1, 3'd4, 8'h02, q);
            fork
                begin
                    if (wb == 3) for (int l = 19; l <= 25; l++) wbline2(l);
                    else         for (int l = 214; l <= 218; l++) wbline2(l);
                end
                begin
                    if (wb == 3) begin
                        wbseq("FH19", '{12'h400, 12'hC02, 12'h901, 12'h99D, 12'h91F, 12'h982, 12'h930, 12'h997,
                                        12'h905, 12'h99A, 12'h903, 12'h99B, 12'h916, 12'h993});
                        wbseq("FH22", '{12'h9F8, 12'h985, 12'hC02, 12'h917, 12'h993, 12'h900});
                        wbseq("FH23", '{12'h99D, 12'hC02, 12'h957, 12'h993});
                    end else begin
                        wait (vdp9968.w_screen_pos_y == 10'd205); wreg(9, 8'h00);
                        wbseq("FH214", '{12'h400, 12'hC02, 12'h9D7, 12'h993, 12'h901});
                        wbseq("FH215", '{12'h99D, 12'hC02, 12'h9DF, 12'h993});
                    end
                end
            join
            $finish;
        end
        if (wb > 0) begin
            automatic realtime t0; automatic int k = 0;
            automatic logic [7:0] g2 = 8'h1F, g23 = 8'h30, g26 = 8'h05, g27 = 8'h03;
            iogap = 0;
            io(1, 3'd4, 8'h00, q);
            wreg(0, 8'h1E); wreg(1, 8'h40); wreg(8, 8'h08); wreg(9, 8'h80); wreg(7, 8'h00);
            wreg(20, 8'h1F); wreg(21, 8'h00); wreg(25, 8'h02); wreg(15, 8'h02);
            wreg(11, 8'h01); wreg(6, 8'h1E);
            //  bitmap: lines 5-11, 20-26 (y group 0) and 68-74, 117-123 (y group 1) of both pages
            for (int pg = 0; pg < 2; pg++)
                for (int g = 0; g < 4; g++) begin
                    automatic int y0 = g == 0 ? 5 : g == 1 ? 20 : g == 2 ? 68 : 117;
                    automatic logic [16:0] a = {pg[0], 8'(y0), 8'h00};
                    set_addr(a, 1);
                    for (int i = 0; i < 7 * 256; i++) io(1, 3'd0, {pg[0], g >= 2, 6'(i)}, q);
                end
            //  sprite patterns (F000h + 128 r: dot 0 = colour 2) and the two tables
            for (int r = 0; r < 16; r++) begin
                set_addr(17'h0F000 + 17'(128 * r), 1);
                io(1, 3'd0, 8'h20, q); for (int i = 1; i < 8; i++) io(1, 3'd0, 8'h00, q);
            end
            for (int tb = 0; tb < 2; tb++) begin
                set_addr(tb ? 17'h0FC00 : 17'h0FA00, 1);
                for (int p = 0; p < 64; p++) begin
                    automatic int on = (p % 16) == 0;
                    automatic int y = on ? 19 : 400;
                    automatic int x = (tb ? 160 : 64) + (p / 16) * 20;
                    io(1, 3'd0, 8'(y), q); io(1, 3'd0, 8'(y >> 8), q); io(1, 3'd0, 8'd16, q); io(1, 3'd0, 8'h00, q);
                    io(1, 3'd0, 8'(x), q); io(1, 3'd0, 8'(x >> 8), q); io(1, 3'd0, 8'd16, q); io(1, 3'd0, 8'h00, q);
                end
            end
            if (wb == 1) begin wreg(2, 8'h3F); wreg(23, 8'h00); wreg(26, 8'h00); wreg(27, 8'h00); wreg(5, 8'hF4); wreg(19, 8'd22); end
            else         begin wreg(2, g2);    wreg(23, g23);   wreg(26, g26);   wreg(27, g27);   wreg(5, 8'hF8); wreg(19, 8'd214); end
            //  (screen_pos_y never reaches 300 at 60 Hz: the first version of this waited for ever)
            wait (vdp9968.w_screen_pos_y == 10'd240); wait (vdp9968.w_screen_pos_y == 10'd2);   // a whole frame from line 2
            io(0, 3'd4, 8'h00, q); io(1, 3'd4, 8'h02, q);
            fork
                begin
                    if (wb == 1) for (int l = 21; l <= 26; l++) wbline(l);
                    else         for (int l = 213; l <= 218; l++) wbline(l);
                end
                begin
                    if (wb == 2) begin wait (vdp9968.w_screen_pos_y == 10'd205); wreg(9, 8'h00); end
                    @(posedge vdp9968.w_intr_line);
                    t0 = $realtime + wbent * 1000.0;
                    $display("WB FH pulse at line %0d dot %0d", vdp9968.w_screen_pos_y, $signed(vdp9968.w_screen_pos_x[13:4]));
                    io_at(t0 + (k++) * wbgap * 1000.0, 0, 3'd4, 8'h00, q);
                    $display("WB Port#4 read %02h", q);
                    io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd4, 8'h02, q);
                    if (wb == 1) begin
                        io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd1, 8'hF8, q); io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd1, 8'h85, q);
                        $display("WB R#5 written at line %0d dot %0d", vdp9968.w_screen_pos_y, $signed(vdp9968.w_screen_pos_x[13:4]));
                        io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd1, 8'd87, q); io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd1, 8'h93, q);
                    end
                    if (wbhr != 0 || wb == 2) begin
                        wait (!vdp9968.w_status_hsync); wait (vdp9968.w_status_hsync);
                        t0 = $realtime + wbhrlag * 1000.0; k = 0;
                    end
                    for (int i = 0; i < 4; i++) begin
                        automatic int rn = i == 0 ? 2 : i == 1 ? 23 : i == 2 ? 26 : 27;
                        automatic logic [7:0] v = wb == 1 ? (i == 0 ? g2 : i == 1 ? g23 : i == 2 ? g26 : g27)
                                                          : (i == 0 ? 8'h3F : i == 1 ? 8'hA0 : 8'h00);
                        io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd1, v, q); io_at(t0 + (k++) * wbgap * 1000.0, 1, 3'd1, 8'(8'h80 | rn), q);
                        $display("WB R#%0d = %02h written at line %0d dot %0d", rn, v, vdp9968.w_screen_pos_y, $signed(vdp9968.w_screen_pos_x[13:4]));
                    end
                end
            join
            $finish;
        end
        //  +tput=2 (ninjakid2_v9968's mode: G7, 192 lines, R#20 = 1Fh, R#25 = 01h) and +tput=3
        //  (shaolin-v9968's: G4, R#20 = 1Eh | +hsr, 212 lines): 16 x 16 commands between banks,
        //  with the results read back through the CPU port.
        if (tput == 2 || tput == 3) begin
            automatic realtime d;
            io(1, 3'd4, 8'h00, q);
            wreg(0, tput == 2 ? 8'h0E : 8'h06); wreg(1, 8'h40); wreg(8, 8'h08); wreg(9, tput == 2 ? 8'h00 : 8'h80);
            wreg(2, 8'h1F); wreg(5, 8'hEF); wreg(11, 8'h00); wreg(6, 8'h0F); wreg(25, 8'h01);
            wreg(20, 8'(8'h1E | (hsr != 0))); wreg(21, 8'h00); wreg(12, 8'h00); wreg(15, 8'h02);
            repeat (2000000) @(posedge clk_vdp);
            if (tput == 3) begin
                //  HMMM 16 x 16 dots (8 bytes x 16 lines), bank 1 (0,0) -> bank 0 (0,512) = 10000h
                cmdt($sformatf("G4 HMMM 16x16 b1->b0 (hsr=%0d v9938=%0d)", hsr, v9938), tpn, 8'h01, 0, 0, 0, 512, 16, 16, 8'h00, 8'h00, 8'hD0);
                cmdt($sformatf("G4 HMMM 16x16 b0->b0 (hsr=%0d v9938=%0d)", hsr, v9938), tpn, 8'h00, 0, 0, 0, 512, 16, 16, 8'h00, 8'h00, 8'hD0);
                $display("TPUT port: reads %0d not answered %0d, link dropped %0d", nrd, noans, mon_drop);
                $finish;
            end
            //  timings
            cmdt("G7 HMMV 16x16 -> b2",            tpn, 8'h20, 0, 0, 0, 0, 16, 16, 8'h30, 8'h00, 8'hC0);
            cmdt("G7 HMMM 16x16 b3->b2",           tpn, 8'h23, 0, 0, 0, 0, 16, 16, 8'h00, 8'h00, 8'hD0);
            cmdt("G7 LMMM OR 16x16 b3->b2",        tpn, 8'h23, 0, 0, 0, 0, 16, 16, 8'h00, 8'h00, 8'h92);
            cmdt("G7 LMMM OR 16x16 b2->b2",        tpn, 8'h22, 64, 0, 0, 0, 16, 16, 8'h00, 8'h00, 8'h92);
            cmdt("G7 HMMM FG4 16x16 b3->b7",       tpn, 8'h73, 0, 256, 0, 0, 16, 16, 8'h00, 8'h80, 8'hD0);
            cmdt("G7 LMMM FG4 OR 16x16 b3->b7",    tpn, 8'h73, 0, 256, 0, 0, 16, 16, 8'h00, 8'h80, 8'h92);
            cmdt("G7 LFMM 1ch 8x8 TIMP font b5->b2", tpn, 8'h25, 0, 0, 32, 0, 1, 8, 8'hE3, 8'h00, 8'h18);
            //  LMMM OR: destination from the destination bank, source from the source bank
            cmd1(8'h30, 0, 0, 0, 0, 16, 16, 8'h05, 8'h00, 8'hC0, d);       // bank 3 tile = 05h
            cmd1(8'h20, 0, 0, 0, 0, 16, 16, 8'h30, 8'h00, 8'hC0, d);       // bank 2 tile = 30h
            cmd1(8'h23, 0, 0, 0, 0, 16, 16, 8'h00, 8'h00, 8'h92, d);       // OR, source bank 3
            rdbank("LMMM OR b3->b2: want 35", 2, 17'h00000, 4);
            rdbank("its source: want 05", 3, 17'h00000, 4);
            cmd1(8'h20, 0, 0, 0, 0, 16, 16, 8'h30, 8'h00, 8'hC0, d);
            cmd1(8'h22, 64, 0, 0, 0, 16, 16, 8'h00, 8'h00, 8'h92, d);      // control: source in bank 2 (zeros at x=64)
            rdbank("control, source bank 2: want 30", 2, 17'h00000, 4);
            //  LFMM TIMP: font byte 0 of bank 5 = A5h (1010 0101)
            wreg(28, 8'd5); set_addr(17'h00000, 1);
            for (int k = 0; k < 8; k++) io(1, 3'd0, 8'(8'hA5 ^ k), q);
            cmd1(8'h20, 32, 0, 32, 0, 8, 8, 8'h30, 8'h00, 8'hC0, d);       // destination cell = 30h
            wreg(12, 8'h00);
            cmd1(8'h25, 0, 0, 32, 0, 1, 8, 8'hE3, 8'h00, 8'h18, d);
            rdbank("LFMM TIMP R#12=00: want e3 30 e3 30 30 e3 30 e3", 2, 17'h00020, 8);
            cmd1(8'h20, 32, 0, 32, 0, 8, 8, 8'h30, 8'h00, 8'hC0, d);
            wreg(12, 8'h11);
            cmd1(8'h25, 0, 0, 32, 0, 1, 8, 8'hE3, 8'h00, 8'h18, d);
            rdbank("control, R#12=11h", 2, 17'h00020, 8);
            wreg(12, 8'h00);
            //  FG4: 16 source bytes at 08000h of bank 3; FG4 HMMM NX = 16 dots = 8 bytes to bank 7
            wreg(28, 8'd3); set_addr(17'h08000, 1);
            for (int k = 0; k < 16; k++) io(1, 3'd0, 8'(8'h11 * (k + 1)), q);
            cmd1(8'h73, 0, 256, 0, 0, 16, 1, 8'h00, 8'h80, 8'hD0, d);      // FG4: (0,256) of a 4-bit page = 08000h
            rdbank("HMMM FG4 b3->b7: want 11..88 then 00 x8", 7, 17'h00000, 16);
            cmd1(8'h63, 0, 128, 0, 0, 16, 1, 8'h00, 8'h00, 8'hD0, d);      // control, no FG4: G7 (0,128) = 08000h, 16 bytes
            rdbank("control, no FG4 b3->b6: want 11..ff, 00", 6, 17'h00000, 16);
            //  port 98h write acceptance, bank 0 against bank 9 (clk_vdp from valid to bus_ready)
            for (int b = 0; b < 2; b++) begin
                acc_max[0] = 0;
                wreg(28, b ? 8'd9 : 8'd0); set_addr(17'h04000, 1);
                for (int k = 0; k < 2048; k++) io(1, 3'd0, 8'(k), q);
                $display("TPUT 98h writes to bank %0d: 2048 writes, worst accept wait %0d clk_vdp", b ? 9 : 0, acc_max[0]);
            end
            $display("TPUT port: reads %0d not answered %0d, link dropped %0d", nrd, noans, mon_drop);
            $finish;
        end
        if (tput > 0) begin
            automatic realtime t0, d, mn, mx, sm;
            automatic string nm [5] = '{"A HMMM 256x8 b0->b0", "B HMMM 256x256 b3->b0", "C HMMM 256x256 b0->b0", "D LFMM 8ch font b5", "E LFMM 8ch font b0"};
            io(1, 3'd4, 8'h00, q);                         // LockExtReg = 0
            wreg(0, 8'h0E); wreg(1, 8'h40); wreg(8, 8'h08); wreg(9, 8'h80);
            wreg(2, 8'h1F); wreg(5, 8'hEF); wreg(11, 8'h00); wreg(6, 8'h0F);
            wreg(20, 8'h1F); wreg(21, 8'h00);
            //  font: 64 bytes at 00000h of bank 5 and at 30000h of bank 0
            wreg(28, 8'd5); set_addr(17'h00000, 1);
            for (int k = 0; k < 64; k++) io(1, 3'd0, 8'(8'hA5 ^ k), q);
            wreg(28, 8'd0); wreg(14, 8'h0C); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h40, q);
            for (int k = 0; k < 64; k++) io(1, 3'd0, 8'(8'hA5 ^ k), q);
            wreg(12, 8'h00); wreg(15, 8'h02);
            repeat (2000000) @(posedge clk_vdp);            // into the first displayed frames
            for (int c = 0; c < 5; c++) begin
                automatic int rep = (c == 1 || c == 2) ? 2 : tpn;
                mn = 1e18; mx = 0; sm = 0;
                for (int r = 0; r < rep; r++) begin
                    case (c)
                      0: begin wreg(30, 8'h00); wreg(32, 0); wreg(33, 0); wreg(34, 0); wreg(35, 1);
                               wreg(36, 0); wreg(37, 0); wreg(38, 8'(r * 8)); wreg(39, 0);
                               wreg(40, 0); wreg(41, 1); wreg(42, 8); wreg(43, 0); wreg(45, 0); end
                      1, 2: begin wreg(30, c == 1 ? 8'h03 : 8'h00); wreg(32, 0); wreg(33, 0); wreg(34, 0); wreg(35, c == 1 ? 0 : 1);
                               wreg(36, 0); wreg(37, 0); wreg(38, 0); wreg(39, 0);
                               wreg(40, 0); wreg(41, 1); wreg(42, 0); wreg(43, 1); wreg(45, 0); end
                      default: begin wreg(30, c == 3 ? 8'h05 : 8'h00); wreg(32, 0); wreg(33, 0); wreg(34, c == 3 ? 0 : 3); wreg(35, 0);
                               wreg(36, 8'd16); wreg(37, 0); wreg(38, 8'(r * 8)); wreg(39, 0);
                               wreg(40, 8); wreg(41, 0); wreg(42, 8); wreg(43, 0); wreg(44, 8'hE3); wreg(45, 0); end
                    endcase
                    wreg(46, c == 0 || c == 1 || c == 2 ? 8'hD0 : 8'h18);
                    t0 = $realtime;
                    begin
                        automatic int w = 0;
                        while (vdp9968.u_command.ff_command_execute && w < 40000000) begin @(posedge clk_vdp); w++; end
                        if (w >= 40000000) begin $display("TPUT %s: did not finish", nm[c]); $finish; end
                    end
                    d = $realtime - t0; sm += d; if (d < mn) mn = d; if (d > mx) mx = d;
                    repeat (3571 + r * 977) @(posedge clk_vdp);     // move the next start within the line / frame
                end
                $display("TPUT %s: n %0d  min %0.1f us  mean %0.1f us  max %0.1f us", nm[c], rep, mn / 1e6, sm / rep / 1e6, mx / 1e6);
            end
            $display("TPUT port: reads %0d not answered %0d, link dropped %0d", nrd, noans, mon_drop);
            $finish;
        end
        wreg(6, 8'h0F); wreg(8, 8'h08); wreg(9, 8'h80);
        $display("TB t=%0t registers written", $time);
        //  write nbytes through port 98h from 0, then read them back
        for (int i = 0; i < nbytes; i++) pat[i] = 8'($urandom);
        set_addr(17'h00000, 1);
        for (int i = 0; i < nbytes; i++) io(1, 3'd0, pat[i], q);
        set_addr(17'h00000, 0);
        for (int i = 0; i < nbytes; i++) begin
            io(0, 3'd0, 8'h00, q); cpu_n++;
            if (q !== pat[i]) begin
                cpu_bad++;
                if (cpu_bad <= 5) $display("TB ERR cpu read-back %05h = %02h, wrote %02h", i, q, pat[i]);
            end
        end
        //  let the screen fetch read it for a while; +cmd=1: keep the command engine busy
        //  (HMMV over the whole 256x212 page, re-issued every 2 ms) -- its VRAM writes take
        //  every slot the screen leaves
        mon_on = 1;
        //  +lnsw=N: display on in 212-line mode; in two consecutive frames R#9 = 00h (LN=0) is
        //  written when the V9968 is on screen line N (N=0: never, the control), then 80h again in
        //  the vertical blank.  Logged per line: screen_pos_y, so a jump is visible; and whether
        //  the active area went on past 211 (the trick's purpose).
        if (lnsw >= 0) begin
            //  one monitor over 4 frames: per line (end of each 2nd 31 kHz line) screen_pos_y and
            //  ff_v_active; a jump = any step other than +1 inside the visible part (0..250)
            int fr = 0, jumps = 0, act_last = -1, act_lines = 0; logic [9:0] prev = 10'h3FF;
            bit done = 0;
            wreg(9, 8'h80); wreg(1, 8'h40);
            wait (`SSG.w_screen_pos_y == 10'h3FF);
            fork
                begin
                    while (!done) begin
                        @(posedge clk_vdp);
                        if (`SSG.w_h_count_end && `SSG.ff_v_count[0]) begin
                            logic [9:0] y; y = `SSG.w_screen_pos_y;
                            if (y == 10'h3FF && prev != 10'h3FF) begin
                                $display("LNSW frame %0d (lnsw=%0d): jumps %0d, active lines %0d, last active line %0d", fr, lnsw, jumps, act_lines, act_last);
                                fr++; jumps = 0; act_last = -1; act_lines = 0;
                                if (fr == 4) done = 1;
                            end else if (prev < 10'd250 && y < 10'd250 && y != prev + 10'd1) begin
                                jumps++; $display("LNSW frame %0d: screen line %0d -> %0d", fr, prev, y);
                            end
                            if (`SSG.ff_v_active) begin act_lines++; act_last = int'(y); end
                            prev = y;
                        end
                    end
                end
                begin
                    for (int f = 1; f < 4; f++) begin
                        wait (`SSG.w_screen_pos_y == 10'd1);
                        if (lnsw > 0 && f >= 2) begin
                            wait (`SSG.w_screen_pos_y == 10'(lnsw));
                            wreg(9, 8'h00);
                            $display("LNSW frame %0d: R#9=00 written at line %0d, now line %0d", fr, lnsw, `SSG.w_screen_pos_y);
                            wait (`SSG.w_screen_pos_y == 10'd230);   // LN=0 tops out at 234
                            wreg(9, 8'h80);
                        end
                        wait (`SSG.w_screen_pos_y == 10'h3FF);
                    end
                end
            join
        end
        //  +aso=N: ASO 224's game frame (oracle trace, openMSX V9968/V9958 both run it): four
        //  line IRQs per frame driven like the game -- FH(219): R#19=68h, R#23=18h, IE1 on;
        //  FH(104+R#23): R#19=D2h, LN=1; FH(210+R#23): R#23=0, R#0 06h/16h, R#19=C6h, wait FH(198);
        //  then R#19=DBh, LN=0 (the overscan trick).  FH is polled on S#1 like the game (timeout
        //  one frame = "stuck").  A monitor logs every frame-interrupt (F) rise with its screen
        //  line: on the V9958 a frame whose LN goes 1 -> 0 between 192 and 212 has no F at all.
        //  +rpl=<file>: replay ASO 224's display-off window from the oracle trace, paced to its
        //  times.  Lines "t_ns W|R port(0-3) val 0", plus "0 W 9 reg val" for the register state
        //  at the start.  Reads are NOT forced: status bytes are compared with the oracle's
        //  (mismatches printed); a VDP bus that never answers ends the run (io task, "hung").
        //  After the last event: wait for int_n as +ie1 does (the game waits there for the
        //  line interrupt).
        if (rplf != "") begin
            int fd, n = 0, mis = 0, misce = 0, pt, a, b; longint tt, base; string d; logic [7:0] q;
            fd = $fopen(rplf, "r");
            if (fd == 0) begin $display("RPL cannot open %s", rplf); $finish; end
            base = $time;
            while ($fscanf(fd, "%d %s %d %h %h", tt, d, pt, a, b) == 5) begin
                if (pt == 9) begin wreg(a, 8'(b)); continue; end
                while (($time - base) < tt * 10 * rplscale) @(posedge clk_vdp);
                if (d == "W") io(1, 3'(pt), 8'(a), q);
                else begin
                    int ptr; ptr = vdp9968.u_cpu_interface.ff_status_register_pointer;
                    io(0, 3'(pt), 8'h00, q);
                    if (pt == 1 && q !== 8'(a)) begin
                        mis++;
                        if (ptr == 2 && q[0] != a[0]) misce++;
                        if (mis <= 40) $display("RPL t=%0.3f ms S#%0d core %02h oracle %02h", real'(tt) / 1e6, ptr, q, 8'(a));
                    end
                end
                n++;
                if (n % 5000 == 0) $display("RPL %0d events, t=%0.1f ms, CE=%0d", n, real'(tt) / 1e6, vdp9968.u_command.ff_command_execute);
            end
            $display("RPL done: %0d events, %0d status mismatches (%0d on S#2 CE)", n, mis, misce);
            begin longint t0; t0 = $time;
                while (v_int_n && ($time - t0) < 64'd25_000_000_000) @(posedge clk_vdp);
                $display("RPL RESULT: line interrupt %s (screen %0d, FH=%0d, CE=%0d)", v_int_n ? "NEVER came (stuck)" : "came",
                         $signed(`SSG.w_screen_pos_y), vdp9968.u_cpu_interface.ff_line_interrupt, vdp9968.u_command.ff_command_execute);
                $display("RPL int sources: F %0d&IE0 %0d | FH %0d&IE1 %0d | CE-end %0d&IE2 %0d | extregs locked %0d | t=%0.3f ms after the last event",
                         vdp9968.u_cpu_interface.ff_frame_interrupt, vdp9968.u_cpu_interface.ff_frame_interrupt_enable,
                         vdp9968.u_cpu_interface.ff_line_interrupt, vdp9968.u_cpu_interface.ff_line_interrupt_enable,
                         vdp9968.u_cpu_interface.ff_command_end_interrupt, vdp9968.u_cpu_interface.ff_command_end_interrupt_enable,
                         vdp9968.u_cpu_interface.ff_lock_extregs, real'($time - t0) / 1e9);
            end
        end
        //  +ie1=N: ASO 224's first in-game frame (oracle tr_aso.io, 555 ms after R#1=02): the game
        //  sets R#9=00, R#19=68h, R#0=16h with the display OFF (R#1=02, IE0 off) and does NOT poll:
        //  it waits for the line interrupt as a CPU interrupt.  Here int_n is watched (1.5-frame
        //  timeout = "stuck"); the handler then does what the game's does (R#15=1, read S#1,
        //  R#15=0) and re-arms the same line.  +disp=1 is the control with the display on.
        if (ie1 > 0) begin
            logic [7:0] st; int got = 0, stuck = 0, fh0 = 0;
            wreg(3, 8'hDA); wreg(4, 8'h00); wreg(6, 8'h0F); wreg(7, 8'h01); wreg(10, 8'h01); wreg(11, 8'h00);
            wreg(2, 8'h3F); wreg(5, 8'hBF); wreg(8, 8'h28); wreg(23, 8'h00); wreg(25, 8'h02); wreg(26, 8'h00); wreg(27, 8'h00);
            wreg(1, disp ? 8'h42 : 8'h02);
            wreg(9, 8'(ie1r9)); wreg(19, 8'(ie1line)); wreg(0, ie1off ? 8'h06 : 8'h16);   // +ie1off: negative control, IE1 off
            for (int fr = 0; fr < ie1; fr++) begin
                longint t0; t0 = $time;
                while (v_int_n && ($time - t0) < 64'd25_000_000_000) @(posedge clk_vdp);
                if (v_int_n) begin stuck++; $display("IE1 frame %0d: int_n never fell (stuck) FH=%0d screen %0d", fr,
                                                     vdp9968.u_cpu_interface.ff_line_interrupt, $signed(`SSG.w_screen_pos_y)); end
                else begin
                    got++;
                    $display("IE1 frame %0d: int_n low at screen line %0d t=%0t", fr, $signed(`SSG.w_screen_pos_y), $time);
                    repeat (ie1dly) @(posedge clk_vdp);   // IM1 entry -> S#1 read latency (ASO: ~48 us R800, ~87 us openMSX)
                    wreg(15, 8'h01); io(0, 3'd1, 8'h00, st); wreg(15, 8'h00);
                    if (!st[0]) begin fh0++; $display("IE1 frame %0d: handler read S#1=%02h (FH=0)", fr, st); end
                    if (!v_int_n) $display("IE1 frame %0d: int_n still low after the S#1 read", fr);
                    wreg(19, 8'(ie1line)); wreg(0, 8'h16);
                end
            end
            $display("IE1 RESULT: %0d of %0d line interrupts reached int_n, %0d stuck, %0d read FH=0 (line %02h, R#9 %02h, delay %0d clk, display %s)",
                     got, ie1, stuck, fh0, ie1line, ie1r9, ie1dly, disp ? "on" : "off");
        end
        //  +fhoff=N: Knightmare 224 v2's interrupt handler reads S#1 first and treats FH = 1 as a
        //  line interrupt.  In its 192-line mode IE1 is off (R#0 = 06h) and only the frame
        //  interrupt runs (R#1 = 62h); R#19 still holds a line.  The handler must read FH = 0 at
        //  every VBLANK: the line sets FH also with IE1 off, but then the frame interrupt clears
        //  it.  Counted: frames whose S#1 read shows FH = 1.
        if (fhoff > 0) begin
            logic [7:0] st; int got = 0, stuck = 0, fh1 = 0;
            wreg(3, 8'hDA); wreg(4, 8'h00); wreg(6, 8'h0F); wreg(7, 8'h01); wreg(10, 8'h01); wreg(11, 8'h00);
            wreg(2, 8'h3F); wreg(5, 8'hBF); wreg(8, 8'h28); wreg(23, 8'h00); wreg(25, 8'h02); wreg(26, 8'h00); wreg(27, 8'h00);
            wreg(9, 8'h00); wreg(19, 8'h68); wreg(0, 8'h06); wreg(1, 8'h62);
            for (int fr = 0; fr < fhoff; fr++) begin
                longint t0; t0 = $time;
                while (v_int_n && ($time - t0) < 64'd25_000_000_000) @(posedge clk_vdp);
                if (v_int_n) begin stuck++; $display("FHOFF frame %0d: int_n never fell", fr); end
                else begin
                    got++;
                    repeat (400) @(posedge clk_vdp);
                    wreg(15, 8'h01); io(0, 3'd1, 8'h00, st);        // the handler's first read: S#1
                    if (st[0]) begin fh1++; $display("FHOFF frame %0d: S#1=%02h (FH=1 with IE1 off)", fr, st); end
                    wreg(15, 8'h00); io(0, 3'd1, 8'h00, st);        // S#0: clears F, int_n rises
                end
            end
            $display("FHOFF RESULT: %0d of %0d frame interrupts, %0d stuck, %0d read FH=1 with IE1 off (R#19 68h)",
                     got, fhoff, stuck, fh1);
        end
        //  +fhpoll=N: a screen split without interrupts, the data book's sample (10.7): IE1 off,
        //  S#1 polled until FH = 1.  Counted: frames whose FH came, at the line of R#19 (68h) or
        //  the next (the poll takes time), and waits of 1.5 frames without it.
        if (fhpoll > 0) begin
            logic [7:0] st; int got = 0, stuck = 0, late = 0;
            wreg(2, 8'h3F); wreg(8, 8'h28); wreg(23, 8'h00); wreg(25, 8'h02); wreg(9, 8'h00);
            wreg(19, 8'h68); wreg(0, 8'h06); wreg(1, 8'h42); wreg(15, 8'h01);
            io(0, 3'd1, 8'h00, st);
            for (int fr = 0; fr < fhpoll; fr++) begin
                longint t0; t0 = $time; st = 8'h00;
                while (!st[0] && ($time - t0) < 64'd25_000_000_000) begin io(0, 3'd1, 8'h00, st); repeat (300) @(posedge clk_vdp); end
                if (!st[0]) begin stuck++; $display("FHPOLL frame %0d: FH never came", fr); end
                else begin
                    got++;
                    if ($signed(`SSG.w_screen_pos_y) < 104 || $signed(`SSG.w_screen_pos_y) > 105) begin
                        late++; $display("FHPOLL frame %0d: FH read at screen line %0d", fr, $signed(`SSG.w_screen_pos_y)); end
                end
            end
            $display("FHPOLL RESULT: FH came in %0d of %0d frames, %0d stuck, %0d at another line (IE1 off, R#19 68h)", got, fhpoll, stuck, late);
        end
        if (aso > 0) begin
            logic [7:0] st; int stuck = 0, fmid = 0;
            wreg(0, 8'h06); wreg(1, 8'h62); wreg(9, 8'h80); wreg(23, 8'h00); wreg(8, 8'h28);
            wreg(19, 8'hDB); wreg(0, 8'h16);
            for (int fr = 0; fr < aso; fr++) begin
                int stage_ok [4];
                for (int k = 0; k < 4; k++) begin
                    int w = 0;
                    wreg(15, 8'h01);
                    begin longint t0; t0 = $time;   // timeout: 1.5 frames of real time
                    do begin io(0, 3'd1, 8'h00, st); w++; repeat (pollpad) @(posedge clk_vdp); end while (!st[0] && ($time - t0) < 64'd25_000_000_000); end
                    wreg(15, 8'h00);
                    if (!st[0]) begin stuck++; $display("ASO frame %0d stage %0d: FH never came (stuck)", fr, k); end
                    else $display("ASO frame %0d stage %0d: FH at screen line %0d (v_count %0d) t=%0t", fr, k, $signed(`SSG.w_screen_pos_y), `SSG.ff_v_count, $time);
                    $display("ASO   handler %0d starts t=%0t", k, $time);
                    case (k)
                    0: begin wreg(19, 8'h68); wreg(23, 8'h18); wreg(0, 8'h16); end
                    1: begin wreg(19, 8'hD2); wreg(9, 8'h80); end
                    2: begin wreg(23, 8'h00); wreg(0, 8'h06); wreg(0, 8'h16); wreg(19, 8'hC6); end
                    3: begin wreg(19, 8'hDB); wreg(9, 8'h00); end
                    endcase
                end
            end
            $display("ASO RESULT: %0d stuck waits, %0d frame interrupts (F) raised (see ASO F lines), %0d stale S#1 reads (pollpad %0d)", stuck, aso_f, stale_fh, pollpad);
        end
        //  +lr_sx=..: SUPER CAT's LRMM (SCREEN5, window x 0..255 y 1024..1791, 256x212 to page 0)
        //  with a given start and vectors.  The window is filled with 33h by HMMV first and the
        //  outside colour is 0Fh, so each destination byte tells inside (33h) / outside (FFh).
        if (lr_sx >= 0) begin
            logic [7:0] st; int n33 = 0, nff = 0, noth = 0;
            io(1, 3'd4, 8'h00, q);
            wreg(0, 8'h06); wreg(1, 8'h00); wreg(9, 8'h80); wreg(20, 8'h1F); wreg(21, 8'h3A); wreg(25, 8'h03);
            //  HMMV y 1024..1791 (768 lines) with 33h, in 3 strips of 256
            for (int k = 0; k < 3; k++) begin
                wreg(36, 8'h00); wreg(37, 8'h00); wreg(38, 8'h00); wreg(39, 8'(4 + k));
                wreg(40, 8'h00); wreg(41, 8'h01); wreg(42, 8'h00); wreg(43, 8'h01);
                wreg(44, 8'h33); wreg(45, 8'h00); wreg(46, 8'hC0); wreg(15, 8'h02);
                do io(0, 3'd1, 8'h00, st); while (st[0]);
            end
            wreg(51, 8'h00); wreg(52, 8'h00); wreg(53, 8'h00); wreg(54, 8'h04); wreg(55, 8'hFF); wreg(56, 8'h00); wreg(57, 8'hFF); wreg(58, 8'h06);
            wreg(47, 8'(lr_vx)); wreg(48, 8'(lr_vx >> 8)); wreg(49, 8'(lr_vy)); wreg(50, 8'(lr_vy >> 8));
            wreg(32, 8'(lr_sx)); wreg(33, 8'(lr_sx >> 8)); wreg(34, 8'(lr_sy)); wreg(35, 8'(lr_sy >> 8));
            wreg(36, 8'h00); wreg(37, 8'h00); wreg(38, 8'h00); wreg(39, 8'h00);
            wreg(40, 8'h00); wreg(41, 8'h01); wreg(42, 8'd212); wreg(43, 8'h00);
            wreg(44, 8'hFF); wreg(45, 8'h00); wreg(46, 8'h30); wreg(15, 8'h02);
            do io(0, 3'd1, 8'h00, st); while (st[0]);
            wreg(15, 8'h00);
            repeat (20000) @(posedge clk_vdp);
            for (int a = 0; a < 212 * 128; a++) begin
                if (!known[a]) noth++;
                else if (shadow[a] == 8'h33) n33++; else if (shadow[a] == 8'hFF) nff++; else noth++;
            end
            $display("LRMM sx=%0d sy=%0d vx=%0d vy=%0d: dest bytes inside(33h) %0d, outside(FFh) %0d, other/unwritten %0d of %0d",
                     lr_sx, lr_sy, lr_vx, lr_vy, n33, nff, noth, 212 * 128);
        end
        //  +stt=1: load an openMSX VDP state (+sttregs = 128 hex chars R#0-R#63, +sttvram = 256 KB logical
        //  VRAM file) and print, per screen dot of line +sttline, the palette inputs (bitmap en/colour,
        //  sprite en/colour) and the palette output, runs collapsed.
        if (stt > 0) begin
            logic [7:0] rv [64]; logic [7:0] vb [262144]; int fd, n;
            for (int i = 0; i < 64; i++) void'($sscanf(sttregs.substr(2*i, 2*i+1), "%h", rv[i]));
            fd = $fopen(sttvram, "rb"); n = $fread(vb, fd); $fclose(fd);
            $display("STT regs R0=%02h R1=%02h R2=%02h R20=%02h R25=%02h R26=%02h R27=%02h; vram bytes %0d", rv[0], rv[1], rv[2], rv[20], rv[25], rv[26], rv[27], n);
            io(1, 3'd4, 8'h00, q); wreg(21, rv[21]); wreg(20, rv[20]);
            for (int r = 0; r < 28; r++) if (r != 14 && r != 15 && r != 16 && r != 17) wreg(r, r == 1 ? 8'h00 : rv[r]);
            for (int b = 0; b < 16; b++) begin
                wreg(14, 8'(b)); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h40, q);
                for (int i = 0; i < 16384; i++) io(1, 3'd0, vb[b * 16384 + i], q);
            end
            wreg(14, rv[14]); wreg(1, rv[1]);
            repeat (2) begin wait (vdp9968.w_screen_pos_y == 10'h3FF); wait (vdp9968.w_screen_pos_y == 10'd0); end
            wait (vdp9968.w_screen_pos_y == 10'(sttline));
            begin
                logic [47:0] last; int run, nr; last = '1; run = 0; nr = 0;
                while (vdp9968.w_screen_pos_y == 10'(sttline) && nr < 24) begin
                    @(posedge clk_vdp);
                    if (vdp9968.w_screen_pos_x[3:0] == 4'd8) begin
                        logic [47:0] c;
                        c = {6'd0, vdp9968.w_screen_mode_display_color_en, vdp9968.w_screen_mode_display_color,
                             vdp9968.w_sprite_display_color_en, vdp9968.w_sprite_display_color,
                             vdp9968.w_vdp_r, vdp9968.w_vdp_g, vdp9968.w_vdp_b} ;
                        if (c == last) run++;
                        else begin
                            if (run > 0) begin $display("STT line %0d dot %0d x%0d: bg_en %0d bg %02h sp_en %0d sp %02h rgb %06h", sttline, $signed(vdp9968.w_screen_pos_x[13:4]) - run, run, last[41], last[40:33], last[32], last[31:24], last[23:0]); nr++; end
                            last = c; run = 1;
                        end
                    end
                end
            end
            $finish;
        end
        //  +mskt=1: left-edge test. SCREEN 8, line 50 dots 0..15 distinct colours (dot n = (n&7)<<5 | (n>>3)<<2 | 1),
        //  dots 16.. = FFh, border 0.  R#25 MSK = +mskv, R#27 = +r27v.  Prints the palette output (before
        //  upscan) per screen dot on line 50, runs collapsed.
        //  +mskt=1 +g5=1: GT boot logo case. SCREEN 6 (G5, 512 dots), MSK=1, line 50 bitmap all colour 1
        //  (55h), a 16x16 mode-2 sprite at X=0 in colour 2 over it, border 0.  The sprite must cover
        //  the bitmap right up to the mask: no colour-1 run before the sprite's run.
        if (mskt > 0 && g5 > 0) begin
            wreg(0, 8'h08); wreg(2, 8'h1F); wreg(7, 8'h00); wreg(8, 8'h08); wreg(9, 8'h80);
            wreg(25, 8'h02); wreg(26, 8'h00); wreg(27, 8'h00); wreg(23, 8'h00);
            wreg(14, 8'h00); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h59, q);        // 01900h = line 50
            for (int i = 0; i < 128; i++) io(1, 3'd0, 8'h55, q);
            wreg(5, 8'hF7); wreg(11, 8'h01); wreg(6, 8'h1E);
            wreg(14, 8'h03); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h70, q);        // F000h: pattern 0..3 = FFh
            for (int i = 0; i < 32; i++) io(1, 3'd0, 8'hFF, q);
            io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h78, q);                          // F800h: colours = 2
            for (int i = 0; i < 16; i++) io(1, 3'd0, 8'h02, q);
            io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h7A, q);                          // FA00h: sprite 0 at (0, 49)
            io(1, 3'd0, 8'd49, q); io(1, 3'd0, 8'h00, q); io(1, 3'd0, 8'h00, q); io(1, 3'd0, 8'h00, q);
            io(1, 3'd0, 8'd216, q);
            wreg(1, 8'h42);                                                        // display on, 16x16
            wait (vdp9968.w_screen_pos_y == 10'd49); wait (vdp9968.w_screen_pos_y == 10'd50);
            begin
                logic [23:0] last, cbg, csp; int run, nr; bit seen_sp; last = 24'hFFFFFE; run = 0; nr = 0; seen_sp = 0;
                while (vdp9968.w_screen_pos_y == 10'd50 && nr < 12) begin
                    @(posedge clk_vdp);
                    if (vdp9968.w_screen_pos_x[3:0] == 4'd4 || vdp9968.w_screen_pos_x[3:0] == 4'd12) begin
                        logic [23:0] c; c = {vdp9968.w_vdp_r, vdp9968.w_vdp_g, vdp9968.w_vdp_b};
                        if (c == last) run++;
                        else begin
                            if (run > 0) begin $display("G5MSK run %06h x%0d at dot %0d", last, run, $signed(vdp9968.w_screen_pos_x[13:4])); nr++; end
                            last = c; run = 1;
                        end
                    end
                end
            end
            $finish;
        end
        if (mskt > 0) begin
            wreg(0, 8'h0E); wreg(2, 8'h1F); wreg(7, 8'h00); wreg(8, 8'h0A); wreg(9, 8'h80);
            wreg(25, 8'(mskv ? 8'h02 : 8'h00)); wreg(26, 8'(r26v)); wreg(27, 8'(r27v)); wreg(23, 8'h00);
            wreg(14, 8'h00); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h72, q);        // VRAM 03200h = line 50
            for (int i = 0; i < 256; i++) io(1, 3'd0, i < 16 ? 8'(((i & 7) << 5) | ((i >> 3) << 2) | 1) : 8'hFF, q);
            if (spx >= 0) begin
                //  sprite mode 2: SAT FA00h (R#5 F7h, R#11 01h), colours F800h, patterns F000h (R#6 1Eh)
                wreg(5, 8'hF7); wreg(11, 8'h01); wreg(6, 8'h1E); wreg(8, 8'h08);
                wreg(14, 8'h03); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h70, q);       // F000h: pattern 0 row 0 = 80h
                io(1, 3'd0, 8'h80, q); for (int i = 1; i < 8; i++) io(1, 3'd0, 8'h00, q);
                io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h78, q);                         // F800h: colour rows of sprite 0
                for (int i = 0; i < 16; i++) io(1, 3'd0, 8'h0A, q);
                io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h7A, q);                         // FA00h: sprite 0, then end mark
                io(1, 3'd0, 8'd49, q); io(1, 3'd0, 8'(spx), q); io(1, 3'd0, 8'h00, q); io(1, 3'd0, 8'h00, q);
                io(1, 3'd0, 8'd216, q);
            end
            if (sp3x >= 0) begin
                //  sprite mode 3 (R#20 SP3): SAT FA00h, 8 bytes/plane; patterns F000h (R#6 1Eh), row r at F000h + 128*r
                io(1, 3'd4, 8'h00, q); wreg(20, 8'h08); wreg(21, 8'h00);
                wreg(5, 8'hF7); wreg(11, 8'h01); wreg(6, 8'h1E); wreg(8, 8'h08);
                for (int r = 0; r < 16; r++) begin
                    automatic logic [15:0] a = 16'hF000 + 16'(128 * r);
                    wreg(14, 8'h03); io(1, 3'd1, a[7:0], q); io(1, 3'd1, 8'h40 | a[13:8], q);
                    io(1, 3'd0, 8'h20, q); for (int i = 1; i < 8; i++) io(1, 3'd0, 8'h00, q);   // dot 0 = colour 2
                end
                wreg(14, 8'h03); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h7A, q);                   // FA00h
                io(1, 3'd0, 8'd49, q); io(1, 3'd0, 8'h00, q); io(1, 3'd0, 8'd16, q); io(1, 3'd0, 8'h00, q);
                io(1, 3'd0, 8'(sp3x & 255), q); io(1, 3'd0, 8'(sp3x >> 8), q); io(1, 3'd0, 8'd16, q); io(1, 3'd0, 8'h00, q);
                io(1, 3'd0, 8'd216, q); io(1, 3'd0, 8'h00, q);
            end
            wreg(1, 8'h40);
            wait (vdp9968.w_screen_pos_y == 10'd49); wait (vdp9968.w_screen_pos_y == 10'd50);
            begin
                logic [23:0] last; int run, nr; last = 24'hFFFFFE; run = 0; nr = 0;
                while (vdp9968.w_screen_pos_y == 10'd50 && nr < 40) begin
                    @(posedge clk_vdp);
                    if (vdp9968.w_screen_pos_x[3:0] == 4'd8) begin
                        logic [23:0] c; c = {vdp9968.w_vdp_r, vdp9968.w_vdp_g, vdp9968.w_vdp_b};
                        if (c == last) run++;
                        else begin
                            if (run > 0) begin $display("MSKT msk=%0d r27=%0d r26=%0d run %06h x%0d at dot %0d", mskv, r27v, r26v, last, run, $signed(vdp9968.w_screen_pos_x[13:4]) - run); nr++; end
                            last = c; run = 1;
                        end
                    end
                end
                $display("MSKT msk=%0d r27=%0d r26=%0d run %06h x%0d at dot END", mskv, r27v, r26v, last, run);
            end
            $finish;
        end
        //  +cmp=1: V9968 vs V9990 comparison set. SCREEN 8 256x212 (54272 bytes), sprites off,
        //  display on (+cmpdisp=1) or off (0); HS from +hs.  Time = R#46 write -> S#2 CE = 0.
        if (cmp > 0) begin
            int blk [5][15] = '{
                '{0,0, 0,0, 0,0, 0,0, 0,1, 212,0, 8'h5A,0, 8'hC0},      // HMMV fill
                '{0,0, 0,0, 0,0, 0,0, 0,1, 212,0, 8'h5A,0, 8'h80},      // LMMV fill IMP
                '{0,0, 0,1, 0,0, 0,0, 0,1, 212,0, 0,0, 8'hD0},          // HMMM copy SY256->DY0
                '{0,0, 0,1, 0,0, 0,0, 0,1, 212,0, 0,0, 8'h90},          // LMMM copy IMP
                '{0,0, 0,1, 0,0, 0,0, 0,1, 212,0, 0,0, 8'h93}};         // LMMM copy XOR
            string nm [5] = '{"HMMV_fill", "LMMV_fill", "HMMM_copy", "LMMM_copy", "LMMM_xor"};
            logic [7:0] st;
            io(1, 3'd4, 8'h00, q);                                   // unlock R#20/R#21
            wreg(20, 8'(hs ? 8'h01 : 8'h00)); wreg(21, 8'h00);
            wreg(0, 8'h0E); wreg(2, 8'h1F); wreg(8, 8'h0A); wreg(9, 8'h80); wreg(23, 8'h00);
            wreg(1, cmpdisp ? 8'h40 : 8'h00);
            for (int k = 0; k < 5; k++) begin
                longint t0;
                for (int i = 0; i < 14; i++) wreg(32 + i, 8'(blk[k][i]));
                t0 = $time; wreg(46, 8'(blk[k][14]));
                wreg(15, 8'h02);
                do io(0, 3'd1, 8'h00, st); while (st[0]);
                wreg(15, 8'h00);
                $display("CMP %s hs=%0d disp=%0d: %0.3f ms", nm[k], hs, cmpdisp, real'($time - t0) / 1e9);
            end
        end
        //  +wl=K: tb_vdpcmd7's workloads (SCREEN5, display + sprites on, 192 lines), timed in
        //  scanlines (63.556 us) against openMSX 21.0-245: HMMV 722.18, HMMM 1466.82, LMMV 1476.01,
        //  LMMM 1744.90, YMMM 1204.82, LINE x32 897.35, SRCH x32 670.97.  HMMV runs first (fills y=128).
        if (wl >= 0) begin
            int blk [7][15] = '{
                '{0,0, 0,0, 0,0, 128,0, 0,1, 128,0, 238,0, 8'hC0},
                '{0,0, 128,0, 0,0, 0,1, 0,1, 128,0, 0,0, 8'hD0},
                '{0,0, 0,0, 0,0, 128,0, 0,1, 64,0, 14,0, 8'h80},
                '{0,0, 128,0, 0,0, 0,1, 0,1, 64,0, 0,0, 8'h90},
                '{0,0, 128,0, 0,0, 0,1, 0,0, 128,0, 0,0, 8'hE0},
                '{0,0, 0,0, 0,0, 200,0, 255,0, 100,0, 15,0, 8'h70},
                '{0,0, 128,0, 0,0, 0,0, 0,0, 0,0, 10,0, 8'h60}};
            string nm [7] = '{"HMMV", "HMMM", "LMMV", "LMMM", "YMMM", "LINE", "SRCH"};
            real refl [7] = '{722.18, 1466.82, 1476.01, 1744.90, 1204.82, 897.35, 670.97};
            logic [7:0] st; longint tot;
            wreg(9, 8'h00); wreg(8, 8'h08); wreg(1, 8'h60);
            for (int k = 0; k < 7; k++) if (k == 0 || k == wl || wl == 7) begin
                tot = 0;
                for (int r = 0; r < (k >= 5 ? 32 : 1); r++) begin
                    longint t0;
                    for (int i = 0; i < 14; i++) wreg(32 + i, 8'(blk[k][i]));
                    t0 = $time; wreg(46, 8'(blk[k][14]));
                    wreg(15, 8'h02);
                    do io(0, 3'd1, 8'h00, st); while (st[0]);
                    tot += $time - t0;
                    wreg(15, 8'h00);
                end
                $display("WL %s: %0.2f lines (openMSX V9938 %0.2f, ratio %0.3f)", nm[k], real'(tot) / 63556000.0, refl[k], real'(tot) / 63556000.0 / refl[k]);
            end
        end
        //  +cmd=2: LMMM 256x212 copy (reads + writes through the port), +cmd=3: LRMM 256x212
        //  with the identity vector (V9968 extended command: port-4 unlock, window regs).
        //  Completion is polled on S#2 CE with a 100 ms limit; the port's unanswered-read
        //  count during the command is the figure of merit (the link has no backpressure).

        //  +ovs=N: Shaolin's Road V9968 (e809e2a): SCREEN5, R#20=1Fh (HS SVNS ILNS SP3 EPAL), R#21=0
        //  (256 KB), R#25=03h.  Every frame R#9 = 00h (LN=0) at screen line 200 and 80h at 223, so
        //  the active area runs to the end of the frame (+ovsln=0: the control, LN stays 1).  Trial k
        //  turns the display off (R#1=20h) at line (k*37)%262 of a frame, then HMMV x2 and +ovscmd
        //  HMMM 8x8 with random SY/DY up to 2047, the LN writes going on meanwhile; each command must
        //  finish within 50 ms.  The display comes back on (R#1=60h) after the trial.
        if (ovs > 0) begin
            int hung = 0, ncmd = 0, lnw = 0, ovfr = 0; logic [7:0] st; bit need0 = 0, need1 = 0, stop = 0;
            //  the game's per-frame LN writes, raised by a monitor and served by the bus owner below
            fork
                while (!stop) begin
                    @(posedge clk_vdp);
                    if (`SSG.w_h_count_end && `SSG.ff_v_count[0]) begin
                        if (`SSG.w_screen_pos_y == 10'd200) need0 = ovsln;
                        if (`SSG.w_screen_pos_y == 10'd223) need1 = ovsln;
                        if (`SSG.w_screen_pos_y == 10'h3FF) ovfr++;
                    end
                end
            join_none
            io(1, 3'd4, 8'h00, q);                                         // unlock R#20/R#21
            wreg(20, 8'h1F); wreg(21, 8'h00); wreg(25, 8'h03);
            wreg(0, 8'h06); wreg(2, 8'h1F); wreg(5, 8'hFF); wreg(11, 8'h07); wreg(6, 8'h0F); wreg(8, 8'h08);
            wreg(9, 8'h80); wreg(19, 8'h16); wreg(23, 8'h00); wreg(1, 8'h60);
            for (int k = 0; k < ovs; k++) begin
                int offl; offl = (k * 37) % 262;
                wait (`SSG.w_screen_pos_y == 10'h3FF); wait (`SSG.w_screen_pos_y == 10'd1);
                if (offl > 0) wait (`SSG.w_screen_pos_y == 10'(offl < 234 ? offl : 233));
                wreg(1, 8'h20);
                for (int c = 0; c < 2 + ovscmd; c++) begin
                    longint t0; bit busy; int y0, y1;
                    y0 = $urandom_range(0, 2047); y1 = $urandom_range(0, 2047);
                    if (need0) begin need0 = 0; wreg(9, 8'h00); lnw++; end
                    if (need1) begin need1 = 0; wreg(9, 8'h80); lnw++; end
                    if (c < 2) begin
                        wreg(36, 8'h00); wreg(37, 8'h00); wreg(38, 8'(y0)); wreg(39, 8'(y0 >> 8));
                        wreg(40, 8'h00); wreg(41, 8'h01); wreg(42, 8'hD4); wreg(43, 8'h00); wreg(44, 8'h11); wreg(46, 8'hC0);
                    end else begin
                        wreg(32, 8'($urandom_range(0, 31) * 8)); wreg(33, 8'h00); wreg(34, 8'(y0)); wreg(35, 8'(y0 >> 8));
                        wreg(36, 8'($urandom_range(0, 31) * 8)); wreg(37, 8'h00); wreg(38, 8'(y1)); wreg(39, 8'(y1 >> 8));
                        wreg(40, 8'd8); wreg(41, 8'h00); wreg(42, 8'd8); wreg(43, 8'h00); wreg(45, 8'h00); wreg(46, 8'hD0);
                    end
                    ncmd++; t0 = $time; wreg(15, 8'h02);
                    do begin
                        if (need0) begin need0 = 0; wreg(9, 8'h00); lnw++; end
                        if (need1) begin need1 = 0; wreg(9, 8'h80); lnw++; end
                        wreg(15, 8'h02); io(0, 3'd1, 8'h00, st); busy = st[0];
                    end while (busy && ($time - t0) < 64'd50_000_000_000);
                    wreg(15, 8'h00);
                    repeat ($urandom_range(0, 3000)) begin
                        @(posedge clk_vdp);
                        if (need0) begin need0 = 0; wreg(9, 8'h00); lnw++; end
                        if (need1) begin need1 = 0; wreg(9, 8'h80); lnw++; end
                    end
                    if (busy) begin hung++; $display("OVS trial %0d (display off at line %0d) command %0d %s STILL RUNNING", k, offl, c, c < 2 ? "HMMV" : "HMMM"); break; end
                end
                wreg(1, 8'h60);
            end
            stop = 1;
            $display("OVS RESULT: %0d hung of %0d commands in %0d trials, %0d frames, LN writes %0d (ovsln=%0d)", hung, ncmd, ovs, ovfr, lnw, ovsln);
        end
        if (cmd >= 2) begin
            longint t0; int w, noans0, nrd0, nwr0; logic [7:0] st;
            if (cmd == 3 && demo) begin
                //  SUPER CAT / COASTAL FLIGHT's state at its first LRMM (sim/v9968_replay hang)
                io(1, 3'd4, 8'h00, q);
                wreg(1, 8'(r1)); wreg(20, 8'(r20)); wreg(21, 8'(r21));
                wreg(0, 8'h06); wreg(2, 8'h1F); wreg(5, 8'h03); wreg(6, 8'h70); wreg(7, 8'h00); wreg(8, 8'(r8)); wreg(9, 8'h80);
                wreg(11, 8'h02); wreg(18, 8'h00); wreg(19, 8'h00); wreg(23, 8'h00); wreg(25, 8'(r25)); wreg(26, 8'h00); wreg(27, 8'h00);
                wreg(51, 8'h00); wreg(52, 8'h00); wreg(53, 8'h00); wreg(54, 8'h04); wreg(55, 8'hFF); wreg(56, 8'h00); wreg(57, 8'hFF); wreg(58, 8'h06);
                wreg(47, 8'h00); wreg(48, 8'h00); wreg(49, 8'h40); wreg(50, 8'h00);   // vx 0, vy 0.25: 90 deg, zoom 4
                wreg(32, 8'h9A); wreg(33, 8'h00); wreg(34, 8'h64); wreg(35, 8'h06);   // SX 9Ah, SY 664h
            end else if (cmd == 3) begin
                io(1, 3'd4, 8'h00, q);                    // unlock the extended registers
                wreg(20, 8'((hs ? 8'h01 : 8'h00) | (sp3 ? 8'h08 : 8'h00))); wreg(21, 8'h00);
                wreg(47, 8'h00); wreg(48, 8'h01); wreg(49, 8'h00); wreg(50, 8'h00);   // vx = 1.0, vy = 0
                wreg(51, 8'h00); wreg(52, 8'h00); wreg(53, 8'h00); wreg(54, 8'h01);   // window x 0.., y 256..
                wreg(55, 8'hFF); wreg(56, 8'h00); wreg(57, 8'hFF); wreg(58, 8'h01);   // ..255, ..511
            end
            if (!demo) begin wreg(32, 8'h00); wreg(33, 8'h00); wreg(34, 8'h00); wreg(35, 8'h01); end   // SX 0, SY 256
            if (cmd == 4) begin
                //  Go Figure's boot calibration (rtl/video/VDP/sim/tb_vdpcmd.vhd): SCREEN5 192 lines,
                //  display + sprites on, HMMM SX 20,SY 256 -> DX 30,DY 0, NX 28, NY 220 (3080 bytes).
                //  V9938 reference 251.5 lines; the game needs CE still set at its line-188 check
                //  (hardware boundary: a 255.8-line HMMM fails, 259.5 passes).
                wreg(9, 8'h00);
                wreg(32, 8'd20); wreg(33, 8'h00); wreg(34, 8'h00); wreg(35, 8'h01);
                wreg(36, 8'd30); wreg(37, 8'h00); wreg(38, 8'h00); wreg(39, 8'h00);
                wreg(40, 8'd28); wreg(41, 8'h00); wreg(42, 8'd220); wreg(43, 8'h00);
                wreg(44, 8'h00); wreg(45, 8'h00);
            end else begin
            wreg(36, 8'h00); wreg(37, 8'h00); wreg(38, 8'h00); wreg(39, 8'h00);       // DX 0, DY 0
            wreg(40, 8'h00); wreg(41, 8'h01); wreg(42, 8'hD4); wreg(43, 8'h00);       // NX 256, NY 212
            wreg(44, 8'h00); wreg(45, 8'h00);
            end
            if (ct55) begin
                wreg(14, 8'h03); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h7E, q);          // 0FE00h
                for (int i = 0; i < 512; i++) io(1, 3'd0, 8'h55, q);
                wreg(14, 8'h04); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h40, q);          // 10000h
                for (int i = 0; i < 128; i++) io(1, 3'd0, 8'h00, q);
            end
            if (offat >= 0) begin
                //  the display on with sprites running, then off at a chosen moment of the plane
                //  selector's 128-clock cycle: the write's second byte (81h) is what lands
                wreg(1, 8'h40);
                repeat (20 * 85909) @(posedge clk_vdp);
                io(1, 3'd1, 8'h00, q);                                     // R#1 value byte
                @(negedge clk_vdp); wait (vdp9968.u_timing_control.u_sprite.u_select_visible_planes.w_phase == 3'd2 && vdp9968.u_timing_control.u_sprite.u_select_visible_planes.w_sub_phase == 4'd0); @(posedge clk_vdp);
                repeat (offat) @(posedge clk_vdp);
                bus_ioreq = 1; bus_address = 3'd1; bus_write = 1; bus_wdata = 8'h81; bus_valid = 1;   // the register byte, raw
                @(posedge clk_vdp); while (!bus_ready) @(posedge clk_vdp);
                @(negedge clk_vdp); bus_valid = 0; repeat (2) @(posedge clk_vdp); @(negedge clk_vdp); bus_ioreq = 0; repeat (40) @(posedge clk_vdp);
                $display("OFFAT %0d: after display off the selector's ff_vram_valid = %0d (display_on %0d)", offat, vdp9968.u_timing_control.u_sprite.u_select_visible_planes.ff_vram_valid, vdp9968.reg_display_on);
            end
            if (satpre && satf != "") begin
                int f, v;
                f = $fopen(satf, "r");
                wreg(14, 8'h04); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h40, q);
                while ($fscanf(f, "%h", v) == 1) io(1, 3'd0, 8'(v), q);
                $fclose(f); satf = "";
            end
            noans0 = noans; nrd0 = nrd; nwr0 = nwr; t0 = $time;
            wreg(46, cmd == 3 ? 8'h30 : cmd == 4 ? 8'hD0 : 8'h90);                    // LRMM / HMMM / LMMM, IMP
            wreg(15, 8'h02);
            //  +mix=N (LRMMWR on the board): N pattern bytes to 98h at 10000h while the command
            //  runs, mixrep times, each block read back after the command and compared
            if (mix > 0) begin
                automatic int bad = 0, ovl = 0;
                for (int r = 0; r < mixrep; r++) begin
                    wreg(14, 8'h04); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h40, q);
                    for (int i = 0; i < mix; i++) io(1, 3'd0, 8'((i * 37 + r * 11 + 5) ^ (i >> 3)), q);
                    io(0, 3'd1, 8'h00, st); if (st[0]) ovl++;
                    //  read back now if the command is still running (read path under load), check after
                    wreg(15, 8'h00);
                    wreg(14, 8'h04); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h00, q);
                    for (int i = 0; i < mix; i++) begin
                        io(0, 3'd0, 8'h00, q);
                        if (q !== 8'((i * 37 + r * 11 + 5) ^ (i >> 3))) begin
                            if (bad < 12) $display("MIXBAD rep %0d i %0d exp %02h got %02h (exp i-1 %02h, i+1 %02h, rep-1 %02h)", r, i,
                                8'((i * 37 + r * 11 + 5) ^ (i >> 3)), q, 8'(((i-1) * 37 + r * 11 + 5) ^ ((i-1) >> 3)),
                                8'(((i+1) * 37 + r * 11 + 5) ^ ((i+1) >> 3)), 8'((i * 37 + (r-1) * 11 + 5) ^ (i >> 3)));
                            bad++;
                        end
                    end
                    wreg(15, 8'h02);
                end
                $display("MIX %0d bytes x %0d during the command: readback errors %0d, overlap %0d/%0d, iogap %0d",
                         mix, mixrep, bad, ovl, mixrep, iogap);
                //  the last block again once the command is done: write errors stay, read errors go
                do begin repeat (256) @(posedge clk_vdp); io(0, 3'd1, 8'h00, st); end while (st[0]);
                wreg(15, 8'h00); wreg(14, 8'h04); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h00, q);
                begin automatic int bad2 = 0;
                    for (int i = 0; i < mix; i++) begin
                        io(0, 3'd0, 8'h00, q);
                        if (q !== 8'((i * 37 + (mixrep-1) * 11 + 5) ^ (i >> 3))) begin
                            if (bad2 < 12) $display("MIXBAD2 i %0d exp %02h got %02h", i, 8'((i * 37 + (mixrep-1) * 11 + 5) ^ (i >> 3)), q);
                            bad2++;
                        end
                    end
                    $display("MIX after the command, last block re-read: errors %0d", bad2);
                end
                wreg(15, 8'h02);
            end
            w = 0;
            do begin repeat (256) @(posedge clk_vdp); w += 256; io(0, 3'd1, 8'h00, st); end while (st[0] && w < 8600000);
            $display("CMD %s hs=%0d demo=%0d offat=%0d r1=%02h r20=%02h r21=%02h r25=%02h r8=%02h: %s after %0.3f ms = %0.1f lines; port reads %0d (not answered %0d), writes %0d; link dropped %0d off-grid %0d",
                     cmd == 3 ? "LRMM" : cmd == 4 ? "HMMM-GoFigure" : "LMMM", hs, demo, offat, r1, r20, r21, r25, r8, st[0] ? "STILL RUNNING" : "done", real'($time - t0) / 1e9, real'($time - t0) / 1e9 / 0.063556,
                     nrd - nrd0, noans - noans0, nwr - nwr0, mon_drop, mon_mis);
            $display(st[0] ? "CMD RESULT FAIL (did not finish)" : (noans - noans0 == 0 ? "CMD RESULT PASS" : "CMD RESULT FAIL (reads dropped)"));
            wreg(15, 8'h00);
            //  +sat=<hex bytes>: SUPER CAT's first sprite attribute upload, then the display on
            //  (R#1=40h, sprites on) for satms ms: does the SP3 sprite fetch get served by the link?
            if (satf != "") begin
                int f, v, n = 0, nrd1, noans1, drop1;
                f = $fopen(satf, "r");
                wreg(14, 8'h04); io(1, 3'd1, 8'h00, q); io(1, 3'd1, 8'h40, q);
                while ($fscanf(f, "%h", v) == 1) begin io(1, 3'd0, 8'(v), q); n++; end
                $fclose(f);
                wreg(1, 8'h40);
                nrd1 = nrd; noans1 = noans; drop1 = mon_drop;
                repeat (satms * 85909) @(posedge clk_vdp);
                $display("SAT test: %0d bytes at 10000h, display on %0d ms: port reads %0d, not answered %0d, link dropped %0d, off-grid %0d",
                         n, satms, nrd - nrd1, noans - noans1, mon_drop - drop1, mon_mis);
                $display(noans - noans1 == 0 ? "SAT RESULT PASS" : "SAT RESULT FAIL (sprite reads dropped)");
            end
        end
        for (int t = 0; t < ms; t += 2) begin
            if (cmd) begin
                wreg(36, 8'h00); wreg(37, 8'h00); wreg(38, 8'h00); wreg(39, 8'h00);
                wreg(40, 8'h00); wreg(41, scr == 7 ? 8'h02 : 8'h01); wreg(42, 8'hD4); wreg(43, 8'h00);
                wreg(44, 8'h5A); wreg(45, 8'h00); wreg(46, 8'hC0);
            end
            repeat (2 * 85909) @(posedge clk_vdp);
        end
        $display("  V slot use from the display on: %0d frames, %0d idle (%0.1f%%), longest busy run %0d frames",
                 fr_n, fr_idle, 100.0 * fr_idle / (fr_n > 0 ? fr_n : 1), run_max);
        $display("  busy-run lengths 0:%0d 1:%0d 2:%0d 3:%0d 4-7:%0d 8-15:%0d 16-31:%0d 32-63:%0d 64-127:%0d 128+:%0d",
                 run_hist[0], run_hist[1], run_hist[2], run_hist[3], run_hist[4], run_hist[5], run_hist[6], run_hist[7], run_hist[8], run_hist[9]);
        $display("  7.8125 us windows (84 frames): %0d, fewest idle frames in one %0d, windows with none %0d", win_n, win_min, win0);
        $display("V9968 VRAM  RELEASE_PH=%0d m128=%0d", RELEASE_PH, m128);
        $display("  port: reads %0d, writes %0d, bytes compared %0d", nrd, nwr, nbyte_cmp);
        $write  ("  latency (clk_vdp, request -> rdata_en):");
        for (int d = 0; d < 32; d++) if (lat_hist[d] != 0) $write(" %0d:%0d", d, lat_hist[d]);
        $display("");
        $display("  bad latency %0d, bad data %0d, reads not answered %0d, spurious %0d", bad_lat, bad_data, noans, bad_order);
        $display("  link: dropped (refresh) %0d, off-grid %0d", mon_drop, mon_mis);
        $display("  cpu read-back: %0d of %0d wrong", cpu_bad, cpu_n);
        for (int pp = 0; pp < 4; pp++)
            if (acc_n[pp] != 0) $display("  cpu bus port %0d: %0d accesses, accept <= %0d clk_vdp, %0d reads, read data <= %0d clk_vdp after accept",
                                          pp, acc_n[pp], acc_max[pp], rd_n[pp], rd_max[pp]);
        $write("  cpu read data latency histogram (8-clock bins):");
        for (int b = 0; b < 16; b++) if (rd_hist[b]) $write(" %0d-%0d:%0d", b*8, b*8+7, rd_hist[b]);
        $display("");
        $display("  chip: errors=%0d REFRESH=%0d", chip2.errs, chip2.nref);
`ifdef TDM_SIM_NO_VCHIP_REFRESH
        $display("  (TDM_SIM_NO_VCHIP_REFRESH: chip errors are the VRAM chip's missing refresh, not judged)");
`endif
        if (nrd > 1000 && nbyte_cmp > 1000 && bad_lat == 0 && bad_data == 0 && noans <= mon_drop && bad_order == 0
            && mon_mis == 0 && cpu_bad == 0 && cpu_n == nbytes
`ifndef TDM_SIM_NO_VCHIP_REFRESH
            && chip2.errs == 0
`endif
            )
            $display("V9968 VRAM RESULT PASS (dropped %0d: refresh, plan S3)", mon_drop);
        else
            $display("V9968 VRAM RESULT FAIL");
        $finish;
    end
endmodule
