# Builds the first rodents after Rafa's sketches (docs/img/rodents/), in soft fur of their own (the Guard in the bees'): the Bunny, and the Mouse in three styles. Then two rats of our own, the Courier and the Bruiser: their builds and poses from two film stills, nothing else of them.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-rodents.py -- bunny|guard|ranger|scout|courier|bruiser
#   ->  assets/models/bunny/, mouse-guard/, mouse-ranger/, mouse-scout/, rat-courier/ or rat-bruiser/: meshes/<piece>.obj, <Name>.blend, sheet.png (front, left, three-quarter, back), bare.png (without
#       what they hold), <Name>.rbxmx (the game's: empty paws, arms at their sides. Once its MESH_IDS are filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
import math, os, random, sys
import numpy as np
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import EYE, eye_molds, eyes, grow, leg_fur, triangles
from bugparts import MODELS, SHARED_IDS, Matrix, V, ball, blend, cut, egg, group, hang, keep, limb, line, mold, molded, painted, parts, rbxmx, root, save, slab, soft, sphere, stick, true

WHO = sys.argv[-1]
SHARED = {"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646", "Limb": ""}  # Round and Eyelid are the bees', already uploaded (build-bumblebee.py); Limb is all the rodents' arms and legs
TUFTED = WHO == "guard"  # he alone wears the bees' fur and has dots for eyes (Rafa)
if TUFTED:
	SHARED = {"Round": SHARED["Round"], "LegFur": "rbxassetid://107500725635924", "LegStripe": "rbxassetid://93380448587076"}
MESH_IDS = {
	"bunny": {"Body": "", "Head": "", "Ear": "", "EarInner": "", "Tail": "", "Boot": "", "Mouth": "", "Scarf": "", "Kerchief": "", "Strap": "", "Belt": "", "Box": ""},
	"guard": {"Body": "", "Head": "", "RightEar": "", "LeftEar": "", "RightEarInner": "", "LeftEarInner": "", "Tail": "", "Mouth": "", "Cape": "", "Collar": ""},
	"ranger": {"Body": "", "Head": "", "Ear": "", "Tail": "", "Mouth": "", "Robe": "", "Poncho": "", "Hood": "", "Cowl0": "", "Cowl1": "", "Basket": "", "BasketRim": "", "Box": ""},
	"scout": {"Body": "", "Head": "", "HeadPale": "", "Ear": "", "EarInner": "", "Tail": "", "Nose": "", "Whiskers": "", "Tunic": "", "Cloak": "", "Cowl0": "", "Cowl1": "", "HoodDown": ""},
	"courier": {"Body": "", "Belly": "", "Head": "", "Nose": "", "Ear": "", "EarInner": "", "Tail": "", "Whiskers": "", "Scarf0": "", "Scarf1": "", "ScarfEnd": "", "Strap": "", "Satchel": "", "Flap": "", "Letters": ""},
	"bruiser": {"Body": "", "Belly": "", "Head": "", "Nose": "", "Ear": "", "EarInner": "", "Tail": "", "Whiskers": "", "Belt": "", "Buckle": "", "Strap": "", "Lid": "", "LidGaps": "", "LidBars": ""}}[WHO]
BLACK, WHITE, PINK = (18, 15, 18), (245, 242, 235), (222, 158, 146)
WOOD, LEATHER, DARK, STEEL, BRASS = (112, 76, 46), (104, 66, 40), (52, 38, 30), (178, 184, 192), (196, 154, 70)
ARCH = 0.45  # how far their eyelids tip back: straight across, they looked tired (Rafa)
arms = []  # what's drawn in their paws, or on the arms that hold it: the game's model has neither (see finish)


def wield(it):
	arms.append(it)
	return it


# --- shapes
def tube(pts, radii, sides=6, closed=False):  # a round rod through pts
	pts, verts, faces, side = [V(p) for p in pts], [], [], V((0.3, 0.9, 0.2))
	n = len(pts)
	for i, p in enumerate(pts):
		along = (pts[(i + 1) % n if closed else min(i + 1, n - 1)] - pts[i - 1 if closed else max(i - 1, 0)]).normalized()
		side = (side - along * side.dot(along)).normalized()
		verts += [p + (side * math.cos(a) + along.cross(side) * math.sin(a)) * radii[i] for a in (k * math.tau / sides for k in range(sides))]
	for i in range(n if closed else n - 1):
		j = (i + 1) % n
		faces += [[i * sides + k, i * sides + (k + 1) % sides, j * sides + (k + 1) % sides, j * sides + k] for k in range(sides)]
	if not closed:
		faces += [list(range(sides)), list(range(len(verts) - sides, len(verts)))]
	return verts, faces


def smooth(pts, n):  # n points along a smooth curve through pts
	t = range(len(pts))
	return [V([float(line([(i, p[k]) for i, p in zip(t, pts)], u)) for k in range(3)]) for u in np.linspace(0, len(pts) - 1, n)]


def sheet(name, at, across, down, thick):  # cloth: at(u, v) is a point on it, u and v from 0 to 1
	w = across + 1
	grid = [[V(at(u / across, v / down)) for u in range(w)] for v in range(down + 1)]
	front, back = [], []
	for v in range(down + 1):
		for u in range(w):
			a = grid[v][min(u + 1, across)] - grid[v][max(u - 1, 0)]
			b = grid[min(v + 1, down)][u] - grid[max(v - 1, 0)][u]
			out = a.cross(b).normalized() * thick / 2
			front.append(grid[v][u] + out)
			back.append(grid[v][u] - out)
	n = len(front)
	faces = [[o + v * w + u, o + v * w + u + 1, o + v * w + u + w + 1, o + v * w + u + w] for o in (0, n) for v in range(down) for u in range(across)]
	rim = list(range(w)) + [v * w + across for v in range(1, down + 1)] + [down * w + u for u in range(across - 1, -1, -1)] + [v * w for v in range(down - 1, 0, -1)]
	cut(name, front + back, faces + [[a, b, b + n, a + n] for a, b in zip(rim, rim[1:] + rim[:1])], math.inf)


def plate(name, outline, thick, edge=()):  # a flat shape in x and y; the corners in edge are ground down thin
	n = len(outline)
	verts = [V((x, y, s * thick / 2 * (0.12 if i in edge else 1))) for s in (1, -1) for i, (x, y) in enumerate(outline)]
	cut(name, verts, [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], math.inf)


def boxes(name, items):  # boxes in one mesh: (middle, size) each
	verts, faces = [], []
	for at, size in items:
		n = len(verts)
		verts += [V([c + s * d / 2 for c, s, d in zip(at, corner, size)]) for corner in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
		faces += [[n + i for i in f] for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7))]
	cut(name, verts, faces, math.inf)


def skin(piece):  # a piece's surface, to find points on. Take it before coat(), or it finds the fur
	return BVHTree.FromPolygons(*triangles(piece))


def on(tree, start, way):  # where a line from start hits the surface, and which way that faces
	at, out, _, _ = tree.ray_cast(V(start), V(way).normalized())
	assert at, ("missed", start, way)
	return at, out if out.dot(V(way)) < 0 else -out


def facing(at, out):  # the frame at a point whose -Z looks out
	z = -V(out).normalized()
	x = V((0, 1, 0)).cross(z).normalized()
	return Matrix.Translation(at) @ Matrix((x, z.cross(x), z)).transposed().to_4x4()


def wrap(name, tree, middle, axis, profile, around=28):  # a band round the body: profile is its section, (off the skin, along the axis) each
	axis, middle = V(axis).normalized(), V(middle)
	a = axis.cross(V((0, 0, 1))).normalized()
	verts, n = [], len(profile)
	for i in range(around):
		way = a * math.cos(i * math.tau / around) + axis.cross(a) * math.sin(i * math.tau / around)
		at = on(tree, middle + way * 5, -way)[0]
		verts += [at + way * o + axis * h for o, h in profile]
	cut(name, verts, [[i * n + k, i * n + (k + 1) % n, (i + 1) % around * n + (k + 1) % n, (i + 1) % around * n + k] for i in range(around) for k in range(n)], math.inf)


def fold(out, r, tall):  # a rounded section for wrap()
	return [(out + r * math.cos(t), tall * math.sin(t)) for t in (i * math.tau / 8 for i in range(8))]


def strap(wide, off=0.1, thick=0.06):
	return [(off, -wide / 2), (off + thick, -wide / 2), (off + thick, wide / 2), (off, wide / 2)]


# --- fur and limbs
LOW = 0.035  # how far a lock's point stands off the skin. The bees' tufts stand off 0.12 and more, too spiky for these (Rafa)


def coat(piece, apart, style, seed=1):  # soft fur in a piece's own mesh: short locks lying along the skin. style(p): None to leave it bare, else the way to comb it, its length and how far its point stands off
	rng = random.Random(seed)
	verts, tris = triangles(piece)
	tree = BVHTree.FromPolygons(verts, tris)
	lit = [V((0, 0, 0)) for _ in verts]
	for t in tris:
		a, b, c = (verts[i] for i in t)
		for i in t:
			lit[i] += (b - a).cross(c - a)
	lit = [n.normalized() for n in lit]
	vs, fs, light, roots = list(verts), [list(t) for t in tris], list(lit), []
	for a, b, c in rng.choices(tris, [(verts[b] - verts[a]).cross(verts[c] - verts[a]).length for a, b, c in tris], k=12000):
		a, b, c = verts[a], verts[b], verts[c]
		u, v = sorted((rng.random(), rng.random()))
		p = a * u + b * (v - u) + c * (1 - v)
		how = style(p)
		if not how or any((p - q).length < apart for q in roots):
			continue
		roots.append(p)
		comb, long, lift = how
		out = (b - a).cross(c - a).normalized()
		comb = (comb - out * comb.dot(out)).normalized()
		comb = (comb + out.cross(comb) * rng.uniform(-0.3, 0.3)).normalized()
		side, long, n = out.cross(comb) * apart * rng.uniform(0.65, 0.85), long * rng.uniform(0.8, 1.2), len(vs)
		mid, way = p + comb * long * 0.3, side.normalized()
		# each: where, how high, and how far its light leans from the skin's: little, so the locks melt into each other
		for at, high, lean in ((p - comb * long * 0.35, -0.015, V()), (mid + side, 0.0, way * 0.3), (mid, 0.5 * lift + 0.01, V()), (mid - side, 0.0, way * -0.3), (p + comb * long, lift, comb * 0.35)):
			skin_at, _, face, _ = tree.find_nearest(at)  # so a lock bends with the body
			vs.append(skin_at + out * high)
			light.append((barycentric_transform(skin_at, *(verts[i] for i in tris[face]), *(lit[i] for i in tris[face])).normalized() + lean).normalized())
		fs += [[n + i for i in f] for f in ((0, 2, 1), (0, 3, 2), (1, 2, 4), (2, 3, 4), (1, 4, 3))]
		a, b, c = (vs[i] for i in fs[-5])
		assert (b - a).cross(c - a).dot(out) > 0, "a lock's top faces out, or Roblox hides it"
	assert roots, (piece, "has no fur")
	print("locks", piece, len(roots))
	keep(piece, vs, fs)
	soft[piece] = light


