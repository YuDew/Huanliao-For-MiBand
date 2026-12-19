#!/usr/bin/env python3
"""Build the BLE remote watchface: PIC bridge payload, Lua app and install package.

Two inputs are not part of this repository (see README): the target firmware
image, and the stock watchface container the package is repacked from.
"""
import argparse
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from elf_image import linked_binary
from watchface import repack
from watchface_q66 import repack_q66
import release as release_mod

WATCHFACE_ID = '000000399920'
WATCHFACE_TITLE = '迷路遥控'
REVISION = 'r8-minimal-sliders'
PACKAGE_NAME = 'o66cn-3.1.28-native-ble-r8.bin'
# Runtime image of the target: file offset 0 maps here in the code view.
IMAGE_BASE = 0x0c0a0000

# Firmware words fingerprinted into the build manifest in addition to the
# entries listed in native/abi.h: allocator wrappers, BLE callback dispatch
# sites, and the attribute type switch with its labels.
EXTRA_FINGERPRINTS = [
    0x0c121d0c, 0x0c121d1c,
    0x0c4c8320, 0x0c4c8358, 0x0c4c837c, 0x0c4c83ce, 0x0c4c83fe, 0x0c4c843c, 0x0c4c8498,
    0x0c4d573c, 0x0c4d574c, 0x0c4d57f0, 0x0c4d5800, 0x0c4d5834,
]

COMPILE_FLAGS = [
    '--target=arm-none-eabi', '-march=armv8-m.main', '-mthumb', '-mfloat-abi=soft',
    '-ffreestanding', '-fPIC', '-fno-builtin', '-fno-common', '-fno-stack-protector',
    '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-fno-jump-tables',
    '-ffunction-sections', '-fdata-sections', '-fstack-usage',
    '-Os', '-Wall', '-Wextra', '-Werror',
]


def strip_comments(src):
    """Remove Lua comments and blank lines for the shipped chunk.

    The GitHub source keeps its comments; the on-band chunk only
    pays parse time and flash for them. String and long-string
    literals are preserved byte for byte.
    """
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith('--', i):
            m = re.match(r'--\[(=*)\[', src[i:])
            if m:
                end = src.find(']' + m.group(1) + ']', i + m.end())
                i = n if end < 0 else end + 2 + len(m.group(1))
            else:
                end = src.find('\n', i)
                i = n if end < 0 else end
            continue
        if c in '\'"':
            j = i + 1
            while j < n:
                if src[j] == '\\':
                    j += 2
                elif src[j] == c:
                    j += 1
                    break
                else:
                    j += 1
            out.append(src[i:j]); i = j; continue
        m = re.match(r'\[(=*)\[', src[i:])
        if m:
            end = src.find(']' + m.group(1) + ']', i + m.end())
            j = n if end < 0 else end + 2 + len(m.group(1))
            out.append(src[i:j]); i = j; continue
        out.append(c); i += 1
    lines = [ln.rstrip() for ln in ''.join(out).split('\n')]
    return '\n'.join(ln for ln in lines if ln.strip()) + '\n'


def run(*args):
    subprocess.run([str(x) for x in args], check=True)


def lua(value):
    """Serialize a Python value as a Lua literal for the loader profile."""
    if isinstance(value, dict):
        return '{' + ',\n'.join(f'[{json.dumps(k)}]={lua(v)}' for k, v in value.items()) + '}'
    if isinstance(value, list):
        return '{' + ','.join(lua(x) for x in value) + '}'
    if isinstance(value, str):
        return json.dumps(value)
    if type(value) is int:
        return str(value)
    raise ValueError(f'unsupported Lua value {value!r}')


def metadata(firmware, profile_path, image_base=IMAGE_BASE):
    """Target profile, plus the firmware words every recovered entry depends on."""
    profile = json.loads(Path(profile_path).read_text())
    if profile['schema'] != 1:
        raise ValueError('unsupported target profile schema')
    if hashlib.sha256(firmware).hexdigest() != profile['firmware_sha256']:
        raise ValueError('firmware SHA-256 mismatch')
    result = {k: v for k, v in profile.items() if k != 'fingerprint_spans'}
    result.update({k: int(v, 16) for k, v in result.items() if isinstance(v, str) and v.startswith('0x')})
    result['fingerprints'] = []
    for item in profile['fingerprint_spans']:
        address, size = int(item['address'], 16), item['size']
        offset = address - image_base
        if address % 4 or size % 4 or not 4 <= size <= 256 or not 0 <= offset <= len(firmware) - size:
            raise ValueError('invalid fingerprint span')
        result['fingerprints'].append(dict(address=address, words=list(struct.unpack_from(f'<{size // 4}I', firmware, offset))))
    return result


