# The world map's countries, borders, roads and names, as one smooth sheet draped over the land. After build-onslaught-atlas.mjs:
#   blender -b -P tools/build-atlas-land.py
# Reads assets/models/world-map/land.json (whose each four-stud cell is, and how high the ground). The whole map is
# triangulated at once, so neighbours share every corner on their border and nothing can open between them; then it is
# lifted until no ground shows through. Writes src/server/AtlasMeshes/*.luau (baked by server/AtlasBake.server.luau)
# and src/client/AtlasNames.luau.
import json, math, os, shutil, sys
from collections import defaultdict
import numpy as np
from mathutils import Vector, noise
from mathutils.geometry import delaunay_2d_cdt

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
D = json.load(open(os.path.join(ROOT, 'assets/models/world-map/land.json')))
N = D['n']; HALF = N * 2
L = np.array(D['label']).reshape(N, N); TOP = np.array(D['top'], float).reshape(N, N)
SEA, WATER = 0, 28
land = lambda o: 0 < o < WATER
nation = lambda o: 0 < o < 16

# --- the borders: the grid's edges between two owners, chained from junction to junction, each chain smoothed once
P = np.full((N + 2, N + 2), SEA); P[1:-1, 1:-1] = L
links = defaultdict(dict)
for j in range(N + 1):
    for i in range(N + 1):
        a, b, c = int(P[j + 1, i + 1]), int(P[j, i + 1]), int(P[j + 1, i])
        if a != b: links[i, j][i + 1, j] = links[i + 1, j][i, j] = (min(a, b), max(a, b))
        if a != c: links[i, j][i, j + 1] = links[i, j + 1][i, j] = (min(a, c), max(a, c))
joint = lambda p: len(links[p]) != 2 or len(set(links[p].values())) > 1
done, arcs = set(), []
def walk(p, q):
    who, path = links[p][q], [p, q]
    done.add(frozenset((p, q)))
    while not joint(path[-1]) and path[-1] != path[0]:
        r = next(x for x in links[path[-1]] if x != path[-2])
        done.add(frozenset((path[-1], r))); path.append(r)
    arcs.append((who, path))
for start in (True, False): # from the junctions, then the closed loops left over
    for p in list(links):
        if joint(p) == start:
            for q in list(links[p]):
                if frozenset((p, q)) not in done: walk(p, q)
def smooth(who, path):
    a = np.array(path, float) * 4 - HALF
    loop = path[0] == path[-1]
    for _ in range(10 if SEA in who or WATER in who else 60):
        if loop:
            q = a[:-1]; q = q * .5 + (np.roll(q, 1, 0) + np.roll(q, -1, 0)) * .25; a = np.vstack([q, q[:1]])
        elif len(a) > 2:
            a[1:-1] = a[1:-1] * .5 + (a[:-2] + a[2:]) * .25
    return a
arcs = [(w, smooth(w, p)) for w, p in arcs if len(p) > 3 or p[0] != p[-1]]

# --- one triangulation of everything: the borders, a ring of points either side (the rims fade over it), and a grid
pts, edges, index = [], [], {}
def corner(x, z):
    k = (round(x, 2), round(z, 2))
    if k not in index: index[k] = len(pts); pts.append(k)
    return index[k]
for _, a in arcs:
    ids = [corner(*p) for p in a]
    edges += [(p, q) for p, q in zip(ids, ids[1:]) if p != q]
