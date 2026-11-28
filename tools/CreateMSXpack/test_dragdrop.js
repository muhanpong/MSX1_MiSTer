//  Drag and drop on packbuilder.html: several files, several directories.
//    node test_dragdrop.js packbuilder.html      (NODE_PATH = playwright-core, CHROME = a Chromium)
//  A real OS drag cannot be scripted, so two halves:
//   1. files: a real DataTransfer with three Files in a real DragEvent, dropped on the
//      first-run area (#hero).  Chromium gives synthetic items no FileSystemEntry, so this is
//      the page's dataTransfer.files path, and the event wiring.
//   2. directories: the entry path a real drop takes (webkitGetAsEntry).  The drop event
//      carries a stand-in DataTransfer whose items are FileSystemEntry look-alikes: two
//      directories (one nested), loose files, a duplicate across directories, two files no
//      pack uses, and readEntries handing out two entries per call, as a real directory
//      reader hands out batches.  Dropped on #drop (the area after the first run).
//  Stand-in ROMs start "FAKE:<sha1>" and the page's sha1() is patched to read that.
const { chromium } = require('playwright-core');
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME });
  let fail = 0;
  const check = (what, got, want) => {
    const ok = JSON.stringify(got) === JSON.stringify(want);
    if (!ok) fail++;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}: ${JSON.stringify(got)}${ok ? '' : ' (want ' + JSON.stringify(want) + ')'}`);
  };
  const H = { 'FM_PAC_EN.ROM': '6996489fcec52934b8beed87643cc33d02ecc301', 'GM2.ROM': '5c00f9e3a48411e08fac89b1dfdd2a6e95853919',
              'VY010.ROM': '8924e3e11eb1c8c1edcb7efa63c26d2bdc142473', 'mfrsd_nextor214.rom': '411c6d8cb5c9085f4ab405d0f16f16706f30d77f',
              'yrw801.rom': '32760893ce06dbe3930627755ba065cc3d8ec6ca', 'mu-pack.rom': 'e88ca790ab58e7709cd99cbbb23ff7d33631b71f',
              'y8960bas.rom': 'f8cea4f2e139d0cd98733c40ad52b080986de04d' };
  const fresh = async () => {
    const p = await b.newPage();
    const errs = [];
    p.on('pageerror', e => errs.push(e.message));
    await p.goto('file://' + process.argv[2]);
    await p.waitForTimeout(600);
    await p.evaluate((H) => {
      const orig = sha1;
      sha1 = async (buf) => {
        const u = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
        if (u.length > 45 && String.fromCharCode(...u.subarray(0, 5)) === 'FAKE:') return String.fromCharCode(...u.subarray(5, 45));
        return orig(buf);
      };
      window.mk = (name) => {               // a stand-in file by name ("FAKE:<sha>" or plain text)
        const h = H[name.split('/').pop()];
        const body = h ? 'FAKE:' + h + '.'.repeat(16384 - 45) : 'not a rom ' + name;
        return new File([body], name.split('/').pop());
      };
    }, H);
    return { p, errs };
  };
  const counters = (p) => p.evaluate(() => {
    const cell = id => document.querySelector('#' + id + ' b')?.textContent ?? '-';
    const row = [...document.querySelectorAll('.row')].find(r => r.querySelector('.nm b')?.textContent === 'CART_FW_EN');
    return { seen: +cell('rcSeen'), added: +cell('rcAdded'), ignored: +cell('rcIgn'), skipped: +cell('rcSkip'),
             dup: document.getElementById('resDup').hidden ? 0 : +(document.getElementById('resDup').textContent.match(/\d+/) || [0])[0],
             hashes: +document.getElementById('mHashes').textContent, fw: row ? row.className.replace('row ', '') : 'none' };
  });
  const visible = (p, id) => p.evaluate(id => { const e = document.getElementById(id); return !!(e && e.offsetParent); }, id);

  // ---- 1. several files, real DataTransfer, on #hero ----
  {
    const { p, errs } = await fresh();
    check('first run: #hero visible', await visible(p, 'hero'), true);
    await p.evaluate(() => {
      const dt = new DataTransfer();
      for (const n of ['FM_PAC_EN.ROM', 'GM2.ROM', 'notes.txt']) dt.items.add(mk(n));
      document.getElementById('hero').dispatchEvent(new DragEvent('drop', { dataTransfer: dt, bubbles: true, cancelable: true }));
    });
    await p.waitForTimeout(1500);
    const c = await counters(p);
    check('files: seen / added / ignored', [c.seen, c.added, c.ignored], [3, 2, 1]);
    check('files: hashes in the store (+2 synthesized MFRSD images)', c.hashes, 4);
    check('after a load: #drop visible', await visible(p, 'drop'), true);
    check('files: page errors', errs, []);
    await p.close();
  }

  // ---- 2. several directories through FileSystemEntry look-alikes, on #drop ----
  {
    const { p, errs } = await fresh();
    //  get past the first-run screen the way a user does: one file through the file picker path
    await p.evaluate(() => addFiles([mk('mu-pack.rom')]));
    await p.waitForTimeout(800);
    check('dirs: #drop visible', await visible(p, 'drop'), true);
    await p.evaluate(() => {
      const fileE = (name) => ({ isFile: true, isDirectory: false, name: name.split('/').pop(), file: (ok) => setTimeout(() => ok(mk(name)), 1) });
      const dirE = (name, kids) => ({ isFile: false, isDirectory: true, name,
        createReader() { let i = 0; return { readEntries(ok) { const batch = kids.slice(i, i + 2); i += 2; setTimeout(() => ok(batch), 1); } }; } });
      const tree = [
        dirE('dirA', [fileE('dirA/FM_PAC_EN.ROM'), fileE('dirA/GM2.ROM'),
                      dirE('sub', [fileE('dirA/sub/VY010.ROM'), fileE('dirA/sub/readme.txt')])]),
        dirE('dirB', [fileE('dirB/mfrsd_nextor214.rom'), fileE('dirB/yrw801.rom'), fileE('dirB/GM2.ROM')]),
        fileE('y8960bas.rom'), fileE('notes.txt'),
      ];
      const dt = { items: tree.map(e => ({ webkitGetAsEntry: () => e })), files: [] };
      const ev = new Event('drop', { bubbles: true, cancelable: true });
      Object.defineProperty(ev, 'dataTransfer', { value: dt });
      document.getElementById('drop').dispatchEvent(ev);
    });
    await p.waitForTimeout(2500);
    const c = await counters(p);
    //  9 files: dirA 4 (FM, GM2, VY010, readme), dirB 3, loose 2.  Wanted and new: FM, GM2,
    //  VY010, mfrsd, yrw801, y8960bas = 6.  Not used: readme, notes = 2.  Duplicate: dirB/GM2 = 1.
    check('dirs: seen / added / ignored / duplicates', [c.seen, c.added, c.ignored, c.dup], [9, 6, 2, 1]);
    check('dirs: hashes in the store (with the earlier mu-pack, +2 synthesized MFRSD images)', c.hashes, 9);
    check('dirs: CART_FW_EN state', c.fw, 'ready');
    check('dirs: drop area not left highlighted', await p.evaluate(() => document.getElementById('drop').classList.contains('hot')), false);
    check('dirs: page errors', errs, []);
    await p.close();
  }
  await b.close();
  console.log(fail ? `RESULT FAIL: drag and drop (${fail})` : 'RESULT PASS: drag and drop');
  process.exit(fail ? 1 : 0);
})();
