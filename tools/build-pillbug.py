# Builds the Pillbug after the pencil sketches (docs/img/big-bugs/pillbug-naked.webp, pillbug-front.webp and pillbug-side.webp): short, with long antennae,
# four arms and two legs; and its shell, worn over it: a corrugated ball, wound tight, open in front like a sallet helmet over a jutting jaw.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-pillbug.py
#   Add  -- eyes  for the version whose shell shows the eyes, not the mouth (into assets/models/pillbug-eyes/). Of the meshes only Shell.obj and Gap.obj differ
#   ->  assets/models/pillbug/: meshes/<piece>.obj, meshes/gear/ (the shell's), Pillbug.blend, sheet.png (front, left, three-quarter, back), bare.png (naked),
#       Pillbug.rbxmx (naked, once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import DARK as SKIN, LID, eye_molds, eyes  # the bees' black and eyelids (Rafa)
from bugparts import Matrix, V, ball, blend, cut, egg, group, line, mold, molded, parts, molds, save, sphere, stick

EYES = "eyes" in sys.argv  # the version whose shell shows the eyes
SHELL = (84, 92, 106)
BLACK = (8, 6, 10)
MESH_IDS = {"Body": "", "Antennae": "", "Joint": "",
	# the bees' own, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646"}

# --- naked: 344 of that sketch's pixels to a stud, which puts its mouth where the shell's opening is
# a chest and an abdomen, as broad for its height as the Roach's (Rafa), not the sketch's narrow pill
mold("Body", (-0.9, 1.2, -0.8), (0.9, 3.2, 0.9), 0.04, lambda p, step: blend(egg(p, (0, 2.46, -0.02), (0.58, 0.36, 0.42)), egg(p, (0, 1.99, 0.1), (0.64, 0.45, 0.47)), 0.1), 200, 4)
molded("Body", "Body", SKIN)
eye_molds()
sphere("Joint", 8, 4)  # a plainer Ball, 48 triangles to its 80: with the shell on, it has to stay about as low-poly as the Beetle (Rafa)
HEAD, SIZE = V((0, 2.81, -0.38)), V((0.86, 0.68, 0.78))
# with the eyes showing, its head is as dark as the opening behind it, so only they stand out (Rafa)
head = ball("Head", HEAD, SIZE, BLACK if EYES else SKIN, piece="Round")
eyes(HEAD + V((0, 0.17, -0.17)), 0.38 if EYES else 0.3, LID, head, 0.75 * 1.23 if EYES else 0.75)  # the bees', as big for its head as theirs, up where the visor hides them
for p in parts:
	if p["name"] == "Pupil":
		p["piece"] = "Joint"
low = -0.13  # the mouth's height, from the head's middle
ball("Mouth", HEAD + V((0, low, -SIZE.z / 2 * math.sqrt(1 - (2 * low / SIZE.y) ** 2) + 0.02)), (0.36, 0.045, 0.1), BLACK, head)

FEELER = [(0.17, 3.05, -0.3), (0.34, 3.7, -0.46), (0.52, 4.3, -0.66), (0.78, 4.9, -0.98), (1.12, 5.45, -1.4)]  # up, bending out and forward
BENDS = 6
verts, faces = [], []
for s in (1, -1):
	xs = [FEELER[0][0] + (FEELER[-1][0] - FEELER[0][0]) * i / (BENDS - 1) for i in range(BENDS)]
	bends = [V((s * x, *(float(line([(p[0], p[k]) for p in FEELER], x)) for k in (1, 2)))) - HEAD for x in xs]
	n = len(verts)
	for i, p in enumerate(bends):
		along = (bends[min(i + 1, BENDS - 1)] - bends[max(i - 1, 0)]).normalized()
		out = along.cross(V((0, 0, 1))).normalized()
		verts += [p + way * (0.065 - 0.035 * i / (BENDS - 1)) for way in (out, along.cross(out), -out, -along.cross(out))]
	faces += [[n + i + j, n + i + (j + 1) % 4, n + i + 4 + (j + 1) % 4, n + i + 4 + j] for i in range(0, 4 * BENDS - 4, 4) for j in range(4)] + [[n + 3, n + 2, n + 1, n], [n + 4 * BENDS - 4 + j for j in range(4)]]
cut("Antennae", verts, faces, math.inf)
molded("Antenna", "Antennae", BLACK if EYES else SKIN, head, Matrix.Translation(HEAD))


# --- four arms, long enough and wide enough apart to hang outside the shell
def arm(g, main, s, shoulder, elbow, wrist):  # main: the one that strikes
	shoulder, elbow, wrist = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, wrist))
	assert (elbow - shoulder).cross(wrist - elbow).normalized().x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	ball("Shoulder", shoulder, 0.27, SKIN, stick("WeaponArm" if main else "Arm", shoulder, elbow, 0.13, SKIN, g), piece="Joint")
	fore = stick("WeaponForearm" if main else "Forearm", elbow, wrist, 0.12, SKIN, g)
	ball("Elbow", elbow, 0.18, SKIN, fore, piece="Joint")
	# A bar of a palm, two fingers and a thumb, held as the Roach's (Rafa): the thumb forward as the arm hangs, up as the forearm comes up, the palm to its side
	down = (wrist - elbow).normalized()
	thumb = (V((0, 0, -1)) + down * down.z).normalized()
	palm = thumb.cross(down) * s
	assert palm.x * s < -0.8, "the palm faces the body"
	at = lambda t, d, p: wrist + thumb * t + down * d + palm * p
	stick("Hand", at(-0.11, 0, 0), at(0.11, 0, 0), 0.12, SKIN, fore)
	for a, b in (((-0.07, 0, 0), (-0.14, 0.3, 0.05)), ((0.03, 0, 0), (0.05, 0.32, 0.06)), ((0.07, 0, 0), (0.22, 0.12, 0.08))):
		stick("Finger", at(*a), at(*b), 0.08, SKIN, fore)


