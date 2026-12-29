"""Builds the hog Lobby Beasts: War Boar, Warthog, and the Black and Saddleback Cargo Pigs.

Run with Blender 5.1 in background from the Telhi root (about 30 seconds):
  blender -b --factory-startup --python-exit-code 1 -P tools/hogs.py [-- norender] [-- only=Warthog]
Writes src/shared/Hog*Geometry.luau and HogBounds.luau (baked by ShellrazerMeshes.luau, nothing to upload) and a .blend and
pictures in assets/models/hogs. only: pictures of just that one. Units and axes are beast_mesh.py's.
"""
import re, sys
from pathlib import Path
from math import sqrt
sys.path.append(str(Path(__file__).parent))
from beast_mesh import *

OUT = ROOT / 'assets/models/hogs'
OUT.mkdir(parents=True, exist_ok=True)
TOOL = 'tools/hogs.py'
RENDER = 'norender' not in sys.argv
ONLY = next((a[5:] for a in sys.argv if a.startswith('only=')), None)

# Palette slots, the same in all: hide, light, dark; a second hide with its light; a third (belly or band) and pale (grizzle,
# whiskers); two hairs; inside the ear; snout, nostril; tusk, its root; hoof; eye, its rim; then the load: olive, black, canvas;
# and the howdah
HIDE, HIDE2, HIDE3, SEC, SEC2, BAND, PALE, HAIR, HAIR2, INNER, SNOUT, NOSTRIL, TUSK, TUSK2, HOOF, EYE, RIM, OLIVE, BLACK, CANVAS, TIMBER, PLANK, PLANK2, IRON, BRASS = range(25)
LOAD = '525a3c 23272a 8d8262'.split()

