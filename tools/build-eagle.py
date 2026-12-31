"""Builds the Eagle, first of the giant birds, from the sketches in docs/eagle.

Run with Blender 5.1 in background from the Telhi root:
  blender -b --factory-startup --python-exit-code 1 -P tools/build-eagle.py [-- only=Face]
Writes assets/models/eagle: a .blend per pose and pictures. Not in the game yet. Units and axes are beast_mesh.py's: nose +X, z up.
Every piece is rigid and hangs from a joint, so standing and flying are the same meshes. Wing pieces: x along the bone,
y toward the trailing edge, z the wing's upper side.
"""
import sys
from pathlib import Path
from math import radians
sys.path.append(str(Path(__file__).parent))
import beast_mesh as bm_
from beast_mesh import *

OUT = ROOT / 'assets/models/eagle'
ONLY = next((a[5:] for a in sys.argv if a.startswith('only=')), None)
PALETTE = '17110f 231a16 30241c 3f2f23 523d2b 684e35 806141 9a7850 b59262 cfae78 b9812b d9a040 7d5418 3a322e 1c1819 4a1512 a8483e f59a18 fff4d8 6b625b 6e4a26'.split()
YELLOW, GOLD, OCHRE, HORN, BLACK, MOUTH, TONGUE, AMBER, GLINT, SHINE, UMBER = range(10, 21)
X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


def tone(t):
    """0 near-black to 1 pale gold, with the plumage's speckle."""
    return max(0, min(9, round(9 * t + rng.uniform(-.75, .75))))


def closed(build):
    """Runs build, then turns the faces it added outward."""
    vs, fs, cs = bm_.g
    n = len(fs)
    build()
    b = bmesh.new()
    verts = {i: b.verts.new(vs[i]) for i in sorted({i for f in fs[n:] for i in f})}
    names = {v: i for i, v in verts.items()}
    faces = [b.faces.new([verts[i] for i in f]) for f in fs[n:]]
    bmesh.ops.recalc_face_normals(b, faces=faces)
    fs[n:] = [tuple(names[v] for v in f.verts) for f in faces]
    b.free()


def facing(verts, faces, cs, normal):
    out = []
    for f in faces:
        a, b, c = [verts[i] for i in f[:3]]
        out.append(f if (b - a).cross(c - a).dot(normal) >= 0 else f[::-1])
    add(verts, out, cs)


def leaf(at, way, normal, length, width, t, lift=.16):
    """A body feather: four triangles, a lit half and a darker one, seen from outside only."""
    way = (way - normal * way.dot(normal)).normalized()
    side = normal.cross(way)
    way = (way + normal * lift).normalized()
    m = at + way * length * .5 + normal * width * .28
    v = [at - normal * .05, at + way * length * .52 + side * width, at + way * length * .52 - side * width, m, at + way * length]
    a, b = tone(t), tone(t - .09)
    facing(v, [(0, 1, 3), (1, 4, 3), (0, 3, 2), (3, 4, 2)], [a, a, b, b], normal)


BLADE = [(0, .3), (.3, .85), (.7, 1), (.9, .72)]


def quill(at, way, normal, length, width, t, droop=.05, roll=0, under=True, shaft=True):
    """A stiff feather, a blade with a raised shaft: tail, flight feathers, crest."""
    way = way.normalized()
    normal = (normal - way * normal.dot(way)).normalized()
    side = normal.cross(way)
    if roll:
        r = Matrix.Rotation(roll, 3, way)
        side, normal = r @ side, r @ normal
    v = []
    for f, w in BLADE:
        p = at + way * length * f - normal * droop * length * f * f
        v += [p + side * width * w, p + normal * width * .14, p - side * width * w]
    v.append(at + way * length - normal * droop * length)
    fs = []
    for i in range(3):
        a = 3 * i
        fs += [(a, a + 3, a + 4, a + 1), (a + 1, a + 4, a + 5, a + 2)]
    fs += [(9, 12, 10), (10, 12, 11)]
    k = [tone(t), tone(t - .07)]
    facing(v, fs, k * 4, normal)
    if under:
        facing([p - normal * .04 for p in v], fs, [max(0, c - 1) for c in k] * 4, -normal)
    if shaft:
        w = width * .07
        a, b, tip = v[1] + normal * .03, v[7] + normal * .03, v[12] + normal * .02
        facing([a + side * w, a - side * w, b + side * w, b - side * w, tip], [(0, 2, 3, 1), (2, 4, 3)], min(9, tone(t) + 3), normal)


