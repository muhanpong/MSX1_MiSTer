const { chromium } = require('playwright-core');
const fs = require('fs'), path = require('path');
const T = process.env.T;
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME });
  const ctx = await b.newContext({ acceptDownloads: true });
  const p = await ctx.newPage();
  const errs = [];
  p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + process.argv[2]);
  await p.waitForTimeout(800);
  //  stand-ins: "FAKE:<sha1>" at the start is the hash
  await p.evaluate(() => {
    const orig = sha1;
    sha1 = async (buf) => {
      const u = buf instanceof Uint8Array ? buf : new Uint8Array(buf);
      if (u.length > 45 && String.fromCharCode(...u.subarray(0, 5)) === 'FAKE:')
        return String.fromCharCode(...u.subarray(5, 45));
      return orig(buf);
    };
  });
  const show = async (tag) => {
    const s = await p.evaluate(() => {
      const g = id => { const e = document.getElementById(id); return e ? e.textContent.trim() : '-'; };
      const row = [...document.querySelectorAll('.row')].find(r => r.querySelector('.nm b')?.textContent === 'CART_FW_EN');
      const cell = id => document.querySelector('#' + id + ' b')?.textContent ?? '-';
      return { files: g('mFiles'), hashes: g('mHashes'), needed: g('mNeeded'), ready: g('mReady'),
               seen: cell('rcSeen'), added: cell('rcAdded'), ignored: cell('rcIgn'), skipped: cell('rcSkip'),
               dup: document.getElementById('resDup').hidden ? '' : g('resDup'),
               fwRow: row ? row.className + ' | ' + row.querySelector('.pill').textContent + ' | ' + row.querySelector('button').textContent : 'no row' };
    });
    console.log(tag, JSON.stringify(s));
  };
  const add = async (files) => {
    for (const i of await p.$$('input[type=file]')) {
      const wd = await i.evaluate(n => n.webkitdirectory), mult = await i.evaluate(n => n.multiple);
      if (!wd && mult) { await i.setInputFiles(files); break; }
    }
    await p.waitForTimeout(1500);
  };
  const get = async (out) => {
    const row = (await p.$$('.row')).find(async r => true);
    const btn = await p.evaluateHandle(() => [...document.querySelectorAll('.row')]
      .find(r => r.querySelector('.nm b')?.textContent === 'CART_FW_EN').querySelector('button'));
    const [dl] = await Promise.all([p.waitForEvent('download', { timeout: 15000 }), btn.asElement().click()]);
    await dl.saveAs(path.join(T, out));
    console.log('  downloaded', dl.suggestedFilename(), '->', out, fs.statSync(path.join(T, out)).size, 'bytes');
  };
  await show('start   ');
  const A = fs.readdirSync(T + '/romA').map(x => path.join(T, 'romA', x));
  await add(A);
  await show('6 ROMs  ');
  await get('pageA.MSX');
  await add([path.join(T, 'romB', 'y8960bas.rom')]);
  await show('+ BIOS  ');
  await get('pageB.MSX');
  await add([path.join(T, 'romB', 'y8960bas.rom')]);
  await show('BIOS x2 ');
  console.log('page errors:', errs.length, errs.slice(0, 2).join(' / '));
  await b.close();
})();
