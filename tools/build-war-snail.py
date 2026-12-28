# The War Snail (the slug) from the user's four views (docs/img/war-snail/): striped shell, saddle, buckled strap, two packs, a flag, and a low-poly slug with big eyes and tusks.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-war-snail.py
#   -> assets/models/war-snail/ (sheet.png, walk.png, War Snail.blend), assets/models/big-bugs-upload/war-snail/ (one .obj a piece, and the one picture they share)
#      and, once every ID below is filled in, src/shared/Models/Bugs/War Snail.rbxmx: till then the game keeps the snail it has.
# Roblox space, as bugparts.py: it stands on y = 0 facing -Z; its right is +X. BugAnim slithers what isn't in Shell; the Body is the shell.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy as np
from mathutils import Matrix, Vector as V
import bugparts, beeparts
from obj_names import named

COLORS = "rbxassetid://118876094185872"  # BB_warsnail_Colors.png's image ID
MESH_IDS = {"Body": "rbxassetid://84868580979306", "Head": "rbxassetid://85519226612157", "Foot": "rbxassetid://124623610037849", "Tail": "rbxassetid://101664209581224", "Eye": "rbxassetid://137923852278084", "Pupil": "rbxassetid://91119834880870", "Strap": "rbxassetid://125473922423243", "Saddle": "rbxassetid://77434325221299", "Pole": "rbxassetid://103836219841827", "Banner": "rbxassetid://76154669607690"}
EYELID = "rbxassetid://84660014598646"  # the bees', uploaded long ago (build-bee.py)
OUT = os.path.join(bugparts.MODELS, "war-snail")
UPLOAD = os.path.join(bugparts.MODELS, "big-bugs-upload", "war-snail")
GAME = os.path.join(os.path.dirname(os.path.dirname(bugparts.MODELS)), "src", "shared", "Models", "Bugs", "War Snail.rbxmx")
os.makedirs(OUT, exist_ok=True)
os.makedirs(UPLOAD, exist_ok=True)
SIZE = 1024
GREEN, LID = (72, 152, 52), (44, 100, 34)
RED = (190, 30, 30)  # the flag here; the game paints every Banner its team's color
MID, WIDE, ROUND, BULGE = V((0, 1.77, 0)), 0.95, 1.68, 2.2  # the shell: its middle, half its width, its radius, how boxy its edge is
EYE, EYE_R = V((0.98, 2.2, -2.2)), 0.6
SCOWL = math.radians(23)  # how far its lids slant down to the middle
LEAN = math.radians(19)  # the strap's, its top back
FLAG_AT, FLAG_WAY, FLAG_LONG, FLAG_TALL = V((1.62, 4.62, 1.38)), V((0.88, -0.06, 0.47)).normalized(), 1.55, 1.0
solids = []  # (piece, verts, triangles, how it's painted, whether its edges are worn)


# --- shapes
def solid(piece, verts, faces, paint, worn=False, hull=False, closed=True):
	bm = bmesh.new()
	vs = [bm.verts.new(v) for v in verts]
	if hull:
		inside = bmesh.ops.convex_hull(bm, input=vs)["geom_interior"]
		bmesh.ops.delete(bm, geom=[v for v in inside if isinstance(v, bmesh.types.BMVert)], context="VERTS")
	else:
		for f in faces:
			bm.faces.new([vs[i] for i in f])
	if closed:
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	bm.verts.index_update()
	assert not closed or all(len(e.link_faces) == 2 for e in bm.edges), (piece, "isn't closed all round")
	solids.append((piece, [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], paint, worn))
	bm.free()


def weld():  # the last two solids as one, so no seam shows where they meet
	obs = []
	for piece, verts, faces, paint, worn in (solids.pop(), solids.pop()):
		me = bpy.data.meshes.new("weld")
		me.from_pydata(verts, [], faces)
		obs.append(bpy.data.objects.new("weld", me))
		bpy.context.scene.collection.objects.link(obs[-1])
	m = obs[0].modifiers.new("Union", "BOOLEAN")
	m.operation, m.solver, m.object = "UNION", "EXACT", obs[1]
	bm = bmesh.new()
	bm.from_object(obs[0], bpy.context.evaluated_depsgraph_get())
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
	bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.004)
	bm.verts.index_update()
	for ob in obs:
		bpy.data.objects.remove(ob)
	solid(piece, [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], paint, worn)
	bm.free()