class Tube:
    """A feathered shape round a path. rows: (center, half width, up, down)."""
    def __init__(self, rows):
        self.rows = [(V(c), *r) for c, *r in rows]

    def at(self, t):
        t = max(0, min(.9999, t)) * (len(self.rows) - 1)
        i = int(t)
        a, b = self.rows[i], self.rows[i + 1]
        return [p + (q - p) * (t - i) for p, q in zip(a, b)] + [(b[0] - a[0]).normalized()]

    def skin(self, t, a):
        c, w, u, d, axis = self.at(t)
        up = axis.cross(Y).normalized()
        h = u if sin(a) > 0 else d
        return c + Y * w * cos(a) + up * h * sin(a), (Y * cos(a) / w + up * sin(a) / h).normalized(), axis

    def solid(self, c, n=10, belly=None):  # belly: the underside's color
        k = len(self.rows)
        closed(lambda: loft([[self.skin(j / (k - 1), 2 * pi * i / n)[0] for i in range(n)] for j in range(k)], c, lambda j, i, k: belly if belly is not None and i > n / 2 else k))

    def plume(self, step, length, width, color, way=-1, lo=0, hi=1, keep=None, lift=.16):
        """Rows of overlapping feathers, half a feather out of step. way -1 lays them back toward the path's start."""
        total = sum((b[0] - a[0]).length for a, b in zip(self.rows, self.rows[1:]))
        n = max(1, round(total * (hi - lo) / step))
        for j in range(n):
            t = lo + (hi - lo) * (j + .5) / n
            _, w, u, d, _ = self.at(t)
            m = max(5, round(2 * pi * (w + (u + d) / 2) / 2 / (width * 1.25)))
            for i in range(m):
                a = 2 * pi * (i + .5 * (j % 2) + rng.uniform(-.2, .2)) / m
                p, normal, axis = self.skin(t + rng.uniform(-.3, .3) / n * (hi - lo), a)
                axis = (self.skin(t + .01, a)[0] - self.skin(t - .01, a)[0]).normalized()  # along the skin, not the bone: it tapers
                normal = (normal - axis * normal.dot(axis)).normalized()
                if keep and not keep(p):
                    continue
                leaf(p, axis * way + V([rng.uniform(-.13, .13) for _ in range(3)]), normal, length * rng.uniform(.8, 1.25), width * rng.uniform(.85, 1.1), color(t, a), lift)


# ---------------------------------------------------------------- the pieces
NECK = 8  # links
LINK = 2.05
ARM, FORE, HAND = 9.5, 17.0, 8.0
ELBOW = 5  # feather clumps fanned round the elbow
THIGH, SHIN, FOOT = 5.0, 5.4, 3.6


def nape(t, a):  # pale throat, dark back
    return .6 - .32 * sin(a) if sin(a) < 0 else .56 - .2 * sin(a)


