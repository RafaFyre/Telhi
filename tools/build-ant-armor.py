# Builds the Ant's five armor sets, from basic clothes to a sealed suit, worn by the Ant of build-ant.py, and renders them side by side.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-ant-armor.py
#   ->  assets/models/ant-armor: Ant Armor.blend, sheet.png (three-quarter, front, back) and 1.png to 5.png, 1-side.png to 5-side.png
# Every piece rides on one of the ant's parts (Body, Head, Arm, Forearm, Leg, Shin, Foot), so its moves carry it.
# Roblox space, as in build-ant.py: it faces -Z, its right is +X. Limb pieces are made for its right and mirrored.
import math, os
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "ant-armor")
os.makedirs(OUT, exist_ok=True)

ant = {"__file__": os.path.join(ROOT, "tools", "build-ant.py"), "__name__": "ant"}
with open(ant["__file__"], encoding="utf8") as f:  # the ant itself, without its files and views
	source = f.read()
assert "# --- the Roblox model" in source
exec(source.split("# --- the Roblox model")[0], ant)
parts, HEAD = ant["parts"], ant["HEAD"]

STEEL, PLATE, EDGE, LIGHT = (66, 69, 75), (112, 116, 124), (158, 162, 170), (255, 176, 50)
UNDER, STRAP, LEATHER, CANVAS = (34, 35, 39), (44, 40, 38), (92, 66, 44), (128, 112, 84)
TROUSER, OLIVE, RIM, CLOTH, BRASS = (74, 68, 56), (48, 92, 42), (24, 48, 24), (36, 84, 58), (176, 136, 62)  # CLOTH: the one accent color; its pieces are separate, so it can be any


SET = 0  # the one being made
THIN = lambda: SET <= 3  # clothes, padding and the chestplate over it lie close on his skin; from the fourth set on it's real, thick armor
FLAT = 0.3  # how much of their thickness the thin ones keep
layer = lambda off, on: (0.03 if on == "Body" else 0.022) + off * FLAT if THIN() else off  # clear of his round body between two corners


# --- surfaces: each turns (angle in degrees, height, studs off it) into a point
def about(cf, half, n, grid=(30, [-60, -30, 0, 30, 60])):  # a squarish egg: angle 0 ahead, 90 to its right; height -90 to 90
	def at(a, e, off):
		a, e = math.radians(a), math.radians(e)
		d = V((math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)))
		return cf @ (d * (sum(abs(c / h) ** n for c, h in zip(d, half)) ** (-1 / n) + off))
	at.grid = grid
	return at


# His trunk leans forward, and what he wears on it with him: every level of it is tipped, high behind and low in front
# (the user's red lines, about 30 degrees), easing to level under the belt, where cloth hangs,
# and over the chest, to meet his head all the way round: he has no neck, so nothing he wears stops short of TOP. A height is where that level crosses his middle.
LEAN, MIDDLE, TOP = math.radians(30), 0.1, 2.85  # MIDDLE: the z it's tipped about


def tip(h):
	ease = lambda k: min(1, max(0, k)) ** 2 * (3 - 2 * min(1, max(0, k)))
	return LEAN * ease((h - 1.2) / 0.5) * (1 - 0.7 * ease((h - 2.58) / 0.27))


# PS2 polygon counts: each surface is a few flat facets, cut at `grid` (degrees round, heights up), and everything laid on it
# bends only where they do. So layers stay parallel, and none cuts through another.
def laid(surface, a, h, off):
	wide, rows = surface.grid
	a0, k = math.floor(a / wide + 1e-6) * wide, 0
	k = (a - a0) / wide
	low = max([y for y in rows if y <= h + 1e-6], default=h)
	high = min([y for y in rows if y > h + 1e-6], default=h)
	if low == h or high == h:
		low = high = h
	m = (h - low) / (high - low) if high > low else 0
	at = lambda a, h: surface(a, h, off(a, h))
	return at(a0, low).lerp(at(a0 + wide, low), k).lerp(at(a0, high).lerp(at(a0 + wide, high), k), m)


def outline():  # the ant's trunk, level by level: how far it goes ahead, back and to the side
	eggs, rows = [p for p in parts if p["name"] in ("Body", "Abdomen")], []
	points = [egg["cf"] @ V((x * egg["size"].x / 2, y * egg["size"].y / 2, z * egg["size"].z / 2))
		for egg in eggs for x, y, z in ((math.cos(b) * math.cos(a), math.sin(a), math.cos(a) * math.sin(b))
		for a in numpy.linspace(-1.57, 1.57, 80) for b in numpy.linspace(0, 6.28, 60))]
	for h in numpy.arange(2.9, 1.19, -0.1):
		c, s = math.cos(tip(h)), math.sin(tip(h))
		near = [q for q in points if abs((q.y - h) * c - (q.z - MIDDLE) * s) < 0.05]
		back = [(q.z - MIDDLE) * c + (q.y - h) * s for q in near]
		row = min(back), max(back), max(q.x for q in near)
		if h < 1.65:  # cloth falls straight from the widest level, not in under him
			row = min(row[0], rows[0][0]), max(row[1], rows[0][1]), max(row[2], rows[0][2])
		rows.insert(0, row)
	full = rows[14]  # at 2.6; over that no slimmer than he needs to fill the space under his head
	return rows[:15] + [(min(f, full[0] * 0.88), max(b, full[1] * 0.88), max(w, full[2] * 0.88)) for f, b, w in rows[15:]]


TRUNK = outline()


EGGS = [p for p in parts if p["name"] in ("Body", "Abdomen")]


def skin(at, way):  # how far it is from a point inside him out to his skin
	far = 0.02
	for egg in EGGS:
		into, half = egg["cf"].inverted(), egg["size"] / 2
		o, d = into @ at, into.to_3x3() @ way
		o, d = (V([c / h for c, h in zip(v, half)]) for v in (o, d))
		b, k = o.dot(d), d.dot(d)
		root = b * b - k * (o.dot(o) - 1)
		if root > 0:
			far = max(far, (math.sqrt(root) - b) / k)
	return far


