# Cuts Rafa's one-piece mouse warrior (an .stl) into closed, jointed parts in the Bumblebee's triangle budget, then walks and swings him.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/cut-mouse-warrior.py -- "<mouse warrior 3d model.stl>"
# Writes assets/models/mouse-warrior/: Mouse Warrior.blend and .glb (parts hung from each other, each one's origin at its joint), meshes/<Part>.obj, the pictures and films.
# The .stl is shapes merged together, so sharp creases run where they met: every part grows from a few points on it (SEED) and stops at the creases.
# Blender space: he faces -Y, so his right is -X. Right and Left are his own.
import bmesh, bpy, collections, heapq, math, os, sys
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import walkrig

OUT = os.path.join(walkrig.MODELS, "mouse-warrior")
TARGET = 15968  # the Bumblebee's triangles in the game (docs/big-bugs-plan.md)
DEBUG = os.environ.get('CUTS')
CREASE = 14  # degrees an edge must fold in to hold a part back
ANKLE = 6.0  # height of the cut across the boots: they have no crease there
r = math.radians
# The views the points were picked in: turn, tilt, middle, width, on a 900 px square
VIEWS = {"F": (0, 0, (0, 0, 67), 150), "L": (r(-90), 0, (0, 0, 67), 150), "R": (r(90), 0, (0, 0, 67), 150), "B": (r(180), 0, (0, 0, 67), 150), "D": (0, r(-89), (0, 0, 67), 150),
	"H": (r(-20), r(10), (-55, 0, 55), 45), "H2": (r(-110), r(10), (-55, 0, 55), 45), "FA": (0, 0, (-18, 0, 72), 55), "AB": (r(150), r(5), (25, 10, 40), 70), "LE": (r(-25), r(-15), (-10, 0, 15), 70),
	"SB": (r(200), r(-10), (25, 0, 35), 80), "C1": (r(-60), r(-30), (22, -15, 37), 50), "C2": (r(-150), r(-35), (22, -15, 37), 60), "C5": (r(-60), r(30), (22, -15, 37), 40),
	"W": (r(-30), r(5), (-12, 0, 55), 150), "W2": (r(150), r(5), (-12, 0, 55), 150)}