# body: x, middle z, half width, up, down, squareness. head: the same. Rump to nose.
KINDS = {
    # Photos 1 and 2: tall and narrow, all shoulder, a wedge of a head; dark brown bristle, black legs and face, grizzled snout.
    'WarBoar': dict(
        palette='5a4735 6e5842 43352a 26201c 352c26 3a2d23 a89678 8a7153 1d1814 2b2220 2a2526 0d0b0b e8dcc0 a58e66 171412 0a0808 5b4a3a'.split() + LOAD + HOWDAH,
        body=[(-12.4, 8.9, .8, 1.0, 1.1, 2), (-11.9, 8.9, 2.1, 2.2, 2.3, 2), (-10.4, 8.9, 3.4, 3.3, 3.2, 2.1), (-7.6, 9.1, 4.0, 3.8, 3.4, 2.1),
              (-3.8, 9.2, 4.3, 4.2, 3.9, 2.1), (.4, 9.2, 4.6, 4.6, 4.5, 2.1), (4.0, 9.2, 4.9, 4.8, 4.8, 2.0), (6.8, 9.5, 4.4, 5.3, 4.2, 2),
              (8.8, 9.8, 3.5, 4.2, 3.4, 2), (10.4, 9.8, 2.6, 2.9, 2.7, 2)],
        head=[(7.6, 10.0, 2.2, 2.3, 2.3, 2), (8.8, 10.1, 2.75, 2.8, 2.9, 2.1), (10.4, 10.0, 2.75, 2.65, 3.1, 2.2), (12.0, 9.5, 2.15, 2.05, 2.6, 2.2),
              (13.4, 8.9, 1.55, 1.55, 1.9, 2.2), (14.7, 8.35, 1.2, 1.2, 1.35, 2.3), (15.7, 8.0, 1.05, 1.05, 1.05, 2.3), (16.3, 7.85, 1.12, 1.12, .95, 2.3)],
        eye=(11.5, 1.95, 10.55, .3), ear=(9.6, 1.7, 12.3, 2.5, 1.15, (.12, .5, 1), (.95, .45, .1)), leg=1.0,
        tail=[(-11.6, 10.6, .55), (-12.6, 10.0, .4), (-13.0, 8.6, .28), (-13.1, 7.4, .2)]),
    # Photos 3 and 4: bare grey-brown hide, a long flat face with warts, great curled tusks, white whiskers and a long mane.
    'Warthog': dict(
        palette='8b735d 9c846c 77614e 68564a 7c6858 4a3b31 dccfb6 8a5230 45332a 6e5145 5b4a42 1a1412 eee0bd a98a55 2a231f 0c0908 3b3233'.split() + LOAD + HOWDAH,
        body=[(-12.2, 9.9, .8, 1.0, 1.0, 2), (-11.7, 9.8, 2.0, 2.3, 2.2, 2), (-10.2, 9.6, 3.2, 3.6, 3.0, 2.1), (-7.4, 9.5, 3.8, 3.9, 3.2, 2.1),
              (-3.8, 9.2, 4.4, 3.7, 4.0, 2.1), (.4, 9.1, 4.6, 3.9, 4.4, 2.1), (4.0, 9.4, 4.4, 4.5, 4.0, 2.1), (6.6, 9.9, 3.8, 4.5, 3.6, 2),
              (8.6, 10.2, 3.0, 3.4, 3.0, 2), (10.0, 10.3, 2.2, 2.3, 2.3, 2)],
        head=[(7.4, 10.4, 2.0, 2.1, 2.1, 2), (8.7, 10.6, 2.5, 2.3, 2.7, 2.4), (10.3, 10.4, 2.75, 2.1, 3.0, 2.8), (11.8, 9.8, 2.3, 1.7, 2.6, 2.8),
              (13.2, 9.1, 1.8, 1.35, 2.0, 2.7), (14.5, 8.4, 1.75, 1.25, 1.55, 2.6), (15.4, 8.0, 2.0, 1.2, 1.25, 2.5), (16.2, 7.75, 1.75, 1.05, 1.0, 2.5), (16.6, 7.65, 1.5, .9, .8, 2.5)],
        eye=(10.3, 2.1, 12.0, .36), ear=(9.0, 1.7, 12.6, 2.3, .95, (-.15, .55, 1), (.9, .5, .1)), leg=.88,
        tail=[(-11.6, 11.2, .4), (-12.7, 10.3, .26), (-13.3, 8.4, .18), (-13.5, 6.6, .15)]),
    # Photo 5: a black potbelly, wide as it is tall, belly near the ground, a short wrinkled face and jowls.
    'BlackPig': dict(
        palette='3c3d43 4a4b52 2f3035 35363c 42434a 27292f 74676a 5c5c62 15161a 4e4347 6a5a58 1b1617 e6dabd a08a62 4a4544 0a0a0c 191a1e'.split() + LOAD + HOWDAH,
        body=[(-13.0, 8.4, 1.1, 1.4, 1.4, 2), (-12.4, 8.3, 3.0, 3.1, 3.2, 2), (-10.6, 8.2, 4.7, 4.6, 4.7, 2.1), (-7.6, 8.1, 5.6, 5.4, 5.5, 2.2),
              (-3.6, 7.9, 6.0, 5.7, 5.9, 2.2), (.6, 7.8, 6.1, 5.8, 5.9, 2.2), (4.4, 7.9, 5.8, 5.6, 5.3, 2.2), (7.4, 8.3, 5.0, 4.9, 4.7, 2.1),
              (9.4, 8.6, 4.0, 3.9, 3.9, 2), (10.8, 8.7, 2.8, 2.8, 2.8, 2)],
        head=[(8.0, 8.7, 2.8, 2.8, 2.9, 2), (9.4, 8.8, 3.6, 3.2, 3.7, 2.2), (10.7, 8.7, 3.7, 2.95, 3.9, 2.3), (11.9, 8.4, 3.25, 2.45, 3.5, 2.3),
              (12.9, 8.1, 2.45, 1.95, 2.7, 2.2), (13.7, 7.95, 1.75, 1.5, 1.8, 2.2), (14.5, 7.9, 1.42, 1.3, 1.4, 2.2), (15.0, 7.9, 1.5, 1.42, 1.38, 2.2)],
        eye=(12.35, 2.05, 9.5, .22), ear=(9.8, 2.4, 11.2, 2.0, 1.15, (.25, .75, .75), (.9, -.1, .3)), leg=1.12,
        tail=[(-12.6, 10.2, .4), (-13.4, 9.9, .28), (-13.7, 8.8, .2), (-13.6, 7.8, .14)]),
    # Photo 6: long and level, orange at the back, a white saddle, brown at the front, dark face and big dark ears, pink belly.
    'Saddleback': dict(
        palette='c08a52 cb9862 ad7a46 846445 917151 e3dacd cf988a b98a5a 3a2c25 5a4542 584a49 1f1718 e6dabd a08a62 39302c 0c0908 2f2624'.split() + LOAD + HOWDAH,
        body=[(-13.0, 9.1, .9, 1.1, 1.2, 2), (-12.5, 9.1, 2.5, 2.5, 2.7, 2), (-10.7, 9.1, 4.1, 3.7, 3.9, 2.1), (-7.6, 9.0, 4.7, 4.5, 3.9, 2.2),
              (-3.4, 8.9, 4.9, 5.0, 4.7, 2.2), (.6, 8.8, 5.0, 5.1, 5.1, 2.2), (4.4, 9.1, 4.8, 4.6, 4.7, 2.1), (7.2, 9.5, 4.2, 4.3, 4.0, 2.1),
              (9.0, 9.9, 3.4, 3.5, 3.4, 2), (10.4, 10.1, 2.5, 2.5, 2.6, 2)],
        head=[(7.8, 10.1, 2.4, 2.4, 2.6, 2), (9.2, 10.3, 3.0, 2.7, 3.2, 2.1), (10.7, 10.3, 2.95, 2.45, 3.3, 2.2), (12.2, 9.95, 2.3, 1.85, 2.8, 2.2),
              (13.5, 9.6, 1.65, 1.4, 2.0, 2.2), (14.7, 9.45, 1.3, 1.15, 1.4, 2.2), (15.6, 9.45, 1.18, 1.08, 1.12, 2.2), (16.0, 9.45, 1.28, 1.2, 1.1, 2.2)],
        eye=(11.8, 2.0, 11.1, .25), ear=(10.2, 1.8, 12.3, 3.0, 1.5, (.95, .6, .55), (.25, -.55, -.8)), leg=1.04,
        tail=[(-12.4, 11.3, .4), (-13.2, 11.4, .3), (-13.5, 10.6, .24), (-13.0, 10.2, .2), (-13.1, 9.4, .12)]),
}


