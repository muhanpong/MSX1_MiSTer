--  sim/run_rtc.sh: the clock of rtl/peripheral/rtc.vhd as a program sees it (OUT (B4h) /
--  OUT (B5h) / IN (B5h)).  Expected values: the RP5C01 as openMSX has it (RP5C01.cc).
library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;
entity tb_rtc is end;
architecture a of tb_rtc is
    signal clk, reset, ce, req, wrt : std_logic := '0';
    signal adr      : std_logic_vector(15 downto 0) := x"00B4";
    signal dbi, dbo : std_logic_vector(7 downto 0) := (others => '0');
    signal nvi      : std_logic_vector(7 downto 0);
    signal ack, md  : std_logic;
    signal stop     : boolean := false;
begin
    clk <= not clk after 5 ns when not stop else '0';
    u : entity work.rtc port map(
        clk21m => clk, reset => reset, setup => '0', rt => (others => '0'), clkena => ce,
        req => req, ack => ack, wrt => wrt, adr => adr, dbi => dbi, dbo => dbo,
        nv_adr => "000000", nv_we => '0', nv_dbo => x"00", nv_dbi => nvi, mem_dirty => md);
    process
        variable bad : integer := 0;
        variable v   : integer;
        procedure outp(p, d : integer) is begin
            wait until rising_edge(clk);
            adr <= std_logic_vector(to_unsigned(16#B4# + p, 16)); dbo <= std_logic_vector(to_unsigned(d, 8));
            req <= '1'; wrt <= '1';
            wait until rising_edge(clk); req <= '0'; wrt <= '0'; wait until rising_edge(clk);
        end;
        procedure w(r, d : integer) is begin outp(0, r); outp(1, d); end;
        procedure r(rg : integer) is begin
            outp(0, rg); adr <= x"00B5"; req <= '1';
            wait until rising_edge(clk); wait until falling_edge(clk);
            v := to_integer(unsigned(dbi(3 downto 0)));
            wait until rising_edge(clk); req <= '0'; wait until rising_edge(clk);
        end;
        procedure tick(n : integer) is begin        -- n tenths of a second
            for i in 1 to n loop
                wait until rising_edge(clk); ce <= '1'; wait until rising_edge(clk); ce <= '0';
            end loop;
            wait until rising_edge(clk);
        end;
        procedure chk(n : string; want : integer) is begin
            if v = want then report "ok    " & n & " = " & integer'image(v);
            else report "BAD   " & n & " = " & integer'image(v) & ", want " & integer'image(want); bad := bad + 1; end if;
        end;
        --  1 s after <hh hl>:59:59 on day 15 (weekday 5): the hour and the date
        procedure hour(n : string; m24, hh, hl, eh, el, eday, ewee : integer) is begin
            w(13, 9); w(10, m24); w(13, 0);         -- block 1: 12 / 24 hours; block 0, clock stopped
            w(0, 9); w(1, 5); w(2, 9); w(3, 5); w(4, hl); w(5, hh); w(6, 5); w(7, 5); w(8, 1); w(9, 2); w(10, 1); w(11, 6); w(12, 4);
            w(15, 2); w(13, 8); tick(10);
            r(5); chk(n & ": hour, tens", eh);  r(4); chk(n & ": hour, units", el);
            r(7); chk(n & ": day, units", eday); r(6); chk(n & ": weekday", ewee);
        end;
        type nib is array(0 to 12) of integer;
        constant alm : nib := (0, 0, 15, 7, 15, 3, 7, 15, 3, 0, 1, 3, 0);      -- RP5C01.cc mask[ALARM_BLOCK]
    begin
        reset <= '1'; for i in 1 to 4 loop wait until rising_edge(clk); end loop; reset <= '0';
        hour("24 h, 11 -> 12",      1, 1, 1,  1, 2, 5, 5);
        hour("24 h, 23 -> 00",      1, 2, 3,  0, 0, 6, 6);
        hour("12 h, 11 AM -> 0 PM", 0, 1, 1,  2, 0, 5, 5);
        hour("12 h, 11 PM -> 0 AM", 0, 3, 1,  0, 0, 6, 6);
        --  CR (register 15 bit 1) half a second into a second, from every block
        for b in 0 to 3 loop
            w(13, 9); w(15, 2); w(13, 8); w(0, 0);
            w(13, 9); w(15, 2); w(13, 8); tick(5);
            w(13, 8 + b); w(15, 2); w(13, 8); tick(6);
            r(0); chk("CR in block " & integer'image(b) & ": seconds after 0.6 s", 0);
            tick(4); r(0); chk("CR in block " & integer'image(b) & ": seconds after 1.0 s", 1);
        end loop;
        --  block 1 reads back: 12 / 24 hours and the alarm
        w(13, 9); w(10, 0); r(10); chk("12/24 register, 0 written", 0);
        for i in 0 to 12 loop w(i, 15); end loop;
        for i in 0 to 12 loop r(i); chk("block 1 register " & integer'image(i) & ", F written", alm(i)); end loop;
        if bad = 0 then report "RESULT PASS"; else report "RESULT FAIL (" & integer'image(bad) & " bad)"; end if;
        stop <= true; wait;
    end process;
end;