SEED = {
	"Head": "FA 530 150 FA 515 400 FA 430 480 FA 510 690 FA 510 565 FA 500 520 FA 280 540 FA 830 540 B 530 350 L 400 350 FA 290 205 FA 750 215 FA 570 450 FA 530 330 FA 320 560 FA 365 600",
	"RightEar": "F 240 260 B 650 260 FA 260 110 F 338 250 FA 430 50", "LeftEar": "F 500 260 B 400 260 FA 770 100 FA 610 50",
	"RightBrow": "FA 440 200 FA 480 225", "LeftBrow": "FA 640 200 FA 585 215",
	"RightEye": "FA 290 330 FA 300 400", "LeftEye": "FA 700 400 FA 760 330", "RightPupil": "FA 393 285 FA 393 345", "LeftPupil": "FA 665 285 FA 665 350",
	"RightForearm": "F 145 580 L 515 560 H 560 700 H2 600 500", "RightUpperArm": "F 150 650 H2 350 680 H2 240 500 L 430 630 B 750 560 H2 200 400",
	"RightHand": "H 500 580 H 650 540 H2 690 440", "RightThumb": "H 640 450", "RightFinger1": "H 620 320 H 530 260", "RightFinger2": "H 560 390 H 440 310", "RightFinger3": "H 470 450 H 350 420",
	"Axe": "H 370 590 H 250 640 H 700 330 F 560 380 F 700 330 F 610 350 F 640 345 F 800 200 B 100 200 F 620 150 F 790 345 F 850 330 R 665 200",
	"Shield": "F 520 500 F 650 480 F 680 660 F 530 660 F 610 600 F 610 655 B 190 600 R 430 500 SB 300 450 C1 480 700 C1 520 120 C1 590 250",
	"Tail": "F 780 540 F 815 450 B 200 555 AB 300 340",
	"LeftUpperArm": "AB 430 270 AB 560 350 AB 400 450 B 290 610", "LeftForearm": "AB 400 530 C2 400 455 C5 380 330", "LeftHand": "C1 330 310 C5 330 500",
	"LeftFinger1": "C1 470 240 C1 370 290", "LeftFinger2": "C1 480 310 C1 390 375", "LeftFinger3": "C1 490 390 C1 400 450", "LeftFinger4": "C1 520 470 C1 430 495",
	"Chest": "F 350 630 F 270 590 F 230 560 F 380 570 F 290 550 C2 520 230 LE 260 130 H2 457 395",
	"Hips": "LE 480 200 LE 200 270 LE 600 250 LE 480 350 LE 430 350 LE 560 400 LE 620 350 LE 350 165 LE 800 330 LE 750 300 LE 690 280 LE 150 350 LE 211 337 D 390 440 AB 440 700 C2 620 270 C2 700 370 C2 450 640",
	"RightThigh": "LE 310 380", "LeftThigh": "LE 700 420 C2 580 450",
	"RightShin": "LE 310 440 LE 370 480", "LeftShin": "LE 690 470 LE 690 510 C2 570 590", "RightFoot": "LE 330 590 F 300 830", "LeftFoot": "LE 750 580 LE 750 620",
	"Cloak": "FA 300 600 FA 450 720 FA 650 700 FA 250 700 FA 700 740 B 540 490 B 540 445 B 420 415 B 660 410 F 205 400 F 200 430 B 420 600 B 650 600 B 560 590 F 170 720 D 300 590 H2 365 180 H2 440 200 AB 520 110 AB 540 160 H2 330 300 H2 250 330",
}
PARENT = {"Hips": None, "Chest": "Hips", "Cloak": "Chest", "Head": "Chest", "Tail": "Hips", "Axe": "RightHand", "Shield": "LeftForearm"}
for s in ("Right", "Left"):
	PARENT |= {s + a: b if b in ("Head", "Chest", "Hips") else s + b for a, b in (("Ear", "Head"), ("Brow", "Head"), ("Eye", "Head"), ("Pupil", "Eye"), ("UpperArm", "Chest"), ("Forearm", "UpperArm"), ("Hand", "Forearm"),
		("Thigh", "Hips"), ("Shin", "Thigh"), ("Foot", "Shin"))}
	PARENT |= {n: s + "Hand" for n in SEED if n.startswith((s + "Finger", s + "Thumb"))}
# How far a cut end bulges out into its neighbor, in radii of the cut, so a joint shows no gap as it bends; below 0: hollow. Else flat.
BULGE = {("Head", "Cloak"): 0.6, ("Forearm", "UpperArm"): 0.7, ("Hand", "Forearm"): 0.6, ("Thigh", "Hips"): 0.8, ("Thigh", "Shin"): 0.45,
	("Shin", "Thigh"): 0.4, ("Shin", "Foot"): 0.6, ("Foot", "Shin"): 0.6, ("Ear", "Head"): 0.2, ("Head", "Eye"): -0.6, ("Chest", "Hips"): 0.3, ("Finger", "Hand"): 0.4, ("Thumb", "Hand"): 0.4}
FUR, ARMOR, LEATHER, CLOTH, SKIN = (0.86, 0.68, 0.16), (0.36, 0.36, 0.39), (0.32, 0.16, 0.10), (0.25, 0.11, 0.08), (0.90, 0.52, 0.36)  # after docs/img/rodents/mouse-axeman.png
COLOR = {"Head": FUR, "Ear": SKIN, "Brow": (0.1, 0.08, 0.07), "Eye": (0.95, 0.94, 0.9), "Pupil": (0.13, 0.06, 0.04), "UpperArm": FUR, "Forearm": LEATHER, "Hand": SKIN, "Thumb": SKIN, "Finger": SKIN, "Axe": (0.55, 0.57, 0.6),
	"Shield": (0.88, 0.42, 0.12), "Tail": SKIN, "Chest": ARMOR, "Hips": ARMOR, "Thigh": FUR, "Shin": LEATHER, "Foot": LEATHER, "Cloak": CLOTH}
kind = lambda n: n.removeprefix("Right").removeprefix("Left").rstrip("0123456789")


