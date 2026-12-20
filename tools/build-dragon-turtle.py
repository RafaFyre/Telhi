# Sculpts the dragon turtle after the pencil sketch, its skin and shells after photos of snapping turtles, and bakes it for Roblox.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-dragon-turtle.py [-- draft]
#   ->  assets/models/dragon-turtle/DragonTurtleRough.glb, DragonTurtleSmooth.glb (import with Studio's 3D Importer), rough.png, smooth.png
#   draft: only the renders, of the unbaked sculpt, to the temp folder
# A prototype: the game still draws its dragon turtles with TurtleModel.base. Same units as that (the shell's 34 long, feet at 0, facing +x),
# in Blender's axes: x forward, y its left, z up. Each piece is its own mesh with its origin at its joint, so it can be animated.
import functools, math, os, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
import bpy, numpy as np, openvdb
from mathutils import Matrix, Vector

DRAFT = "draft" in sys.argv
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "dragon-turtle")
TRIS = {"Head": 10000, "Jaw": 3000, "Body": 5000, "Tail": 4000, "FrontLeg": 5000, "BackLeg": 5000, "Shell": 12000}
TEXTURE = {"Jaw": 512, "Tail": 512}  # the rest 1024

POOL = ThreadPoolExecutor(6)


def threaded(which):  # splits the points (argument `which`) between threads: numpy lets go of Python's lock
	def wrap(f):
		@functools.wraps(f)
		def run(*a):
			p = a[which]
			out = list(POOL.map(lambda i: f(*a[:which], p[i:i + 40000], *a[which + 1:]), range(0, len(p), 40000)))
			return tuple(map(np.concatenate, zip(*out))) if isinstance(out[0], tuple) else np.concatenate(out)
		return run
	return wrap


# --- noise, all on (n, 3) arrays
def hashed(c, seed):  # whole-number cells -> 0..1
	c = c.astype(np.int64).astype(np.uint32)
	h = c[:, 0] * np.uint32(73856093) ^ c[:, 1] * np.uint32(19349663) ^ c[:, 2] * np.uint32(83492791) ^ np.uint32(seed * 2654435761 % 2**32)
	h = (h ^ h >> np.uint32(13)) * np.uint32(1274126177)
	return ((h ^ h >> np.uint32(16)) & np.uint32(0xFFFFFF)).astype(np.float32) / 0xFFFFFF


@threaded(0)
def noise(p, seed=0):  # smooth, -1..1
	c = np.floor(p)
	f = p - c
	f = f * f * (3 - 2 * f)
	out = 0
	for i in range(8):
		o = np.array([i & 1, i >> 1 & 1, i >> 2])
		out = out + hashed(c + o, seed) * np.prod(np.where(o, f, 1 - f), axis=1)
	return out * 2 - 1


def fbm(p, seed=0, octaves=4):
	return sum(noise(p * 2**i, seed + i) / 2**i for i in range(octaves)) / 1.6


@threaded(0)
def cells(p, seed=0):  # Voronoi: the distances to the nearest two points, and the nearest's random number
	c = np.floor(p)
	one = np.full(len(p), 9.0, np.float32)
	two, who = one.copy(), np.zeros(len(p), np.float32)
	for i in range(27):
		at = c + np.array([i % 3 - 1, i // 3 % 3 - 1, i // 9 - 1])
		d = np.linalg.norm(at + np.stack([hashed(at, seed + k) for k in (1, 2, 3)], 1) - p, axis=1)
		near = d < one
		two = np.where(near, one, np.minimum(two, d))
		who = np.where(near, hashed(at, seed + 4), who)
		one = np.where(near, d, one)
	return one, two, who


def step(a, b, x):
	t = np.clip((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)


def mix(a, b, t):
	a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
	return a + (b - a) * (t[:, None] if np.ndim(t) else t)


# --- shapes: distance functions. A sculpt is a list of (shape, blend, material); material "cut" carves
def cone(a, b, ra, rb, squash=1):  # a round-ended cone; squash: how many times thinner it is across y
	a, b, s = np.array(a, np.float32), np.array(b, np.float32), np.array([1, squash, 1], np.float32)
	ab = (b - a) * s

	def f(p):
		q = (p - a) * s
		h = np.clip(q @ ab / (ab @ ab), 0, 1)
		return (np.linalg.norm(q - h[:, None] * ab, axis=1) - ra - (rb - ra) * h) / squash**0.5
	return f


def egg(at, r):
	at, r = np.array(at, np.float32), np.array(r, np.float32)

	def f(p):
		q = (p - at) / r
		k = np.linalg.norm(q, axis=1)
		return k * (k - 1) / np.maximum(np.linalg.norm(q / r, axis=1), 1e-6)
	return f


def box(at, half, round_, pitch=0):  # pitch: degrees its front turns up
	R = np.array(Matrix.Rotation(math.radians(-pitch), 3, "Y"), np.float32)
	at, half = np.array(at, np.float32), np.array(half, np.float32) - round_

	def f(p):
		q = np.abs((p - at) @ R) - half
		return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(axis=1), 0) - round_
	return f


def both(f):  # on either side
	return lambda p: f(p * [1, 0, 0] + np.abs(p) * [0, 1, 0] + p * [0, 0, 1])


def chain(points, squash=1):  # points: (x, y, z, radius)
	fs = [cone(a[:3], b[:3], a[3], b[3], squash) for a, b in zip(points, points[1:])]
	return lambda p: np.min([f(p) for f in fs], axis=0)


def along(p, points):  # how far along a chain each point is
	best, out, gone = np.full(len(p), 1e9), np.zeros(len(p)), 0
	for a, b in zip(points, points[1:]):
		a, b = np.array(a[:3]), np.array(b[:3])
		size = np.linalg.norm(b - a)
		t = (p - a) @ (b - a) / size
		d = np.linalg.norm(p - a - np.clip(t / size, 0, 1)[:, None] * (b - a), axis=1)
		out, best = np.where(d < best, gone + t, out), np.minimum(d, best)
		gone += size
	return out


@threaded(1)
def field(shapes, p):
	d = np.full(len(p), 1e3, np.float32)
	for f, k, material in shapes:
		e = f(p)
		if material == "cut":
			h = np.maximum(k - np.abs(d + e), 0) / k
			d = np.maximum(d, -e) + h * h * k / 4
		else:
			h = np.maximum(k - np.abs(d - e), 0) / k
			d = np.minimum(d, e) - h * h * k / 4
	return d


def surface(shapes, at, way):  # where a ray from inside leaves the sculpt
	at, way = np.array(at, np.float32), np.array(way, np.float32)
	way /= np.linalg.norm(way)
	t = np.arange(0, 15, 0.03, np.float32)
	d = field(shapes, at + t[:, None] * way)
	out = np.nonzero(d > 0)[0]
	assert d[0] < 0 and len(out), "the ray starts inside and gets out"
	return at + t[out[0]] * way, way


def spike(shapes, at, way, lean, size, width):  # a thorn standing on the surface, its tip leaning over; returns it
	foot, way = surface(shapes, at, way)
	tip = way + np.array(lean)
	return cone(foot - way * width * 0.5, foot + tip / np.linalg.norm(tip) * size, width, 0.03), 0.2, "spike"


def new_mesh(name, verts, faces):
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], faces)
	me.validate()
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.objects.active = ob
	me.shade_smooth()
	return ob


