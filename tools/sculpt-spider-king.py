# The Spider King, prototype, after the pale robed one in Rafa's picture (2026-12-27): four eyes, four spider legs from his back (eight limbs with his own), muscular, his skin taut. His first form: the game's is build-spider-king.py
# His flesh is a distance field: muscles run together with a tight blend, so each stays cut from the next, meshed by OpenVDB. Cloth is draped on it by casting rays.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/sculpt-spider-king.py [-- quick]
#   writes hero.png, sheet.png, face.png and Spider King.blend in assets/models/spider-king-sculpt/. quick: coarse, and only the pictures
# Blender's space: up is +Z, he faces -Y, his right is -X. He is 4 units tall.
import math, os, random, sys
import bmesh, bpy, numpy as np, openvdb
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sculptparts import add, egg, join, lathe, material, pieces, shoot, spline, studio, tube

QUICK = "quick" in sys.argv
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "spider-king-sculpt")
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(8)

SKIN = material("Skin", (214, 196, 180), 0.5, vary=0.05, scale=4, skin=0.08)
FLESH = material("Leg flesh", (158, 26, 22), 0.42, bump=0.25, vary=0.25, scale=5, stretch=(3, 3, 1))
BLADE = material("Blade", (168, 168, 170), 0.42, 0.35, 0.2, 7, 0.18)
PURPLE = material("Robe", (82, 42, 104), 0.85, bump=0.2, scale=30, vary=0.12)
LINING = material("Lining", (136, 162, 196), 0.85, bump=0.15, scale=30, vary=0.08)
TEAL = material("Trousers", (36, 128, 126), 0.85, bump=0.2, scale=30, vary=0.1)
NAVY = material("Sash", (30, 38, 76), 0.85, bump=0.2, scale=30, vary=0.1)
GOLD = material("Gold thread", (232, 176, 48), 0.5, 0.2, vary=0.08)
ROPE = material("Rope", (190, 154, 92), 0.8, bump=0.3, scale=40, vary=0.15)
STONE = material("Stone", (124, 118, 112), 0.85, bump=0.4, scale=9, vary=0.2)
CLAW = material("Claw", (58, 46, 44), 0.4, vary=0.2)
BONE = material("Eye rim", (238, 220, 186), 0.5, vary=0.05)
EYE = material("Eye", (255, 176, 28), 0.25, vary=0.25, scale=14)
b = next(x for x in EYE.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
b.inputs["Emission Color"].default_value, b.inputs["Emission Strength"].default_value = (1, 0.42, 0.03, 1), 0.7
for mat, marks in ((SKIN, (("mask", (0.23, 0.19, 0.18, 1)), ("cavity", (0.2, 0.085, 0.07, 1)))), (FLESH, (("cavity", (0.05, 0.002, 0.003, 1)), ("tendon", (0.72, 0.6, 0.52, 1))))):  # colors its points ask for
	n, l = mat.node_tree.nodes, mat.node_tree.links
	b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
	for name, color in marks:
		mark, mix = n.new("ShaderNodeAttribute"), n.new("ShaderNodeMix")
		mark.attribute_name, mix.data_type = name, "RGBA"
		l.new(mark.outputs["Fac"], mix.inputs[0])
		l.new(b.inputs["Base Color"].links[0].from_socket, mix.inputs[6])
		mix.inputs[7].default_value = color
		l.new(mix.outputs[2], b.inputs["Base Color"])


# --- flesh: a distance field over his left half, mirrored when meshed
class Flesh:
	def __init__(self, low, high, h):  # low's x must be 0
		self.low, self.h = np.array(low, float), h
		self.axes = [np.arange(a, b, h, dtype=np.float32) for a, b in zip(low, high)]
		self.f = np.full([len(a) for a in self.axes], 1.0, np.float32)

	def put(self, low, high, dist, k, cut=False):  # dist(points) joined on, blended over k; or cut away
		where = tuple(slice(*np.searchsorted(a, (lo - k - 0.05, hi + k + 0.05))) for a, lo, hi in zip(self.axes, low, high))
		old = self.f[where]
		if not old.size:
			return
		d = dist(np.stack(np.meshgrid(*(a[s] for a, s in zip(self.axes, where)), indexing="ij"), -1)).astype(np.float32)
		blend = np.maximum(k - np.abs(old - d if not cut else old + d), 0) ** 2 / (4 * k)
		self.f[where] = np.maximum(old, -d) + blend if cut else np.minimum(old, d) - blend

	def ell(self, at, r, k=0.03, way=None, cut=False):  # way: where its own Z points
		at, r = np.array(at, np.float32), np.array(r, np.float32)
		turn = np.array(V(way).to_track_quat("Z", "Y").to_matrix() if way else Matrix.Identity(3), np.float32)
		def dist(p):
			q = (p - at) @ turn
			a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / r ** 2, axis=-1)
			return a * (a - 1) / np.maximum(b, 1e-6)
		self.put(at - r.max(), at + r.max(), dist, k, cut)

	def muscle(self, a, b, ra, rb, swell=0.0, k=0.022, flat=1.0, out=(0, -1, 0), cut=False):  # a spindle from a to b, swell thicker at its middle, flat times as thick along out as across it
		a, b, o = (np.array(x, np.float32) for x in (a, b, out))
		way = b - a
		o = o - way * (o @ way) / (way @ way)
		o /= max(np.linalg.norm(o), 1e-6)
		most = max(ra, rb) + swell
		def dist(p):
			q = p - a
			t = np.clip(q @ way / (way @ way), 0, 1)
			q = q - t[..., None] * way
			deep = q @ o
			q = q - deep[..., None] * o
			return (np.sqrt((q ** 2).sum(-1) + (deep / flat) ** 2) - (ra + (rb - ra) * t + swell * np.sin(math.pi * t))) * min(flat, 1)
		self.put(np.minimum(a, b) - most, np.maximum(a, b) + most, dist, k, cut)

	def chain(self, pts, radii, k=0.015, n=None, **how):  # a cord along a smooth curve
		n = n or len(pts) * 4
		p, r = spline(pts, n), spline([(x,) for x in radii], n)[:, 0]
		for i in range(n - 1):
			self.muscle(p[i], p[i + 1], r[i], r[i + 1], k=k, **how)

	def look(self, p, field=None):  # the field at points p
		f = self.f if field is None else field
		u = (np.abs(np.asarray(p, float) * (1, 0, 0)) + np.asarray(p, float) * (0, 1, 1) - self.low) / self.h
		i = np.clip(u.astype(int), 0, np.array(f.shape) - 2)
		t = np.clip(u - i, 0, 1)
		return sum(f[i[:, 0] + x, i[:, 1] + y, i[:, 2] + z] * np.abs(1 - x - t[:, 0]) * np.abs(1 - y - t[:, 1]) * np.abs(1 - z - t[:, 2]) for x in (0, 1) for y in (0, 1) for z in (0, 1))

	def way_out(self, p):
		e = 1.5 * self.h
		g = np.stack([self.look(p + np.eye(3)[i] * e) - self.look(p - np.eye(3)[i] * e) for i in range(3)], -1)
		return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)

	def onto(self, pts):  # points brought to the surface
		p = np.array(pts, float)
		for _ in range(12):
			p = p - self.way_out(p) * np.clip(self.look(p), -0.03, 0.03)[:, None]
		return p

	def vein(self, pts, r=0.0095):
		self.chain(self.onto(spline(pts, len(pts) * 5)), [r * 0.8] + [r] * (len(pts) * 5 - 2) + [r * 0.4], 0.012, len(pts) * 6)

	def mesh(self, name, mat, smooth=2, deep=0.05):
		whole = np.concatenate([self.f[:0:-1], self.f])
		grid = openvdb.FloatGrid(1.0)
		grid.copyFromArray(whole)
		p, q = grid.convertToQuads(0.0)
		p = p * self.h + self.low - (self.h * (self.f.shape[0] - 1), 0, 0)
		ob = add(name, (p.tolist(), q.tolist()), mat, [("SMOOTH", {"factor": 0.5, "iterations": smooth})])
		wide, r = self.f, max(int(deep / self.h), 1)  # its mean around each point: under 0 in a hollow
		wide = np.clip(wide, -deep * 2, deep * 2)
		for ax in range(3):
			pad = np.pad(wide, [(r + 1, r) if i == ax else (0, 0) for i in range(3)], "reflect" if ax == 0 else "edge")
			c = np.cumsum(pad, ax, dtype=np.float64)
			n = c.shape[ax]
			wide = ((np.take(c, range(2 * r + 1, n), ax) - np.take(c, range(0, n - 2 * r - 1), ax)) / (2 * r + 1)).astype(np.float32)
		at = np.array([v.co for v in ob.data.vertices])
		ob.data.attributes.new("cavity", "FLOAT", "POINT").data.foreach_set("value", np.clip(-self.look(at, wide) / deep * 7 - 0.12, 0, 0.8).astype(np.float32))
		print(name, len(ob.data.polygons), "faces", flush=True)
		return ob, at