def loft(piece, rings, paint, worn=False, loop=False):  # rings of as many points each, joined up; loop: the last to the first
	n, count = len(rings[0]), len(rings)
	faces = [[i * n + j, i * n + (j + 1) % n, (i + 1) % count * n + (j + 1) % n, (i + 1) % count * n + j] for i in range(count if loop else count - 1) for j in range(n)]
	if not loop:
		faces += [list(range(n)), list(range((count - 1) * n, count * n))]
	solid(piece, [v for r in rings for v in r], faces, paint, worn)


def box(piece, cf, half, paint, worn=True, taper=1):  # taper: how wide its top is to its bottom
	solid(piece, [cf @ V((x * half[0] * (taper if y > 0 else 1), y * half[1], z * half[2] * (taper if y > 0 else 1))) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], None, paint, worn, hull=True)


def rod(piece, a, b, ra, rb, paint, around=7):
	turn = (b - a).to_track_quat("Z", "Y").to_matrix()
	loft(piece, [[at + turn @ V((r * math.cos(t), r * math.sin(t), 0)) for t in np.linspace(0, math.tau, around, endpoint=False)] for at, r in ((a, ra), (b, rb))], paint)


def rim(t):  # the shell's outline cut along its axle, t round from its top: (across, out)
	c, s = math.cos(t), math.sin(t)
	return WIDE * math.copysign(abs(s) ** (2 / BULGE), s), ROUND * math.copysign(abs(c) ** (2 / BULGE), c)


# --- paint: (points, normals) -> rgb 0..255, or rgba where the part's own Color shows through
def noise(p, scale, seed=0):  # smooth, 0..1
	p = np.asarray(p) * scale + 100 + seed * 17.3
	i = np.floor(p).astype(np.int64)
	f = p - i
	f = f * f * (3 - 2 * f)
	out = 0
	for c in np.ndindex(2, 2, 2):
		h = (i + c) @ np.array([374761, 668265, 104729]) & 0xFFFFFF
		h = (h ^ (h >> 11)) * 1274126177 & 0xFFFFFFFF
		h = (h ^ (h >> 15)) & 0xFFFF
		out = out + h / 65535 * np.prod(np.where(np.array(c), f, 1 - f), axis=-1)
	return out


rough = lambda p, scale, seed=0: 0.5 * noise(p, scale, seed) + 0.3 * noise(p, scale * 2.1, seed + 1) + 0.2 * noise(p, scale * 4.3, seed + 2)
ramp = lambda t, stops: np.stack([np.interp(t, [s[0] for s in stops], [s[1][i] for s in stops]) for i in range(3)], -1)
mix = lambda a, b, t: np.asarray(a) * (1 - np.asarray(t)[..., None]) + np.asarray(b) * np.asarray(t)[..., None]
step = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1)


def shell(p, n):
	q = p - np.array(MID)
	out, turn = np.hypot(q[:, 1], q[:, 2]), np.arctan2(q[:, 1], q[:, 2])
	far = np.arctan2(out / ROUND, abs(q[:, 0]) / WIDE) / (math.pi / 2)  # 0 at the hub of a side, 1 at the rim: the same both sides, so they meet there
	round_ = np.stack([np.cos(turn) * 2, np.sin(turn) * 2, far * 9], -1)
	t = 2.7 * far ** 0.85 + turn / math.tau + 0.1 * (rough(round_, 1.2) - 0.5)
	c = ramp(t % 1, [(0, (52, 17, 9)), (0.1, (88, 30, 13)), (0.3, (150, 58, 20)), (0.5, (208, 108, 38)), (0.7, (244, 188, 100)), (0.82, (236, 160, 72)), (0.94, (128, 48, 18)), (1, (52, 17, 9))])
	grain = rough(np.stack([np.cos(turn + far * 1.6) * 13, np.sin(turn + far * 1.6) * 13, far * 1.5], -1), 1, 5)  # its growth lines, out from the hub
	along = rough(np.stack([np.cos(turn) * 1.5, np.sin(turn) * 1.5, far * 34], -1), 1, 9)
	return c * (0.78 + 0.45 * grain + 0.32 * along)[:, None]


def slime(p, n):  # one plain green (the user's choice), a little darker under the shell
	q = p - np.array(MID)
	off = ((abs(q[:, 0]) / WIDE) ** BULGE + (np.hypot(q[:, 1], q[:, 2]) / ROUND) ** BULGE) ** (1 / BULGE) - 1
	return np.array(GREEN) * (0.75 + 0.25 * step(-0.02, 0.16, off))[:, None]