for s, name in ((1, "Right"), (-1, "Left")):
	arm(group(name + "Arm"), s > 0, s, (0.54, 2.56, 0.02), (1.36, 2.36, 0.34), (1.42, 1.45, 0.12))
	arm(group(name + "LowerArm"), False, s, (0.55, 2.33, 0.12), (1.28, 2.1, 0.76), (1.26, 1.15, 0.68))
	g = group(name + "Leg")
	hip, knee, ankle = V((s * 0.3, 1.72, 0.03)), V((s * 0.4, 0.95, -0.14)), V((s * 0.46, 0.12, 0.04))
	ball("Hip", hip, 0.4, SKIN, stick("Leg", hip, knee, 0.32, SKIN, g), piece="Joint")  # twice as thick as first built (Rafa)
	shin = stick("Shin", knee, ankle, 0.28, SKIN, g)
	ball("Knee", knee, 0.4, SKIN, shin, piece="Joint")
	for t in (1, -1):  # the ant's two toes, as on the Roach (Rafa), half as big again, to carry the legs
		ball("Foot", ankle + V((t * 0.135, 0.015, -0.22)), (0.3, 0.27, 0.93), SKIN, g, Matrix.Rotation(t * -0.3, 4, "Y"), piece="Joint")

# --- the shell: plates round a hub, 200 of the front and side sketches' pixels to a stud. Angles are about the hub: 0 is forward, 90 up
HUB = V((0, 2.95, 0.35))
RIM = [(-25, 1.73), (-5.5, 1.64), (45, 1.63), (75, 1.33), (90, 1.27), (135, 1.08), (180, 0.98), (225, 1.22), (250, 1.33), (270, 1.47), (300, 1.64), (322, 1.7), (335, 1.73), (350, 1.7)]  # how far out it is, traced from the side
TOP, JAW = (14, 349) if EYES else (-1, 335)  # where the opening's two edges are: the visor's and the jaw's, whose last plate reaches the base of the head, or in the other version covers the mouth and leaves the eyes bare (Rafa)
PLATES = 16
PLATE = (0, 0.965), (0.13, 1), (0.87, 1)  # a plate's height along it: a wide flat middle, gentle grooves (Rafa)
ACROSS = [(0.97, 0.25), (0.85, 0.55), (0.61, 0.82), (0.3, 0.96)]  # half of a cut through it, side to rim: (of WIDE, of the way out). A ball's, with no hole (Rafa)
ACROSS += [(0, 1)] + [(-x, r) for x, r in reversed(ACROSS)]
WIDE = 1.25
N = len(ACROSS)