def bird():
    start('body')
    torso = Tube([((-9.4, 0, 9.8), 1.3, 1.0, 1.1), ((-7.8, 0, 9.6), 2.2, 1.7, 2.0), ((-5, 0, 9.5), 2.8, 2.2, 2.6), ((-1.5, 0, 10), 3.2, 2.6, 3.1), ((2, 0, 11.2), 3.5, 2.8, 3.5),
                  ((4.4, 0, 12.7), 3.4, 2.7, 3.5), ((5.9, 0, 14.4), 3.0, 2.5, 2.9), ((6.5, 0, 15.6), 2.0, 1.8, 1.9)])
    torso.solid(5, 12, 7)
    torso.plume(.95, 2.5, .5, lambda t, a: nape(t, a) - .2 * max(0, .5 - t), lo=.15, hi=.97)

    for i in range(NECK):
        start(f'neck{i}')
        f = i / (NECK - 1)
        r, q = 2.75 - 1.1 * f ** .8, 2.75 - 1.1 * min(1, f + 1 / NECK) ** .8
        link = Tube([((-.75, 0, 0), r * .72, r * .72, r * .72), ((-.1, 0, 0), r, r, r), ((LINK * .6, 0, 0), q * 1.01, q * 1.01, q * 1.01), ((LINK + .45, 0, 0), q * .7, q * .7, q * .7)])
        link.solid(4, 10, 7)
        link.plume(.72, 1.85 - .5 * f, .4 - .08 * f, nape, lo=0, hi=1)
        if i > 1:  # hackles down the nape
            for k in range(3):
                for s in (-1, 1):
                    x = LINK * (k + .5) / 3
                    quill(V((x, s * .28, q * .9)), V((-1, s * rng.uniform(.1, .45), rng.uniform(.5, .8))), Z, 1.5 + 1.1 * f, .24, .3, shaft=False)

    head()

    # ---- wings, the left; the right is its mirror
    lit = lambda t, a: .72 + .16 * sin(a) - (0 if cos(a) < .3 else .1)
    start('arm1')
    arm = Tube([((-.9, 0, 0), .9, .9, .9), ((.3, 0, 0), 2.0, 1.7, 1.8), ((3.5, .1, 0), 1.75, 1.45, 1.5), ((7.5, 0, 0), 1.2, 1.05, 1.05), ((ARM + .2, 0, 0), 1.05, 1.0, 1.0), ((ARM + .9, 0, 0), .5, .5, .5)])
    arm.solid(4)
    arm.plume(.75, 1.7, .36, lit, 1, .1, .95)

    start('fore1')
    fore = Tube([((-.8, 0, 0), .5, .5, .5), ((.1, 0, 0), 1.15, 1.05, 1.05), ((5, 0, 0), 1.2, 1.0, 1.0), ((11, 0, 0), .95, .8, .8), ((FORE - .4, 0, 0), .85, .8, .8), ((FORE + .6, 0, 0), .55, .5, .5)])
    fore.solid(4)
    fore.plume(.72, 1.55, .32, lit, 1, .06, .97)

    start('hand1')
    hand = Tube([((-.5, 0, 0), .5, .45, .45), ((.2, 0, 0), .85, .7, .7), ((4, 0, 0), .7, .55, .55), ((HAND, 0, 0), .42, .35, .35), ((HAND + .8, 0, 0), .15, .15, .15)])
    for up in (1, -1):
        for n, size, t in ((9, 6.2, .3), (9, 4.0, .42), (9, 2.4, .52)):
            for i in range(n):
                f = (i + .5) / n
                a = radians(82 - 62 * f)
                quill(V((HAND * f, .1, up * (.12 + .06 * (6.2 - size)))), V((cos(a), sin(a), 0)), Z * up, size, .55, t, .02 * up, .12, False, size > 3)
    hand.solid(4)
    hand.plume(.7, 1.3, .28, lit, 1, .08, .95)

    clump()
    # one flight feather and one tail feather, drawn over and over so the fans can open and close
    start('primary')
    quill(V(), X, Z, 16, 1.05, .3, .05)
    start('rectrix')
    quill(V(), X, Z, 14.5, 1.0, .23, .03)
    # the rump, which turns with the tail: a cone that flattens into the fan, its feathers growing from the body's to the tail's
    start('rump')
    rump = Tube([((-2, 0, 0), 1.5, 1.2, 1.4), ((-.4, 0, 0), 2.3, 1.75, 2.0), ((2, 0, 0), 2.45, 1.35, 1.6), ((4.5, 0, 0), 2.6, .8, .95), ((7, 0, 0), 2.7, .3, .35)])
    for up in (1, -1):
        for n, size, w, t in ((11, 10.2, .62, .27), (10, 8.4, .66, .33)):
            for i in range(n):
                a = radians(60 * ((i + .5) / n - .5))
                quill(V((-.3, 1.6 * sin(a), up * (.3 + .06 * (10.2 - size) + .015 * i))), V((cos(a), sin(a), 0)), Z * up, size * rng.uniform(.93, 1.07), w, t, .02, .06, False)
    rump.solid(3, 12, 5)
    shade = lambda f: lambda t, a: (.35 - .06 * f) + (.36 - .3 * f) * max(0, -sin(a))
    for lo, hi, step, size, w, f in ((.25, .42, .8, 2.5, .5, 0), (.3, .56, .9, 3.0, .54, .3), (.5, .76, .95, 3.6, .58, .6), (.7, .97, 1.0, 4.2, .62, .9)):
        rump.plume(step, size, w, shade(f), 1, lo, hi, lift=.1)

    # ---- legs
    start('thigh')
    thigh = Tube([((-.9, 0, 0), .8, .9, .9), ((.4, 0, 0), 1.7, 2.0, 2.0), ((2.2, 0, 0), 1.75, 2.1, 2.0), ((THIGH, 0, 0), 1.2, 1.3, 1.3), ((THIGH + .8, 0, 0), .5, .6, .6)])
    thigh.solid(3)
    thigh.plume(.8, 2.0, .42, lambda t, a: .5 + .1 * cos(a), 1, .08, .97)
    start('shin')
    shin = Tube([((-.8, 0, 0), .5, .6, .6), ((.2, 0, 0), 1.15, 1.3, 1.3), ((2.4, 0, 0), .95, 1.05, 1.05), ((SHIN - .3, 0, 0), .62, .62, .62), ((SHIN + .3, 0, 0), .4, .4, .4)])
    shin.solid(3)
    shin.plume(.72, 1.7, .34, lambda t, a: .5, 1, .06, .97)
    start('shank')
    scaly([(-.45, .4), (0, .62), (.5, .52), (1.1, .56), (1.2, .5), (1.8, .54), (1.9, .49), (2.5, .54), (2.6, .5), (3.2, .62), (FOOT, .75), (FOOT + .5, .45)])
    start('toe')
    scaly([(-.35, .35), (.1, .5), (.6, .52), (.68, .44), (1.15, .5), (1.23, .41), (1.7, .46), (1.95, .36)])
    start('talon')
    scaly([(-.25, .3), (.1, .42), (.55, .43), (.62, .36), (.95, .4), (1.1, .3)])
    pts = [((.85, 0, .02), .3), ((1.5, 0, .1), .29), ((2.15, 0, -.12), .22), ((2.65, 0, -.6), .13)]
    rows = []
    for i, (p, r) in enumerate(pts):
        p = V(p)
        ax = (V(pts[min(3, i + 1)][0]) - V(pts[max(0, i - 1)][0])).normalized()
        up = ax.cross(Y)
        rows.append([p + (Y * cos(a) * .8 + up * sin(a)) * r for a in (pi / 6 + k * pi / 3 for k in range(6))])
    rows.append([V((2.85, 0, -1.25))] * 6)
    closed(lambda: loft(rows, [BLACK, BLACK, BLACK, BLACK, BLACK], lambda j, i, c: SHINE if i == 0 and j < 3 else c))

    for id in ('arm', 'fore', 'hand'):
        vs, fs, cs = geo[id + '1']
        geo[id + '-1'] = ([(x, y, -z) for x, y, z in vs], [f[::-1] for f in fs], list(cs))