def trunk(a, h, off):
	i = min(max((h - 1.2) / 0.1, 0), len(TRUNK) - 1.001)
	low, high, k = TRUNK[int(i)], TRUNK[int(i) + 1], i % 1
	front, back, side = (p + (q - p) * k for p, q in zip(low, high))
	a, mid = math.radians(a), (front + back) / 2
	s, c, deep = math.sin(a), math.cos(a), (back - front) / 2
	r = (abs(s / side) ** 2.4 + abs(c / deep) ** 2.4) ** (-1 / 2.4) + off
	t = tip(h)
	if THIN():
		bend = 0.06 * c * c * t / LEAN
		r = skin(V((0, h + mid * math.sin(t) + bend, MIDDLE + mid * math.cos(t))), V((s, -c * math.sin(t), -c * math.cos(t)))) + off
	z = mid - c * r
	return V((s * r, h + z * math.sin(t) + 0.06 * c * c * t / LEAN, MIDDLE + z * math.cos(t)))


trunk.grid = 30, [1.2, 1.33, 1.45, 1.6, 1.75, 1.9, 2.1, 2.35, 2.6, 2.75, 2.88]


def limb(p, ahead, r):  # a stick: angle 0 on its outer side (its front, with ahead), 90 ahead (out); height 0 to 1 down it
	x, mid, long = p["cf"].to_3x3().col[0].normalized(), p["cf"].translation, p["size"].x
	ref = V((0, 0, -1)) if ahead else V((1, 0, 0))
	ref = (ref - x * ref.dot(x)).normalized()
	side = V((1, 0, 0)) if ahead else V((0, 0, -1))
	side = (side - x * side.dot(x) - ref * side.dot(ref)).normalized()

	def at(a, t, off):
		a = math.radians(a)
		return mid + x * long * (t - 0.5) + (ref * math.cos(a) + side * math.sin(a)) * (r + off)
	at.grid = 45, []
	return at


# --- pieces
pieces = []  # {set, on: the ant's part it rides on, color, object}


def keep(bm, on, color, bevel, segments, mirror):
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
	bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges)
	for flip in (False, True) if mirror else (False,):
		m = bm.copy()
		if flip:
			m.transform(Matrix.Diagonal((-1, 1, 1, 1)))
			bmesh.ops.reverse_faces(m, faces=m.faces)
		me = bpy.data.meshes.new(on)
		m.to_mesh(me)
		m.free()
		ob = bpy.data.objects.new(f"{SET} {'Left ' if flip else 'Right ' if mirror else ''}{on}", me)
		for f in me.polygons:
			f.use_smooth = True
		me.set_sharp_from_angle(angle=math.radians(50))
		pieces.append({"set": SET, "on": on, "color": color, "ob": ob})
	bm.free()


# A plate laid on a surface. shape: its outline in (angle, height); (a0, a1, h0, h1) for an oblong; closed all the way
# round if that is 360 degrees. rows: heights to cut it at (and step[0] degrees round), off the surface's own grid. off: how far off the surface its inside is, a number or a function of (angle, height).
def plate(surface, on, shape, color, off=0.03, thick=0.06, bevel=0.018, segments=1, step=(18, 0.2), both=False, mirror=False, back=None, rows=None):
	back = on == "Head" if back is None else back  # its inside is only made where it can be seen
	if len(shape) == 4 and not hasattr(shape[0], "__len__"):
		a0, a1, h0, h1 = shape
		shape = [(a0, h0), (a1, h0), (a1, h1), (a0, h1)]
	ring = max(a for a, _ in shape) - min(a for a, _ in shape) >= 359.9
	seams = {min(a for a, _ in shape), max(a for a, _ in shape)} if ring else set()
	rise = off if callable(off) else lambda a, h: off
	lift = rise
	if THIN() and on != "Head":
		lift, thick, bevel, back = lambda a, h: layer(rise(a, h), on), thick * FLAT, 0, False
	wide, heights = (step[0], rows) if rows else surface.grid
	place = (lambda a, h, off: surface(a, h, off(a, h))) if rows else (lambda a, h, off: laid(surface, a, h, off))
	for sign in (1, -1) if both else (1,):
		flat = bmesh.new()
		flat.faces.new([flat.verts.new((a * sign, h, 0)) for a, h in shape])
		for axis in (0, 1):
			low, high = (pick(v.co[axis] for v in flat.verts) for pick in (min, max))
			for cut in heights if axis else [i * wide for i in range(math.ceil(low / wide), math.floor(high / wide) + 1)]:
				if not low + 1e-4 < cut < high - 1e-4:
					continue
				at, normal = V((0, 0, 0)), V((0, 0, 0))
				at[axis], normal[axis] = cut, 1
				bmesh.ops.bisect_plane(flat, geom=flat.verts[:] + flat.edges[:] + flat.faces[:], plane_co=at, plane_no=normal, dist=1e-5)
		bm = bmesh.new()
		flat.verts.index_update()
		inner, outer = ([bm.verts.new(place(v.co.x, v.co.y, lambda a, h: lift(a, h) + t)) for v in flat.verts] for t in (0, thick))
		for f in flat.faces:
			i = [v.index for v in f.verts]
			bm.faces.new([outer[k] for k in i])
			if back:
				bm.faces.new([inner[k] for k in reversed(i)])
		rims = []
		for e in flat.edges:
			p, q = e.verts
			if e.is_boundary and not any(abs(p.co.x - s) < 1e-3 and abs(q.co.x - s) < 1e-3 for s in seams):
				rims.append((p.index, q.index))
		for p, q in rims:  # wound as the outer face beside it
			f = next(f for f in outer[p].link_faces if outer[q] in f.verts)
			i = list(f.verts).index(outer[p])
			if f.verts[(i + 1) % len(f.verts)] is outer[q]:
				p, q = q, p
			bm.faces.new([outer[p], outer[q], inner[q], inner[p]])
		flat.free()
		bm.normal_update()
		pair = {v: i for i, v in enumerate(outer)}
		lean = sum(f.normal.dot(outer[pair[f.verts[0]]].co - inner[pair[f.verts[0]]].co) for f in bm.faces if all(v in pair for v in f.verts))
		if lean < 0:
			bmesh.ops.reverse_faces(bm, faces=bm.faces)
		keep(bm, on, color, bevel, segments, mirror)


