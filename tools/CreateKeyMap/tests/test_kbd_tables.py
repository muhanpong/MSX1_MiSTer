#  Tests of core/kbd_tables.py (from upstream).  Run: python3 -m unittest discover -s tools/CreateKeyMap/tests
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'core'))
import kbd_tables  # noqa: E402


class PcLayoutTest(unittest.TestCase):
    def test_jis_flag(self):
        # directory bit 14: only the Japanese (106/109) layout is a JIS keyboard
        pc = kbd_tables.load(os.path.join(HERE, '..', 'pc', 'pc_layouts.json'))
        rom, info = kbd_tables.build_pc(pc)
        jis = {L['id']: bool(rom[kbd_tables.DIR + 2 * L['number'] + 1] & 0x4000) for L in info}
        self.assertEqual([k for k, v in jis.items() if v], ['jp'])


class PackNameTest(unittest.TestCase):
    #  Every machine of the pack tool finds its table, by its own name or as a variant.
    def test_every_pack_has_a_table(self):
        machines = kbd_tables.load(os.path.join(HERE, '..', 'core', 'kbd_tables.json'))['machines']
        missing, n = [], 0
        for root, dirs, files in os.walk(os.path.join(HERE, '..', '..', 'CreateMSXpack', 'Computer')):
            for f in files:
                if f.endswith('.xml') and '<kbd_layout>' in open(os.path.join(root, f), encoding='utf-8').read():
                    n += 1
                    if kbd_tables.base_machine(f[:-4], machines) is None:
                        missing.append(f)
        self.assertGreater(n, 80)
        self.assertEqual(missing, [])


class OsdRowTest(unittest.TestCase):
    #  MSX1.sv's "PC keyboard" row lists the first layouts of the ROM, in its order, after
    #  Positional.  It need not list all of them: the row has the status bits it was given.
    def test_row_follows_the_tables(self):
        name = {'us': 'US', 'uk': 'UK', 'de': 'German', 'fr': 'French', 'es': 'Spanish', 'cz': 'Czech QWERTZ',
                'cz_qwerty': 'Czech QWERTY', 'jp': 'Japanese'}
        L = kbd_tables.load(os.path.join(HERE, '..', 'core', 'kbd_tables.json'))['layouts']
        src = open(os.path.join(HERE, '..', '..', '..', 'MSX1.sv'), encoding='utf-8').read()
        row = re.search(r'"O\[\d+(?::\d+)?\],PC keyboard,([^;"]*);"', src)[1].split(',')
        want = ['Positional'] + [name[l['id']] for l in sorted(L, key=lambda l: l['osd_value'])]
        self.assertGreater(len(row), 1)
        self.assertEqual(row, want[:len(row)])
        self.assertEqual([l['osd_value'] for l in L], list(range(1, len(L) + 1)))


if __name__ == '__main__':
    unittest.main()