def clump():
    """One slice of the wing's trailing edge: a flight feather with the coverts over and under its root."""
    start('clump')
    quill(V(), X, Z, 11.5, 1.0, .3, .04, .1)
    for up in (1, -1):
        for q, (size, t) in enumerate(((7.0, .42), (4.9, .54), (3.1, .66))):
            for k in (-1, 1):
                quill(V((-.1, .33 * k, up * (.2 + .17 * q) + .03 * k)), X + Y * .02 * k, Z * up, size * (1 + .04 * k), .5, t - (.06 if up < 0 else 0), .02, .12 * up, False, q < 2 and up > 0)


def scaly(rows):
    """A bird's shin or toe: knobbed yellow rings."""
    n = 8
    closed(lambda: loft([[V((x, r * cos(a) * .95, r * sin(a))) for a in (pi / n + 2 * pi * i / n for i in range(n))] for x, r in rows],
                        [OCHRE if j % 2 else YELLOW for j in range(len(rows))], lambda j, i, c: OCHRE if 4 <= i <= 6 else GOLD if i in (1, 2) and j % 2 == 0 else c))


def eye(s):
    """Where an eye sits on the head, and the way it looks out: s is 1 for the left."""
    return V((1.05, s * 1.22, .1)), V((.68, s * .73, .02)).normalized()


