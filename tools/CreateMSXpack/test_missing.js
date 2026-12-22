//  The "show missing ROMs" view, clicked through on the page opened as a local file.
//    node test_missing.js packbuilder.html      (NODE_PATH = playwright-core, CHROME = a Chromium)
//  Four windows (wide, low, narrow, phone), before the first file and after it: the button opens
//  the machine and keeps the focus, the card beside it does not stretch, a click on a red line
//  marks the machines that need that ROM without moving the page, and its text names the list on
//  the left only where that list can be seen.  After the first file, in a wide window, that list
//  must hold every missing ROM and show the clicked one, under the name the machine uses.
//  Negative control: the page at 8a7d482 must FAIL.
const { chromium } = require('playwright-core'), path = require('path');
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME });
  let fail = 0;
  const check = (what, got, want) => {
    const ok = JSON.stringify(got) === JSON.stringify(want);
    if (!ok) fail++;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}: ${JSON.stringify(got)}${ok ? '' : ' (want ' + JSON.stringify(want) + ')'}`);
  };
  const run = async (w, h, loaded) => {
    const p = await b.newPage({ viewport: { width: w, height: h }, locale: 'en-US' });
    const errs = [];
    p.on('pageerror', e => errs.push(e.message));
    await p.goto('file://' + path.resolve(process.argv[2]));
    await p.waitForTimeout(200);
    if (loaded) { await p.evaluate(() => addFiles([new File([new Uint8Array(100)], 'x.rom')])); await p.waitForTimeout(200); }
    const r = await p.evaluate(async () => {
      const wait = ms => new Promise(f => setTimeout(f, ms));
      const $$ = q => [...document.querySelectorAll(q)];
      const on = e => { if (!e || !e.getClientRects().length) return false; const r = e.getBoundingClientRect(); return r.bottom > 0 && r.top < innerHeight; };
      const o = {}, rows = () => $$('#list .row'), nameOf = r => r.querySelector('b').textContent;
      //  a machine far down the page, with a ROM that others use under another file name
      const m = DATA.machines.find(x => x.name === 'Panasonic_FS-A1WX') || DATA.machines[60];
      let row = rows().find(r => nameOf(r) === m.name), i = rows().indexOf(row);
      const heights = rows().map(r => r.offsetHeight);
      row.scrollIntoView({ block: 'center' });
      row.querySelector('button').focus(); row.querySelector('button').click();
      await wait(60);
      row = rows()[i];
      o.opened = nameOf(row) === m.name && !!row.querySelector('.det');
      o.focusKept = document.activeElement === row.querySelector('button');
      o.othersStretched = rows().filter((r, k) => k !== i && Math.abs(r.offsetHeight - heights[k]) > 1).length;
      const y = scrollY, red = row.querySelector('.det .r.no'), rom = red.querySelector('.f').firstChild.textContent;
      red.click(); await wait(400);
      row = rows()[i];
      const h = focusHash, need = DATA.machines.filter(x => romNeeds(x).some(n => n.h === h)).length;
      o.pageMoved = Math.round(scrollY - y);
      o.openedOnScreen = on(row.querySelector('.det'));
      o.marked = $$('#list .row.hit').length === need && need > 0;
      const li = document.querySelector('#missingList li.hit'), seen = on(li);
      o.listSeen = seen;
      o.textMatches = /on the left/.test(row.querySelector('.tip').textContent) === seen;
      o.nameShown = !seen || li.textContent.includes(rom);
      const listed = new Set($$('#missingList li').map(l => l.dataset.h));
      o.notListed = DATA.machines.flatMap(romNeeds).filter(n => !pickHash(n) && !listed.has(n.h)).length;
      if (seen) {        // a ROM picked in the list while the filter hides every machine that needs it
        document.getElementById('fReady').click(); focusHash = null; render();
        $$('#missingList li')[3].click(); await wait(50);
        o.pickedInList = $$('#list .row.hit').length > 0;
      }
      return o;
    });
    const wide = w > 860, want = { opened: true, focusKept: true, othersStretched: 0, pageMoved: 0, openedOnScreen: true,
      marked: true, listSeen: loaded && wide, textMatches: true, nameShown: true, notListed: 0 };
    if (loaded && wide) want.pickedInList = true;
    const tag = `${w}x${h} ${loaded ? 'after a file' : 'first screen'}`;
    for (const k of Object.keys(want)) check(`${tag}: ${k}`, r[k], want[k]);
    check(`${tag}: page errors`, errs, []);
    await p.close();
  };
  await Promise.all([[1280, 800], [1366, 620], [820, 1000], [390, 800]].flatMap(([w, h]) => [run(w, h, false), run(w, h, true)]));
  console.log(fail ? `RESULT FAIL: missing ROMs (${fail})` : 'RESULT PASS: missing ROMs');
  await b.close();
  process.exit(fail ? 1 : 0);
})().catch(e => { console.log('RESULT FAIL: ' + e.message); process.exit(1); });
