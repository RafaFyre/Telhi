# Builds the Bee after the pencil sketch (docs/img/big-bugs/bee.png, 67 px = 1 stud): Bumblebee's head, fur and colors on a small
# body of two lobes, with thin limbs, four arms, and Mereum's draped wings in sky blue.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-bee.py
#   ->  assets/models/bee/: meshes/<piece>.obj, Bee.blend, sheet.png (front, left, three-quarter, back), Bee.rbxmx (once MESH_IDS is filled)
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import DARK, MANE, SKIN, bee_head, foot, grow, leg_fur, near, skins
from bugparts import Matrix, V, ball, blend, cut, egg, group, hang, keep, mold, molded, save, stick
import numpy as np

WING, VEIN, WING_CLEAR = (105, 195, 255), (45, 135, 215), 0.3
MESH_IDS = {"Body": "rbxassetid://100685527175534", "Mane": "rbxassetid://93583338286056", "RightWing": "rbxassetid://112580820930729", "RightVeins": "rbxassetid://96470972083285", "LeftWing": "rbxassetid://118733191555027", "LeftVeins": "rbxassetid://115778159180869",
	# the rest are Bumblebee's own meshes, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646", "Antennae": "rbxassetid://107243245960517",
	"LegFur": "rbxassetid://107500725635924", "LegStripe": "rbxassetid://93380448587076", "Foot": "rbxassetid://139683412499775"}

TALL = 3.61 * 1.1  # the top of its head: 11 to the ant's 10 (build-ant.py's tops out at 3.61), from Rafa
HEAD = V((0, TALL - 0.44, -0.5))
CHEST = V((0, 2.8, 0.1))
SHOULDER, TO_ELBOW, TO_WRIST = V((0.78, 3.0, 0.1)), V((0.34, -0.5, 0.06)), V((0.31, -0.5, -0.22))
LOW_ARM = V((0.56, 2.22, 0.05)), V((0.25, -0.37, 0.04)), V((0.24, -0.34, -0.16))  # the same of the lower pair, traced from Rafa's purple line
HIP, KNEE, ANKLE = V((0.38, 1.45, 0.12)), V((0.45, 0.82, -0.08)), V((0.47, 0.2, 0.1))

# --- body: a round chest, and a narrower abdomen tapering down between the legs
mold("Body", (-1, 0.6, -0.9), (1, 3.9, 1.1), 0.04,
	lambda p, step: blend(egg(p, CHEST, (0.86, 0.84, 0.7)), egg(p, (0, 1.65, 0.15), (0.48, 0.8, 0.5)), 0.08), 600, 4)
assert abs(bee_head(HEAD)["cf"].translation.y + 0.44 - TALL) < 0.01


def chest(z):  # the two stripes on the chest, rising to the back, traced from Rafa's purple lines: the upper's middle and half height, the lower's
	return 3.26 + 0.6 * z + 0.3 * z ** 2, 0.19 + (0.22 if z > 0 else 0.06) * z, 2.51 + 0.28 * z, 0.12  # wide enough for a whole row of clumps, or they look broken


def is_brown(p):  # stripes all the way round: those two, and two level ones on the abdomen
	upper, up, lower, low = chest(p.z)
	return abs(p.y - upper) < up or abs(p.y - lower) < low or 1.68 < p.y < 1.96 or 1.1 < p.y < 1.36


HANG = 0.1  # a clump shows this much lower than its root


def between(p):  # how far up the yellow between the chest's stripes a clump shows, 0 to 1, on his front; None elsewhere
	upper, up, lower, low = chest(p.z)
	f = (p.y - HANG - lower - low) / (upper - up - lower - low)
	return f if p.z < -0.1 and 0 <= f <= 1 else None


def bare(p):  # under the head, arms and legs
	at = V((abs(p.x), p.y, p.z))
	return (p - HEAD).length < 0.5 or near(at, SHOULDER, SHOULDER + TO_ELBOW) < 0.13 or near(at, HIP, KNEE) < 0.15