def row(angle, size):  # the cut at an angle, size: 1 at its fullest
	far, a = float(line(RIM, angle)), math.radians(angle)
	return [HUB + V((x * WIDE * k, math.sin(a) * far * r * k, -math.cos(a) * far * r * k)) for x, r in ACROSS for k in [1 - (1 - size) * min(1, r / 0.5)]]  # the grooves fade out to the sides


step = (JAW - TOP) / PLATES
rows = [row(TOP + step * (k + t), size) for k in range(PLATES) for t, size in PLATE] + [row(JAW, 0.995)]
rows[0] = row(TOP, 0.995)
# solid, both ends of the opening flat, all plates meeting in a point on each side
verts = [v for r in rows for v in r] + [HUB + V((WIDE, 0, 0)), HUB - V((WIDE, 0, 0))]
end = len(verts) - 2 - N
right, left = end + N, end + N + 1
faces = [[right, *range(N), left][::-1], [right, *range(end, end + N), left]]
for i in range(0, end, N):
	faces += [[i + j, i + j + 1, i + N + j + 1, i + N + j] for j in range(N - 1)] + [[right, i, i + N], [left, i + N + N - 1, i + N - 1]]
# a thick lip along both edges of the opening (Rafa), thinning out to the sides; and all that's between them black (Rafa): a sheet over each end, and a
# wedge behind the head, or you'd see through from side to side
gap, dark = [HUB + V((x, d * math.sin(a), -d * math.cos(a))) for x in (1.15, -1.15) for a, d in ((0, -0.05), (math.radians(TOP + 3), 0.47), (math.radians(JAW - 3), 0.47))], [[0, 1, 2], [5, 4, 3], [0, 3, 4, 1], [1, 4, 5, 2], [2, 5, 3, 0]]
for angle, way in ((TOP, -1), (JAW, 1)):
	n, a = len(verts), math.radians(angle)
	up, lip = V((0, math.cos(a), math.sin(a))) * way, [verts[right], *row(angle, 0.95), verts[left]]
	for j, p in enumerate(lip):
		along = (lip[min(j + 1, N + 1)] - lip[max(j - 1, 0)]).normalized()
		thick = 0.14 * min(1, 0.08 + (p - HUB - V((p.x, 0, 0))).length)
		verts += [p + (up * math.sin(t) + along.cross(up) * math.cos(t)) * thick for t in (i * math.tau / 8 for i in range(8))]
	faces += [[n + 8 * j + i, n + 8 * j + (i + 1) % 8, n + 8 * j + 8 + (i + 1) % 8, n + 8 * j + 8 + i] for j in range(N + 1) for i in range(8)] + [list(range(n, n + 8)), list(range(n + 8 * N + 8, n + 8 * N + 16))]
	n, m = len(gap), N + 2
	gap += [HUB + (p - HUB) * 0.98 + up * h for h in (0.012, -0.05) for p in lip]
	dark += [list(range(n, n + m)), list(range(n + m, n + 2 * m))[::-1]] + [[n + j, n + m + j, n + m + (j + 1) % m, n + (j + 1) % m] for j in range(m)]
cut("Shell", verts, faces, math.inf)
cut("Gap", gap, dark, math.inf)
gear = [molded("Shell", "Shell", SHELL), molded("Gap", "Gap", BLACK)]

save("Pillbug Eyes" if EYES else "Pillbug", {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Antenna": 1, "Arm": 3, "Forearm": 3,
	"WeaponArm": 1, "WeaponForearm": 1, "Hand": 4, "Finger": 12, "Leg": 2, "Shin": 2, "Foot": 4, "Shell": 1, "Gap": 1}, 5.9, MESH_IDS, "pillbug", gear)
print("with its shell:", sum(len(f) - 2 for p in parts for f in molds[p["piece"]][1]), "triangles")