def verts_of(ob, what="co"):
	a = np.empty(len(ob.data.vertices) * 3, np.float32)
	(ob.data.vertices if what == "co" else ob.data.vertex_normals).foreach_get("co" if what == "co" else "vector", a)
	return a.reshape(-1, 3)


def modify(ob, kind, **settings):
	bpy.context.view_layer.objects.active = ob
	m = ob.modifiers.new("m", kind)
	for k, v in settings.items():
		setattr(m, k, v)
	bpy.ops.object.modifier_apply(modifier=m.name)


def carve(name, shapes, low, high, voxel):  # the shapes' surface, a vertex every half voxel
	voxel *= 1.5 if DRAFT else 1
	# Roughly first, every 4th voxel, then exactly wherever the surface could be
	rough = [int((b - a) / voxel / 4) + 1 for a, b in zip(low, high)]
	at = lambda i: (np.array(low) + i * voxel).astype(np.float32)
	d = field(shapes, at(np.indices(rough).reshape(3, -1).T * 4 + 1.5)).reshape(rough)
	for axis in range(3):
		d = np.repeat(d, 4, axis)
	near = np.argwhere(np.abs(d) < voxel * 8)
	d[tuple(near.T)] = field(shapes, at(near))
	edge = min(d[0].min(), d[-1].min(), d[:, 0].min(), d[:, -1].min(), d[:, :, 0].min(), d[:, :, -1].min())
	assert edge > 0, (name, "runs out of its box", edge)
	grid = openvdb.FloatGrid(1000.0)
	grid.copyFromArray(d)
	verts, quads = grid.convertToQuads(0)
	ob = new_mesh(name, (verts * voxel + np.array(low)).tolist(), quads[:, ::-1].tolist())
	modify(ob, "SUBSURF", levels=1)
	if sum(f.normal.dot(f.center - Vector(np.mean(verts_of(ob), 0))) * f.area for f in list(ob.data.polygons)[::50]) < 0:
		ob.data.flip_normals()
	return ob


def finish(ob, push, color):  # moves the vertices out along their normals, and colours them (0-255, sRGB)
	p = verts_of(ob) + verts_of(ob, "normal") * push[:, None]
	p[:, 2] = np.maximum(p[:, 2], 0)  # the soles stay flat on the ground
	ob.data.vertices.foreach_set("co", p.astype(np.float32).ravel())
	c = np.clip(color, 0, 255) / 255
	c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
	ob.data.color_attributes.new("Paint", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.hstack([c, np.ones((len(c), 1))]).astype(np.float32).ravel())
	ob.data.update()
	return ob


# --- skin
DARK, BROWN, TAN, PALE, CREASE = (80, 71, 62), (122, 95, 70), (170, 130, 86), (186, 156, 112), (34, 26, 22)
MATERIAL = {"claw": ((182, 148, 96), (70, 50, 34)), "horn": ((206, 188, 148), (82, 64, 48)), "spike": ((112, 98, 78), (62, 52, 44))}