rimmed = len(pts)
near = defaultdict(list)
for p in pts: near[int(p[0] // 12), int(p[1] // 12)].append(p)
def clear(x, z, r, also=near):
    u, v = int(x // 12), int(z // 12)
    return all((x - p) ** 2 + (z - q) ** 2 >= r * r for a in (-1, 0, 1) for b in (-1, 0, 1) for p, q in also.get((u + a, v + b), ()))
ring = defaultdict(list)
for _, a in arcs:
    t = np.gradient(a, axis=0) if len(a) > 2 else np.repeat(a[1:] - a[:1], 2, 0)
    m = np.stack([-t[:, 1], t[:, 0]], 1) / np.maximum(np.hypot(*t.T), 1e-6)[:, None]
    for s in (-7, 7):
        for x, z in (a + m * s)[::2]:
            if clear(x, z, 6) and clear(x, z, 4, ring):
                corner(x, z); ring[int(x // 12), int(z // 12)].append((x, z))
for j in range(N // 2):
    for i in range(N // 2):
        x, z = i * 8 + 4 - HALF + (j % 2) * 4, j * 8 + 4 - HALF
        if x < HALF and P[int((z + HALF) // 4) + 1, int((x + HALF) // 4) + 1] and clear(x, z, 9) and clear(x, z, 5, ring): corner(x, z)
V, E, F, _, OE, _ = delaunay_2d_cdt([Vector(p) for p in pts], edges, [], 0, 1e-4)
V = np.array([tuple(v) for v in V]); F = [tuple(f) for f in F]
fence = {frozenset(e) for e, o in zip(E, OE) if o}
rim = np.zeros(len(V), bool)
for e in fence: rim[list(e)] = True
# whose each piece is: flood between the borders, then the cells under it vote
beside = defaultdict(list)
for t, f in enumerate(F):
    for k in range(3): beside[frozenset((f[k], f[(k + 1) % 3]))].append(t)
whose = np.full(len(F), -1); area = lambda f: abs(np.cross(*(np.append(V[f[k]] - V[f[0]], 0) for k in (1, 2)))[2]) / 2
for t in range(len(F)):
    if whose[t] >= 0: continue
    flood, votes = [t], defaultdict(float); whose[t] = 99
    for q in flood:
        f = F[q]; c = V[list(f)].mean(0); i, j = ((c + HALF) // 4).astype(int)
        votes[int(L[j, i]) if 0 <= i < N and 0 <= j < N else SEA] += area(f)
        for k in range(3):
            e = frozenset((f[k], f[(k + 1) % 3]))
            if e not in fence:
                for r in beside[e]:
                    if whose[r] < 0: whose[r] = 99; flood.append(r)
    whose[flood] = max(votes, key=votes.get)
# where a country is so narrow that a piece has all three corners on borders, they don't darken, or it would right through
narrow = {(whose[t], k) for t in range(len(F)) if rim[list(F[t])].all() and area(F[t]) > 3 for k in F[t]}
tris = [t for t in range(len(F)) if land(whose[t])]

# --- drape it: level with the ground, then up wherever ground is still above it
def ground(x, z):
    u, v = (x + HALF) / 4 - .5, (z + HALF) / 4 - .5; i, j = int(math.floor(u)), int(math.floor(v)); u -= i; v -= j
    g = [(TOP[b, a], w) for a, b, w in ((i, j, (1-u)*(1-v)), (i+1, j, u*(1-v)), (i, j+1, (1-u)*v), (i+1, j+1, u*v)) if 0 <= a < N and 0 <= b < N and land(L[b, a])]
    s = sum(w for _, w in g)
    return sum(y * w for y, w in g) / s if s > 1e-6 else 0
Y = np.array([ground(*p) for p in V])
def under(t, step): # the points of a grid of `step` studs under a triangle: column, row and its three weights
    a, b, c = V[list(F[t])]
    lo, hi = np.minimum(np.minimum(a, b), c), np.maximum(np.maximum(a, b), c)
    i = np.arange(math.ceil((lo[0] + HALF) / step - .5), math.floor((hi[0] + HALF) / step - .5) + 1)
    j = np.arange(math.ceil((lo[1] + HALF) / step - .5), math.floor((hi[1] + HALF) / step - .5) + 1)
    i, j = (g.ravel() for g in np.meshgrid(i, j)); x, z = (i + .5) * step - HALF, (j + .5) * step - HALF
    d = (b[1]-c[1])*(a[0]-c[0]) + (c[0]-b[0])*(a[1]-c[1])
    if abs(d) < 1e-9: return i[:0], j[:0], np.zeros((3, 0))
    u = ((b[1]-c[1])*(x-c[0]) + (c[0]-b[0])*(z-c[1])) / d; v = ((c[1]-a[1])*(x-c[0]) + (a[0]-c[0])*(z-c[1])) / d
    ok = (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (i >= 0) & (j >= 0) & (i * step < 2 * HALF) & (j * step < 2 * HALF)
    return i[ok], j[ok], np.array([u[ok], v[ok], 1 - u[ok] - v[ok]])
cells = [(t, *under(t, 4)) for t in tris]
for turn in range(40):
    worst = 0
    for t, i, j, w in cells:
        if not len(i): continue
        dry = (L[j, i] > 0) & (L[j, i] < WATER)
        short = np.where(dry, TOP[j, i] - Y[list(F[t])] @ w, 0).max()
        if short > .05: Y[list(F[t])] += short; worst = max(worst, short)
    if not worst: break
assert not worst, 'ground still shows through'
Y += .6
covered = np.zeros((N, N), bool)
for t, i, j, w in cells: covered[j, i] = True
# A block of ground sticking out past the smooth coast goes: to the sea, or to the water it borders.
bare = np.argwhere((L > 0) & (L < WATER) & ~covered)
FIELD = os.path.join(ROOT, 'src/client/AtlasField.luau'); field = open(FIELD).read().split('\n'); first = next(k for k, r in enumerate(field) if r.startswith('"'))
for j, i in bare:
    r = field[first + j]; wet = (L[max(0, j-2):j+3, max(0, i-2):i+3] == WATER).any()
    field[first + j] = r[:1 + 2*i] + ('01' if wet else '00') + r[3 + 2*i:]
open(FIELD, 'w', newline='\n').write('\n'.join(field)); bare = len(bare)

# the sheet's height every two studs, for the ribbons to lie on
S = np.full((2 * N, 2 * N), .3)
for t in tris:
    i, j, w = under(t, 2); S[j, i] = Y[list(F[t])] @ w
def sheet(x, z):
    i, j = int((x + HALF) // 2), int((z + HALF) // 2)
    return S[max(0, j-1):j+2, max(0, i-1):i+2].max()

# --- out: hex, two bytes a number. A corner is x, z, y and 1 on a border; a triangle its three corners, facing up.
OUT = os.path.join(ROOT, 'src/server/AtlasMeshes'); shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
word = lambda v: '%04x' % min(65535, max(0, round(v)))
def write(name, kind, color, verts, faces): # a corner's last number picks its color, of a list, or (a country's) darkens it on a border
    if isinstance(color, str): color = [color]
    assert len(verts) < 60000 and len(faces) <= 20000, name
    v = ''.join(word((x + HALF) * 32) + word((z + HALF) * 32) + word(y * 256) + '%02x' % int(r) for x, z, y, r in verts)
    f = ''.join(word(a) + word(b) + word(c) for a, b, c in faces)
    open(os.path.join(OUT, name + '.luau'), 'w', newline='\n').write('-- Generated by tools/build-atlas-land.py.\nreturn {kind="%s",colors={%s},v="%s",t="%s"}\n' % (kind, ','.join('"%s"' % c for c in color), v, f))
def up(a, b, c): # counterclockwise from above, where x is right and z is down
    return (a, b, c) if (b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0]) < 0 else (a, c, b)
total = 0
for o in range(1, WATER):
    ids, faces = {}, []
    for t in tris:
        if whose[t] == o:
            tri = up(*(tuple(V[k]) + (k,) for k in F[t])); faces.append([ids.setdefault(p[2], len(ids)) for p in tri])
    rgb = [int(D['colors'][o-1][k:k+2], 16) / 255 for k in (0, 2, 4)]; paper = (.66, .57, .42)
    if nation(o): rgb = [(c * .72 + p * .28) * .86 for c, p in zip(rgb, paper)] # inks, not neon
    write('Country %02d' % o, 'nation' if nation(o) else 'ruin', ''.join('%02x' % round(c * 255) for c in rgb), [(*V[k], Y[k], rim[k] and (o, k) not in narrow) for k in ids], faces)
    total += len(faces)

def ribbon(out, path, width, lift, wall=False): # path: (x, z, y). A wall is solid down to the water, so nothing shows under it
    verts, faces = out; path = [p for k, p in enumerate(path) if not k or math.dist(p[:2], path[k-1][:2]) > .05]
    if len(path) < 2: return
    a = np.array(path); t = np.gradient(a[:, :2], axis=0); t /= np.maximum(np.hypot(*t.T), 1e-6)[:, None]
    near = lambda y, how: np.array([how(y[max(0, k-1):k+2]) for k in range(len(y))])
    tops = near(near(a[:, 2], np.max), np.mean) + lift # no steps, and never lower than it was
    base, n = len(verts), 4 if wall else 2
    for (x, z, _), y, (u, v) in zip(a, tops, t):
        for h in (y, 0)[:n // 2]:
            for s in (-1, 1): verts.append((x - v * s * width / 2, z + u * s * width / 2, h, False))
    def quad(p, q, r, s): faces.extend(([base + p, base + q, base + r], [base + p, base + r, base + s]))
    for k in range(0, (len(a) - 1) * n, n): # left, right (and the same at the foot), then the next step's
        quad(k, k + 1, k + n + 1, k + n)
        if wall: quad(k, k + n, k + n + 2, k + 2); quad(k + n + 1, k + 1, k + 3, k + n + 3)
    if wall: e = (len(a) - 1) * n; quad(1, 0, 2, 3); quad(e, e + 1, e + 3, e + 2)
def fine(a, step):
    out = [a[0]]
    for p, q in zip(a, a[1:]):
        n = max(1, math.ceil(math.dist(p, q) / step)); out += [p + (q - p) * k / n for k in range(1, n + 1)]
    return np.array(out)
LINES = {'Heartland border': ('e8bd62', 2.2, .45), 'Nation borders': ('2b211b', 1.3, .4), 'Ruin borders': ('3a3029', 1.1, .35), 'Shores': ('2f3a40', .7, .3)}
def along(a, width): # each point at the highest of the sheet across the line's own width
    t = np.gradient(a, axis=0) if len(a) > 1 else a * 0; m = np.stack([-t[:, 1], t[:, 0]], 1) / np.maximum(np.hypot(*t.T), 1e-6)[:, None] * width / 2
    at = lambda p: S[min(2*N-1, max(0, int((p[1] + HALF) // 2))), min(2*N-1, max(0, int((p[0] + HALF) // 2)))]
    return [(*p, max(at(p), at(p + q), at(p - q))) for p, q in zip(a, m)]
bags = {k: [([], [])] for k in LINES}
for (a, b), path in arcs:
    if a == SEA and b == WATER: continue
    kind = 'Shores' if a == SEA or b == WATER else 'Nation borders' if nation(b) else 'Heartland border' if nation(a) else 'Ruin borders'
    if len(bags[kind][-1][1]) > 14000: bags[kind].append(([], [])) # a mesh holds 20,000 triangles
    c, w, lift = LINES[kind]; ribbon(bags[kind][-1], along(fine(path, 4), w), w, lift, True)
for k, all in bags.items():
    for m, bag in enumerate(all): write('%s %d' % (k, m + 1), 'shore' if k == 'Shores' else 'line', LINES[k][0], *bag)

# --- the roads: easy curves from town to town, over rivers on a bridge, and ending at a lake's shore
lines, bags = bags, [([], []), ([], [])]
for n, r in enumerate(D['roads']):
    p, q = np.array(r['ends']); d = q - p; long = math.hypot(*d); d /= long; side = np.array([-d[1], d[0]])
    a, b = (((n * m) % 97) / 48 - 1 for m in (37, 61))
    t = np.linspace(0, 1, max(4, int(long / 3.5)))
    line = [p + d * long * k + side * long * (.055 * a * math.sin(math.pi * k) + .03 * b * math.sin(2 * math.pi * k)) for k in t]
    line = [c for c in line if min(math.dist(c, p), math.dist(c, q)) > 3]
    wet = [not land(L[int((z + HALF) // 4), int((x + HALF) // 4)]) for x, z in line]
    run, k = [], 0
    while k < len(line):
        if not wet[k]: run.append((*line[k], sheet(*line[k]))); k += 1; continue
        e = k
        while e < len(line) and wet[e]: e += 1
        if run and e < len(line) and math.dist(line[k], line[e]) < 34: # a bridge
            y0, y1 = run[-1][2], sheet(*line[e])
            run += [(*line[m], y0 + (y1 - y0) * (m - k + 1) / (e - k + 1)) for m in range(k, e)]
        else: # it stops short of the water, and sets off again as far past it
            ribbon(bags[n % 2], run[:-2], 1.5, .4); run = []; e += 2
        k = e
    ribbon(bags[n % 2], run, 1.5, .4)
# --- the wall: a range of mountains all round the Heartland, its foot on the border and nothing through it. And the fog
# past it, over the whole Ruin and a way out to sea: a thick bank, and a thin veil over that. Each is one sheet over a grid.
B = np.array(D['border'], float); B = np.vstack([B, B[:1]])
B = np.vstack([p + (q - p) * np.arange(0, 1, 4 / math.dist(p, q))[:, None] for p, q in zip(B, B[1:])])
for _ in range(60): B = B * .5 + (np.roll(B, 1, 0) + np.roll(B, -1, 0)) * .25 # as smooth as the border's own line
def outside(p): # how far out past the border each point is; less than nothing inside
    d = np.concatenate([np.sqrt(((q[:, None] - B) ** 2).sum(2)).min(1) for q in np.array_split(p, len(p) // 2000 + 1)])
    c = np.roll(B, -1, 0); hit = np.zeros(len(p), bool)
    for (x0, z0), (x1, z1) in zip(B, c):
        if z0 != z1: hit ^= ((z0 > p[:, 1]) != (z1 > p[:, 1])) & (p[:, 0] < x0 + (x1 - x0) * (p[:, 1] - z0) / (z1 - z0))
    return np.where(hit, -d, d)
ease = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
def blanket(step, reach, shape, seed): # a jittered grid; shape(points, how far out): each one's height and color, or no height
    n = int(reach // step); rng = np.random.default_rng(seed)
    p = np.array([(i + (j % 2) * .5, j) for j in range(-n, n + 1) for i in range(-n, n + 1)], float) * step + rng.uniform(-.22, .22, ((2 * n + 1) ** 2, 2)) * step
    y, shade = shape(p, outside(p)); w, faces = 2 * n + 1, []
    for j in range(w - 1):
        for i in range(w - 1):
            a, b, c, d = j * w + i, j * w + i + 1, j * w + w + i, j * w + w + i + 1
            for f in ((a, b, c), (b, d, c)) if j % 2 else ((a, b, d), (a, d, c)):
                if not np.isnan(y[list(f)]).any(): faces.append(f)
    return p, y, shade, faces
def out(name, kind, colors, p, y, shade, faces):
    for m in range(0, len(faces), 16000):
        ids, tri = {}, []
        for f in faces[m:m+16000]: tri.append([ids.setdefault(k, len(ids)) for _, _, k in up(*((*p[k], k) for k in f))])
        write('%s %d' % (name, m // 16000 + 1), kind, colors, [(*p[k], max(0, y[k]), int(shade[k])) for k in ids], tri)
heart = np.array([(x, z) for _, x, z in D['sites'] if nation(L[int((z + HALF) // 4), int((x + HALF) // 4)])])
dice = np.random.default_rng(5); peaks = [] # two rows of them, the tall ones first: x, z, height, how steep
for every, far, low, high in ((7, 20, 38, 56), (6, 37, 24, 38)):
    t = np.gradient(B, axis=0); m = np.stack([t[:, 1], -t[:, 0]], 1) / np.hypot(*t.T)[:, None]
    if outside(B[:1] + m[:1] * 9)[0] < 0: m = -m
    peaks += [(*(B[k] + m[k] * (far + dice.uniform(-4, 4))), dice.uniform(low, high), dice.uniform(1.25, 1.9)) for k in range(0, len(B) - 3, every)]
peaks = np.array(peaks)
def range_(p, d):
    y, shade = np.full(len(p), np.nan), np.zeros(len(p))
    for k in np.flatnonzero((d > -3) & (d < 58)):
        v = Vector((p[k, 0] / 30, p[k, 1] / 30, 0)); crag = noise.fractal(v * 2.6, .9, 2.1, 3)
        room = ease(6, 13, math.sqrt(((heart - p[k]) ** 2).sum(1).min())) # it steps back for a Location
        rise = ease(-1, 15, d[k]) * (1 - ease(36, 57, d[k])) * room
        cone = (peaks[:, 2] - peaks[:, 3] * np.hypot(*(peaks[:, :2] - p[k]).T)).max()
        high = rise * (max(cone, 25 * (1 - ease(24, 50, d[k]))) + 7 * crag)
        y[k] = max(sheet(*p[k]) - 2.5, 0) * (1 - rise) + high + (3 * room if d[k] > 3 else 0)
        shade[k] = 3 if y[k] > 38 + 6 * crag else 2 if y[k] > 25 + 6 * crag else 1 if y[k] > 11 else 0
    return y, shade
WALL = blanket(4.5, 400, range_, 7)
out('Mountains', 'wall', ['4a5240', '5f5d55', '7d7a72', 'dfe3e4'], *WALL)
wet = (L > 0).astype(float) # how near the Ruin's coast: spread some 40 studs out to sea
for _ in range(10): wet = np.maximum.reduce([wet] + [np.roll(wet, s, a) for a in (0, 1) for s in (-1, 1)])
def bank(lift):
    def shape(p, d):
        y, shade = np.full(len(p), np.nan), np.zeros(len(p))
        for k in np.flatnonzero(d > 22):
            i, j = (int(np.clip((v + HALF) // 4, 0, N - 1)) for v in p[k])
            if not wet[j, i]: continue
            v = Vector((p[k, 0] / 74, p[k, 1] / 74, 3.7)); puff = max(.1, 1.05 - noise.voronoi(v)[0][0] ** 2 * 2.1 - noise.voronoi(v * 2.3)[0][0] ** 2 * .7) # round tops, dark creases
            near = wet[max(0, j-3):j+4, max(0, i-3):i+4].mean() if 3 < i < N - 4 and 3 < j < N - 4 else 0
            y[k] = max((14 + lift + 24 * puff) * ease(18, 60, d[k]) ** .5, sheet(*p[k]) + 5 + lift + 4 * puff) * ease(.1, .6, near)
            shade[k] = min(3, max(0, int(puff * 4.2)))
        return y, shade
    return shape
CLOUD = ['8f9ca4', 'adb8be', 'c9d2d6', 'e2e7e9']
FOG = blanket(12, HALF - 6, bank(0), 8)
out('Fog', 'fog', CLOUD, *FOG)
out('Veil', 'veil', CLOUD, *blanket(18, HALF - 6, bank(10), 9))
# where the drifting wisps rise from: along the mountains' far side, and all over the bank
wisps = [(*(p + q), 22) for p, q in zip(B[::11], (lambda t: np.stack([t[:, 1], -t[:, 0]], 1) / np.hypot(*t.T)[:, None] * 40)(np.gradient(B, axis=0))[::11])]
if outside(np.array([w[:2] for w in wisps])).mean() < 0: wisps = [(*(2 * p - np.array(w[:2])), 22) for p, w in zip(B[::11], wisps)]
spread = np.array([(i + (j % 2) * .5, j) for j in range(-8, 9) for i in range(-9, 9)], float) * 98; d = outside(spread)
wisps += [(x, z, 30) for (x, z), far in zip(spread, d) if far > 70 and max(abs(x), abs(z)) < HALF - 4 and wet[int((z + HALF) // 4), int((x + HALF) // 4)]]

# --- how high anything that moves must stand, every eight studs: over the colours, lines, roads and bridges around it
R = S + .8
for verts, _ in bags + [bag for all in lines.values() for bag in all]:
    for x, z, y, _ in verts: i, j = int((x + HALF) // 2), int((z + HALF) // 2); R[j, i] = max(R[j, i], y)
for (x, z), y in zip(*WALL[:2]): # and the mountains, but not the fog: what goes in there is lost to sight
    if y > 0: i, j = int((x + HALF) // 2), int((z + HALF) // 2); R[j, i] = max(R[j, i], y)
stand = [''.join('%02x' % min(255, math.ceil(R[max(0, j-2):j+6, max(0, i-2):i+6].max() * 4)) for i in range(0, 2*N, 4)) for j in range(0, 2*N, 4)]
for k, bag in enumerate(bags): write('Roads %d' % (k + 1), 'road', 'b59a6e', *bag)

# --- the names: for each country the biggest lettering that fits on its land, tilted as it needs
rows = []
for o in range(1, 16): # the Ruin's lie under the fog
    mine = L == o; at = np.argwhere(mine)[::2]; best = (0,)
    words = D['names'][o-1].upper().split()
    for text in {' '.join(words), '\n'.join(words)}:
        lines = text.split('\n'); shape = max(map(len, lines)) * .84 / (len(lines) * 1.15)
        for deg in range(-40, 41, 8):
            c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg)); left = at
            for high in np.arange(5, 60, 1.5): # lettering height in studs, all its lines
                gu, gv = np.meshgrid(np.linspace(-.5, .5, 11) * high * shape / 4, np.linspace(-.5, .5, 5) * high / 4)
                di, dj = np.round(gu * c - gv * s).astype(int).ravel(), np.round(gu * s + gv * c).astype(int).ravel()
                j, i = left[:, :1] + dj, left[:, 1:] + di
                ok = ((j >= 0) & (i >= 0) & (j < N) & (i < N)); ok &= mine[j.clip(0, N-1), i.clip(0, N-1)]
                left = left[ok.mean(1) >= .97]
                if not len(left): break
                size = high / len(lines) * (1 - abs(deg) / 400)
                if size > best[0]:
                    m = left[np.argmin(((left - left.mean(0)) ** 2).sum(1))]
                    best = (size, m[1] * 4 + 2 - HALF, m[0] * 4 + 2 - HALF, deg, high * shape, high, text)
    if best[0]:
        _, x, z, deg, wide, high, text = best
        rows.append('{%s,%g,%g,%.1f,%d,%.1f,%.1f}' % (json.dumps(text), x, z, sheet(x, z) + 3, deg, wide, high))
    else: print('no room for', D['names'][o-1])
def deck(x, z, turn, far): # over the highest of the sheet, and of the shore's line and roads on it, under both piers
    c, s = math.cos(turn), math.sin(turn)
    return max(sheet(x + c * u - s * v, z + s * u + c * v) for u in np.arange(3, far + 5) for v in (-2.2, -1.2, 1.2, 2.2)) + .9
open(os.path.join(ROOT, 'src/client/AtlasNames.luau'), 'w', newline='\n').write('-- Generated by tools/build-atlas-land.py: each country\'s name on the map: text, x, z, y, degrees\n-- clockwise, width, height; and how high each Location stands, on top of the countries\' colours,\n-- and how high a port\'s piers do, clear of them all the way out.\nreturn {names = {\n' + ',\n'.join(rows) + '\n}, stand = {\n' +
    ',\n'.join('%s=%.1f' % (i, max(sheet(x + a, z + b) for a in (-3, 0, 3) for b in (-3, 0, 3))) for i, x, z in D['sites']) + '\n}, deck = {\n' + ',\n'.join('%s=%.1f' % (i, deck(x, z, turn, far)) for i, x, z, turn, far in D['piers']) +
    '\n}, over = { -- and anything that moves: quarter studs, a byte for every eight studs\n' + ',\n'.join('"%s"' % r for r in stand) +
    '\n}, wisps = { -- where the fog\'s particles rise: x, z, y\n' + ',\n'.join('{%.0f,%.0f,%d}' % w for w in wisps) + '\n}}\n')
print('BUILT', len(arcs), 'borders', total, 'triangles', 'lifted in', turn, 'passes;', bare, 'of', int(((L > 0) & (L < WATER)).sum()), 'land cells trimmed off the coast;', len(rows), 'names')
