# V9990 against the clock-exact model

    sim/v9990/run.sh all 3        # everything; about 40 minutes on 4 cores
    sim/v9990/run.sh end          # only what a command leaves behind (about 3 minutes)

The suite is the one of rampa069/v9990 (`sim/`, commit 36170c5): a cocotb bench and a Python
model of the chip.  It is fetched by `run.sh` and not copied here, because `sim/` has no licence
note.  Ours are:

- `suite.patch`: brings the model to what openMSX measured on a real V9990 since November 2026
  (its `doc/internal/v9990-cmdend`, `v9990-p1-wm`, `v9990-hirq`, `v9990-overscan-hirq`,
  `v9990-sdasdb`), adds command sequences, scenes and line-interrupt cases for it, and lets the
  suite run on GHDL.  `zz_finish` is the last test of every part: GHDL runs on for ever after
  a test that ends at a clock edge, as the display and timing ones do.
- `test_v9990_end.py`: after every one of 64 random commands per mode, SX, SY, DX, DY, NX, NY and
  the P1 output register inside the RTL equal the model's, and at the end all 512 KB of VRAM;
  LMCM in 16 bpp; a command written while another one runs.

The patched model was compared with an openMSX that has these measurements
(`V9990_OPENMSX=1 V9990_OPENMSX_BIN=...  pytest sim/test_v9990_model_openmsx.py`).

GHDL with the LLVM back end is about 1.7 times as fast here as the mcode one.