def camera(v):
	az, el, c, s = VIEWS[v]
	d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
	return d, d.to_track_quat("Z", "Y"), Vector(c), s


def read(path):  # its verts, triangles, and edges: the two triangles, the two verts and how it folds (below 0: in)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.wm.stl_import(filepath=path)
	bm = bmesh.new()
	bm.from_mesh(bpy.context.object.data)
	assert all(len(e.link_faces) == 2 for e in bm.edges), "the .stl isn't closed"
	return (np.array([v.co for v in bm.verts]), np.array([[v.index for v in f.verts] for f in bm.faces]),
		[(e.link_faces[0].index, e.link_faces[1].index, e.verts[0].index, e.verts[1].index, math.degrees(e.calc_face_angle_signed(0))) for e in bm.edges])


def share_out(V, F, E):  # each triangle's part: the one with the easiest way to it from its points
	C, tree = V[F].mean(1), BVHTree.FromPolygons(V.tolist(), F.tolist())
	near, part, queue = np.full(len(F), np.inf), np.full(len(F), -1), []
	for k, (name, points) in enumerate(SEED.items()):
		t = points.split()
		for v, x, y in zip(t[::3], t[1::3], t[2::3]):
			d, q, c, s = camera(v)
			i = tree.ray_cast(c + q @ Vector(((float(x) - 450) / 900 * s, (450 - float(y)) / 900 * s, 0)) + d * 500, -d)[2]
			assert i is not None and part[i] in (-1, k), (name, v, x, y, "misses him, or is another part's")
			near[i], part[i] = 0, k
			heapq.heappush(queue, (0.0, i))
	beside = [[] for _ in F]
	for a, b, _, _, fold in E:
		cost = 0.15 * np.linalg.norm(C[a] - C[b]) + max(0, -CREASE - fold)
		beside[a].append((b, cost))
		beside[b].append((a, cost))
	done = set()
	while queue:
		d, i = heapq.heappop(queue)
		if i in done:
			continue
		done.add(i)
		for j, c in beside[i]:
			if d + c < near[j]:
				near[j], part[j] = d + c, part[i]
				heapq.heappush(queue, (d + c, j))
	names = list(SEED)
	for s in ("Right", "Left"):
		shin, foot = names.index(s + "Shin"), names.index(s + "Foot")
		boot = (part == shin) | (part == foot)
		part[boot] = np.where(C[boot, 2] > ANKLE, shin, foot)
	return part


def smooth_cuts(V, F, E, part):  # evens the cut lines where no crease guides them
	beside, soft = collections.defaultdict(set), set()
	for a, b, u, v, fold in E:
		if part[a] != part[b]:
			beside[u].add(v)
			beside[v].add(u)
			if fold > -CREASE:
				soft |= {u, v}
	for _ in range(12):
		V = V.copy() if _ == 0 else V
		new = {v: V[v] * 0.5 + np.mean([V[u] for u in beside[v]], axis=0) * 0.5 for v in soft if len(beside[v]) == 2}
		for v, at in new.items():
			V[v] = at
	return V


