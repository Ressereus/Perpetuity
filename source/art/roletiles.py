"""Generate the non-gang role tiles used by map pins and UI emblems.

Run from the source directory:
    python art/roletiles.py
Outputs to assets/roletiles/<role>.png (256x256 RGBA-composited RGB PNG).
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw

import gangicons as g

FINAL, W = g.FINAL, g.W
OUT = os.path.join(g.ROOT, "assets", "roletiles")


def background(top, bottom, glow_color):
    yy, xx = np.mgrid[0:FINAL, 0:FINAL].astype(np.float32)
    u = (xx / (FINAL - 1)) * 2 - 1
    v = (yy / (FINAL - 1)) * 2 - 1
    t = np.clip((v + 1) * .5, 0, 1)
    a = np.array(top, np.float32)
    b = np.array(bottom, np.float32)
    rgb = a[None, None, :] + (b - a)[None, None, :] * t[:, :, None]
    glow = np.clip(1 - ((u + .35) ** 2 + (v + .45) ** 2) / 1.7, 0, 1) * .16
    rgb = rgb + (np.array(glow_color, np.float32) - rgb) * glow[:, :, None]
    edge = np.clip((np.maximum(np.abs(u), np.abs(v)) - .70) / .30, 0, 1) * .12
    rgb = rgb * (1 - edge[:, :, None])
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def layer(alpha, top, bottom):
    yy = np.linspace(0, 1, FINAL, dtype=np.float32)[:, None]
    a = np.array(top, np.float32)
    b = np.array(bottom, np.float32)
    rgb = a[None, None, :] + (b - a)[None, None, :] * yy[:, :, None]
    arr = np.empty((FINAL, FINAL, 4), np.uint8)
    arr[:, :, :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    arr[:, :, 3] = np.asarray(alpha, np.uint8)
    return Image.fromarray(arr, "RGBA")


def circle(d, cx, cy, r, fill=255):
    d.ellipse(((cx - r) * W, (cy - r) * W, (cx + r) * W, (cy + r) * W), fill=fill)


def rrect(d, x0, y0, x1, y1, r, fill=255):
    d.rounded_rectangle((x0 * W, y0 * W, x1 * W, y1 * W), radius=r * W, fill=fill)


def stroke(d, pts, r, fill=255):
    for a, b in zip(pts, pts[1:]):
        g.tapered_stroke(d, [a, b], lambda u: r, 24)
        if fill == 0:
            # redraw the caps in background colour to cut a groove
            circle(d, a[0], a[1], r, fill)
            circle(d, b[0], b[1], r, fill)


def crew_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    rrect(d, .277, .21, .347, .80, .035)
    d.polygon([(.34 * W, .235 * W), (.79 * W, .385 * W), (.34 * W, .56 * W)], fill=255)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def home_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    d.polygon([(.5 * W, .17 * W), (.86 * W, .47 * W), (.14 * W, .47 * W)], fill=255)
    rrect(d, .255, .43, .745, .81, .045)
    rrect(d, .425, .585, .575, .815, .025, fill=0)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def takeover_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    circle(d, .5, .5, .29)
    circle(d, .5, .5, .222, fill=0)
    g.tapered_stroke(d, [(.5, .5), (.5, .325)], lambda u: .036, 24)
    g.tapered_stroke(d, [(.5, .5), (.635, .598)], lambda u: .036, 24)
    circle(d, .5, .5, .045)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def planned_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    rrect(d, .424, .225, .576, .60, .07)
    circle(d, .5, .735, .072)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def war_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    stroke(d, [(.295, .79), (.675, .225)], .033)
    stroke(d, [(.705, .79), (.325, .225)], .033)
    d.polygon([(.675 * W, .225 * W), (.89 * W, .305 * W), (.675 * W, .425 * W)], fill=255)
    d.polygon([(.325 * W, .225 * W), (.11 * W, .305 * W), (.325 * W, .425 * W)], fill=255)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def bodyguard_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    pts = [(.5, .17), (.78, .26), (.77, .50), (.69, .68), (.5, .83), (.31, .68), (.23, .50), (.22, .26)]
    d.polygon([(x * W, y * W) for x, y in pts], fill=255)
    rrect(d, .44, .295, .56, .665, .045, fill=0)
    rrect(d, .30, .425, .70, .545, .045, fill=0)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def aid_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    rrect(d, .42, .21, .58, .79, .05)
    rrect(d, .21, .42, .79, .58, .05)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def encounter_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    path = [(.315, .37), (.35, .27), (.43, .215), (.54, .21), (.64, .25), (.675, .35), (.65, .45), (.57, .52), (.51, .59), (.50, .65)]
    g.tapered_stroke(d, path, lambda u: .062 - .008 * u, 48)
    circle(d, .5, .755, .068)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


def vacant_mask():
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    rrect(d, .29, .44, .71, .56, .06)
    return m.resize((FINAL, FINAL), Image.Resampling.LANCZOS)


ROLES = {
    "crew": (crew_mask, (112, 242, 208), (27, 172, 142), (210, 255, 240), (18, 31, 42), (10, 20, 30)),
    "home": (home_mask, (122, 243, 214), (34, 190, 158), (220, 255, 242), (18, 31, 42), (10, 20, 30)),
    "takeover": (takeover_mask, (28, 44, 61), (9, 17, 28), (130, 180, 200), (118, 255, 222), (35, 213, 177)),
    "planned": (planned_mask, (255, 94, 110), (190, 34, 58), (255, 190, 190), (255, 250, 244), (255, 226, 220)),
    "war": (war_mask, (232, 76, 94), (137, 23, 42), (255, 190, 180), (255, 250, 244), (255, 226, 220)),
    "bodyguard": (bodyguard_mask, (29, 60, 78), (10, 27, 42), (100, 160, 180), (112, 246, 216), (40, 206, 170)),
    "aid": (aid_mask, (255, 215, 108), (221, 148, 38), (255, 242, 190), (24, 33, 43), (12, 20, 29)),
    "encounter": (encounter_mask, (248, 245, 235), (211, 204, 188), (255, 255, 255), (27, 37, 50), (13, 21, 31)),
    "vacant": (vacant_mask, (137, 152, 169), (69, 83, 100), (210, 225, 235), (240, 246, 250), (200, 214, 225)),
}


def build(role, outdir=OUT):
    os.makedirs(outdir, exist_ok=True)
    fn, top, bot, glow, fg_top, fg_bot = ROLES[role]
    image = background(top, bot, glow)
    image.alpha_composite(layer(fn(), fg_top, fg_bot))
    out = os.path.join(outdir, role + ".png")
    image.convert("RGB").save(out, "PNG", optimize=True)
    return out


if __name__ == "__main__":
    for role in ROLES:
        print(build(role))
