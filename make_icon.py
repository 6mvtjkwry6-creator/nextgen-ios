# Builds the 1024x1024 app icon from the Next Gen logo (src_logo/logo.jpg): the brain-circuit mark
# in white on the brand navy-purple. No transparency (Apple rule).
# The mark is enlarged smoothly from the logo, then its edges are re-sharpened so it stays crisp.
import math, os, sys
from PIL import Image

here = os.path.dirname(os.path.abspath(__file__))
out = sys.argv[1]
S = 1024
CROP = (58, 420, 221, 617)  # the brain mark in logo.jpg (left of the words), with a small margin

bg = Image.new("RGB", (S, S))
px = bg.load()
cx, cy = S / 2, S * 0.42
inner, outer = (0x3D, 0x2C, 0x8C), (0x12, 0x0C, 0x33)
for y in range(S):
    for x in range(S):
        d = min(math.hypot(x - cx, y - cy) / (S * 0.78), 1)
        px[x, y] = tuple(int(inner[i] * (1 - d) + outer[i] * d) for i in range(3))

logo = Image.open(os.path.join(here, "src_logo", "logo.jpg")).convert("L").crop(CROP)
ink = logo.point(lambda v: 255 - v)                      # dark lines -> strong mask
th = int(S * 0.70)
tw = round(th * ink.size[0] / ink.size[1])
ink = ink.resize((tw, th), Image.LANCZOS)
ink = ink.point(lambda a: max(0, min(255, (a - 110) * 4)))  # crisp edges, no grey halo
white = Image.new("RGB", (tw, th), (255, 255, 255))
bg.paste(white, ((S - tw) // 2, (S - th) // 2), ink)
bg.save(out)
print("icon written", out, bg.size)
