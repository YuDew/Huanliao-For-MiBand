#!/usr/bin/env python3
"""环聊清理表盘包校验：独立 ID/标题、五样式共享一份 Lua、
包内无 apps.json/home.db、无混淆、体积为模板+小 Lua。"""
import hashlib
import json
import struct
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from watchface import entries, lua_blob

OUT = ROOT / 'dist-3.1.33' / 'cleaner'
PKG = OUT / 'o66cn-3.1.33-huanliao-cleaner-1.0.0.bin'


class PackageCleaner(unittest.TestCase):
    def test_built_package(self):
        if not PKG.exists():
            self.skipTest('cleaner package not built yet')
        data = PKG.read_bytes()
        source = (OUT / 'main.lua').read_bytes()
        self.assertEqual(source, (ROOT / 'lua' / 'cleaner.lua').read_bytes())
        manifest = json.loads((OUT / 'manifest.json').read_text())
        meta = manifest['files'][PKG.name]
        self.assertEqual(len(data), meta['size'])
        self.assertEqual(hashlib.sha256(data).hexdigest(), meta['sha256'])
        self.assertEqual(data[0x28:0x34], b'000000399922')
        self.assertTrue(data[0x68:0xA0].startswith('环聊清理'.encode()))
        template = (ROOT / 'firmware' / 'watchface-template.bin').read_bytes()
        # 模板 + 一份小 Lua，远小于 beta.34 的 1.74 MB。
        self.assertLess(len(data), len(template) + 64 * 1024)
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
        self.assertEqual(len({(r[4], r[5]) for r in scripts}), 1)
        for r in scripts:
            self.assertEqual(lua_blob(data, r)[2], source)
        # 清理范围写在可读源码里；系统文件路径绝不出现。
        self.assertIn('清理环聊资源'.encode(), data)
        self.assertIn(b'/data/bandchat', data)
        self.assertNotIn(b'apps.json', data)
        self.assertNotIn(b'home.db', data)
        self.assertNotIn(b'CoolApk', data)


if __name__ == '__main__':
    unittest.main(verbosity=2)
