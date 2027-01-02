# Copyright (c) 2027 Bida Sim fork authors.
#
# logo.py — the logo: BIDA, and SIM cut out of a plate in the yellow of the nine-ball, all of it
# leaning. Writes assets/logo.png; the menu and splash.py use it.   python tools/logo.py
import math
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
IVORY, GOLD, INK = (243, 239, 227), (245, 184, 28), (21, 23, 27)
TALL, FINE = 256, 3                 # of the capitals, in pixels; drawn larger and made small
LEAN = math.tan(math.radians(11))


def logo():
    """The logo as an RGBA picture, cut to its edges."""
    u = TALL * FINE / 100.0         # all sizes below: in hundredths of the capitals
    def font(tall):
        f = ImageFont.truetype(os.path.join(HERE, "fonts", "BarlowCondensed-Bold.ttf"), 1000)
        return f.font_variant(size=round(1000 * tall * u / -f.getbbox("I", anchor="ls")[1]))
    big, small = font(100), font(78)
    plate = big.getlength("BIDA") / u + 10
    wide = small.getlength("SIM") / u + 29
    size = (int((plate + wide + 10) * u), int(104 * u))
    foot = int(102 * u)
    color, shape = Image.new("RGB", size, IVORY), Image.new("L", size)
    ImageDraw.Draw(shape).text((0, foot), "BIDA", font=big, fill=255, anchor="ls")
    for im, fill in ((color, GOLD), (shape, 255)):
        ImageDraw.Draw(im).rectangle((plate * u, foot - 100 * u, (plate + wide) * u, foot), fill=fill)
    ImageDraw.Draw(color).text(((plate + 14) * u, foot - 11 * u), "SIM", font=small, fill=INK, anchor="ls")
    im = color.convert("RGBA")
    im.putalpha(shape)
    # (x of the source for an x of the result: the foot stays, the head goes right)
    im = im.transform((int(size[0] + LEAN * foot), size[1]), Image.AFFINE, (1, LEAN, -LEAN * foot, 0, 1, 0), Image.BICUBIC)
    im = im.crop(im.getchannel("A").getbbox())
    return im.resize((round(im.width / FINE), round(im.height / FINE)), Image.LANCZOS)


if __name__ == "__main__":
    a = logo()
    a.save(os.path.join(HERE, "logo.png"), optimize=True)
    print(a.size)