def head():
    """Origin where the neck ends, beak to +X; the side profile is the sketches' headSide at 1/21."""
    start('head')
    skull = Tube([((-2.6, 0, -.1), .7, .8, .8), ((-1.7, 0, 0), 1.35, 1.35, 1.35), ((-.5, 0, .08), 1.72, 1.6, 1.65), ((.6, 0, .02), 1.55, 1.42, 1.45), ((1.5, 0, -.05), 1.08, 1.08, 1.05), ((2.0, 0, -.1), .75, .8, .75)])
    skull.solid(6, 12, 4)
    eyes = [eye(s)[0] for s in (-1, 1)]
    clear = lambda p: p.x < 2.3 and not any(p.y * e.y > 0 and abs(p.y) > .5 and -.45 < p.x - e.x < 1.5 and abs(p.z - e.z) < .52 for e in eyes)  # none lies back over an eye
    skull.plume(.42, 1.15, .25, lambda t, a: .66 + .26 * max(0, sin(a)) - .2 * max(0, -sin(a)) - .06 * abs(cos(a)), -1, .12, 1, clear, .2)
    for i in range(7):  # the back of the skull, hanging over the neck
        for k in range(7):
            y, z = -.95 + 1.9 * (k + .5 * (i % 2)) / 6, .95 - 1.75 * i / 6
            leaf(V((-2.62 + .35 * (y * y + z * z), y, z)), V((-.25, y * .35, -1)), V((-1, y * .5, .35)).normalized(), 1.2, .26, .5 + .1 * z, .3)
    # the ruff: cheek feathers standing out round the face, then the crest
    for q, (x, r, size, w, t) in enumerate(((.35, 1.35, 1.7, .25, .46), (-.4, 1.5, 2.2, .28, .38), (-1.2, 1.4, 2.6, .3, .3))):
        n = 22
        for i in range(n):
            a = 2 * pi * (i + .5 * (q % 2)) / n
            out = V((0, cos(a), sin(a)))
            quill(V((x, 0, 0)) + out * r, out * (.62 + .1 * q) + V((-1, 0, 0)) + V([rng.uniform(-.1, .1) for _ in range(3)]), out + X * .7, size * rng.uniform(.85, 1.2) * (.8 if sin(a) < -.5 else 1), w, t + .14 + .14 * sin(a), shaft=q > 0)
    for q in range(2):
        for i in range(9):
            a = radians(6 + 168 * (i + .5 * q) / 8.5)
            out = V((0, cos(a), sin(a)))
            quill(V((-.1 - .75 * q, 0, .1)) + out * 1.25, out * (.8 - .2 * q) + V((-1, 0, 0)), X + out * .4, (3.3 + .6 * abs(sin(5 * a))) * rng.uniform(.8, 1.15), .27, .26 + .12 * q, -.02)

    for s, e in zip((-1, 1), eyes):
        n = eye(s)[1]
        up = (Z - n * n.z).normalized()
        side = n.cross(up)
        disc = lambda c, r, k=10, sq=1: [c + (side * cos(2 * pi * i / k) + up * sin(2 * pi * i / k) * sq) * r for i in range(k)]
        closed(lambda: loft([disc(e - n * .5, .62), disc(e + n * .05, .62), disc(e + n * .12, .47)], [BLACK] * 3))
        closed(lambda: loft([disc(e - n * .1, .4), disc(e + n * .19, .4), disc(e + n * .27, .3)], AMBER))
        g = e + n * .28 + up * .13 + X * .1
        closed(lambda: loft([disc(g, .055, 5), disc(g + n * .05, .055, 5)], GLINT))
        closed(lambda: beam(e + n * .16 - side * s * .5 - up * .36, e + n * .16 + side * s * .5 - up * .3, .1, .1, GOLD))
        # the brow: a black wedge from the beak's root, low, to behind the eye, high, roofing the eye
        rows = []
        for p, w, h in (((2.15, .26, .5), .1, .1), ((1.75, .95, .36), .42, .22), ((1.2, 1.42, .5), .5, .25), ((.5, 1.75, .84), .46, .28), ((-.3, 1.9, 1.24), .34, .24), ((-1.2, 2.05, 1.75), .05, .05)):
            p = V((p[0], s * p[1], p[2]))
            rows.append([p + V((0, s, -.12)) * w, p + V((0, 0, 1)) * h, p - V((0, s, 0)) * w, p - V((0, 0, 1)) * h])
        closed(lambda: loft(rows, 0))
        for k in range(7):
            f = k / 6
            leaf(V((1.7 - 1.7 * f, s * (.92 + .92 * f), .56 + .66 * f)), V((-1, s * .75, .5)), V((.3, s * .55, .8)).normalized(), .8, .15, .16, .1)

    # the beak: flat bridge, hard corner, hook. (top x, z), (edge x, z), half width
    S = [((1.35, .8), (.75, -1.1), 1.02), ((2.45, .92), (1.95, -.84), .86), ((2.52, .9), (2.05, -.82), .82), ((3.35, .8), (3.1, -.68), .62), ((4.1, .66), (3.95, -.72), .44), ((4.27, .53), (4.05, -.8), .4), ((4.9, -.28), (4.42, -1.2), .26), ((5.0, -.95), (4.76, -1.5), .13)]
    rows = []
    for (tx, tz), (bx, bz), w in S:
        T, B = V((tx, 0, tz)), V((bx, 0, bz))
        rows.append([T + (B - T) * f + Y * w * m for f, m in ((0, .16), (.2, .6), (.55, .95), (1, 1), (1, 0), (1, -1), (.55, -.95), (.2, -.6), (0, -.16))])
    rows.append([V((5.05, 0, -2.0))] * 9)
    band = [GOLD, UMBER, UMBER, HORN, HORN, BLACK, BLACK, BLACK]

    def paint(j, i, c):
        if i in (3, 4): return MOUTH if j < 5 else BLACK
        if j == 0: return YELLOW if i in (2, 5) else GOLD
        if j == 1: return OCHRE
        if i == 8: return SHINE if j < 7 else BLACK
        return c
    closed(lambda: loft(rows, band, paint))
    for s in (-1, 1):
        closed(lambda: loft([[V((2.0 + dx, s * y, .34 + dz)) for dx, dz in ((-.17, -.1), (0, .1), (.17, .1), (0, -.1))] for y in (.6, .8)], 0))

    # the throat: a black lump round the jaw's hinge, inside the beak, so an open mouth shows black and no feathers
    closed(lambda: loft([[V((.95 + 1.15 * cos(b), .72 * sin(b) * cos(a), -1.12 + .6 * sin(b) * sin(a))) for a in (2 * pi * i / 10 for i in range(10))] for b in (pi * j / 8 for j in (.4, 1.5, 3, 4, 5, 6.5, 7.6))], 0))

    # what moves in an eye, drawn once for both: x out of the eye, z up
    ring = lambda x, r: [V((x, r * cos(2 * pi * i / 10), r * sin(2 * pi * i / 10))) for i in range(10)]
    start('pupil')
    closed(lambda: loft([ring(.1, .17), ring(.3, .17)], BLACK))
    start('lid')  # the front of a ball round the eye's middle: rolled up under the brow, or down over the eye
    ball = lambda lat, lon, r: V((cos(radians(lon)) * cos(radians(lat)), sin(radians(lon)), cos(radians(lon)) * sin(radians(lat)))) * r
    lons = [-62 + 124 * i / 8 for i in range(9)]
    closed(lambda: loft([[ball(lat, lon, .6) for lon in lons] + [ball(lat, lon, .54) for lon in lons[::-1]] for lat in (-46, -28, -10, 8, 26, 44)], 3))

    start('jaw')  # hinge at 0
    rows = []
    for x, w, z, h in ((-.3, .98, 0, .55), (.8, .84, -.02, .6), (2.0, .6, 0, .55), (2.7, .4, .06, .42), (3.4, .1, .16, .12)):
        rows.append([V((x, w, z)), V((x, w * .78, z - .06)), V((x, 0, z - .16)), V((x, -w * .78, z - .06)), V((x, -w, z)), V((x, -w * .6, z - h * .8)), V((x, 0, z - h)), V((x, w * .6, z - h * .8))])
    closed(lambda: loft(rows, [GOLD, GOLD, HORN, HORN], lambda j, i, c: MOUTH if i in (1, 2) else c))
    closed(lambda: loft([[V((x, w * y, z + h)) for y, h in ((1, 0), (.4, .12), (-.4, .12), (-1, 0), (0, -.1))] for x, w, z in ((0, .5, -.05), (1.4, .42, .08), (2.4, .26, .12), (2.8, .08, .1))], TONGUE))
    for i in range(26):
        a = radians(200 + 140 * rng.random())
        x = rng.uniform(-.5, .55)
        leaf(V((x, .95 * cos(a), .1 + .75 * sin(a))), V((-1, 0, -.35)), V((0, cos(a), sin(a))), 1.25, .22, .36, .25)


# ---------------------------------------------------------------- poses
def frame(at, x, y):
    x = x.normalized()
    y = (y - x * y.dot(x)).normalized()
    return Matrix.Translation(at) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()


def turn(axis, deg):
    return Matrix.Rotation(radians(deg), 4, axis)


FLIPY, FLIPZ = Matrix.Diagonal((1, -1, 1, 1)), Matrix.Diagonal((1, 1, -1, 1))


