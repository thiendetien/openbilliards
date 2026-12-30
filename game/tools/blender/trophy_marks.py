# Copyright (c) 2026 Bida Sim fork authors.
#
# trophy_marks.py — what is written on the trophies: the numbers of their balls and the plates
# on their feet. Run before trophy.py (which has no letters of its own).
#   python tools/blender/trophy_marks.py folder
import os
import sys
from PIL import Image, ImageDraw, ImageFont

OUT = sys.argv[1]
FONT = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'fonts', '%s.ttf')
BOLD = next(f for f in ('BarlowCondensed-Bold', 'BarlowSemiCondensed-Bold', 'BarlowCondensed-SemiBold') if os.path.exists(FONT % f))


def middle(d, at, text, px, fill):
    f = ImageFont.truetype(FONT % BOLD, px)
    while f.getlength(text) > 880:                                # a long name in smaller letters
        px -= 4
        f = ImageFont.truetype(FONT % BOLD, px)
    a, b, c, e = d.textbbox((0, 0), text, font=f)
    d.text((at[0] - (a + c) / 2, at[1] - (b + e) / 2), text, font=f, fill=fill)


for n in (8, 9):
    im = Image.new('RGBA', (1024, 1024), (0, 0, 0, 0))            # white disc, black number
    d = ImageDraw.Draw(im)
    d.ellipse((222, 222, 802, 802), fill=(244, 240, 226, 255))
    middle(d, (512, 512), str(n), 520, (12, 12, 14, 255))
    if n == 9:
        d.rectangle((440, 722, 584, 742), fill=(12, 12, 14, 255))
    im.save(f'{OUT}/ball_{n}.png')
    im = Image.new('L', (1024, 1024), 0)                          # the same cut into glass: a ring and the number
    d = ImageDraw.Draw(im)
    d.ellipse((190, 190, 834, 834), outline=255, width=26)
    middle(d, (512, 512), str(n), 560, 255)
    im.save(f'{OUT}/etched_{n}.png')
for i, (big, small) in enumerate((('CLUB CUP', 'WINNER'), ('DISTRICT CUP', 'WINNER'), ('CITY CUP', 'CHAMPION'), ('NATIONAL CUP', 'CHAMPION'), ('GRAND FINAL', 'CHAMPION'))):
    im = Image.new('L', (1024, 512), 0)
    d = ImageDraw.Draw(im)
    d.rectangle((26, 26, 998, 486), outline=255, width=9)
    middle(d, (512, 200), big, 210, 255)
    d.rectangle((200, 318, 824, 325), fill=255)
    middle(d, (512, 398), small, 112, 255)
    im.save(f'{OUT}/plate_{i}.png')
