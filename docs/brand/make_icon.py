"""GD GPS launcher icon (run: make_icon.py <GD mark png> <Inter-Bold.ttf> <out dir>): the Gadidost GD mark + a blue "GPS" pill with a
location pin, laid out like the Partner app's icon."""
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

SRC, FONT, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
S = 1024
BLUE = (30, 131, 251)     # G, from the Partner icon
GREEN = (15, 206, 96)     # D, from the Partner icon
PILL = (21, 101, 224)     # deeper blue, as Partner's pill is a deeper green

# 1. GD mark, recoloured to the Partner palette, alpha kept.
src = Image.open(SRC).convert('RGBA')
alpha = src.split()[3].point(lambda a: 255 if a > 40 else a)
src.putalpha(alpha)
src = src.crop(src.split()[3].point(lambda a: 255 if a > 40 else 0).getbbox())
px = src.load()
for y in range(src.height):
    for x in range(src.width):
        r, g, b, a = px[x, y]
        if a == 0:
            continue
        c = BLUE if b > g else GREEN
        px[x, y] = (*c, a)

# Layout at 512: GD x121-390 (w269), y118-279; pill x96-416, y296-406
# (a larger pill than the Partner app's, so "GPS" reads at launcher size).
k = S / 512
gd_w = round(269 * k)
gd_h = round(src.height * gd_w / src.width)
gd = src.resize((gd_w, gd_h), Image.LANCZOS)

img = Image.new('RGBA', (S, S), (255, 255, 255, 255))
img.alpha_composite(gd, (round(121 * k), round(118 * k)))

# 2. Pill.
d = ImageDraw.Draw(img)
x0, y0, x1, y1 = round(96 * k), round(296 * k), round(416 * k), round(406 * k)
h = y1 - y0
d.rounded_rectangle((x0, y0, x1, y1), radius=h // 2, fill=PILL)

# 3. Content: [pin]  GPS, centred together.
font = ImageFont.truetype(FONT, round(h * 0.60))
text = 'GPS'
tb = d.textbbox((0, 0), text, font=font)
tw, th = tb[2] - tb[0], tb[3] - tb[1]
pin_w = round(h * 0.40)
pin_h = round(h * 0.56)
gap = round(h * 0.16)
total = pin_w + gap + tw
cx0 = (x0 + x1) // 2 - total // 2
cy = (y0 + y1) // 2

# Pin, drawn at 4x and downsampled for clean edges.
P = 4
pin = Image.new('RGBA', (pin_w * P, pin_h * P), (0, 0, 0, 0))
pd = ImageDraw.Draw(pin)
r = pin_w * P // 2
pd.ellipse((0, 0, 2 * r, 2 * r), fill='white')
pd.polygon([(r * 0.18, r * 1.5), (2 * r - r * 0.18, r * 1.5), (r, pin_h * P)], fill='white')
hole = r * 0.42
pd.ellipse((r - hole, r - hole, r + hole, r + hole), fill=(0, 0, 0, 0))
pin = pin.resize((pin_w, pin_h), Image.LANCZOS)
img.alpha_composite(pin, (cx0, cy - pin_h // 2))

d.text((cx0 + pin_w + gap - tb[0], cy - th // 2 - tb[1]), text, font=font, fill='white')

img = img.convert('RGB')
img.save(f'{OUT}/icon_1024.png')
img.resize((512, 512), Image.LANCZOS).save(f'{OUT}/icon_512.png')
