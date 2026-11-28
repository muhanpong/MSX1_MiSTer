# Nextor kernels for the MegaFlashROM SCC+ SD image

The two files here are the official Nextor 2.1.4 builds for the MegaFlashROM SCC+ SD,
unchanged, from Konamiman's release https://github.com/Konamiman/Nextor/releases/tag/v2.1.4
(tag commit cd0a69c4):

| file | sha1 |
|---|---|
| `Nextor-2.1.4.MegaFlashSDSCC.1-slot.ROM` | `470bcaae174ea16bac92bb566ec6bb5730dbb16b` |
| `Nextor-2.1.4.MegaFlashSDSCC.2-slots.ROM` | `f1156f084c306c9fd9b1fd464f752785dabab73b` |

Nextor is (c) Nestor Soriano Vilchez; MSX-DOS is (c) The MSX Licensing Corporation. They are
redistributed under the terms in [LICENSE.md](LICENSE.md) (copied from the Nextor repository):
the notice stays with every copy, and **no commercial use** without the copyright holders'
permission.

## What they are used for

createMSXpack.py and packbuilder.html build the cartridge firmware packs (CART_FW_*), whose
MEGA_FLASH_ROM record is the cartridge's whole 8 MB flash. The genuine image starts with
Manuel Pazos's boot / recovery firmware, which is not redistributable, so many users could not
build a firmware pack at all. When no other accepted image is in the ROM store, both builders
now make one from these kernels: 8 MB of FFh with the kernel at 0x700000, where the
cartridge's SD subslot maps it at reset (rtl/peripheral/slots/mfrsd.sv). No Pazos code, no
ROM disk.

| synthesized image | sha1 |
|---|---|
| 1-slot (CART_FW_EN / JP) | `ea48fb3d4f73a9046bfe82a3c94d738b6a903b4e` |
| 2-slots (CART_FW_EN_2slot / JP_2slot) | `b603e89ecec2896a4d4e1a32278e26b9d5f2ceee` |

Both are listed LAST among the accepted SHA-1s of the XMLs, so a genuine image or a user's own
custom image in the ROM store is still preferred. What the synthesized image lacks compared
to a genuine one: the Pazos boot menu / recovery program and the ROM disk at 0x720000.

Checked in openMSX (NMS 8250 + MegaFlashROM SCC+ SD extension pointed at the image): the
1-slot image boots "Nextor BASIC version 2.10"; an all-FFh image shows plain Disk BASIC.
