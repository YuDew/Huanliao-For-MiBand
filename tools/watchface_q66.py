"""Repack the Monika Band 11 (q66) Lua watchface container for Huanliao.

Template provenance: sf-yuzifu/Monika release/monika-band11.bin
(GPL-3.0), downloaded 2026-12-19 via the AstroBox official index;
see band11-template/SOURCE.md. Only the container structure is
reused: every Monika asset payload (kind-5 PNGs, AOD bitmaps and
the selector preview pixels) is zeroed in the output, the AOD
screen's draw count is set to 0 (blank AOD, so no native draw
node can reference a zeroed bitmap), and the single Lua entry the
main screen's draw node points at is repointed to one appended
copy of our installer chunk. The template's own Lua is never
executed or copied; its entry is replaced, not retained.

Container layout (read-only parse of the sample, 2026-12-19):
magic 5a a5 34 12; face ID 12 ASCII digits at 0x28; title at
0x68; screen count low u16 at 0x1c (=2: main + AOD); data_end
(preview section offset) at 0x20. Main-screen descriptor at
0xa0: 16-byte header then 10 {count, table} pairs at 0xb0
(kind 0 draw list count 1 -> node tag 0x05000011; kind 5 file
table count 40 at 0x168, entry 17 is the Lua script). AOD
descriptor header at 0x100 (8 bytes) then 10 pairs at 0x108
(kind 0 count 11, kinds 2/3/7 bitmap tables). Resource entries
are 16 bytes {tag, flags, offset, size}; kind-5 blobs are
20-byte header (3-byte data length + 1-byte name length + 16
zero bytes) + name + data, same as tools/watchface.py.
"""
import hashlib
import struct

TEMPLATE_SHA256 = ("2d66ba489c31770bef3f15f5f7f168bba8e39f01fedaa33db"
                   "67711691cd30242")
FACE_ID = "000000399922"
LUA_NAME = b"_lua/huanliao/main.lua"
MAIN_PAIRS = 0xB0
AOD_PAIRS = 0x108
LUA_ENTRY_ID = 17


def _pairs(data, base):
    return [struct.unpack_from("<II", data, base + kind * 8)
            for kind in range(10)]


def _entries(data, base):
    for kind, (count, table) in enumerate(_pairs(data, base)):
        if table + count * 16 > len(data):
            raise ValueError("resource table outside container")
        for index in range(count):
            entry = table + index * 16
            tag, flags, offset, size = struct.unpack_from(
                "<4I", data, entry)
            if tag >> 24 != kind or offset + size > len(data):
                raise ValueError("invalid resource entry")
            yield kind, tag & 0xFFFFFF, entry, offset, size


def lua_blob(data, record):
    _, _, _, offset, size = record
    blob = data[offset:offset + size]
    if len(blob) < 20:
        raise ValueError("truncated Lua blob")
    length, name_length = int.from_bytes(blob[:3], "little"), blob[3]
    if len(blob) != 20 + name_length + length or blob[4:20] != bytes(16):
        raise ValueError("unsupported Lua blob layout")
    return blob[20:20 + name_length], blob[20 + name_length:]


def parse(data):
    """Validate the q66 container shape; return (main, aod) records."""
    if data[:4] != bytes.fromhex("5a a5 34 12"):
        raise ValueError("unsupported watchface magic")
    if struct.unpack_from("<H", data, 0x1C)[0] != 2:
        raise ValueError("expected main + AOD screens")
    main = list(_entries(data, MAIN_PAIRS))
    aod = list(_entries(data, AOD_PAIRS))
    draws = [r for r in main if r[0] == 0]
    if len(draws) != 1:
        raise ValueError("expected one main draw node")
    node_tag = struct.unpack_from("<I", data, draws[0][3])[0]
    if node_tag != (5 << 24) | LUA_ENTRY_ID:
        raise ValueError("main draw node does not point at the Lua entry")
    return main, aod


def repack_q66(template, source, *, face_id=FACE_ID, title="环聊"):
    if hashlib.sha256(template).hexdigest() != TEMPLATE_SHA256:
        raise ValueError("template differs from the analyzed Monika sample")
    if len(source) >= 1 << 24:
        raise ValueError("Lua entry exceeds 24-bit size")
    if len(face_id) != 12 or not face_id.isascii() or not face_id.isdigit():
        raise ValueError("watchface ID must be 12 ASCII digits")
    if len(title.encode()) > 55:
        raise ValueError("watchface title too long")
    main, aod = parse(template)
    result = bytearray(template)
    result[0x28:0x68] = face_id.encode().ljust(64, b"\0")
    result[0x68:0xA0] = title.encode().ljust(56, b"\0")

    # Zero every template asset payload; keep tables/headers so all
    # offsets stay valid. Kind-5 blobs keep their name header (the
    # installer Lua never references these files); AOD bitmap
    # payloads and the preview pixels are zeroed whole.
    for kind, ident, entry, offset, size in main:
        if kind == 5 and ident != LUA_ENTRY_ID:
            name, _ = lua_blob(template, (kind, ident, entry, offset, size))
            # Rename in place (same length): no template asset names
            # survive into the shipped container.
            result[offset + 20:offset + 20 + len(name)] = \
                name.replace(b"monika", b"huanli")
            start = offset + 20 + len(name)
            result[start:offset + size] = bytes(offset + size - start)
    for kind, ident, entry, offset, size in aod:
        if kind in (2, 3, 7):
            result[offset:offset + size] = bytes(size)
    data_end = struct.unpack_from("<I", template, 0x20)[0]
    preview_size = struct.unpack_from("<I", template, data_end + 8)[0]
    if data_end + 12 + preview_size != len(template):
        raise ValueError("unexpected preview section layout")
    result[data_end + 12:] = bytes(preview_size)

    # Blank AOD: no draw nodes, so nothing references zeroed bitmaps
    # and no second Lua worker can start (AOD cannot run Lua anyway).
    struct.pack_into("<I", result, AOD_PAIRS, 0)

    # One appended installer chunk; the Lua entry points at it.
    blob = (len(source).to_bytes(3, "little") + bytes([len(LUA_NAME)])
            + bytes(16) + LUA_NAME + source)
    lua_entry = [r for r in main if r[0] == 5 and r[1] == LUA_ENTRY_ID][0]
    struct.pack_into("<II", result, lua_entry[2] + 8, len(result), len(blob))
    result.extend(blob)

    main2, _ = parse(bytes(result))
    record = [r for r in main2 if r[0] == 5 and r[1] == LUA_ENTRY_ID][0]
    name, payload = lua_blob(bytes(result), record)
    assert name == LUA_NAME and payload == source
    return bytes(result)