def bend(a, b, l1, l2, pole):
    """Where the joint between two bones goes."""
    d = b - a
    far = min(d.length, (l1 + l2) * .999)
    d.normalize()
    k = (l1 * l1 - l2 * l2 + far * far) / (2 * far)
    pole = (pole - d * pole.dot(d)).normalized()
    return a + d * k + pole * max(0, l1 * l1 - k * k) ** .5


def flare(keys, u):
    """Which way the feather at u, 0 at the body to 1 at the wrist, points, and which way its light side faces."""
    u *= len(keys) - 1
    j = min(int(u), len(keys) - 2)
    return [V(a).lerp(V(b), u - j).normalized() for a, b in zip(keys[j], keys[j + 1])]


def between(a, b, f):
    """A matrix part of the way from one to another."""
    if f <= 0 or f >= 1:
        return b if f >= 1 else a
    (p, q, k), (p1, q1, k1) = a.decompose(), b.decompose()
    return Matrix.LocRotScale(p.lerp(p1, f), q.slerp(q1, f), k.lerp(k1, f))


def pose(p):
    """[(piece, matrix)] for a pose."""
    out = []
    root = p['root']
    put = lambda id, m: out.append((id, root @ m))
    b = p.get('breath', 0)  # the chest fills
    put('body', Matrix.Translation(V((2, 0, 11))) @ Matrix.Diagonal((1 + .012 * b, 1 + .05 * b, 1 + .035 * b, 1)) @ Matrix.Translation(V((-2, 0, -11))))
    at, pitch = V((5.6, 0, 14.0)), p['neck'][0]
    for i in range(NECK):
        pitch, yaw = p['neck'][i], p.get('yaw', 0) * (i + 1) / NECK
        way = V((cos(radians(pitch)) * cos(radians(yaw)), cos(radians(pitch)) * sin(radians(yaw)), sin(radians(pitch))))
        put(f'neck{i}', frame(at, way, V((-sin(radians(yaw)), cos(radians(yaw)), 0))))
        at = at + way * LINK
    y = radians(p.get('look', p.get('yaw', 0)))
    h = Matrix.Translation(at + way * .7) @ turn('Z', p.get('look', p.get('yaw', 0))) @ turn('Y', p['head']) @ turn('X', p.get('tilt', 0)) @ Matrix.Scale(1.5, 4)
    put('head', h)
    for s in (1, -1):
        e, n = eye(s)
        socket, (across, high) = frame(e, n, Z.cross(n)), p.get('eyes', (0, 0))  # eyes: how far they look to his left and up, -1 to 1
        put('pupil', h @ Matrix.Translation(Z.cross(n) * .16 * across + Z * .11 * high) @ socket)
        put('lid', h @ socket @ Matrix.Translation(V((-.2, 0, 0))) @ turn('Y', -104 * (1 - p.get('lids', 0))))
    put('jaw', h @ Matrix.Translation(V((.75, 0, -1.08))) @ turn('Y', p['jaw']))

    tail = Matrix.Translation(V((-8.4, 0, 9.8))) @ turn('Z', 180 + p.get('wag', 0)) @ turn('Y', -p['tail'])
    put('rump', tail)
    for i in range(12):
        f = (i + .5) / 12 - .5
        put('rectrix', tail @ Matrix.Translation(V((0, f * 1.2, .16 - .5 * abs(f)))) @ turn('Z', p['fan'] * f) @ turn('X', 6))

    for s in (1, -1):
        w = p['wing'][0 if s > 0 else -1]
        # the right side: wing bones have a mesh of their own, mirrored in z; the rest are the same left and right, and keep their upside up
        side = lambda id, m, mirrored=False: put(id + (str(s) if mirrored else ''), m if s > 0 else FLIPY @ m @ (FLIPZ if mirrored else FLIPY))
        shoulder = V((3.6, 2.4, 13.0))
        elbow = shoulder + V(w['arm']).normalized() * ARM
        wrist = elbow + V(w['fore']).normalized() * FORE
        side('arm', frame(shoulder, elbow - shoulder, V(w['armback'])), True)
        A, E = frame(shoulder, elbow - shoulder, V(w['armback'])), frame(elbow, wrist - elbow, V(w['back']))
        side('fore', E, True)
        F = frame(wrist, wrist - elbow, V(w['back']))
        # The trailing edge is one run of feathers: along the upper arm, fanned round the elbow, along the forearm. lift tips
        # them up off the wing: at the body, at the elbow, and eased to nothing at the wrist.
        run = []
        for j in (3, 2, 1):  # shorter and flatter onto the back, so the wing grows out of the body
            m = A @ Matrix.Translation(V((.5 - .75 * j, .2, -.01 * j))) @ turn('X', w['lift'][0] * (1 - j / 3)) @ turn('Z', w['armsweep'][0] - 5 * j)
            run.append((m.to_translation(), m.to_quaternion(), .86 - .13 * j))
        for M, n, long, (a0, a1), (k0, k1), lift in (
                (A, 8, ARM, w['armsweep'], (.85, .98), lambda f: w['lift'][0] + (w['lift'][1] - w['lift'][0]) * f),
                (E, 13, FORE, w['sweep'], (.98, 1.06), lambda f: w['lift'][1] * (.5 + .5 * cos(pi * f)))):
            for i in range(n):
                f = (i + .5) / n
                m = M @ Matrix.Translation(V((long * f, .2, .012 * i))) @ turn('X', lift(f)) @ turn('Z', a0 + (a1 - a0) * f)
                run.append((m.to_translation(), m.to_quaternion(), k0 + (k1 - k0) * f))
            if M is A:
                last = run[-1]
        i = run.index(last)
        (p0, q0, k0), (p1, q1, k1) = run[i:i + 2]
        run[i + 1:i + 1] = [(p0.lerp(p1, f), q0.slerp(q1, f), k0 + (k1 - k0) * f) for f in (j / (ELBOW + 1) for j in range(1, ELBOW + 1))]
        raised = w.get('raised', 1) if 'flare' in w else 0
        if raised:  # every feather has a line of its own, a little on from its neighbor's, and lies a little behind it
            for i, (_, _, k) in enumerate(run):
                u = i / (len(run) - 1)
                way, face = flare(w['flare'], u)
                far = u * (ARM + FORE + 1.2) - 1.7  # evenly down both bones, or they bunch at the elbow
                at = A @ V((far, .2, 0)) if far < ARM else E @ V((far - ARM, .2, 0))
                (p0, q0, k0), q1 = run[i], frame(at, way, face.cross(way)).to_quaternion()
                run[i] = (p0.lerp(at - face * .04 * i, raised), q0.slerp(q1, raised), k0 + (k * w['long'] - k0) * raised)
        for at, q, k in run:
            side('clump', Matrix.LocRotScale(at, q, V((k, k, k))) @ turn('X', 4))
        H = F @ turn('Y', w.get('flex', 0)) @ turn('Z', w['fold'])  # flex: the tips bent down
        if raised:  # the hand lies along the forearm, behind it
            way, face = flare(w['flare'], .8)
            up = (elbow - wrist).normalized()
            H = between(H, frame(wrist + up * 1.4 - face * 1.1, up, way), raised)
        side('hand', H, True)
        for i in range(10):
            f = i / 9
            a = w['fan'][0] + (w['fan'][1] - w['fan'][0]) * f
            long = .74 + .32 * sin(pi * min(1, .15 + .62 * f)) if w['fan'][0] > 0 else 1.0 + .22 * f
            m = H @ Matrix.Translation(V((.5 + (HAND - .4) * f, 0, .1 - .02 * i)))
            folded = m @ turn('Z', a) @ Matrix.Scale(long, 4)
            if raised:  # on the same curve as the feathers in front
                way, face = flare(w['flare'], 1 - f * .27)
                folded = between(folded, frame(m.to_translation() - face * (1.5 + .05 * (9 - i)), way, face.cross(way)) @ Matrix.Scale(.76 + .2 * sin(pi / 2 * (1 - f)), 4), raised)  # growing out of the row in front
            side('primary', folded @ turn('X', 7))
        foot(side, w['grip'], F, 1.1, w['curl'], w.get('rolls', 'flex' in w))
        l = p['leg'][0 if s > 0 else -1]
        hip, ankle = V((-3.6, 2.2, 9.6)), V(l['ankle'])
        knee = bend(hip, ankle, THIGH, SHIN, V((1, .25, .1)))
        paw = ankle + V(l['foot']).normalized() * FOOT
        side('thigh', frame(hip, knee - hip, Y))
        side('shin', frame(knee, ankle - knee, Y))
        side('shank', frame(ankle, paw - ankle, Y))
        foot(side, (paw, V(l['toes'])), None, 1.2, l['curl'])
    return out