def lump(on, points, color, bevel=0.03, segments=1, mirror=False):  # the tightest solid round some points
	bm = bmesh.new()
	for q in points:
		bm.verts.new(q)
	hull = bmesh.ops.convex_hull(bm, input=bm.verts)
	bmesh.ops.delete(bm, geom=[v for v in set(hull["geom_interior"] + hull["geom_unused"]) if isinstance(v, bmesh.types.BMVert)], context="VERTS")
	bmesh.ops.dissolve_limit(bm, angle_limit=0.02, verts=bm.verts, edges=bm.edges)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	keep(bm, on, color, bevel, segments, mirror)


def box(on, surface, a, h, size, color, off=0.0, **more):  # a small box standing on a surface: size across, up, out
	if THIN() and on != "Head":
		off, size, more = layer(off, on), (size[0], size[1], size[2] * FLAT), more
	at = laid(surface, a, h, lambda a, h: off)
	up = (surface(a, h + 0.01, off) - surface(a, h - 0.01, off)).normalized()
	side = surface(a + 1, h, off) - surface(a - 1, h, off)
	side = (side - up * side.dot(up)).normalized()
	out = side.cross(up)
	if out.dot(surface(a, h, off + 0.1) - at) < 0:
		out.negate()
	lump(on, [at + side * x * size[0] / 2 + up * y * size[1] / 2 + out * z * size[2] for x in (1, -1) for y in (1, -1) for z in (0, 1)], color, **more)


upper = next(p for p in parts if p["name"] == "WeaponArm")
fore = next(p for p in parts if p["name"] == "WeaponForearm")
thigh, shin = (next(p for p in parts if p["name"] == n) for n in ("Leg", "Shin"))
low = [p for p in parts if p["name"] in ("Arm", "Forearm") and p["cf"].translation.x > 0]  # the lower right arm's two halves
ARM, FORE, LOW_ARM, LOW_FORE = limb(upper, False, 0.08), limb(fore, False, 0.08), limb(low[0], False, 0.075), limb(low[1], False, 0.075)
THIGH, SHIN = limb(thigh, True, 0.11), limb(shin, True, 0.1)
SHOULDER = upper["cf"] @ V((-upper["size"].x / 2, 0, 0))
HELM = about(Matrix.Translation(HEAD + V((0, 0.02, -0.08))), (0.72, 0.6, 0.68), 2.7, (22.5, [-60, -40, -20, 0, 20, 40, 60, 76]))  # clear of the eyes, which stick out
SKULL = about(Matrix.Translation(HEAD + V((0, 0, 0.02))), (0.6, 0.51, 0.49), 2)  # his bare head
ankle = shin["cf"] @ V((shin["size"].x / 2, 0, 0))


def shoulderpad(half, lean, at=(0.07, -0.05, 0)):  # an egg on the shoulder, leaning out by `lean`
	return about(Matrix.Translation(SHOULDER + V(at)) @ Matrix.Rotation(-lean, 4, "Z"), half, 2.5)


def boots(color, high, wide, sole=UNDER, cap=None):  # in place of his bare feet, up to `high` on the shin
	x, z = ankle.x, ankle.z
	w = wide / 2
	lump("Foot", [V((x + s * w * k, y, z + dz)) for s in (1, -1) for k, y, dz in ((1, 0, 0.16), (1, 0, -0.42), (0.6, 0, -0.56), (1, 0.07, 0.16), (1, 0.07, -0.42), (0.6, 0.07, -0.56))], sole, 0.01, mirror=True)
	lump("Foot", [V((x + s * w * k, y, z + dz)) for s in (1, -1) for k, y, dz in ((0.97, 0.06, 0.14), (0.97, 0.06, -0.41), (0.58, 0.06, -0.55), (0.88, 0.2, -0.38), (0.52, 0.18, -0.5), (0.75, 0.3, -0.1), (0.75, 0.3, 0.13))], color, 0.03, 2, mirror=True)
	if cap:
		lump("Foot", [V((x + s * w * k, y, z + dz)) for s in (1, -1) for k, y, dz in ((1.02, 0.05, -0.24), (1.02, 0.05, -0.44), (0.62, 0.05, -0.59), (0.94, 0.22, -0.4), (0.55, 0.19, -0.54), (0.88, 0.27, -0.24))], cap, 0.02, mirror=True)
	plate(SHIN, "Shin", (-180, 180, high, 0.97), color, 0.03, 0.05, step=(30, 0.3), mirror=True)


def clothes(tunic, trousers, hem=1.33):  # what's under it all
	plate(trunk, "Body", (-180, 180, hem, TOP - 0.09), tunic, lambda a, y: 0.015 + max(0, 1.62 - y) * 0.22, 0.04, step=(18, 0.13), back=True)
	plate(ARM, "Arm", (-180, 180, -0.05, 1.02), tunic, 0.01, 0.045, step=(30, 0.35), mirror=True)
	plate(LOW_ARM, "LowerArm", (-180, 180, -0.05, 0.95), tunic, 0.01, 0.04, step=(30, 0.4), mirror=True)
	for name, top in (("Abdomen", -12), ("Body", -55)):  # the trousers' seat, all round his rear, up under the shirt
		egg = next(p for p in parts if p["name"] == name)
		plate(about(egg["cf"], egg["size"] / 2, 2), "Body", (-180, 180, -90, top), trousers, 0 if THIN() else 0.035, 0.02)
	plate(THIGH, "Leg", (-180, 180, -0.1, 1.05), trousers, 0.01, 0.055, step=(30, 0.4), mirror=True)
	plate(SHIN, "Shin", (-180, 180, 0, 0.7), trousers, 0.01, 0.05, step=(30, 0.35), mirror=True)


