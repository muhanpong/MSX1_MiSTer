# packbuilder.html — createMSXpack in one offline page

`packbuilder.html` builds the same `.MSX` packs as `createMSXpack.py`, in a browser,
with no server and no install. Open the file, drop the ROM folder or a collection
`.zip` on it, download the packs. Everything stays on the machine: the page makes **no network request at all**,
so it works with the network off. Type is set in system fonts for that reason.

> **SRAM.NVR is not in the pack zip.** It is the save file for FM-PAC, GameMaster2,
> Halnote, Panasonic firmware SRAM and the RTC settings (2 MB, `docs/sram_images.md`).
> Get it with the separate **Get blank SRAM.NVR** (빈 SRAM.NVR 받기) button, copy it to the board **once**,
> and pick it in the OSD under `SRAM(PAC/Turbo-R/...)`. It is kept out of the zip on purpose:
> unpacking the zip over the board's folder would otherwise replace an SRAM.NVR that
> holds saves with a blank one.

## Languages

The page speaks Korean, English and Japanese. The 한국어 / English / 日本語 buttons next
to the theme button switch it; the choice is kept in `localStorage`, and the first visit follows the
browser language (`ko`, `ja`, otherwise English). Every user-visible string lives in
the `I18N` table right after `DATA`: static markup carries `data-i18n*` attributes,
script text goes through `t(key, ...)`. Add a key to all three languages; a key
missing from one falls back to English.

## First run

Until the first file is read the page shows a large drop zone, three steps and the
supported-machine list with what each machine needs; the ROM store rail, the bulk
buttons and the per-row downloads appear once anything has been read (the
`first` class on `.wrap`, toggled in `render()`).

## Why it can be one file

The XML machine definitions are the only input the tool needs besides the ROMs, and
they are small once the parts the builder never reads are dropped:

| | |
|---|---|
| `Computer/` + `Extension/` XML | 363 KB |
| after extraction to JSON | 76 KB |
| the page, data embedded | 104 KB |

`kbd_layout` is 66 KB of base64 across 99 files and is **the same layout in every
one**, so it is stored once and referenced by index. `kbd_chars`, the machine's character
table for the PC keyboard layouts (`tools/CreateKeyMap/README.md`), is stored the same way:
11 tables for 92 machines.

## Regenerating after an XML or ROM-table change

    cd tools/CreateMSXpack
    python3 packbuilder_extract.py > /tmp/packdata.json   # XML -> compact JSON
    # paste it in place of the DATA literal at the top of packbuilder.html's <script>
    ./test_packbuilder.sh                                 # then check the page against the Python

A page whose DATA is older than the XMLs offers packs the XMLs retired and lacks the
ones they added; the test fails on exactly that before it compares a single byte.

`node test_allpacks_synth.js` compares every pack of the page with `createMSXpack.py` on made-up
ROMs, so it needs no ROM store; `test_packbuilder.sh` compares the packs your ROMs can build.

The block tables (`BLOCK_TYPES`, `MAPPER_TYPES`, `CONFIG_TYPES`, …) are duplicated in
the page and must track `createMSXpack.py`. They are ordered lists whose index *is* the
value written to the pack, so entries are only ever appended — the same rule as
`mapper_typ_t` in `rtl/package.sv`.

## Dropping files

`node test_dropreal.js packbuilder.html` makes the browser drop real files, folders and a ZIP on
the page, opened as a local file (`file://`) and over `http://`. On a `file://` page Chromium
refuses to open what `webkitGetAsEntry()` returns (`EncodingError`), so there a file is taken
from the item itself and a folder through `getAsFileSystemHandle()`. `test_dragdrop.js` uses
look-alikes of the browser's objects and cannot see this: the page at a1c1cd2 passes it and
fails `test_dropreal.js` (18 checks). Not tested in Firefox or Safari.

## The missing-ROM view

`node test_missing.js packbuilder.html` opens the page as a local file (`file://`) and clicks
through it in four window sizes, before and after the first file: the "show missing" button, the
red lines, the "Missing ROMs" list. That list stands beside the machines only in a window wider
than 860 px and after the first file; elsewhere a red line outlines the machines that need the
same ROM and the text says so. The page at 8a7d482 fails it (35 checks): the list was hidden or
far above, cut at 80 of 98 ROMs, and named a shared ROM by another machine's file name.

## Verified against the Python

`test_packbuilder.sh [page] [ROM dir]` reruns this check: it builds the store with
`createMSXpack.py`, loads the same files into the page in headless Chromium, presses
the page's own "download all" button and unpacks that ZIP. PASS needs the page's DATA
to equal a fresh `packbuilder_extract.py`, the ZIP to hold exactly the paths the Python
writes under `MSX/` (firmware packs at the top), and every pack to match by SHA-1.
`PACK_FW_SUBST=1` also covers the firmware packs by repointing their missing hashes at
real ROMs of similar size in a private XML copy. Needs node with `playwright-core` and a
headless Chromium (`$CHROME`, else `~/.cache/ms-playwright`).

