#!/usr/bin/env bash
#  tools/CreateMSXpack/test_nextor_synth.sh -- the MEGA_FLASH_ROM record of the FW packs.
#    S1: no MegaFlashROM image in the store: both builders make one from the official Nextor
#        kernels in Nextor/ (8 MB FFh, kernel at 0x700000): CART_FW_EN carries ea48fb3d...,
#        CART_FW_EN_2slot carries b603e89e...
#    S2: a genuine image (411c6d8c...) and the user's own 2-slot image (95cfb188...) are in the
#        store: they are used, not the synthesized ones.
#  Page download == createMSXpack.py output byte for byte in every case.  No ROM store needed:
#  stand-ins start "FAKE:<sha1>" and both sides read that marker (the Python in scratch copies).
#  Needs node + playwright-core (NODE_PATH) and a Chromium ($CHROME).
set -eu
SRC=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/nextor.XXXXXX")
export T
cd "$T"
mk() {   # mk <dir> <name> <sha1> [size]
  python3 -c "
import sys; b=bytearray(b'FAKE:'+sys.argv[3].encode()); n=int(sys.argv[4]); b+=bytes((i*7)&255 for i in range(n-len(b)))
open(sys.argv[1]+'/'+sys.argv[2],'wb').write(b)" "$1" "$2" "$3" "${4:-16384}"
}
for s in S1 S2; do
  mkdir -p $s/rom $s/page $s/py/ROM $s/py/Computer
  mk $s/rom FM_PAC_EN.ROM 6996489fcec52934b8beed87643cc33d02ecc301
  mk $s/rom GM2.ROM       5c00f9e3a48411e08fac89b1dfdd2a6e95853919
  mk $s/rom VY010.ROM     8924e3e11eb1c8c1edcb7efa63c26d2bdc142473
  mk $s/rom yrw801.rom    32760893ce06dbe3930627755ba065cc3d8ec6ca
  mk $s/rom mu-pack.rom   e88ca790ab58e7709cd99cbbb23ff7d33631b71f
done
mk S2/rom mfrsd_nextor214.rom       411c6d8cb5c9085f4ab405d0f16f16706f30d77f 65536
mk S2/rom mfrsd_2slot_nextor214.rom 95cfb1886ea62a938fa4c9537e763490816ba266 65536
PACKS="CART_FW_EN CART_FW_EN_2slot"
for s in S1 S2; do
  cp -r "$SRC/Extension" "$SRC/Nextor" "$SRC/createMSXpack.py" $s/py/
  cp $s/rom/* $s/py/ROM/
  python3 - $s/py/createMSXpack.py <<'EOF'
import sys
p=sys.argv[1]; t=open(p).read()
o='''        return hashlib.sha1(f.read()).hexdigest()'''
n='''        d = f.read()
        return d[5:45].decode() if d[:5] == b'FAKE:' else hashlib.sha1(d).hexdigest()'''
assert t.count(o)==1; open(p,'w').write(t.replace(o,n))
EOF
  ( cd $s/py && python3 createMSXpack.py > py.log 2>&1 ) || true
  node "$SRC/test_nextor_synth.js" "$SRC/packbuilder.html" "$T/$s/rom" "$T/$s/page" $PACKS | tee $s/page.log
done
ok=1
mfr() {  # the MEGA_FLASH_ROM record's sha1 in a pack
  python3 - "$1" <<'EOF'
import sys,hashlib
d=open(sys.argv[1],'rb').read(); i=0
while i+16<=len(d) and d[i:i+3]==b'MSX':
    u=(d[i+5]<<8)|d[i+6]; body=d[i+16:i+16+u*16384]
    if d[i+4]==5:
        print(body[5:45].decode() if body[:5]==b'FAKE:' else hashlib.sha1(body).hexdigest())
    i+=16+u*16384
EOF
}
want() { case "$1/$2" in
  S1/CART_FW_EN) echo ea48fb3d4f73a9046bfe82a3c94d738b6a903b4e ;;
  S1/CART_FW_EN_2slot) echo b603e89ecec2896a4d4e1a32278e26b9d5f2ceee ;;
  S2/CART_FW_EN) echo 411c6d8cb5c9085f4ab405d0f16f16706f30d77f ;;
  S2/CART_FW_EN_2slot) echo 95cfb1886ea62a938fa4c9537e763490816ba266 ;; esac; }
for s in S1 S2; do
  grep -q '^page errors: 0' $s/page.log || { echo "FAIL $s: page errors"; ok=0; }
  for k in $PACKS; do
    [ -f $s/page/$k.MSX ] || { echo "FAIL $s $k: the page offered no download"; ok=0; continue; }
    cmp -s $s/page/$k.MSX $s/py/MSX/$k.MSX && r="page == Python" || { r="page != Python"; ok=0; }
    got=$(mfr $s/page/$k.MSX); w=$(want $s $k)
    [ "$got" = "$w" ] && v=ok || { v=BAD; ok=0; }
    echo "$s $k: $r, MEGA_FLASH_ROM ${got:0:8} (want ${w:0:8}) $v"
  done
done
[ $ok = 1 ] && echo "RESULT PASS: Nextor synthesis" || { echo "RESULT FAIL: Nextor synthesis"; exit 1; }