def belt(color, buckle, off=0.05, pouches=((48, 0.2), (-48, 0.2)), y=1.62):
	plate(trunk, "Body", (-180, 180, y, y + 0.12), color, off, 0.05, step=(18, 0.2))
	box("Body", trunk, 0, y + 0.06, (0.2, 0.17, 0.05), buckle, off + 0.04, bevel=0.015)
	for a, wide in pouches:
		box("Body", trunk, a, y, (wide, 0.23, 0.13), color, off + 0.04)
		box("Body", trunk, a, y + 0.07, (wide + 0.03, 0.1, 0.15), color, off + 0.04, bevel=0.015)


def neckcloth(color, off):
	for low, high, out in ((2.62, 2.74, 0.01), (2.71, 2.8, 0.0), (2.77, TOP, -0.02)):  # three soft folds, up to his chin
		plate(trunk, "Body", (-180, 180, low, high), color, lambda a, y: off + out - max(0, y - 2.64) * 0.35, 0.17, 0.07, 2, step=(18, 0.1))
	plate(trunk, "Body", [(-34, 2.68), (34, 2.68), (3, 2.32), (-3, 2.32)], color, off, 0.1, step=(12, 0.12))


def cape(color, a0, a1, top, bottom, flare):  # hangs from the shoulders over his back, clear of the heels
	plate(trunk, "Body", (a0, a1, bottom, top), color,
		lambda a, y: 0.2 + (top - y) * flare + 0.045 * math.sin(math.radians(a - a0) * 7) * min(1, (top - y) / 0.6),
		0.045, step=(15, 0), back=True, rows=[0.8, 1.2, 1.6, 2, 2.35])


def tabard(color, trim, bottom, wide=22):  # the hanging cloth in front
	fall = lambda a, y: 0.07 + max(0, 1.65 - y) * 0.1
	plate(trunk, "Body", [(-wide, 1.65), (wide, 1.65), (wide * 0.9, bottom + 0.12), (0, bottom), (-wide * 0.9, bottom + 0.12)], color, fall, 0.04, step=(11, 0.2), back=True)
	if trim:
		plate(trunk, "Body", (-wide * 0.35, wide * 0.35, bottom + 0.14, 1.65), trim, lambda a, y: fall(a, y) + 0.035, 0.025, 0.008, step=(8, 0.2))


def sockets(helm, color, off, size=1):  # a collar where each antenna comes through
	for s in (1, -1):
		p = next(p for p in parts if p["name"] == "Antenna")
		horn = [p["cf"].translation + V([a * b for a, b in zip(q, p["size"])]) for q in ant["MESH"] if q.x * s > 0]
		at = min(horn, key=lambda q: q.y)
		for _ in range(4):  # it leans as it rises: find where it is at the helmet's own height
			top = max(helm(a, e, off).y for a in range(-180, 180, 10) for e in range(30, 91, 5) if (helm(a, e, off).xz - at.xz).length < 0.14)
			near = sorted(horn, key=lambda q: abs(q.y - top))[:12]
			at = sum(near, V((0, 0, 0))) / len(near)
		lump("Head", [V((at.x + math.cos(k) * r * size, y, at.z + math.sin(k) * r * size)) for y, r in ((top - 0.12, 0.15), (top + 0.045 * size, 0.115)) for k in numpy.linspace(0, 2 * math.pi, 7)[:-1]], color, 0.012)


def helmet(size=0.88, half=(0.84, 0.68, 0.81, 0.66), at=(0, 0.12, -0.06)):  # the green one, the same on sets 1 to 3: a tall round dome, tipped back off his eyes, less deep behind
	# size: its thickness too. Under 0.8 his eyelids come through it. half: across, up, ahead, behind; at: from the middle of the head (both for the other bugs: build-bug-armor.py)
	crown = [about(Matrix.Translation(HEAD + V(at)) @ Matrix.Rotation(math.radians(11), 4, "X"), (half[0] * size, half[1] * size, deep * size), 2.1, (22.5, [0, 20, 40, 60, 76])) for deep in half[2:]]
	cap = lambda a, e, off: crown[abs(a) > 90](a, e, off * size)
	cap.grid = crown[0].grid
	brim = lambda a: -1 - 13 * (1 - math.cos(math.pi * min(1, max(0, (abs(a) - 50) / 80)))) / 2  # its edge: level and low, over his eyelids and the tops of his eyes, a little lower behind
	flare = lambda a, e: 0.03 * max(0, 1 - (e - brim(a)) / 16)  # the edge turns out a little
	turn = [i * 22.5 for i in range(-8, 9)]
	plate(cap, "Head", [(a, brim(a)) for a in turn] + [(180, 90), (-180, 90)], OLIVE, flare, 0.12)
	plate(cap, "Head", [(a, brim(a) - 3) for a in turn] + [(a, brim(a) + 4) for a in reversed(turn)], RIM, lambda a, e: flare(a, e) - 0.01, 0.16)
	plate(SKULL, "Head", (90, 101, -86, 2), CANVAS, lambda a, e: 0.02 + 0.12 * max(0, (e + 60) / 62), 0.03, both=True)  # the chin strap, hanging from its edge
	sockets(cap, STRAP, 0.12, size)


# --- 1: basic clothes. A canvas shirt and trousers, a neckcloth, a belt and shoes, the green helmet
SET = 1
clothes(CANVAS, TROUSER)
neckcloth(CLOTH, 0.05)
belt(LEATHER, BRASS, 0.045, ((55, 0.2),))
boots(LEATHER, 0.78, 0.4)
plate(FORE, "Forearm", (-180, 180, 0, 0.35), CANVAS, 0.02, 0.05, step=(30, 0.4), mirror=True)  # sleeves rolled up
helmet()

# --- 2: padded. A quilted vest, leather on his arms and knees, a big round helmet low over his eyes, and leather shoulders
ROLLS = [1.7 + i * 0.125 for i in range(9)]  # quilting, one roll over another, in one piece