2026-11-08, 567-file store: 79 packs, 79 identical; with `PACK_FW_SUBST=1` 83 packs
(the four `CART_FW_*` included), 83 identical. Negative controls: the 10-23 page with its
stale DATA fails the DATA check (103 machines vs 96); one header byte changed fails 79 of
79; the firmware packs put back under `Extension/` fail on their four paths.

Earlier record:

Both builders were run over the whole ROM store and compared byte for byte:

    86 machines/firmware packs built by both, 0 differences.

The firmware path was checked separately, because the store lacks two of the five ROMs
the `CART_FW_*` packs want (`GM2.ROM` is a commercial game; `mfrsd_nextor214.rom` is the
MegaFlashROM SCC+ SD flash image, which the open Nextor source does not produce). With
substitutes of comparable size standing in for those two, all four packs matched byte
for byte at 4,407,376 bytes.

Archive reading is covered by its own test: one `.zip` holding a deflated ROM, a stored
ROM, a `.gz` member and a nested `.zip`, all four recovered with the right SHA-1.

The 17 remaining XMLs are ones `createMSXpack.py` cannot build here either, because
their ROMs are not in the store.

One behaviour is easy to get wrong and is covered: a missing **device** ROM (a kanji
font, say) is not an error — the pack is written with that device's size 0 and no
payload, exactly as the Python does. Only a missing **block** ROM aborts a pack.

## The turbo R disk ROM is synthesized in the page

The ten `FS-A1ST / FS-A1GT … DOS2` packs need `fs-a1{st,gt}_diskrom_wd2793.rom`, which
no one has a dump of: it is built by `tools/turbor_diskrom/synth_diskrom.py` from the
machine's own firmware and the Sony HB-F1XD disk ROM. Requiring that script first would
have left those ten packs out of reach of anyone using the page on its own, so the same
34 patches are ported into it.

When the firmware (or an already cut 64 kB disk ROM) and the HB-F1XD disk ROM are both
in the store, the page builds the disk ROM, checks it against the known SHA-1, and puts
it in the store under that hash. The DOS2 packs then turn buildable on their own, and
the ROM itself can be downloaded from the sidebar.

Like the Python, the page carries **no ROM content** — only addresses and the few
jump/call bytes it writes — and every patch asserts the original bytes before writing.
A result whose SHA-1 does not match is discarded rather than offered.

Checked from the stock dumps with the two pre-built copies removed from the store: both
ROMs come out byte-identical to the Python's, and all ten DOS2 packs then build
byte-identical to `createMSXpack.py`.

## Finding out what to fetch next

A pack that cannot be built used to say only how many ROMs it wanted, which left the
question of *which* ones unanswered. Clicking any row now unfolds the list of every ROM
that pack uses: filename, the slots it sits in, the first eight hex digits of its SHA-1,
and a dot that is green when the store has it, red when it blocks the pack, amber when
it is an optional device ROM. Clicking a red or amber line marks that ROM in the
sidebar's missing list and outlines every other pack waiting on the same file.

The sidebar list carries a count per ROM and is sorted by it, so the file that unblocks
the most machines is at the top. Clicking an entry there scrolls to the first pack that
needs it.

## Several accepted hashes, and forcing a file into a slot

An entry in the XML may now list more than one `<SHA1>`. The builder takes the first one
that is actually in the store, so the result stays the same whenever the store does, and
an entry with a single hash behaves exactly as before. `createMSXpack.py`, the extractor
and the page all follow the same rule; the extractor emits the list as `hs` and keeps the
first as `h`.

This exists for the MegaFlashROM SCC+ SD image. The packs name the Nextor 2.1.4 flash
image, which is not published anywhere and cannot be built from the open Nextor source:
it also contains Manuel Pazos's cartridge firmware. The image openMSX pins for the same
cartridge (`1621f623…`, Nextor 2.1.0, SD driver v1.2) is in the usual system-ROM set, so
`CART_FW_EN` and `CART_FW_JP` list it as a second acceptable hash. The `_2slot` packs do
not, because that image is not the two-slot one and silently substituting it would be
misleading.

The page also lets a missing slot be filled by hand. A red or amber line in a pack's
detail carries a **지정** button that takes any file and registers it under the hash that
slot wanted, skipping verification. It is for trying another revision of a dump that
cannot be obtained; a pack built that way is not guaranteed to run, so the slot, the
pack's pill and the log all keep saying so, and the build logs a warning. If the genuine
file turns up later it quietly replaces the stand-in.

## Optional FW records