def skin(ob, shapes, t, fold=1.0, folds=0.8, scale=0.55, plates=None, smooth=None, tint=None, tone=0.0):
	# t: how far along the limb each vertex is; its folds run across that. fold: how deep; folds: how many a stud.
	# plates: 0-1, where it's big armour scales; smooth: 0-1, where it's bare; tint: (colour, 0-1)s over it; tone: lighter
	p, n = verts_of(ob), verts_of(ob, "normal")
	zero = np.zeros(len(p), np.float32)
	plates, smooth = zero if plates is None else plates, zero if smooth is None else smooth
	warp = fbm(p * 0.35, 5)
	big, small = t * folds + warp * 1.0, t * folds * 3.1 + fbm(p * 0.6, 9) * 1.0
	big, small = np.abs(np.sin(big * np.pi)) ** 0.55, np.abs(np.sin(small * np.pi)) ** 0.6
	q = p + 0.12 * np.stack([noise(p * 1.7, s) for s in (21, 22, 23)], 1)
	one, two, who = cells(q / scale, 31)
	dome = step(0.02, 0.4, two - one)
	pone, ptwo, pwho = cells(q / 1.5, 41)
	plate = step(0.02, 0.16, ptwo - pone)
	wone, _, wwho = cells(p / 1.5, 51)  # warts
	wart = np.exp(-(wone / 0.17) ** 2) * (wwho > 0.45) * (1 - plates)
	bare = 1 - smooth
	loose = bare * (1 - plates)
	push = loose * (fold * (0.34 * (big - 0.7) + 0.1 * (small - 0.7)) + 0.045 * dome + 0.17 * wart) + bare * plates * (0.16 * plate + 0.03 * dome)

	under = np.clip(0.42 - 0.5 * n[:, 2] + 0.45 * warp + tone, 0, 1)
	c = mix(mix(DARK, BROWN, step(0, 0.5, under)), np.full((len(p), 3), TAN), step(0.5, 1, under))
	c = c * (0.86 + 0.3 * who[:, None])
	c = mix(c, mix((96, 88, 76), (150, 132, 98), pwho), plates * 0.75)
	c = mix(c, np.full_like(c, PALE), np.clip(wart * 1.2, 0, 1) * 0.75)
	crack = np.maximum(loose * np.maximum((1 - dome) * 0.55, np.maximum(1 - step(0.1, 0.65, big), 0.6 * (1 - step(0.1, 0.6, small))) * min(fold, 1) * 0.85), plates * (1 - plate) * 0.85)
	c = mix(c, np.full_like(c, CREASE), crack)
	c = c * (1 + 0.14 * fbm(p * 2.5, 61))[:, None]
	for color, where in tint or ():
		c = mix(c, np.full_like(c, color) * (1 + 0.1 * fbm(p * 3, 71))[:, None], where)

	body = np.min([f(p) for f, _, m in shapes if m == "skin"], axis=0)
	for material, (light, dark) in MATERIAL.items():
		fs = [f(p) for f, _, m in shapes if m == material]
		if fs:
			w = step(-0.05, 0.12, body - np.min(fs, axis=0))
			far = step(0, 2.2 if material != "horn" else 6, body)  # up to the tip
			grain = 1 + 0.16 * fbm(p * [5, 5, 1.2], 81)
			tone_ = mix(dark, light, far) if material != "claw" else mix(light, dark, far * 0.8)
			c = mix(c, tone_ * grain[:, None], w)
			push = push * (1 - w) + w * (0.018 * np.sin(body * 9 + warp * 3) if material == "horn" else 0)
	return finish(ob, push, c)


# --- the pieces: each returns its sculpt; JOINT is where it turns
JOINT = {"Head": (14, 0, 18), "Jaw": (22.6, 0, 27.4), "Body": (0, 0, 16), "Tail": (-14, 0, 17.5), "FrontLeg": (10.5, 8, 14), "BackLeg": (-10.5, 7.6, 14.5), "Shell": (0, 0, 17)}
NECK = [(10, 0, 17, 4.7), (16.5, 0, 17.6, 4.7), (20, 0, 21.5, 4.1), (21.6, 0, 26, 3.6), (22.2, 0, 29.5, 3.2)]


def mouth(x):  # the gape: its roof's height at x
	return 27.9 + (x - 23) * 0.16


