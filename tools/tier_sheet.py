"""Contact sheet: one row per strength (tier), columns = frame offsets after the effect starts.
python3 tools/tier_sheet.py <frames dir> <out.png> <start frames comma> <offsets comma> [crop x0,y0,x1,y1] [cell width]"""
import sys
from PIL import Image, ImageDraw

d, name = sys.argv[1], sys.argv[2]
starts = [int(x) for x in sys.argv[3].split(',')]
offs = [int(x) for x in sys.argv[4].split(',')]
crop = tuple(int(x) for x in sys.argv[5].split(',')) if len(sys.argv) > 5 else (0, 0, 960, 540)
cell_w = int(sys.argv[6]) if len(sys.argv) > 6 else 320
cw, ch = crop[2] - crop[0], crop[3] - crop[1]
tw, th = cell_w, int(ch * cell_w / cw)
sheet = Image.new('RGB', (len(offs) * tw, len(starts) * (th + 14)), (0, 0, 0))
dr = ImageDraw.Draw(sheet)
for r, s in enumerate(starts):
    for c, o in enumerate(offs):
        f = s + o
        try:
            im = Image.open(f'{d}/f_{f:04d}.png').crop(crop).resize((tw, th), Image.LANCZOS)
        except FileNotFoundError:
            continue
        x, y = c * tw, r * (th + 14)
        sheet.paste(im, (x, y + 14))
        dr.text((x + 3, y + 1), f'tier {r + 1}  +{o / 60:.2f}s', fill=(255, 255, 255))
sheet.save(name)
print(name, sheet.size)