A `<fw ... optional="true">` record (today only `Y8960_BIOS`: the Y8960 Cartridge BIOS, which
may not be redistributed, so the user supplies their own copy) is left out of the FW pack when
its ROM is missing, instead of blocking the whole pack. The page shows such a pack as "partial"
("1 optional ROM(s) missing") with a working download; createMSXpack.py prints
"optional record left out". The extractor carries the flag as `"o":1`.
`test_fwpack_optional.sh` checks it without a ROM store (stand-ins whose first bytes name their
hash): the six ROMs alone give a pack without the record, the BIOS adds it, and the page's
download equals the Python's byte for byte in both cases.

## MegaFlashROM SCC+ SD image from the official Nextor kernels

The FW packs' MEGA_FLASH_ROM record is the cartridge's 8 MB flash. A genuine image starts with
Manuel Pazos's boot firmware, which may not be redistributed, so when none of the accepted
images is in the store both builders make one: 8 MB of FFh with the official Nextor 2.1.4
MegaFlashSDSCC kernel (1-slot or 2-slots, embedded in the page, kept in `Nextor/` for the
Python) at 0x700000. Its SHA-1 is the last accepted one in each XML, so a genuine image or a
user's own (`95cfb188...` for the 2-slot packs) is still preferred. Licence and hashes:
`Nextor/README.md`. `test_nextor_synth.sh` checks both cases (no image: the synthesized one,
ea48fb3d / b603e89e; genuine + own image present: those) with page == Python byte for byte; the
page from before this change leaves both packs blocked on the same ROM folder.

## Drag and drop

`test_dragdrop.js` (same NODE_PATH / CHROME as the other page tests): several files dropped on
the first-run area through a real DataTransfer, and several directories (nested, a duplicate
across directories, files no pack uses, the directory reader handing out two entries per call)
dropped on the later area through FileSystemEntry look-alikes -- the path a real drop takes.
A real OS drag cannot be scripted; these two halves cover the event wiring and the walk. A page
that reads only the first batch of a directory fails it (6 of 9 files).

Also in it (2026-12-16): a collection ZIP with a folder inside as one real File (the members are
read, a text file is ignored); KDE Dolphin's mix, the Files next to `text/uri-list`, `text/plain`
and an `x-kde` type (the files are read, no error line); and drops that bring links but no File.
Dolphin hands the browser only links for KIO places that are not local files -- `smb://`,
`sftp://`, the inside of an archive (`zip:/`), search results, recent files -- and the page now
says so and names the schemes, instead of doing nothing; `file://` links without a File (a
browser that did not pass them) get a hint to use the pick buttons.  The page before that change
fails exactly those two checks.

## Every FW pack, page against Python

`test_fwpack_all.sh` (same environment): the four `Extension/CART_FW_*.xml` packs in nine cases
-- every ROM present; the optional Y8960 BIOS missing; only the second MegaFlashROM image of the
1-slot packs; and each required ROM missing in turn -- 36 builds.  Both builders must build a
pack or both not; built, page and Python byte for byte equal; the records the XML lists in its
order (first SHA-1 unless the case says otherwise); and each record's data ID one that
`rtl/peripheral/slots/memory_upload.sv` reads (FDC 3, FM_PAC 4, MEGA_FLASH_ROM 5, GM2 6,
MOONSOUND 8, MU_PACK 9, Y8960_BIOS 10).  `MUT=1` runs it on a page that treats the optional
record as required, which must fail (the four `noopt` builds).

## Notes

- ROMs are matched by SHA-1, never by filename, so a renamed dump still resolves.
  `crypto.subtle` does the hashing, with a pure-JS SHA-1 fallback for contexts that
  do not expose it.
- Archives can be dropped in as they are, because collections are usually
  distributed as one `.zip`. The reader is hand-written against the central
  directory, so entries written with a data descriptor still give the right sizes,
  and it understands ZIP64. Stored and deflated members are both read, `.gz`
  members are gunzipped, and a `.zip` inside a `.zip` is followed two levels deep.
  Decompression is the browser's own `DecompressionStream`, so there is still no
  library and still no network request. Encrypted members and compression methods
  other than store and deflate are listed in the log and skipped.
- A hash that no pack uses is **counted and dropped, never retained**. A full system
  set is a few hundred files and over a hundred megabytes unpacked; holding all of it
  would put the page out of reach on a phone. The "쓸모 있는 ROM" meter is therefore
  the number of files kept, not the number read.
- The ZIP writer is store-only (no compression) and hand-written; its output was
  checked with `unzip -t`.
- Published as a Claude Artifact, the page routes saves through the `downloads`
  capability, which does not accept a `.MSX` extension — there the packs come out
  inside a `.zip`. Opened from disk, single packs download as plain `.MSX`.