def head():
	rng = np.random.default_rng(4)
	s = [(chain(NECK), 0.1, "skin"), (egg((22.6, 0, 30.4), (4.1, 3.7, 3.5)), 1.5, "skin"),
		(box((26.6, 0, 30.5), (3.1, 2.35, 2.3), 1.1, 5), 1.4, "skin"),  # the snout, square-ended
		(both(egg((22.9, 2.6, 28.9), (2.6, 1.5, 2.4))), 1.0, "skin"),  # cheeks
		(both(cone((22.4, 3.0, 32.8), (27.2, 2.3, 31.9), 0.95, 0.55)), 0.5, "skin"),  # brows
		(box((27.2, 0, mouth(27.2) - 1.7), (4.2, 5, 1.7), 0.2, 9), 0.25, "cut"),  # the gape
		(cone((28.6, 0, 29.7), (29.7, 0, 27.3), 1.15, 0.08), 0.7, "skin"),  # the hooked beak
		(box((26.2, 0, 28.3), (2.7, 1.45, 1.0), 0.6, 9), 0.3, "cut"),  # its roof
		(both(egg((29.2, 1.15, 31.3), (0.6, 0.36, 0.3))), 0.15, "cut"),  # nostrils
		(both(egg((25.4, 2.75, 31.15), (1.1, 0.5, 0.75))), 0.3, "cut"),  # eye sockets
		(both(egg((25.4, 2.1, 31.0), (0.85, 0.75, 0.68))), 0.06, "skin")]  # eyes
	bare = list(s)
	s.append((chain([(27.3, 0, 31.8, 1.45), (28.3, 0, 33.8, 1.1), (28.5, 0, 36, 0.68), (27.9, 0, 38.8, 0.05)]), 0.7, "horn"))
	for row in range(4):  # the crest, from the horn back over the crown
		for i in range(8):
			x, y = 26.2 - i * 0.82 + rng.uniform(-0.2, 0.2), (row - 1.5) * 1.15 + rng.uniform(-0.2, 0.2)
			s.append(spike(bare, (x, y * 0.6, 30.6), (-0.12 * i, y * 0.28, 1), (-0.5, 0, 0), rng.uniform(0.6, 1.0) + 0.45 * (i > 5), 0.34))
	for side in (-1, 1):  # the frill, down behind the jaw
		for i in range(9):
			a = math.radians(62 - i * 14)
			s.append(spike(bare, (21.3 + i * 0.16, side * 1.2, 29.6), (-0.75 * math.cos(a), side * 0.85, math.sin(a)), (-0.5, 0, -0.1), rng.uniform(0.9, 1.4), 0.36))
	ob = carve("Head", s, (4, -6.5, 10.5), (32, 6.5, 40.5), 0.11)
	p = verts_of(ob)
	y = np.abs(p[:, 1])
	q = (p - [25.4, 0, 31.15]) * [1, 0, 1]
	eye = step(0.78, 0.7, np.hypot(q[:, 0], q[:, 2] * 1.2)) * (y > 2.35) * (y < 3.15) * step(0.12, 0.04, np.abs(both(egg((25.4, 2.1, 31.0), (0.85, 0.75, 0.68)))(p)))
	pupil = eye * step(0.17, 0.12, np.abs(q[:, 0]) + 0.12 * q[:, 2] ** 2)
	inside = step(0.1, -0.1, p[:, 2] - mouth(p[:, 0]) - 0.15 * (y < 1.6)) * (p[:, 2] > 25.8) * (p[:, 0] > 22.9) * (y < 2.6) * (p[:, 0] < 28.4)
	inside = np.maximum(inside, step(0.25, 0.1, np.abs(box((26.2, 0, 28.3), (2.7, 1.45, 1.0), 0.6, 9)(p))) * (y < 1.7) * (p[:, 0] < 28.9))
	nostril = step(0.12, 0.02, both(egg((29.2, 1.15, 31.3), (0.6, 0.36, 0.3)))(p))
	lip = step(1.5, 0.9, p[:, 2] - mouth(p[:, 0]) + 0.35 * np.sin(p[:, 0] * 1.4)) * step(24.2, 25.2, p[:, 0]) * (p[:, 2] > 26.8)
	beak = np.maximum(lip, step(28.2, 29, p[:, 0]) * (p[:, 2] < 30.2)) * (1 - inside)
	plates = step(29.2, 30.4, p[:, 2]) * step(19, 20.5, p[:, 0]) * (1 - beak)
	return skin(ob, s, along(p, NECK), 1.15 * 1, 0.62, 0.5, plates, np.clip(eye + inside + beak + nostril, 0, 1),
		[((178, 148, 98), beak * 0.8), ((92, 46, 46), inside), ((16, 12, 12), nostril), ((222, 160, 40), eye), ((10, 8, 8), pupil)])


def jaw():
	rng = np.random.default_rng(7)
	s = [(chain([(21.8, 0, 27, 2.5), (25.5, 0, 25.6, 1.9), (27.6, 0, 25.5, 1.5)]), 0.1, "skin"),
		(both(cone((22.2, 2.2, 27), (27.4, 1.3, 25.6), 1.15, 0.95)), 0.8, "skin"),
		(box((25.6, 0, 28.6), (5.2, 5, 2.1), 0.2, -5), 0.2, "cut"),  # level across the top
		(cone((28, 0, 25.6), (28.9, 0, 27.2), 0.95, 0.12), 0.5, "skin"),  # its own hook
		(box((25.1, 0, 26.6), (2.7, 1.35, 0.8), 0.5, -5), 0.2, "cut"),
		(chain([(22.6, 0, 26.2, 0.8), (25.2, 0, 26.2, 0.72), (26.9, 0, 26.6, 0.35)]), 0.15, "skin")]  # the tongue
	bare = list(s)
	for side in (-1, 1):  # chin
		for i in range(5):
			s.append(spike(bare, (22.8 + i * 1.05, side * 0.8, 25.4), (0, side, -0.75), (-0.5, 0, -0.2), rng.uniform(0.35, 0.65), 0.22))
	ob = carve("Jaw", s, (18, -5, 22), (31, 5, 30), 0.1)
	p = verts_of(ob)
	y = np.abs(p[:, 1])
	tongue = step(0.15, 0.03, s[5][0](p)) * (p[:, 2] > 25.9)
	inside = step(0.22, 0.08, np.abs(s[4][0](p))) * (y < 1.5) * (p[:, 2] > 25)
	inside = np.maximum(inside, (p[:, 0] < 23.5) * step(26.3, 26.6, p[:, 2]) * (y < 2))
	beak = np.maximum(step(1.1, 0.7, 26.75 - p[:, 2] + 0.2 * np.sin(p[:, 0] * 2)) * step(24, 25, p[:, 0]), step(27.8, 28.4, p[:, 0])) * (1 - inside) * (1 - tongue)
	return skin(ob, s, p[:, 0], 0.7, 0.7, 0.42, None, np.clip(tongue + inside + beak, 0, 1),
		[((164, 134, 90), beak * 0.8), ((92, 46, 46), inside), ((190, 104, 96), tongue)], 0.25)