def comb(p):
	return (p - HEAD).normalized() + V((0, -0.5, 0))


def coat(p):
	if bare(p) or between(p) is not None:
		return None
	over = p.z < -0.1 and 0 < p.y - HANG - chest(p.z)[0] + chest(p.z)[1] < 0.15  # the upper stripe's lowest clumps: short, to leave the rows below in sight
	return fur["Mane" if is_brown(p - V((0, HANG, 0))) else "Body"], comb(p), 0.2 if over else 0.3


def rows(p):  # Rafa wants at least two rows of yellow clumps between the chest's stripes: three, as the stripe above hangs over the first
	f = between(p)
	if f is not None and not bare(p) and min(abs(f - row) for row in (0.15, 0.53, 0.91)) < 0.07:
		return fur["Body"], comb(p), 0.25


fur = skins(is_brown)
grow("Body", 0.165, coat)
grow("Body", 0.135, rows, size=0.175)
for name, color in (("Body", SKIN), ("Mane", MANE)):
	keep(name, *fur[name])
	molded(name, name, color)

# --- thin limbs in Bumblebee's striped leg fur
leg_fur()
foot()


def furry(name, a, b, width, parent):  # a rod in fur, from a to b
	rod = stick(name, a, b, width, MANE, parent)
	scale = (width * 1.67, (b - a).length / 0.87, width * 1.67)
	molded("Fur", "LegFur", MANE, rod, hang(a, b), scale)
	molded("Stripe", "LegStripe", SKIN, rod, hang(a, b), scale)
	return rod


def arm(g, main, s, size, shoulder, to_elbow, to_wrist):  # main: the one that strikes. size: how thick, and how big its hand
	assert to_elbow.cross(to_wrist).normalized().x > 0.8, "the elbow folds forward, not sideways (BugAnim bends it the way it's bent at rest)"
	shoulder, to_elbow, to_wrist = (V((s * v.x, v.y, v.z)) for v in (shoulder, to_elbow, to_wrist))
	elbow, d = shoulder + to_elbow, to_wrist.normalized()
	wrist = elbow + to_wrist
	furry("WeaponArm" if main else "Arm", shoulder, elbow, 0.19 * size, g)
	f = furry("WeaponForearm" if main else "Forearm", elbow, wrist, 0.18 * size, g)
	ball("Elbow", elbow, 0.2 * size, MANE, f)
	hand = wrist + d * 0.12 * size  # the ant's hand, black
	ball("Hand", hand, 0.27 * size, DARK, f)
	for way, long in ((d + V((0, 0, -0.35)), 0.34), (d + V((0, 0, 0.15)), 0.34), (d * 0.7 + V((s * -0.2, 0, -0.7)), 0.29)):
		stick("Finger", hand, hand + way.normalized() * long * size, 0.1 * size, DARK, f)


for s, side in ((1, "Right"), (-1, "Left")):
	arm(group(side + "Arm"), s > 0, s, 1, SHOULDER, TO_ELBOW, TO_WRIST)
	arm(group(side + "LowerArm"), False, s, 0.65, *LOW_ARM)

	g = group(side + "Leg")
	hip, knee, ankle = (V((s * v.x, v.y, v.z)) for v in (HIP, KNEE, ANKLE))
	furry("Leg", hip, knee, 0.22, g)
	ball("Knee", knee, 0.22, MANE, furry("Shin", knee, ankle, 0.21, g))
	molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((s * 0.49, 0.12, -0.02))) @ Matrix.Rotation(s * -0.15, 4, "Y"), (0.6, 0.6, 0.6))

# --- wings: Mereum's (build-mereum.py), draped from the back and hanging out at the sides, with the sketch's round tips.
# Rows of (y, inner x, inner z, outer x, outer z), down to the tip
ROWS = [(3.4, 0.1, 0.82, 0.5, 0.7), (2.9, 0.06, 1.06, 0.95, 0.86), (2.2, 0.1, 1.16, 1.22, 0.92), (1.5, 0.25, 1.2, 1.36, 0.96),
	(0.95, 0.46, 1.24, 1.34, 1.04), (0.6, 0.68, 1.27, 1.2, 1.14), (0.45, 0.93, 1.26, 0.97, 1.25)]