H = 0.014 if QUICK else 0.008
f = Flesh((0, -0.85, -0.02), (1.62, 0.62, 4.1), H)

# torso: a broad cage over a narrow waist
f.ell((0, 0.03, 2.74), (0.47, 0.3, 0.47))
f.ell((0, 0.04, 2.2), (0.3, 0.2, 0.42), 0.1)
f.ell((0, 0.04, 1.98), (0.33, 0.24, 0.22), 0.08)
f.muscle((0.3, 0.12, 3.06), (0.62, 0.05, 3.03), 0.15, 0.12, k=0.08)  # what his shoulder hangs on
f.muscle((0.49, 0.12, 2.86), (0.24, 0.13, 2.18), 0.17, 0.07, 0.03, 0.03)  # lat
f.muscle((0.04, 0.13, 3.42), (0.6, 0.07, 3.14), 0.1, 0.07, 0.035, 0.03)  # trapezius
f.muscle((0.1, 0.24, 3.16), (0.05, 0.27, 2.62), 0.12, 0.04, 0.02, 0.03)
f.ell((0.3, 0.25, 2.9), (0.19, 0.1, 0.18), 0.025, (0.4, 0, 1))  # shoulder blade
f.muscle((0.075, 0.27, 2.75), (0.075, 0.2, 2.02), 0.06, 0.07, 0.015)  # along his spine


def chest(p):  # a flat slab, squared off below: rounder ones look like breasts
	x, y, z = p[..., 0], p[..., 1], p[..., 2]
	edge = np.abs((x - 0.285) / 0.275) ** 3.5 + np.abs((z - 2.865 - 0.16 * x) / 0.175) ** 3.5
	rise = 0.075 * np.sqrt(np.clip(1 - edge, 0, 1)) * (1 - 1.2 * (z - 2.8))
	return np.maximum((-0.245 + 0.62 * x ** 2 - rise - y) * 0.75, np.maximum((edge ** (1 / 3.5) - 1) * 0.17, y))


f.put((0, -0.36, 2.66), (0.58, 0.02, 3.14), chest, 0.018)
f.muscle((0.05, -0.165, 3.07), (0.6, -0.03, 3.16), 0.026, 0.03, k=0.06)  # collarbone
f.muscle((0, -0.11, 2.6), (0, -0.09, 2.0), 0.17, 0.15, k=0.04, flat=0.8)
for z, w, y in ((2.575, 0.108, -0.225), (2.42, 0.1, -0.215), (2.265, 0.094, -0.2), (2.09, 0.088, -0.185)):  # belly
	f.ell((0.09, y, z), (w, 0.058, 0.09), 0.02)
f.muscle((0.08, -0.215, 2.62), (0.34, -0.15, 2.36), 0.03, 0.025, k=0.03)  # the edge of his ribs
f.muscle((0.335, -0.09, 2.42), (0.255, -0.1, 2.04), 0.075, 0.065, 0.025, 0.022)
for i in range(5):  # serratus: fingers over his ribs
	z = 2.68 - 0.085 * i
	f.muscle((0.475 - 0.035 * i, 0.0, z + 0.05), (0.36 - 0.022 * i, -0.175 + 0.008 * i, z - 0.035), 0.036, 0.018, 0.012, 0.012)