def foot(side, grip, F, k, curl, rolls=0):
    """Four toes, each a toe and a talon. grip: where and which way; with F, a wrist, only which way; rolls: how far it tips with the wing."""
    if F is not None:
        at = F @ V((.1, 0, 0))
        way = V(grip)
    else:
        at, way = grip
    way = way.normalized()
    span = Y.lerp(F.col[0].to_3d(), rolls) if rolls else Y
    left = (span - way * way.dot(span)).normalized()
    up = way.cross(left)
    for a, m in ((-34, 1.0), (0, 1.12), (36, 1.0), (172, .9)) if F is None else ((-42, .95), (-12, 1.1), (18, 1.05), (56, .85)):  # a wrist has no hind claw: it would go through the wing
        m *= k
        d = way * cos(radians(a)) + left * sin(radians(a))
        lat = up.cross(d)
        T = frame(at + d * .35 * k, d, lat) @ turn('Y', curl[0]) @ Matrix.Scale(m, 4)
        side('toe', T)
        side('talon', T @ Matrix.Translation(V((1.8, 0, 0))) @ turn('Y', curl[1]))


FOLDED = dict(
    root=Matrix(), neck=[60, 82, 96, 98, 86, 66, 45, 25], head=28, jaw=16, tail=14, fan=80,
    wing=[dict(arm=(-.72, .62, .34), armback=(-.35, -1, -.3), fore=(.6, .16, -.81), back=(-.8, 0, -.6), lift=(6, 10), armsweep=(120, 100), sweep=(112, 152), fold=168, fan=(-46, 4), grip=(1, .25, -.12), curl=(-14, 30))],
    leg=[dict(ankle=(-4.6, 3.3, 6.2), foot=(.3, .06, -1), toes=(1, .2, 0), curl=(-8, 32))])
