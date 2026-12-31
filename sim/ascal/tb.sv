`timescale 1ns/1ps
//  sim/ascal/run.sh: the old and the new HDMI scaler side by side, same input picture, same
//  memory behaviour (wait states, read latency).  From the second frame on every output pixel
//  must be the same, and HS / VS / DE the same three o_clk later.
module tb;
  int W=1280,HFP=110,HS=40,HBP=220,H=720,VFP=5,VS=5,VBP=20; real OP=13.468; int IW=544, IH=480; int modev=8; int frames=6; int hmin,hmax,vmin,vmax,crop=0,mv=0; int neg=0; logic nx=0;
  logic i_clk=0,o_clk=0,a_clk=0,p_clk=0; logic rst_n=0;
  always #18.6 i_clk=~i_clk; always #(OP/2.0) o_clk=~o_clk; always #5 a_clk=~a_clk; always #11.6 p_clk=~p_clk;
  int ix=0,iy=0,fr=0; logic i_hs,i_vs,i_de; logic [23:0] i_rgb;
  function automatic [23:0] pix(int x,int y,int f); int hsh; hsh=((x/7+f*mv)*7919)^((y/5)*104729)^((x^y)*31); return (x[4]^y[4]) ? 24'(hsh*2654435) : {8'(x+f*mv),8'(y),8'(x*y)}; endfunction
  int HT, VT;
  always @(posedge i_clk) begin
    if (ix==HT-1) begin ix<=0; if (iy==VT-1) begin iy<=0; fr<=fr+1; end else iy<=iy+1; end else ix<=ix+1;
    i_de <= ix<IW && iy<IH; i_hs <= ix>=IW+20 && ix<IW+80; i_vs <= iy>=IH+6 && iy<IH+9; i_rgb <= pix(ix,iy,fr); nx<=ix==100&&iy==100;
  end
  logic pwr=0; logic [11:0] pa=0; logic [9:0] pd=0; bit pdone=0;
  always @(posedge p_clk) begin
    if (rst_n && !pdone) begin automatic int k=pwr?int'(pa)+1:0; automatic int ph,t,f,c; ph=(k>>2)&255; t=k&3; f=(ph<128?ph:256-ph)/8; c=(t==0||t==3)?-f:(t==1)?256-ph+f:ph+f; if (k==4096) begin pdone<=1; pwr<=0; end else begin pwr<=1; pa<=12'(k); pd<=10'(c); end end end
  localparam int N=2; logic [23:0] rgb[N]; logic hs[N],vs[N],de[N],vbl[N],brd[N];
  logic aw[N],rdv[N],we[N],re[N]; logic [127:0] rd[N],wd[N]; logic [7:0] bc[N]; logic [27:0] aa[N]; logic [15:0] be[N];
  wire [4:0] mode=5'(modev);
`define A(n,i) asc_``n u_``n(.i_clk,.i_ce(1'b1),.i_hs,.i_vs,.i_fl(1'b0),.i_de,.i_rgb(i==1 && neg && nx ? i_rgb^24'h010000 : i_rgb),.o_clk,.o_rgb(rgb[i]),.o_hs(hs[i]),.o_vs(vs[i]),.o_de(de[i]),.o_vbl(vbl[i]),.o_brd(brd[i]),.mode,.fmt(2'b01), \
   .htotal(12'(W+HFP+HS+HBP)),.hsstart(12'(W+HFP)),.hsend(12'(W+HFP+HS)),.hdisp(12'(W)),.hmin(12'(hmin)),.hmax(12'(hmax)),.vtotal(12'(H+VFP+VS+VBP)),.vsstart(12'(H+VFP)),.vsend(12'(H+VFP+VS)),.vdisp(12'(H)),.vmin(12'(vmin)),.vmax(12'(vmax)), \
   .poly_clk(p_clk),.poly_dw(pd),.poly_a(pa),.poly_wr(pwr),.avl_clk(a_clk),.avl_wait(aw[i]),.avl_rd(rd[i]),.avl_rdv(rdv[i]),.avl_bc(bc[i]),.avl_wd(wd[i]),.avl_a(aa[i]),.avl_we(we[i]),.avl_re(re[i]),.avl_be(be[i]),.reset_na(rst_n));
  `A(old,0) `A(new,1)
  // DDR model: wait states, a read queue with latency
  logic [127:0] mem[N][1<<19];
  generate for (genvar g=0; g<N; g++) begin : m
    int wl=0; logic [27:0] wa; int q[$]; int lat=0; logic [31:0] lf=32'h1234567;
    assign aw[g] = lf[0]&lf[3]&lf[7];
    always @(posedge a_clk) begin lf<={lf[30:0],lf[31]^lf[21]^lf[1]^lf[0]}; rdv[g]<=0;
      if (we[g]&&!aw[g]) begin automatic logic [27:0] a=wl==0?aa[g]:wa; for (int b=0;b<16;b++) if (be[g][b]) mem[g][a[18:0]][b*8+:8]<=wd[g][b*8+:8]; wa<=a+1; wl<= wl==0?int'(bc[g])-1:wl-1; end
      if (re[g]&&!aw[g]) begin for (int k=0;k<int'(bc[g]);k++) q.push_back(int'(aa[g][18:0])+k); if (q.size()==int'(bc[g])) lat<=20; end
      else if (lat>0) lat<=lat-1; else if (q.size()>0 && !lf[5]) begin rd[g]<=mem[g][q.pop_front()]; rdv[g]<=1; end end
  end endgenerate
  // frames out
  logic [23:0] fb[N][2048*1100]; int n[N]; int nf[N]; logic vq[N]; int bad, maxd, tot; longint hst[N];
  int hsd[N], syncbad=0; logic [2:0] shs=0,svs=0,sde=0;
  always @(posedge o_clk) begin
    shs<={shs[1:0],hs[0]}; svs<={svs[1:0],vs[0]}; sde<={sde[1:0],de[0]};
    if (nf[1]>1 && ({shs[2],svs[2],sde[2]}!={hs[1],vs[1],de[1]})) syncbad++;
    for (int i=0;i<N;i++) begin vq[i]<=vs[i]; if (vs[i]&!vq[i]) nf[i]<=nf[i]+1;
      if (de[i]) begin fb[i][n[i]]<=rgb[i]; n[i]<=n[i]+1; end end
    if (vs[1]&&!vq[1]) begin  // both frames are complete
      bad=0;maxd=0; for (int k=0;k<n[1];k++) begin automatic int d; for (int c=0;c<3;c++) begin d=int'(fb[0][k][c*8+:8])-int'(fb[1][k][c*8+:8]); if (d<0) d=-d; if (d>maxd) maxd=d; end if (fb[0][k]!=fb[1][k]) bad++; end
      tot=0; for (int k=0;k<n[1];k++) if (fb[1][k]!=0) tot++;
      $display("frame %0d: pixels old %0d new %0d, not black %0d, differ %0d, largest step %0d, sync errors %0d", nf[1], n[0], n[1], tot, bad, maxd, syncbad);
      n[0]<=0; n[1]<=0; if (nf[1]>=frames) $finish; end
  end
  initial begin for (int i=0;i<N;i++) begin n[i]=0; nf[i]=0; vq[i]=0; end
    void'($value$plusargs("W=%d",W)); void'($value$plusargs("H=%d",H)); void'($value$plusargs("HFP=%d",HFP)); void'($value$plusargs("HS=%d",HS)); void'($value$plusargs("HBP=%d",HBP)); void'($value$plusargs("VFP=%d",VFP)); void'($value$plusargs("VS=%d",VS)); void'($value$plusargs("VBP=%d",VBP)); void'($value$plusargs("OP=%f",OP));
    void'($value$plusargs("IW=%d",IW)); void'($value$plusargs("IH=%d",IH)); void'($value$plusargs("mode=%d",modev)); void'($value$plusargs("frames=%d",frames)); void'($value$plusargs("crop=%d",crop)); void'($value$plusargs("neg=%d",neg)); void'($value$plusargs("mv=%d",mv));
    HT=IW+140; VT=IH+45; hmin=crop; hmax=W-1-crop; vmin=0; vmax=H-1; #200 rst_n=1; end
endmodule