def padded(straps=True):  # straps: off when plates go over it
	clothes(CANVAS, TROUSER)
	neckcloth(CLOTH, 0.1)
	plate(trunk, "Body", (-180, 180, ROLLS[0], ROLLS[-1]), TROUSER, lambda a, y: 0.05 + 0.4 * (0.125 - (y - ROLLS[0]) % 0.125), 0.02, rows=[y + d for y in ROLLS[1:-1] for d in (-0.012, 0.001)], step=(30, 0))
	if straps:
		for s in (1, -1):
			plate(trunk, "Body", (s * 32 - 8, s * 32 + 8, 1.7, 2.74), LEATHER, 0.16, 0.035, 0.01, step=(8, 0.12))
			box("Body", trunk, s * 32, 2.2, (0.17, 0.11, 0.035), BRASS, 0.19, bevel=0.01)
	belt(LEATHER, BRASS, 0.09)
	PAD = shoulderpad((0.15, 0.14, 0.16), 0.45, (0.035, -0.03, 0))
	plate(PAD, "Arm", (-180, 180, 8, 90), LEATHER, 0 if straps else 0.16, 0.05, step=(30, 22), mirror=True)  # wider over the arm plates
	plate(FORE, "Forearm", (-180, 180, 0.12, 0.82), LEATHER, 0.02, 0.055, step=(30, 0.4), mirror=True)
	for t in (0.25, 0.6):
		plate(FORE, "Forearm", (-180, 180, t, t + 0.12), STRAP, 0.065, 0.03, 0.008, step=(30, 0.4), mirror=True)
	plate(THIGH, "Leg", [(-60, 0.72), (60, 0.72), (70, 0.95), (45, 1.2), (-45, 1.2), (-70, 0.95)], LEATHER, 0.06, 0.07, 0.03, 2, step=(24, 0.25), mirror=True)
	boots(LEATHER, 0.55, 0.42)
	helmet()


SET = 2
padded()


# --- 3: soldier. All of the padded set, a chestplate over its quilting, front and back, and plates on his arms and shins
SET = 3
padded(straps=False)
for s in (0, 180):  # front and back
	plate(trunk, "Body", (s - 63, s + 63, 2.2, 2.6), STEEL, 0.15, 0.15)
	plate(trunk, "Body", [(s - 62, 2.6), (s + 62, 2.6), (s + 54, 2.69), (s + 30, 2.79), (s - 30, 2.79), (s - 54, 2.69)], STEEL,
		lambda a, y: 0.18 - max(0, y - 2.64) * 0.35, 0.15)  # above the upper band it tapers up to his chin, over the scarf
	plate(trunk, "Body", [(s - 28, 2.3), (s + 28, 2.3), (s + 19, 2.54), (s - 19, 2.54)], PLATE, 0.3, 0.1)
	for y in (1.79, 1.98):
		plate(trunk, "Body", (s - 36, s + 36, y, y + 0.16), PLATE, 0.15, 0.13)
	for y in (2.17, 2.54):  # a band along its bottom, and one along its top, over the scarf's edge
		plate(trunk, "Body", (s - 66, s + 66, y, y + 0.1), STEEL, 0.3, 0.08)
for s in (1, -1):  # strapped together at the sides
	for y in (1.81, 2.0):
		plate(trunk, "Body", (s * 90 - 56, s * 90 + 56, y, y + 0.12), STRAP, 0.2, 0.05)
# the arm guard and the shin plates, from the heavy set
plate(ARM, "Arm", (-85, 85, 0, 0.98), PLATE, 0.1, 0.17, mirror=True)  # from the shoulder joint down, under the elbow's, so the arm can bend
plate(FORE, "Forearm", (-85, 85, -0.1, 0.18), PLATE, 0.15, 0.17, mirror=True)
plate(SHIN, "Shin", [(-110, 0.24), (0, 0.12), (110, 0.24), (95, 0.8), (-95, 0.8)], STEEL, 0.15, 0.17, mirror=True)
plate(SHIN, "Shin", [(-14, 0.2), (14, 0.2), (9, 0.75), (-9, 0.75)], PLATE, 0.3, 0.13, mirror=True)


def cuirass(main, light, wide, bulk=0.0):  # one hard shell, front and back, with a keel. bulk: how much deeper than him its chest is
	barrel = lambda a, y: bulk * abs(math.cos(math.radians(a))) * min(1, max(0, (y - 1.62) / 0.4))
	keel = lambda a, y: 0.09 + barrel(a, y) + 0.07 * max(0, 1 - abs(a) / 40) * min(1, max(0, (y - 1.7) / 0.5))
	plate(trunk, "Body", (-180, 180, 1.66, 2.72), UNDER, 0.04, 0.05, step=(18, 0.16))
	plate(trunk, "Body", [(-72, 2.12), (-20, 2.0), (0, 1.94), (20, 2.0), (72, 2.12), (70, 2.36), (54, 2.68), (28, 2.78), (-28, 2.78), (-54, 2.68), (-70, 2.36)], main, keel, wide, 0.028, step=(14, 0.13))
	plate(trunk, "Body", [(-76, 1.86), (-20, 1.78), (0, 1.74), (20, 1.78), (76, 1.86), (76, 2.18), (0, 2.1), (-76, 2.18)], light, lambda a, y: 0.08 + barrel(a, y), 0.06, 0.02, step=(14, 0.13))
	plate(trunk, "Body", [(-76, 1.66), (76, 1.66), (76, 1.92), (0, 1.84), (-76, 1.92)], main, lambda a, y: 0.07 + barrel(a, y), 0.05, 0.02, step=(14, 0.13))
	plate(trunk, "Body", [(108, 1.7), (252, 1.7), (252, 2.3), (228, 2.7), (202, 2.78), (158, 2.78), (132, 2.7), (108, 2.3)], main, lambda a, y: 0.08 + barrel(a, y) * 0.5, 0.07, 0.025, step=(16, 0.14))
	plate(trunk, "Body", (170, 190, 1.75, 2.66), light, lambda a, y: 0.14 + barrel(a, y) * 0.5, 0.05, 0.02, step=(10, 0.14))


def skirt(rows, colors, open=24):  # plates hanging from the belt, one under another, open in front for the tabard
	for i in reversed(range(rows)):
		y = 1.6 - i * 0.17
		plate(trunk, "Body", [(open + i * 4, y - 0.2), (180, y - 0.2), (360 - open - i * 4, y - 0.2), (360 - open, y), (open, y)], colors[i % 2], lambda a, h: 0.08 - i * 0.012 + (1.6 - h) * 0.17, 0.05, 0.018, step=(16, 0.2), back=True)


