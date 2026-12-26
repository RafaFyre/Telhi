# Builds Stickbug 2 after the pencil sketches (docs/img/big-bugs/stickbug-2-front.webp and stickbug-2-side.webp): the Stickbug's L-shaped tube with a wide ant's
# head on top (Rafa), four arms (the upper pair at the top as shoulders, the lower from the middle of the upright), its four legs, thorns, and a staff in its upper right hand (Rafa).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-stickbug-2.py [-- [two] [bare]]
#   bare: without the staff, all its hands open. two: only the upper arms (Rafa asked for each). They go in stickbug-2-bare/ and stickbug-2-two-arms/, with the same meshes
#   ->  assets/models/stickbug-2/: meshes/<piece>.obj, Stickbug 2.blend, sheet.png (front, left, three-quarter, back), bare.png (without the staff),
#       Stickbug 2.rbxmx (once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
import math, os, sys
import numpy as np
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import eye_molds, eyes, foot
from bugparts import Matrix, V, ball, cut, group, line, molded, molds, parts, save, stick, straighten

SKIN, LID, BAND, WOOD = (122, 92, 56), (94, 69, 42), (70, 50, 30), (78, 54, 36)
BLACK = (8, 6, 10)
BARE, TWO = "bare" in sys.argv, "two" in sys.argv
MESH_IDS = {"Body": "", "Tail": "", "Bands": "", "Antennae": "",
	# the bees' own eyes and foot, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646", "Foot": "rbxassetid://139683412499775"}
PX = 250  # the sketches' pixels to a stud, as the first Stickbug's


def side(x, y):  # a point of the side sketch -> (y, z)
	return (1880 - y) / PX, (620 - x) / PX


# --- body: rings round the L, from the neck to the tail. Each: the back (then upper) edge and the front (then lower) one, as traced from the
# side sketch, the upright as thick all the way, and curved as the back of a person standing well: in above the hips, then the shoulders just behind them (Rafa)
RINGS = [((503, 335), (603, 335)), ((503, 403), (603, 397)), ((511, 496), (611, 484)), ((527, 598), (625, 582)), ((544, 698), (642, 682)), ((557, 795), (657, 785)),
	((562, 889), (662, 891)), ((554, 982), (652, 998)), ((533, 1040), (641, 1055)), ((504, 1075), (631, 1102)), ((499, 1080), (626, 1130)), ((495, 1085), (580, 1205)), ((435, 1122), (485, 1243)),
	((340, 1153), (370, 1273)), ((200, 1172), (222, 1302)), ((20, 1190), (48, 1335))]
WIDE = 70  # half its width, all the way: the sketch's upright widens to the top, but he wanted it even (Rafa)
AROUND = 16
rings = []
for a, b in RINGS:
	a, b = V((0, *side(*a))), V((0, *side(*b)))
	rings.append(((a + b) / 2, (b - a) / 2, WIDE / PX))
# two thin dark grooves where he marked them, so his parts read apart: above the lower arms, and round the bend above the legs. From groove to groove
# the upper body swells and closes in again, long eggs in a row (all Rafa; he tried them squared off, and went back)
GROOVES = (3.85, 3.95), (8.79, 9)  # from, to, in rings. The lower ends on the ring that lies along the line he drew, nearly level from the side
FULL, PINCH, END = 1.17, 1.05, 0.3  # how thick, to the ring as traced: at an egg's middle, in a groove, at his top
STEPS = 14  # rings an egg
LONG, ROUND = 2, 2  # how square an egg is along the body, and the body round: 2 is an ellipse, more is squarer


def ring(u, thick):
	i = min(int(u), len(rings) - 2)
	(mid, half, wide), after = rings[i], rings[i + 1]
	return mid.lerp(after[0], u - i), half.lerp(after[1], u - i) * thick, (wide + (after[2] - wide) * (u - i)) * thick


far = [0]  # how far along the body each ring is, in studs
for a, b in zip(rings, rings[1:]):
	far.append(far[-1] + (b[0] - a[0]).length)
# from, to, and how thick there and in the middle. The last, the tail, is no egg but an even tube with a flat end (Rafa)
eggs = [(0, GROOVES[0][0], END, PINCH, FULL), (GROOVES[0][1], GROOVES[1][0], PINCH, PINCH, FULL), (GROOVES[1][1], len(rings) - 1, PINCH, PINCH, PINCH)]


def swell(egg, t):  # the ring this far down an egg, 0 to 1
	a, b, first, last, full = egg
	a, b = np.interp((a, b), range(len(far)), far)
	low = first if t < 0.5 else last
	return ring(float(np.interp(a + (b - a) * t, far, range(len(far)))), low + (full - low) * max(1 - abs(2 * t - 1) ** LONG, 0) ** (1 / LONG))


def capped(ring, out, bulge):  # a low dome on an end: one more ring, and its middle
	mid, half, wide = ring
	return (mid + out * bulge * 0.7, half * 0.62, wide * 0.62), mid + out * bulge


def loop(mid, half, wide):
	square = lambda c: math.copysign(abs(c) ** (2 / ROUND), c)
	return [mid + half * square(math.cos(t)) + V((wide * square(math.sin(t)), 0, 0)) for t in (i * math.tau / AROUND for i in range(AROUND))]


def tube(tube, start, end):  # closed at both ends: start and end are the middles there
	verts, faces = [v for r in tube for v in loop(*r)], []
	last = len(verts) - AROUND
	for j in range(AROUND):
		k = (j + 1) % AROUND
		faces += [[last + AROUND, k, j], [last + AROUND + 1, last + j, last + k]]
		faces += [[i + j, i + k, i + AROUND + k, i + AROUND + j] for i in range(0, last, AROUND)]
	return verts + [start, end], faces


# he rocks on his hips as a rider on a horse (Rafa), so the upright and the tail are apart, and meet at a dark ball in the lower groove
upper, lower, hind = ([swell(egg, (1 - math.cos(math.pi * i / STEPS)) / 2) for i in range(STEPS + 1)] for egg in eggs)
sunk = [[ring(u, PINCH - 0.12) for u in groove] for groove in GROOVES]  # the skin sinks under a groove's dark floor
end, tip = capped(hind[-1], (rings[-1][0] - rings[-2][0]).normalized(), 0.12)
cut("Tail", *tube([sunk[1][1], *hind, end], sunk[1][1][0], tip), math.inf)
top, peak = capped(upper[0], (rings[0][0] - rings[1][0]).normalized(), 0.008)
verts, faces = tube([top, *upper, *sunk[0], *lower, sunk[1][0]], peak, sunk[1][0][0])
# the sketch's thorns, down its back and its sides: blunt cones, their roots inside the body
for egg, t, turn, out in [(0, 0.35, math.pi, (0, 0.1, 1)), (0, 0.72, math.pi, (0, 0.1, 1)), (1, 0.36, math.pi, (0, 0.1, 1)), (1, 0.7, math.pi, (0, 0.35, 1))] + [
		(egg, t, s * math.pi / 2, (s, 0.25, 0.35)) for s in (1, -1) for egg, t in ((0, 0.62), (1, 0.7))]:  # which egg, how far down it, how far round from the front
	mid, half, wide = swell(eggs[egg], t)
	at, out = mid + half * math.cos(turn) + V((wide * math.sin(turn), 0, 0)), V(out).normalized()
	u = out.cross(V((0, 1, 0))).normalized()
	n, w = len(verts), out.cross(u)
	verts += [at - out * 0.06 + (u * math.cos(t) + w * math.sin(t)) * 0.085 for t in (i * math.tau / 5 for i in range(5))] + [at + out * 0.13]
	faces += [[n + i, n + (i + 1) % 5, n + 5] for i in range(5)] + [[n + 4 - i for i in range(5)]]
cut("Body", verts, faces, math.inf)
molded("Body", "Body", SKIN)
molded("Tail", "Tail", SKIN)

# --- the upper groove's dark floor
(a, b), count = GROOVES[0], 4 * AROUND
verts = [v for u, thick in ((a, PINCH - 0.2), (a, PINCH - 0.03), (b, PINCH - 0.03), (b, PINCH - 0.2)) for v in loop(*ring(u, thick))]
cut("Bands", verts, [[i + j, i + (j + 1) % AROUND, (i + AROUND + (j + 1) % AROUND) % count, (i + AROUND + j) % count] for i in range(0, count, AROUND) for j in range(AROUND)], math.inf)
molded("Bands", "Bands", BAND)

# --- head: wide, as the ant's (Rafa), right on the neck
eye_molds()
mid, half, wide = ring(sum(GROOVES[1]) / 2, PINCH - 0.07)
ball("Waist", mid, V((2 * wide, 2 * half.length, 2 * half.length)), BAND, piece="Round")  # round from the side, so it fills the lower groove however far he rocks; BugAnim turns him about it
SMALL = 0.6  # all of the head, eyes and antennae too, against the first try at it (Rafa)
HEAD, SIZE = V((0, *side(580, 285))), V((1.36, 0.98, 1.0)) * SMALL
head = ball("Head", HEAD, SIZE, SKIN, piece="Round")
eyes(HEAD + V((0, 0.03, -0.31)) * SMALL, 0.41 * SMALL, LID, head, 1.08 * SMALL)
low = -0.27 * SMALL  # the mouth's height, from the head's middle
ball("Mouth", HEAD + V((0, low, -SIZE.z / 2 * math.sqrt(1 - (2 * low / SIZE.y) ** 2) + 0.03 * SMALL)), V((0.28, 0.05, 0.12)) * SMALL, BLACK, head)
FEELER = [(0.17, 0.36, 0.0), (0.26, 0.74, -0.28), (0.42, 1.0, -0.68), (0.66, 1.13, -1.2), (0.88, 1.09, -1.68), (1.06, 0.94, -2.08)]  # from the head's middle: up, out and forward, then drooping. They reach twice as far forward as sketched (Rafa)
BENDS = 12
verts, faces = [], []
for s in (1, -1):
	xs = [FEELER[0][0] + (FEELER[-1][0] - FEELER[0][0]) * (i / (BENDS - 1)) ** 1.3 for i in range(BENDS)]
	bends = [V((s * x, *(float(line([(p[0], p[k]) for p in FEELER], x)) for k in (1, 2)))) * SMALL for x in xs]
	n = len(verts)
	assert sum((2 * c / d) ** 2 for c, d in zip(bends[0], SIZE)) < 0.9, "no gap under an antenna"
	for i, at in enumerate(bends):
		along = (bends[min(i + 1, BENDS - 1)] - bends[max(i - 1, 0)]).normalized()
		up = along.cross(V((0, 0, 1))).normalized()
		verts += [at + way * (0.11 - 0.06 * i / (BENDS - 1)) * SMALL for way in (up, along.cross(up), -up, -along.cross(up))]
	faces += [[n + i + j, n + i + (j + 1) % 4, n + i + 4 + (j + 1) % 4, n + i + 4 + j] for i in range(0, 4 * BENDS - 4, 4) for j in range(4)] + [[n + 3, n + 2, n + 1, n], [n + 4 * BENDS - 4 + j for j in range(4)]]
cut("Antennae", verts, faces, math.inf)
molded("Antenna", "Antennae", SKIN, head, Matrix.Translation(HEAD))


# --- four arms. A pair's are as long, whichever way they point
def arm(name, main, s, shoulder, to_elbow, to_wrist, upper, fore):  # main: the one with the weapon; upper, fore: their lengths
	g = group(name)
	shoulder, to_elbow, to_wrist = (V((s * x, y, z)) for x, y, z in (shoulder, to_elbow, to_wrist))
	assert to_elbow.cross(to_wrist).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	elbow = shoulder + to_elbow.normalized() * upper
	wrist = elbow + to_wrist.normalized() * fore
	ball("Shoulder", shoulder, 0.22, SKIN, stick("WeaponArm" if main else "Arm", shoulder, elbow, 0.16, SKIN, g))
	it = stick("WeaponForearm" if main else "Forearm", elbow, wrist, 0.14, SKIN, g)
	ball("Elbow", elbow, 0.18, SKIN, it)
	return it, elbow, wrist


def hanging(s, it, elbow, wrist):  # an open hand, as the Roach's: a bar of a palm, two fingers and a thumb, the thumb forward as the arm hangs
	down = (wrist - elbow).normalized()
	thumb = (V((0, 0, -1)) + down * down.z).normalized()
	palm = thumb.cross(down) * s
	at = lambda t, d, p: wrist + thumb * t + down * d + palm * p
	hand = stick("Hand", at(-0.12, 0, 0), at(0.12, 0, 0), 0.14, SKIN, it)
	fingers = [[stick("Finger", at(*a), at(*b), 0.09, SKIN, it)] for a, b in (((-0.07, 0, 0), (-0.16, 0.38, 0.06)), ((0.04, 0, 0), (0.06, 0.4, 0.08)), ((0.07, 0, 0), (0.25, 0.15, 0.1)))]
	straighten(elbow, wrist, hand, fingers[:2], fingers[2])


UPPER, LOWER = (0.33, *side(540, 400)), (0.33, *side(605, 745))
for s, name in ((-1, "Left"), (1, "Right")) if BARE else ((-1, "Left"),):  # far enough out to clear the body and the lower arms as they swing
	hanging(s, *arm(name + "Arm", s > 0, s, UPPER, (0.55, -0.98, -0.12), (0.75, -1.44, -0.6), 1.13, 1.6))
for s, name in () if TWO else ((-1, "Left"), (1, "Right")):
	hanging(s, *arm(name + "LowerArm", False, s, LOWER, (0.55, -1.14, -0.2), (0.37, -0.76, -0.72), 1.28, 1.15))
staff = None
if not BARE:  # round the staff: a palm behind it, two fingers round the outside and a thumb round the inside
	it, elbow, wrist = arm("RightArm", True, 1, UPPER, (0.55, -0.98, -0.12), (0.85, -0.45, -1.2), 1.13, 1.6)
	back = (elbow - wrist).normalized()
	LEAN = V((0.9, 6.4, 0.25)).normalized()  # the staff's, up and out
	back = (back - LEAN * back.dot(LEAN)).normalized()  # from the staff to the palm, square to it
	palm = wrist - back * 0.05
	GRIP = palm - back * 0.19
	out = LEAN.cross(back).normalized()
	out = out if out.x > 0 else -out
	hand, fingers = stick("Hand", palm - LEAN * 0.17, palm + LEAN * 0.17, 0.15, SKIN, it), []
	for high, way in ((0.11, out), (-0.11, out), (0, -out)):
		a, b, c = (palm + LEAN * high + way * w - back * f for w, f in ((0.02, 0), (0.2, 0.12), (0.14, 0.36)))
		fingers.append([stick("Finger", a, b, 0.11, SKIN, it), stick("Finger", b, c, 0.11, SKIN, it)])
	straighten(elbow, wrist, hand, fingers[:2], fingers[2])
	ground = GRIP - LEAN * (GRIP.y / LEAN.y)
	staff = stick("Weapon", ground, ground + LEAN * 6.7, 0.25, WOOD)

# --- four legs, their thighs and shins as long as the first Stickbug's and their hips as high, but the feet further back, under his weight (Rafa):
# his knees bend more to reach them
THIGH, SHIN, HIP, ANKLE = 1.414, 1.4, 2.76, 0.12
FEET = 600, 380  # where the ankles are in the side sketch: front, back
foot()
for s, name in ((1, "Right"), (-1, "Left")):
	for end, xs, hip, ankle in (("Front", (0.17, 0.24, 0.27), 575, FEET[0]), ("Back", (0.2, 0.36, 0.46), 430, FEET[1])):
		g = group(name + end + "Leg")
		hip, ankle = V((0, HIP, side(hip, 0)[1])), V((0, ANKLE, side(ankle, 0)[1]))
		down = ankle - hip
		along = (THIGH ** 2 - SHIN ** 2 + down.length_squared) / (2 * down.length)
		down.normalize()
		knee = hip + down * along + V((0, down.z, -down.y)) * -math.sqrt(THIGH ** 2 - along ** 2)  # bent forward
		assert knee.z < min(hip.z, ankle.z), "the knee bends forward"
		hip.x, knee.x, ankle.x = (s * x for x in xs)
		ball("Hip", hip, 0.19, SKIN, stick("Leg", hip, knee, 0.16, SKIN, g))
		shin = stick("Shin", knee, ankle, 0.14, SKIN, g)
		ball("Knee", knee, 0.2, SKIN, shin)
		ball("Ankle", ankle, 0.14, SKIN, shin)
		molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((ankle.x, 0.055, ankle.z - 0.17))), (0.31, 0.275, 0.495))  # flat and long