def smooth(rows, steps):
    """More rows between, on a curve through them all."""
    out = []
    for i in range(len(rows) - 1):
        a, b, c, d = rows[max(0, i - 1)], rows[i], rows[i + 1], rows[min(len(rows) - 1, i + 2)]
        for s in range(steps):
            t = s / steps
            out.append(tuple(.5 * (2 * q + (r - p) * t + (2 * p - 5 * q + 4 * r - u) * t * t + (3 * q - p - 3 * r + u) * t ** 3) for p, q, r, u in zip(a, b, c, d)))
    return out + [rows[-1]]


def at(rows, x):
    for a, b in zip(rows, rows[1:]):
        if a[0] <= x <= b[0]:
            t = (x - a[0]) / (b[0] - a[0])
            return [p + (q - p) * t for p, q in zip(a, b)]


def top(rows, x, y):
    _, z, w, up, _, p = at(rows, x)
    return z + up * max(0, 1 - (abs(y) / w) ** p) ** (1 / p)


def ring(r, n):
    return across(r[0], 0, r[1], r[2], r[3], r[4], n, r[5])


def hide(rows, n, paint):
    """A loft whose every face is painted by where it is: paint(middle, how far up it faces, -1 to 1)."""
    rings = [ring(r, n) for r in rows]
    def pick(j, i, _):
        m = (rings[j][i] + rings[j][(i + 1) % n] + rings[j + 1][i] + rings[j + 1][(i + 1) % n]) / 4
        return paint(m, sin(2 * pi * (i + 1) / n))
    loft(rings, HIDE, pick)
    return rings


def shade(up, tones):
    """tones: (how far up it starts, color), highest first. The edges between them wander a little."""
    up += rng.uniform(-.13, .13)
    return next((c for start, c in tones if up > start), tones[-1][1])


def tube(points, c, n=7):
    """A curved horn through (x, y, z, radius) points. c: a color, or one per band."""
    pts = [V(p[:3]) for p in points]
    rings, u = [], None
    for i, p in enumerate(points):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = (u - d * u.dot(d)).normalized() if u else d.cross(V((.3, .5, .8))).normalized()
        w = d.cross(u)
        rings.append([pts[i] + (u * cos(2 * pi * k / n) + w * sin(2 * pi * k / n)) * p[3] for k in range(n)])
    loft(rings, c)


def ball(p, r, c, squash=1, n=8):
    loft([across(p[0] + r * sin(t), p[1], p[2], r * cos(t), r * squash * cos(t), r * squash * cos(t), n) for t in (-1.35, -.7, 0, .7, 1.35)], c)


def ear(root, length, width, along, faces, outer, fringe):
    """A cupped leaf. along: which way it points; faces: which way its hollow does."""
    root, along = V(root), V(along).normalized()
    faces = V(faces)
    faces = (faces - along * faces.dot(along)).normalized()
    side = along.cross(faces)
    rings = []
    for t, w in [(-.12, .5), (.05, .72), (.3, 1), (.55, .92), (.8, .55), (1, .06)]:
        m = root + along * length * t + faces * .35 * length * max(0, t) ** 2 * .5
        w *= width
        rings.append([m + side * w + faces * w * .35, m - faces * .05, m - side * w + faces * w * .35, m - side * w * .55 - faces * w * .3, m - faces * w * .5, m + side * w * .55 - faces * w * .3])
    loft(rings, outer, lambda j, i, c: INNER if i in (0, 1) and j > 0 else c)
    for i in range(fringe):
        t = rng.uniform(.1, 1)
        j = min(4, int(t * 5))
        edge = rng.choice((0, 2, 4))
        p = rings[j][edge].lerp(rings[j + 1][edge], t * 5 - j)
        out = (side if edge == 0 else -side if edge == 2 else -faces) * .7 + along * rng.uniform(.6, 1.2)
        spike(p, out, rng.uniform(.5, 1.0), .07, rng.choice([HAIR, HAIR2, HIDE]))


def limb(id, spine, bone, thick, c, hair=0, length=.8):
    """A leg's piece from the origin along +X, its front up. spine: x as a share of the bone, forward, half width, half depth."""
    start(id)
    rows = [across(x * bone, 0, z * thick, w * thick, h * thick, h * thick, 10) for x, z, w, h in spine]
    a, b = c
    loft(rows, a, lambda j, i, _: b if j > len(rows) * .6 else a)
    if hair:
        furry(rows, hair, length, (2.4, 0, -.3), [HAIR, HAIR2, HIDE2], width=.02 + .08 * length, comb=.28)