# neck: cords stood out
f.muscle((0, 0.12, 3.05), (0, 0.07, 3.5), 0.155, 0.12, k=0.06)
f.muscle((0.03, -0.17, 3.09), (0.125, 0.07, 3.47), 0.026, 0.036, 0.012, 0.014)
f.muscle((0.12, -0.1, 3.13), (0.135, 0.09, 3.43), 0.02, 0.03, 0.008, 0.014)
f.muscle((0.0, -0.075, 3.17), (0.0, -0.03, 3.38), 0.035, 0.03, 0.012, 0.02)

# arm
SH, EL, WR = V((0.7, 0.05, 3.02)), V((1.0, 0.09, 2.36)), V((1.17, -0.12, 1.83))
arm = lambda t, side, front: SH.lerp(EL, t) + V((0.9, 0, 0.4)) * side + V((0.05, -1, 0)) * front
f.muscle(SH, EL, 0.09, 0.07, k=0.04)
f.muscle(arm(-0.1, -0.03, 0.1), arm(0.52, 0.03, 0.05), 0.085, 0.035, 0.05, 0.016)  # shoulder: three heads
f.muscle(arm(-0.16, 0.05, 0.0), arm(0.56, 0.055, 0.01), 0.085, 0.03, 0.062, 0.016)
f.muscle(arm(-0.08, 0.0, -0.11), arm(0.5, 0.045, -0.06), 0.08, 0.035, 0.045, 0.016)
f.muscle(arm(0.22, -0.045, 0.085), arm(0.97, -0.01, 0.06), 0.05, 0.035, 0.068, 0.016)  # biceps, two heads
f.muscle(arm(0.25, 0.02, 0.09), arm(0.95, 0.01, 0.055), 0.04, 0.03, 0.052, 0.012)
f.muscle(arm(0.45, 0.075, 0.015), arm(1.0, 0.06, 0.02), 0.035, 0.035, 0.028, 0.014)  # brachialis
f.muscle(arm(0.15, 0.03, -0.1), arm(0.9, 0.035, -0.06), 0.055, 0.03, 0.058, 0.016)  # triceps
f.muscle(arm(0.15, -0.06, -0.08), arm(0.92, -0.035, -0.05), 0.055, 0.03, 0.055, 0.016)
f.ell(EL + V((0.01, 0.055, 0)), (0.055, 0.05, 0.06), 0.03)
D = (WR - EL).normalized()  # down his forearm
OUTER = (V((1, 0.25, 0)) - D * V((1, 0.25, 0)).dot(D)).normalized()  # the back of his hand
FORE = D.cross(OUTER) if D.cross(OUTER).y < 0 else -D.cross(OUTER)  # his thumb's side
low = lambda t, side, front: EL.lerp(WR, t) + OUTER * side + FORE * front
f.muscle(EL, WR, 0.085, 0.062, k=0.03)
for a, b, ra, rb, swell in ((low(-0.28, 0.045, 0.03), low(0.8, 0.02, 0.055), 0.04, 0.02, 0.055), (low(-0.05, 0.07, 0.0), low(0.85, 0.045, 0.02), 0.045, 0.02, 0.045), (low(0.0, 0.05, -0.06), low(0.88, 0.04, -0.03), 0.045, 0.018, 0.04), (low(0.0, -0.04, 0.055), low(0.85, -0.035, 0.035), 0.05, 0.018, 0.048), (low(0.0, -0.05, -0.04), low(0.88, -0.035, -0.025), 0.05, 0.018, 0.05)):
	f.muscle(a, b, ra, rb, swell, 0.013)

# hand: long clawed fingers, half curled
hand = lambda d, side, front: WR + D * d + OUTER * side + FORE * front
f.muscle(hand(-0.05, 0, 0), hand(0.05, 0, 0), 0.066, 0.07, k=0.03)
claws = []
for i, (s, splay, long) in enumerate(((0.098, 0.2, 0.98), (0.034, 0.06, 1.08), (-0.032, -0.07, 1.0), (-0.092, -0.22, 0.82))):
	at = hand(0.225 - 0.012 * abs(i - 1), 0.012, s)
	f.muscle(hand(0.03, -0.008, s * 0.45), at, 0.05, 0.042, k=0.028)
	f.muscle(hand(0.0, 0.045, s * 0.4), at + OUTER * 0.034, 0.01, 0.01, k=0.012)  # its tendon
	f.ell(at + OUTER * 0.012, (0.044,) * 3, 0.012)
	pts, bend = [at], 0.12
	for L, turn in ((0.15, 0), (0.115, 0.62), (0.085, 0.5)):
		bend += turn
		pts.append(pts[-1] + ((D + FORE * splay) * math.cos(bend) - OUTER * math.sin(bend)).normalized() * L * long)
	for (a, b), r in zip(zip(pts, pts[1:]), (0.036, 0.032, 0.027)):
		f.muscle(a, b, r, r * 0.88, k=0.008)
	for p, r in zip(pts[1:3], (0.037, 0.032)):
		f.ell(p, (r,) * 3, 0.008)
	claws.append((pts[-1], (pts[-1] - pts[-2]).normalized(), -OUTER, 0.024))
pts = [hand(0.05, -0.01, 0.06), hand(0.13, -0.045, 0.145), hand(0.225, -0.085, 0.175), hand(0.3, -0.125, 0.16)]
f.muscle(hand(0.02, -0.03, 0.03), pts[1], 0.05, 0.042, 0.012, 0.025)
for (a, b), r in zip(zip(pts[1:], pts[2:]), (0.038, 0.032)):
	f.muscle(a, b, r, r * 0.88, k=0.01)
f.ell(pts[2], (0.038,) * 3, 0.008)
claws.append((pts[-1], (pts[-1] - pts[-2]).normalized(), -OUTER, 0.026))