def build(out, firmware_path, template_path, profile_path=None, abi_path=None,
          loader_path=None, package_name=None, revision=None, extra_fingerprints=None,
          app=None, face_id=None, title=None, release=False, version=None,
          obfuscate=True, icon_path=None, bridge_path=None,
          image_base=IMAGE_BASE, container='o66'):
    out, work = Path(out), Path(out) / 'build'
    out.mkdir(parents=True, exist_ok=True)
    work.mkdir(exist_ok=True)
    firmware = Path(firmware_path).read_bytes()
    profile = metadata(firmware, profile_path or ROOT / 'tools/target-profile.json', image_base)
    if package_name is None:
        package_name = PACKAGE_NAME
    if revision is None:
        revision = REVISION
    if extra_fingerprints is None:
        extra_fingerprints = EXTRA_FINGERPRINTS
    if app is None:
        app = 'remote'
    if app not in ('remote', 'p2b'):
        raise ValueError('unknown app ' + app)
    if face_id is None:
        face_id = WATCHFACE_ID
    if title is None:
        title = WATCHFACE_TITLE
    if loader_path is None:
        loader_path = ROOT / 'lua/loader.lua'

    abi_file = Path(abi_path or ROOT / 'native/abi.h')
    abi = abi_file.read_text()
    addresses = set(int(x, 16) & ~3 for x in re.findall(r'FW\((0x[0-9a-f]+)', abi))
    addresses = sorted(addresses | {a & ~3 for a in extra_fingerprints})
    evidence = []
    for address in addresses:
        data = firmware[address - image_base:address - image_base + 16]
        profile['fingerprints'].append(dict(address=address, words=list(struct.unpack('<4I', data))))
        evidence.append(dict(address=f'0x{address:08x}', bytes=data.hex(), sha256=hashlib.sha256(data).hexdigest()))

    # bridge.c does `#include "abi.h"`, which resolves against its own directory
    # (native/) before any -I path, so the selected ABI header cannot be chosen
    # with -I alone. Stage copies of the C sources next to the selected header
    # as abi.h and compile those; native/abi.h itself is never touched.
    src_dir = work / 'native-src'
    src_dir.mkdir(exist_ok=True)
    (src_dir / 'abi.h').write_text(abi)
    staged = []
    for source in (ROOT / 'native/entry.S', Path(bridge_path or ROOT / 'native/bridge.c')):
        staged.append(src_dir / source.name)
        (src_dir / source.name).write_bytes(source.read_bytes())
    if staged[1].name != 'bridge.c':
        (src_dir / 'bridge.c').write_bytes(staged[1].read_bytes())
        staged[1] = src_dir / 'bridge.c'
    objects = []
    for source in staged:
        obj = work / (source.stem + '.o')
        run(os.environ.get('CC', 'clang'), *COMPILE_FLAGS, '-I', src_dir, '-I', ROOT / 'native',
            '-c', source, '-o', obj)
        objects.append(obj)
    elf = work / 'payload.elf'
    run('ld.lld', '-static', '--gc-sections', '--emit-relocs', '-e', 'o66_entry',
        '-T', ROOT / 'native/payload.ld', '-o', elf, *objects)
    image = linked_binary(elf)
    image += bytes(-len(image) % 4)
    assert 128 <= len(image) <= 32768 and image[4:8] == bytes(4)
    profile.update(image_size=len(image), image_crc=zlib.crc32(image))
    (out / 'payload.bin').write_bytes(image)
    (out / 'profile.lua').write_text('return ' + lua(profile) + '\n')
    (out / 'abi-evidence.json').write_text(
        json.dumps(dict(firmware_sha256=profile['firmware_sha256'], spans=evidence), indent=2) + '\n')

    # The watchface runs as a single Lua chunk: every module is inlined in the
    # order the entry script expects. The p2b server test app only needs the
    # transport; test19 p2b inlines protocol/session too (client role).
    source = 'local native=(function()\n' + Path(loader_path).read_text() + '\nend)()\n'
    source += 'local profile=' + lua(profile) + '\n'
    # Lazy payload decode: hex->bytes for ~9.8 KB ran at every
    # chunk load (installer face and app open) and delayed the
    # first screen. `image` is a thunk; transport decodes it on
    # first use (install tap / session boot), not at load.
    source += 'local image_hex=' + json.dumps(image.hex()) + '\n'
    source += ('local image_cache=nil\n'
               'local function image()\n'
               ' if not image_cache then\n'
               '  local parts={}\n'
               '  for i=1,#image_hex,2 do\n'
               '   parts[#parts+1]=string.char(tonumber(image_hex:sub(i,i+1),16))\n'
               '  end\n'
               '  image_cache=table.concat(parts)\n'
               ' end\n'
               ' return image_cache\n'
               'end\n')
    source += 'local BLE=(function()\n' + (ROOT / 'lua/transport.lua').read_text() + '\nend)()\n'
    if app == 'remote':
        source += 'local P=(function()\n' + (ROOT / 'lua/protocol.lua').read_text() + '\nend)()\n'
        source += 'local Session=(function()\n' + (ROOT / 'lua/session.lua').read_text() + '\nend)()\n'
        source += 'local Display=(function()\n' + (ROOT / 'lua/display.lua').read_text() + '\nend)()\n'
        source += (ROOT / 'lua/main.lua').read_text()
    else:
        # test19 dual role: p2b_main also drives the client session.
        # test20: chat layer (framing/ack/history) inlined too.
        # test21/22: the installer face embeds the app shell source
        # (same modules + p2b_main in BANDCHAT_APP_MODE) as a string;
        # at install time Lua writes it to /data/bandchat/app.lua,
        # which the injected app page's native handler runs by
        # absolute path (test22; test21 used the watchface dir and
        # black-screened after a face switch). The shell itself
        # carries no embedded copy.
        modules = ''
        modules += 'local P=(function()\n' + (ROOT / 'lua/protocol.lua').read_text() + '\nend)()\n'
        modules += 'local Session=(function()\n' + (ROOT / 'lua/session.lua').read_text() + '\nend)()\n'
        modules += 'local Chat=(function()\n' + (ROOT / 'lua/chat.lua').read_text() + '\nend)()\n'
        # test24: Chinese/English IME (pinyin candidates + EN).
        modules += 'local Ime=(function()\n' + (ROOT / 'lua/ime.lua').read_text() + '\nend)()\n'
        main_src = (ROOT / 'lua/p2b_main.lua').read_text()
        if release:
            # Public test build: friendly UI, no diagnostics,
            # obfuscated chunks (tools/release.py). The installer
            # chunk omits the chat modules entirely (install-only
            # face; p2b_main guards its Chat load to app mode),
            # which also cuts installer parse time and size.
            ver = version or '1.0.0-beta.1'
            flags = ("BANDCHAT_RELEASE=true\nBANDCHAT_VERSION='"
                     + ver + "'\n")
            shell_plain = flags + source + modules \
                + 'BANDCHAT_APP_MODE=true\n' + main_src
            if obfuscate:
                shell = release_mod.transform(shell_plain)
                release_mod.verify(shell_plain, shell)
            else:
                # Open-source build (release-2): readable chunk,
                # comments stripped for size/parse speed only.
                shell = strip_comments(shell_plain)
            installer_plain = flags + source
            if icon_path and Path(icon_path).exists():
                icon_hex = Path(icon_path).read_bytes().hex()
                installer_plain += 'local ICON_BIN_HEX=' \
                    + json.dumps(icon_hex) + '\n'
            esc = shell.replace('\\', '\\\\').replace('"', '\\"')
            esc = esc.replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t')
            installer_plain += 'local APP_SHELL_SRC="' + esc + '"\n'
            # Integrity: installer refuses a tampered shell blob.
            # CRC32 over the shell, constant split in two halves.
            crc = zlib.crc32(shell.encode())
            installer_plain += (
                'local SHELL_CRC=(%d~%d)\n' % (crc ^ 0x5a5a5a5a, 0x5a5a5a5a))
            installer_plain += main_src
            if obfuscate:
                source = release_mod.transform(installer_plain)
                release_mod.verify(installer_plain, source)
            else:
                source = strip_comments(installer_plain)
        # test23: shell first line appends the S1 boot.log stage
        # marker before any module loads, so a crash inside
        # module init is distinguishable from handler/shell/UI.
        if not release:
            s1 = ("do local ok,f=pcall(io.open,'/data/bandchat/boot.log','ab')"
                  " if ok and f then pcall(function()f:write('S1 shell-start\\n');f:close()end) end end\n")
            shell = s1 + source + modules + 'BANDCHAT_APP_MODE=true\n' + main_src
            source += modules
        # Lua string literal: json.dumps would emit \uXXXX escapes
        # Lua cannot parse; escape only what Lua needs, keep UTF-8.
        if not release:
            esc = shell.replace('\\', '\\\\').replace('"', '\\"')
            esc = esc.replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t')
            source += 'local APP_SHELL_SRC="' + esc + '"\n'
            source += main_src
    (out / 'main.lua').write_text(source)
    run('luac5.4', '-p', out / 'main.lua')
    if app == 'p2b':
        (out / 'bandchat_app.lua').write_text(shell)
        run('luac5.4', '-p', out / 'bandchat_app.lua')
    pack = repack_q66 if container == 'q66' else repack
    (out / package_name).write_bytes(pack(Path(template_path).read_bytes(), source.encode(),
                                           face_id=face_id, title=title))

    names = ['payload.bin', 'profile.lua', 'abi-evidence.json', 'main.lua', package_name]
    manifest = dict(revision=revision, target=profile['target_id'], firmware_sha256=profile['firmware_sha256'],
                    device_status='NOT_PROBED', image_size=len(image), image_crc=zlib.crc32(image),
                    watchface_id=face_id,
                    files={n: dict(size=(out / n).stat().st_size,
                                   sha256=hashlib.sha256((out / n).read_bytes()).hexdigest()) for n in names})
    (out / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    print(json.dumps(manifest, indent=2))
    return manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--firmware', type=Path,
                        default=Path(os.environ.get('O66_FIRMWARE', ROOT / 'firmware/vela_ap.bin')))
    parser.add_argument('--template', type=Path,
                        default=Path(os.environ.get('O66_WATCHFACE_TEMPLATE', ROOT / 'firmware/watchface-template.bin')))
    parser.add_argument('--output', type=Path, default=ROOT / 'dist')
    parser.add_argument('--profile', type=Path, default=None,
                        help='target profile JSON (default: tools/target-profile.json, i.e. 3.1.28)')
    parser.add_argument('--abi', type=Path, default=None,
                        help='native ABI header with FW() addresses (default: native/abi.h)')
    parser.add_argument('--loader', type=Path, default=None,
                        help='Lua loader module (default: lua/loader.lua)')
    parser.add_argument('--package', default=None,
                        help='install package file name (default: o66cn-3.1.28-native-ble-r8.bin)')
    parser.add_argument('--revision', default=None)
    parser.add_argument('--extra-fingerprints', type=Path, default=None,
                        help='JSON list of hex addresses, e.g. tools/extra-fingerprints-3.1.33.json')
    parser.add_argument('--app', default=None,
                        help='Lua app to inline: remote (default) or p2b (GATT-server test)')
    parser.add_argument('--face-id', default=None,
                        help='12-digit watchface ID (default: 000000399920)')
    parser.add_argument('--title', default=None,
                        help='watchface title (default: 迷路遥控)')
    parser.add_argument('--release', action='store_true',
                        help='public test build: no diagnostics, obfuscated')
    parser.add_argument('--no-obfuscate', action='store_true',
                        help='release UI but readable chunks (open source)')
    parser.add_argument('--icon', type=Path, default=None,
                        help='icon.bin to embed in the installer')
    parser.add_argument('--bridge', type=Path, default=None,
                        help='native bridge C source (default: native/bridge.c)')
    parser.add_argument('--image-base', type=lambda x: int(x, 0), default=IMAGE_BASE,
                        help='firmware code-view base (default: 0x0c0a0000)')
    parser.add_argument('--container', default='o66', choices=('o66', 'q66'),
                        help='watchface container repack variant')
    parser.add_argument('--version', default=None,
                        help='release version string shown on band')
    args = parser.parse_args()
    extra = None
    if args.extra_fingerprints is not None:
        extra = [int(x, 16) for x in json.loads(Path(args.extra_fingerprints).read_text())]
    build(args.output.resolve(), args.firmware, args.template,
          profile_path=args.profile, abi_path=args.abi, loader_path=args.loader,
          package_name=args.package, revision=args.revision, extra_fingerprints=extra,
          app=args.app, face_id=args.face_id, title=args.title,
          release=args.release, version=args.version,
          obfuscate=not args.no_obfuscate, icon_path=args.icon,
          bridge_path=args.bridge, image_base=args.image_base,
          container=args.container)


if __name__ == '__main__':
    main()