def foot(id, height, thick, c):
    """The pastern, two toes in hooves and the two dewclaws behind."""
    start(id)
    loft([across(x, 0, z, w * thick, h * thick, h * thick, 10) for x, z, w, h in [(-.35, 0, .45, .5), (0, 0, .66, .7), (.45, .05, .64, .66), (height * .55, .12, .6, .6)]], c)
    for s in (-1, 1):
        loft([across(x, s * .37 * thick, z, .33 * thick, up * thick, down * thick, 8, 2.6) for x, z, up, down in [
            (height * .42, .1, .6, .55), (height * .7, .16, .72, .6), (height * .98, .22, .9, .62), (height, .22, .86, .58)]], HOOF)
        tube([(.35, s * .34, -.55 * thick, .2), (.8, s * .4, -.85 * thick, .16), (1.05, s * .42, -.9 * thick, .05)], HOOF, 5)


def face(name, k):
    """The head: its skull and all that is on it. Returns nothing; ears are their own pieces."""
    start('head')
    rows = smooth(k['head'], 3)
    if name == 'BlackPig':  # deep folds over the brow and snout
        rows = [r[:2] + tuple(v * (1 + (.045 if i % 3 == 1 else -.035 if i % 3 == 2 else 0) * (1 if 3 < i < 19 else 0)) for v in r[2:5]) + r[5:] for i, r in enumerate(rows)]
    ex, ey, ez, er = k['eye']

    def paint(p, up):
        spot = rng.random()
        near = (V((p.x, abs(p.y), p.z)) - V((ex, ey, ez))).length
        if name == 'WarBoar':
            if p.x > 15.2: return SEC
            if near < .9: return HIDE3
            if p.x > 11.8 and up > .25: return PALE if spot < .75 else HAIR  # the grizzled bridge of its nose
            return shade(up, [(.4, HIDE2), (-.25, HIDE), (-.55, HIDE3), (-2, SEC2)]) if p.x < 12 else SEC2 if spot < .3 else SEC
        if name == 'Warthog':
            if near < 1.2 or 10.5 < p.x < 13.2 and .3 < up < .75 and abs(p.y) > .9: return RIM  # dark tear-lines
            if p.x > 15.3: return SEC
            return shade(up, [(.7, HIDE2), (-.2, HIDE), (-.6, HIDE3), (-2, SEC2)])
        if name == 'BlackPig':
            if p.x > 13.3 and up > -.2: return PALE  # sun on dusty folds
            return shade(up, [(.6, HIDE2), (-.2, HIDE), (-2, HIDE3)])
        if p.x > 14.6: return SNOUT
        if p.x > 12.2 and up > -.3: return SNOUT if p.x > 13.1 + spot * .5 else SEC
        return shade(up, [(.75, SEC), (-.35, SEC2), (-.7, HAIR), (-2, PALE)])
    rings = hide(rows, 20, paint)

    # The snout's disc, with its nostrils, leaning a little forward at the top
    x, z, w, up, down, _ = k['head'][-1]
    disc = SNOUT if name != 'BlackPig' else PALE
    loft([across(x + dx, 0, z + .02, w * f, up * f, down * f, 14, 2.3) for dx, f in [(-.18, .9), (-.05, 1.09), (.16, 1.1), (.3, .96)]], disc)
    for s in (-1, 1):
        loft([across(x + dx, s * w * .42, z + .08, w * .2 * f, up * .34 * f, up * .3 * f, 7) for dx, f in [(.2, 1), (.325, 1), (.33, .6)]], NOSTRIL)
    # The mouth: a dark line back along each cheek and the lower jaw under it
    jaw = [(a, b - d * .78, c * .74, d * .1, d * (.42 if a < 13 else .3), 2.2) for a, b, c, _, d, _ in k['head'][2:-1]]
    jaw[0] = (jaw[0][0] - .8, jaw[0][1] + .9, jaw[0][2] * .5, .05, .1, 2.2)  # it runs out under the throat
    loft([ring(r, 12) for r in smooth(jaw, 2)], {'Warthog': SEC2, 'BlackPig': HIDE3}.get(name, SEC))
    for s in (-1, 1):
        line = [(a, s * c * .93, b - d * .5) for a, b, c, _, d, _ in k['head'][4:-1]]
        for a, b in zip(line, line[1:]):
            beam(a, b, .16, .16, NOSTRIL)

    # Eyes: a rim, the eye, a heavy lid
    for s in (-1, 1):
        ball((ex, s * (ey - .12), ez), er * 1.45, RIM)
        ball((ex + .12, s * (ey + er * .42), ez), er, EYE)
        ball((ex + .2, s * (ey + er * 1.15), ez + er * .4), er * .22, PALE, 1, 5)
        tube([(ex - er * 1.7, s * (ey + .02), ez + er * .7, er * .35), (ex, s * (ey + er * .55), ez + er * 1.25, er * .6), (ex + er * 1.7, s * (ey - .05), ez + er * .6, er * .32)], {'Warthog': HIDE, 'Saddleback': SEC}.get(name, HIDE3), 6)

    if name == 'WarBoar':
        for s in (-1, 1):  # the lower tusk and the short upper one that hones it
            tube([(13.9, s * 1.0, 7.5, .3), (14.3, s * 1.55, 7.7, .28), (14.45, s * 1.9, 8.3, .22), (14.3, s * 1.98, 9.0, .14), (14.0, s * 1.85, 9.55, .02)], TUSK)
            tube([(13.3, s * 1.2, 7.8, .28), (13.4, s * 1.7, 7.9, .24), (13.35, s * 1.95, 8.3, .15), (13.2, s * 1.95, 8.65, .03)], [TUSK2, TUSK, TUSK])
        furry(rings, 250, 1.1, (-2.4, 0, -.5), [HAIR, PALE, HAIR2, HIDE2], lambda p: p.x < 13.2 and (V((p.x, abs(p.y), p.z)) - V((ex, ey, ez))).length > .7, .1, .25)
        furry(rings, 60, .5, (-1.4, 0, 0), [PALE, HAIR], lambda p: 13 < p.x < 15.2, .06, .25)
        for i in range(90):  # ruff and beard
            s = rng.choice((-1, 1))
            spike(V((rng.uniform(8.6, 11.4), s * rng.uniform(1.6, 2.6), rng.uniform(7.2, 9))), V((-.5, s * .7, -1)), rng.uniform(1.0, 1.7), .11, rng.choice([HAIR, PALE, HAIR2]))
    elif name == 'Warthog':
        for s in (-1, 1):
            tube([(14.5, s * 1.5, 7.9, .5), (15.0, s * 2.35, 7.85, .46), (15.35, s * 3.1, 8.3, .4), (15.5, s * 3.5, 9.2, .33), (15.35, s * 3.45, 10.2, .25), (14.95, s * 3.05, 11.1, .14), (14.6, s * 2.6, 11.6, .02)], [TUSK2, TUSK2, TUSK, TUSK, TUSK, TUSK])
            tube([(14.9, s * 1.6, 7.4, .3), (15.3, s * 2.4, 7.45, .26), (15.6, s * 2.85, 7.95, .18), (15.7, s * 2.95, 8.6, .03)], TUSK)
            # Warts: the great one under the eye, one on the cheek, a small one over the tusk
            tube([(10.7, s * 2.3, 10.5, .75), (10.75, s * 3.0, 10.6, .6), (10.85, s * 3.7, 10.8, .46), (10.9, s * 4.05, 10.95, .2)], [SEC, SEC2, SEC])
            tube([(12.7, s * 1.8, 9.6, .55), (12.8, s * 2.35, 9.8, .42), (12.85, s * 2.7, 9.95, .16)], [SEC, SEC2])
            tube([(9.6, s * 2.3, 8.4, .6), (9.5, s * 2.9, 8.2, .42), (9.5, s * 3.2, 8.1, .15)], SEC)
            for i in range(46):  # white whiskers, sweeping back and up off the jaw
                t = rng.random()
                spike(V((8.6 + 3.6 * t, s * (2.45 - .3 * t), 8.2 + rng.uniform(-.35, .35))), V((-.8, s * 1.0, rng.uniform(-.1, .7))), rng.uniform(1.1, 1.9), .1, PALE)
            for i in range(9):  # lashes
                spike(V((ex - .5 + i * .13, s * (ey + .3), ez + .45)), V((.3, s * 1, .6)), .5, .05, HAIR2)
        furry(rings, 200, .4, (-1, 0, .1), [HAIR2, PALE, HIDE2], lambda p: p.x < 14, .05, .25)
    else:
        count, tones = (110, [HAIR, HAIR2]) if name == 'BlackPig' else (210, [SEC2, HAIR, SEC, HIDE2])
        furry(rings, count, .45, (-1.2, 0, -.1), tones, lambda p: p.x < 13.6, .05, .25)
        if name == 'BlackPig':  # jowls, and the fold over each eye
            for s in (-1, 1):
                tube([(9.6, s * 2.9, 6.6, .5), (10.8, s * 3.15, 6.0, 1.05), (12.0, s * 2.5, 6.1, .85), (12.8, s * 1.8, 6.6, .4)], [HIDE, HIDE3, HIDE], 9)
                tube([(11.2, s * 3.1, 9.7, .1), (11.8, s * 2.75, 10.05, .26), (12.4, s * 2.05, 10.15, .34), (12.9, s * 1.25, 9.95, .26), (13.2, s * .6, 9.7, .1)], HIDE, 8)