# the standing idle, meant to frighten: the folded stance with every wing feather raised
# From the side the feathers rise 40 degrees at the body and turn, one by one, to nearly level at the wrist.
STAND = dict(FOLDED, wing=[dict(FOLDED['wing'][0], long=1.12, flare=[
    ((-.77, .08, .64), (.38, .2, .44)), ((-.75, .2, .62), (.39, .24, .43)), ((-.73, .34, .57), (.4, .3, .41)),
    ((-.71, .49, .47), (.42, .36, .4)), ((-.7, .62, .31), (.43, .48, .41)), ((-.72, .68, .11), (.42, .63, .44))])])
FLY = dict(
    root=turn('Y', -2), neck=[24, 20, 12, 4, -6, -16, -24, -30], head=26, jaw=30, tail=-8, fan=48,
    wing=[dict(arm=(-.25, .95, .42), armback=(-1, 0, -.05), fore=(.32, .93, .22), back=(-1, .1, 0), lift=(22, 38), armsweep=(112, 100), sweep=(102, 80), fold=12, fan=(76, 4), grip=(1, .1, -.1), curl=(0, 60))],
    leg=[dict(ankle=(-6.0, 2.0, 6.7), foot=(.8, 0, -.7), toes=(.9, .1, -.5), curl=(40, 75))])


def shots():
    #  pose, label, camera, target, ortho width
    return [
        (STAND, 'Guard', (60, 62, 34), (-2, 0, 13), 60), (STAND, 'Side', (0, 90, 14), (-3, 0, 14), 58), (STAND, 'Front', (90, 0, 16), (0, 0, 17), 54),
        (STAND, 'Back', (-80, 20, 40), (-4, 0, 13), 56), (STAND, 'Face', (60, 26, 27), (12.6, 0, 27), 17), (STAND, 'Beak', (12, 60, 27), (12.6, 0, 27), 17),
        (FLY, 'Flight', (52, 52, 56), (0, 0, 15), 92), (FLY, 'Tail', (-50, 25, 60), (-13, 0, 10), 34), (FLY, 'Tail side', (-20, 80, 14), (-13, 0, 10), 34), (STAND, 'Rump', (-60, 45, 40), (-13, 0, 11), 34), (FLY, 'Mouth', (62, 70, -40), (24, 0, 13), 16), (FLY, 'Mouth side', (24, 90, 13), (24, 0, 13), 16), (FLY, 'Head on', (90, 0, 18), (0, 0, 12), 104), (FLY, 'Below', (40, 70, -45), (0, 0, 15), 92), (STAND, 'Nape', (-40, 20, 40), (9, 0, 27), 17), (FLY, 'Above', (-30, 20, 90), (0, 0, 12), 100)]


def main():
    rng.seed('eagle')
    geo.clear()
    bird()
    mats = [material('eagle' + str(i), h) for i, h in enumerate(PALETTE)]
    for m in mats:
        m.diffuse_color = m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value
    meshes = {}
    for id, (vs, fs, cs) in geo.items():
        me = bpy.data.meshes.new(id)
        me.from_pydata(vs, [], fs)
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set('material_index', cs)
        meshes[id] = me
    count = {id: sum(len(f) - 2 for f in fs) for id, (vs, fs, cs) in geo.items()}
    assert max(count.values()) < 20000
    print({k: v for k, v in count.items()})
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    sh.light, sh.color_type, sh.show_shadows, sh.show_cavity = 'STUDIO', 'MATERIAL', True, True
    sh.show_specular_highlight, sh.show_backface_culling = False, True  # as Roblox draws it
    scene.view_settings.view_transform, scene.view_settings.exposure = 'Standard', 1.5
    scene.world = bpy.data.worlds.new('Sky')
    scene.world.color = (.27, .245, .2)
    scene.render.resolution_x, scene.render.resolution_y = 1200, 900
    cam = bpy.data.objects.new('Camera', bpy.data.cameras.new('Camera'))
    cam.data.type, cam.data.clip_end = 'ORTHO', 500
    scene.collection.objects.link(cam)
    scene.camera = cam
    for name, p in (('Standing', STAND), ('Flying', FLY)):
        objs = []
        for id, m in pose(p):
            o = bpy.data.objects.new(id, meshes[id])
            o.matrix_world = m
            scene.collection.objects.link(o)
            objs.append(o)
        print({k: round(min((o.matrix_world @ v.co).z for o in objs if o.data.name == 'talon' and (o.matrix_world.translation.x > 5) == k for v in o.data.vertices), 2) for k in (True, False)}, 'lowest talon: wrists, feet')
        pts = [o.matrix_world @ V(c) for o in objs for c in o.bound_box]
        print(name, len(objs), 'parts', sum(count[o.data.name] for o in objs), 'triangles', [(round(min(a), 1), round(max(a), 1)) for a in zip(*pts)])
        for q, label, pos, at, wide in shots():
            if q is p and (not ONLY or label in ONLY.split(',')):
                cam.data.ortho_scale = wide
                cam.location = pos
                cam.rotation_euler = (V(at) - V(pos)).to_track_quat('-Z', 'Y').to_euler()
                scene.render.filepath = str(OUT / f'{label}.png')
                bpy.ops.render.render(write_still=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT / f'Eagle {name}.blend'))
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)


if __name__ == '__main__':
    main()
