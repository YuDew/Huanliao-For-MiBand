#!/usr/bin/env python3
"""环聊 app icon: programmatic drawing + LVGL .bin conversion.

Format evidence (firmware/vela_ap.bin, 3.1.33, read-only analysis):
- quickapp_make_icon_url (file 0x24b050): an icon named *.png is decoded
  and re-written as the same name with .bin, then the .bin path is used;
  on failure it falls back to the .png path.
- The .bin writer (file 0x2ddae4) writes a 12-byte lv_image_header_t
  (byte0 forced to 0x19 = LV_IMAGE_HEADER_MAGIC, byte1 = color format,
  u16 flags, u16 w, u16 h, u16 stride, u16 reserved) followed by the
  raw pixel data (data_size bytes).  Stride 0 is filled in by
  lv_draw_buf_width_to_stride(w, cf) when a callback is registered.
- lv_bin_decoder_info (file 0x201ae0) accepts extension "bin"/"rle",
  checks magic 0x19, and legacy-converts older headers.  Its wrapper
  rejects compressed (flags bit3) indexed formats and normalises
  cf 7/8/9 (I1/I2/I4) to cf 0x0a (I8).
- The vg_lite decoder_open_file (file 0x201d08) reads the header,
  then a palette for indexed formats (I1:8B, I2:16B, I4:64B,
  I8:1024B of lv_color32 entries), then raw rows of src_stride bytes.
- launcher_page_insert_icon (file 0x21b8c0) displays the icon in a
  112x112 box scaled to 100px; a 112x112 source needs no scaling
  (scale = 25600/w otherwise).

Color formats used here (LVGL 9 lv_color_format_t):
  I8       cf=0x0a, 1024B palette (B,G,R,A per entry) + 1 index/px.
           cf and palette size are directly proven above; smallest.
  ARGB8888 cf=0x10, 4B/px in B,G,R,A byte order (lv_color32_t layout).
           cf value from the LVGL 9 enum, consistent with the proven
           neighbours (I1..I8 = 7..10, A8 = 0x0e, RGB565A8 = 0x14).

Palette/pixel RGB is premultiplied by alpha: correct if the decoder
blends premultiplied, and only darkens the 1px AA edge if it does not.
Fully transparent pixels are (0,0,0,0) either way.

Usage:
  python3 tools/make_icon.py                 # assets/icon.{png,svg,bin}
  python3 tools/make_icon.py --format argb8888 --out /tmp/icon.bin
  python3 tools/make_icon.py --input other.png --size 112
  python3 tools/make_icon.py --swap-rb       # if R/B look swapped on band
"""
import argparse
import base64
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"

# --- design (512 canvas, drawn at 4x and downscaled) -------------------
# beta.28: user chose the green ring-bubble artwork (band ring
# whose outline is a speech bubble), cropped to a circle with
# a blue background. draw_ring_bubble() extracts the white
# glyph from the chosen source image and re-composites it on
# a blue gradient disc; draw_icon() below is the beta.16
# blue-purple bubble kept for reference.
BG_TOP = (0x2E, 0x7C, 0xFF)      # HyperOS blue, top-left
BG_BOTTOM = (0x0B, 0x5C, 0xFF)   # deeper blue, bottom-right
BUBBLE = (0xFF, 0xFF, 0xFF)
DISC_R = 250                     # circular base, 6px margin
BUBBLE_BOX = (112, 126, 400, 352)    # white bubble body
BUBBLE_R = 104
TAIL = [(168, 318), (128, 428), (258, 352)]   # bubble tail, bottom-left
CENTER = (256, 239)              # ring centre inside the bubble
R_OUT, R_IN = 80, 50             # ring radii; stroke 30 (~6.6px @112)
DOT_R = 17                       # centre dot