def tufts(piece, apart, style):  # the bees' fur, in a piece's own mesh. style(p): None to leave it bare, else the way to comb it and its length
	verts, tris = triangles(piece)
	fur = (list(verts), [list(t) for t in tris])
	grow(piece, apart, lambda p: (how := style(p)) and (fur, *how))
	keep(piece, *fur)


def furry(name, a, b, width, color, parent):  # a rod in fur, from a to b
	if TUFTED:
		rod = stick(name, a, b, width, color, parent)
		for it, piece in (("Fur", "LegFur"), ("Stripe", "LegStripe")):
			molded(it, piece, color, rod, hang(a, b), (width * 1.67, (b - a).length / 0.87, width * 1.67))
		return rod
	rod = stick(name, a, b, width * 0.9, color, parent)
	molded("Fur", "Limb", color, rod, hang(a, b), (width, (b - a).length, width))
	return rod


def arm(side, shoulder, at, axis, hint, r, size, paw, long, width, fur):  # it holds a shaft, r thick, at at, reaching it from about hint. Its elbow is out to the side and back; long: each half
	s = 1 if side == "Right" else -1
	axis = V(axis).normalized()
	back = V(hint) - V(at)
	back = (back - axis * back.dot(axis)).normalized()
	shoulder, wrist = V(shoulder), V(at) + back * (r + size * 0.42)
	d = wrist - shoulder
	assert d.length < 2 * long, (side, "arm can't reach", d.length)
	pole = V((s * 1.0, -0.5, 0.7))
	pole = (pole - d * pole.dot(d) / d.length_squared).normalized()
	elbow = (shoulder + wrist) / 2 + pole * math.sqrt(long ** 2 - d.length_squared / 4)
	assert (elbow - shoulder).cross(wrist - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	g = group(side + "Arm")
	ball("Shoulder", shoulder, width * (1.25 if TUFTED else 1.05), fur, furry("WeaponArm" if s > 0 else "Arm", shoulder, elbow, width, fur, g))
	it = furry("WeaponForearm" if s > 0 else "Forearm", elbow, wrist, width * 0.92, fur, g)
	ball("Elbow", elbow, width * (1.1 if TUFTED else 1), fur, it)
	# the paw: its palm on the wrist's side of the shaft, three fingers over the front and a thumb
	over = axis.cross(back)
	turn = Matrix((axis, over, axis.cross(over))).transposed().to_4x4()
	ball("Hand", at + back * (r + size * 0.24), V((size * 0.95, size * 0.85, size * 0.62)), paw, it, turn, "Round")
	for i in (-1, 0, 1):
		ball("Finger", at + axis * i * size * 0.3 - back * (r + size * 0.02) + over * size * 0.1, V((size * 0.34, size * 0.66, size * 0.34)), paw, it, turn, "Round")
	ball("Finger", at + axis * size * 0.32 + over * -(r + size * 0.2) + back * size * 0.1, V((size * 0.32, size * 0.34, size * 0.5)), paw, it, turn, "Round")
	return wrist, elbow, g["kids"][0], it


def at_side(side, shoulder, way):  # for arm(): a right arm at its side, its paw way from its shoulder; a left one mirrored
	flip = lambda v: V((v[0] if side == "Right" else -v[0], v[1], v[2]))
	a = flip(shoulder)
	return a, a + flip(way), (0, 0.2, -1), a + V((0, -0.3, 0)), 0.05


def lid(fur):  # a shade darker than the fur, as the bugs'
	return tuple(int(c * 0.72) for c in fur)


def by_eye(p, middle, apart, size):  # under an eye, where fur would poke through it
	return (V((abs(p.x), p.y, p.z)) - middle - V((apart, 0, 0))).length < EYE / 2 * size + 0.05


def legs(hip, knee, ankle, width, fur):
	for s, side in ((1, "Right"), (-1, "Left")):
		a, b, c = (V((s * x, y, z)) for x, y, z in (hip, knee, ankle))
		g = group(side + "Leg")
		furry("Leg", a, b, width, fur, g)
		ball("Knee", b, width * (1.05 if TUFTED else 1), fur, furry("Shin", b, c, width * 0.95, fur, g))
		yield s, g, c


def moved(it, k, a, b):  # it and all on it, k times the size, its point a going to b
	it["cf"] = Matrix.Translation(V(b) + (it["cf"].translation - V(a)) * k) @ it["cf"].to_3x3().to_4x4()
	it["size"] = it["size"] * k
	if "joint" in it:
		it["joint"] = it["joint"] * k
	for kid in it["kids"]:
		moved(kid, k, a, b)


def mouse_feet(fur, hip=(0.4, 0.85, 0.05), knee=(0.43, 0.52, -0.06), ankle=(0.44, 0.17, 0.06), k=1):  # thin legs on three round toes
	for s, g, ankle in legs(hip, knee, ankle, 0.21 * k, fur):
		turn = Matrix.Rotation(s * -0.2, 4, "Y")
		at = V((ankle.x, 0, ankle.z - 0.12 * k))
		foot = ball("Foot", at + V((0, 0.1, 0)) * k, V((0.34, 0.2, 0.46)) * k, PINK, g, turn, "Round")
		for i in (-1, 0, 1):
			ball("Toe", at + turn @ V((i * 0.15, 0.1, -0.2 + 0.05 * abs(i))) * k, V((0.19, 0.2, 0.26)) * k, PINK, foot, turn, "Round")


def finish(name, counts, tall, walk, reach):  # the sheet as sketched, then the game's model: Gear puts a weapon in its paw, so it stands with its arms at its sides, its paws closed. reach(side): that arm
	ids = MESH_IDS | SHARED
	save(name, counts, tall, ids, walk, arms)
	drop = [g for g in root["kids"] if g["name"] in ("RightArm", "LeftArm")]
	assert len(drop) == 2
	root["kids"] = [k for k in root["kids"] if not any(k is g for g in drop)]
	for side in ("Right", "Left"):
		reach(side)
	rbxmx(os.path.join(MODELS, name.lower().replace(" ", "-")), name, SHARED_IDS | ids, walk)


def cone(rows, low):  # rows: (height, half width, half depth), bottom to top; low(z): its hem
	def f(p, step):
		x, y, z = p
		wide, deep = line([r[:2] for r in rows], y), line([(r[0], r[2]) for r in rows], y)
		fold = 1 + 0.02 * np.cos(np.arctan2(x, z) * 12) * np.clip(1.6 - y, 0, 1)
		d = true((np.sqrt((x / wide) ** 2 + ((z - 0.08) / deep) ** 2) / fold - 1) * np.minimum(wide, deep), step)
		return np.maximum(d, np.maximum(low(z) - y, y - rows[-1][0]))
	return f


def drawn(face, lines, r):  # the Mouth: lines on his face, each its points (x, y)
	verts, faces = [], []
	for pts in lines:
		vs, fs = tube([on(face, (x, y, -3), (0, 0, 1))[0] + V((0, 0, -0.012)) for x, y in pts], [r] * len(pts), 4)
		faces += [[len(verts) + i for i in f] for f in fs]
		verts += vs
	cut("Mouth", verts, faces, math.inf)


def cross(tree, start, way, parent=root, size=0.13):  # a stitch in the cloth
	at, out = on(tree, start, way)
	f = facing(at + out * 0.01, out)
	for t in (1, -1):
		stick("Stitch", f @ V((-size / 2, -t * size / 2, 0)), f @ V((size / 2, t * size / 2, 0)), 0.03, DARK, parent)


if TUFTED:
	leg_fur()
	sphere("Round", 12, 8)
else:
	eye_molds()  # the bugs' own eyes (Rafa), and the Round ball
	mold("Limb", (-0.8, -1.8, -0.8), (0.8, 0.8, 0.8), 0.06, lambda p, step: np.maximum(np.sqrt(p[0] ** 2 + p[2] ** 2) - 0.54 - 0.06 * p[1], abs(p[1] + 0.48) - 0.52), 160, 3)  # 1 long and about 1 thick, stretched to fit
	coat("Limb", 0.24, lambda p: (V((0, -1, 0)), 0.3, 0.07) if -0.75 < p.y < -0.02 else None)
def carve(d, hole, k):  # a hole in d, its edge rounded over k
	return -blend(-d, hole, k)


def disc(r, thick):  # a round ear, cupped forward
	return lambda p, step: true(np.sqrt((p[0] / r) ** 2 + (p[1] / r) ** 2 + ((p[2] - 0.35 * (p[0] ** 2 + p[1] ** 2)) / thick) ** 2) * thick - thick, step)


def lip(piece, axis, low, tall, ends, upper, lower, cleft=None, shade=None):
	# A mouth painted on a muzzle, not a part (Rafa): black from lower(t) to upper(t), t radians round from the front, between ends; cleft: how high the line up to his nose goes.
	# shade: a (color, how far it fades out, how strong) instead of black: the shadow in a carved mouth
	# The picture is wrapped round the muzzle, TURN each way about an upright axis at z = axis, so the mouth carries on along his cheeks: laid on flat from the front it smeared into a mustache
	TURN = 2.0
	x, y = np.meshgrid(((np.arange(1024) + 0.5) / 512 - 1) * TURN, (np.arange(512) + 0.5) / 512 * tall + low)
	stroke = lambda pts, r: np.min([np.hypot((x - a) * 0.25, y - b) for a, b in pts], axis=0) - r
	t = np.clip(x, *ends)
	marks = [np.maximum(np.maximum(lower(t) - y, y - upper(t)) - 0.011, np.maximum(x - ends[1], ends[0] - x) * 0.25)]
	marks += [stroke([(end, h) for h in np.linspace(lower(end), upper(end), 9)], 0.011) for end in ends]
	if cleft:
		marks.append(stroke([(0, h) for h in np.linspace(upper(0), cleft, 100)], 0.006))
	ink, color = np.clip(0.5 - np.minimum.reduce(marks) / 0.003, 0, 1), (0.05, 0.02, 0.03)
	if shade:
		color, fade, strong = shade
		ink = strong * np.clip(1 - np.minimum.reduce(marks) / fade, 0, 1) ** 1.5
	painted[piece] = np.dstack([np.full_like(ink, c) for c in color] + [ink]), lambda p: (min(max(math.atan2(p.x, axis - p.z) / TURN / 2 + 0.5, 0), 1), (p.y - low) / tall), ""


def whiskers(muzzle, head, roots):  # pale, as in the Scout's picture, drooping back. roots: (how far out, height, how steeply it rises), the same on both sides
	hairs = [], []
	for s in (1, -1):
		for x, y, up in roots:
			at, _ = on(muzzle, (s * x, y, -3), (0, 0, 1))
			vs, fs = tube(smooth([at + V((s * out, up * out - 0.12 * out * out, back)) for out, back in ((-0.05, 0.05), (0.02, 0), (0.24, 0.02), (0.47, 0.11), (0.69, 0.26))], 8), [0.012, 0.012, 0.012, 0.011, 0.01, 0.008, 0.006, 0.003], 3)
			hairs[1].extend([len(hairs[0]) + i for i in f] for f in fs)
			hairs[0].extend(vs)
	cut("Whiskers", *hairs, math.inf)
	molded("Whiskers", "Whiskers", (238, 236, 222), head)


def bunny_muzzle(face, head, y):  # a small pink nose at y, and under it the Bunny's sketch's upside-down Y
	at, out = on(face, (0, y, -3), (0, 0, 1))
	ball("Nose", at + out * 0.02, (0.13, 0.09, 0.1), PINK, head, piece="Round")
	drawn(face, ([(0, y - 0.03), (0, y - 0.11)], [(-0.075, y - 0.18), (0, y - 0.1), (0.075, y - 0.18)]), 0.017)
	molded("Mouth", "Mouth", BLACK, head)


counts = {"Body": 1, "Head": 1, "Mouth": 1, "Arm": 1, "Forearm": 1, "WeaponArm": 1, "WeaponForearm": 1, "Hand": 2, "Finger": 8, "Leg": 2, "Shin": 2, "Foot": 2, "Tail": 1, "Ear": 2, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1}

if WHO == "bunny":  # 178 px of the enlarged (4x) sketch = 1 stud
	FUR, SCARF = (234, 224, 206), (92, 116, 70)
	mold("Body", (-1.1, 0.2, -1), (1.1, 2.7, 1.1), 0.05, lambda p, step: blend(egg(p, (0, 1.28, 0.06), (0.8, 0.8, 0.68)), egg(p, (0, 1.85, 0.05), (0.62, 0.6, 0.52)), 0.3), 900, 5)
	mold("Head", (-1, 2, -1), (1, 3.8, 0.9), 0.05, lambda p, step: blend(egg(p, (0, 2.79, -0.1), (0.76, 0.56, 0.66)), egg(p, (0, 3.06, -0.06), (0.63, 0.5, 0.57)), 0.25), 900, 5)
	body, face = skin("Body"), skin("Head")
	coat("Body", 0.13, lambda p: None if p.y > 2.3 else (V((p.x * 0.5, -1.2, p.z * 0.5)), 0.29, LOW))
	NOSE = V((0, 2.8, -0.75))
	EYES = V((0, 3.0, -0.52)), 0.36, 1.0  # their middle, how far each is from it, their size: 1 is the bees'

	def cheek(p):
		if p.y < 2.3 or by_eye(p, *EYES) or (abs(p.x) < 0.13 and 2.55 < p.y < 2.9 and p.z < 0):
			return None
		tuft = abs(p.x) > 0.62 and 2.6 < p.y < 2.85 or p.y > 3.5 and abs(p.x) < 0.12  # on his cheeks and between his ears
		return p - NOSE + V((0, 0, 0.3)), 0.15 if p.z < -0.45 else 0.2, 0.1 if tuft else LOW * 0.6 if p.z < -0.45 else LOW
	coat("Head", 0.12, cheek)
	molded("Body", "Body", FUR)
	head = molded("Head", "Head", FUR)
	eyes(EYES[0], EYES[1], lid(FUR), head, EYES[2], ARCH)
	for s in (1, -1):
		at, out = on(face, (s * 0.24, 3.37, -3), (0, 0, 1))
		ball("Brow", at + out * 0.05, (0.2, 0.1, 0.1), BLACK, head, facing(at, out).to_3x3().to_4x4() @ Matrix.Rotation(s * 0.35, 4, "Z"), "Round")
	bunny_muzzle(face, head, 2.79)

	ear = lambda wide, low, high: lambda p, step: true(np.sqrt(((np.clip(p[1], low, high) - p[1]) / wide) ** 2 + (p[0] / (wide * line([(0, 0.72), (0.5, 0.86), (0.9, 1), (1.3, 0.98)], p[1]))) ** 2 + (p[2] / (wide * 0.42)) ** 2) * wide - wide, step)
	mold("Ear", (-0.4, -0.4, -0.3), (0.4, 1.6, 0.3), 0.03, ear(0.23, 0, 1.08), 200, 3)
	mold("EarInner", (-0.3, -0.2, -0.2), (0.3, 1.5, 0.2), 0.03, ear(0.13, 0.18, 1.02), 90, 3)
	coat("Ear", 0.1, lambda p: None if p.y < -0.05 or (p.z < -0.04 and abs(p.x) < 0.15) else (V((p.x * 0.4, 1, 0.1)), 0.17, 0.02))
	for s in (1, -1):
		f = Matrix.Translation(V((s * 0.36, 3.36, 0.0))) @ Matrix.Rotation(s * -0.1, 4, "Z") @ Matrix.Rotation(0.1, 4, "X")
		molded("EarInner", "EarInner", PINK, molded("Ear", "Ear", FUR, head, f), f @ Matrix.Translation(V((0, 0, -0.062))))
	mold("Tail", (-0.4, -0.4, -0.4), (0.4, 0.4, 0.4), 0.05, lambda p, step: egg(p, (0, 0, 0), (0.24, 0.24, 0.24)), 80)
	coat("Tail", 0.09, lambda p: (V((0, 0.4, 1)), 0.13, 0.06))
	molded("Tail", "Tail", (250, 244, 232), frame=Matrix.Translation(V((0, 0.95, 0.8))))

	def boot(p, step):  # a pointed toe and an ankle
		d = blend(limb(p, (0, 0.14, 0.08), (0, 0.07, -0.5), 0.2, 0.05), limb(p, (0, 0.15, 0.06), (0, 0.36, 0.06), 0.19, 0.2), 0.1)
		return np.maximum(np.maximum(d, -p[1]), p[1] - 0.42)
	mold("Boot", (-0.4, -0.1, -0.7), (0.4, 0.6, 0.5), 0.03, boot, 160, 2)
	for s, g, ankle in legs((0.42, 0.95, 0.05), (0.5, 0.62, -0.07), (0.53, 0.32, 0.02), 0.32, FUR):
		boot = molded("Foot", "Boot", LEATHER, g, Matrix.Translation(V((ankle.x, 0, ankle.z))) @ Matrix.Rotation(s * -0.5, 4, "Y"))
		boot["cf"].translation.y = boot["size"].y / 2  # flat on the ground
		for y in (0.4, 0.49):
			stick("Wrap", (ankle.x, y - 0.035, ankle.z), (ankle.x, y + 0.035, ankle.z), 0.42, DARK)

	# the bow low across, an arrow on its string: the left paw has the bow, the right the arrow
	SHOT, BOW_AT, DRAWN = V((-0.6, -0.42, -0.68)).normalized(), V((-0.2, 0.92, -1.27)), 0.68
	LIMBS = V((-0.96, 0.0, 0.0))
	LIMBS = (LIMBS - SHOT * LIMBS.dot(SHOT)).normalized()
	string = BOW_AT - SHOT * DRAWN + V((0, 0.06, 0))
	for side, at, axis, wrist, r in (("Right", string, SHOT, (0.62, 1.26, -0.74), 0.03), ("Left", BOW_AT, LIMBS, (-0.42, 1.04, -1.0), 0.07)):
		s = 1 if side == "Right" else -1
		arm(side, (s * 0.6, 1.95, -0.02), at, axis, wrist, r, 0.38, FUR, 0.8, 0.32, FUR)
	bend = smooth([BOW_AT + LIMBS * t * 1.62 - SHOT * b for t, b in ((-1, 0.36), (-0.88, 0.42), (-0.5, 0.2), (0, 0), (0.5, 0.2), (0.88, 0.42), (1, 0.36))], 19)
	cut("Bow", *tube(bend, [0.03 + 0.045 * (1 - abs(i - 9) / 9) for i in range(19)]), math.inf)
	wield(molded("Weapon", "Bow", WOOD))
	wield(stick("Grip", BOW_AT - LIMBS * 0.24, BOW_AT + LIMBS * 0.24, 0.17, DARK))
	for end in (bend[1], bend[-2]):
		wield(stick("String", end, string, 0.025, WHITE))
	tip = string + SHOT * 1.95
	wield(stick("Shaft", string - SHOT * 0.1, tip, 0.05, WOOD))
	plate("Point", [(0, 0.32), (0.13, 0), (0, 0.07), (-0.13, 0)], 0.07)
	wield(molded("Arrowhead", "Point", DARK, frame=hang(tip, tip - SHOT)))

	wrap("Scarf", body, (0, 2.12, 0.02), (0, 1, 0.05), fold(0.08, 0.14, 0.17))
	molded("Scarf", "Scarf", SCARF)

	def kerchief(u, v):  # its point hangs to his left, as sketched
		w = 0.5 * (1 - v) + 0.03
		x, y = (u * 2 - 1) * w - 0.16 * v, 2.12 - 0.9 * v
		return on(body, (x, y, -3), (0, 0, 1))[0] + V((0, 0, -0.13 - 0.03 * math.cos(u * 9) * (1 - v)))
	sheet("Kerchief", kerchief, 8, 7, 0.04)
	molded("Kerchief", "Kerchief", SCARF)
	wrap("Strap", body, (0.07, 1.45, 0.05), (0.69, -0.72, 0), strap(0.19, 0.05))
	molded("Strap", "Strap", LEATHER)
	wrap("Belt", body, (0, 0.98, 0.05), (0, 1, 0), strap(0.17, 0.05))
	molded("Belt", "Belt", LEATHER)
	boxes("Box", [((0, 0, 0), (1, 1, 1))])
	at, out = on(body, (0.4, 1.766, -3), (0, 0, 1))
	molded("Buckle", "Box", BRASS, frame=facing(at + out * 0.13, out) @ Matrix.Rotation(-0.81, 4, "Z"), scale=(0.27, 0.22, 0.06))
	at, out = on(body, (-3, 0.9, -0.2), (1, 0, 0))
	molded("Pouch", "Box", DARK, frame=facing(at + out * 0.22, out), scale=(0.36, 0.32, 0.2))

	low, high = V((0.0, 1.15, 0.98)), V((0.82, 2.4, 0.9))
	up = (high - low).normalized()
	stick("Quiver", low, high, 0.42, LEATHER)
	stick("QuiverRim", high - up * 0.08, high + up * 0.03, 0.48, DARK)
	for i, (x, z, long) in enumerate(((-0.1, 0, 0.75), (0.08, 0.08, 0.9), (0.0, -0.1, 0.62), (0.13, -0.05, 0.7), (-0.05, 0.12, 0.55))):
		way = (up + V((x, 0, z)) * 1.1).normalized()
		a = high + V((x, 0, z)) * 0.8
		end = a + way * long
		stick("Shaft", a - up * 0.1, end, 0.045, WOOD)
		for turn in (0, math.pi / 2):
			ball("Feather", end - way * 0.06, (0.2, 0.42, 0.03), SCARF if i % 2 else WHITE, rot=hang(end, end - way).to_3x3().to_4x4() @ Matrix.Rotation(turn + i, 4, "Y"), piece="Round")

	# a short sword on his right hip, its sheath running down behind him
	hilt, way = V((1.0, 1.12, 0.52)), V((0.62, 0.55, -0.12)).normalized()
	stick("Sheath", hilt - way * 0.95 + V((0, 0, 0.35)), hilt, 0.2, DARK)
	stick("Guard", hilt + V((-0.12, 0.13, 0)), hilt + V((0.12, -0.13, 0)), 0.1, BRASS)
	stick("Hilt", hilt, hilt + way * 0.5, 0.11, LEATHER)
	ball("Pommel", hilt + way * 0.55, 0.18, BRASS, piece="Round")
	finish("Bunny", counts | {"Nose": 1}, 5.1, "bunny", lambda side: arm(side, *at_side(side, (0.6, 1.95, -0.02), (0.42, -1.3, -0.3)), 0.38, FUR, 0.8, 0.32, FUR))

if WHO == "guard":  # 208 px of the enlarged sketch = 1 stud. In the bees' tufts, with dot eyes: Rafa saw him in the soft fur, with the bees' eyes and the Bunny's muzzle too, and chose this
	FUR, CAPE = (176, 138, 100), (150, 44, 40)
	px = lambda x, y: (-(x - 300) / 208, (750 - y) / 208)  # a point of the sketch -> (x, y)
	mold("Body", (-1.2, 0.2, -1.1), (1.2, 2.6, 1.2), 0.05, lambda p, step: blend(egg(p, (0, 1.22, 0.05), (0.84, 0.74, 0.74)), egg(p, (0, 1.75, 0.02), (0.64, 0.6, 0.56)), 0.3), 500, 4)

	def skull(p, step):  # nearly square, as sketched, with a low muzzle
		x, y, z = p[0] / 0.72, (p[1] - 2.67) / 0.62, (p[2] + 0.08) / 0.62
		d = true((((abs(x) ** 2.7 + abs(y) ** 2.7 + abs(z) ** 2.7) ** (1 / 2.7)) - 1) * 0.62, step)
		return blend(d, egg(p, (0, 2.5, -0.64), (0.24, 0.17, 0.17)), 0.2)
	mold("Head", (-1, 1.8, -1.2), (1, 3.5, 0.8), 0.05, skull, 500, 4)
	body, face = skin("Body"), skin("Head")
	tufts("Body", 0.165, lambda p: None if p.y > 2.25 else (V((p.x * 0.6, -1.2, p.z * 0.6)), 0.4 if p.y < 0.95 else 0.29))  # shaggy at the bottom
	EYES = [on(face, (s * 0.46, 2.62, -3), (0, 0, 1)) for s in (1, -1)]

	def cheek(p):
		if p.y < 2.1 or any((p - at).length < 0.12 for at, _ in EYES) or (abs(p.x) < 0.2 and 2.33 < p.y < 2.66 and p.z < -0.5):
			return None
		return p - V((0, 2.5, -0.8)) + V((0, 0, 0.3)), 0.12 if p.z < -0.45 else 0.2
	tufts("Head", 0.135, cheek)
	molded("Body", "Body", FUR)
	head = molded("Head", "Head", FUR)
	for at, out in EYES:
		ball("Eye", at + out * 0.03, 0.12, BLACK, head, piece="Round")
	at, out = on(face, (0, 2.58, -3), (0, 0, 1))
	ball("Nose", at + out * 0.02, (0.13, 0.09, 0.1), PINK, head, piece="Round")
	cut("Mouth", *tube([on(face, (x, 2.45 + 4 * x * x, -3), (0, 0, 1))[0] + V((0, 0, -0.012)) for x in (-0.11, -0.06, 0, 0.06, 0.11)], [0.018] * 5, 4), math.inf)
	molded("Mouth", "Mouth", BLACK, head)

	# ears as big as his face, their points level with the top of his head
	RIM = [(-0.0 + -x, y) for x, y in (px(625, 62), px(608, 150), px(565, 220), px(510, 275), px(450, 305))]
	for s, side in ((1, "Right"), (-1, "Left")):
		def lobe(u, v, inset=0.0, off=0.0):
			u, v = inset + u * (1 - 2 * inset), inset + v * (1 - 2 * inset)
			ox, oy = (float(line([(i / 4, p[k]) for i, p in enumerate(RIM)], v)) for k in (0, 1))
			ix, iy = 0.5, 3.1 - 0.8 * v
			return V((s * (ix + (ox - ix) * u), iy + (oy - iy) * u, 0.05 + 0.16 * u + 0.3 * u * (1 - u) + off))
		sheet(side + "Ear", lobe, 5, 6, 0.1)
		sheet(side + "EarInner", lambda u, v: lobe(u, v, 0.1, -0.075), 5, 6, 0.03)
		tree = skin(side + "EarInner")
		tufts(side + "Ear", 0.12, lambda p: None if abs(p.x) < 0.6 or (tree.find_nearest(p)[3] < 0.05) else (V((p.x - s * 0.5, p.y - 2.75, 0)), 0.1 if p.y > 3.1 else 0.15))
		molded("EarInner", side + "EarInner", PINK, molded("Ear", side + "Ear", FUR, head))

	TAIL = [(0, 0.7, 0.6), (-0.05, 0.3, 0.95), (-0.35, 0.14, 1.3), (-0.9, 0.3, 1.45), (-1.35, 0.6, 1.4), (-1.7, 0.95, 1.35), (-1.66, 1.2, 1.3), (-1.46, 1.26, 1.3), (-1.35, 1.12, 1.3), (-1.43, 0.99, 1.3), (-1.52, 1.05, 1.3)]
	cut("Tail", *tube(smooth(TAIL, 40), [0.09 - 0.055 * i / 39 for i in range(40)]), math.inf)
	molded("Tail", "Tail", PINK)
	mouse_feet(FUR)

	# the ladybug axe across his front
	at = lambda x, y, z=-1.08: V((*px(x, y), z))
	butt, knob = at(112, 562), at(705, 222)
	way = (knob - butt).normalized()

	def reach(*to):  # an arm in a bracer
		a, b, upper, fore = arm(*to, 0.32, PINK, 0.68, 0.24, FUR)
		stick("Bracer", a.lerp(b, 0.12), a.lerp(b, 0.62), 0.38, LEATHER, fore)
		stick("BracerBand", a.lerp(b, 0.3), a.lerp(b, 0.42), 0.42, DARK, fore)
	for side, along, wrist in (("Right", 0.62, (0.5, 1.02, -0.78)), ("Left", 1.62, (-0.62, 1.32, -0.76))):
		s = 1 if side == "Right" else -1
		reach(side, (s * 0.62, 1.82, -0.05), butt + way * along, way, wrist, 0.05)
	wield(stick("Weapon", butt, knob, 0.11, WOOD))
	wield(ball("Knob", knob, 0.2, BRASS, piece="Round"))
	wield(ball("Knob", butt, 0.17, BRASS, piece="Round"))
	EDGE = [(765, 245), (780, 320), (755, 385), (700, 438), (625, 478), (545, 502), (466, 470)]
	plate("Blade", [px(*p) for p in EDGE + [(505, 440), (530, 390), (600, 330), (660, 285), (715, 280)]], 0.13, range(7))
	wield(molded("Blade", "Blade", STEEL, frame=Matrix.Translation(V((0, 0, -1.08)))))
	turn = hang(knob, butt).to_3x3().to_4x4()
	bug = at(598, 325)
	wield(ball("Ladybug", bug, (0.66, 0.92, 0.44), (178, 40, 34), rot=turn, piece="Round"))
	wield(ball("LadybugHead", bug + way * 0.42, (0.4, 0.3, 0.32), BLACK, rot=turn, piece="Round"))
	for z in (1, -1):
		wield(ball("LadybugLine", bug + V((0, 0, z * 0.02)), (0.05, 0.9, 0.45), BLACK, rot=turn, piece="Round"))
		for x, y in ((0.17, 0.2), (-0.17, 0.2), (0.2, -0.05), (-0.2, -0.05), (0.15, -0.27), (-0.15, -0.27)):
			deep = 0.22 * math.sqrt(1 - (x / 0.33) ** 2 - (y / 0.46) ** 2)
			wield(ball("Spot", bug + turn @ V((x, y, 0)) + V((0, 0, z * deep)), (0.12, 0.12, 0.05), BLACK, rot=turn, piece="Round"))

	def cape(u, v):  # from the shoulders to the heels, open in front
		t = (u * 2 - 1) * (1.75 - 0.1 * v)
		wide, deep = 0.76 + 0.5 * v ** 0.7, 0.72 + 0.4 * v ** 0.7
		ripple = 1 + 0.05 * v * math.cos(9 * t)
		return V((wide * ripple * math.sin(t), 2.08 - (1.72 + 0.1 * abs(math.sin(t))) * v, 0.08 + deep * ripple * math.cos(t)))
	sheet("Cape", cape, 30, 8, 0.05)
	molded("Cape", "Cape", CAPE)
	wrap("Collar", body, (0, 2.03, 0.02), (0, 1, -0.22), fold(0.13, 0.12, 0.15))
	molded("Collar", "Collar", (116, 32, 32))
	at, out = on(body, (0, 1.88, -3), (0, 0, 1))
	ball("Clasp", at + V((0, 0, -0.26)), (0.17, 0.17, 0.08), BRASS, piece="Round")
	finish("Mouse Guard", counts | {"Pupil": 0, "Right Eyelid": 0, "Left Eyelid": 0, "Nose": 1, "Toe": 6}, 4.9, "mouse", lambda side: reach(side, *at_side(side, (0.62, 1.82, -0.05), (0.42, -1.05, -0.35))))

if WHO == "ranger":  # a side view: 200 px of the enlarged sketch = 1 stud, his feet, which it leaves out, on y = 830
	FUR, CLOTH, ROBE, COWL = (132, 126, 122), (206, 190, 154), (142, 118, 88), (62, 94, 96)
	px = lambda x, y: ((830 - y) / 200, (x - 400) / 200)  # -> (y, z)
	mold("Body", (-1.1, 0.2, -1), (1.1, 2.7, 1.1), 0.05, lambda p, step: blend(egg(p, (0, 1.18, 0.08), (0.7, 0.7, 0.62)), egg(p, (0, 1.75, 0.05), (0.52, 0.62, 0.46)), 0.3), 900, 5)
	mold("Head", (-0.9, 1.9, -1.5), (0.9, 3.5, 0.8), 0.04, lambda p, step: blend(egg(p, (0, 2.7, -0.02), (0.56, 0.53, 0.54)), limb(p, (0, 2.6, -0.4), (0, 2.57, -1.04), 0.34, 0.1), 0.14), 1000, 5)
	body, face = skin("Body"), skin("Head")
	coat("Body", 0.13, lambda p: None if p.y > 2.25 else (V((p.x * 0.5, -1.2, p.z * 0.5)), 0.29, LOW))
	EYES = V((0, 2.78, -0.36)), 0.36, 0.95
	LIPS = [[on(face, (s * 3, y, z), (-1 * s, 0, 0))[0] + V((s * 0.02, 0, 0)) for y, z in ((2.5, -1.0), (2.42, -0.86), (2.38, -0.72), (2.38, -0.58), (2.42, -0.44))] for s in (1, -1)]

	def cheek(p):
		if p.y < 2.2 or p.z < -0.98 or by_eye(p, *EYES) or any((p - at).length < 0.12 for lip in LIPS for at in lip):
			return None
		return V((p.x, p.y - 2.55, 1.2)), 0.1 if p.z < -0.6 else 0.15 if p.z < -0.35 else 0.2, 0.09 if -0.3 < p.z < -0.05 and 2.3 < p.y < 2.6 else LOW * 0.6 if p.z < -0.35 else LOW  # his cheeks
	coat("Head", 0.11, cheek)
	molded("Body", "Body", FUR)
	head = molded("Head", "Head", FUR)
	eyes(EYES[0], EYES[1], lid(FUR), head, EYES[2], ARCH)
	for s in (1, -1):
		ball("Tooth", V((s * 0.052, 2.44, -0.95)), (0.115, 0.17, 0.07), WHITE, head, piece="Round")
	ball("Nose", (0, 2.6, -1.13), (0.24, 0.22, 0.22), BLACK, head, piece="Round")
	verts, faces = [], []
	for lip in LIPS:
		vs, fs = tube(lip, [0.026] * len(lip), 4)
		faces += [[len(verts) + i for i in f] for f in fs]
		verts += vs
	cut("Mouth", verts, faces, math.inf)
	molded("Mouth", "Mouth", BLACK, head)
	mold("Ear", (-0.5, -0.5, -0.3), (0.5, 0.5, 0.3), 0.04, lambda p, step: true(((abs(p[0]) / 0.3) ** 3 + (abs(p[1]) / 0.29) ** 3 + (abs(p[2]) / 0.17) ** 3) ** (1 / 3) * 0.2 - 0.2, step), 150, 3)
	coat("Ear", 0.1, lambda p: (V((p.x, p.y + 0.3, 0)), 0.15, 0.025))
	for s in (1, -1):
		molded("Ear", "Ear", (34, 30, 34), head, Matrix.Translation(V((s * 0.5, 3.36, 0.12))) @ Matrix.Rotation(s * -0.3, 4, "Z") @ Matrix.Rotation(s * -0.75, 4, "Y"))

	bends = smooth([(0, 0.75, 0.5), (0, 0.42, 0.95), (0, 0.4, 1.4), (0, 0.68, 1.75), (0, 1.05, 1.9)], 34)
	cut("Tail", *tube(bends, [(0.14 - 0.08 * i / 33) * (0.74 if i % 3 == 0 else 1) for i in range(34)], 8), math.inf)  # ringed
	molded("Tail", "Tail", PINK)
	mouse_feet(FUR)

	# the big sword: hilt up in front of him, the blade running down outside his left hip
	END, TIP = V((-0.62, *px(118, 415))), V((-1.85, *px(670, 800)))
	way = (END - TIP).normalized()  # from the point up to the hilt
	long = (END - TIP).length
	flat = V((1, 0, 0))
	flat = (flat - way * flat.dot(way)).normalized()
	frame = Matrix.Translation(TIP) @ Matrix((way.cross(flat), way, flat)).transposed().to_4x4()
	hilt = long * 0.36

	def reach(side, shoulder, at, axis, hint, r, long=0.7):  # an arm in a sleeve, its wrist wrapped
		cloth = DARK if side == "Right" else CLOTH
		a, elbow, upper, fore = arm(side, shoulder, at, axis, hint, r, 0.3, PINK, long, 0.22, FUR)
		stick("Sleeve", V(shoulder), elbow, 0.46, cloth, upper)
		stick("Sleeve", a.lerp(elbow, 0.24), elbow, 0.42, cloth, fore)
		ball("Sleeve", elbow, 0.52, cloth, fore)
		for t in (0.08, 0.17):
			stick("Wrap", a.lerp(elbow, t), a.lerp(elbow, t + 0.07), 0.33, WHITE, fore)
	for side, down, wrist in (("Right", 0.36, (-0.2, 1.62, -0.98)), ("Left", 0.78, (-0.72, 1.5, -0.55))):
		s = 1 if side == "Right" else -1
		reach(side, (s * 0.5, 1.8, -0.05), END - way * down, way, wrist, 0.05, 0.86 if s > 0 else 0.56)
	wield(stick("Weapon", END - way * hilt, END - way * 0.08, 0.11, LEATHER))
	for i in range(5):
		wield(stick("GripBand", END - way * (0.16 + i * 0.2), END - way * (0.2 + i * 0.2), 0.135, DARK))
	cut("Hoop", *tube([(0.13 * math.cos(t), 0.13 * math.sin(t), 0) for t in (i * math.tau / 12 for i in range(12))], [0.045] * 12, 6, True), math.inf)
	wield(molded("Pommel", "Hoop", STEEL, frame=frame @ Matrix.Translation(V((0, long + 0.05, 0)))))
	blade = long - hilt
	outline = [(-0.14, blade), (-0.16, blade * 0.5), (-0.2, 0.32), (-0.17, 0.0), (0.2, 0.42), (0.17, blade * 0.5), (0.14, blade)]
	plate("Blade", outline, 0.09, (3, 4, 5, 6))
	wield(molded("Blade", "Blade", STEEL, frame=frame))
	boxes("Box", [((0, 0, 0), (1, 1, 1))])
	wield(molded("Guard", "Box", BRASS, frame=frame @ Matrix.Translation(V((0, blade, 0))) @ Matrix.Rotation(0.2, 4, "Z"), scale=(0.52, 0.09, 0.16)))

	# clothes: each a solid round him, so nothing shows through from inside
	mold("Robe", (-1.3, 0.1, -1.2), (1.3, 2.3, 1.4), 0.05, cone([(0.3, 0.98, 0.9), (1.0, 0.87, 0.79), (1.6, 0.72, 0.64), (2.0, 0.5, 0.46), (2.1, 0.4, 0.36)], lambda z: 0.32 + 0 * z), 700, 3)
	molded("Robe", "Robe", ROBE)
	mold("Poncho", (-1.4, 0.4, -1.3), (1.4, 2.4, 1.5), 0.05, cone([(0.6, 1.06, 0.98), (1.0, 0.98, 0.9), (1.6, 0.8, 0.72), (2.0, 0.55, 0.51), (2.15, 0.42, 0.38)], lambda z: 0.66 + 1.0 * np.clip(-z - 0.05, 0, 1)), 700, 3)
	molded("Poncho", "Poncho", CLOTH)

	def hood(p, step):  # over the back of his head, a brim jutting out in front, a flap down his neck
		x, y, z = p
		d = np.maximum(egg(p, (0, 2.74, 0.04), (0.65, 0.63, 0.64)), np.minimum(-0.1 - z, 3.06 - y - 0.1 * np.minimum(z, 0)))
		tip = np.clip((-z - 0.2) / 0.75, 0, 1)
		brim = slab((x / (1 - 0.75 * tip ** 1.5), y - 3.13 - 0.12 * tip, z), (0, 0, -0.4), (0.6, 0.05, 0.5), 0.05)
		flap = slab((x, y, z - 0.35 * (2.95 - y)), (0, 2.62, 0.62), (0.42, 0.34, 0.05), 0.05)
		return true(blend(np.minimum(d, brim), flap, 0.05), step)
	mold("Hood", (-1, 1.9, -1.2), (1, 3.7, 1.2), 0.04, hood, 900, 2)
	molded("Hood", "Hood", CLOTH, head)
	for i, (y, r) in enumerate(((2.0, 0.17), (1.86, 0.2))):  # two folds round his neck
		wrap("Cowl" + str(i), body, (0, y, 0.03), (0, 1, -0.2), fold(0.05 + 0.06 * i, r, 0.16))
		molded("Cowl", "Cowl" + str(i), COWL)
	cap, cloth = skin("Hood"), skin("Poncho")
	for s in (1, -1):
		cross(cap, (s * 3, 2.9, 0.1), (-s, 0, 0), head)
		cross(cloth, (s * 3, 1.35, 0.5), (-s, 0, 0))
	cross(cloth, (-3, 1.05, 0.55), (1, 0, 0))
	cross(cap, (0.25, 5, -0.45), (0, -1, 0), head)

	# a woven basket on his back, narrower at the bottom
	WIDE, HIGH, DEEP, COLS, ROWS = 1.0, 1.15, 0.72, 5, 6
	items = [((0, 0, 0), (WIDE, HIGH, DEEP))]
	for r in range(ROWS):
		for c in range(COLS):
			tall, off = (c + r) % 2, ((c + 0.5) / COLS - 0.5)
			y = ((r + 0.5) / ROWS - 0.5) * HIGH
			w, h = (0.62, 1.25) if tall else (1.2, 0.62)
			items += [((off * WIDE, y, DEEP / 2), (WIDE / COLS * w, HIGH / ROWS * h, 0.09))]
			items += [((s * WIDE / 2, y, off * DEEP), (0.09, HIGH / ROWS * h, DEEP / COLS * w)) for s in (1, -1)]
	boxes("Basket", items)
	boxes("BasketRim", [((0, 0, s * DEEP / 2), (WIDE + 0.16, 0.13, 0.14)) for s in (1, -1)] + [((s * WIDE / 2, 0, 0), (0.14, 0.12, DEEP)) for s in (1, -1)])
	pack = Matrix.Translation(V((0, 1.6, 1.16))) @ Matrix.Rotation(-0.06, 4, "X")
	molded("Basket", "Basket", (158, 118, 70), frame=pack)
	molded("BasketRim", "BasketRim", WOOD, frame=pack @ Matrix.Translation(V((0, HIGH / 2, 0))))
	molded("BasketInside", "Box", DARK, frame=pack @ Matrix.Translation(V((0, HIGH / 2 + 0.005, 0))), scale=(WIDE - 0.1, 0.02, DEEP - 0.1))
	finish("Mouse Ranger", counts | {"Nose": 1, "Tooth": 2, "Toe": 6}, 4.8, "mouse", lambda side: reach(side, *at_side(side, (0.5, 1.8, -0.05), (0.72, -0.98, -0.3))))

if WHO == "scout":  # one head, drawn from three angles; 265 px of the enlarged picture = 1 stud. It hides him from the chest down
	FUR, PALE, CLOTH, TUNIC = (122, 138, 118), (196, 198, 154), (236, 176, 62), (48, 40, 38)
	mold("Body", (-1, 0.8, -1), (1, 3, 1), 0.05, lambda p, step: blend(egg(p, (0, 1.72, 0.1), (0.5, 0.58, 0.48)), egg(p, (0, 2.24, 0), (0.45, 0.52, 0.38)), 0.25), 900, 5)  # slim, as the Ant (Rafa)
	EYES = V((0, 2.88, -0.5)), 0.37, 1.05  # on the head, not sunk in it: sockets made him an old man (Rafa)

	def skull(p, step):  # sculpted after the miniature (mouse-scout-mini.png): bridge, slim cheeks (Rafa), two pads of a muzzle, chin
		q = (abs(p[0]), p[1], p[2])  # both sides at once
		d = blend(egg(p, (0, 2.86, 0.02), (0.72, 0.6, 0.64)), egg(q, (0.24, 2.52, -0.24), (0.34, 0.29, 0.36)), 0.26)
		d = blend(d, egg(p, (0, 2.68, -0.5), (0.2, 0.32, 0.27)), 0.2)
		d = blend(d, limb(p, (0, 2.9, -0.52), (0, 2.62, -0.86), 0.08, 0.07), 0.2)
		d = blend(d, egg(p, (0, 2.28, -0.56), (0.18, 0.12, 0.25)), 0.09)
		d = blend(d, egg(q, (0.1, 2.5, -0.72), (0.155, 0.125, 0.22)), 0.045)
		return true(d, step)

	HEAD_BOX = (-1, 1.8, -1.4), (1, 3.7, 0.9), 0.03
	mold("Head", *HEAD_BOX, skull, 2000, 3)
	mold("HeadPale", *HEAD_BOX, lambda p, step: np.maximum(skull(p, step) - 0.026, egg(p, (0, 2.32, -0.8), (0.4, 0.34, 0.5))), 900, 3)  # his muzzle: the same, a hair proud of it
	body, face = skin("Body"), skin("Head")
	coat("Body", 0.13, lambda p: None if p.y > 2.5 else (V((p.x * 0.5, -1.2, p.z * 0.5)), 0.29, LOW))

	def cheek(p):  # only behind his face, which is sculpted
		if p.y < 2.2 or by_eye(p, *EYES) or p.z < -0.5 or (p.z < -0.34 and p.y < 2.72):
			return None
		tuft = p.y > 3.36 and abs(p.x) < 0.14 or abs(p.x) > 0.6 and 2.5 < p.y < 2.7  # on his crown and cheeks
		return p - V((0, 2.55, -1)) + V((0, 0, 0.3)), 0.2, 0.1 if tuft else LOW * 0.7
	coat("Head", 0.12, cheek)
	molded("Body", "Body", FUR)
	head = molded("Head", "Head", FUR)
	molded("Muzzle", "HeadPale", PALE, head)
	eyes(EYES[0], EYES[1], lid(FUR), head, EYES[2], ARCH)  # traced from Rafa's purple line: up by half the lid's height in the middle
	for s in (1, -1):
		at, out = on(face, (s * 0.21, 3.24, -3), (0, 0, 1))
		ball("Brow", at - out * 0.005, (0.26, 0.075, 0.09), BLACK, head, facing(at, out).to_3x3().to_4x4() @ Matrix.Rotation(s * 0.5, 4, "Z"), "Round")

	def snout(p, step):  # a rounded triangle with two nostrils
		d = blend(egg(p, (0, 0.02, 0), (0.135, 0.07, 0.09)), limb(p, (0, 0, 0), (0, -0.09, 0.01), 0.075, 0.03), 0.05)
		return true(carve(d, egg((abs(p[0]), p[1], p[2]), (0.06, -0.025, -0.075), (0.028, 0.022, 0.035)), 0.01), step)
	mold("Nose", (-0.2, -0.2, -0.2), (0.2, 0.2, 0.2), 0.015, snout, 180, 2)
	molded("Nose", "Nose", (44, 34, 38), head, Matrix.Translation(V((0, 2.625, -0.93))), (0.8, 0.8, 0.8))
	# his mouth: a black lip line that fills the crease between the pads and the chin, deepest by the tooth. Its corners: Rafa's red marks from the front, his purple line from the side
	muzzle = skin("HeadPale")
	upper = lambda t: 2.362 + 0.016 * abs(t) ** 2.5
	lip("HeadPale", -0.6, 1.95, 0.84, (-1.0, 1.0), upper, lambda t: upper(t) - 0.026 + 0.012 * t ** 2, 2.56)
	whiskers(muzzle, head, [(0.22, y, up) for y, up in ((2.565, 0.24), (2.52, 0.12), (2.475, 0.01))])  # clear of his mouth from the side
	ball("Tooth", (0, 2.355, -0.845), (0.12, 0.16, 0.06), WHITE, head, piece="Round")

	mold("Ear", (-0.6, -0.6, -0.3), (0.6, 0.6, 0.4), 0.035, lambda p, step: true(carve(disc(0.48, 0.14)(p, step), egg((p[0], p[1], p[2] - 0.35 * (p[0] ** 2 + p[1] ** 2)), (0, 0, -0.17), (0.41, 0.41, 0.15)), 0.03), step), 340, 3)  # a deep cup
	mold("EarInner", (-0.5, -0.5, -0.2), (0.5, 0.5, 0.3), 0.03, disc(0.41, 0.045), 140, 3)
	coat("Ear", 0.1, lambda p: None if p.z < 0.35 * (p.x ** 2 + p.y ** 2) and p.xy.length < 0.42 else (V((p.x, p.y + 0.35, 0)), 0.15, 0.02))
	for s in (1, -1):
		f = Matrix.Translation(V((s * 0.6, 3.45, 0.1))) @ Matrix.Rotation(s * -0.75, 4, "Y") @ Matrix.Rotation(0.12, 4, "X")
		molded("EarInner", "EarInner", (222, 192, 172), molded("Ear", "Ear", FUR, head, f), f @ Matrix.Translation(V((0, 0, -0.05))))
	moved(head, 0.82, (0, 2.3, 0), (0, 2.68, -0.08))  # the Ant's: 1.2 wide and 1 tall
	cut("Tail", *tube(smooth([(0, 1.35, 0.45), (0, 0.98, 0.8), (0.1, 0.75, 1.2), (0.28, 0.9, 1.55), (0.32, 1.25, 1.6), (0.2, 1.55, 1.75)], 32), [0.08 - 0.05 * i / 31 for i in range(32)]), math.inf)
	molded("Tail", "Tail", PINK)

	# clothes: a yellow cloak with its hood down, over a dark tunic, both short enough to show his legs
	mold("Tunic", (-1.1, 0.8, -1), (1.1, 2.7, 1.2), 0.05, cone([(1.0, 0.64, 0.58), (1.4, 0.6, 0.56), (1.9, 0.53, 0.49), (2.3, 0.42, 0.38), (2.5, 0.32, 0.3)], lambda z: 1.04 + 0 * z), 600, 3)
	molded("Tunic", "Tunic", TUNIC)
	mold("Cloak", (-1.3, 0.7, -1.2), (1.3, 2.8, 1.4), 0.05, cone([(0.9, 0.84, 0.8), (1.4, 0.74, 0.7), (1.9, 0.63, 0.6), (2.3, 0.56, 0.54), (2.5, 0.46, 0.45)], lambda z: 0.94 + 1.05 * np.clip(-z - 0.05, 0, 1)), 800, 3)
	molded("Cloak", "Cloak", CLOTH)
	for i, (y, r) in enumerate(((2.59, 0.11), (2.47, 0.14))):  # right up to his head: his neck showed (Rafa)
		wrap("Cowl" + str(i), body, (0, y, 0.03), (0, 1, -0.22), fold(-0.02 + 0.07 * i, r, 0.12))
		molded("Cowl", "Cowl" + str(i), CLOTH)
	mold("HoodDown", (-0.8, 1.4, -0.2), (0.8, 2.9, 1.3), 0.05, lambda p, step: blend(egg(p, (0, 2.55, 0.45), (0.42, 0.21, 0.25)), limb(p, (0, 2.44, 0.55), (0, 1.97, 0.82), 0.22, 0.05), 0.2), 300, 3)
	molded("HoodDown", "HoodDown", CLOTH)

	charm, _ = on(skin("Cloak"), (0, 1.88, -3), (0, 0, 1))
	charm = charm + V((0, 0, -0.11))
	for s in (1, -1):
		cord = [charm + V((s * 0.04, 0.08, 0))] + [on(skin("Cowl1"), (s * x, y, -3), (0, 0, 1))[0] + V((0, 0, -0.015)) for x, y in ((0.12, 2.3), (0.16, 2.36), (0.2, 2.42))]
		for a, b in zip(cord, cord[1:]):
			stick("Cord", a, b, 0.04, (58, 132, 186))
	ball("Charm", charm, (0.26, 0.26, 0.2), (32, 116, 200), piece="Round")
	ball("CharmCap", charm + V((0, 0.05, 0)), (0.28, 0.12, 0.23), (24, 86, 156), piece="Round")

	# the spyglass, in both paws: the picture's other paw is on a tree
	EYE_END, FAR_END = V((0.56, 1.9, -0.8)), V((-0.4, 1.06, -1.05))
	way, long = (FAR_END - EYE_END).normalized(), (FAR_END - EYE_END).length
	for name, a, b, wide, color in (("Eyepiece", 0, 0.06, 0.2, (242, 140, 72)), ("Weapon", 0.04, 0.62, 0.11, (242, 140, 72)), ("Ring", 0.07, 0.1, 0.18, (190, 78, 32)), ("Ring", 0.58, 0.64, 0.24, (190, 78, 32)),
			("Barrel", 0.62, 0.95, 0.26, (230, 104, 44)), ("Ring", 0.72, 0.76, 0.28, (190, 78, 32)), ("Ring", 0.88, 0.95, 0.3, (190, 78, 32)), ("Lens", 0.94, 0.97, 0.24, (200, 220, 170))):
		wield(stick(name, EYE_END + way * long * a, EYE_END + way * long * b, wide, color))

	def reach(side, shoulder, *to):  # an arm in a sleeve
		a, elbow, upper, fore = arm(side, shoulder, *to, 0.26, PINK, 0.7, 0.17, FUR)
		stick("Sleeve", V(shoulder), elbow, 0.34, CLOTH, upper)
		ball("Sleeve", shoulder, 0.38, CLOTH, upper, piece="Round")
		stick("Sleeve", a.lerp(elbow, 0.2), elbow, 0.31, CLOTH, fore)
		ball("Sleeve", elbow, 0.37, CLOTH, fore)
	for side, along, r, hint in (("Right", 0.22, 0.055, (0.55, 1.65, -0.45)), ("Left", 0.46, 0.055, (-0.4, 1.6, -0.5))):
		s = 1 if side == "Right" else -1
		shoulder = V((s * 0.43, 2.36, 0))  # high, right under the collar (Rafa)
		reach(side, shoulder, EYE_END + way * long * along, way, hint, r)
	for it in parts:  # half the leg showing under his cloak (Rafa): all of him so far comes down, then the legs go on
		it["cf"] = Matrix.Translation(V((0, -0.47, 0))) @ it["cf"]
	mouse_feet(FUR, (0.24, 0.93, 0.1), (0.3, 0.54, -0.03), (0.33, 0.17, 0.08))
	finish("Mouse Scout", counts | {"Nose": 1, "Tooth": 1, "Toe": 6, "Mouth": 0, "Muzzle": 1, "Whiskers": 1}, 3.93, "scout", lambda side: reach(side, *at_side(side, (0.43, 1.89, 0), (0.55, -1.05, -0.25))))


# --- the rats: ours, not the film's. From the two stills only their builds and poses: a slim pear with one arm out, pointing, and a great heavy one with his arms spread
def open_arm(side, shoulder, elbow, wrist, tip, palm, width, size, fur, fingers):  # an arm with an open paw. tip: the way its fingers go, palm: the way it faces; fingers: (how far aside, how long) three times
	s = 1 if side == "Right" else -1
	shoulder, elbow, wrist = V(shoulder), V(elbow), V(wrist)
	assert (elbow - shoulder).cross(wrist - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	g = group(side + "Arm")
	ball("Shoulder", shoulder, width * 1.05, fur, furry("WeaponArm" if s > 0 else "Arm", shoulder, elbow, width, fur, g))
	it = furry("WeaponForearm" if s > 0 else "Forearm", elbow, wrist, width * 0.92, fur, g)
	ball("Elbow", elbow, width, fur, it)
	y = V(tip).normalized()
	z = V(palm) - y * V(palm).dot(y)
	z = z.normalized()
	x = y.cross(z)
	flat = lambda along: Matrix((along.cross(z), along, z)).transposed().to_4x4()
	thumb = 1 if x.y > 0 else -1  # on top
	middle = wrist + y * size * 0.35
	ball("Hand", middle, V((0.95, 1.0, 0.5)) * size, PINK, it, flat(y), "Round")
	for (aside, long), root in zip((*fingers, (thumb * 1.1, 0.62)), (-0.3, 0, 0.3, thumb * 0.36)):
		way = (y + x * aside).normalized()
		start = middle + x * root * size + y * size * (0.3 if abs(root) < 0.31 else 0)
		ball("Finger", start + way * long * size * 0.5, V((0.36, long + 0.2, 0.36)) * size, PINK, it, flat(way), "Round")
	return it


def rat_head(fur, nose, big, smirk, teeth, eye, ear, ear_at):
	# Built round the origin, about 1 wide; moved() puts it on. All one color, its mouth a fold carved in: a pale muzzle with a black line on it looked like a mask (Rafa).
	# His muzzle is small and stacked on one middle line, as on the sculpts Rafa liked (2026-12-25): the nose in the split between two lip pads, a W of a mouth under them, the teeth out from behind the lip, a little chin.
	# big: the muzzle's size; smirk: how much higher the right corner is; teeth: (how far aside, size) each; eye: EYES; ear: its mold and its lining's; ear_at: the right one's place
	ROOT = V((0, -0.08, -0.36))
	put = lambda x, y, z: ROOT + (V((x, y, z)) - ROOT) * big  # a place on the muzzle, given at size 1
	AXIS, ENDS = put(0, 0, -0.42).z, (-0.62, 0.62 + smirk)

	def mouth(t):  # its height t radians round: down round each pad, then up into the cheek
		a = np.abs(t)
		y = -0.285 + np.where(a < 0.36, 0.05 * (1 - a / 0.36) ** 2, 0.34 * (a - 0.36) ** 2) + smirk * np.clip(t - 0.3, 0, None)
		return ROOT.y + (y - ROOT.y) * big

	def plain(p):
		d = blend(egg(p, (0, 0, 0), (0.52, 0.49, 0.5)), egg((abs(p[0]), p[1], p[2]), (0.24, -0.15, -0.16), (0.28, 0.26, 0.3)), 0.15)
		m = [(c - o) / big + o for c, o in zip(p, ROOT)]
		q = (abs(m[0]), m[1], m[2])
		d = blend(d, limb(m, (0, -0.02, -0.3), (0, -0.1, -0.6), 0.21, 0.12) * big, 0.2)
		d = blend(d, egg(m, (0, -0.315, -0.53), (0.14, 0.085, 0.16)) * big, 0.12)  # his chin, set back
		return blend(d, egg(q, (0.095, -0.185, -0.62), (0.125, 0.1, 0.14)) * big, 0.03)  # the pads; they meet in the split
	box = (-0.8, -0.75, -1.15), (0.8, 0.7, 0.7)
	mold("Head", *box, 0.025, lambda p, step: true(plain(p), step), 4000, 1)
	rough, path = skin("Head"), []
	for t in np.linspace(*ENDS, 21):
		way = V((-math.sin(t), 0, math.cos(t)))
		path.append(tuple(on(rough, V((0, float(mouth(t)), AXIS)) - way * 2, way)[0]))
	mold("Head", *box, 0.016, lambda p, step: true(carve(plain(p), np.minimum.reduce([limb(p, a, b, 0.017 * big, 0.017 * big) for a, b in zip(path, path[1:])]), 0.03), step), 3600, 2)
	face = skin("Head")

	def style(p):  # behind his face
		if by_eye(p, *eye) or p.z < -0.22 or p.y < -0.42:
			return None
		return p - V((0, -0.1, -0.9)) + V((0, 0, 0.3)), 0.2, 0.1 if p.y > 0.42 and abs(p.x) < 0.14 else LOW * 0.7
	coat("Head", 0.12, style)
	head = molded("Head", "Head", fur)
	lip("Head", AXIS, -0.9, 1.2, ENDS, mouth, mouth, put(0, -0.13, 0).y, (tuple(c / 255 * 0.3 for c in fur), 0.03, 0.8))
	eyes(eye[0], eye[1], lid(fur), head, eye[2], ARCH)
	nose_at = lambda p: blend(egg((abs(p[0]), p[1], p[2]), (0.045, 0.02, 0), (0.075, 0.052, 0.075)), egg(p, (0, -0.035, 0.01), (0.04, 0.06, 0.06)), 0.05)  # a wedge, its point in the split
	mold("Nose", (-0.25, -0.25, -0.25), (0.25, 0.25, 0.25), 0.016, lambda p, step: true(nose_at([c / big for c in p]) * big, step), 260, 3)
	molded("Nose", "Nose", nose, head, Matrix.Translation(put(0, -0.075, -0.715)) @ Matrix.Rotation(-0.25, 4, "X"))
	for x, size in teeth:  # their roots behind the lip
		ball("Tooth", put(x, -0.285, -0.69), V((0.085, 0.15, 0.06)) * size, WHITE, head, piece="Round")
	whiskers(face, head, [(0.17 * big, put(0, y, 0).y, rise) for y, rise in ((-0.13, 0.3), (-0.17, 0.14), (-0.21, 0.0))])
	mold("Ear", (-0.6, -0.6, -0.3), (0.6, 0.7, 0.4), 0.035, ear[0], 300, 3)
	mold("EarInner", (-0.6, -0.6, -0.3), (0.6, 0.7, 0.4), 0.03, ear[1], 120, 3)
	coat("Ear", 0.1, lambda p: None if p.z < 0.03 + 0.35 * (p.x ** 2 + p.y ** 2) else (V((p.x, p.y + 0.35, 0)), 0.15, 0.02))
	for s in (1, -1):
		at, yaw, roll = ear_at
		f = Matrix.Translation(V((s * at[0], *at[1:]))) @ Matrix.Rotation(s * -yaw, 4, "Y") @ Matrix.Rotation(s * -roll, 4, "Z")
		molded("EarInner", "EarInner", PINK, molded("Ear", "Ear", fur, head, f), f @ Matrix.Translation(V((0, 0, -0.045))))
	return head


def rat_body(fur, pale, shape, box, patch, combed):  # shape(p): its distance; patch: the pale belly's middle and half sizes
	mold("Body", *box, 0.05, lambda p, step: true(shape(p), step), 1000, 5)
	mold("Belly", *box, 0.05, lambda p, step: np.maximum(true(shape(p), step) - 0.03, egg(p, *patch)), 500, 5)
	body = skin("Body")
	comb = lambda p: None if p.y > combed else (V((p.x * 0.5, -1.2, p.z * 0.5)), 0.29, LOW)
	coat("Body", 0.14, lambda p: None if p.z < 0 and egg([np.float64(c) for c in p], patch[0], [c * 1.04 for c in patch[1]]) < -0.02 else comb(p))  # bare under the patch, or it pokes through
	coat("Belly", 0.13, lambda p: comb(p) if p.z < patch[0][2] + patch[1][2] * 0.6 else None)
	molded("Body", "Body", fur)
	molded("Belly", "Belly", pale)
	return body


if WHO == "courier":  # slim, his weight in his hips; he points the way, his other paw on his belly
	FUR, PALE, SCARF = (166, 112, 76), (232, 208, 172), (52, 116, 122)
	body = rat_body(FUR, PALE, lambda p: blend(blend(egg(p, (0, 0.98, 0.08), (0.62, 0.6, 0.56)), egg(p, (0, 1.7, 0.02), (0.44, 0.75, 0.4)), 0.35), egg(p, (0, 2.35, 0), (0.38, 0.5, 0.33)), 0.2),
		((-1, 0.2, -1), (1, 3.1, 1)), ((0, 1.35, -0.5), (0.4, 0.85, 0.42)), 2.45)
	head = rat_head(FUR, (84, 48, 46), 1.1, 0.0, ((-0.04, 1.1), (0.04, 1.1)), (V((0, 0.17, -0.33)), 0.25, 0.8),
		(lambda p, step: carve(disc(0.4, 0.12)(p, step), egg((p[0], p[1], p[2] - 0.35 * (p[0] ** 2 + p[1] ** 2)), (0, 0, -0.14), (0.34, 0.34, 0.13)), 0.03), disc(0.34, 0.04)), ((0.55, 0.3, 0.2), 0.7, 0.45))
	moved(head, 1.12, (0, 0, 0), (0, 3.08, -0.06))
	cut("Tail", *tube(smooth([(0, 0.75, 0.5), (0, 0.4, 0.95), (0.15, 0.35, 1.4), (0.4, 0.6, 1.75), (0.5, 0.95, 1.95)], 28), [0.08 - 0.05 * i / 27 for i in range(28)]), math.inf)
	molded("Tail", "Tail", PINK)
	mouse_feet(FUR, (0.32, 0.75, 0.05), (0.38, 0.45, -0.05), (0.4, 0.19, 0.06), 1.1)
	open_arm("Right", (0.36, 2.4, 0), (0.88, 2.22, -0.08), (1.3, 2.62, -0.36), (1, 0.5, -0.45), (0.3, 0.1, -1), 0.2, 0.27, FUR, ((-0.35, 0.45), (-0.05, 0.45), (0.1, 1.25)))
	open_arm("Left", (-0.36, 2.4, 0), (-0.82, 1.9, 0.0), (-0.48, 1.72, -0.5), (0.85, -0.2, -0.12), (0.1, 0, 1), 0.2, 0.27, FUR, ((-0.4, 0.7), (0, 0.8), (0.4, 0.7)))

	# worn: a scarf, and a satchel of letters on a strap
	for i, (y, out, r) in enumerate(((2.55, 0.0, 0.1), (2.43, 0.05, 0.13))):
		wrap("Scarf" + str(i), body, (0, y, 0), (0.05, 1, -0.2), fold(out, r, 0.11))
		molded("Scarf", "Scarf" + str(i), SCARF)
	sheet("ScarfEnd", lambda u, v: V((-0.08 - 0.12 * v + (u - 0.5) * (0.2 + 0.14 * v), 2.42 - 0.7 * v, -0.44 - 0.1 * v - 0.05 * math.sin(v * 5))), 3, 6, 0.05)
	molded("ScarfEnd", "ScarfEnd", SCARF)
	wrap("Strap", body, (0, 1.65, 0.03), (0.62, 1, 0), strap(0.13, 0.05, 0.05))
	molded("Strap", "Strap", LEATHER)
	mold("Satchel", (-0.6, -0.6, -0.4), (0.6, 0.6, 0.4), 0.04, lambda p, step: slab(p, (0, 0, 0), (0.3, 0.24, 0.13), 0.06), 160, 1)
	mold("Flap", (-0.6, -0.6, -0.4), (0.6, 0.6, 0.4), 0.04, lambda p, step: slab(p, (0, 0.1, -0.03), (0.32, 0.17, 0.14), 0.05), 160, 1)
	hip = Matrix.Translation(V((0.74, 1.14, 0.02))) @ Matrix.Rotation(-math.pi / 2 + 0.25, 4, "Y")
	molded("Satchel", "Satchel", LEATHER, frame=hip)
	molded("Flap", "Flap", WOOD, frame=hip)
	ball("Buckle", hip @ V((0, -0.05, -0.17)), (0.09, 0.09, 0.05), BRASS, piece="Round")
	boxes("Letters", [((-0.1, 0.27, 0.02), (0.22, 0.2, 0.03)), ((0.08, 0.25, 0.06), (0.24, 0.2, 0.03))])
	molded("Letters", "Letters", (238, 228, 200), frame=hip)
	finish("Rat Courier", counts | {"Nose": 1, "Tooth": 2, "Toe": 6, "Mouth": 0, "Whiskers": 1, "Belly": 1}, 4.5, "courier", lambda side: arm(side, *at_side(side, (0.36, 2.4, 0), (0.62, -0.92, -0.35)), 0.27, PINK, 0.6, 0.2, FUR))

if WHO == "bruiser":  # a mountain with a small head, no neck and little arms, spread: come on, then
	FUR, PALE = (92, 80, 84), (186, 172, 158)
	body = rat_body(FUR, PALE, lambda p: blend(blend(egg(p, (0, 1.3, 0.1), (1.14, 0.98, 0.98)), egg(p, (0, 2.4, 0.05), (0.8, 0.95, 0.68)), 0.5), egg(p, (0, 3.25, 0), (0.52, 0.55, 0.46)), 0.35),
		((-1.5, 0.1, -1.4), (1.5, 4.1, 1.5)), ((0, 1.65, -0.85), (0.72, 1.15, 0.7)), 3.3)
	head = rat_head(FUR, (112, 66, 64), 1.3, 0.09, ((0.045, 1.3),), (V((0, 0.2, -0.33)), 0.25, 0.76),
		(lambda p, step: true(carve(blend(egg(p, (0, 0, 0.04), (0.26, 0.3, 0.1)), limb(p, (0, 0.1, 0.04), (0.02, 0.4, 0.04), 0.14, 0.03), 0.08), egg(p, (0, 0.03, -0.06), (0.18, 0.26, 0.09)), 0.03), step), lambda p, step: true(blend(egg(p, (0, 0.02, 0.05), (0.2, 0.25, 0.05)), limb(p, (0, 0.1, 0.05), (0.02, 0.32, 0.05), 0.08, 0.02), 0.06), step)), ((0.4, 0.45, 0.12), 0.35, 0.4))
	moved(head, 1.25, (0, 0, 0), (0, 3.8, -0.12))
	cut("Tail", *tube(smooth([(0, 0.9, 0.95), (0, 0.45, 1.5), (-0.25, 0.35, 2.0), (-0.7, 0.55, 2.35), (-1.1, 0.9, 2.45)], 28), [0.13 - 0.09 * i / 27 for i in range(28)]), math.inf)
	molded("Tail", "Tail", PINK)
	mouse_feet(FUR, (0.55, 0.7, 0.05), (0.6, 0.45, -0.06), (0.62, 0.24, 0.02), 1.4)

	def wrapped(elbow, wrist, fore):
		stick("Wrap", elbow.lerp(wrist, 0.55), elbow.lerp(wrist, 0.92), 0.37, (206, 190, 160), fore)
	for side, s in (("Right", 1), ("Left", -1)):
		elbow, wrist = V((s * 1.28, 2.42, -0.02)), V((s * 1.72, 2.56, -0.5))
		fore = open_arm(side, (s * 0.68, 2.85, 0), elbow, wrist, (s * 1, 0.12, -0.35), (0, 0.45, -1), 0.3, 0.36, FUR, tuple((a, 0.75) for a in (-0.55, 0, 0.55)))
		wrapped(elbow, wrist, fore)

	# worn: a wide belt, a studded strap, wrist wraps, a barrel lid for a shield on his back
	wrap("Belt", body, (0, 1.5, 0.05), (0, 1, 0), strap(0.3, 0.05, 0.07), 32)
	molded("Belt", "Belt", LEATHER)
	at, out = on(body, (0, 1.5, -4), (0, 0, 1))
	boxes("Buckle", [((0, 0, 0), (0.46, 0.4, 0.08))])
	molded("Buckle", "Buckle", BRASS, frame=Matrix.Translation(at + V((0, 0, -0.13))))
	wrap("Strap", body, (0, 2.5, 0.05), (-0.6, 1, 0), strap(0.22, 0.05, 0.06), 32)
	molded("Strap", "Strap", DARK)
	for x in (-0.35, -0.1, 0.15, 0.4):
		at, out = on(body, (x, 2.5 + 0.6 * x, -4), (0, 0, 1))
		ball("Stud", at + out * 0.12, (0.11, 0.11, 0.07), STEEL, rot=facing(at, out).to_3x3().to_4x4(), piece="Round")
	plate("Lid", [(0.92 * math.cos(i * math.tau / 24), 0.92 * math.sin(i * math.tau / 24)) for i in range(24)], 0.12)
	boxes("LidGaps", [((x, 0, 0.055), (0.025, 2 * math.sqrt(0.9 ** 2 - x ** 2), 0.02)) for x in (-0.55, -0.18, 0.18, 0.55)])
	at, out = on(body, (0, 2.15, 4), (0, 0, -1))
	back = Matrix.Translation(V((0, 2.15, at.z + 0.17))) @ Matrix.Rotation(-0.22, 4, "X")
	molded("Lid", "Lid", WOOD, frame=back)
	molded("LidGaps", "LidGaps", DARK, frame=back)
	boxes("LidBars", [((0, y, 0.08), (1.6, 0.14, 0.06)) for y in (-0.4, 0.4)])
	molded("LidBars", "LidBars", STEEL, frame=back)
	ball("LidBoss", back @ V((0, 0, 0.08)), (0.36, 0.36, 0.2), STEEL, piece="Round")

	def heavy(side):
		wrist, elbow, _, fore = arm(side, *at_side(side, (0.68, 2.85, 0), (0.78, -0.95, -0.4)), 0.36, PINK, 0.72, 0.3, FUR)
		wrapped(elbow, wrist, fore)
	finish("Rat Bruiser", counts | {"Nose": 1, "Tooth": 1, "Toe": 6, "Mouth": 0, "Whiskers": 1, "Belly": 1}, 5.2, "bruiser", heavy)