def knuckles(color):  # a plate over the back of each upper hand
	hand = next(p for p in fore["kids"] if p["name"] == "Hand")
	turned = hand["cf"] @ fore["cf"].to_3x3().to_4x4()
	plate(about(turned, (0.15, 0.13, 0.14), 2.4), "Hand", (30, 150, -50, 50), color, 0.01, 0.045, 0.018, step=(30, 25), mirror=True)


def plated_legs(main, light, more=0.0):  # more: studs thicker
	plate(THIGH, "Leg", [(-80, -0.12), (100, -0.12), (105, 0.55), (10, 0.7), (-70, 0.55)], main, 0.075 + more, 0.06, 0.022, step=(23, 0.3), mirror=True)
	plate(THIGH, "Leg", [(-60, 0.7), (60, 0.7), (80, 0.95), (45, 1.24), (-45, 1.24), (-80, 0.95)], light, 0.08 + more, 0.08, 0.03, step=(24, 0.25), mirror=True)
	plate(SHIN, "Shin", (-180, 180, 0.2, 0.92), UNDER, 0.05, 0.04, step=(30, 0.4), mirror=True)
	plate(SHIN, "Shin", [(-110, 0.24), (0, 0.12), (110, 0.24), (95, 0.93), (-95, 0.93)], main, 0.09 + more, 0.055, 0.02, step=(22, 0.3), mirror=True)
	plate(SHIN, "Shin", [(-14, 0.2), (14, 0.2), (9, 0.86), (-9, 0.86)], light, 0.135 + more, 0.04, 0.015, step=(14, 0.4), mirror=True)


def plated_arms(main, light, cuff):
	plate(ARM, "Arm", (-180, 180, 0.35, 0.92), main, 0.05, 0.045, step=(30, 0.4), mirror=True)
	plate(FORE, "Forearm", (-85, 85, -0.1, 0.18), light, 0.07, 0.07, 0.028, step=(28, 0.3), mirror=True)  # the elbow
	plate(FORE, "Forearm", (-180, 180, 0.2, 0.95), main, lambda a, t: 0.035 + cuff * t, 0.055, 0.02, step=(30, 0.4), mirror=True)
	plate(FORE, "Forearm", [(-38, 0.25), (38, 0.25), (28, 1.12), (-28, 1.12)], light, lambda a, t: 0.085 + cuff * t, 0.045, 0.02, step=(19, 0.3), mirror=True)
	plate(LOW_FORE, "LowerForearm", (-180, 180, 0.15, 0.9), main, lambda a, t: 0.03 + cuff * 0.6 * t, 0.05, 0.018, step=(30, 0.4), mirror=True)


# --- 4: heavy. A hard shell for a body, layered shoulders, plated all the way down, a helmet with cheeks, a half cape
SET = 4
clothes(UNDER, UNDER, 1.24)
plate(trunk, "Body", (-180, 180, 2.64, TOP), STEEL, lambda a, y: 0.09 - (y - 2.64) * 0.35, 0.055, 0.02, step=(18, 0.13))
cuirass(STEEL, PLATE, 0.075)
belt(STRAP, BRASS, 0.1, ((66, 0.18), (-66, 0.18)), 1.56)
tabard(CLOTH, TROUSER, 0.98)
cape(CLOTH, 170, 262, 2.6, 0.85, 0.11)
skirt(1, (STEEL, PLATE))
knuckles(STEEL)
PAD = shoulderpad((0.34, 0.33, 0.37), 0.3, (0.08, -0.05, 0))
plate(PAD, "Arm", (-180, 180, 14, 90), STEEL, 0.02, 0.065, 0.025, step=(30, 19), mirror=True)
plate(PAD, "Arm", [(-15, 20), (195, 20), (180, -8), (0, -8)], PLATE, -0.02, 0.06, 0.02, step=(21, 14), mirror=True)
plate(PAD, "Arm", [(5, -4), (175, -4), (150, -34), (90, -48), (30, -34)], STEEL, -0.06, 0.06, 0.02, step=(21, 16), mirror=True)
plated_arms(STEEL, PLATE, 0.03)
plated_legs(STEEL, PLATE)
boots(STRAP, 0.8, 0.46, cap=STEEL)
plate(HELM, "Head", [(-180, -36), (-112, -36), (-92, -8), (-80, 24), (-30, 32), (30, 32), (80, 24), (92, -8), (112, -36), (180, -36), (180, 90), (-180, 90)], STEEL, 0, 0.065, 0.022, step=(18, 14))
plate(HELM, "Head", [(-92, 14), (-30, 26), (0, 20), (30, 26), (92, 14), (100, 32), (30, 48), (0, 56), (-30, 48), (-100, 32)], PLATE, 0.055, 0.055, 0.02, step=(14, 12))
plate(HELM, "Head", [(58, -30), (74, -6), (90, 18), (122, 18), (122, -44), (70, -50)], PLATE, 0.03, 0.06, 0.022, step=(14, 14), both=True)  # cheeks
plate(HELM, "Head", [(174, -20), (186, -20), (186, 90), (174, 90)], PLATE, 0.05, 0.07, 0.02, step=(12, 14))
sockets(HELM, PLATE, 0.05)

# --- 5: the full suit. Sealed: a closed helmet he glares out of, a high collar, great squared shoulders, all four arms plated, a long cape
SET = 5
clothes(UNDER, UNDER, 1.24)
cuirass(PLATE, STEEL, 0.1, 0.13)
skirt(2, (PLATE, STEEL))
knuckles(STEEL)
for i in range(4):  # ribs down each side of the breast
	for s in (1, -1):
		plate(trunk, "Body", [(s * (12 + i * 9), 2.2 + i * 0.012), (s * (16 + i * 9), 2.2 + i * 0.012), (s * (15 + i * 7.4), 2.54 - i * 0.02), (s * (11 + i * 7.4), 2.54 - i * 0.02)], UNDER, lambda a, y: 0.195 + 0.13 * math.cos(math.radians(a)) + 0.07 * max(0, 1 - abs(a) / 40), 0.022, 0.005, step=(9, 0.13))
