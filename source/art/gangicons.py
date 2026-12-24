"""Generate Perpetuity's high-resolution gang tiles (256x256 PNG).

The drawings are original vector-style redraws based on in-game references:
gold tile + dark emblem. The "stolen" variants keep the same emblem on a red
tile and are only used when another organization has taken a base over.
Run from the source directory:
    python art/gangicons.py
Outputs to assets/gangicons/<id>.png and assets/gangicons/stolen/<id>.png.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

FINAL = 256
SS = 4
W = FINAL * SS
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "gangicons")
TRACED_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "gangicons_traced.json")
TRACED = json.load(open(TRACED_FILE, encoding="utf-8")) if os.path.exists(TRACED_FILE) else {}


def background(top=(224, 190, 108), bottom=(176, 145, 82), glow_color=(255, 226, 150)):
    yy, xx = np.mgrid[0:FINAL, 0:FINAL].astype(np.float32)
    u = (xx / (FINAL - 1)) * 2 - 1
    v = (yy / (FINAL - 1)) * 2 - 1
    t = np.clip((v + 1) * .5, 0, 1)
    top = np.array(top, np.float32)
    bot = np.array(bottom, np.float32)
    rgb = top[None, None, :] + (bot - top)[None, None, :] * t[:, :, None]
    glow = np.clip(1 - ((u + .35) ** 2 + (v + .45) ** 2) / 1.7, 0, 1) * .10
    rgb = rgb + (np.array(glow_color, np.float32) - rgb) * glow[:, :, None]
    edge = np.clip((np.maximum(np.abs(u), np.abs(v)) - .72) / .28, 0, 1) * .07
    rgb = rgb * (1 - edge[:, :, None])
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def dark_layer(alpha, top=(31, 31, 44), bottom=(15, 15, 24)):
    yy = np.linspace(0, 1, FINAL, dtype=np.float32)[:, None]
    rgb = np.array(top, np.float32)[None, None, :] + (
        np.array(bottom, np.float32) - np.array(top, np.float32)
    )[None, None, :] * yy[:, :, None]
    arr = np.empty((FINAL, FINAL, 4), np.uint8)
    arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    arr[:, :, 3] = np.asarray(alpha, np.uint8)
    return Image.fromarray(arr, "RGBA")


def catmull(pts, sub=60):
    out = []
    p = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        for j in range(sub):
            t = j / sub
            t2 = t * t
            t3 = t2 * t
            x = .5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t
                      + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                      + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = .5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t
                      + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                      + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            out.append((x, y))
    out.append(pts[-1])
    return out


def rotated_ellipse(cx, cy, rx, ry, ang, steps=120):
    a = math.radians(ang)
    co, si = math.cos(a), math.sin(a)
    return [
        (W * (cx + rx * math.cos(t) * co - ry * math.sin(t) * si),
         W * (cy + rx * math.cos(t) * si + ry * math.sin(t) * co))
        for t in np.linspace(0, 2 * math.pi, steps)
    ]


def tapered_stroke(draw, pts, radius_at, sub=60):
    path = catmull(pts, sub)
    n = len(path)
    for i, (x, y) in enumerate(path):
        r = radius_at(i / (n - 1))
        cx, cy, rr = x * W, y * W, r * W
        draw.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=255)


def s4s_mask():
    mask = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(mask)
    pts = [(.655, .300), (.590, .250), (.500, .215), (.405, .215), (.320, .245),
           (.270, .305), (.275, .365), (.335, .410), (.430, .430), (.530, .455),
           (.625, .500), (.690, .565), (.705, .635), (.675, .700), (.610, .735),
           (.520, .735), (.420, .710), (.330, .695), (.250, .715), (.195, .760), (.175, .792)]

    def radius(u):
        if u < .10:
            return .060 - (.060 - .049) * (u / .10)
        if u > .74:
            return .048 + (.010 - .048) * ((u - .74) / .26) ** 1.25
        return .048 + .0025 * math.sin((u - .10) / .64 * math.pi)

    tapered_stroke(d, pts, radius)
    d.polygon(rotated_ellipse(.666, .292, .090, .054, 18), fill=255)
    d.polygon(rotated_ellipse(.681, .300, .070, .047, 18), fill=255)
    d.polygon(rotated_ellipse(.690, .287, .0135, .0095, 12), fill=0)
    d.polygon(rotated_ellipse(.737, .312, .006, .003, 20), fill=0)
    return mask.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def independent_mask():
    mask = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(mask)

    def ell(cx, cy, rx, ry):
        d.ellipse(((cx - rx) * W, (cy - ry) * W, (cx + rx) * W, (cy + ry) * W), fill=255)

    def rrect(x0, y0, x1, y1, r):
        d.rounded_rectangle((x0 * W, y0 * W, x1 * W, y1 * W), radius=r * W, fill=255)

    ell(.5, .432, .286, .280)
    rrect(.335, .48, .665, .824, .095)
    ell(.5, .585, .235, .17)
    d.polygon(rotated_ellipse(.392, .432, .068, .038, 19), fill=0)
    d.polygon(rotated_ellipse(.608, .432, .068, .038, -19), fill=0)
    d.rounded_rectangle((.407 * W, .566 * W, .593 * W, .652 * W), radius=.040 * W, fill=0)
    return mask.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def guardia_mask():
    mask = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(mask)
    # Main rooster body, head, pointed beak and breast in one smooth silhouette.
    body = [(.600, .220), (.650, .225), (.690, .245), (.786, .292), (.700, .305),
            (.712, .330), (.678, .380), (.735, .460), (.785, .545), (.792, .635),
            (.755, .720), (.680, .800), (.570, .875), (.540, .820), (.500, .770),
            (.445, .720), (.430, .640), (.470, .565), (.510, .510), (.555, .460),
            (.565, .400), (.555, .330), (.555, .275)]
    p = [pts for pts in catmull(body, 24)]
    # Closed Catmull-Rom outline: connect the final sample back to the first.
    d.polygon([(x * W, y * W) for x, y in p], fill=255)
    # Comb: four rounded spikes on top of the head.
    comb = [(.520, .225), (.510, .190), (.548, .203), (.562, .158), (.590, .188),
            (.610, .148), (.628, .183), (.655, .168), (.670, .207), (.645, .238),
            (.590, .235), (.545, .240)]
    d.polygon([(x * W, y * W) for x, y in comb], fill=255)
    for cx, cy, r in [(.518, .193, .010), (.563, .164, .010), (.611, .154, .010), (.655, .173, .008)]:
        d.ellipse(((cx - r) * W, (cy - r) * W, (cx + r) * W, (cy + r) * W), fill=255)

    # Three long sickle tail feathers, thick at the rump and tapered to a point.
    top = [(.500, .555), (.450, .500), (.390, .430), (.320, .390), (.250, .388), (.200, .405), (.168, .432)]
    mid = [(.490, .585), (.440, .560), (.380, .520), (.310, .500), (.250, .507), (.200, .537), (.160, .588)]
    low = [(.480, .680), (.430, .675), (.360, .690), (.300, .700), (.250, .725), (.220, .762)]

    def plume(r0, r1):
        return lambda u: r0 + (r1 - r0) * (u ** .85)

    tapered_stroke(d, top, plume(.044, .006), 48)
    tapered_stroke(d, mid, plume(.043, .006), 48)
    tapered_stroke(d, low, plume(.041, .006), 48)
    return mask.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def ptt_mask():
    mask = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(mask)
    # Two hollow, tilted rabbit ears above a chunky PTT wordmark.
    for cx, cy, rx, ry, ang, hx, hy in [(.365, .300, .076, .145, -22, .350, .268),
                                        (.635, .300, .076, .145, 22, .650, .268)]:
        d.polygon(rotated_ellipse(cx, cy, rx, ry, ang), fill=255)
        d.polygon(rotated_ellipse(hx, hy, .029, .086, ang), fill=0)
    tapered_stroke(d, [(.405, .385), (.405, .430), (.430, .466), (.500, .494)], lambda u: .032 - .005 * u, 32)
    tapered_stroke(d, [(.595, .385), (.595, .430), (.570, .466), (.500, .494)], lambda u: .032 - .005 * u, 32)
    text = font_mask("PTT", "ariblk.ttf", .60, .255, .5, .675)
    return ImageChops.lighter(mask, text).resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def m7_mask():
    mask = font_mask("M7", "timesbd.ttf", .68, .30, .5, .515, 12)
    return mask.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def font_mask(text, fontfile, target_w, target_h, center_x, center_y, weight=0):
    font = ImageFont.truetype(os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts", fontfile), 560)
    tmp = Image.new("L", (W * 3, W * 2), 0)
    ImageDraw.Draw(tmp).text((W // 2, W // 2), text, font=font, fill=255, stroke_width=weight, stroke_fill=255)
    bbox = tmp.getbbox()
    glyph = tmp.crop(bbox)
    tw, th = max(1, int(target_w * W)), max(1, int(target_h * W))
    glyph = glyph.resize((tw, th), Image.Resampling.LANCZOS)
    mask = Image.new("L", (W, W), 0)
    mask.paste(glyph, (int(center_x * W - tw / 2), int(center_y * W - th / 2)))
    return mask


def traced_mask(key):
    acc = np.zeros((W, W), bool)
    for curve in TRACED[key]:
        layer = Image.new("L", (W, W), 0)
        ImageDraw.Draw(layer).polygon([(x * W, y * W) for x, y in curve], fill=255)
        acc ^= np.array(layer) > 0
    return Image.fromarray((acc * 255).astype(np.uint8), "L").resize((FINAL, FINAL), Image.Resampling.LANCZOS)


ART = {
    "s4s": s4s_mask,
    "independent": independent_mask,
    "guardia": guardia_mask,
    "ptt": ptt_mask,
    "m7": m7_mask,
    "kingfishers": lambda: traced_mask("kingfishers"),
    "polilla": lambda: traced_mask("polilla"),
    "kolt": lambda: traced_mask("kolt"),
    "finalchapter": lambda: traced_mask("finalchapter"),
}


def stolen_background():
    return background((216, 78, 84), (126, 28, 44), (255, 172, 148))


def build(kind, outdir=OUT, stolen=False):
    os.makedirs(outdir, exist_ok=True)
    image = stolen_background() if stolen else background()
    image.alpha_composite(dark_layer(ART[kind]()))
    out = os.path.join(outdir, kind + ".png")
    image.convert("RGB").save(out, "PNG", optimize=True)
    return out


if __name__ == "__main__":
    outdir = sys.argv[1] if len(sys.argv) > 1 else OUT
    for gang in ART:
        print(build(gang, outdir))
    stolen_out = os.path.join(outdir, "stolen")
    for gang in ART:
        print(build(gang, stolen_out, True))