def leather(p, n):
	return ramp(rough(p, 7, 11), [(0.25, (132, 78, 24)), (0.5, (184, 120, 42)), (0.75, (216, 156, 68))]) * (0.85 + 0.3 * noise(p, 40, 2))[:, None]


def hide(p, n):  # the saddle's
	return ramp(rough(p, 3, 21), [(0.25, (68, 40, 16)), (0.5, (100, 62, 26)), (0.75, (132, 84, 38))]) * (0.88 + 0.24 * noise(p, 30, 4))[:, None]


def tongue(p, n):  # leather with holes punched down it
	c, q = leather(p, n), p - np.array(MID)
	down = q[:, 1] * math.cos(LEAN) + q[:, 2] * math.sin(LEAN)
	side = q[:, 2] * math.cos(LEAN) - q[:, 1] * math.sin(LEAN)
	gap = np.min([np.hypot(down - y, side) for y in HOLES], axis=0)
	c = mix(c, (240, 208, 132), step(0.1, 0.07, gap) * 0.8)
	return mix(c, (52, 28, 10), step(0.062, 0.045, gap))


flat = lambda color, much=0.2: lambda p, n: np.array(color) * (1 - much / 2 + much * rough(p, 12, 31))[:, None]


def ivory(p, n):  # one plain color, as the slug
	return np.full((len(p), 3), (236, 222, 184))


def eyeball(p, n):  # the same all round: the game shows it turned
	return ramp(n[:, 1], [(-1, (196, 196, 204)), (0.1, (246, 246, 246)), (1, (255, 255, 255))])


def pupil(p, n):
	x, y = p[:, 0] - EYE.x, p[:, 1] - EYE.y
	c = ramp(np.hypot(x, y) / EYE_R, [(0, (30, 26, 25)), (0.32, (50, 44, 42)), (0.46, (22, 18, 18)), (0.6, (8, 7, 7))])
	return mix(c, (255, 255, 255), step(0.095, 0.075, np.hypot(x + 0.15, (y - 0.01) * 0.85)))