plate(trunk, "Body", (-180, 180, 2.64, TOP), STEEL, lambda a, y: 0.21 - 0.04 * math.cos(math.radians(a)) - (y - 2.64) * 0.4, 0.06, 0.022, step=(15, 0.12), back=True)
belt(STRAP, BRASS, 0.11, ((30, 0.16), (-30, 0.16), (66, 0.18), (-66, 0.18)), 1.56)
tabard(CLOTH, STEEL, 0.86, 18)
cape(CLOTH, 98, 262, 2.66, 0.5, 0.12)
PAD = shoulderpad((0.5, 0.43, 0.52), 0.25, (0.2, -0.06, 0))
plate(PAD, "Arm", (-180, 180, 16, 90), PLATE, 0.02, 0.08, 0.03, step=(30, 18), mirror=True)
plate(PAD, "Arm", (-180, 180, 9, 22), EDGE, 0.07, 0.055, 0.018, step=(20, 18), mirror=True)
for e in (36, 48):  # his rank, in two stripes
	plate(PAD, "Arm", (55, 125, e, e + 6), EDGE, 0.095, 0.016, 0.004, step=(18, 18), mirror=True)
plate(PAD, "Arm", [(-15, 16), (195, 16), (180, -14), (0, -14)], STEEL, -0.01, 0.07, 0.022, step=(21, 14), mirror=True)
plate(PAD, "Arm", [(0, -8), (180, -8), (155, -38), (90, -54), (25, -38)], PLATE, -0.06, 0.07, 0.022, step=(21, 16), mirror=True)
plated_arms(PLATE, STEEL, 0.075)
# what a knight never had: a pack that powers it on his back, over the cape, its lamps, and rounded plates across the belly
lump("Body", [trunk(a, y, o) for a in (155, 180, 205) for y, o in ((1.75, 0.25), (1.75, 0.5), (2.25, 0.22), (2.2, 0.48))], STEEL, 0.03, 2)
for y in (1.83, 1.91, 1.99):
	box("Body", trunk, 180, y, (0.3, 0.035, 0.03), UNDER, 0.485, bevel=0.008)
for a in (163, 197):
	box("Body", trunk, a, 2.12, (0.07, 0.05, 0.03), LIGHT, 0.47, bevel=0.01)
for y in (1.7, 1.85):
	plate(trunk, "Body", (-30, 30, y, y + 0.13), PLATE, lambda a, h: 0.13 + 0.13 * min(1, max(0, (h - 1.62) / 0.4)), 0.07, 0.03, 2, step=(12, 0.2))
for a in (40, 46):
	plate(trunk, "Body", (a, a + 3, 2.16, 2.24), LIGHT, lambda b, h: 0.2 + 0.13 * math.cos(math.radians(b)), 0.02, 0.004, step=(9, 0.2))
plate(LOW_ARM, "LowerArm", (-180, 180, 0.3, 0.98), STEEL, 0.04, 0.05, 0.018, step=(30, 0.4), mirror=True)
plated_legs(PLATE, STEEL, 0.04)
boots(STEEL, 0.8, 0.54, cap=PLATE)
plate(HELM, "Head", [(-180, -40), (-88, -40), (-88, 24), (-30, 26), (0, 20), (30, 26), (88, 24), (88, -40), (180, -40), (180, 90), (-180, 90)], PLATE, 0.01, 0.07, 0.025, step=(18, 14))
plate(HELM, "Head", [(-100, 10), (-34, 13), (0, 4), (34, 13), (100, 10), (108, 34), (34, 50), (0, 60), (-34, 50), (-108, 34)], STEEL, 0.07, 0.065, 0.025, step=(14, 12))  # the visor's brow, low over his eyes
chin = lambda a, e: 0.03 + 0.09 * max(0, 1 - abs(a) / 45)
plate(HELM, "Head", [(-100, -12), (-40, -14), (-9, -10), (0, -2), (9, -10), (40, -14), (100, -12), (100, -46), (45, -58), (0, -62), (-45, -58), (-100, -46)], STEEL, chin, 0.065, 0.025, step=(14, 12))  # the mask
for a in (14, 22, 30):  # its breathing slots
	plate(HELM, "Head", [(a, -44), (a + 3.5, -44), (a + 5, -26), (a + 1.5, -26)], UNDER, lambda b, e: chin(abs(b), e) + 0.055, 0.02, 0.004, step=(9, 12), both=True)
plate(HELM, "Head", (80, 116, -26, 22), STEEL, 0.1, 0.09, 0.03, 2, step=(18, 16), both=True)  # his radio
plate(HELM, "Head", (90, 106, -12, 8), EDGE, 0.17, 0.045, 0.015, step=(16, 16), both=True)
box("Head", HELM, 98, 13, (0.05, 0.04, 0.03), LIGHT, 0.185, bevel=0.008)
plate(HELM, "Head", [(172, -20), (188, -20), (188, 90), (172, 90)], EDGE, 0.07, 0.09, 0.025, step=(16, 14))
sockets(HELM, EDGE, 0.06)

# --- what can't be seen is taken off: a face goes if, from its middle and near each corner, there is no way out past
# whatever else rides on the same part of him (nothing that moves against it counts)
SPREAD = [V((math.cos(i * 2.4) * math.sqrt(1 - u * u), math.sin(i * 2.4) * math.sqrt(1 - u * u), u)) for i in range(40) for u in [0.06 + 0.92 * i / 39]]


def solid(on):  # his own skin there
	corners, tris = [], []
	for egg in EGGS if on == "Body" else [p for p in parts if p["name"] == "Head"] if on == "Head" else []:
		bm = bmesh.new()
		bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.49)
		tris += [[len(corners) + v.index for v in f.verts] for f in bm.faces]
		corners += [egg["cf"] @ V([a * b for a, b in zip(v.co, egg["size"])]) for v in bm.verts]
		bm.free()
	return corners, tris