def crate(x, y, z, a, b, h, c):
    """A hard military case: ribbed, black corners, two latches."""
    box(x, y, z, a, b, h, c)
    s = 1 if y > 0 else -1
    for dx in (-a / 2, a / 2):
        for dz in (-h / 2, h / 2):
            box(x + dx, y, z + dz, .3, b + .12, .3, BLACK)
        for dy in (-b / 2, b / 2):
            box(x + dx, y + dy, z, .3, .3, h, BLACK)
    for i in (-1, 0, 1):
        box(x + i * a * .27, y + s * b / 2, z, .16, .14, h * .8, HIDE3 if c == BLACK else BLACK)
    for i in (-.5, .5):
        box(x + i * a * .55, y + s * (b / 2 + .05), z + h * .28, .3, .14, .34, BRASS)


def cargo():
    """What a Cargo Pig hauls: cases and drums on a rack down each side, a canvas roll and duffels behind. Clear of the bridge at x = -5."""
    for s in (-1, 1):
        for z in (7.7, 13.9):  # the rack
            box(.45, s * 6.55, z, 7.7, .24, .24, IRON)
        for x in (-3.3, .45, 4.2):
            beam((x, s * 6.55, 13.9), (x, s * 6.55, 7.7), .24, .24, IRON)
            beam((x, s * 6.55, 7.8), (x, s * 4.6, 7.8), .24, .24, IRON)
            beam((x, s * 6.55, 13.9), (x, s * 5.2, 14.2), .24, .24, IRON)
        crate(-1.45, s * 7.3, 9.0, 3.3, 1.9, 2.2, OLIVE)
        crate(2.3, s * 7.3, 8.85, 3.3, 1.9, 1.9, BLACK)
        crate(-1.45, s * 7.2, 11.45, 2.7, 1.7, 1.9, BLACK)
        for i in range(2):  # drums on their sides
            c = (1.35 + i * 1.95, 7.25, 11.0)
            tube([(c[0], s * (c[1] - .95), c[2], .92), (c[0], s * (c[1] - .35), c[2], .92), (c[0], s * (c[1] - .3), c[2], 1.0), (c[0], s * (c[1] + .3), c[2], 1.0), (c[0], s * (c[1] + .35), c[2], .92), (c[0], s * (c[1] + .95), c[2], .92)], [OLIVE, OLIVE, BLACK, OLIVE, OLIVE], 12)
        for x in (-2.4, -.5, 1.4, 3.3):  # webbing over the lot
            beam((x, s * 8.36, 12.1), (x, s * 8.36, 7.75), .06, .24, CANVAS)
            beam((x, s * 8.36, 12.1), (x, s * 6.6, 13.9), .06, .24, CANVAS)
    for i, x in enumerate((-8.4, -9.9)):
        tube([(x, y, 13.55 - i * .55, r) for y, r in [(-3.2, .3), (-2.9, .85), (0, .95), (2.9, .85), (3.2, .3)]], CANVAS if i == 0 else OLIVE, 10)
        for y in (-1.6, 1.6):
            tube([(x, y - .12, 13.55 - i * .55, 1.0), (x, y + .12, 13.55 - i * .55, 1.0)], BLACK, 10)