def piece(name, V, F, part, names):  # one part's own closed mesh, and where it was cut: neighbor -> the cut's middle, its way out and its radius
	k = names.index(name)
	own = np.flatnonzero(part == k)
	verts, faces, at = [], [], {}
	around = collections.defaultdict(list)
	for f in own:
		for v in F[f]:
			around[v].append(f)
	edges = {(int(F[f][i]), int(F[f][(i + 1) % 3])): f for f in own for i in range(3)}
	for v, fs in around.items():  # a vert where two bits of the part only touch becomes two
		left = set(fs)
		while left:
			fan, new = [left.pop()], len(verts)
			verts.append(V[v])
			while fan:
				f = fan.pop()
				at[f, int(v)] = new
				for i in range(3):
					e = (int(F[f][i]), int(F[f][(i + 1) % 3]))
					g = edges.get(e[::-1]) if v in e else None
					if g in left:
						left.discard(g)
						fan.append(g)
	follow, across = {}, {}
	for f in own:
		faces.append([at[f, int(v)] for v in F[f]])
		for i in range(3):
			a, b = int(F[f][i]), int(F[f][(i + 1) % 3])
			if (b, a) not in edges:
				follow[at[f, b]] = at[f, a]  # the way round that closes it
				across[at[f, b]] = names[part[ALL[b, a]]]
	cuts = collections.defaultdict(list)
	while follow:
		loop = [next(iter(follow))]
		while (n := follow.pop(loop[-1])) != loop[0]:
			loop.append(n)
		P = np.array([verts[i] for i in loop])
		mid = P.mean(0)
		out = np.cross(P - mid, np.roll(P, -1, 0) - mid).sum(0)
		out /= max(np.linalg.norm(out), 1e-9)
		wide = np.linalg.norm(P - mid, axis=1).mean()
		to = collections.Counter(across[i] for i in loop).most_common(1)[0][0]
		if DEBUG and len(loop) > 12:
			print(name, len(loop), 'round', mid.round(1), 'out', out.round(2), 'wide', wide.round(1), dict(collections.Counter(across[i] for i in loop)))
		cuts[to].append((len(loop), Vector(mid), Vector(out), wide))
		bulge = BULGE.get((kind(name), kind(to)), 0) if len(loop) > 12 else 0
		rings, last = (4 if bulge else 2), loop
		for i in range(1, rings):
			t = i / rings * math.pi / 2
			shrink, off = (math.cos(t) * 0.88, math.sin(t) * bulge * wide) if bulge else (1 - i / rings, 0)
			ring = list(range(len(verts), len(verts) + len(loop)))
			verts.extend(mid + (P - mid) * shrink + out * off)
			for j in range(len(loop)):
				m = (j + 1) % len(loop)
				faces += [[last[j], last[m], ring[m]], [last[j], ring[m], ring[j]]]
			last = ring
		verts.append(mid + out * bulge * wide)
		faces += [[last[j], last[(j + 1) % len(loop)], len(verts) - 1] for j in range(len(loop))]
	return verts, faces, {n: max(c)[1:] if len(c) == 1 else max(c, key=lambda x: x[0])[1:] for n, c in cuts.items()}


def tube(path, radii, around=16):  # a closed rod along the points
	verts, faces = [], []
	for i, (p, w) in enumerate(zip(path, radii)):
		d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
		q = d.to_track_quat("Z", "Y")
		verts += [p + q @ Vector((math.cos(j * math.tau / around) * w, math.sin(j * math.tau / around) * w, 0)) for j in range(around)]
	for i in range(len(path) - 1):
		for j in range(around):
			a, b = i * around + j, i * around + (j + 1) % around
			faces += [[a, b, b + around], [a, b + around, a + around]]
	n = len(verts)
	verts += [path[0], path[-1]]
	faces += [[n, (j + 1) % around, j] for j in range(around)] + [[n + 1, n - around + j, n - around + (j + 1) % around] for j in range(around)]
	return verts, faces


def add(mesh, more):
	n = len(mesh[0])
	mesh[0].extend(more[0])
	mesh[1].extend([[i + n for i in f] for f in more[1]])


def ball_fit(P):  # the middle and radius of the ball the points lie on
	x = np.linalg.lstsq(np.c_[2 * P, np.ones(len(P))], (P ** 2).sum(1), rcond=None)[0]
	return x[:3], math.sqrt(x[3] + x[:3] @ x[:3])


def ball(mid, radius, around=24, along=14):
	path = [Vector(mid) + Vector((0, 0, -radius * math.cos(i * math.pi / along))) for i in range(1, along)]
	v, f = tube(path, [radius * math.sin(i * math.pi / along) for i in range(1, along)], around)
	v[-2], v[-1] = Vector(mid) - Vector((0, 0, radius)), Vector(mid) + Vector((0, 0, radius))
	return v, f


V, F, E = read(sys.argv[-1])
part, names = share_out(V, F, E), list(SEED)
ALL = {(int(f[i]), int(f[(i + 1) % 3])): n for n, f in enumerate(F) for i in range(3)}
V = smooth_cuts(V, F, E, part)
mesh, cut = {}, {}
for n in names:
	v, f, cut[n] = piece(n, V, F, part, names)
	mesh[n] = [list(v), f]
