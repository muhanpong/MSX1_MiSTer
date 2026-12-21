# tools/env.sh -- sourced (not run) by the sim and tool scripts: where the tools and the scratch
# space are.  Every value can be set from outside.  The defaults find the project's original PC
# set-up when it is there (paths below, in this one place only) and fall back to the PATH and
# $TMPDIR anywhere else, so a fresh clone works with the tools on its PATH.
#
#   TOOLS_PREFIX  prepended to PATH; set it empty to use the PATH as it is
#                 (default: /home/linuxbrew/.linuxbrew/bin when that exists -- Verilator 5 there)
#   SCRATCH       big temporary output (default: /data/_claude/tmp when writable, else
#                 $TMPDIR, else /tmp).  A script's own OUT / output argument still wins.
#   SJASMPLUS     the Z80 assembler (default: sjasmplus on the PATH, else the original PC's copy)
#   Q             Quartus bin directory (default: where quartus_sh is on the PATH, else the
#                 original PC's Quartus Prime Lite 17.0)
#   MSX_PACK      a machine pack (.MSX) for sim/fullsys (default: the original PC's FS-A1GT
#                 2 MB pack when it exists; empty otherwise -- the script then asks for one)
#
# Safe under `set -u`.  Paths that do not exist are not used.  Set SJASMPLUS, Q or MSX_PACK to
# an empty value to say "there is none" (the scripts that need it then stop with a message);
# an empty SCRATCH falls back to the default.

_env_first() { local c; for c in "$@"; do if [ -n "$c" ] && [ -e "$c" ]; then printf '%s\n' "$c"; return 0; fi; done; return 0; }

if [ -z "${TOOLS_PREFIX+x}" ]; then
   TOOLS_PREFIX=$(_env_first /home/linuxbrew/.linuxbrew/bin)
fi
if [ -n "${TOOLS_PREFIX:-}" ]; then export PATH="$TOOLS_PREFIX:$PATH"; fi

if [ -z "${SCRATCH:-}" ]; then
   if [ -d /data/_claude/tmp ] && [ -w /data/_claude/tmp ]; then SCRATCH=/data/_claude/tmp
   else SCRATCH=${TMPDIR:-/tmp}; fi
fi
export SCRATCH

if [ -z "${SJASMPLUS+x}" ]; then
   SJASMPLUS=$(_env_first "$(command -v sjasmplus 2>/dev/null || true)" /home/sysop/data/knightmare/tools/sjasmplus)
fi
export SJASMPLUS

if [ -z "${Q+x}" ]; then
   _env_qs=$(command -v quartus_sh 2>/dev/null || true)
   Q=$(_env_first "${_env_qs%/*}" /home/sysop/data/intelFPGA_lite/17.0/quartus/bin)
   unset _env_qs
fi
export Q

if [ -z "${MSX_PACK+x}" ]; then
   MSX_PACK=$(_env_first /data/_claude/tmp/msx1-handoff/gt2mb.MSX)
fi
export MSX_PACK
