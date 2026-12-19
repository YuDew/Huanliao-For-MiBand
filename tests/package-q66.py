#!/usr/bin/env python3
"""q66 (Band 11) package checks: Monika container repack, one Lua copy,
template asset payloads zeroed, experimental widget labelling, and no
apps.json/home.db writes in the shipped chunk."""
import hashlib, json, re, struct, sys, unittest
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from watchface_q66 import parse, lua_blob, repack_q66, LUA_ENTRY_ID

OUT = ROOT / 'dist-q66/release-1'
PKG = OUT / 'q66-4.100.211-huanliao-1.0.0.bin'
TEMPLATE = ROOT / 'band11-template/monika-band11.bin'


class PackageQ66(unittest.TestCase):
    def test_repack_zeroes_template_assets(self):
        template = TEMPLATE.read_bytes()
        source = b'-- huanliao q66 installer\n' * 1000
        data = repack_q66(template, source, face_id='000000399922',
                          title='环聊')
        # Exactly one appended copy beyond the template.
        self.assertEqual(len(data),
                         len(template) + 20 + 22 + len(source))
        self.assertEqual(data[0x28:0x34], b'000000399922')
        main, aod = parse(data)
        record = [r for r in main if r[0] == 5 and r[1] == LUA_ENTRY_ID][0]
        name, payload = lua_blob(data, record)
        self.assertEqual(payload, source)
        # No template asset content survives: kind-5 payloads and the
        # preview pixels are zero, AOD draw count is 0.
        for kind, ident, entry, offset, size in main:
            if kind == 5 and ident != LUA_ENTRY_ID:
                nm, body = lua_blob(data, (kind, ident, entry, offset, size))
                self.assertEqual(body, bytes(len(body)))
                self.assertNotIn(b'monika', nm)
        self.assertEqual(struct.unpack_from('<I', data, 0x108)[0], 0)
        data_end = struct.unpack_from('<I', data, 0x20)[0]
        self.assertEqual(data[data_end + 12:len(template)],
                         bytes(len(template) - data_end - 12))

    def test_built_package(self):
        if not PKG.exists():
            self.skipTest('q66 package not built yet')
        data = PKG.read_bytes()
        source = (OUT / 'main.lua').read_bytes()
        manifest = json.loads((OUT / 'manifest.json').read_text())
        meta = manifest['files'][PKG.name]
        self.assertEqual(len(data), meta['size'])
        self.assertEqual(hashlib.sha256(data).hexdigest(), meta['sha256'])
        self.assertEqual(data[0x28:0x34], b'000000399922')
        main, _ = parse(data)
        record = [r for r in main if r[0] == 5 and r[1] == LUA_ENTRY_ID][0]
        self.assertEqual(lua_blob(data, record)[1], source)
        self.assertNotIn(b'apps.json', data)
        self.assertNotIn(b'home.db', data)
        self.assertNotIn(b'CoolApk', data)
        self.assertNotIn(b'cleaner', data.lower())
        # Widget is labelled experimental in-app (user direction
        # 2026-12-19); the q66 target/version strings are present and
        # the Band 10 target string is not.
        self.assertIn('实验性'.encode(), data)
        self.assertIn(b'xiaomi-band-11-4.100.211', data)
        self.assertIn(b'4.100.211', data)
        self.assertNotIn(b'xiaomi-band-10-3.1.33', data)

    def test_address_table_consistency(self):
        # Every FW() entry in abi-q66.h must land inside the q66
        # firmware image (base 0x0c0c0000) with the Thumb bit set,
        # and the profile/bridge RAM constants must agree.
        abi = (ROOT / 'native/abi-q66.h').read_text()
        addrs = [int(x, 16) for x in re.findall(r'FW\((0x[0-9a-f]+)', abi)]
        self.assertGreaterEqual(len(addrs), 30)
        fw_len = 12386940
        for a in addrs:
            self.assertTrue(a & 1, hex(a))
            self.assertTrue(0x0c0c0000 <= (a & ~1) < 0x0c0c0000 + fw_len, hex(a))
        profile = json.loads((ROOT / 'tools/target-profile-q66.json').read_text())
        self.assertEqual(profile['target_id'], 'xiaomi-band-11-4.100.211')
        self.assertEqual(profile['umem_descriptor'], '0x3c356b40')
        self.assertEqual(profile['heap_start'], '0x3c356ca8')
        self.assertEqual(profile['heap_end'], '0x3cfefdf8')
        self.assertEqual(profile['mpu_bitmap'], '0x200f4ff8')
        bridge = (ROOT / 'native/bridge-q66.c').read_text()
        for needle in ('0x20084ec4u', '0x2008a0acu', '0x20083780',
                       '0x20083a0c', '0x200bd9bc', '0x200c3680u',
                       '0x0c590575u', 'app+0x3c', 'stub+0xc'):
            self.assertIn(needle, bridge)
        # Band 10 framework constants must not survive as code.
        for stale in ('0x20081738u', '0x20087174u', '0x200a2a98u',
                      'lua_page_init(obj)'):
            self.assertNotIn(stale, bridge)


if __name__ == '__main__':
    unittest.main(verbosity=2)
