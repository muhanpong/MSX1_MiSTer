//  Real drops: the browser itself opens files, folders and a ZIP from the disk (DevTools
//  Input.dispatchDragEvent), with the page as a local file (file://) and over http://.
//    node test_dropreal.js packbuilder.html      (NODE_PATH = playwright-core, CHROME = a Chromium)
//  test_dragdrop.js hands the page look-alikes of the browser's objects; it cannot see that
//  Chromium refuses to open a FileSystemEntry on a file:// page (EncodingError), which made every
//  drop there read nothing.  Also: a drop outside the marked areas, and that a drop without a file
//  or with one that cannot be opened says so where it can be seen on the first screen.
//  Negative control: the page at a1c1cd2 must FAIL.
const { chromium } = require('playwright-core');
const fs = require('fs'), os = require('os'), path = require('path'), http = require('http');
(async () => {
  const page = path.resolve(process.argv[2]), D = fs.mkdtempSync(path.join(os.tmpdir(), 'dropreal-'));
  const put = (n, len = 4096) => { const f = path.join(D, n); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, Buffer.from(n.padEnd(len, '.'))); };
  put('a.rom'); put('b.rom');
  put('roms/r1.rom'); put('roms/sub/has space #1%20.rom'); put('roms/sub/deep/한글 日本語.rom');
  for (let i = 0; i < 150; i++) put(`many/m${i}.rom`, 64);           // more than one readEntries batch
  //  a stored (uncompressed) ZIP with two files
  const crc = b => { let c = ~0; for (const x of b) { c ^= x; for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xEDB88320 & -(c & 1)); } return ~c >>> 0; };
  { const loc = [], cen = []; let off = 0;
    for (const n of ['in/z1.rom', 'z2.rom']) {
      const N = Buffer.from(n), B = Buffer.from(n.padEnd(2048, '.')), h = Buffer.alloc(26);
      h.writeUInt16LE(20, 0); h.writeUInt32LE(crc(B), 10); h.writeUInt32LE(B.length, 14); h.writeUInt32LE(B.length, 18); h.writeUInt16LE(N.length, 22);
      const l = Buffer.concat([Buffer.from('PK\x03\x04', 'latin1'), h, N, B]), t = Buffer.alloc(14); t.writeUInt32LE(off, 10);
      cen.push(Buffer.concat([Buffer.from('PK\x01\x02\x14\x00', 'latin1'), h, t, N])); loc.push(l); off += l.length; }
    const c = Buffer.concat(cen), e = Buffer.alloc(22); e.write('PK\x05\x06', 0, 'latin1'); e.writeUInt16LE(2, 8); e.writeUInt16LE(2, 10); e.writeUInt32LE(c.length, 12); e.writeUInt32LE(off, 16);
    fs.writeFileSync(path.join(D, 'pack.zip'), Buffer.concat([...loc, c, e])); }
  const srv = http.createServer((q, r) => { r.setHeader('content-type', 'text/html; charset=utf-8'); r.end(fs.readFileSync(page)); });
  await new Promise(r => srv.listen(0, '127.0.0.1', r));
  const b = await chromium.launch({ executablePath: process.env.CHROME, env: { ...process.env, LC_ALL: 'C.UTF-8' } });
  let fail = 0;
  const check = (what, got, want) => {
    const ok = JSON.stringify(got) === JSON.stringify(want);
    if (!ok) fail++;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}: ${JSON.stringify(got)}${ok ? '' : ' (want ' + JSON.stringify(want) + ')'}`);
  };
  const cases = [['one file', ['a.rom'], 1], ['two files', ['a.rom', 'b.rom'], 2], ['a folder', ['roms'], 3], ['a ZIP', ['pack.zip'], 2],
                 ['a folder of 150', ['many'], 150], ['file + folder + ZIP', ['a.rom', 'roms', 'pack.zip'], 6]];
  const open = async (url, loaded) => {
    const p = await b.newPage({ viewport: { width: 1280, height: 900 }, locale: 'en-US' }), errs = [];
    p.on('pageerror', e => errs.push(e.message));
    await p.goto(url);
    if (loaded) await p.evaluate(() => addFiles([new File(['x'.repeat(64)], 'first.rom')]));
    const c = await p.context().newCDPSession(p);
    const drop = async (sel, data) => {
      const r = await p.locator(sel).first().boundingBox();
      for (const type of ['dragEnter', 'dragOver', 'drop']) await c.send('Input.dispatchDragEvent', { type, x: r.x + r.width / 2, y: r.y + 15, data: { items: [], files: [], dragOperationsMask: 1, ...data } });
    };
    return { p, errs, drop };
  };
  const note = p => p.evaluate(() => { const e = [...document.querySelectorAll('.dropmsg')].find(x => x.getClientRects().length); return e ? e.textContent : ''; });
  const jobs = [];
  for (const url of ['file://' + page, `http://127.0.0.1:${srv.address().port}/`]) {
    const how = url.slice(0, 4);
    for (const [name, files, want] of cases) for (const [sel, loaded] of [['#hero', false], ['#drop', true]]) jobs.push(async () => {
      const { p, errs, drop } = await open(url, loaded), n0 = await p.evaluate(() => filesRead);
      await drop(sel, { files: files.map(f => path.join(D, f)) });
      //  all read, and "Reading..." gone again (the page still makes its Nextor images after reading)
      await p.waitForFunction(([a, w]) => filesRead - a >= w && ![...document.querySelectorAll('.dropmsg')].some(e => !e.hidden),
        [n0, want], { timeout: 8000 }).catch(() => {});
      await p.waitForTimeout(50);
      check(`${how} ${sel}: ${name}`, [await p.evaluate(() => filesRead) - n0, await note(p), errs], [want, '', []]);
      await p.close();
    });
    jobs.push(async () => {                       // on the list of machines
      const { p, drop } = await open(url, false);
      await drop('#list .row', { files: [path.join(D, 'a.rom')] }); await p.waitForTimeout(700);
      check(`${how} outside the marked areas`, await p.evaluate(() => filesRead), 1); await p.close();
    });
    jobs.push(async () => {                       // text, no file
      const { p, drop } = await open(url, false);
      await drop('#hero', { items: [{ mimeType: 'text/plain', data: 'hello' }] }); await p.waitForTimeout(400);
      check(`${how} no file: said on the first screen`, await note(p), 'Nothing in the drop was a file.'); await p.close();
    });
    jobs.push(async () => {                       // a folder with one file that opens and one that does not
      const { p } = await open(url, false);
      const r = await p.evaluate(async () => {
        const bad = { isFile: true, name: 'locked.rom', file: (ok, no) => no(new Error('x')) }, good = { isFile: true, name: 'g.rom', file: ok => ok(new File(['g'.repeat(99)], 'g.rom')) };
        const dir = list => ({ isDirectory: true, name: 'dir', createReader: () => { let d = false; return { readEntries: ok => { ok(d ? [] : list); d = true; } }; } });
        const send = async list => { const e = new Event('drop', { bubbles: true, cancelable: true }); e.dataTransfer = { types: ['Files'], files: [], items: [{ kind: 'file', webkitGetAsEntry: () => dir(list) }] };
          document.getElementById('hero').dispatchEvent(e); await new Promise(f => setTimeout(f, 400)); };
        const seen = () => [...document.querySelectorAll('.dropmsg')].filter(x => x.getClientRects().length).map(x => x.textContent).join();
        await send([bad]); const only = /locked\.rom/.test(seen());
        await send([good, bad]); return [only, filesRead, +document.querySelector('#rcSkip b').textContent];
      });
      check(`${how} cannot be opened: named / read / counted`, r, [true, 1, 1]); await p.close();
    });
  }
  while (jobs.length) await Promise.all(jobs.splice(0, 6).map(j => j()));
  console.log(fail ? `RESULT FAIL: real drops (${fail})` : 'RESULT PASS: real drops');
  await b.close(); srv.close(); fs.rmSync(D, { recursive: true, force: true });
  process.exit(fail ? 1 : 0);
})().catch(e => { console.log('RESULT FAIL: ' + e.message); process.exit(1); });