# shin and foot; his trousers hide the rest
f.muscle((0.3, 0.02, 1.15), (0.41, 0.05, 0.17), 0.1, 0.055, k=0.03)
f.muscle((0.33, 0.1, 0.95), (0.41, 0.12, 0.2), 0.07, 0.024, 0.03, 0.02)
f.muscle((0.33, -0.05, 0.95), (0.405, -0.005, 0.2), 0.03, 0.024, k=0.02)
f.ell((0.41, 0.13, 0.075), (0.075, 0.085, 0.08), 0.04)
f.muscle((0.41, 0.04, 0.15), (0.455, -0.24, 0.055), 0.078, 0.095, k=0.05, flat=0.62, out=(0, 0, 1))
for i, (x, y, r) in enumerate(((0.385, -0.42, 0.041), (0.45, -0.43, 0.032), (0.505, -0.405, 0.03), (0.552, -0.37, 0.028), (0.592, -0.325, 0.026))):
	a = V((0.405 + 0.032 * i, -0.21 + 0.018 * i, 0.075))
	mid = a.lerp(V((x, y, r)), 0.5) + V((0, 0, 0.022))
	f.muscle((0.4 + 0.012 * i, 0.0, 0.15), a + V((0, 0, 0.03)), 0.01, 0.012, k=0.012)
	f.muscle(a, mid, r * 1.05, r * 1.05, k=0.012)
	f.muscle(mid, (x, y, r), r * 1.05, r, k=0.01)
	claws.append((V((x, y, r + 0.004)), V((0.12, -1, -0.12)).normalized(), V((0, 0, -1)), r * 0.72))

# head: a tall bare skull, planed down to a pointed chin. No nose, no mouth
f.ell((0, -0.03, 3.76), (0.205, 0.245, 0.27), 0.04)
f.muscle((0, -0.08, 3.62), (0, -0.215, 3.31), 0.18, 0.05, k=0.05)
f.ell((0.105, -0.145, 3.555), (0.085, 0.105, 0.085), 0.03)  # cheekbone
f.muscle((0.14, -0.06, 3.5), (0.03, -0.22, 3.31), 0.045, 0.034, k=0.03)  # jaw
f.muscle((0, -0.255, 3.62), (0, -0.25, 3.34), 0.022, 0.012, k=0.03)  # a keel down his face
f.muscle((0.03, -0.25, 3.79), (0.17, -0.15, 3.8), 0.034, 0.03, k=0.04)  # brow


def front(x, z, off=0.0):  # the first of him that a ray from the front meets
	y = np.arange(f.axes[1][0], 0.3, 0.004)
	return V((x, y[np.argmax(f.look(np.stack([np.full_like(y, x), y, np.full_like(y, z)], -1)) < 0)] - off, z))


EYES = []  # his left two: middle, way out, up, half height, half width
for x, z, tall, wide, lean in ((0.058, 3.665, 0.088, 0.04, 0.1), (0.147, 3.69, 0.066, 0.03, 0.34)):
	at = front(x, z)
	out = V(f.way_out(np.array([at]))[0])
	up = V((lean, 0, 1))
	EYES.append((at, out, (up - out * up.dot(out)).normalized(), tall, wide))
for at, out, up, tall, wide in EYES:
	f.muscle(at - up * tall * 0.75 + out * 0.012, at + up * tall * 0.75 + out * 0.012, 0.006, 0.006, wide, 0.02, cut=True)

for pts in (  # veins over tight skin
		(arm(0.1, 0.02, 0.17), arm(0.4, 0.0, 0.17), arm(0.6, -0.04, 0.17), arm(0.8, 0.0, 0.14), low(0.05, 0.0, 0.13), low(0.3, 0.04, 0.12)),
		(arm(0.6, -0.04, 0.17), arm(0.75, -0.07, 0.14), arm(0.98, -0.05, 0.12), low(0.2, -0.04, 0.12), low(0.5, 0.02, 0.12), low(0.85, 0.05, 0.05)),
		(low(0.1, 0.12, 0.06), low(0.35, 0.12, 0.02), low(0.55, 0.1, 0.03), low(0.95, 0.08, 0.0), hand(0.1, 0.06, 0.02), hand(0.18, 0.06, 0.05)),
		(low(0.5, 0.1, 0.03), low(0.75, 0.08, -0.03), hand(0.02, 0.07, -0.03), hand(0.15, 0.06, -0.05)),
		((0.16, -0.32, 3.02), (0.27, -0.34, 2.92), (0.33, -0.36, 2.82), (0.43, -0.34, 2.78)), ((0.27, -0.34, 2.92), (0.4, -0.3, 2.96), (0.52, -0.25, 3.0)),
		((0.24, -0.25, 2.28), (0.2, -0.25, 2.18), (0.22, -0.24, 2.08)), ((0.14, -0.15, 3.95), (0.17, -0.17, 3.88), (0.15, -0.21, 3.83)),
		((0.45, 0.1, 0.32), (0.45, 0.02, 0.2), (0.46, -0.08, 0.16), (0.48, -0.18, 0.12))):
	f.vein(pts)
fibers = [((0.06, -0.35, z), (0.3, -0.36, z * 0.72 + 0.8), (0.52, -0.25, z * 0.3 + 2.06)) for z in np.linspace(2.72, 3.02, 8)]  # his skin is so taut the fibers show
fibers += [(arm(-0.1, 0.12 * math.cos(a), 0.13 * math.sin(a)), arm(0.14, 0.17 * math.cos(a), 0.17 * math.sin(a)), arm(0.42, 0.12 * math.cos(a * 0.6), 0.11 * math.sin(a * 0.6))) for a in np.linspace(-1.1, 1.3, 9)]
fibers += [((0.05, 0.3, z), (0.22, 0.36, z + 0.05), (0.42, 0.28, z + 0.13)) for z in np.linspace(2.62, 2.95, 6)]
for i, pts in enumerate(fibers):
	r = 0.0025 if i < 8 else 0.006  # faint on his chest, or they look like ribs
	f.chain(f.onto(spline(pts, 14)), [0.002, r, r, 0.002], 0.016, 20, cut=True)
body, at = f.mesh("Body", SKIN)
dark = np.clip((3.735 + 0.35 * np.abs(at[:, 0]) - at[:, 2]) / 0.07, 0, 1) * np.clip((at[:, 2] - 3.27) / 0.06, 0, 1) * np.clip((-0.04 - at[:, 1]) / 0.08, 0, 1)
body.data.attributes.new("mask", "FLOAT", "POINT").data.foreach_set("value", (0.85 * dark).astype(np.float32))


