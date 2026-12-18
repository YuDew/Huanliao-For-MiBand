#!/usr/bin/env python3
"""beta.34: the five normal styles share ONE appended Lua blob.

beta.33 appended the identical ~438 KB installer chunk five times
(3,485,913-byte package); one band stalled at 表盘同步中 and rebooted
during sync while another installed fine. The stock template already
shares kind-5 resources across styles, so pointing all five script
entries at a single blob follows the stock pattern and cuts ~1.75 MB.
"""
import hashlib, json, struct, sys, unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from watchface import entries, lua_blob, repack

OUT = ROOT / 'dist-3.1.33/release-34'
PKG = OUT / 'o66cn-3.1.33-huanliao-1.0.0-beta.34.bin'


class PackageBeta34(unittest.TestCase):
    def test_repack_shares_one_blob(self):
        template = (ROOT / 'firmware/watchface-template.bin').read_bytes()
        source = b'-- shared chunk\n' * 1000
        data = repack(template, source, face_id='000000399921', title='环聊')
        # Exactly one copy appended beyond the template.
        self.assertEqual(len(data), len(template) + 20 + 22 + len(source))
        records = list(entries(data))
        lookup = {r[:3]: r for r in records}
        scripts = []
        for style in range(struct.unpack_from('<H', data, 0x1C)[0]):
            for r in records:
                if r[:2] == (style, 0):
                    tag = struct.unpack_from('<I', data, r[4])[0]
                    self.assertEqual(tag >> 24, 5)
                    scripts.append(lookup[(style, 5, tag & 0xFFFFFF)])
        self.assertEqual(len(scripts), 5)
        offsets = {(r[4], r[5]) for r in scripts}
        self.assertEqual(len(offsets), 1, 'five styles share one blob')
        for r in scripts:
            self.assertEqual(lua_blob(data, r)[2], source)

    def test_built_package(self):
        if not PKG.exists():
            self.skipTest('beta.34 package not built yet')
        data = PKG.read_bytes()
        source = (OUT / 'main.lua').read_bytes()
        manifest = json.loads((OUT / 'manifest.json').read_text())
        meta = manifest['files'][PKG.name]
        self.assertEqual(len(data), meta['size'])
        self.assertEqual(hashlib.sha256(data).hexdigest(), meta['sha256'])
        self.assertEqual(data[0x28:0x34], b'000000399921')
        # Slimmed: well under the beta.33 3,485,913 bytes.
        self.assertLess(len(data), 1_800_000)
        records = list(entries(data))
        lookup = {r[:3]: r for r in records}
        scripts = []
        for style in range(struct.unpack_from('<H', data, 0x1C)[0]):
            for r in records:
                if r[:2] == (style, 0):
                    tag = struct.unpack_from('<I', data, r[4])[0]
                    scripts.append(lookup[(style, 5, tag & 0xFFFFFF)])
        self.assertEqual(len(scripts), 5)
        self.assertEqual(len({(r[4], r[5]) for r in scripts}), 1)
        for r in scripts:
            self.assertEqual(lua_blob(data, r)[2], source)
        self.assertNotIn(b'apps.json', data)
        self.assertNotIn(b'home.db', data)
        self.assertNotIn(b'CoolApk', data)


if __name__ == '__main__':
    unittest.main(verbosity=2)