def curve(t):  # a smooth line through the rows, t from 0 to 1
	p = np.array([2 * np.array(ROWS[0]) - ROWS[1], *ROWS, 2 * np.array(ROWS[-1]) - ROWS[-2]])
	i = min(int(t * (len(ROWS) - 1)), len(ROWS) - 2)
	u = t * (len(ROWS) - 1) - i
	a, b, c, d = p[i:i + 4]
	return (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3) / 2


def tube(shape, pts, radii, sides=5):  # a round rod through pts, added to shape
	verts, faces = shape
	n, side = len(verts), V((1, 0, 0))
	for i, p in enumerate(pts):
		along = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		side = (side - along * side.dot(along)).normalized()
		verts += [p + (side * math.cos(a) + along.cross(side) * math.sin(a)) * radii[i] for a in (k * math.tau / sides for k in range(sides))]
	for i in range(len(pts) - 1):
		faces += [[n + i * sides + k, n + i * sides + (k + 1) % sides, n + (i + 1) * sides + (k + 1) % sides, n + (i + 1) * sides + k] for k in range(sides)]
	faces += [list(range(n, n + sides)), list(range(len(verts) - sides, len(verts)))]


for s, side in ((1, "Right"), (-1, "Left")):
	g = group(side + "Wing")

	def at(u, v, off=0):  # on the wing: u across it from the middle of its back, v down it; bowed out
		y, xi, zi, xo, zo = curve(v)
		u = 0.5 + (u - 0.5) * 0.81  # narrower than the rows, about its middle: 10% off, twice (Rafa)
		return V((s * (xi + (xo - xi) * u), y, zi + (zo - zi) * u + 0.5 * (xo - xi) * u * (1 - u) + off))

	down, across = 18, 6
	w = across + 1
	verts = [at(u / across, v / down, off) for off in (-0.01, 0.01) for v in range(down + 1) for u in range(w)]
	n = len(verts) // 2
	faces = [[o + v * w + u, o + v * w + u + 1, o + v * w + u + w + 1, o + v * w + u + w] for o in (0, n) for v in range(down) for u in range(across)]
	rim = list(range(w)) + [v * w + across for v in range(1, down + 1)] + [down * w + u for u in range(across - 1, -1, -1)] + [v * w for v in range(down - 1, 0, -1)]
	faces += [[a, b, b + n, a + n] for a, b in zip(rim, rim[1:] + rim[:1])]
	cut(side + "Wing", verts, faces, math.inf)
	molded("Wing", side + "Wing", WING, g)["clear"] = WING_CLEAR

	veins = ([], [])
	for u, thick in ((1, 0.028), (0.5, 0.024), (0, 0.02)):  # both edges and the midrib
		tube(veins, [at(u, v / down) for v in range(down + 1)], [thick * (1 - 0.4 * v / down) for v in range(down + 1)])
	for v in (0.2, 0.38, 0.56, 0.72):  # branches, sweeping down from the midrib to each edge
		for edge in (1, 0):
			tube(veins, [at(0.5 + (edge - 0.5) * t / 5, v + 0.13 * (t / 5) ** 0.7) for t in range(6)], [0.018 - 0.001 * t for t in range(6)], 4)
	cut(side + "Veins", *veins, math.inf)
	molded("Vein", side + "Veins", VEIN, g)
	ball("WingRoot", (s * 0.3, 3.38, 0.72), (0.4, 0.2, 0.24), VEIN, g)

save("Bee", {"Body": 1, "Mane": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Arm": 3, "Forearm": 3,
	"WeaponArm": 1, "WeaponForearm": 1, "Hand": 4, "Finger": 12, "Leg": 2, "Shin": 2, "Foot": 2, "Stripe": 12, "Fur": 12, "Wing": 2, "Vein": 2, "WingRoot": 2,
	"Antenna": 1}, 4.9, MESH_IDS, "bee")
