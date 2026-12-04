# Builds the 1024x1024 app icon: the brain-circuit mark from the Next Gen logo, in white on the brand navy-purple.
# No transparency (Apple rule). The mark is enlarged smoothly, then its edges are re-sharpened.
import io, math, sys, urllib.request
from PIL import Image, ImageDraw

out = sys.argv[1]
S = 1024
LOGO = "https://media.base44.com/images/public/69b340e66d072a00139af9c5/cec6bba6a_Untitleddesign-17.png"
CROP = (38, 196, 199, 393)  # the brain part of the logo (left of the words)

bg = Image.new("RGB", (S, S))
px = bg.load()
cx, cy = S / 2, S * 0.42
inner, outer = (0x3D, 0x2C, 0x8C), (0x12, 0x0C, 0x33)
for y in range(S):
    for x in range(S):
        d = min(math.hypot(x - cx, y - cy) / (S * 0.78), 1)
        px[x, y] = tuple(int(inner[i] * (1 - d) + outer[i] * d) for i in range(3))

logo = Image.open(io.BytesIO(urllib.request.urlopen(LOGO, timeout=60).read())).convert("RGBA")
mark = logo.crop(CROP)
tw = int(S * 0.62)
th = round(tw * mark.size[1] / mark.size[0])
alpha = mark.getchannel("A").resize((tw, th), Image.LANCZOS)
alpha = alpha.point(lambda a: max(0, min(255, (a - 100) * 4)))
white = Image.new("RGB", (tw, th), (255, 255, 255))
bg.paste(white, ((S - tw) // 2, (S - th) // 2), alpha)
bg.save(out)
print("icon written", out, bg.size)
