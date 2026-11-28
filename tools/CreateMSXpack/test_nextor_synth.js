//  packbuilder.html: add the ROMs of one directory, download the named FW packs.
//    node test_nextor_synth.js packbuilder.html <rom dir> <out dir> CART_FW_EN [CART_FW_EN_2slot ...]
//  Stand-ins start "FAKE:<sha1>" and the page's sha1() is patched to read that; real bytes
//  (the synthesized Nextor images) keep their real hash.  Prints each pack's state.
const { chromium } = require('playwright-core');
const fs = require('fs'), path = require('path');
(async () => {
  const [page, romDir, outDir, ...packs] = process.argv.slice(2);
  const b = await chromium.launch({ executablePath: process.env.CHROME });
  const ctx = await b.newContext({ acceptDownloads: true });
  const p = await ctx.newPage();
  const errs = [];
  p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + page);
  await p.waitForTimeout(600);
  await p.evaluate(() => {
    const orig = sha1;
    sha1 = async (buf) => {
      const u = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
      if (u.length > 45 && String.fromCharCode(...u.subarray(0, 5)) === 'FAKE:') return String.fromCharCode(...u.subarray(5, 45));
      return orig(buf);
    };
  });
  const files = fs.readdirSync(romDir).map(x => path.join(romDir, x));
  for (const i of await p.$$('input[type=file]')) {
    const wd = await i.evaluate(n => n.webkitdirectory), mult = await i.evaluate(n => n.multiple);
    if (!wd && mult) { await i.setInputFiles(files); break; }
  }
  await p.waitForTimeout(6000);                 // two 8 MB images hashed in the page
  for (const name of packs) {
    const st = await p.evaluate(n => { const r = [...document.querySelectorAll('.row')].find(r => r.querySelector('.nm b')?.textContent === n);
                                       return r ? r.className.replace('row ', '') : 'none'; }, name);
    console.log(`state ${name} ${st}`);
    if (st === 'blocked' || st === 'none') continue;
    const btn = await p.evaluateHandle(n => [...document.querySelectorAll('.row')].find(r => r.querySelector('.nm b')?.textContent === n).querySelector('button'), name);
    const [dl] = await Promise.all([p.waitForEvent('download', { timeout: 30000 }), btn.asElement().click()]);
    await dl.saveAs(path.join(outDir, name + '.MSX'));
  }
  console.log('page errors: ' + errs.length + (errs.length ? ' ' + errs[0] : ''));
  await b.close();
})();