def banner(p, n):  # a gold beetle; the rest is clear, but for the folds
	q = p - np.array(FLAG_AT)
	u = (q @ np.array(FLAG_WAY)) - 0.66
	v = q[:, 1] - FLAG_WAY.y * (u + 0.66)
	seg = lambda ax, ay, bx, by, r: np.hypot(abs(u) - ax - (t := np.clip(((abs(u) - ax) * (bx - ax) + (v - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)) * (bx - ax), v - ay - t * (by - ay)) - r
	d = np.minimum.reduce([(np.hypot(u / 0.2, (v + 0.08) / 0.27) - 1) * 0.2, (np.hypot(u / 0.13, (v - 0.22) / 0.09) - 1) * 0.09, seg(0.05, 0.27, 0.15, 0.42, 0.02),
		seg(0.15, 0.08, 0.3, 0.14, 0.022), seg(0.3, 0.14, 0.34, 0.02, 0.018), seg(0.17, -0.06, 0.34, -0.08, 0.022), seg(0.34, -0.08, 0.38, -0.2, 0.018), seg(0.14, -0.2, 0.28, -0.27, 0.022), seg(0.28, -0.27, 0.27, -0.4, 0.018)])
	split = np.where(v < 0.13, abs(u), 1) - 0.012  # between its wings
	neck = abs(v - 0.145) - 0.012
	mark = step(0.008, -0.008, d) * step(-0.004, 0.008, np.minimum(split, neck))
	fold = 0.28 * step(0.5, 0.8, rough(p, 3, 41))
	return np.concatenate([mix((60, 0, 0), (242, 188, 62), step(0, 0.02, mark)), (np.maximum(mark, fold) * 255)[:, None]], -1)


# --- the shell, on its axle
AROUND, ACROSS = 24, 16
verts = [V((s * WIDE, 0, 0)) + MID for s in (-1, 1)]
for i in range(1, ACROSS):
	x, r = rim(-math.pi / 2 + math.pi * i / ACROSS)
	verts += [MID + V((x, r * math.sin(a), r * math.cos(a))) for a in np.linspace(0, math.tau, AROUND, endpoint=False)]
at = lambda i, j: 2 + i * AROUND + j % AROUND
solid("Body", verts, [f for j in range(AROUND) for f in ([0, at(0, j), at(0, j + 1)], [1, at(ACROSS - 2, j), at(ACROSS - 2, j + 1)], *([at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)] for i in range(ACROSS - 2)))], shell)

# --- the slug: its foot in three, so it can slither
ALONG = [(-2.05, 0.56, 1.3), (-1.6, 0.7, 1.22), (-1.1, 0.7, 0.86), (-0.5, 0.64, 0.46), (0, 0.6, 0.36), (0.5, 0.56, 0.38), (0.95, 0.44, 0.58), (1.25, 0.32, 0.45), (1.6, 0.12, 0.12), (1.72, 0.03, 0.03)]  # (z, half its width, height)


def foot(piece, zs, tuck):  # tuck: how much smaller each end is, to sit inside its neighbor
	rings = []
	for i, z in enumerate(zs):
		k = tuck if i in (0, len(zs) - 1) else 1
		w, h = (np.interp(z, [a[0] for a in ALONG], [a[c] for a in ALONG]) * k for c in (1, 2))
		rings.append([V((w * 1.12, 0, z))] + [V((w * math.copysign(abs(math.cos(t)) ** 0.75, math.cos(t)), 0.05 + (h - 0.05) * math.sin(t) ** 0.85, z)) for t in np.linspace(0, math.pi, 8) if 0.01 < t < 3.13] + [V((-w * 1.12, 0, z))])
	loft(piece, rings, slime)


foot("Foot", (-1.6, -1.35, -1.1, -0.8, -0.5, 0, 0.5, 0.75, 0.95), 0.85)
foot("Tail", (0.5, 0.75, 0.95, 1.25, 1.6, 1.72), 0.85)
both = lambda *pts: [V((s * x, y, z)) for x, y, z in pts for s in (1, -1)]
CHEEK = (0.675, 0.99, -2.45), (0.72, 1.0, -2.2), (0.72, 0.98, -1.6), (0.6, 0.7, -1.15)  # from the corner of its mouth back, head and jaw share this edge, so no line shows between them
solid("Head", both((0.56, 0.95, -2.95), (0.6, 0.74, -2.92), (0.4, 0, -2.48), (0.74, 0.55, -2.3), (0.74, 0, -1.6), (0.6, 0, -1.15), *CHEEK), None, slime, hull=True)  # its jaw, stuck out
solid("Head", both((0.42, 1.17, -2.76), (0.36, 1.46, -2.66), (0.24, 1.78, -2.38), (0.34, 1.72, -1.95), (0.3, 1.34, -1.45), *CHEEK), None, slime, hull=True)
weld()
solid("Head", both((0.38, 0.93, -2.68), (0.38, 1.22, -2.68), (0.56, 0.9, -2.35), (0.46, 1.2, -2.35)), None, flat((30, 10, 12)), hull=True)  # the dark of its mouth
for s in (1, -1):
	rod("Head", V((s * 0.26, 1.5, -2.15)), V((s * 0.8, 2.02, -2.19)), 0.14, 0.13, slime)

for s in (1, -1):  # its tusks, rooted inside its mouth, out between the lips at the sides
	bend = [V((s * x, y, z)) for x, y, z in ((0.32, 1.0, -2.45), (0.44, 1.04, -2.66), (0.55, 1.13, -2.81), (0.62, 1.29, -2.9), (0.65, 1.47, -2.91), (0.63, 1.63, -2.85))]
	rings = []
	for i, (spot, r) in enumerate(zip(bend, (0.125, 0.125, 0.11, 0.085, 0.052, 0.008))):
		way = bend[min(i + 1, 5)] - bend[max(i - 1, 0)]
		a = way.cross(V((0, 0, 1))).normalized()
		b = way.cross(a).normalized()
		rings.append([spot + (a * math.cos(t) + b * math.sin(t)) * r for t in np.linspace(0, math.tau, 8, endpoint=False)])
	loft("Head", rings, ivory)

ring = [V((0, -1, 0))] + [V((math.cos(b) * math.cos(a), math.sin(b), math.cos(b) * math.sin(a))) for b in np.linspace(-math.pi / 2, math.pi / 2, 9)[1:-1] for a in np.linspace(0, math.tau, 14, endpoint=False)] + [V((0, 1, 0))]
solid("Eye", [EYE + v * EYE_R for v in ring], None, eyeball, hull=True)
cap = [EYE + V((math.sin(b) * math.cos(a), math.sin(b) * math.sin(a), -math.cos(b))) * EYE_R * k for b, k in ((0.24, 1.035), (0.45, 1.03), (0.63, 1.02), (0.66, 0.93)) for a in np.linspace(0, math.tau, 14, endpoint=False)]
solid("Pupil", [EYE + V((0, 0, -EYE_R * 1.035))] + cap, None, pupil, hull=True)

# --- its gear. The strap lies on the shell's outline, leaned back
lean = Matrix.Translation(MID) @ Matrix.Rotation(LEAN, 4, "X")


def strap(ts, low, high, half, paint, loop=False):  # low, high: how far off the shell its two faces are
	rings = []
	for t in ts:
		x, y = rim(t)
		a, b = (V(rim(t + e)) for e in (-0.02, 0.02))
		out = V((-(b - a).y, (b - a).x)).normalized()
		if out.dot(V((x, y))) < 0:
			out = -out
		rings.append([lean @ V((x + out.x * o, y + out.y * o, z)) for o, z in ((low, -half), (high, -half), (high, half), (low, half))])
	loft("Strap", rings, paint, True, loop)


strap(np.linspace(0, math.tau, 28, endpoint=False), -0.06, 0.1, 0.24, leather, True)
HOLES = (0.3, 0.08, -0.42, -0.64, -0.86)
strap(np.linspace(1.02, 2.35, 8), 0.06, 0.16, 0.205, tongue)  # the buckled end, down its right side
buckle = lean @ Matrix.Translation((WIDE + 0.17, -0.17, 0))
steel = flat((168, 164, 158), 0.7)
for y, z, half in ((0.15, 0, (0.05, 0.045, 0.34)), (-0.15, 0, (0.05, 0.045, 0.34)), (0, 0.3, (0.05, 0.19, 0.045)), (0, -0.3, (0.05, 0.19, 0.045)), (-0.02, 0, (0.06, 0.17, 0.025))):
	box("Strap", buckle @ Matrix.Translation((0, y, z)), half, steel)


def seat(z, off):  # the saddle's outline at z, off studs out from its face, left to right: the top half of an octagon, risen at the front
	top = np.interp(z, (-0.98, -0.5, 0.1, 0.9), (3.82, 3.65, 3.58, 3.64))
	right = [(0.42 + off * 0.4, top + off), (0.98 + off * 0.9, top - 0.58 + off * 0.4), (1.05 + off, 2.62)]
	return [(-x, y) for x, y in right[::-1]] + right


loft("Saddle", [[V((x, y, z)) for x, y in seat(z, 0) + seat(z, -0.09)[::-1]] for z in (-0.98, -0.5, 0.1, 0.9)], hide, True)
leant = lambda y, z: z + math.tan(LEAN) * (y - MID.y) - 0.08  # in line with the strap below it
loft("Strap", [[V((x, y, leant(y, z))) for x, y in seat(0.45, 0.07) + seat(0.45, -0.03)[::-1]] for z in (-0.24, 0.24)], leather, True)  # over the saddle, under the packs
pack = Matrix.Translation((-0.08, 3.8, 0.46)) @ Matrix.Rotation(math.radians(18), 4, "X")
box("Saddle", pack @ Matrix.Translation((0, 0.03, -0.36)) @ Matrix.Rotation(-0.07, 4, "X"), (0.56, 0.34, 0.37), leather, taper=0.94)
box("Saddle", pack @ Matrix.Translation((0.03, -0.02, 0.35)) @ Matrix.Rotation(0.07, 4, "X") @ Matrix.Rotation(0.06, 4, "Y"), (0.55, 0.33, 0.36), leather, taper=0.94)
base = V((1.1, 2.5, 0.68))
tip = FLAG_AT + (FLAG_AT - base).normalized() * (FLAG_TALL / 2 + 0.12)
rod("Pole", base, tip, 0.055, 0.045, flat((176, 128, 58), 0.6), 6)
ACROSS, UP = 9, 4
side = FLAG_WAY.cross(V((0, 1, 0))).normalized()
pole = (tip - base).normalized()
cloth = []
for face in (1, -1):
	for i in range(ACROSS + 1):
		for j in range(UP + 1):
			v = (j / UP - 0.5) * FLAG_TALL
			u = i / ACROSS * (FLAG_LONG - 0.42 * (1 - abs(2 * j / UP - 1)))  # its swallowtail
			hoist = pole * (v / pole.y) * (1 - i / ACROSS) + V((0, v, 0)) * (i / ACROSS)
			cloth.append(FLAG_AT + hoist + FLAG_WAY * u + side * (0.09 * math.sin(u * 3.6) * min(1, u * 2) + face * 0.012))
n = (ACROSS + 1) * (UP + 1)
cell = lambda i, j: i * (UP + 1) + j
faces = [[k + (n if back else 0) for k in (cell(i, j), cell(i + 1, j), cell(i + 1, j + 1), cell(i, j + 1))] for back in (0, 1) for i in range(ACROSS) for j in range(UP)]
edge = [cell(i, 0) for i in range(ACROSS)] + [cell(ACROSS, j) for j in range(UP)] + [cell(i, UP) for i in range(ACROSS, 0, -1)] + [cell(0, j) for j in range(UP, 0, -1)]
faces += [[a, b, b + n, a + n] for a, b in zip(edge, edge[1:] + edge[:1])]
solid("Banner", cloth, faces, banner)
solids.sort(key=lambda s: list(MESH_IDS).index(s[0]))

# --- the picture: every triangle has its own place on it, and is painted by where it is on the snail
verts, tris, owner = [], [], []
for k, (_, vs, fs, _, _) in enumerate(solids):
	tris += [[len(verts) + i for i in f] for f in fs]
	owner += [k] * len(fs)
	verts += vs
scene = bpy.context.scene
me = bpy.data.meshes.new("All")
me.from_pydata(verts, [], tris)
me.shade_smooth()
me.set_sharp_from_angle(angle=0.7)
whole = bpy.data.objects.new("All", me)
scene.collection.objects.link(whole)
bpy.context.view_layer.objects.active = whole
whole.select_set(True)
me.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")
uvs = np.array([l.uv[:] for l in me.uv_layers[0].data]).reshape(-1, 3, 2)
assert uvs.min() >= 0 and uvs.max() <= 1
P, N = np.array(verts), np.array([c.vector[:] for c in me.corner_normals]).reshape(-1, 3, 3)
owner, tris = np.array(owner), np.array(tris)

scene.render.engine = "CYCLES"  # the soft dark where things meet
scene.cycles.samples = 24
scene.world = bpy.data.worlds.new("World")
scene.world.light_settings.distance = 1.2
shade = bpy.data.images.new("shade", SIZE, SIZE, float_buffer=True)
mat = bpy.data.materials.new("shade")
mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
node.image = shade
mat.node_tree.nodes.active = node
me.materials.append(mat)
for t, k in zip(tris, owner):  # the foot's three pieces lie in each other, so they are shaded apart
	for i in t:
		me.vertices[i].co.x = P[i][0] + {"Foot": 20, "Tail": 40}.get(solids[k][0], 0)
bpy.ops.object.bake(type="AO", margin=4)
dark = np.array(shade.pixels[:]).reshape(SIZE, SIZE, 4)[..., 0]
bpy.data.objects.remove(whole)

which, where = np.full((SIZE, SIZE), -1), np.zeros((SIZE, SIZE, 3))
for t, corners in enumerate(uvs * SIZE - 0.5):
	low, high = np.maximum(np.floor(corners.min(0)).astype(int), 0), np.minimum(np.ceil(corners.max(0)).astype(int), SIZE - 1)
	x, y = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
	(ax, ay), (bx, by), (cx, cy) = corners
	area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
	if abs(area) < 1e-9:
		continue
	b, c = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area, ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
	inside = (b >= -0.01) & (c >= -0.01) & (b + c <= 1.01)
	which[y[inside], x[inside]] = t
	where[y[inside], x[inside]] = np.stack([1 - b - c, b, c], -1)[inside]
picture = np.zeros((SIZE, SIZE, 4))
for k, (piece, vs, fs, paint, worn) in enumerate(solids):
	ys, xs = np.nonzero((which >= 0) & (owner[which] == k))
	t, w = which[ys, xs], where[ys, xs][..., None]
	p, n = (P[tris[t]] * w).sum(1), (N[t] * w).sum(1)
	c = paint(p, n)
	if worn:  # paler along its edges
		bm = bmesh.new()
		bv = [bm.verts.new(v) for v in vs]
		for f in fs:
			bm.faces.new([bv[i] for i in f])
		bm.normal_update()
		near = np.full(len(p), 9.0)
		for a, b in [(np.array(e.verts[0].co), np.array(e.verts[1].co)) for e in bm.edges if e.calc_face_angle() > (1 if paint is hide else 0.65)]:
			s = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
			near = np.minimum(near, np.linalg.norm(p - a - s[:, None] * (b - a), axis=1))
		bm.free()
		pale = {hide: (150, 104, 54), steel: (226, 224, 218)}.get(paint, (246, 220, 150))
		c = mix(c, pale, step(0.075, 0.02, near + 0.05 * (rough(p, 9, 51) - 0.5)) * 0.85)
	if c.shape[1] == 3:
		c = np.concatenate([c * (1 - (0 if piece in ("Eye", "Pupil") or paint in (slime, ivory) else 0.55) * (1 - dark[ys, xs][:, None])), np.full((len(c), 1), 255)], -1)
	picture[ys, xs] = c / 255
done = which >= 0
print("the picture is", round(done.mean() * 100), "% used,", len(tris), "triangles")
for _ in range(5):  # run over its edges, so none shows as a line
	total, count = np.zeros_like(picture), np.zeros((SIZE, SIZE, 1))
	for axis in (0, 1):
		for way in (1, -1):
			total += np.roll(picture * done[..., None], way, axis)
			count += np.roll(done, way, axis)[..., None]
	new = ~done & (count[..., 0] > 0)
	picture[new] = (total / np.maximum(count, 1))[new]
	done |= new
picture = np.clip(picture, 0, 1)


def image(name, px):
	img = bpy.data.images.new(name, SIZE, SIZE, alpha=True)
	img.pixels = px.astype(np.float32).ravel()
	return img


img = image("Colors", picture)
img.filepath_raw, img.file_format = os.path.join(UPLOAD, "BB_warsnail_Colors.png"), "PNG"
img.save()

# --- its parts, as the game takes them
bugparts.even.add("Eye")
piece_of = np.array([solids[k][0] for k in owner])
corners = {}
for piece in MESH_IDS:
	mine = np.nonzero(piece_of == piece)[0]
	used, index = np.unique(tris[mine], return_inverse=True)
	bugparts.keep(piece, [V(P[i]) for i in used], index.reshape(-1, 3).tolist())
	corners[piece] = uvs[mine].reshape(-1, 2)
	bugparts.painted[piece] = None, None, COLORS
BARE = {"Body": (150, 66, 26), "Head": GREEN, "Foot": GREEN, "Tail": GREEN, "Eye": (246, 246, 246), "Pupil": (22, 18, 18), "Strap": (190, 126, 48), "Saddle": (120, 76, 34), "Pole": (176, 128, 58), "Banner": RED}  # under the picture; the Body's is its far dot's too
bugparts.root["name"] = "War Snail"
bugparts.molded("Body", "Body", BARE["Body"])
for piece in ("Head", "Foot", "Tail"):
	bugparts.molded("Slime", piece, BARE[piece])
for s in (0, -2 * EYE.x):
	for piece in ("Eye", "Pupil"):
		bugparts.molded(piece, piece, BARE[piece], frame=Matrix.Translation((s, 0, 0)))
beeparts.eye_molds()
bugparts.JOINTED |= {"Right Lower Eyelid", "Left Lower Eyelid"}
for s, side_ in ((1, "Right"), (-1, "Left")):  # half shut over its eyes, as a bee's; they roll down to blink (BugFace)
	bugparts.molded(side_ + " Eyelid", "Eyelid", LID, frame=Matrix.Translation((s * EYE.x, EYE.y, EYE.z)) @ Matrix.Rotation(s * SCOWL, 4, "Z"), scale=(2 * EYE_R / beeparts.EYE,) * 3)
	# The same under them, turned over: slanted up to the middle, tipped down in front off his pupils, and a little smaller, so the upper ones close over them
	low = Matrix.Rotation(-s * SCOWL, 4, "Z") @ Matrix.Rotation(-0.2, 4, "X") @ Matrix.Rotation(math.pi, 4, "Z")
	bugparts.molded(side_ + " Lower Eyelid", "Eyelid", LID, frame=Matrix.Translation((s * EYE.x, EYE.y, EYE.z)) @ low, scale=(1.93 * EYE_R / beeparts.EYE,) * 3)
on = bugparts.group("Shell")
for piece in ("Strap", "Saddle", "Pole", "Banner"):
	bugparts.molded(piece, piece, BARE[piece], on)
if COLORS and all(MESH_IDS.values()):
	with open(GAME, "w", encoding="utf8", newline="\n") as f:
		f.write('<roblox version="4">\n' + bugparts.xml(bugparts.root, MESH_IDS | {"Eyelid": EYELID}) + "</roblox>\n")
	print("wrote", GAME)
else:
	print("War Snail.rbxmx left as it was: the IDs aren't filled in")

to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
meshes, objects = {}, []
seen = picture.copy()  # as the game lays it over the parts' colors
seen[..., :3] = picture[..., :3] * picture[..., 3:] + np.array(RED) / 255 * (1 - picture[..., 3:])
seen[..., 3] = 1
mat = bpy.data.materials.new("Snail")
mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
node.image = image("Colors on red", seen)
node.image.pack()
mat.node_tree.links.new(node.outputs[0], next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0])
mat.node_tree.nodes.active = node
for piece in MESH_IDS:
	me = meshes[piece] = bpy.data.meshes.new(piece)
	me.from_pydata(bugparts.molds[piece][0], [], bugparts.molds[piece][1])
	me.uv_layers.new(name="UVMap").data.foreach_set("uv", corners[piece].astype(np.float32).ravel())
	me.shade_smooth()
	me.set_sharp_from_angle(angle=0.7)
	me.materials.append(mat)
	ob = bpy.data.objects.new(piece, me)
	scene.collection.objects.link(ob)
	ob.matrix_world = to_blender @ Matrix.Rotation(math.pi if piece == "Body" else 0, 4, "Y")  # as bugparts.save has it: the 3D Importer turns an .obj round, and xml turns all but the Body back
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, f"BB_warsnail_{piece}.obj")), export_selected_objects=True, export_materials=False)
	named(file)
	bpy.data.objects.remove(ob)
