//  Every machine and firmware pack, page against createMSXpack.py, with made-up ROMs -- the ROM
//  store on a developer's machine rarely has them all, and test_packbuilder.sh can only compare
//  the packs it can build.  A ROM's bytes come from its SHA-1 string (the same rule on both
//  sides), so a pack differs as soon as one side takes another ROM, order, size or record.
//    node test_allpacks_synth.js [page.html]      needs playwright-core, Chromium, python3
//  Negative control: PAGE_EDIT='from=>to' changes the page's text first; the result must be FAIL.
const fs = require('fs'), path = require('path'), os = require('os'), { spawnSync } = require('child_process');
const { chromium } = require('playwright-core');
const page_html = process.argv[2] || path.join(__dirname, 'packbuilder.html');
function chrome() {
  if (process.env.CHROME) return process.env.CHROME;
  const base = path.join(os.homedir(), '.cache', 'ms-playwright');
  for (const d of fs.readdirSync(base).filter(d => d.startsWith('chromium_headless_shell-')).sort().reverse()) {
    const p = path.join(base, d, 'chrome-headless-shell-linux64', 'chrome-headless-shell');
    if (fs.existsSync(p)) return p;
  }
  throw new Error('no Chromium: set $CHROME');
}
const PY = `
import glob, hashlib, io, json, os, sys, tempfile, xml.etree.ElementTree as ET
src = open('createMSXpack.py', encoding='utf-8').read()
g = {'__name__': 'x', 'filename': '?'}
exec(src[:src.index('# Traverse the XML directory')], g)
tmp = tempfile.mkdtemp()
class Store(dict):                          # any SHA-1 is in the store
    def __contains__(s, h): return True
    def __missing__(s, h):
        k = h.lower().encode(); p = os.path.join(tmp, h.lower())
        open(p, 'wb').write((hashlib.sha1(k).digest() * 2000)[:32768 + k[0] % 3 * 1000]); s[h] = p; return p
g['rom_hashes'] = Store()
out = {}
for f in sorted(glob.glob('Computer/*/*.xml') + glob.glob('Extension/*.xml')):
    r = ET.parse(f).getroot(); p = os.path.join(tmp, 'pack')
    if r.tag not in ('msxConfig', 'fwConfig'): continue
    e = io.StringIO(); so, sys.stdout = sys.stdout, e
    try: bad = (g['createMSXpack'] if r.tag == 'msxConfig' else g['createFWpack'])(r, open(p, 'wb'))
    finally: sys.stdout = so
    d = open(p, 'rb').read()
    out[os.path.basename(f)[:-4]] = 'error ' + e.getvalue() if bad else [len(d), hashlib.sha1(d).hexdigest()]
print(json.dumps(out))
`;
(async () => {
  const r = spawnSync('python3', ['-B', '-c', PY], { cwd: __dirname, encoding: 'utf8', maxBuffer: 1 << 26 });
  if (r.status) { console.log(r.stderr); console.log('ALLPACKS RESULT FAIL (python)'); process.exit(1); }
  const py = JSON.parse(r.stdout);
  let html = fs.readFileSync(page_html, 'utf8');
  if (process.env.PAGE_EDIT) {
    const [a, b] = process.env.PAGE_EDIT.split('=>');
    if (!html.includes(a)) { console.log('PAGE_EDIT: text not found'); process.exit(2); }
    html = html.replace(a, b);
  }
  const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'allpacks-')), 'p.html'); fs.writeFileSync(f, html);
  const br = await chromium.launch({ executablePath: chrome() }), p = await br.newPage();
  await p.goto('file://' + f);
  const js = await p.evaluate(async () => {
    const hex = u => [...u].map(x => x.toString(16).padStart(2, '0')).join('');
    const sha = b => { const h = sha1js(b); return typeof h === 'string' ? h : hex(h); };
    const rom = async h => {
      const k = new TextEncoder().encode(h), d = sha(k).match(/../g).map(x => parseInt(x, 16));
      const u = new Uint8Array(Math.min(40000, 32768 + k[0] % 3 * 1000));
      for (let i = 0; i < u.length; i++) u[i] = d[i % 20];
      return u;
    };
    const out = {};
    for (const m of DATA.machines) {
      try { const b = await (m.kind === 'fw' ? buildFW : buildMSX)(m, rom); out[m.name] = [b.length, sha(b)]; }
      catch (e) { out[m.name] = 'error ' + e; }
    }
    return out;
  });
  await br.close();
  const names = [...new Set([...Object.keys(py), ...Object.keys(js)])];
  const bad = names.filter(n => !Array.isArray(py[n]) || JSON.stringify(py[n]) !== JSON.stringify(js[n]));
  bad.slice(0, 5).forEach(n => console.log(`DIFFERENT ${n}: python ${py[n]}  page ${js[n]}`));
  console.log(`${names.length} packs, ${names.length - bad.length} identical`);
  console.log('ALLPACKS RESULT ' + (bad.length === 0 && names.length > 90 ? 'PASS' : 'FAIL'));
  process.exit(bad.length === 0 && names.length > 90 ? 0 : 1);
})();