def spike(name, base, way, curl, r, long, mat, flat=1.0, side=(0.2, 0.1, 1)):  # a horn bent toward curl
	return add(name, tube([base - way * long * 0.25, base + way * long * 0.35, base + way * long * 0.72 + curl * long * 0.13, base + way * long + curl * long * 0.4], [r, r * 0.95, r * 0.6, r * 0.06], 20, seg=14, flat=flat, side=side), mat)


for s in (1, -1):
	m = lambda p: V((p.x * s, p.y, p.z))
	for p, way, curl, r in claws:
		spike("Claw", m(p), m(way), m(curl), r, r * 4.6, CLAW)
	for at, out, up, tall, wide in EYES:
		across = up.cross(out)
		M = Matrix((m(across), m(up), m(out))).transposed().to_4x4()
		lens = [(math.sin(a) ** 1.5, -math.cos(a)) for a in np.linspace(0, math.pi, 24)]  # pointed at both ends
		add("Eye", lathe(lens, Matrix.Translation(m(at - out * 0.014)) @ M @ Matrix.Diagonal((wide * 0.92, tall * 0.98, 0.026, 1)), 32), EYE)
		for e in (1, -1):  # its lids, run on into points above and below
			add("Eye rim", tube([m(at + up * tall * h + across * e * wide * w - out * d) for h, w, d in ((-1.38, 0, 0.012), (-0.9, 0.42, 0.004), (0, 1.12, 0.004), (0.9, 0.42, 0.0), (1.55, 0, 0.0))], [0.002, 0.008, 0.0105, 0.009, 0.002], 28, seg=10), BONE)

# --- his four spider legs: cords of red flesh twisted round each bone, knuckled where they bend, and a scythe at each end
g = Flesh((0, -1.5, 0.1), (2.7, 1.25, 5.0), 0.024 if QUICK else 0.013)
LEGS = [
	([(0.16, 0.2, 2.9), (0.5, 0.72, 3.65), (1.2, 0.68, 4.55), (1.95, -0.12, 4.2)], (0.115, 0.105, 0.1, 0.07), [(1.95, -0.12, 4.2), (2.14, -0.5, 3.92), (2.1, -0.86, 3.5), (1.86, -1.08, 3.06)]),
	([(0.16, 0.2, 2.6), (0.75, 0.82, 2.98), (1.78, 0.62, 2.72), (2.2, 0.32, 1.3)], (0.115, 0.105, 0.1, 0.066), [(2.2, 0.32, 1.3), (2.33, 0.2, 0.9), (2.3, 0.08, 0.45), (2.12, -0.04, 0.0)]),
]
for joints, radii, blade in LEGS:
	joints = [V(p) for p in joints]
	for i, (a, b) in enumerate(zip(joints, joints[1:])):
		ra, rb, way = radii[i], radii[i + 1], (b - a).normalized()
		sag = way.cross(V((0, 1, 0.3))).cross(way).normalized() * 0.05  # each bows a little
		mids = [a.lerp(b, t) + sag * math.sin(math.pi * t) for t in np.linspace(0, 1, 15)]
		g.chain(mids, [ra * 0.55] * 14 + [rb * 0.55], 0.03, 15)
		u = way.orthogonal().normalized()
		w = way.cross(u)
		for c in range(5):
			ang = [c * math.tau / 5 + 1.5 * t + i for t in np.linspace(0, 1, 15)]
			thick = [(ra + (rb - ra) * t) * (0.3 + 0.25 * math.sin(math.pi * min(t * 1.25, 1)) ** 0.8) for t in np.linspace(0, 1, 15)]
			g.chain([p + (u * math.cos(x) + w * math.sin(x)) * (ra + (rb - ra) * j / 14) * 0.82 for j, (p, x) in enumerate(zip(mids, ang))], thick, 0.012, 15)
		if i:
			g.ell(a, (ra * 1.22,) * 3, 0.05)
	for end in range(3):  # its last cords grip the blade
		x = V(blade[0]).lerp(V(blade[1]), 0.42) + V((math.cos(end * 2.1), math.sin(end * 2.1), 0)) * 0.045
		g.muscle(V(blade[0]), x, 0.05, 0.012, k=0.02)
legs, at = g.mesh("Spider legs", FLESH, deep=0.06)
near = np.min([np.linalg.norm(np.abs(at * (1, 0, 0)) + at * (0, 1, 1) - np.array(x[2][0]), axis=1) for x in LEGS], 0)
wave = 0.5 + 0.5 * np.sin(at @ (31, 17, 23)) * np.sin(at @ (-13, 29, 11))
legs.data.attributes.new("tendon", "FLOAT", "POINT").data.foreach_set("value", (np.clip(1 - near / 0.42, 0, 1) * (wave > 0.55) * 0.75).astype(np.float32))
for s in (1, -1):
	for joints, radii, blade in LEGS:
		pts = [V((x * s, y, z)) for x, y, z in blade]
		c = spline(pts, 40)
		inside = (pts[0] + pts[-1]) / 2 - (pts[1] + pts[2]) / 2
		verts, faces = [], []
		for i, p in enumerate(c):  # a crescent: thick back, thin edge on the inside of the bend
			t = i / 39
			way = V(c[min(i + 1, 39)] - c[max(i - 1, 0)]).normalized()
			edge = (inside - way * inside.dot(way)).normalized()
			flat = way.cross(edge)
			w = (0.06 + 0.2 * math.sin(math.pi * min(t * 1.15 + 0.08, 1)) ** 0.9) * (1 - t) ** 0.35 + 0.003
			thick = 0.034 * (1 - t) ** 0.6 + 0.002
			back = V(p) - edge * 0.035 * (1 - t)
			verts += [back, back + edge * w * 0.3 + flat * thick, back + edge * w * 0.72 + flat * thick * 0.55, back + edge * w, back + edge * w * 0.72 - flat * thick * 0.55, back + edge * w * 0.3 - flat * thick]
		faces = [(i * 6 + k, i * 6 + (k + 1) % 6, i * 6 + 6 + (k + 1) % 6, i * 6 + 6 + k) for i in range(39) for k in range(6)] + [tuple(range(6)), tuple(range(234, 240))]
		add("Scythe", (verts, faces), BLADE).data.shade_flat()

