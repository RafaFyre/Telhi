# Builds the Roach after the pencil sketches (docs/img/big-bugs/roach-front.webp and roach-side.webp): hunched, a small head, a bulbous body in two parts
# (a chest and an abdomen, pinched between), antennae with a wide gap, two pairs of long arms hanging nearly to the ground, two bent legs.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-roach.py
#   ->  assets/models/roach/: meshes/<piece>.obj, Roach.blend, sheet.png (front, left, three-quarter, back),
#       Roach.rbxmx (once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import eye_molds, eyes
from bugparts import Matrix, V, ball, cut, group, line, molded, save, stick

SKIN, LID = (104, 56, 32), (74, 39, 23)
BLACK = (8, 6, 10)
MESH_IDS = {"Body": "rbxassetid://115596983636055", "Antennae": "rbxassetid://78799837904222",
	# the bees' own, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646"}
SIDE, FRONT = 200, 228  # each sketch's pixels to a stud: the top of its head at 4.35 studs, to the ant's 3.61


def side(x, y):  # a point of the side sketch -> (y, z)
	return (1445 - y) / SIDE, (x - 765) / SIDE


# --- body: rings from behind the head to the tail. Each: its back edge and its belly edge, traced from the side sketch, and half its width in the
# front sketch's pixels
RINGS = [((612, 577), (568, 738), 105), ((680, 573), (574, 778), 152), ((760, 592), (603, 803), 180), ((820, 635), (640, 826), 186), ((852, 682), (668, 842), 172),
	((866, 716), (684, 852), 148), ((868, 744), (697, 862), 122), ((892, 752), (701, 882), 143), ((950, 795), (713, 925), 176), ((1020, 872), (736, 990), 194),
	((1068, 960), (766, 1054), 199), ((1091, 1050), (806, 1112), 188), ((1089, 1125), (860, 1168), 158), ((1060, 1180), (925, 1200), 105)]
PINCH = 6  # the ring between chest and abdomen
FOLDS = 7.8, 9.2, 10.6  # the lines across its belly, in rings
# the corners round a ring, in degrees from the middle of the belly: two close together where the wing cases end and the belly starts, set in from them
CORNERS = [0, 22, 44, 62, 70, 95, 120, 150, 180, 210, 240, 265, 290, 298, 316, 338]
AROUND = len(CORNERS)


def ring(u, fold=False):
	i = min(int(u), len(RINGS) - 2)
	(a, b, w), (c, d, x) = RINGS[i], RINGS[i + 1]
	back, belly = (V((0, *side(*V(p).lerp(V(q), u - i)))) for p, q in ((a, c), (b, d)))
	mid, half, wide = (back + belly) / 2, (belly - back) / 2, (w + (x - w) * (u - i)) / FRONT
	out = []
	for t in CORNERS:
		inner = min(t, 360 - t) < 65
		inset = (0.07 * min(max(u - PINCH, 0), 1) + (0.035 if fold else 0)) * inner
		t = math.radians(t)
		out.append(mid + half * math.cos(t) * (1 - inset) + V((wide * math.sin(t) * (1 - inset), 0, 0)))
	return out


def dome(corners, out, bulge):  # a low dome on an end: one more ring, and its middle
	mid = sum(corners, V((0, 0, 0))) / AROUND
	return [mid + (c - mid) * 0.62 + out * bulge * 0.7 for c in corners], mid + out * bulge


at = sorted([(u, False) for u in range(len(RINGS)) if min(abs(u - f) for f in FOLDS) > 0.25] + [(f + d, d == 0) for f in FOLDS for d in (-0.13, 0, 0.13)])
rings = [ring(*a) for a in at]
top, peak = dome(rings[0], V((0, *side(570, 640))) - V((0, *side(600, 655))), 0.6)
tail, tip = dome(rings[-1], V((0, *side(1005, 1212))) - V((0, *side(992, 1190))), 0.75)
rings = [top, *rings, tail]
verts = [v for r in rings for v in r] + [peak, tip]
last = len(verts) - 2 - AROUND
faces = []
for j in range(AROUND):
	k = (j + 1) % AROUND
	faces += [[last + AROUND, k, j], [last + AROUND + 1, last + j, last + k]]
	faces += [[i + j, i + k, i + AROUND + k, i + AROUND + j] for i in range(0, last, AROUND)]
cut("Body", verts, faces, math.inf)
molded("Body", "Body", SKIN)

# --- head: small, sunk into the front of the chest, no neck
eye_molds()
HEAD = V((0, *side(545, 650)))
SIZE = V((1.04, 0.76, 0.95))
head = ball("Head", HEAD, SIZE, SKIN, piece="Round")
eyes(V((0, *side(472, 650))), 0.27, LID, head, 0.72)
low = -0.2  # the mouth's height, from the head's middle
ball("Mouth", HEAD + V((0, low, -SIZE.z / 2 * math.sqrt(1 - (2 * low / SIZE.y) ** 2) + 0.03)), (0.27, 0.045, 0.12), BLACK, head)
FEELER = [(x, *side(*p)) for x, p in ((0.29, (505, 595)), (0.44, (487, 500)), (0.62, (440, 410)), (0.76, (375, 340)), (0.86, (300, 295)))]  # up and out, bending forward
BENDS = 9
STRETCH = 1.1  # downward from their tips, so their roots are inside the head (Rafa)
verts, faces = [], []
for s in (1, -1):
	xs = [FEELER[0][0] + (FEELER[-1][0] - FEELER[0][0]) * i / (BENDS - 1) for i in range(BENDS)]
	bends = [V((s * x, *(float(line([(p[0], p[k]) for p in FEELER], x)) for k in (1, 2)))) - HEAD for x in xs]
	for p in bends:
		p.y = bends[-1].y - (bends[-1].y - p.y) * STRETCH
	n = len(verts)
	for i, p in enumerate(bends):
		along = (bends[min(i + 1, BENDS - 1)] - bends[max(i - 1, 0)]).normalized()
		out = along.cross(V((0, 0, 1))).normalized()
		verts += [p + way * (0.085 - 0.07 * i / (BENDS - 1)) for way in (out, along.cross(out), -out, -along.cross(out))]
	faces += [[n + i + j, n + i + (j + 1) % 4, n + i + 4 + (j + 1) % 4, n + i + 4 + j] for i in range(0, 4 * BENDS - 4, 4) for j in range(4)] + [[n + 3, n + 2, n + 1, n], [n + 4 * BENDS - 4 + j for j in range(4)]]
assert all(sum((2 * c / d) ** 2 for c, d in zip(v, SIZE)) < 0.9 for n in (0, 4 * BENDS) for v in verts[n:n + 4]), "no gap under an antenna"
cut("Antennae", verts, faces, math.inf)
molded("Antenna", "Antennae", BLACK, head, Matrix.Translation(HEAD))


# --- two pairs of long arms from the chest, dangling. The side sketch has them mid-swing, near ones back and far ones forward: these hang between
def arm(g, main, s, shoulder, elbow, wrist):  # main: the one that strikes
	shoulder, elbow, wrist = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, wrist))
	assert (elbow - shoulder).cross(wrist - elbow).normalized().x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	ball("Shoulder", shoulder, 0.2, SKIN, stick("WeaponArm" if main else "Arm", shoulder, elbow, 0.16, SKIN, g))
	fore = stick("WeaponForearm" if main else "Forearm", elbow, wrist, 0.14, SKIN, g)
	ball("Elbow", elbow, 0.19, SKIN, fore)
	# A bar of a palm, two fingers and a thumb, held as a person's (Rafa): the thumb forward as the arm hangs, up as the forearm comes up, the palm to its side
	down = (wrist - elbow).normalized()
	thumb = (V((0, 0, -1)) + down * down.z).normalized()
	palm = thumb.cross(down) * s
	assert palm.x * s < -0.8, "the palm faces the body"
	at = lambda t, d, p: wrist + thumb * t + down * d + palm * p
	stick("Hand", at(-0.13, 0, 0), at(0.13, 0, 0), 0.15, SKIN, fore)
	for a, b in (((-0.08, 0, 0), (-0.17, 0.38, 0.06)), ((0.04, 0, 0), (0.06, 0.4, 0.08)), ((0.08, 0, 0), (0.27, 0.15, 0.1))):
		stick("Finger", at(*a), at(*b), 0.095, SKIN, fore)


