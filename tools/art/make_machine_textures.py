"""The machines' three finishes, from photos we already have, evened out and brightened so a paint colour laid over one
comes out as that colour, with its scratches, rust specks and grain: worn_paint, worn_steel and worn_wood
(assets/textures/<name>_albedo.jpg; the bumps are the photos' own normal maps: MachineLook.FINISHES).

    python tools/art/make_machine_textures.py
"""

from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageStat

TEXTURES = Path(__file__).resolve().parents[2] / "assets" / "textures"
# name: (photo, average brightness wanted, how much its light and dark parts stand out)
FINISHES = {"worn_paint": ("car_paint", 0.80, 1.9), "worn_steel": ("gun_metal", 0.66, 1.35), "worn_wood": ("gun_wood", 0.72, 1.2)}


def even(photo: Image.Image) -> Image.Image:
    """Takes out broad light and dark areas, so it doesn't read as the same patch again and again. Still seamless."""
    w, h = photo.size
    three = Image.new("L", (w * 3, h * 3))
    grey = photo.convert("L")
    for x in range(3):
        for y in range(3):
            three.paste(grey, (x * w, y * h))
    broad = three.resize((w * 3 // 8, h * 3 // 8)).filter(ImageFilter.GaussianBlur(16)).resize((w * 3, h * 3), Image.BICUBIC)
    broad = broad.crop((w, h, w * 2, h * 2))
    mean = ImageStat.Stat(broad).mean[0]
    lift = broad.point(lambda v: max(0, min(255, round(128 + (mean - v)))))
    return ImageChops.add(photo, Image.merge("RGB", (lift, lift, lift)), 1.0, -128)


def main() -> None:
    for name, (photo, want, punch) in FINISHES.items():
        picture = even(Image.open(TEXTURES / f"{photo}_albedo.jpg").convert("RGB"))
        if name == "worn_wood":  # the paint colour brings the brown
            picture = Image.blend(picture, Image.merge("RGB", [picture.convert("L")] * 3), 0.72)
        grey = ImageStat.Stat(picture.convert("L")).mean[0]
        bands = [band.point(lambda v: max(0, min(255, round(want * 255 + (v - grey) * punch * want * 255 / 128)))) for band in picture.split()]
        Image.merge("RGB", bands).save(TEXTURES / f"{name}_albedo.jpg", quality=88)


if __name__ == "__main__":
    main()