me = meshes["Eyelid"] = bpy.data.meshes.new("Eyelid")
me.from_pydata(bugparts.molds["Eyelid"][0], [], bugparts.molds["Eyelid"][1])
me.shade_smooth()
me.set_sharp_from_angle(angle=0.7)
plain = bpy.data.materials.new("Lid")
plain.diffuse_color = (*[(c / 255) ** 2.2 for c in LID], 1)
me.materials.append(plain)
for p in bugparts.parts:
	ob = bpy.data.objects.new(p["name"], meshes[p["piece"]])
	scene.collection.objects.link(ob)
	ob.matrix_world = to_blender @ p["cf"] @ Matrix.Diagonal((*[a / b for a, b in zip(p["size"], bugparts.molds[p["piece"]][3])], 1))
	objects.append((p, ob))

# --- the user's four views, and a step of its slither
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_backface_culling, sh.show_specular_highlight = "STUDIO", "TEXTURE", True, False
scene.display.render_aa = "16"
scene.world.color = (0.6, 0.62, 0.66)
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.7
scene.render.resolution_x = scene.render.resolution_y = W = 700
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.ortho_scale = "ORTHO", 6.8
scene.collection.objects.link(cam)
scene.camera = cam


def shot(yaw, pitch=0.0):  # yaw: from the front round to its left
	way = V((-math.sin(yaw) * math.cos(pitch), -math.cos(yaw) * math.cos(pitch) * -1, math.sin(pitch)))
	cam.location = V((0, 0, 2.75)) + way * 30
	cam.rotation_euler = way.to_track_quat("Z", "Y").to_euler()
	scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
	bpy.ops.render.render(write_still=True)
	got = bpy.data.images.load(scene.render.filepath)
	px = np.array(got.pixels[:], dtype=np.float32).reshape(W, W, 4)
	bpy.data.images.remove(got)
	return px