def draw_icon(size=512, ss=4):
    """Return an RGBA PIL image of the icon at `size` px."""
    s = size * ss
    k = s / 512.0
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))

    # diagonal gradient (top-left blue -> bottom-right blue-purple),
    # built at canvas size and upscaled; it is smooth either way
    g = Image.new("RGBA", (512, 512))
    g.putdata([tuple(round(BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i])
                            * (x + y) / 1022) for i in range(3)) + (255,)
               for y in range(512) for x in range(512)])
    grad = g.resize((s, s), Image.BICUBIC)
    # circular base
    mask = Image.new("L", (s, s), 0)
    c = 256 * k
    ImageDraw.Draw(mask).ellipse(
        [c - DISC_R * k, c - DISC_R * k, c + DISC_R * k, c + DISC_R * k],
        fill=255)
    img.paste(grad, (0, 0), mask)

    d = ImageDraw.Draw(img)
    # solid white bubble: tail first, body overlaps its root
    d.polygon([(x * k, y * k) for x, y in TAIL], fill=BUBBLE + (255,))
    d.rounded_rectangle([v * k for v in BUBBLE_BOX], radius=BUBBLE_R * k,
                        fill=BUBBLE + (255,))
    # gradient ring inside the bubble: paste gradient disc, punch the
    # middle back to white, then the gradient centre dot
    cx, cy = CENTER[0] * k, CENTER[1] * k
    disc = Image.new("L", (s, s), 0)
    ImageDraw.Draw(disc).ellipse(
        [cx - R_OUT * k, cy - R_OUT * k, cx + R_OUT * k, cy + R_OUT * k],
        fill=255)
    img.paste(grad, (0, 0), disc)
    d = ImageDraw.Draw(img)
    d.ellipse([cx - R_IN * k, cy - R_IN * k,
               cx + R_IN * k, cy + R_IN * k], fill=BUBBLE + (255,))
    dot = Image.new("L", (s, s), 0)
    ImageDraw.Draw(dot).ellipse(
        [cx - DOT_R * k, cy - DOT_R * k, cx + DOT_R * k, cy + DOT_R * k],
        fill=255)
    img.paste(grad, (0, 0), dot)
    return img.resize((size, size), Image.LANCZOS)