def body():
	s = [(egg((0, 0, 16.8), (16.5, 12.4, 4.6)), 0.1, "skin"), (egg((12, 0, 15.8), (7.6, 7.6, 5)), 2, "skin"), (egg((-12, 0, 17), (6, 7.5, 4.6)), 2, "skin"),
		(both(egg((10.5, 7.6, 14.8), (4.6, 4, 3.6))), 1.5, "skin"), (both(egg((-11, 7.4, 15.2), (5, 4, 3.6))), 1.5, "skin"),
		(box((0, 0, 8.3), (40, 40, 4.2), 0.1), 1.2, "cut")]  # flat underneath
	ob = carve("Body", s, (-19, -14, 10), (21.5, 14, 23), 0.16)
	p, n = verts_of(ob), verts_of(ob, "normal")
	plate = step(-0.75, -0.93, n[:, 2]) * step(9.5, 8, np.abs(p[:, 1]) + np.maximum(np.abs(p[:, 0]) - 7, 0) * 0.6)  # the plastron
	seam = np.minimum(np.abs(p[:, 1]), np.abs((p[:, 0] + 10) % 5 - 2.5))
	chest = np.where(p[:, 0] > 9, p[:, 2] + 0.25 * p[:, 0], p[:, 0])  # folds slung under the neck, as in the sketch
	return skin(ob, s, chest, 1.5, 0.6, 0.6, None, plate, [((176, 142, 88), plate), (CREASE, plate * step(0.16, 0.06, seam))], 0.2)


TAIL = [(-12, 0, 18, 3.6), (-17.5, 0, 16, 3.1), (-22, 0, 12, 2.5), (-27, 0, 7.8, 1.8), (-32.5, 0, 4.4, 1.15), (-38, 0, 2.2, 0.65), (-43, 0, 1.4, 0.1)]


def tail():
	s = [(chain(TAIL), 0.1, "skin")]
	bare = list(s)
	line = [np.array(q) for q in TAIL]
	for i in range(15):  # the saw of spikes on top, smaller toward the tip
		u = 1.0 + i * 0.3
		a, b = line[int(u)], line[min(int(u) + 1, 6)]
		at, way = (a + (b - a) * (u % 1))[:3], (b - a)[:3]
		up = np.cross(np.cross(way, (0, 0, 1)), way)
		foot, up = surface(bare, at, up)
		size = 2.3 * (1 - i / 17)
		w = way / np.linalg.norm(way)
		s.append((cone(foot - up * 0.3, foot + up * size + w * size * 0.7, size * 0.48, 0.04, 1.9), 0.25, "spike"))
	ob = carve("Tail", s, (-44.5, -5, 0), (-7, 5, 23), 0.13)
	p = verts_of(ob)
	t = along(p, TAIL)
	return skin(ob, s, t, 0.9, 0.75, 0.6)


def leg(name, line, foot, aim, low, high, fringe):
	# line: hip to ankle; foot: its middle; aim: degrees its toes turn out; fringe: (height, way out)s of its spikes
	foot = np.array(foot, np.float32)
	s = [(chain(line), 0.1, "skin"), (egg(line[0][:3], (line[0][3] * 1.12, line[0][3] * 0.95, line[0][3] * 1.15)), 1.5, "skin"),
		(cone(line[-1][:3], foot + [0, 0, 0.4], line[-1][3], 2.5), 1.2, "skin"), (egg(foot, (3.5, 3.4, 1.7)), 1.0, "skin")]
	for i in range(4):
		a = math.radians(aim + (i - 1.5) * 27)
		way = np.array([math.cos(a), math.sin(a), 0])
		knuckle, end = foot + way * 2.3 + [0, 0, 0.45], foot + way * 4.0 + [0, 0, -0.05]
		s.append((cone(knuckle, end, 1.05, 0.85), 0.45, "skin"))
		s.append((chain([(*(end + way * 0.3 + [0, 0, 0.12]), 0.62), (*(end + way * 1.5 + [0, 0, -0.05]), 0.42), (*(end + way * 2.5 + [0, 0, -0.95]), 0.05)]), 0.1, "claw"))
	s.append((box((foot[0], foot[1], -2), (40, 40, 2), 0.01), 0.3, "cut"))  # flat on the ground
	bare = list(s)
	for i, (z, way) in enumerate(fringe):
		k = next(k for k in range(len(line) - 1) if line[k + 1][2] <= z)
		a, b = np.array(line[k][:3]), np.array(line[k + 1][:3])
		s.append(spike(bare, a + (b - a) * (z - a[2]) / (b[2] - a[2]), way, (0, 0, -0.6), 1.0 + 0.3 * (i % 2), 0.5))
	ob = carve(name, s, low, high, 0.12)
	p = verts_of(ob)
	t = along(p, line)
	hand = step(4.5, 2.5, p[:, 2])
	return skin(ob, s, t, 1.1, 0.62, 0.62, hand * 0.55, None, None, 0.12)


