# Usage: python tools/qt_probe/make-nicxplayer-aurora.py  (needs numpy and Pillow)
# NicxPlayer brand assets: app mark (PNG + ICO) and the soft aurora glows the window
# backdrop drifts. Everything is computed in float and dithered once so the dark
# gradients do not band.
import numpy as np, os
from PIL import Image, ImageDraw, ImageFilter
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
QML = os.path.join(ROOT, 'qml/Veyra')
rng = np.random.default_rng(1369)

VIOLET = np.array([124, 92, 255], float)
CYAN = np.array([34, 211, 238], float)
ROSE = np.array([244, 114, 182], float)

def glow(rgb, size=512, peak=1.0, name=None):
    y, x = np.mgrid[0:size, 0:size].astype(float)
    c = (size - 1) / 2
    r = np.hypot(x - c, y - c) / c            # 0 centre .. 1 edge
    a = np.exp(-0.5 * (r * 2.6) ** 2)          # gaussian, ~0.03 at the edge
    a = np.clip((a - 0.034) / (1 - 0.034), 0, 1) * peak   # exactly 0 at the rim
    a8 = np.clip(a * 255 + rng.uniform(-0.5, 0.5, a.shape), 0, 255).astype(np.uint8)
    img = np.zeros((size, size, 4), np.uint8)
    img[..., :3] = rgb.astype(np.uint8)
    img[..., 3] = a8
    Image.fromarray(img, 'RGBA').save(os.path.join(QML, name), optimize=True)

# Monochrome since 2026-12-02 (the user did not want blue): all three glows are a
# neutral white; the file names stay so VBackdrop / NicxIntro need no change.
WHITE = np.array([255, 255, 255], float)
glow(WHITE, peak=0.5, name='aurora-violet.png')
glow(WHITE, peak=0.5, name='aurora-cyan.png')
glow(WHITE, peak=0.5, name='aurora-rose.png')

def mark(px):
    S = px * 4                                     # supersample
    yy, xx = np.mgrid[0:S, 0:S].astype(float) / (S - 1)
    t = np.clip((xx * 0.55 + (1 - yy) * 0.45), 0, 1)   # bottom-left -> top-right
    col = VIOLET[None, None] * (1 - t[..., None]) + CYAN[None, None] * t[..., None]
    # soft top highlight
    col = col + (np.clip(1 - yy * 2.2, 0, 1) ** 2 * 38)[..., None]
    col = np.clip(col, 0, 255)
    rgba = np.zeros((S, S, 4), np.uint8)
    rgba[..., :3] = col.astype(np.uint8)
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    pad = round(S * 0.04)
    d.rounded_rectangle([pad, pad, S - 1 - pad, S - 1 - pad], radius=round(S * 0.27), fill=255)
    rgba[..., 3] = np.array(m)
    base = Image.fromarray(rgba, 'RGBA')
    # play triangle with rounded corners, optically centred
    tri = Image.new('L', (S, S), 0)
    td = ImageDraw.Draw(tri)
    cx, cy, h = S * 0.535, S * 0.5, S * 0.34
    pts = [(cx - h * 0.42, cy - h * 0.5), (cx + h * 0.5, cy), (cx - h * 0.42, cy + h * 0.5)]
    w = round(S * 0.07)                        # corner rounding = stroke radius
    td.polygon(pts, fill=255)
    td.line(pts + [pts[0]], fill=255, width=w, joint='curve')
    for px_, py_ in pts:
        td.ellipse([px_ - w / 2, py_ - w / 2, px_ + w / 2, py_ + w / 2], fill=255)
    white = Image.new('RGBA', (S, S), (255, 255, 255, 255))
    base.paste(white, (0, 0), tri)
    return base.resize((px, px), Image.LANCZOS)

# The play-glyph mark and icon this also drew were dropped on 2026-12-02: the app keeps
# the nicx "n" mark (make-nicx-brand.py). mark() stays for reference.
print('ok')
