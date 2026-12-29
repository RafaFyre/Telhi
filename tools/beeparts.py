# Shared by the bees' build scripts (build-bumblebee.py, build-bee.py): their colors, head, fur, furry legs and feet. The Stickbug (build-stickbug.py) has their eyes.
import math, random
from bugparts import Matrix, V, ball, cut, keep, load, molded, molds, root, sphere, turned

SKIN, MANE, DARK, LID = (240, 200, 40), (58, 40, 24), (25, 25, 25), (52, 48, 48)
WHITE, BLACK = (245, 242, 235), (8, 6, 10)


EYE = 0.52


def eye_molds():
	# The eyelid: a dome round the eyeball's own middle, just outside it, with a rounded rim. One mesh serves both eyes
	RIM, AROUND = 0.085, 16  # how high over the eye's middle it ends; corners a ring
	dome = [(math.sin(a), math.cos(a)) for a in (i / 3 * math.acos(RIM / (EYE / 2 + 0.025)) for i in range(1, 4))]
	rings = [(r * (EYE / 2 + 0.025), y * (EYE / 2 + 0.025)) for r, y in dome] + [(0.262, RIM - 0.012), (0.23, RIM - 0.012)]
	verts = [V((0, EYE / 2 + 0.025, 0))] + [V((r * math.cos(j * math.tau / AROUND), y, r * math.sin(j * math.tau / AROUND))) for r, y in rings for j in range(AROUND)]
	verts.append(V((0, RIM - 0.012, 0)))
	faces = []
	for j in range(AROUND):
		k = (j + 1) % AROUND
		faces += [[0, 1 + k, 1 + j], [len(verts) - 1, len(verts) - 1 - AROUND + j, len(verts) - 1 - AROUND + k]]
		for i in range(1, 1 + (len(rings) - 1) * AROUND, AROUND):
			faces += [[i + j, i + k, i + AROUND + k], [i + j, i + AROUND + k, i + AROUND + j]]
	assert all((verts[b] - verts[a]).cross(verts[c] - verts[a]).dot((verts[a] + verts[b] + verts[c]) / 3 - V((0, 0.15, 0))) > 0 for a, b, c in faces), "every side faces out"
	keep("Eyelid", verts, faces)
	sphere("Round", 12, 8)  # a rounder ball than the joints', for what is looked at: head, eyes, wings


def eyes(middle, apart, lid, parent=root, size=1, arch=0, roomy=1, slant=0):  # apart: how far each is from the middle; size: 1 is the bees'; arch: how far the lids tip back (radians), so their edge curves up from the front; roomy: how many times bigger the lids are, to clear a pupil they come down over; slant: how far they tip down to the middle (radians), for an angry look
	for s, side in ((1, "Right"), (-1, "Left")):
		eye = middle + V((s * apart, 0, 0))
		ball("Eye", eye, EYE * size, WHITE, parent, piece="Round")
		ball("Pupil", eye + V((s * -0.025, 0, -0.24)) * size, V((0.19, 0.19, 0.1)) * size, BLACK, parent, piece="Round")
		molded(side + " Eyelid", "Eyelid", lid, parent, Matrix.Translation(eye) @ Matrix.Rotation(s * slant, 4, "Z") @ Matrix.Rotation(arch, 4, "X"), (size * roomy,) * 3)


def antennae(HEAD, head, size=1):
	# Antennae: the ant's, pointed and bent forward, both in one mesh; thinner and further apart than its own. Thinning flattens
	# their bend, so they lean forward to make up for it
	APART = 0.11  # how far each is moved out from where thinning leaves it
	verts, faces = load("mereum/meshes/Antennae.obj", (0, 10.5, -0.35))  # between their two roots
	assert min(abs(v.x) for v in verts) > 0.1, "two antennae, one each side"
	cut("Antennae", [V((v.x * 0.45 + math.copysign(APART, v.x), v.y * 0.32, v.z * 0.45)) for v in verts], faces, 160)
	molded("Antenna", "Antennae", DARK, head, Matrix.Translation(HEAD + V((0, 0.35, -0.1)) * size) @ Matrix.Rotation(-0.28, 4, "X"), (size,) * 3)


def bee_head(HEAD):  # a dark face, its round eyes out at the sides
	eye_molds()
	head = ball("Head", HEAD, (1.15, 0.88, 0.95), DARK, piece="Round")
	eyes(HEAD + V((0, 0, -0.22)), 0.52, LID, head)
	antennae(HEAD, head)
	ball("Mouth", HEAD + V((0, -0.23, -0.4)), (0.34, 0.06, 0.1), BLACK, head)
	return head


# --- fur: pointed clumps
def triangles(piece):
	verts, faces, middle, _ = molds[piece]
	return [v + middle for v in verts], [[f[0], f[i], f[i + 1]] for f in faces for i in range(1, len(f) - 1)]


