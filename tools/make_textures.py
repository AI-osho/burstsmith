"""Turn the generated source images into BurstSmith textures and stage sprites (PIL only).

Painted VFX sheets (3x3 grayscale on black) -> grayscale atlases / single masks with clean black borders.
Character/item sheets on magenta -> keyed RGBA sprites with anchors written to JSON.
Usage: python3 tools/make_textures.py <sources.json>
"""
import json, math, sys
from pathlib import Path
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent


def clean_cell(cell: Image.Image, size: int) -> Image.Image:
    """Grayscale cell -> centred square mask of `size`, background exactly 0, edges faded to 0."""
    g = cell.convert('L').point(lambda v: 0 if v < 12 else v)
    bbox = g.point(lambda v: 255 if v > 28 else 0).getbbox()
    if not bbox:
        return Image.new('L', (size, size), 0)
    pad = 6
    x0, y0, x1, y1 = bbox
    x0, y0 = max(0, x0 - pad), max(0, y0 - pad)
    x1, y1 = min(g.width, x1 + pad), min(g.height, y1 + pad)
    g = g.crop((x0, y0, x1, y1))
    side = max(g.width, g.height)
    sq = Image.new('L', (side, side), 0)
    sq.paste(g, ((side - g.width) // 2, (side - g.height) // 2))
    inner = int(size * 0.92)
    sq = sq.resize((inner, inner), Image.LANCZOS)
    out = Image.new('L', (size, size), 0)
    out.paste(sq, ((size - inner) // 2, (size - inner) // 2))
    # fade the outer 4% so mip levels and bilinear sampling never pick up a hard border
    px = out.load()
    edge = max(2, size // 25)
    for y in range(size):
        for x in range(size):
            d = min(x, y, size - 1 - x, size - 1 - y)
            if d < edge:
                px[x, y] = int(px[x, y] * d / edge)
    return out


def sheet_cells(path: str, n=3):
    im = Image.open(path)
    w, h = im.size
    cw, ch = w / n, h / n
    for r in range(n):
        for c in range(n):
            yield r, c, im.crop((int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch)))


def atlas(path: str, dst: Path, size=256):
    cells = [clean_cell(cell, size) for _, _, cell in sheet_cells(path)]
    out = Image.new('L', (size * 3, size * 3), 0)
    for i, cimg in enumerate(cells):
        out.paste(cimg, ((i % 3) * size, (i // 3) * size))
    out.save(dst)
    print('atlas', dst.relative_to(ROOT), out.size)


def singles(path: str, names: list, dst_dir: Path, size=384):
    for (r, c, cell), name in zip(sheet_cells(path), names):
        m = clean_cell(cell, size)
        m.save(dst_dir / f'{name}.png')
    print('masks', dst_dir.relative_to(ROOT), names)


def key_magenta(im: Image.Image) -> Image.Image:
    im = im.convert('RGB')
    w, h = im.size
    src = im.load()
    out = Image.new('RGBA', (w, h))
    dst = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b = src[x, y]
            m = min(r, b) - g  # how magenta
            k = min(1.0, max(0.0, (m - 60) / 110.0))
            a = 1.0 - k
            if a <= 0.0:
                dst[x, y] = (0, 0, 0, 0)
                continue
            spill = max(0, min(r, b) - max(g, abs(r - b)) - 8)
            r2, b2 = max(0, r - spill), max(0, b - spill)
            dst[x, y] = (r2, g, b2, int(a * 255))
    # drop isolated speckles: alpha below 40 -> 0
    a = out.getchannel('A').point(lambda v: 0 if v < 40 else v)
    out.putalpha(a)
    return out


def split_poses(rgba: Image.Image, count: int):
    """Bounding boxes of the `count` largest connected opaque regions (left to right). Small loose bits (hair
    strands, sparks) join the nearest pose. Works on a half-size mask for speed."""
    a = rgba.getchannel('A').resize((rgba.width // 2, rgba.height // 2))
    w, h = a.size
    px = a.load()
    seen = bytearray(w * h)
    label = [0] * (w * h)
    comps = []
    for y0 in range(h):
        for x0 in range(w):
            if px[x0, y0] <= 60 or seen[y0 * w + x0]:
                continue
            stack = [(x0, y0)]
            seen[y0 * w + x0] = 1
            cid = len(comps) + 1
            n, bx0, by0, bx1, by1 = 0, x0, y0, x0, y0
            while stack:
                x, y = stack.pop()
                label[y * w + x] = cid
                n += 1
                bx0, by0, bx1, by1 = min(bx0, x), min(by0, y), max(bx1, x), max(by1, y)
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and px[nx, ny] > 60:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            comps.append([n, bx0, by0, bx1 + 1, by1 + 1, cid])
    order = sorted(range(len(comps)), key=lambda i: -comps[i][0])
    big = sorted(order[:count], key=lambda i: comps[i][1])
    poses = [list(comps[i][1:5]) for i in big]
    owner = {comps[i][5]: k for k, i in enumerate(big)}
    for i in order[count:]:
        n, x0, y0, x1, y1, cid = comps[i]
        if n < 4:
            continue
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        k = min(range(count), key=lambda j: max(poses[j][0] - cx, 0, cx - poses[j][2]) + max(poses[j][1] - cy, 0, cy - poses[j][3]))
        b = poses[k]
        b[0], b[1], b[2], b[3] = min(b[0], x0), min(b[1], y0), max(b[2], x1), max(b[3], y1)
        owner[cid] = k
    masks = []
    for k in range(count):
        m = Image.new('L', (w, h), 0)
        m.putdata([255 if owner.get(label[i], -1) == k else 0 for i in range(w * h)])
        masks.append(m.resize((w * 2, h * 2), Image.NEAREST).filter(ImageFilter.MaxFilter(5)))
    return [(b[0] * 2, b[1] * 2, b[2] * 2, b[3] * 2) for b in poses], masks


def character(path: str, names: list, dst_dir: Path, height: int, key: str):
    rgba = key_magenta(Image.open(path))
    boxes, masks = split_poses(rgba, len(names))
    top = min(b[1] for b in boxes)
    base = max(b[3] for b in boxes)
    ref_h = boxes[0][3] - boxes[0][1]  # first pose = standing height
    scale = height / ref_h
    meta = {"scale_from_source": scale, "poses": {}}
    for (x0, y0, x1, y1), name, mask in zip(boxes, names, masks):
        # keep only this pose's pixels (a sword tip can reach into the next pose's box)
        own = rgba.copy()
        own.putalpha(Image.composite(rgba.getchannel('A'), Image.new('L', rgba.size, 0), mask.resize(rgba.size)))
        crop = own.crop((x0 - 4, top - 4, x1 + 4, base + 2))
        tw, th = max(1, round(crop.width * scale)), max(1, round(crop.height * scale))
        spr = crop.resize((tw, th), Image.LANCZOS)
        spr.save(dst_dir / f'{key}_{name}.png')
        a = spr.getchannel('A')
        ap = a.load()
        # feet: centre of opaque pixels in the bottom 6% rows; tips: extreme opaque pixels
        rows = range(int(th * 0.94), th)
        xs = [x for y in rows for x in range(tw) if ap[x, y] > 128]
        foot_x = sum(xs) / len(xs) if xs else tw / 2
        right = max(((x, y) for y in range(th) for x in range(tw) if ap[x, y] > 128), key=lambda p: p[0])
        left = min(((x, y) for y in range(th) for x in range(tw) if ap[x, y] > 128), key=lambda p: p[0])
        topmost = min(((x, y) for y in range(th) for x in range(tw) if ap[x, y] > 128), key=lambda p: p[1])
        meta["poses"][name] = {"size": [tw, th], "foot": [round(foot_x, 1), th - 2], "right": right,
                               "left": left, "top": topmost}
    (dst_dir / f'{key}.json').write_text(json.dumps(meta, indent=1))
    print('character', key, [(n, meta["poses"][n]["size"]) for n in names])


def item(path: str, dst: Path, height: int):
    rgba = key_magenta(Image.open(path))
    bb = rgba.getchannel('A').point(lambda v: 255 if v > 60 else 0).getbbox()
    crop = rgba.crop(bb)
    s = height / crop.height
    crop.resize((max(1, round(crop.width * s)), height), Image.LANCZOS).save(dst)
    print('item', dst.relative_to(ROOT))


if __name__ == '__main__':
    src = json.loads(Path(sys.argv[1]).read_text())
    tex = ROOT / 'fx/textures/painted'
    stage = ROOT / 'stage'
    atlas(src['smoke'], tex / 'smoke_atlas.png')
    atlas(src['flame'], tex / 'flame_atlas.png')
    singles(src['flares'], ['star4', 'burst', 'crescent_thick', 'crescent_thin', 'ring', 'speedlines', 'lens',
                            'electric', 'orb'], tex)
    character(src['knight'], ['ready', 'windup', 'strike', 'follow'], stage, 150, 'knight')
    item(src['gem'], stage / 'gem.png', 34)