def draw_ring_bubble(src_path, size=512):
    """beta.28 chosen icon: white ring-bubble glyph extracted
    from the source artwork, on a circular blue gradient disc
    (transparent corners). The glyph is near-white on green,
    so alpha follows the min channel; the green field and the
    white page corners both drop out except the glyph itself,
    which is cropped by its bounding box first."""
    src = Image.open(src_path).convert("RGB")
    w, h = src.size
    # Mask the page corners: only the central artwork counts.
    px = src.load()
    mask = Image.new("L", (w, h), 0)
    mp = mask.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            a = (min(r, g, b) - 90) * 255 // 140
            mp[x, y] = max(0, min(255, a))
    # Glyph bbox ignoring the outer 4% frame (page corners).
    m = int(w * 0.04)
    box = mask.crop((m, m, w - m, h - m)).getbbox()
    box = (box[0] + m, box[1] + m, box[2] + m, box[3] + m)
    glyph = Image.new("RGBA", (box[2] - box[0], box[3] - box[1]),
                      (255, 255, 255, 0))
    glyph.putalpha(mask.crop(box))
    # Blue diagonal-gradient disc, transparent outside.
    g = Image.new("RGBA", (512, 512))
    g.putdata([tuple(round(BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i])
                            * (x + y) / 1022) for i in range(3)) + (255,)
               for y in range(512) for x in range(512)])
    img = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    disc = Image.new("L", (512, 512), 0)
    ImageDraw.Draw(disc).ellipse([6, 6, 506, 506], fill=255)
    img.paste(g, (0, 0), disc)
    # Glyph centred, ~78% of the disc so it reads at 112px.
    target = 400
    gw, gh = glyph.size
    scale = target / max(gw, gh)
    glyph = glyph.resize((round(gw * scale), round(gh * scale)),
                         Image.LANCZOS)
    img.alpha_composite(glyph, ((512 - glyph.width) // 2,
                                (512 - glyph.height) // 2))
    # beta.29: the extracted mask also catches the white page
    # corners inside the glyph bbox; scaled up they landed as
    # white dots just outside the disc (hardware photo
    # 2026-12-19, four corners). Re-apply the disc mask to the
    # finished image so nothing survives outside the circle,
    # and drop near-transparent residue everywhere.
    alpha = img.getchannel("A").point(
        lambda a: 0 if a < 24 else a)
    from PIL import ImageChops
    img.putalpha(ImageChops.multiply(alpha, disc))
    return img.resize((size, size), Image.LANCZOS)


def write_svg(path):
    """Same geometry as a standalone SVG (for the repo / README)."""
    tail = " ".join(f"{x},{y}" for x, y in TAIL)
    bx, by, bx2, by2 = BUBBLE_BOX
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#{BG_TOP[0]:02x}{BG_TOP[1]:02x}{BG_TOP[2]:02x}"/>
      <stop offset="1" stop-color="#{BG_BOTTOM[0]:02x}{BG_BOTTOM[1]:02x}{BG_BOTTOM[2]:02x}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="256" r="{DISC_R}" fill="url(#bg)"/>
  <polygon points="{tail}" fill="#ffffff"/>
  <rect x="{bx}" y="{by}" width="{bx2 - bx}" height="{by2 - by}"
        rx="{BUBBLE_R}" fill="#ffffff"/>
  <circle cx="{CENTER[0]}" cy="{CENTER[1]}" r="{(R_OUT + R_IN) // 2}"
          fill="none" stroke="url(#bg)" stroke-width="{R_OUT - R_IN}"/>
  <circle cx="{CENTER[0]}" cy="{CENTER[1]}" r="{DOT_R}" fill="url(#bg)"/>
</svg>
'''
    Path(path).write_text(svg)


# --- LVGL .bin conversion ------------------------------------------------

def _premul(r, g, b, a):
    return (r * a // 255, g * a // 255, b * a // 255, a)


def to_argb8888(img, swap_rb=False):
    w, h = img.size
    px = img.convert("RGBA").tobytes()
    out = bytearray(w * h * 4)
    for i in range(w * h):
        r, g, b, a = px[i * 4:i * 4 + 4]
        r, g, b, a = _premul(r, g, b, a)
        if swap_rb:
            r, b = b, r
        out[i * 4:i * 4 + 4] = bytes((b, g, r, a))
    header = struct.pack("<BBHHHHH", 0x19, 0x10, 0, w, h, w * 4, 0)
    return header + bytes(out)


def to_i8(img, swap_rb=False):
    """Quantise to <=255 colours + transparent index 0."""
    w, h = img.size
    rgba = img.convert("RGBA")
    # Reserve index 0 for (near-)transparent; quantise the rest with
    # alpha kept so AA edge colours get their own palette entries.
    q = rgba.quantize(colors=255, method=Image.Quantize.FASTOCTREE)
    pal = q.getpalette()  # RGB triples, alpha dropped by quantize
    # Recover per-entry alpha as the mean alpha of pixels using it.
    idx = list(q.getdata())
    alpha_sum = [0] * 256
    alpha_n = [0] * 256
    src = list(rgba.getdata())
    for i, (_, _, _, a) in zip(idx, src):
        alpha_sum[i] += a
        alpha_n[i] += 1
    entries = []
    for i in range(255):
        r, g, b = pal[i * 3:i * 3 + 3]
        a = round(alpha_sum[i] / alpha_n[i]) if alpha_n[i] else 0
        # beta.29: a palette entry averaging near-transparent
        # must be fully transparent, not white-with-alpha-4:
        # decoders that blend differently showed it as white
        # corner dots on hardware.
        if a < 24:
            entries.append((0, 0, 0, 0))
        else:
            entries.append(_premul(r, g, b, a))
    # Remap: index 0 = transparent, old i -> i+1; force low-alpha
    # pixels to transparent so corners stay clean.
    remap = [i + 1 for i in range(255)]
    out_idx = bytearray(w * h)
    for n, (i, (_, _, _, a)) in enumerate(zip(idx, src)):
        out_idx[n] = 0 if a < 24 else remap[i]
    palette = bytearray(1024)
    for i, (r, g, b, a) in enumerate(entries):
        if swap_rb:
            r, b = b, r
        palette[(i + 1) * 4:(i + 1) * 4 + 4] = bytes((b, g, r, a))
    header = struct.pack("<BBHHHHH", 0x19, 0x0A, 0, w, h, w, 0)
    return header + bytes(palette) + bytes(out_idx)


def decode_bin(data):
    """Parse a .bin back to RGBA (self-check; un-premultiplies)."""
    magic, cf, flags, w, h, stride, _ = struct.unpack_from(
        "<BBHHHHH", data, 0)
    assert magic == 0x19, f"bad magic {magic:#x}"
    img = Image.new("RGBA", (w, h))
    px = []
    if cf == 0x10:
        body = data[12:]
        for y in range(h):
            for x in range(w):
                b, g, r, a = body[y * stride + x * 4:
                                  y * stride + x * 4 + 4]
                px.append((r, g, b, a))
    elif cf == 0x0A:
        pal = data[12:12 + 1024]
        body = data[12 + 1024:]
        for y in range(h):
            for x in range(w):
                i = body[y * stride + x]
                b, g, r, a = pal[i * 4:i * 4 + 4]
                px.append((r, g, b, a))
    else:
        raise ValueError(f"unsupported cf {cf:#x}")
    # un-premultiply for comparison with the source
    out = []
    for r, g, b, a in px:
        if a in (0, 255):
            out.append((r, g, b, a))
        else:
            out.append(tuple(min(255, c * 255 // a) for c in (r, g, b))
                       + (a,))
    img.putdata(out)
    return img, cf, flags, stride


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--format", choices=("i8", "argb8888"), default="i8")
    ap.add_argument("--size", type=int, default=112,
                    help="icon.bin edge length (launcher box is 112)")
    ap.add_argument("--input", type=Path, default=None,
                    help="convert this PNG instead of drawing")
    ap.add_argument("--ring-bubble", type=Path, default=None,
                    help="beta.28 chosen artwork: extract its white "
                         "ring-bubble glyph onto a blue disc")
    ap.add_argument("--out", type=Path, default=None,
                    help="icon.bin output (default assets/icon.bin)")
    ap.add_argument("--swap-rb", action="store_true",
                    help="swap R/B if colours look swapped on the band")
    args = ap.parse_args(argv)

    ASSETS.mkdir(exist_ok=True)
    if args.input:
        src = Image.open(args.input).convert("RGBA")
    elif args.ring_bubble:
        src = draw_ring_bubble(args.ring_bubble, 512)
        src.save(ASSETS / "icon.png")
        prev = Image.new("RGBA", (112 * 2 + 24, 112 + 56 + 28 + 32),
                         (0, 0, 0, 0))
        for col, bg in enumerate(((24, 24, 24, 255), (245, 245, 245, 255))):
            panel = Image.new("RGBA", (112, prev.height), bg)
            y = 8
            for sz in (112, 56, 28):
                panel.alpha_composite(
                    src.resize((sz, sz), Image.LANCZOS), (0, y))
                y += sz + 8
            prev.alpha_composite(panel, (8 + col * 120, 0))
        prev.save(ASSETS / "icon-preview.png")
    else:
        src = draw_icon(512)
        src.save(ASSETS / "icon.png")
        write_svg(ASSETS / "icon.svg")
        # preview: 112/56/28 on dark and light
        prev = Image.new("RGBA", (112 * 2 + 24, 112 + 56 + 28 + 32),
                         (0, 0, 0, 0))
        for col, bg in enumerate(((24, 24, 24, 255), (245, 245, 245, 255))):
            panel = Image.new("RGBA", (112, prev.height), bg)
            y = 8
            for sz in (112, 56, 28):
                panel.alpha_composite(
                    src.resize((sz, sz), Image.LANCZOS), (0, y))
                y += sz + 8
            prev.alpha_composite(panel, (8 + col * 120, 0))
        prev.save(ASSETS / "icon-preview.png")

    small = src.resize((args.size, args.size), Image.LANCZOS)
    conv = to_i8 if args.format == "i8" else to_argb8888
    blob = conv(small, swap_rb=args.swap_rb)
    out = args.out or (ASSETS / "icon.bin")
    out.write_bytes(blob)

    # self-check: decode back and compare with the resized source
    back, cf, flags, stride = decode_bin(blob)
    a, b = list(small.getdata()), list(back.getdata())
    err = sum(abs(x - y) for p, q in zip(a, b) for x, y in zip(p, q))
    print(f"{out}: {len(blob)} B  cf={cf:#04x} flags={flags} "
          f"{args.size}x{args.size} stride={stride}")
    print(f"  hex embed {len(blob) * 2} chars, "
          f"base64 {len(base64.b64encode(blob))} chars")
    print(f"  decode-back mean abs channel error "
          f"{err / (len(a) * 4):.2f}/255")
    if not args.input:
        for name in ("icon.png", "icon-preview.png"):
            p = ASSETS / name
            print(f"{p}: {p.stat().st_size} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