def animal(name, k):
    # ---- barrel, shoulders and neck (body)
    start('body')
    rows = smooth(k['body'], 3)
    if name == 'BlackPig':  # rolls of fat where its neck meets its shoulders
        rows = [r[:2] + tuple(v * (1 + (.05 if i % 3 == 1 else -.04 if i % 3 == 2 else 0) * (r[0] > 5)) for v in r[2:5]) + r[5:] for i, r in enumerate(rows)]

    def paint(p, up):
        if name == 'WarBoar':
            return shade(up, [(.8, HIDE3), (.35, HIDE2), (-.35, HIDE), (-.65, HIDE3), (-2, SEC2)])
        if name == 'Warthog':
            return shade(up, [(.85, HIDE3), (.3, HIDE2), (-.3, HIDE), (-.7, HIDE3), (-2, SEC2)])
        if name == 'BlackPig':
            return shade(up, [(.65, HIDE2), (.2, SEC2), (-.3, HIDE), (-2, HIDE3)])
        edge = p.x + .5 * sin(p.z * 1.3) + .3 * sin(p.y * 2 + p.z)
        if up < -.75 and p.x < 7: return PALE  # its pink belly
        if -4.6 < edge < .6: return BAND
        if edge <= -4.6: return shade(up, [(.3, HIDE2), (-.4, HIDE), (-2, HIDE3)])
        return shade(up, [(.7, SEC), (-.4, SEC2), (-2, SEC)])
    rings = hide(rows, 24, paint)
    deck = lambda p: abs(p.y) > 3.4 or not -6.9 < p.x < 6.4  # no hair up through the howdah's floor
    if name == 'WarBoar':
        furry(rings, 510, 1.95, (-3.0, 0, -1.2), [HAIR, HIDE2, HAIR2, HIDE3, HIDE], lambda p: p.x < 9.6 and (deck(p) or p.z < 12), .15, .22)
        for i in range(150):  # the crest over its shoulders
            x = 6.6 + 3.6 * rng.random()
            spike(V((x, rng.uniform(-.7, .7), top(rows, x, 0) - .15)), V((-.75, rng.uniform(-.25, .25), 1)), rng.uniform(1.0, 1.9), .12, rng.choice([HAIR2, HIDE3, HAIR]))
        for i in range(70):
            x = -11.4 + 4.4 * rng.random()
            spike(V((x, rng.uniform(-.6, .6), top(rows, x, 0) - .15)), V((-1.2, rng.uniform(-.25, .25), .6)), rng.uniform(.8, 1.4), .11, rng.choice([HAIR2, HIDE3]))
    elif name == 'Warthog':
        furry(rings, 260, .6, (-3, 0, -.8), [HAIR2, PALE, HIDE2, HAIR], lambda p: p.x < 9.4 and (deck(p) or p.z < 12), .055, .2)
        for i in range(260):  # the mane: up over the neck, falling long down both shoulders
            x = 6.5 + 3.2 * rng.random()
            spike(V((x, rng.uniform(-.6, .6), top(rows, x, 0) - .15)), V((-.8, rng.uniform(-.45, .45), 1)), rng.uniform(1.6, 3.0), .1, rng.choice([HAIR, HAIR, HAIR2]))
        # and long and thin down both shoulders
        furry(rings, 1500, 2.4, (-1.2, 0, -3), [HAIR, HAIR2, HIDE3, SEC2, PALE], lambda p: 4.9 < p.x < 8.8 and 10.2 < p.z and rng.random() < (p.z - 9.6) / 5, .075, .2)
        for i in range(80):
            x = -11.2 + 4.2 * rng.random()
            spike(V((x, rng.uniform(-.4, .4), top(rows, x, 0) - .1)), V((-1.3, rng.uniform(-.25, .25), .6)), rng.uniform(.8, 1.5), .08, rng.choice([HAIR, HAIR2]))
    elif name == 'BlackPig':
        furry(rings, 200, .45, (-3, 0, -.5), [HAIR, HAIR2], lambda p: p.x < 9.4 and deck(p), .045, .2)
    else:
        def tint(p):
            return p.x < 9.4 and deck(p)
        for lo, hi, n, tones in [(-13, -4.4, 270, [HIDE2, HIDE3, HIDE, HAIR]), (-4, 0, 90, [BAND, PALE, BAND]), (.4, 9.4, 270, [SEC2, SEC, HAIR, HIDE2])]:
            furry([r for r in rings if lo - .7 <= r[0].x <= hi + .7], n, .6, (-3.2, 0, -.9), tones, lambda p: tint(p) and p.z > 5.6, .055, .2)

    # ---- tail
    start('tail')
    points = [(x, .25 * sin(i * 2.2) if name == 'Saddleback' else 0, z, r) for i, (x, z, r) in enumerate(k['tail'])]
    tube(points, HIDE if name != 'WarBoar' else HIDE3, 6)
    if name in ('WarBoar', 'Warthog'):
        x, y, z, _ = points[-1]
        for i in range(46):
            spike(V((x, y, z + rng.uniform(-.1, .9))), V((rng.uniform(-.3, .3), rng.uniform(-.3, .3), -1)), rng.uniform(.8, 1.7), .1, rng.choice([HAIR2, HAIR]))

    face(name, k)
    ex, ey, ez, length, width, along, faces = k['ear']
    for s in (-1, 1):
        start('ear' + str(s))
        flip = lambda v: (v[0], s * v[1], v[2])
        ear((ex, s * ey, ez), length, width, flip(along), flip(faces), {'WarBoar': HIDE3, 'Warthog': HIDE, 'BlackPig': HIDE3, 'Saddleback': RIM}[name], {'WarBoar': 60, 'Warthog': 34}.get(name, 0))

    # ---- legs
    fore, hind = rigging()['Hog' + name]
    t = k['leg']
    upper, lower = {'WarBoar': ((HIDE, HIDE3), (SEC, SEC2)), 'Warthog': ((HIDE, HIDE2), (HIDE3, SEC)), 'BlackPig': ((HIDE, HIDE3), (HIDE3, HIDE)), 'Saddleback': ((SEC, SEC2), (SEC, RIM))}[name]
    back = (HIDE, HIDE2) if name == 'Saddleback' else upper
    fuzz = {'WarBoar': 110, 'Warthog': 40, 'BlackPig': 14, 'Saddleback': 60}[name]
    long = {'WarBoar': 1.0, 'Warthog': .5}.get(name, .4)
    limb('arm', [(-.6, 0, .2, .5), (-.42, 0, .55, 1.25), (-.2, 0, 1.0, 1.85), (.15, .05, 1.4, 2.0), (.5, .1, 1.2, 1.4), (.8, .08, .88, .95), (1, 0, .78, .84), (1.12, 0, .5, .55)], fore[5], t, upper, fuzz, long)
    limb('cane', [(-.12, 0, .5, .55), (0, .06, .76, .84), (.2, .02, .66, .68), (.7, -.02, .56, .58), (.97, 0, .66, .7), (1.1, 0, .45, .48)], fore[6], t, lower, fuzz * .4, long)
    limb('ham', [(-.42, -.2, .3, 1.4), (-.2, 0, .9, 2.5), (.12, .35, 1.5, 2.8), (.42, .5, 1.4, 2.0), (.7, .25, .98, 1.2), (.92, 0, .74, .86), (1.04, -.08, .66, .78), (1.12, -.05, .42, .5)], hind[5], t, back, fuzz * 1.3, long)
    limb('shank', [(-.12, -.05, .45, .5), (0, -.05, .68, .78), (.25, 0, .58, .62), (.7, 0, .54, .56), (.97, 0, .64, .68), (1.1, 0, .45, .48)], hind[6], t, lower if name != 'Saddleback' else (HIDE3, SEC), fuzz * .4, long)
    foot('hoof', fore[7], t, lower[0])
    foot('trotter', hind[7], t, lower[0] if name != 'Saddleback' else SEC)

    # ---- the howdah, its posts down to the back it stands on, and its girths
    start('howdah')
    platform(TIMBER)
    for x, y in [(5.8, 1.2), (3.0, 3.6), (3.0, 1.2), (0, 3.6), (-3.0, 3.6), (-3.0, 1.2), (-6.3, 1.4)]:
        for s in (-1, 1):
            z = top(rows, x, y)
            beam((x, s * y, TOP - .3), (x, s * y, z - .25), .42, .42, TIMBER)
            box(x, s * y, z + .02, .8, .8, .2, IRON)
    for x in (-6.4, -1.4, 3.2):
        a, b = [ring([x + dx, *[v + (.13 if i in (1, 2, 3) else 0) for i, v in enumerate(at(rows, x + dx)[1:])]], 28) for dx in (-.32, .32)]
        c, d = [[V((p.x, p.y * .94, r[0].z * 0 + 9.2 + (p.z - 9.2) * .94)) for p in r] for r in (a, b)]
        n = len(a)
        fs = []
        for i in range(n):
            j = (i + 1) % n
            fs += [(i, j, n + j, n + i), (2 * n + i, 2 * n + j, j, i), (n + i, n + j, 3 * n + j, 3 * n + i)]
        add(a + b + c + d, fs, BLACK)
        for s in (-1, 1):
            r = at(rows, x)
            box(x, s * (r[2] + .16), r[1] - .6, .95, .22, .8, BRASS)
    if name in ('BlackPig', 'Saddleback'):
        cargo()