def at(a, b):  # the middle of the line two parts meet along
	i, j = names.index(a), names.index(b)
	line = [(V[u] + V[v]) / 2 for f, g, u, v, _ in E if {part[f], part[g]} == {i, j}]
	if line:
		return Vector(np.mean(line, axis=0))
	own, mid = V[F[part == i]].reshape(-1, 3), V[F[part == j]].reshape(-1, 3).mean(0)  # they don't touch (a finger between two others): a's nearest point
	return Vector(own[np.linalg.norm(own - mid, axis=1).argmin()])


# what the merging had swallowed
for s in ("Right", "Left"):
	mid, radius = ball_fit(V[np.unique(F[part == names.index(s + "Eye")])])
	print(s, "eye: a ball of", round(radius, 2), "off by", np.abs(np.linalg.norm(V[np.unique(F[part == names.index(s + "Eye")])] - mid, axis=1) - radius).max().round(2))
	mesh[s + "Eye"] = [*map(list, ball(mid, radius))]
	cut[s + "Eye"]["middle"] = (Vector(mid),)
axe = V[np.unique(F[part == names.index("Axe")])]
grip = [at("Axe", "RightHand"), Vector(axe[(axe[:, 0] > 32) & (axe[:, 0] < 38) & (axe[:, 2] < 95)].mean(0))]
way = (grip[1] - grip[0]).normalized()
wide = np.median([(Vector(p) - grip[1]).cross(way).length for p in axe[(axe[:, 0] > 30) & (axe[:, 0] < 40) & (axe[:, 2] < 95)]])
v, f = mesh["Axe"]  # its handle was two rods out of line, hidden by his shoulder: the one in his hand gives way to a straight one
far = [i for i, p in enumerate(v) if p[0] > -10]
new = {i: k for k, i in enumerate(far)}
mesh["Axe"] = [[v[i] for i in far], [[new[i] for i in t] for t in f if all(i in new for i in t)]]
butt = grip[0] + way * ((-74 - grip[0].x) / way.x)
add(mesh["Axe"], tube([butt, butt + way * 0.6, grip[1]], [wide * 0.8, wide * 0.96, wide * 0.96]))
_, root, out, wide = max(((n, *c) for n, c in cut["Tail"].items()), key=lambda c: c[3])
rump = Vector((-6, 6, 30))
bend = root + out * 14
add(mesh["Tail"], tube([(root - out * 2) * (1 - t) ** 2 + bend * 2 * t * (1 - t) + rump * t * t for t in np.linspace(0, 1, 7)], [wide * (0.8 + 0.3 * t) for t in np.linspace(0, 1, 7)]))

# where each part turns
SHOULDER = {"Right": Vector((-40, 3, 55)), "Left": Vector((8, 3, 55))}
JOINT = {"Hips": at("Chest", "Hips"), "Chest": at("Chest", "Hips"), "Cloak": at("Head", "Cloak"), "Head": at("Head", "Cloak"), "Tail": rump, "Axe": at("RightHand", "RightFinger2"), "Shield": at("LeftForearm", "LeftHand")}
JOINT["Axe"] = grip[0] + way * (at("RightHand", "RightForearm") - grip[0]).dot(way)
for s in ("Right", "Left"):
	JOINT[s + "UpperArm"] = SHOULDER[s]
	mid, out, wide = cut[s + "Thigh"]["Hips"]
	JOINT |= {s + "Thigh": mid + out * wide * 0.3, s + "Forearm": at(s + "Forearm", s + "UpperArm"), s + "Hand": at(s + "Hand", s + "Forearm"), s + "Shin": at(s + "Shin", s + "Thigh"), s + "Foot": at(s + "Foot", s + "Shin"),
		s + "Ear": at(s + "Ear", "Head"), s + "Brow": at(s + "Brow", "Head"), s + "Eye": cut[s + "Eye"]["middle"][0], s + "Pupil": cut[s + "Eye"]["middle"][0]}
