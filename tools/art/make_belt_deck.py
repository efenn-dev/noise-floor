"""The belt's moving band as a picture, assets/textures/belt_deck.png: 0.82 m across, 1 m along, joins end to end.

    python tools/art/make_belt_deck.py
"""

import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIZE = 512
OUT = Path(__file__).resolve().parents[2] / "assets" / "textures" / "belt_deck.png"


def noise(rng: random.Random, across: int, along: int, blur: float) -> Image.Image:
    """Soft grey patches that join end to end."""
    small = Image.new("L", (across, along))
    small.putdata([rng.randrange(256) for _ in range(across * along)])
    three = Image.new("L", (across, along * 3))
    for i in range(3):
        three.paste(small, (0, along * i))
    big = three.resize((SIZE, SIZE * 3), Image.BICUBIC).filter(ImageFilter.GaussianBlur(blur))
    return big.crop((0, SIZE, SIZE, SIZE * 2))


def main() -> None:
    rng = random.Random(7)
    grey = Image.new("L", (SIZE, SIZE), 58)
    draw = ImageDraw.Draw(grey)
    ribs = 5  # a belt rolls 2 m a second: closer together, they'd seem to stand still or run backwards at 30 frames a second
    for i in range(ribs):  # raised cross ribs: a lit edge, the rib, a shadow behind it
        y = SIZE * i // ribs + 20
        draw.rectangle((0, y, SIZE, y + 13), fill=74)
        draw.rectangle((0, y, SIZE, y + 3), fill=112)
        draw.rectangle((0, y + 14, SIZE, y + 19), fill=26)
    picture = Image.merge("RGB", (grey, grey, grey))
    paint = Image.new("L", (SIZE, SIZE), 0)
    pen = ImageDraw.Draw(paint)
    mid, reach, rise, thick = SIZE // 2, 118, 92, 46
    top = SIZE // 2 - 70  # one chevron a metre, its point toward the top of the picture
    pen.polygon([(mid, top), (mid + reach, top + rise), (mid + reach, top + rise + thick), (mid, top + thick),
                 (mid - reach, top + rise + thick), (mid - reach, top + rise)], fill=255)
    worn = noise(rng, 48, 48, 1.5).point(lambda v: 255 if v > 95 else max(0, (v - 60) * 7))
    paint = ImageChops.multiply(paint, worn).point(lambda v: int(v * 0.86))
    shade = ImageChops.multiply(Image.new("RGB", (SIZE, SIZE), (226, 160, 34)),
                                Image.merge("RGB", [grey.point(lambda v: min(255, 150 + v))] * 3))
    picture.paste(shade, (0, 0), paint)
    dust = noise(rng, 10, 10, 6.0).point(lambda v: 190 + v // 4)  # patches of dust, and long scuffs
    picture = ImageChops.multiply(picture, Image.merge("RGB", (dust, dust, dust)))
    scuffs = noise(rng, 60, 3, 3.0).point(lambda v: max(0, v - 150) // 7)
    picture = ImageChops.add(picture, Image.merge("RGB", (scuffs, scuffs.point(lambda v: int(v * 0.93)), scuffs.point(lambda v: int(v * 0.82)))))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    picture.save(OUT, optimize=True)


if __name__ == "__main__":
    main()
