--  one scaler with sys_top.v's generics and plain ports; sim/ascal/run.sh makes asc_old and asc_new of it
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity asc_XX is port(
 i_clk,i_ce,i_hs,i_vs,i_fl,i_de: in std_logic; i_rgb: in std_logic_vector(23 downto 0);
 o_clk: in std_logic; o_rgb: out std_logic_vector(23 downto 0); o_hs,o_vs,o_de,o_vbl,o_brd: out std_logic;
 mode: in std_logic_vector(4 downto 0); fmt: in std_logic_vector(1 downto 0);
 htotal,hsstart,hsend,hdisp,hmin,hmax,vtotal,vsstart,vsend,vdisp,vmin,vmax: in std_logic_vector(11 downto 0);
 poly_clk: in std_logic; poly_dw: in std_logic_vector(9 downto 0); poly_a: in std_logic_vector(11 downto 0); poly_wr: in std_logic;
 avl_clk: in std_logic; avl_wait: in std_logic; avl_rd: in std_logic_vector(127 downto 0); avl_rdv: in std_logic;
 avl_bc: out std_logic_vector(7 downto 0); avl_wd: out std_logic_vector(127 downto 0); avl_a: out std_logic_vector(27 downto 0); avl_we,avl_re: out std_logic; avl_be: out std_logic_vector(15 downto 0);
 reset_na: in std_logic); end;
architecture a of asc_XX is
 subtype r12 is natural range 0 to 4095; function n(v: std_logic_vector(11 downto 0)) return r12 is begin return to_integer(unsigned(v)); end;
begin
 u: entity work.ascal generic map(RAMBASE=>x"20000000", RAMSIZE=>x"00800000", PALETTE2=>false, FRAC=>8, N_DW=>128, N_AW=>28)
 port map(i_r=>unsigned(i_rgb(23 downto 16)),i_g=>unsigned(i_rgb(15 downto 8)),i_b=>unsigned(i_rgb(7 downto 0)),i_hs=>i_hs,i_vs=>i_vs,i_fl=>i_fl,i_de=>i_de,i_ce=>i_ce,i_clk=>i_clk,
  std_logic_vector(o_r)=>o_rgb(23 downto 16),std_logic_vector(o_g)=>o_rgb(15 downto 8),std_logic_vector(o_b)=>o_rgb(7 downto 0),o_hs=>o_hs,o_vs=>o_vs,o_de=>o_de,o_vbl=>o_vbl,o_brd=>o_brd,o_ce=>'1',o_clk=>o_clk,
  pal1_dr=>open,pal2_dr=>open,o_lltune=>open,i_hdmax=>open,i_vdmax=>open,run=>'1',freeze=>'0',mode=>unsigned(mode),
  htotal=>n(htotal),hsstart=>n(hsstart),hsend=>n(hsend),hdisp=>n(hdisp),hmin=>n(hmin),hmax=>n(hmax),vtotal=>n(vtotal),vsstart=>n(vsstart),vsend=>n(vsend),vdisp=>n(vdisp),vmin=>n(vmin),vmax=>n(vmax),
  format=>unsigned(fmt),poly_clk=>poly_clk,poly_dw=>unsigned(poly_dw),poly_a=>unsigned(poly_a),poly_wr=>poly_wr,
  avl_clk=>avl_clk,avl_waitrequest=>avl_wait,avl_readdata=>avl_rd,avl_readdatavalid=>avl_rdv,avl_burstcount=>avl_bc,avl_writedata=>avl_wd,avl_address=>avl_a,avl_write=>avl_we,avl_read=>avl_re,avl_byteenable=>avl_be,reset_na=>reset_na);
end;