def sheet(name, rows):  # top row first
	px = np.concatenate([np.concatenate(r, 1) for r in rows[::-1]], 0)
	img = bpy.data.images.new(name, px.shape[1], px.shape[0])
	img.pixels = px.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
	img.save()


Q = math.pi / 2
sheet("sheet.png", [[shot(-Q), shot(0), shot(Q)], [shot(math.pi), shot(0.7, 0.3), shot(-2.4, 0.35)]])
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "War Snail.blend"), compress=True)
rest = [ob.matrix_world.copy() for _, ob in objects]
film = []
for i in range(3):  # BugAnim's slither: SLITHER 0.12 studs, SLITHER_WAVE 1.5; the shell rocks SHELL_ROLL 0.04
	step_ = math.tau * i / 3 + 0.4
	for (p, ob), m in zip(objects, rest):
		along = -(EYE.z if p["name"] == "Pupil" or "Eyelid" in p["name"] else p["cf"].translation.z)
		soft = p["name"] in ("Slime", "Eye", "Pupil") or "Eyelid" in p["name"]
		ob.matrix_world = (Matrix.Translation((0.12 * math.sin(step_ - along * 1.5), 0, 0)) if soft else Matrix.Rotation(0.04 * math.sin(step_), 4, "Y")) @ m
	film.append(shot(0.7, 0.3))
sheet("walk.png", [film])
print("built", len(objects), "parts,", {k: len(m[1]) for k, m in bugparts.molds.items() if k in MESH_IDS})
