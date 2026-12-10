#!/usr/bin/env python3
"""Contact sheet for tools/showcase3d.gd frames: one row per <kind>_t<tier>, one column per frame index.
usage: sheet3d.py <frames dir> <out.png> [--scale=0.5] [--times=0.02,0.06,...] [--title=...]"""
import os
import re
import sys

from PIL import Image, ImageDraw, ImageFont


def main():
    src, dst = sys.argv[1], sys.argv[2]
    scale = 0.5
    times = None
    title = ""
    for a in sys.argv[3:]:
        if a.startswith("--scale="):
            scale = float(a[8:])
        elif a.startswith("--times="):
            times = a[8:].split(",")
        elif a.startswith("--title="):
            title = a[8:]
    rows = {}
    for f in sorted(os.listdir(src)):
        m = re.match(r"(.+_t\d)_(\d+)\.png$", f)
        if m:
            rows.setdefault(m.group(1), {})[int(m.group(2))] = os.path.join(src, f)
    if not rows:
        sys.exit("no frames in " + src)
    first = Image.open(next(iter(next(iter(rows.values())).values())))
    w, h = int(first.width * scale), int(first.height * scale)
    cols = max(max(r.keys()) for r in rows.values()) + 1
    label_w, head_h = 130, 28 + (24 if title else 0)
    sheet = Image.new("RGB", (label_w + cols * (w + 4), head_h + len(rows) * (h + 4)), (18, 18, 22))
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 16)
    except OSError:
        font = ImageFont.load_default()
    if title:
        d.text((8, 4), title, fill=(230, 230, 230), font=font)
    for c in range(cols):
        lab = ("t=%s x dur" % times[c]) if times and c < len(times) else "frame %d" % c
        d.text((label_w + c * (w + 4) + 6, head_h - 22), lab, fill=(200, 200, 200), font=font)
    for r, (name, frames) in enumerate(sorted(rows.items())):
        y = head_h + r * (h + 4)
        d.text((8, y + h // 2 - 8), name, fill=(230, 230, 230), font=font)
        for c, path in frames.items():
            im = Image.open(path).convert("RGB").resize((w, h), Image.LANCZOS)
            sheet.paste(im, (label_w + c * (w + 4), y))
    sheet.save(dst)
    print(dst, sheet.size)


if __name__ == "__main__":
    main()