# --- trousers: ballooned, gathered at the shin
t = Flesh((0, -0.75, 0.3), (1.0, 0.8, 2.3), 0.016 if QUICK else 0.01)
SIZE = np.array([(0.36, 0.15), (0.42, 0.18), (0.5, 0.27), (0.65, 0.345), (0.85, 0.365), (1.15, 0.345), (1.5, 0.31), (1.85, 0.29), (2.12, 0.27)])


def trouser(p):
	z = p[..., 2]
	x, y = p[..., 0] - np.interp(z, (0.4, 1.95), (0.415, 0.16)), p[..., 1] - 0.045
	a = np.arctan2(x, -y)
	low = np.clip((2.1 - z) / 1.4, 0, 1)
	r = np.interp(z, SIZE[:, 0], SIZE[:, 1]) + (0.024 * np.sin(9 * a + 1.3 * np.sin(3 * z)) + 0.014 * np.sin(17 * a + 2 * z + 1)) * (0.35 + low)
	return np.maximum(np.maximum(np.hypot(x, y) - r, z - 2.1), 0.37 - z) * 0.6


t.put((0, -0.7, 0.3), (1, 0.75, 2.2), trouser, 0.03)
t.ell((0, 0.04, 1.98), (0.36, 0.28, 0.24), 0.08)
trousers, _ = t.mesh("Trousers", TEAL, 3)


# --- cloth
class Sheet:  # a grid of points, rows down it, with places on it given in his units: along from its top, over from its first column
	def __init__(self, p, face):  # face(point): a way that is outward there
		self.p, self.face = p, face
		self.down = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p[:, 0], axis=0), axis=1))])
		self.over = np.concatenate([np.zeros((len(p), 1)), np.cumsum(np.linalg.norm(np.diff(p, axis=1), axis=2), axis=1)], 1)

	def at(self, along, over, off=0.0):
		r = min(np.interp(along, self.down, np.arange(len(self.down))), len(self.down) - 1.001)
		def spot(r):
			i, u = int(r), r % 1
			row, far = self.p[i] * (1 - u) + self.p[i + 1] * u, self.over[i] * (1 - u) + self.over[i + 1] * u
			return lambda o: V([np.interp(o, far, row[:, k]) for k in range(3)])
		here, near = spot(r), spot(max(r - 0.8, 0) if r > 1 else r + 0.8)
		p = here(over)
		out = (here(over + 0.02) - here(over - 0.02 if over > 0.02 else over)).cross(near(over) - p).normalized()
		return p + (out if out.dot(self.face(p)) > 0 else -out) * off

	def cord(self, spots, r, off=0.02, mat=GOLD):  # gold thread through (along, over) spots
		pts = [self.at(a, o, off) for (a0, o0), (a1, o1) in zip(spots, spots[1:]) for a, o in [(a0 + (a1 - a0) * u, o0 + (o1 - o0) * u) for u in np.linspace(0, 1, max(int(math.hypot(a1 - a0, o1 - o0) / 0.03), 1) + 1)[:-1]]] + [self.at(*spots[-1], off)]
		threads.append(strip(pts, r))

	def glyphs(self, start, end, left, wide, r=0.0085):  # square letters in a column
		a, tall = start, wide * 0.86
		while a + tall <= end:
			for line in rng.choice(LETTERS):
				self.cord([(a + v * tall, left + u * wide) for u, v in line], r)
			a += tall * 1.32


LETTERS = [  # strokes in a square, (over, along)
	[[(0, 0), (1, 0), (1, 1), (0, 1), (0, 0.45), (0.55, 0.45)]], [[(0, 1), (0, 0), (1, 0), (1, 1)], [(0.5, 0.45), (0.5, 1)]], [[(1, 0), (0, 0), (0, 0.5), (1, 0.5), (1, 1), (0, 1)]],
	[[(0, 0), (0, 1), (1, 1)], [(0.5, 0), (0.5, 0.55), (1, 0.55), (1, 0)]], [[(0, 0), (1, 0)], [(0.5, 0), (0.5, 1)], [(0, 0.5), (0, 1), (1, 1), (1, 0.5)]], [[(0, 0), (1, 0), (1, 0.6), (0.4, 0.6)], [(0, 0.35), (0, 1), (1, 1)]]]
threads = []


def strip(pts, r):  # a square cord with sharp corners
	verts, faces = [], []
	for i, p in enumerate(pts):
		way = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		u = way.orthogonal().normalized()
		w = way.cross(u)
		verts += [p + (u * math.cos(k * math.pi / 3) + w * math.sin(k * math.pi / 3)) * r for k in range(6)]
	n = len(verts)
	return verts, [(i + k, i + (k + 1) % 6, i + 6 + (k + 1) % 6, i + 6 + k) for i in range(0, n - 6, 6) for k in range(6)] + [tuple(range(6)), tuple(range(n - 6, n))]


def tree(ob, keep=lambda p: True):
	co = [v.co for v in ob.data.vertices]
	return BVHTree.FromPolygons(co, [tuple(x.vertices) for x in ob.data.polygons if keep(x.center)])


def relax(far, times, ring=False):  # far: how far out what's under it reaches. The cloth spans the hollows
	loose = far.copy()
	for i in range(times + 5):
		wide = np.pad(loose, 1, "edge")
		mean = (wide[1:-1, :-2] + wide[1:-1, 2:] + wide[:-2, 1:-1] + wide[2:, 1:-1]) / 4
		loose = np.maximum(mean, far) if i < times else mean
	return np.maximum(loose, far)


def cloth(name, p, mats, thick=0.026):
	R, C = p.shape[:2]
	faces = [(j * C + i, j * C + i + 1, (j + 1) * C + i + 1, (j + 1) * C + i) for j in range(R - 1) for i in range(C - 1)]
	return add(name, (p.reshape(-1, 3).tolist(), faces), mats, turned=False)


under = [tree(body, lambda p: p.z < 3.3 and not (abs(p.x) > 0.56 and p.z < 2.68)), tree(trousers)]