for s, name in ((1, "Right"), (-1, "Left")):
	arm(group(name + "Arm"), s > 0, s, (0.74, *side(735, 700)), (1.66, 2.9, -0.2), (2.14, 1.98, -0.55))
	arm(group(name + "LowerArm"), False, s, (0.66, *side(775, 780)), (1.18, 2.36, 0.14), (1.4, 1.1, -0.02))

	g = group(name + "Leg")
	hip, knee, ankle = (V((s * x, *side(*p))) for x, p in ((0.42, (787, 978)), (0.5, (720, 1160)), (0.56, (765, 1421))))
	ball("Hip", hip, 0.24, SKIN, stick("Leg", hip, knee, 0.2, SKIN, g))
	shin = stick("Shin", knee, ankle, 0.17, SKIN, g)
	ball("Knee", knee, 0.23, SKIN, shin)
	for t in (1, -1):  # the ant's two toes (Rafa), not the sketch's blocks
		ball("Foot", ankle + V((t * 0.09, -0.03, -0.17)), (0.2, 0.18, 0.62), SKIN, g, Matrix.Rotation(t * -0.3, 4, "Y"))

save("Roach", {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Antenna": 1, "Arm": 3, "Forearm": 3, "WeaponArm": 1,
	"WeaponForearm": 1, "Hand": 4, "Finger": 12, "Leg": 2, "Shin": 2, "Foot": 4}, 5.9, MESH_IDS, "roach")
