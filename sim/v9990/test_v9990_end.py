"""What a command leaves behind, looked at inside: after every command of
v9990_sequences.end_commands the parameter registers of the engine, its P1
output register, BX and the status bits equal the model's, and at the end the
whole VRAM; LMCM in 16 bpp; a command written while another one runs."""

import os
import random

import cocotb
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

import v9990_model as vm
import v9990_sequences as seq
from test_v9990_model_openmsx import TIMING_BITS
from v9990_driver import CAPTURE_DIR, V9990

GAP = 24
SEED = int(os.environ.get("V9990_SEED", "1"))
HALF = 1 << 18


class Pair:
    """The RTL and the model side by side, on the same random VRAM."""

    def __init__(self, dut):
        self.dut, self.v = dut, V9990(dut)
        self.m = vm.V9990()

    async def start(self, mode):
        dut = self.dut
        await self.v.reset()
        self.v.gap = GAP
        self.m.vram[:] = random.Random(SEED).randbytes(2 * HALF)
        with open(CAPTURE_DIR / "vram.hex", "w") as f:
            f.write("".join(f"{self.m.vram[w + HALF]:02X}{self.m.vram[w]:02X}\n" for w in range(HALF)))
        await FallingEdge(dut.clk_o)
        dut.load_i.value = 1
        await RisingEdge(dut.loading_o)
        await FallingEdge(dut.loading_o)
        dut.load_i.value = 0
        r6, r13 = seq.CMD_MODES[mode]
        await self.run(seq.set_regs(6, [r6]) + seq.set_regs(13, [r13]))
        await ClockCycles(dut.clk_o, 3000)

    async def run(self, ops):
        reads = await self.v.run(ops)
        exp = []
        for op in ops:
            if op[0] == "out":
                self.m.write(op[1], op[2])
            elif op[0] in ("block", "tr_out_p"):
                for x in op[-1]:
                    self.m.write(op[1], x)
            elif op[0] == "in":
                exp.append((op[1], self.m.read(op[1])))
            elif op[0] == "tr_in_p":
                exp += [(op[1], self.m.read(op[1])) for _ in range(op[3])]
        assert len(reads) == len(exp)
        for k, (got, (port, e)) in enumerate(zip(reads, exp)):
            mask = 0xFF & ~TIMING_BITS.get(port, 0)
            assert got & mask == e & mask, f"read {k} port {port:02x}: RTL {got:02x} model {e:02x}"

    def compare(self, what):
        c, m = self.dut.inst_core.inst_cmd, self.m.cmd
        for r, bits in (("SX", 0x7FF), ("SY", 0xFFF), ("DX", 0x7FF), ("DY", 0xFFF), ("NX", 0xFFF), ("NY", 0xFFF)):
            got, exp = int(getattr(c, r).value) & bits, getattr(m, r) & bits
            assert got == exp, f"{what}: {r} RTL {got:03x} model {exp:03x}"
        assert int(c.latch.value) == m.latch, f"{what}: output register RTL {int(c.latch.value):04x} model {m.latch:04x}"

    def vram(self, words=range(HALF)):
        """The words that differ between the RTL and the model."""
        lo, hi, v = self.dut.inst_vram.ram_lo, self.dut.inst_vram.ram_hi, self.m.vram
        bad = [a for a in words if int(lo[a].value) != v[a] or int(hi[a].value) != v[a + HALF]]
        assert not bad, f"{len(bad)} VRAM words differ, first {bad[0]:05x}: RTL {int(lo[bad[0]].value):02x} " \
                        f"{int(hi[bad[0]].value):02x} model {v[bad[0]]:02x} {v[bad[0] + HALF]:02x}"


def end_test(mode):
    async def run(dut):
        p = Pair(dut)
        await p.start(mode)
        for k, ops in enumerate(seq.end_commands(mode, 7000 + 100 * SEED + len(mode) * 7 + ord(mode[1]), 64)):
            try:
                await p.run(ops)
            except AssertionError as e:
                raise AssertionError(f"{mode} command {k} {ops}: {e}") from None
            p.compare(f"{mode} command {k} {ops}")
        p.vram()
    run.__name__ = run.__qualname__ = f"end_{mode}"
    return cocotb.test()(run)


for _m in seq.CMD_MODES:
    globals()[f"end_{_m}"] = end_test(_m)


@cocotb.test()
async def lmcm16(dut):
    """LMCM in 16 bpp (not in openMSX): the low byte of each pixel, then the
    high one, and the end after the last."""
    p = Pair(dut)
    await p.start("b16")
    for nx, ny, arg in ((5, 3, 0), (1, 1, 0), (4, 2, seq.DIX_ | seq.DIY_)):
        await p.run(seq.cmd(seq.LMCM, sx=30, sy=9, dx=77, nx=nx, ny=ny, arg=arg)
                    + [("tr_in_p", seq.CMD, seq.STAT, 2 * nx * ny)] + seq.WAIT_CE + seq._bx())
        p.compare(f"LMCM {nx}x{ny}")


@cocotb.test()
async def restart(dut):
    """STOP or another command written while one runs, at every phase of its
    loop: the new one runs whole, the old one leaves the VRAM port alone."""
    p = Pair(dut)
    await p.start("b4")
    c = dut.inst_core.inst_cmd
    old = seq.set_regs(32, [0, 0, 0, 0, 0, 0, 200, 0, 200, 0, 30, 0, 0, 0x0C, 0xFF, 0xFF, 0x33, 0x33, 0x55, 0x55])
    rows = range(200 * 128, 240 * 128)                  # what the old one can draw (words of B1 4 bpp)
    for k in range(60):
        op = (seq.LMMV, seq.LMMM, seq.BMLX, seq.CMMM, seq.LINE, seq.SRCH)[k % 6]
        await p.v.run(old + seq.sel(52))
        await FallingEdge(dut.clk_o)
        await p.v.write_port(seq.RDATA, op << 4)
        await p.v.write_port(seq.RSEL, 52)
        await ClockCycles(dut.clk_o, k // 6)
        await p.v.write_port(seq.RDATA, seq.STOP << 4 if k % 2 else seq.ADVN << 4)
        for _ in range(100):
            if not int(await p.v.read_port(seq.STAT)) & 1:
                break
        else:
            raise AssertionError(f"command {op:x} not stopped")
        busy = 0
        for _ in range(40):
            await RisingEdge(dut.clk_o)
            busy += int(c.mreq.value)
        await Timer(1, "ns")                    # (GHDL only stops, after a failure, from a timer)
        assert busy == 0, f"command {op:x} stopped after {k // 6} clocks more: VRAM requests go on"
        # The next one as if nothing had been.
        full = seq.cmd(seq.LMMM, sx=20, sy=k, dx=40, dy=100 + k, nx=9, ny=1) + seq.WAIT_CE
        await p.v.run(full)
        for o in full:
            if o[0] == "out":
                p.m.write(o[1], o[2])
            elif o[0] == "block":
                for x in o[2]:
                    p.m.write(o[1], x)
    # Lines 0-99 never written, 100-159 by the full commands only.
    p.vram(range(0, 160 * 128))