def front_leg():
	return leg("FrontLeg", [(10.5, 7.9, 13.9, 4.0), (12.2, 10.9, 9.4, 3.5), (12.0, 11.6, 4.4, 2.9)], (12.8, 11.8, 1.55), 12, (4, 2, -0.5), (23, 20, 22),
		[(11 - i, (-0.8, 0.6, 0)) for i in range(7)])


def back_leg():
	return leg("BackLeg", [(-10.5, 7.6, 14.2, 4.5), (-10.2, 10.5, 9.6, 4.0), (-12.3, 11.2, 4.6, 3.0)], (-11.6, 11.4, 1.55), 12, (-19.5, 1, -0.5), (-1, 20, 23),
		[(11 - i * 0.9, (-1, 0.25, 0)) for i in range(8)])


# --- the shells
SCUTES = np.array([(x, 0) for x in (0.8, 0.43, 0.02, -0.39, -0.78)] + [(x, s * y) for s in (-1, 1) for x, y in ((0.58, 0.52), (0.21, 0.62), (-0.2, 0.62), (-0.58, 0.5))])
EDGE, AROUND = 0.9, 26  # where the rim's plates start, and how many there are


def shell(rough):
	turns, rings = 1300, 330
	turn = np.linspace(0, 2 * np.pi, turns, endpoint=False)
	top = np.sin(np.linspace(0.004, 1, rings) * np.pi / 2)
	r = np.concatenate([top, np.linspace(1, 0.05, 70)])
	under = np.arange(len(r)) >= rings
	r, a = (g.ravel() for g in np.meshgrid(r, turn, indexing="ij"))
	under = np.repeat(under, turns)
	c, s = np.cos(a), np.sin(a)
	front, back = np.maximum(c, 0), np.maximum(-c, 0)
	k = a / (2 * np.pi) * AROUND
	tooth = (1 - np.abs(2 * (k % 1) - 1)) ** 1.3  # each rim plate's point
	tooth = tooth * (step(0.45, 0.85, back) * 0.08 + (0.05 * step(0.8, 0.5, front) if rough else 0)) * step(EDGE, 1, r)
	reach = r * (1 + tooth)
	rim = 16.6 + 2.6 * front**2 + 3.6 * np.exp(-(s / 0.42) ** 2) * (c > 0) + 2.8 * back**2  # lifted over the neck and the tail
	z = rim + (30.6 - rim) * np.maximum(1 - r**2.3, 0) ** 0.86 - 1.1 * under
	verts = np.stack([reach * c * 17.6, reach * s * (13.7 - 0.8 * c), z], 1)
	i, j = np.meshgrid(np.arange(len(r) // turns - 1), np.arange(turns), indexing="ij")
	i, j, j2 = (i * turns).ravel(), j.ravel(), ((j + 1) % turns).ravel()
	faces = np.stack([i + j, i + turns + j, i + turns + j2, i + j2], 1).tolist()
	faces += [list(range(turns))[::1], list(range(len(r) - turns, len(r)))[::-1]]
	ob = new_mesh("Shell", verts.tolist(), faces)
	p = verts_of(ob)

	# Plates: each vertex's, and how far up it is (0 at its seam, 1 at its peak)
	X = np.stack([r * c, r * s], 1) + 0.012 * np.stack([noise(p * 0.5, 91), noise(p * 0.5, 92)], 1)
	d = np.linalg.norm(X[:, None] - SCUTES[None], axis=2)
	who = d.argmin(1)
	mine = SCUTES[who]
	seam = np.full(len(p), 9.0)
	for n, other in enumerate(SCUTES):
		gap = np.linalg.norm(other - mine, axis=1)
		far = np.einsum("ij,ij->i", (mine + other) / 2 - X, (other - mine) / np.maximum(gap, 1e-6)[:, None])
		seam = np.where(who == n, seam, np.minimum(seam, far))
	seam = np.maximum(np.minimum(seam, EDGE - r), 0)
	peak = mine + [-0.07, 0]
	spoke = X - peak
	rise = seam / (seam + np.linalg.norm(spoke, axis=1) + 1e-6)
	edge = r > EDGE
	kseam = np.minimum(k % 1, 1 - k % 1) * 0.24
	eseam = np.minimum(kseam, np.maximum(r - EDGE, 0))
	erise = np.clip((r - EDGE) / (1 - EDGE), 0, 1) * np.minimum(kseam / 0.12, 1)
	seam, rise = np.where(edge, eseam, seam), np.where(edge, erise, rise)
	groove = np.exp(-(seam / (0.011 if rough else 0.007)) ** 2)
	rays = np.sin(np.where(edge, (k % 1) * 26, np.arctan2(spoke[:, 1], spoke[:, 0]) * 13) + 2.5 * fbm(p * 0.5, 95))
	grow = np.sin(rise * (34 if rough else 26) + 2 * noise(p * 0.4, 96))
	grit, stain = fbm(p * 1.6, 97, 5), fbm(p * 0.3, 98)
	outer = ~under
	cut = groove * step(1, 0.96, r)  # not through the lip
	if rough:
		height = np.where(who < 5, np.array([2.2, 1.6, 1.4, 1.9, 2.9] + [0] * 8)[who], 4.0)  # the middle row's low: things stand on it
		height = np.where(edge, 0.7, height)
		push = height * rise**1.5 + 0.09 * rays * step(0.02, 0.2, rise) * (1 - 0.6 * rise) + 0.05 * grow + 0.16 * grit - 0.3 * cut
		col = mix((78, 60, 42), (150, 122, 82), np.clip(0.35 + 0.75 * rise + 0.35 * stain + 0.16 * rays, 0, 1))
		col = mix(col, np.full_like(col, (206, 184, 138)), step(0.5, 0.95, rise) * 0.8)
		col = mix(col, np.full_like(col, (92, 92, 60)), step(0.15, 0.6, fbm(p * 0.22, 99)) * 0.45)  # old algae
	else:
		keel = np.exp(-((X[:, 1] / 0.05) ** 2)) + 0.6 * np.exp(-(((np.abs(X[:, 1]) - 0.62) / 0.06) ** 2))
		push = 0.28 * rise**0.5 + 0.22 * keel * step(0.02, 0.2, seam) * ~edge + 0.018 * rays + 0.02 * grow + 0.05 * grit - 0.16 * cut
		col = mix((46, 49, 50), (88, 90, 86), np.clip(0.45 + 0.6 * stain + 0.12 * rays + 0.1 * grow, 0, 1))
		col = mix(col, np.full_like(col, (112, 82, 56)), np.where(edge, 0.55 * step(EDGE, 1, r) + 0.25 * stain, 0).clip(0, 1))
		col = mix(col, np.full_like(col, (52, 64, 36)), step(0.2, 0.6, fbm(p * 0.28, 99)) * 0.4)
	col = mix(col, np.full_like(col, (24, 19, 16)), groove * 0.85) * (1 + 0.28 * grit)[:, None]
	inner = mix((196, 150, 70) if not rough else (150, 118, 72), np.full((len(p), 3), (52, 40, 32)), step(0.95, 0.78, r)) * (1 + 0.2 * grit)[:, None]
	col = np.where(outer[:, None], col, inner)
	push = np.where(outer, push, 0.05 * grit) * np.where(outer, 1, step(1, 0.95, r))
	return finish(ob, push, col)


# --- baking and showing
def paint(name, color, normal=None):  # a material; color: an image, or None for the sculpt's own paint
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	nodes, link = m.node_tree.nodes, m.node_tree.links.new
	bsdf = nodes["Principled BSDF"]
	bsdf.inputs["Roughness"].default_value = 0.72
	if color:
		t = nodes.new("ShaderNodeTexImage")
		t.image = color
		link(t.outputs[0], bsdf.inputs["Base Color"])
		t, n = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeNormalMap")
		t.image = normal
		link(t.outputs[0], n.inputs["Color"])
		link(n.outputs[0], bsdf.inputs["Normal"])
	else:
		a, e = nodes.new("ShaderNodeAttribute"), bsdf.inputs["Emission Color"]
		a.attribute_name = "Paint"
		link(a.outputs["Color"], bsdf.inputs["Base Color"])
		link(a.outputs["Color"], e)
	return m


def bake(sculpt, name):  # a light mesh with the sculpt's detail in its textures
	low = sculpt.copy()
	low.data = sculpt.data.copy()
	bpy.context.scene.collection.objects.link(low)
	modify(low, "TRIANGULATE")
	modify(low, "DECIMATE", ratio=TRIS[name.split(" ")[0]] / len(low.data.polygons))
	low.data.color_attributes.remove(low.data.color_attributes["Paint"])
	low.data.materials.clear()
	low.data.shade_smooth()
	bpy.ops.object.select_all(action="DESELECT")
	low.select_set(True)
	bpy.context.view_layer.objects.active = low
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
	bpy.ops.object.mode_set(mode="OBJECT")

	size = TEXTURE.get(name, 1024)
	target = bpy.data.materials.new("Target")
	target.use_nodes = True
	node = target.node_tree.nodes.new("ShaderNodeTexImage")
	target.node_tree.nodes.active = node
	low.data.materials.append(target)
	for ob in bpy.context.scene.objects:
		ob.hide_render = ob not in (sculpt, low)
	sculpt.select_set(True)
	done = {}
	glow = sculpt.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Emission Strength"]
	for kind, samples in (("EMIT", 4), ("AO", 48), ("NORMAL", 4)):
		img = bpy.data.images.new(f"{name} {kind}", size, size)
		if kind != "EMIT":
			img.colorspace_settings.name = "Non-Color"
		node.image = img
		glow.default_value = 1 if kind == "EMIT" else 0
		bpy.context.scene.cycles.samples = samples
		bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=0.3, max_ray_distance=0.9, margin=8)
		done[kind] = img
	color, shade = (np.array(done[k].pixels[:], np.float32).reshape(-1, 4) for k in ("EMIT", "AO"))
	assert color[:, :3].std() > 0.03, (name, "baked blank")
	color[:, :3] *= 0.4 + 0.6 * shade[:, :1]
	color[:, 3] = 1
	done["EMIT"].pixels.foreach_set(color.ravel())
	for k in ("EMIT", "NORMAL"):
		done[k].pack()
	low.data.materials.clear()
	low.data.materials.append(paint(name, done["EMIT"], done["NORMAL"]))
	bpy.data.objects.remove(sculpt)
	low.name = name
	return low


def joint(ob, at):  # puts its origin there
	ob.data.transform(Matrix.Translation(-Vector(at)))
	ob.location = at


def mirror(ob, name):
	m = ob.copy()
	m.data = ob.data.copy()
	m.data.transform(Matrix.Diagonal((1, -1, 1, 1)))
	m.data.flip_normals()
	m.location.y *= -1
	m.name = name
	bpy.context.scene.collection.objects.link(m)
	return m


def stage():
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	prefs = bpy.context.preferences.addons["cycles"].preferences
	prefs.compute_device_type = "OPTIX"
	prefs.get_devices()
	if any(d.type == "OPTIX" for d in prefs.devices):
		for d in prefs.devices:
			d.use = d.type == "OPTIX"
		scene.cycles.device = "GPU"
	scene.view_settings.view_transform = "Standard"


def show(shown, file):  # six views: the sketch's, front, back, above, head, flank
	scene = bpy.context.scene
	for ob in scene.objects:
		ob.hide_render = ob not in shown
	bpy.ops.mesh.primitive_plane_add(size=600)
	floor = bpy.context.object
	m = bpy.data.materials.new("Floor")
	m.use_nodes = True
	m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.4, 0.36, 1)
	floor.data.materials.append(m)
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	sun.data.energy, sun.data.angle = 3.2, 0.1
	sun.rotation_euler = (math.radians(42), 0, math.radians(28))
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.lens, cam.data.clip_end = 60, 1000
	for ob in (sun, cam):
		scene.collection.objects.link(ob)
	scene.world = bpy.data.worlds.new("World")
	scene.world.use_nodes = True
	scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.7, 0.8, 1)
	scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.75
	scene.camera = cam
	scene.cycles.samples, scene.cycles.use_denoising = 64, True
	W, H = 1200, 800
	scene.render.resolution_x, scene.render.resolution_y = W, H
	shots = []
	for at, look in (((30, -138, 26), (-6, 0, 18)), ((108, -42, 27), (4, 0, 19)), ((-115, 66, 40), (-8, 0, 16)), ((60, -80, 100), (-5, 0, 15)), ((58, -38, 33), (24.5, 0, 30.5)), ((0, -60, 10), (0, 0, 15))):
		at, look = Vector(at), Vector(look)
		cam.matrix_world = Matrix.Translation(at) @ (at - look).to_track_quat("Z", "Y").to_matrix().to_4x4()
		scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		shots.append(np.array(img.pixels[:], np.float32).reshape(H, W, 4))
		bpy.data.images.remove(img)
	sheet = np.vstack([np.hstack(shots[i:i + 2]) for i in range(0, len(shots), 2)][::-1])
	img = bpy.data.images.new("Sheet", sheet.shape[1], sheet.shape[0])
	img.pixels.foreach_set(sheet.ravel())
	img.filepath_raw, img.file_format = file, "PNG"
	img.save()
	for ob in (floor, sun, cam):
		bpy.data.objects.remove(ob)


