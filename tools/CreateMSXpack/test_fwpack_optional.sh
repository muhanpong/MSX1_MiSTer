#!/usr/bin/env bash
#  tools/CreateMSXpack/test_fwpack_optional.sh -- the optional FW record (Y8960_BIOS,
#  optional="true") in the page and in createMSXpack.py, on the FW pack CART_FW_EN.
#  No ROM store needed: every stand-in starts "FAKE:<sha1>" and both sides are patched (in
#  scratch copies) to read that marker as its hash.  Needs node + playwright-core
#  (NODE_PATH) and a Chromium ($CHROME), like test_packbuilder.sh.
#    case A: the six ROMs, no BIOS   -> the pack builds, without the Y8960_BIOS record
#    case B: + the BIOS              -> the pack builds, with it
#  Also prints the page's counters after each upload.
set -eu
SRC=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/fwopt.XXXXXX")
export T
cd "$T"
mkdir -p romA romB pyA pyB
python3 - <<'EOF'
import os
import os; T=os.environ['T']
fakes={'FM_PAC_EN.ROM':'6996489fcec52934b8beed87643cc33d02ecc301','GM2.ROM':'5c00f9e3a48411e08fac89b1dfdd2a6e95853919',
       'VY010.ROM':'8924e3e11eb1c8c1edcb7efa63c26d2bdc142473','mfrsd_nextor214.rom':'411c6d8cb5c9085f4ab405d0f16f16706f30d77f',
       'yrw801.rom':'32760893ce06dbe3930627755ba065cc3d8ec6ca','mu-pack.rom':'e88ca790ab58e7709cd99cbbb23ff7d33631b71f'}
for d in ('romA','romB'):
    for n,h in fakes.items():
        b=bytearray(b'FAKE:'+h.encode()); b+=bytes((i*7+len(n))&255 for i in range(0x4000-len(b)))
        open(f'{T}/{d}/{n}','wb').write(b)
EOF
python3 -c "
import os; T=os.environ['T']; b=bytearray(b'FAKE:f8cea4f2e139d0cd98733c40ad52b080986de04d'); b+=bytes(0x20000-len(b))
open(T+'/romB/y8960bas.rom','wb').write(b)"
#  the Python side, in scratch copies, hashing patched to read the marker
for c in A B; do
  mkdir -p py$c/ROM
  cp -r "$SRC/Extension" "$SRC/Nextor" "$SRC/createMSXpack.py" py$c/
  mkdir -p py$c/Computer
  cp rom$c/* py$c/ROM/
  python3 - py$c/createMSXpack.py <<'EOF'
import sys
p=sys.argv[1]; t=open(p).read()
o='''        return hashlib.sha1(f.read()).hexdigest()'''
n='''        d = f.read()
        return d[5:45].decode() if d[:5] == b'FAKE:' else hashlib.sha1(d).hexdigest()'''
assert t.count(o)==1; open(p,'w').write(t.replace(o,n))
EOF
  ( cd py$c && python3 createMSXpack.py > py.log 2>&1 ) || true
  ls -la py$c/MSX/CART_FW_EN.MSX 2>/dev/null || echo "py$c: no CART_FW_EN.MSX"
done
node "$SRC/test_fwpack_optional.js" "$SRC/packbuilder.html" | tee page.log
for c in A B; do
  printf "case $c: page vs Python: "; cmp page$c.MSX py$c/MSX/CART_FW_EN.MSX && echo identical
  python3 - page$c.MSX <<'EOF'
import sys
d=open(sys.argv[1],'rb').read(); i=0; recs=[]
while i+16<=len(d) and d[i:i+3]==b'MSX':
    typ=d[i+4]; units=(d[i+5]<<8)|d[i+6]; recs.append((typ,units*16)); i+=16+units*16384
print('   records (type, KB):', recs, '| bytes', len(d), '| parsed to', i)
EOF
done
ok=1
grep -q '^6 ROMs .*row partial' page.log || { echo "FAIL: without the BIOS the FW pack is not 'partial'"; ok=0; }
grep -q '^+ BIOS .*row ready' page.log || { echo "FAIL: with the BIOS the FW pack is not 'ready'"; ok=0; }
grep -q '^page errors: 0' page.log || { echo "FAIL: page errors"; ok=0; }
for c in A B; do cmp -s page$c.MSX py$c/MSX/CART_FW_EN.MSX || { echo "FAIL: case $c differs"; ok=0; }; done
python3 - pageA.MSX pageB.MSX <<'EOF2' || ok=0
import sys
def recs(f):
    d=open(f,'rb').read(); i=0; r=[]
    while i+16<=len(d) and d[i:i+3]==b'MSX':
        u=(d[i+5]<<8)|d[i+6]; r.append(d[i+4]); i+=16+u*16384
    return r
a,b=recs(sys.argv[1]),recs(sys.argv[2])
assert 10 not in a and b.count(10)==1, (a,b)
EOF2
[ $ok = 1 ] && echo "RESULT PASS: optional FW record" || { echo "RESULT FAIL: optional FW record"; exit 1; }
