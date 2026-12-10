import sys
from PIL import Image, ImageDraw
d=sys.argv[1]; name=sys.argv[2]; frames=[int(x) for x in sys.argv[3].split(',')]
crop=tuple(int(x) for x in sys.argv[4].split(',')) if len(sys.argv)>4 else (0,0,960,540)
cw=crop[2]-crop[0]; ch=crop[3]-crop[1]
scale=min(1.0, 480/cw); tw=int(cw*scale); th=int(ch*scale)
cols=3 if len(frames)<=6 else 4; rows=(len(frames)+cols-1)//cols
sheet=Image.new('RGB',(cols*tw, rows*(th+16)),(0,0,0)); dr=ImageDraw.Draw(sheet)
for i,f in enumerate(frames):
    im=Image.open(f'{d}/f_{f:04d}.png').crop(crop).resize((tw,th), Image.LANCZOS)
    x=(i%cols)*tw; y=(i//cols)*(th+16); sheet.paste(im,(x,y+16)); dr.text((x+4,y+2), f'f{f} t={f/60:.2f}s',fill=(255,255,255))
sheet.save(name); print(name, sheet.size)
