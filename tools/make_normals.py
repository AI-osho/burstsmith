"""Derive soft normal maps for the showcase stage from the painted images (PIL only).
Height = blurred alpha (rounds the silhouette) + blurred luminance (surface relief). Output uses Godot's convention
(green = up)."""
import sys, math
from PIL import Image, ImageFilter

def normals(src, dst, alpha_blur, alpha_k, lum_blur, lum_k):
    im = Image.open(src).convert('RGBA')
    w, h = im.size
    a = im.getchannel('A')
    lum = im.convert('L')
    ha = a.filter(ImageFilter.GaussianBlur(alpha_blur)) if alpha_k else None
    hl = lum.filter(ImageFilter.GaussianBlur(lum_blur))
    A = list(a.getdata()); HA = list(ha.getdata()) if ha else None; HL = list(hl.getdata())
    def H(x, y):
        x = min(max(x, 0), w - 1); y = min(max(y, 0), h - 1); i = y * w + x
        v = HL[i] / 255.0 * lum_k
        if HA: v += HA[i] / 255.0 * alpha_k
        return v
    out = []
    for y in range(h):
        for x in range(w):
            dx = (H(x + 1, y) - H(x - 1, y)) * 0.5
            dy = (H(x, y + 1) - H(x, y - 1)) * 0.5
            nx, ny_down, nz = -dx, -dy, 1.0
            l = math.sqrt(nx * nx + ny_down * ny_down + nz * nz)
            nx, ny_up, nz = nx / l, -ny_down / l, nz / l
            out.append((int((nx * 0.5 + 0.5) * 255), int((ny_up * 0.5 + 0.5) * 255), int((nz * 0.5 + 0.5) * 255), A[y * w + x]))
    o = Image.new('RGBA', (w, h)); o.putdata(out); o.save(dst)
    print(dst, w, h)

normals('golem.png', 'golem_n.png', 6, 14.0, 1.5, 3.0)
normals('background.png', 'background_n.png', 0, 0, 1.2, 4.0)