# ---------------------------------------------------------------- pictures: the standing pose, as Hog.luau works it out
def rigging():
    src = (ROOT / 'src/shared/Hog.luau').read_text()
    return {key: [[float(v) for v in leg.split(',')] for leg in legs] for key, *legs in re.findall(r'\t(Hog\w+) = \{ \{([^{}]*)\}, \{([^{}]*)\} \}', src)}


def stand(name, meshes):
    objects = []

    def put(id, matrix=Matrix()):
        o = bpy.data.objects.new(meshes[id].name, meshes[id])
        o.matrix_world = matrix
        scene.collection.objects.link(o)
        objects.append(o)

    def frame(a, b):  # the limb along x, its front toward the nose
        x = (b - a).normalized()
        y = V((1, 0, 0)).cross(x).normalized()
        return Matrix.Translation(a) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()

    for id in ('body', 'tail', 'head', 'ear-1', 'ear1', 'howdah'):
        put(id)
    for ids, l, way in zip((('arm', 'cane', 'hoof'), ('ham', 'shank', 'trotter')), rigging()['Hog' + name], (1, -1)):
        for s in (-1, 1):
            hip, ankle = V((-l[2], s * l[0], l[1])), V((-l[4], s * l[3], l[7]))
            d = ankle - hip
            far = d.length
            assert far < l[5] + l[6], 'leg cannot reach'
            d.normalize()
            along = (l[5] ** 2 - l[6] ** 2 + far * far) / (2 * far)
            bend = V((way, 0, 0))
            bend = (bend - d * bend.dot(d)).normalized()
            knee = hip + d * along + bend * sqrt(l[5] ** 2 - along ** 2)
            put(ids[0], frame(hip, knee))
            put(ids[1], frame(knee, ankle))
            put(ids[2], frame(ankle, ankle - V((0, 0, 1))))
    pts = [o.matrix_world @ v.co for o in objects for v in o.data.vertices]
    print(name, 'stands', [(round(min(a), 2), round(max(a), 2)) for a in zip(*pts)])
    return objects


SHOTS = [
    ('Angle', (46, 34, 24), (1, 0, 13), 42, False), ('Front', (60, 9, 13), (0, 0, 8.5), 25, True),
    ('Side', (4, 70, 12), (1.5, 0, 9), 34, True), ('Face', (40, 30, 16), (11.5, 0, 9.2), 15, True), ('Rear', (-46, 34, 20), (0, 0, 13), 42, False)]
if __name__ == '__main__':
    layouts, built = {}, {}
    pairs = {id: 2 for id in ('arm', 'cane', 'hoof', 'ham', 'shank', 'trotter')}
    for name, k in KINDS.items():
        assert len(k['palette']) == 25, name
        layouts[name], built[name] = make('Hog', name, k, animal, pairs, TOOL)
    write_bounds('Hog', layouts, TOOL)
    if RENDER:
        tower = studio()
        for name in KINDS:
            if ONLY and name != ONLY:
                continue
            objects = stand(name, built[name])
            render(OUT, name, objects, tower, SHOTS)
            for o in tower + objects:
                o.hide_render = False
            bpy.ops.wm.save_as_mainfile(filepath=str(OUT / f'{name}.blend'))
            for o in objects:
                bpy.data.objects.remove(o, do_unlink=True)