bpy.ops.wm.read_factory_settings(use_empty=True)
stage()
sculpted = paint("Sculpt", None)
made = {}
for name, build in (("Head", head), ("Jaw", jaw), ("Body", body), ("Tail", tail), ("FrontLeg", front_leg), ("BackLeg", back_leg), ("Shell Rough", lambda: shell(True)), ("Shell Smooth", lambda: shell(False))):
	began = time.time()
	ob = build()
	ob.data.materials.append(sculpted)
	sculpted.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0
	print("sculpted", name, len(ob.data.polygons), f"faces, {time.time() - began:.0f} s", flush=True)
	if not DRAFT:
		ob = bake(ob, name)
	joint(ob, JOINT[name.split(" ")[0]])
	made[name] = ob
sculpted.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0
for end in ("Front", "Back"):
	left = made.pop(end + "Leg")
	left.name = "Left" + left.name
	made["Left" + end], made["Right" + end] = left, mirror(left, "Right" + end + "Leg")

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(tempfile.gettempdir(), "dragon-turtle.blend"))  # so a failure below doesn't cost the sculpt
out = tempfile.gettempdir() if DRAFT else OUT
os.makedirs(out, exist_ok=True)
for kind in ("Rough", "Smooth"):
	shown = [ob for name, ob in made.items() if not name.startswith("Shell") or name.endswith(kind)]
	if not DRAFT:
		total = 0
		bpy.ops.object.select_all(action="DESELECT")
		for ob in shown:
			tris = len(ob.data.polygons)
			total += tris
			assert tris < 20000, (ob.name, tris, "Roblox takes 20,000 triangles a mesh")
			ob.hide_render = False
			ob.select_set(True)
		feet = min((ob.matrix_world @ v.co).z for ob in shown for v in ob.data.vertices)
		assert abs(feet) < 0.15, (feet, "stands on the ground")
		made["Shell " + kind].name = "Shell"
		bpy.ops.export_scene.gltf(filepath=os.path.join(out, f"DragonTurtle{kind}.glb"), use_selection=True)
		made["Shell " + kind].name = "Shell " + kind
		print(kind, len(shown), "meshes", total, "triangles", flush=True)
	show(shown, os.path.join(out, kind.lower() + ".png"))
	print("rendered", os.path.join(out, kind.lower() + ".png"), flush=True)
