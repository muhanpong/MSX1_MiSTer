#!/usr/bin/env bash
#  tools/CreateMSXpack/test_fwpack_all.sh -- every FW pack (Extension/CART_FW_*.xml) in every
#  case, page against createMSXpack.py, and every record against the core.
#    full     every ROM present (each record's first SHA-1)
#    noopt    the optional Y8960 BIOS missing: the pack is built without that record
#    altmfr   only the second MegaFlashROM image of each 1-slot pack (1621f623): it is used
#    miss_<rom>  one required ROM missing: the packs that list it are not built, by either builder
#  For every case and pack: both builders build it or both do not; built, the two files are
#  byte for byte the same; the records are the expected ones in XML order; every record's
#  data ID is one rtl/peripheral/slots/memory_upload.sv reads (rtl/package.sv data_ID_t).
#  Stand-ins start "FAKE:<sha1>"; both sides read that marker (the Python in scratch copies).
#  Needs node + playwright-core (NODE_PATH) and a Chromium ($CHROME).
set -u
SRC=$(cd "$(dirname "$0")" && pwd)
RTL=$SRC/../../rtl
T=$(mktemp -d "${TMPDIR:-/tmp}/fwall.XXXXXX")
cd "$T"
PACKS="CART_FW_EN CART_FW_EN_2slot CART_FW_JP CART_FW_JP_2slot"
#  name sha1 size (the first SHA-1 of each record; sizes as the real files)
ROMS="FM_PAC_EN.ROM:6996489fcec52934b8beed87643cc33d02ecc301:65536
FM_PAC.ROM:9d789166e3caf28e4742fe933d962e99618c633d:65536
GM2.ROM:5c00f9e3a48411e08fac89b1dfdd2a6e95853919:131072
VY010.ROM:8924e3e11eb1c8c1edcb7efa63c26d2bdc142473:16384
mfrsd_nextor214.rom:411c6d8cb5c9085f4ab405d0f16f16706f30d77f:65536
mfrsd_2slot_nextor214.rom:95cfb1886ea62a938fa4c9537e763490816ba266:65536
yrw801.rom:32760893ce06dbe3930627755ba065cc3d8ec6ca:2097152
mu-pack.rom:e88ca790ab58e7709cd99cbbb23ff7d33631b71f:65536
y8960bas.rom:f8cea4f2e139d0cd98733c40ad52b080986de04d:131072"
mk() {   # mk <dir> <name> <sha1> <size>
  python3 -c "
import sys; b=bytearray(b'FAKE:'+sys.argv[3].encode()); n=int(sys.argv[4]); b+=bytes((i*7+len(sys.argv[2]))&255 for i in range(n-len(b)))
open(sys.argv[1]+'/'+sys.argv[2],'wb').write(b)" "$1" "$2" "$3" "$4"
}
#  the data IDs the core reads (memory_upload.sv), by name
IDS=$(python3 - "$RTL/package.sv" "$RTL/peripheral/slots/memory_upload.sv" <<'EOF'
import sys,re
pkg=open(sys.argv[1]).read(); up=open(sys.argv[2]).read()
names=re.search(r'typedef enum logic \[3:0\] \{([^}]*)\} data_ID_t', pkg).group(1).replace(' ','').split(',')
print(' '.join(str(i) for i,n in enumerate(names) if re.search(r'\b'+n+r'\b', up)))
EOF
)
echo "data IDs the core reads: $IDS"
setup() {   # setup <case>; ROMs: all, then the case's change
  local c=$1; mkdir -p $c/rom $c/page $c/py/ROM $c/py/Computer || exit 2
  echo "$ROMS" | while IFS=: read n h s; do mk $c/rom "$n" "$h" "$s"; done
  case $c in
    noopt)  rm $c/rom/y8960bas.rom ;;
    altmfr) rm $c/rom/mfrsd_nextor214.rom; mk $c/rom mfrsd_v12.rom 1621f623b834dc57cb2983f30b36bcc3ac56cafd 65536 ;;
    miss_*) rm "$c/rom/${c#miss_}" ;;
  esac
  cp -r "$SRC/Extension" "$SRC/Nextor" "$SRC/createMSXpack.py" $c/py/
  cp $c/rom/* $c/py/ROM/
  [ "$(ls $c/rom | wc -l)" -ge 8 ] || { echo "SETUP FAIL $c: $(ls $c/rom)"; exit 2; }
  python3 - $c/py/createMSXpack.py <<'EOF' || exit 2
import sys
p=sys.argv[1]; t=open(p).read()
o='''        return hashlib.sha1(f.read()).hexdigest()'''
n='''        d = f.read()
        return d[5:45].decode() if d[:5] == b'FAKE:' else hashlib.sha1(d).hexdigest()'''
assert t.count(o)==1; open(p,'w').write(t.replace(o,n))
EOF
}
recs() {   # recs <pack file>: "id:sha1-or-hash8 ..." in file order
  python3 - "$1" <<'EOF'
import sys,hashlib
d=open(sys.argv[1],'rb').read(); i=0; out=[]
while i+16<=len(d) and d[i:i+3]==b'MSX':
    u=(d[i+5]<<8)|d[i+6]; body=d[i+16:i+16+u*16384]
    h=body[5:45].decode() if body[:5]==b'FAKE:' else hashlib.sha1(body).hexdigest()
    out.append(f"{d[i+4]}:{h[:8]}"); i+=16+u*16384
print(' '.join(out), 'TAIL' if i!=len(d) else '')
EOF
}
#  expected records per case: the XML order; first SHA-1 unless the case says otherwise
want() {   # want <case> <pack>
  python3 - "$SRC/Extension/$2.xml" "$1" <<'EOF'
import sys,re
x=open(sys.argv[1]).read(); case=sys.argv[2]
ids={"FDC":3,"FM_PAC":4,"MEGA_FLASH_ROM":5,"GM2":6,"MOONSOUND":8,"MU_PACK":9,"Y8960_BIOS":10}
fn={"FM_PAC_EN.ROM","FM_PAC.ROM","GM2.ROM","VY010.ROM","yrw801.rom","mu-pack.rom","y8960bas.rom"}
out=[]
for m in re.finditer(r'<fw name="(\w+)"([^>]*)>(.*?)</fw>', x, re.S):
    name,attr,body=m.groups(); opt='optional="true"' in attr
    files=re.findall(r'<filename>([^<]*)</filename>',body); shas=re.findall(r'<SHA1>([0-9a-f]{40})</SHA1>',body)
    miss=case[5:] if case.startswith('miss_') else None
    if miss in files and not opt: print('NONE'); sys.exit()
    if case=='noopt' and opt: continue
    if miss in files and opt: continue
    sha=shas[0]
    if name=="MEGA_FLASH_ROM" and case=="altmfr" and "1621f623b834dc57cb2983f30b36bcc3ac56cafd" in shas: sha="1621f623b834dc57cb2983f30b36bcc3ac56cafd"
    out.append(f"{ids[name]}:{sha[:8]}")
print(' '.join(out))
EOF
}
#  MUT=1: negative control, a page that treats the optional record as required -- must FAIL
PAGE=$SRC/packbuilder.html
if [ "${MUT:-}" = 1 ]; then
  sed 's/if(!got \&\& fw.o) continue;/if(false) continue;/' "$SRC/packbuilder.html" > "$T/packbuilder_mut.html"
  cmp -s "$T/packbuilder_mut.html" "$SRC/packbuilder.html" && { echo "mutant: no change"; exit 2; }
  PAGE=$T/packbuilder_mut.html
fi
CASES="full noopt altmfr miss_FM_PAC_EN.ROM miss_FM_PAC.ROM miss_GM2.ROM miss_VY010.ROM miss_yrw801.rom miss_mu-pack.rom"
ok=1; n=0
for c in $CASES; do
  setup $c
  ( cd $c/py && python3 createMSXpack.py > py.log 2>&1 ) || true
  node "$SRC/test_nextor_synth.js" "$PAGE" "$T/$c/rom" "$T/$c/page" $PACKS > $c/page.log 2>&1
  grep -q '^page errors: 0' $c/page.log || { echo "FAIL $c: page errors: $(grep 'page errors' $c/page.log)"; ok=0; }
  for k in $PACKS; do
    n=$((n+1)); w=$(want $c $k); pg=$c/page/$k.MSX; py=$c/py/MSX/$k.MSX
    if [ "$w" = NONE ]; then
      if [ -f $pg ] || [ -f $py ]; then echo "FAIL $c $k: built (page $([ -f $pg ] && echo yes || echo no), py $([ -f $py ] && echo yes || echo no)), want not built"; ok=0
      else echo "ok   $c $k: not built by either"; fi
      continue
    fi
    [ -f $pg ] && [ -f $py ] || { echo "FAIL $c $k: page $([ -f $pg ] && echo yes || echo no), py $([ -f $py ] && echo yes || echo no)"; ok=0; continue; }
    cmp -s $pg $py || { echo "FAIL $c $k: page != Python"; ok=0; continue; }
    got=$(recs $pg)
    #  the synthesized MFRSD images carry real hashes; compare their first 8 hex digits too
    [ "$got" = "$w " ] || [ "$got" = "$w" ] || { echo "FAIL $c $k: records $got (want $w)"; ok=0; continue; }
    bad=""; for r in $got; do id=${r%%:*}; case " $IDS " in *" $id "*) ;; *) bad="$bad $id";; esac; done
    [ -z "$bad" ] || { echo "FAIL $c $k: data ID(s)$bad not read by the core"; ok=0; continue; }
    echo "ok   $c $k: page == Python, $got"
  done
done
echo "$n pack builds checked"
[ $ok = 1 ] && echo "RESULT PASS: every FW pack" || { echo "RESULT FAIL: FW packs ($T)"; exit 1; }
