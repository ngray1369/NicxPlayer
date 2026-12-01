"""nicx brand marks (2026-12-01).

Writes, from Windows' own Segoe UI Bold (no font is shipped or copied):
  qml/Veyra/nicx-mark.png  the in-app mark: light rounded square, lowercase n
  assets/nicx.ico          the exe / window icon, 16-256 px

The mark is our own: a #F4F4F5 rounded square, a #0A0A0B "n", and a #5B8CFF dot
(the accent) at the baseline, matching the mockup's Brand artboard.

    python tools/qt_probe/make-nicx-brand.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
FONT = Path("C:/Windows/Fonts/segoeuib.ttf")
GROUND = (244, 244, 245, 255)
INK = (10, 10, 11, 255)
ACCENT = (91, 140, 255, 255)


def mark(size: int, dot: bool) -> Image.Image:
    scale = 4  # draw large, then downsample for clean edges
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, s - 1, s - 1), radius=round(s * 0.23), fill=GROUND)
    font = ImageFont.truetype(str(FONT), round(s * 0.74))
    left, top, right, bottom = d.textbbox((0, 0), "n", font=font)
    w, h = right - left, bottom - top
    nudge = -s * 0.06 if dot else 0
    x = (s - w) / 2 - left + nudge
    y = (s - h) / 2 - top + s * 0.02
    d.text((x, y), "n", font=font, fill=INK)
    if dot:
        r = s * 0.075
        cx = x + left + w + r * 1.6
        cy = y + top + h - r
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=ACCENT)
    return img.resize((size, size), Image.LANCZOS)


def main() -> None:
    mark(104, dot=False).save(ROOT / "qml/Veyra/nicx-mark.png")
    sizes = [16, 24, 32, 48, 64, 128, 256]
    big = mark(256, dot=True)
    frames = [mark(n, dot=n >= 32) for n in sizes]
    big.save(ROOT / "assets/nicx.ico", sizes=[(n, n) for n in sizes], append_images=frames)
    print("wrote qml/Veyra/nicx-mark.png and assets/nicx.ico")


if __name__ == "__main__":
    main()