def grow(piece, apart, style, seed=1, size=None):
	# Roots clumps all over a piece, this far apart, as wide as if they were size apart. style(p): None to leave p bare, else the (verts, faces) to add its clump to, the way to comb it and its length
	rng = random.Random(seed)
	verts, tris = triangles(piece)
	roots = []
	for t in rng.choices(tris, [(verts[b] - verts[a]).cross(verts[c] - verts[a]).length for a, b, c in tris], k=20000):
		a, b, c = (verts[i] for i in t)
		u, v = rng.random(), rng.random()
		if u + v > 1:
			u, v = 1 - u, 1 - v
		p = a + (b - a) * u + (c - a) * v
		how = style(p)
		if not how or any((p - q).length < apart for q in roots):
			continue
		roots.append(p)
		(vs, fs), comb, long = how
		out = (b - a).cross(c - a).normalized()
		comb = (comb - out * comb.dot(out)).normalized()
		comb = (comb + out.cross(comb) * rng.uniform(-0.35, 0.35)).normalized()
		side = out.cross(comb)
		long *= rng.uniform(0.8, 1.2)
		wide = rng.uniform(0.66, 0.855) * (size or apart)
		n = len(vs)
		# a three-sided tuft, bent once on its way to the point: two sides meeting in a ridge on top, one under them. Its root is open, inside the skin
		for at, w in ((p - out * 0.06 - comb * 0.1, 1), (p + comb * long * 0.45 + out * long * 0.3, 0.8)):
			vs += [at + side * wide * w, at + out * wide * 0.6 * w, at - side * wide * w]
		vs.append(p + comb * long + out * long * 0.42)
		for i in range(3):
			j = (i + 1) % 3
			fs += [[n + i, n + j, n + 3 + j], [n + i, n + 3 + j, n + 3 + i], [n + 3 + i, n + 3 + j, n + 6]]
	print("tufts", piece, len(roots))


def stripe(piece, brown, yellow, bands, top, end, long, skin_end=None):  # clumps grow from top to end; the skin under them goes on to skin_end
	skin_end = end if skin_end is None else skin_end
	verts, tris = triangles(piece)
	out = [V((0, 0, 0)) for _ in verts]
	for a, b, c in tris:
		for i in (a, b, c):
			out[i] += (verts[b] - verts[a]).cross(verts[c] - verts[a])
	lit = lambda y: any(low < y < high for low, high in bands)
	fur = {}
	for name, want in ((brown, False), (yellow, True)):  # the skin under the fur, lifted just clear of the arm's own
		under = [t for t in tris if (y := sum(verts[i].y for i in t) / 3) > skin_end and lit(y) == want]
		used = {i: at for at, i in enumerate(dict.fromkeys(i for t in under for i in t))}
		fur[want] = ([verts[i] + out[i].normalized() * 0.02 for i in used], [[used[i] for i in t] for t in under])
	grow(piece, 0.205, lambda p: (fur[lit(p.y)], V((0, -1, 0)), long) if end < p.y < top else None)
	keep(brown, *fur[False])
	keep(yellow, *fur[True])


def near(p, a, b):  # how far p is from the line a..b
	t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
	return (p - a - (b - a) * t).length


def skins(brown):  # the Body's skin in two meshes, by color: where brown(p), it's the Mane's. Clumps are then added to both
	fur = {"Body": ([], []), "Mane": ([], [])}
	verts, tris = triangles("Body")
	for t in tris:
		a, b, c = (verts[i] for i in t)
		middle = (a + b + c) / 3
		vs, fs = fur["Mane" if brown(middle) else "Body"]
		fs.append([len(vs), len(vs) + 1, len(vs) + 2])
		vs += [a, b, c]
	return fur


def leg_fur():  # thigh and shin are as long, so the same two meshes cover all four
	LEG = 0.87
	TOP, TALL = 0.33, 1.37  # a rod from TOP down, with rings of corners where the stripe starts and ends. It ends short, inside the foot
	turned("Leg", [((TOP - y) / TALL - 0.5, r) for y, r in ((0.2, 0.25), (-0.1, 0.33), (-0.4, 0.31), (-0.9, 0.26))])
	verts, tris = triangles("Leg")
	cut("Leg", [V((v.y, TOP - (v.x + 0.5) * TALL, v.z)) for v in verts], tris, math.inf)
	stripe("Leg", "LegFur", "LegStripe", [(-0.4, -0.1)], 0.3, -LEG * 0.6, 0.28, -2)
	del molds["Leg"]  # its fur covers all of it


def foot():
	# The foot: a block narrowing to the heel. Corners: front then back, each left-bottom, right-bottom, right-top, left-top
	FOOT = [V((x * wide / 2, y, z)) for z, wide in ((-0.525, 0.74), (0.525, 0.44)) for x, y in ((-1, -0.2), (1, -0.2), (1, 0.2), (-1, 0.2))]
	sides = [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
	assert all((FOOT[b] - FOOT[a]).cross(FOOT[c] - FOOT[a]).dot(FOOT[a] + FOOT[c]) > 0 for a, b, c, _ in sides), "every side faces out"
	keep("Foot", FOOT, sides)
