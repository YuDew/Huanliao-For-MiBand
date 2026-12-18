#!/usr/bin/env python3
"""Build the standalone 环聊清理 watchface package.

Reuses the analyzed o66cn template container (tools/watchface.py):
the five normal styles share one appended Lua blob, so the package
is template (~1.30 MB) + a few KB of readable cleaner Lua. No
native payload, no obfuscation.
"""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from watchface import repack

FACE_ID = '000000399922'  # distinct from 环聊 000000399921
TITLE = '环聊清理'
PACKAGE = 'o66cn-3.1.33-huanliao-cleaner-1.0.0.bin'
OUT = ROOT / 'dist-3.1.33' / 'cleaner'


def build(out=OUT):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    source = (ROOT / 'lua' / 'cleaner.lua').read_bytes()
    (out / 'main.lua').write_bytes(source)
    subprocess.run(['luac5.4', '-p', str(out / 'main.lua')], check=True)
    template = (ROOT / 'firmware' / 'watchface-template.bin').read_bytes()
    package = repack(template, source, face_id=FACE_ID, title=TITLE)
    (out / PACKAGE).write_bytes(package)
    manifest = {
        'name': TITLE,
        'version': '1.0.0',
        'watchface_id': FACE_ID,
        'device_status': 'NOT_PROBED',
        'files': {
            name: {
                'size': (out / name).stat().st_size,
                'sha256': hashlib.sha256((out / name).read_bytes()).hexdigest(),
            }
            for name in ('main.lua', PACKAGE)
        },
    }
    (out / 'manifest.json').write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    print(json.dumps(manifest, indent=2, ensure_ascii=False))
    return manifest


if __name__ == '__main__':
    build()
