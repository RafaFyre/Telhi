# Builds the Stickbug after the pencil sketches (docs/img/big-bugs/stickbug-front.webp and stickbug-side.webp): one L-shaped tube for a body, no head
# (its face is on the tube, above the bend), two long arms from behind the face, four thin legs, and a staff.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-stickbug.py
#   ->  assets/models/stickbug/: meshes/<piece>.obj, Stickbug.blend, sheet.png (front, left, three-quarter, back), bare.png (without the staff),
#       Stickbug.rbxmx (once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import eye_molds, eyes, foot
from bugparts import Matrix, V, ball, cut, group, line, molded, save, stick, straighten

SKIN, LID, WOOD = (122, 92, 56), (94, 69, 42), (78, 54, 36)
BLACK = (8, 6, 10)
MESH_IDS = {"Body": "", "Antennae": "",
	# the bees' own eyes and foot, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646", "Foot": "rbxassetid://139683412499775"}
PX = 250  # the sketches' pixels to a stud: makes it 6.1 studs tall, to the ant's 3.61


def side(x, y):  # a point of the side sketch -> (y, z)
	return (1690 - y) / PX, (800 - x) / PX


# --- body: rings round the L, from the top of the upright to the tail. Each: the back (then upper) edge and the front (then lower) one, as
# traced from the side sketch, and half its width, from the front one
RINGS = [((870, 190), (1028, 180), 100), ((848, 300), (1000, 290), 90), ((826, 480), (984, 470), 81), ((808, 600), (976, 600), 79), ((800, 700), (969, 700), 77),
	((796, 790), (961, 800), 77), ((788, 850), (943, 905), 77), ((781, 878), (908, 985), 77), ((774, 888), (852, 1028), 77), ((758, 893), (780, 1040), 77),
	((650, 905), (672, 1056), 77), ((500, 928), (520, 1083), 78), ((350, 950), (368, 1112), 80), ((200, 972), (210, 1145), 82)]
AROUND = 14
rings = []
for a, b, wide in RINGS:
	a, b = V((0, *side(*a))), V((0, *side(*b)))
	rings.append(((a + b) / 2, (b - a) / 2, wide / PX))


def capped(ring, out, bulge):  # a low dome on an end: one more ring, and its middle
	mid, half, wide = ring
	return (mid + out * bulge * 0.7, half * 0.62, wide * 0.62), mid + out * bulge


top, peak = capped(rings[0], (rings[0][0] - rings[1][0]).normalized(), 0.1)
tail, tip = capped(rings[-1], (rings[-1][0] - rings[-2][0]).normalized(), 0.14)
verts, faces = [], []
for mid, half, wide in [top, *rings, tail]:
	verts += [mid + half * math.cos(t) + V((wide * math.sin(t), 0, 0)) for t in (i * math.tau / AROUND for i in range(AROUND))]
last = len(verts) - AROUND
verts += [peak, tip]
for j in range(AROUND):
	k = (j + 1) % AROUND
	faces += [[last + AROUND, k, j], [last + AROUND + 1, last + j, last + k]]
	faces += [[i + j, i + k, i + AROUND + k, i + AROUND + j] for i in range(0, last, AROUND)]
cut("Body", verts, faces, math.inf)
molded("Body", "Body", SKIN)

# --- face: on the upright, above the bend
eye_molds()
eyes(V((0, *side(952, 705))), 0.225, LID, size=0.78)  # the bees' eyes (Rafa), as big and as close together as sketched
ball("Mouth", (0, *side(947, 855)), (0.26, 0.04, 0.12), BLACK)
LOWER = 75  # how far under the sketch's they are, in its pixels: just above the eyelids (Rafa)
FEELER = [(x, *side(at[0], at[1] + LOWER)) for x, at in ((0.13, (940, 545)), (0.27, (990, 470)), (0.46, (1045, 420)), (0.68, (1110, 405)), (0.89, (1185, 418)), (1.06, (1250, 450)))]  # up, out and forward, then drooping
BENDS = 12
verts, faces = [], []
for s in (1, -1):
	xs = [FEELER[0][0] + (FEELER[-1][0] - FEELER[0][0]) * (i / (BENDS - 1)) ** 1.3 for i in range(BENDS)]
	bends = [V((s * x, *(float(line([(p[0], p[k]) for p in FEELER], x)) for k in (1, 2)))) for x in xs]
	n = len(verts)
	for i, at in enumerate(bends):
		along = (bends[min(i + 1, BENDS - 1)] - bends[max(i - 1, 0)]).normalized()
		up = along.cross(V((0, 0, 1))).normalized()
		verts += [at + way * (0.05 - 0.028 * i / (BENDS - 1)) for way in (up, along.cross(up), -up, -along.cross(up))]
	faces += [[n + i + j, n + i + (j + 1) % 4, n + i + 4 + (j + 1) % 4, n + i + 4 + j] for i in range(0, 4 * BENDS - 4, 4) for j in range(4)] + [[n + 3, n + 2, n + 1, n], [n + 4 * BENDS - 4 + j for j in range(4)]]
cut("Antennae", verts, faces, math.inf)
molded("Antenna", "Antennae", SKIN)

# --- the staff, as tall as it is: leaning in and forward to the ground
STAFF = V((2.32, 6.34, 0.4)), V((1.52, 0, -1.16))
staff = stick("Weapon", *STAFF, 0.21, WOOD)
GRIP = STAFF[1].lerp(STAFF[0], 0.625)

# --- two long arms from behind the face, the elbows far back
SHOULDER = V((0.27, *side(850, 750)))


def arm(s, elbow, wrist):
	g = group(("Right" if s > 0 else "Left") + "Arm")
	shoulder = V((s * SHOULDER.x, SHOULDER.y, SHOULDER.z))
	print("arm", round((elbow - shoulder).length, 2), round((wrist - elbow).length, 2))
	ball("Shoulder", shoulder, 0.2, SKIN, stick("WeaponArm" if s > 0 else "Arm", shoulder, elbow, 0.15, SKIN, g))
	fore = stick("WeaponForearm" if s > 0 else "Forearm", elbow, wrist, 0.13, SKIN, g)
	ball("Elbow", elbow, 0.17, SKIN, fore)
	return fore


# his right, round the staff: a palm behind it, two fingers round the outside and a thumb round the inside
up = (STAFF[0] - STAFF[1]).normalized()
elbow = V((1.07, *side(530, 790)))
back = elbow - GRIP
back = (back - up * back.dot(up)).normalized()  # from the staff to the palm, square to it
out = up.cross(back).normalized()
out = out if out.x > 0 else -out
palm = GRIP + back * 0.17
fore = arm(1, elbow, palm + back * 0.05)
hand, fingers = stick("Hand", palm - up * 0.17, palm + up * 0.17, 0.15, SKIN, fore), []
for high, way in ((0.11, out), (-0.11, out), (0, -out)):
	a, b, c = (palm + up * high + way * w - back * f for w, f in ((0.02, 0), (0.18, 0.1), (0.13, 0.31)))
	fingers.append([stick("Finger", a, b, 0.11, SKIN, fore), stick("Finger", b, c, 0.11, SKIN, fore)])
straighten(elbow, palm + back * 0.05, hand, fingers[:2], fingers[2])

# his left, hanging open: a bar of a palm, two fingers down and a thumb in
elbow, wrist = V((-1.1, 3.34, 0.98)), V((-1.6, 2.36, -0.03))
fore = arm(-1, elbow, wrist)
hand = stick("Hand", wrist + V((-0.07, 0.01, 0)), wrist + V((0.09, -0.03, 0)), 0.14, SKIN, fore)
fingers = [[stick("Finger", wrist + V(a), wrist + V(b), 0.085, SKIN, fore)] for a, b in (((-0.06, 0, 0), (-0.24, -0.38, -0.1)), ((0.03, 0, 0), (-0.04, -0.4, -0.12)), ((0.05, 0, 0), (0.24, -0.1, -0.08)))]
straighten(elbow, wrist, hand, fingers[:2], fingers[2])

# --- four thin legs, standing as the sketch's two planted ones do: the knee forward of the hip, the foot under the knee. Thighs are all as long,
# shins too, and the hips level, or a pair of feet would hang over the ground in its walk (Walk.gaits.stickbug)
foot()
for s, name in ((1, "Right"), (-1, "Left")):
	for end, xs, points in (("Front", (0.17, 0.24, 0.27), ((795, 1000), (965, 1310), (975, 1660))), ("Back", (0.2, 0.36, 0.46), ((650, 1000), (818.8, 1310.7), (795, 1660)))):
		g = group(name + end + "Leg")
		hip, knee, ankle = (V((s * x, *side(*at))) for x, at in zip(xs, points))
		ball("Hip", hip, 0.19, SKIN, stick("Leg", hip, knee, 0.16, SKIN, g))
		shin = stick("Shin", knee, ankle, 0.14, SKIN, g)
		ball("Knee", knee, 0.2, SKIN, shin)
		ball("Ankle", ankle, 0.14, SKIN, shin)
		molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((ankle.x, 0.055, ankle.z - 0.17))), (0.31, 0.275, 0.495))  # flat and long

save("Stickbug", {"Body": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Antenna": 1, "Arm": 1, "Forearm": 1, "WeaponArm": 1,
	"WeaponForearm": 1, "Hand": 2, "Finger": 9, "Leg": 4, "Shin": 4, "Foot": 4, "Weapon": 1}, 6.7, MESH_IDS, "stickbug", [staff])