# he stands on his feet: his weight, without the staff, is over the middle third of where they reach
weight = at = 0
for p in parts:
	if p is not staff:
		verts, faces, _, size = molds[p["piece"]]
		verts = [p["cf"] @ V([c * a / b for c, a, b in zip(v, p["size"], size)]) for v in verts]
		for f in faces:
			for i in range(1, len(f) - 1):
				a, b, c = (verts[k] for k in (f[0], f[i], f[i + 1]))
				v = a.dot(b.cross(c)) / 6
				weight, at = weight + v, at + v * (a.z + b.z + c.z) / 4
feet = [p["cf"].translation.z + e * p["size"].z / 2 for p in parts if p["name"] == "Foot" for e in (1, -1)]
over = (at / weight - min(feet)) / (max(feet) - min(feet))
print("weight at", round(at / weight, 2), "feet from", round(min(feet), 2), "to", round(max(feet), 2), "->", round(over, 2))
assert 1 / 3 < over < 2 / 3, "his feet carry him"

counts = {"Body": 1, "Tail": 1, "Waist": 1, "Bands": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Antenna": 1, "Arm": 1 if TWO else 3, "Forearm": 1 if TWO else 3, "WeaponArm": 1,
	"WeaponForearm": 1, "Hand": 2 if TWO else 4, "Finger": (6 if TWO else 12) + (0 if BARE else 3), "Leg": 4, "Shin": 4, "Foot": 4, "Weapon": 0 if BARE else 1}
save("Stickbug 2" + " Two Arms" * TWO + " Bare" * BARE, counts, 7.9, MESH_IDS, "stickbug2", [] if BARE else [staff])