for n in range(1, 6):
	for name in {p["ob"].name.split(".")[0] for p in pieces if p["set"] == n}:
		group = [p for p in pieces if p["set"] == n and p["ob"].name.split(".")[0] == name]
		corners, tris = solid(group[0]["on"])
		for p in group:
			me = p["ob"].data
			tris += [[len(corners) + i for i in f.vertices] for f in me.polygons]
			corners += [v.co.copy() for v in me.vertices]
		tree = BVHTree.FromPolygons(corners, tris)
		for p in group:
			bm = bmesh.new()
			bm.from_mesh(p["ob"].data)
			bm.normal_update()
			gone = []
			for f in bm.faces:
				turn, mid = f.normal.to_track_quat("Z", "Y"), f.calc_center_median()
				spots = [mid + f.normal * 0.002] + [mid.lerp(v.co, 0.9) + f.normal * 0.002 for v in f.verts]
				if all(tree.ray_cast(spot, turn @ way)[0] is not None for spot in spots for way in SPREAD):
					gone.append(f)
			bmesh.ops.delete(bm, geom=gone, context="FACES")
			bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(5), verts=bm.verts, edges=bm.edges)  # facets as good as flat
			bmesh.ops.triangulate(bm, faces=bm.faces)
			bm.to_mesh(p["ob"].data)
			bm.free()
pieces = [p for p in pieces if p["ob"].data.polygons]

# --- the views
for ob in list(bpy.data.objects):
	if ob not in {p["ob"] for p in pieces}:
		bpy.data.objects.remove(ob)
scene = bpy.context.scene
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
GAP = 2.75
linear = lambda c: (*[(v / 255 / 12.92 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4) for v in c], 1)


def dress(p):  # one of the ant's own parts
	turn = Matrix()
	if p["kind"] == "ball":
		bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=32, ring_count=16)
	elif p["kind"] == "cylinder":
		bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=24)
		turn = Matrix.Rotation(math.pi / 2, 4, "Y")
	elif p["kind"] == "mesh":
		me = bpy.data.meshes.new("Antennae")
		me.from_pydata(ant["MESH"], [], ant["faces"])
		ob = bpy.data.objects.new("Antennae", me)
		scene.collection.objects.link(ob)
		bpy.context.view_layer.objects.active = ob
	else:
		bpy.ops.mesh.primitive_cube_add(size=1)
	ob = bpy.context.view_layer.objects.active
	ob.name = p["name"]
	for f in ob.data.polygons:
		f.use_smooth = p["kind"] != "block"
	ob.matrix_world = TO_BLENDER @ p["cf"] @ Matrix.Diagonal((*p["size"], 1)) @ turn
	ob.color = linear(p["color"])
	return ob


stands = []
for i in range(5):
	stand = bpy.data.objects.new(f"Set {i + 1}", None)
	scene.collection.objects.link(stand)
	stands.append(stand)
for ob in [dress(p) for p in parts if p["name"] != "Foot"]:  # his feet are in the boots
	for i, stand in enumerate(stands):
		if i == 4 and ob.name.startswith("Mouth"):
			continue  # behind the mask
		twin = ob if i == 0 else ob.copy()
		if i:
			scene.collection.objects.link(twin)
		twin.parent = stand
for p in pieces:
	ob = p["ob"]
	scene.collection.objects.link(ob)
	ob.matrix_world, ob.color, ob.parent = TO_BLENDER, linear(p["color"]), stands[p["set"] - 1]
bpy.context.view_layer.update()
graph = bpy.context.evaluated_depsgraph_get()
for n in range(1, 6):
	mine = [p for p in pieces if p["set"] == n]
	tris = 0
	for p in mine:
		me = p["ob"].evaluated_get(graph).to_mesh()
		me.calc_loop_triangles()
		tris += len(me.loop_triangles)
		assert all(math.isfinite(c) and abs(c) < 6 for v in me.vertices for c in v.co), (p["ob"].name, "a corner flew off")
		assert min(v.co.y for v in me.vertices) > -0.02, (p["ob"].name, "is under the ground")
		p["ob"].evaluated_get(graph).to_mesh_clear()
	assert tris < 5000, (n, tris, "more than a PS2 character has")
	print(f"set {n}: {len(mine)} pieces, {tris} triangles")

scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight = "STUDIO", "OBJECT", True, "WORLD", True
sh.show_shadows, sh.shadow_intensity = True, 0.3
scene.display.render_aa = "8"
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.color = (0.72, 0.7, 0.66)
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.7
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.clip_end = "ORTHO", 200
scene.collection.objects.link(cam)
scene.camera = cam
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Ant Armor.blend"))


def shoot(path, x, wide, w, h):
	cam.data.ortho_scale = wide
	cam.matrix_world = Matrix.Translation((x, 50, 2.3)) @ Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
	scene.render.resolution_x, scene.render.resolution_y, scene.render.filepath = w, h, path
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(path)
	pixels = numpy.array(img.pixels[:], dtype=numpy.float32).reshape(h, w, 4)
	bpy.data.images.remove(img)
	return pixels


def turn(yaw):  # each on its own spot, set 1 on the left
	for i, stand in enumerate(stands):
		stand.matrix_world = Matrix.Translation(((2 - i) * GAP, 0, 0)) @ Matrix.Rotation(yaw, 4, "Z")


def save(pixels, name):
	h, w = pixels.shape[:2]
	img = bpy.data.images.new(name, w, h)
	img.pixels = pixels.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
	img.save()


temp = os.path.join(bpy.app.tempdir, "view.png")
rows = []
for yaw in (math.pi / 5, 0, math.pi * 0.82):
	turn(yaw)
	rows.append(shoot(temp, 0, 5 * GAP, 2200, 780))
save(numpy.concatenate(rows[::-1]), "sheet.png")
for name, yaw in (("", math.pi / 6), ("-side", math.pi / 2)):
	turn(yaw)
	for i in range(5):
		for ob in scene.objects:
			ob.hide_render = ob.parent is not None and ob.parent is not stands[i]
		shoot(os.path.join(OUT, f"{i + 1}{name}.png"), (2 - i) * GAP, 4.9, 1000, 1000)