def mantle():  # over his shoulders, open down his chest to the belt, and long and torn down his back
	OPEN, ACROSS, DOWN, MIDDLE = 0.62, 220, 90, V((0, 0.05, 2.78))
	turn = np.linspace(OPEN, math.tau - OPEN, ACROSS)  # round from his front, toward his left
	side = np.minimum(turn, math.tau - turn)  # 0 his front, pi his back
	hem = np.interp(side, (0.6, 0.98, 1.2, 1.75, 2.05, math.pi), (2.06, 2.12, 2.7, 2.62, 0.95, 0.62))
	tear, i = np.zeros(ACROSS), 0
	while i < ACROSS:  # torn to points
		w, deep = rng.randint(6, 13), rng.uniform(0.08, 0.3)
		for j in range(i, min(i + w, ACROSS)):
			tear[j] = deep * (1 - abs(2 * (j - i) / w - 1)) ** 0.8
		i += w
	hem -= tear * np.interp(side, (0.98, 1.2, 1.9, 2.2), (0, 0.65, 0.65, 1.2))
	ROUND = 34  # rows that go over the shoulder; the rest hang
	base, ways = np.zeros((DOWN, ACROSS, 3)), np.zeros((DOWN, ACROSS, 3))
	for j in range(DOWN):
		for i, a in enumerate(turn):
			flat = V((math.sin(a), -math.cos(a), 0))
			if j < ROUND:
				up = 1.06 * (1 - j / ROUND)
				base[j, i], ways[j, i] = MIDDLE, flat * math.cos(up) + V((0, 0, math.sin(up)))
			else:
				v = (j - ROUND) / (DOWN - 1 - ROUND)
				base[j, i], ways[j, i] = (0, 0.05, MIDDLE.z + (hem[i] - MIDDLE.z) * v), flat
			w = float(np.interp(side[i], (0.86, 1.12, 1.75, 2.05), (0, 1, 1, 0)))  # over his arms it only tops his shoulders, which stay bare
			up = 1.06 + (0.47 + tear[i] * 1.1 - 1.06) * j / (DOWN - 1)
			base[j, i] = base[j, i] * (1 - w) + np.array(MIDDLE) * w
			ways[j, i] = V(ways[j, i] * (1 - w) + np.array(flat * math.cos(up) + V((0, 0, math.sin(up)))) * w).normalized()
	far = np.array([[max([3 - hit[3] for x in under if (hit := x.ray_cast(V(base[j, i] + ways[j, i] * 3), V(-ways[j, i])))[0]] + [0.2]) for i in range(ACROSS)] for j in range(DOWN)])
	far[ROUND:] = np.minimum(far[ROUND:], 1.0)
	back = np.clip((side - 1.75) / 0.5, 0, 1)
	for j in range(ROUND, DOWN):  # his back's hangs from his shoulders, clear of his waist
		far[j] = np.maximum(far[j], (far[j - 1] + 0.0015) * back)
	loose = relax(far, 60) + 0.035
	for j in range(DOWN):
		v = j / (DOWN - 1)
		low = max(v - ROUND / DOWN, 0) / (1 - ROUND / DOWN)
		fold = 0.045 * np.sin(side * 13 + 0.8 * math.sin(v * 5)) + 0.022 * np.sin(turn * 27 + 1 + v * 3)
		loose[j] += (0.02 + 0.055 * low) * back * (1 + fold / 0.045) + 0.16 * low ** 1.6 * back
		loose[j] += 0.012 * (1 + np.sin(side * 9 + v * 16)) * np.clip((side - 0.8) / 0.3, 0, 1) * (1 - back)
		loose[j] += 0.07 * low ** 1.5 * np.interp(side, (1.05, 1.25, 1.7, 1.95), (0, 1, 1, 0))  # its torn shoulders stand out
	p = base + ways * loose[..., None]
	ob = cloth("Robe", p, [PURPLE, LINING])
	flip = sum(x.normal.dot(x.center - V((0, 0.05, x.center.z))) for x in ob.data.polygons) < 0
	if flip:
		ob.data.flip_normals()
	thick = ob.modifiers.new("Thick", "SOLIDIFY")
	thick.thickness, thick.offset, thick.material_offset = 0.026, 0, 1
	for q in (p, p[:, ::-1]):  # its two edges
		sheet = Sheet(q, lambda x: V((x.x, x.y - 0.05, 0.2)))
		end = sheet.down[-1] - 0.03
		for o in (0.014, 0.034, 0.152):
			sheet.cord([(0.0, o), (end, o)], 0.0075, 0.019)
		sheet.glyphs(0.02, end, 0.056, 0.074)


mantle()


def panel(name, mat, middle, wide, z0, z1, off, letters=True):  # a sash down his front. middle(v), wide(v): v from 0 at its top to 1
	ACROSS, DOWN = 24, 70
	far = np.zeros((DOWN, ACROSS))
	at = np.zeros((DOWN, ACROSS, 3))
	for j in range(DOWN):
		v = j / (DOWN - 1)
		for i in range(ACROSS):
			u = i / (ACROSS - 1)
			x, z = middle(v) + wide(v) * (u - 0.5), z0 + (z1 - z0) * v - 0.05 * abs(2 * u - 1) * v
			hit = under[1].ray_cast(V((x, -3, z)), V((0, 1, 0)))
			at[j, i], far[j, i] = (x, 0, z), 3 - hit[3] if hit[0] else 0
	at[..., 1] = -(relax(far, 200) + off)
	for j in range(DOWN):
		at[j, :, 1] -= 0.012 * math.sin(j * 0.16) * j / DOWN
	ob = cloth(name, at, mat)
	m = ob.modifiers.new("Thick", "SOLIDIFY")
	m.thickness, m.offset = 0.022, 0
	sheet = Sheet(at, lambda p: V((0, -1, 0)))
	end = sheet.down[-1] - 0.03
	W = sheet.over[-1][-1]
	for edge in (0.016, 0.034):
		for a, b in ((edge, edge), (sheet.over[0][-1] - edge, W - edge)):
			sheet.cord([(0.01 + (end - 0.01) * k / 30, a + (b - a) * k / 30) for k in range(31)], 0.0065, 0.016)
	if letters:
		w = sheet.over[0][-1]
		sheet.glyphs(0.12, end - 0.02, 0.055, w - 0.11, 0.0095)