for n in names:
	if kind(n) in ("Finger", "Thumb"):
		JOINT[n] = at(n, ("Right" if n.startswith("Right") else "Left") + "Hand")

for s in ("Right", "Left"):  # the arms' cuts run into the body's, so balls fill their joints
	for n, at_, size in (("UpperArm", SHOULDER[s], 9), ("UpperArm", JOINT[s + "Forearm"], 6), ("Forearm", JOINT[s + "Forearm"], 6.5)):
		add(mesh[s + n], ball(at_, size, 16, 9))
v, f = ball((0, 0, 0), 1)
add(mesh["Chest"], ([Vector((p.x * 23, p.y * 15, p.z * 19)) + Vector((-17, -2, 47)) for p in v], f))  # his back and sides, under the cloak and arms

# all in one mesh, so the triangles go where the shape needs them
verts, faces, whose = [], [], []
for k, n in enumerate(names):
	whose += [k] * len(mesh[n][1])
	faces += [[i + len(verts) for i in f] for f in mesh[n][1]]
	verts += [tuple(v) for v in mesh[n][0]]
me = bpy.data.meshes.new("All")
me.from_pydata(verts, [], faces)
me.attributes.new("whose", "INT", "FACE").data.foreach_set("value", whose)
whole = bpy.data.objects.new("All", me)
bpy.context.scene.collection.objects.link(whole)
m = whole.modifiers.new("Fewer", "DECIMATE")
m.ratio = TARGET / len(faces)
small = whole.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
whose = np.zeros(len(small.polygons), int)
small.attributes["whose"].data.foreach_get("value", whose)
points, tris = [v.co.copy() for v in small.vertices], [list(p.vertices) for p in small.polygons]
tree = BVHTree.FromPolygons(points, tris)
off = np.sort([tree.find_nearest(V[i])[3] for i in np.unique(F[(part != names.index("Axe")) | (V[F].mean(1)[:, 0] > 0)])[::7]])  # but for the new handle
print("off the .stl by", off.mean().round(2), "on average,", off[int(len(off) * 0.99)].round(2), "at 99%,", off[-1].round(2), "at most, of 150 wide")
assert off[int(len(off) * 0.99)] < 1, "he keeps his shape"
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
obs, total = {}, 0
os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)
for k, n in enumerate(names):
	fs = [tris[i] for i in np.flatnonzero(whose == k)]
	used = {v: i for i, v in enumerate(sorted({v for f in fs for v in f}))}
	me = bpy.data.meshes.new(n)
	me.from_pydata([points[v] - JOINT[n] for v in used], [], [[used[v] for v in f] for f in fs])
	bm = bmesh.new()
	bm.from_mesh(me)
	assert all(len(e.link_faces) == 2 for e in bm.edges), (n, "isn't closed")
	assert bm.calc_volume(signed=True) > 0, (n, "is inside out")
	bm.free()
	me.shade_smooth()
	me.set_sharp_from_angle(angle=r(40))
	mat = bpy.data.materials.new(n)
	mat.diffuse_color = (*[c ** 2.2 for c in COLOR[kind(n)]], 1)
	mat.use_nodes = True
	next(x for x in mat.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs[0].default_value = mat.diffuse_color
	me.materials.append(mat)
	ob = obs[n] = bpy.data.objects.new(n, me)
	scene.collection.objects.link(ob)
	total += len(fs)
	print("%-14s %5d triangles, joint %s" % (n, len(fs), tuple(round(c, 1) for c in JOINT[n])))
	ob.select_set(True)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.wm.obj_export(filepath=os.path.join(OUT, "meshes", n + ".obj"), export_selected_objects=True, export_materials=False)
	ob.select_set(False)
assert set(obs) == set(PARENT) == set(JOINT) and total <= TARGET, (total, set(obs) ^ set(PARENT))
for n, ob in obs.items():
	ob.rotation_mode = "QUATERNION"
	ob.parent = obs.get(PARENT[n])
	ob.location = JOINT[n] - (JOINT[PARENT[n]] if PARENT[n] else Vector())
print("cut into", len(obs), "parts,", total, "triangles")

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Mouse Warrior.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "Mouse Warrior.glb"), export_animations=False)