panel("Sash", NAVY, lambda v: 0.0, lambda v: 0.24 + 0.06 * v, 2.12, 0.78, 0.02)
for s in (1, -1):
	panel("Side sash", PURPLE, lambda v: s * (0.17 + 0.17 * v), lambda v: 0.19 + 0.01 * v, 2.12, 0.56, 0.045 if s > 0 else 0.06)
add("Threads", join(threads), GOLD)

# belt: two turns of twisted rope and a knot, its ends hanging
def rope(pts, r, n, closed=False):
	c = spline(pts, n, closed)
	for h in (0, math.pi):
		line = []
		for i in range(n):
			way = V(c[(i + 1) % n if closed else min(i + 1, n - 1)] - c[i - 1 if closed else max(i - 1, 0)]).normalized()
			u = (V((0, 0, 1)) if abs(way.z) < 0.8 else V((0, -1, 0)))
			u = (u - way * u.dot(way)).normalized()
			line.append(V(c[i]) + (u * math.cos(i * 0.62 + h) + way.cross(u) * math.sin(i * 0.62 + h)) * r * 0.55)
		add("Rope", tube(line, [r * 0.62] * n, n * 2, closed, 8), ROPE)


TURNS = 142  # a whole number of twists: 142 * 0.62 = 14 turns
for z, k in ((2.12, 1.0), (2.045, 1.03)):
	rope([(0.385 * k * math.sin(a), 0.03 - 0.325 * k * math.cos(a), z) for a in np.linspace(0, math.tau, 24, endpoint=False)], 0.042, TURNS, True)
rope([(0.09, -0.33, 2.12), (0.06, -0.41, 2.1), (-0.05, -0.415, 2.06), (-0.08, -0.35, 2.03)], 0.042, 24)
for x, low in ((0.075, 1.32), (-0.06, 1.5)):
	pts = [(x * 0.5, -0.39, 2.07), (x, -0.43, 1.92), (x * 1.25, -0.455, (1.92 + low) / 2), (x * 1.1, -0.5, low)]
	rope(pts, 0.027, 60)
	add("Tassel", egg(pts[-1], 0.042, seg=16), GOLD)
	for a in np.linspace(0, math.tau, 9, endpoint=False):
		add("Tassel", tube([V(pts[-1]), V(pts[-1]) + V((0.03 * math.cos(a), 0.03 * math.sin(a), -0.08)), V(pts[-1]) + V((0.036 * math.cos(a), 0.036 * math.sin(a), -0.17))], [0.014, 0.012, 0.005], 8, seg=6), ROPE)

# --- his crown: stones hung in the air round his head
for i, a in enumerate(np.linspace(-1.95, 1.95, 13)):
	big = 0.055 + 0.125 * math.cos(a / 1.95 * 1.45) ** 1.2
	mid = V((0.56 * math.sin(a), 0.16, 3.78 + 0.56 * math.cos(a)))
	bm = bmesh.new()
	way = V((math.sin(a) * 0.45, 0, 1)).normalized().to_track_quat("Z", "Y").to_matrix()
	for _ in range(16):
		d = V([rng.gauss(0, 1) for _ in range(3)]).normalized()
		bm.verts.new(mid + way @ V((d.x * big * 0.72, d.y * big * 0.6, d.z * big * 1.25)))
	bmesh.ops.convex_hull(bm, input=bm.verts)
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
	bm.verts.index_update()
	add("Crown stone", ([v.co.copy() for v in bm.verts], [tuple(v.index for v in x.verts) for x in bm.faces]), STONE, [("BEVEL", {"width": 0.006, "segments": 1})]).data.shade_flat()
	bm.free()

# --- what Rafa asked for
names = [ob.name.split(".")[0] for ob in pieces["Body"]]
assert names.count("Eye") == 4 and names.count("Scythe") == 4, "four eyes, four spider legs"
co = np.array([v.co for v in body.data.vertices])
wide = lambda z, arms: 2 * np.abs(co[(np.abs(co[:, 2] - z) < 0.03) & (np.abs(co[:, 0]) < arms), 0]).max()  # arms: how far out they start
shoulders, waist = wide(3.0, 2), wide(2.2, 0.6)
print(f"shoulders {shoulders:.2f} wide, waist {waist:.2f}, {co[:, 2].max():.2f} tall")
assert shoulders > 1.8 * waist, "a wide back over a narrow waist"

stage = studio()
if QUICK:
	scene.cycles.samples = 20
S = 0.6 if QUICK else 1
size = lambda x, y: (int(x * S), int(y * S))
shoot(os.path.join(OUT, "hero.png"), -0.35, size(1200, 1300), 80, (0, 0, 2.3), 12, 0.1)
shoot(os.path.join(OUT, "face.png"), -0.18, size(1000, 1000), 130, (0, -0.1, 3.3), 7, 0.1)
row = []
w, h = size(700, 820)
for yaw in (0, math.pi / 2, math.pi, -math.pi / 2):
	file = os.path.join(bpy.app.tempdir, "view.png")
	shoot(file, yaw, (w, h), 62, (0, 0, 2.3), 12, 0.2)
	img = bpy.data.images.load(file)
	row.append(np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4))
	bpy.data.images.remove(img)
img = bpy.data.images.new("Sheet", w * 4, h)
img.pixels = np.concatenate(row, axis=1).ravel()
img.filepath_raw, img.file_format = os.path.join(OUT, "sheet.png"), "PNG"
img.save()
if not QUICK:
	bpy.data.images.remove(img)
	for ob in pieces["Body"]:  # the flesh is lightened for the file; its look is unchanged
		if len(ob.data.polygons) > 60000:
			m = ob.modifiers.new("Fewer", "DECIMATE")
			m.ratio = 60000 / len(ob.data.polygons)
			ob.data = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
			ob.modifiers.clear()
	bpy.ops.outliner.orphans_purge(do_recursive=True)
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Spider King.blend"), compress=True)
