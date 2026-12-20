# Beetle Moulded base 1, a saved trial: the Beetle all of molded meshes, after the pencil sketch, and renders four views of it.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P <this file>
#   ->  beside this file: meshes/<piece>.obj, sheet.png (front, left, three-quarter, back), Beetle.rbxmx (once MESH_IDS is filled)
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
# A prototype: the game still uses src/shared/Models/Bugs/Beetle.rbxmx, whose parts Kett's sword swing is keyed to.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from bugparts import Matrix, V, ball, blend, cut, egg, group, hand, hang, limb, mold, molded, save, true

SHELL, SKIN, LID = (92, 72, 62), (40, 31, 34), (62, 48, 50)
WHITE, BLACK = (245, 242, 235), (8, 6, 10)
MESH_IDS = {"Body": "", "Belly": "", "Head": "", "UpperArm": "", "RightForearm": "", "LeftForearm": "", "Thigh": "", "Shin": ""}

# --- torso: one surface from the shoulders to the belly, an upside-down triangle. At each height: half its width, its front, its back
TORSO = np.array([(1.4, 0.7, -0.6, 0.72), (2.2, 0.86, -0.72, 0.88), (2.6, 0.93, -0.76, 1.0), (3.0, 1.24, -0.98, 1.12), (3.5, 1.5, -1.08, 1.2), (4.0, 1.62, -1.05, 1.22), (5.1, 1.62, -0.95, 1.15)])
TOP, SHOULDERS, HIPS, BOTTOM = 5.0, 3.95, 2.2, 1.5
HEAD = V((0, 4.2, -0.95))


def torso(p, step):
	x, y, z = p
	rows = np.linspace(TORSO[0, 0], TORSO[-1, 0], 200)
	soft = np.hanning(31) / np.hanning(31).sum()
	width, front, back = (np.interp(y, rows, np.convolve(np.pad(np.interp(rows, TORSO[:, 0], TORSO[:, i]), 15, "edge"), soft, "valid")) for i in (1, 2, 3))
	up, down = np.clip((y - SHOULDERS) / (TOP - SHOULDERS), 0, 1), np.clip((HIPS - y) / (HIPS - BOTTOM), 0, 1)
	close = np.maximum((1 - up ** 2.1) ** (1 / 2.1) * np.sqrt(1 - down ** 2), 0.02)  # a broad dome on top, a round bottom
	middle, deep = (front + back) / 2 + 0.12 * up, (back - front) / 2
	f = ((abs(x) / (width * close)) ** 2.3 + (abs(z - middle) / (deep * close)) ** 2.3) ** (1 / 2.3) - 1
	return np.maximum(true(f * np.minimum(width, deep) * close, step), np.maximum(y - TOP, BOTTOM - y))


def shell(p, step):  # ends in a hem over the belly, and is hollowed to a collar round the head
	d = cut(torso(p, step), 2.12 + 0.1 * p[0] ** 2 - p[1], 0.1)
	return cut(d, -egg(p, HEAD + V((0, 0, -0.05)), (0.8, 0.61, 0.6)), 0.16)


mold("Body", (-1.9, 1.9, -1.4), (1.9, 5.2, 1.5), 0.05, shell, 8000)
mold("Belly", (-1.2, 1.3, -1.1), (1.2, 2.9, 1.3), 0.05, lambda p, step: cut(torso(p, step) + 0.06, p[1] - 2.6, 0.1), 1200)


# --- head, about HEAD: a broad skull and a blunt muzzle, the antennae growing out of it sideways over the eyes, then drooping
def skull(p, step):
	d = blend(egg(p, (0, 0.02, 0), (0.7, 0.5, 0.48)), egg(p, (0, -0.2, -0.16), (0.46, 0.3, 0.4)), 0.3)
	line = np.array([(0.13, 0.36, -0.22), (0.34, 0.44, -0.56), (0.62, 0.51, -0.78), (0.92, 0.48, -0.92), (1.18, 0.3, -1.0), (1.34, 0.02, -1.03)])
	ts = np.linspace(0, 1, 16)
	fit = [np.polyval(np.polyfit(np.linspace(0, 1, len(line)), line[:, i], 4), ts) for i in range(3)]
	pts, r = np.array(fit).T, 0.095 - 0.055 * ts
	q = (abs(p[0]), p[1], p[2])
	return blend(d, np.minimum.reduce([limb(q, a, b, ra, rb) for a, b, ra, rb in zip(pts, pts[1:], r, r[1:])]), 0.14)


mold("Head", (-1.55, -0.65, -1.2), (1.55, 0.7, 0.6), 0.025, skull, 3000)

# --- limbs, each hanging from its joint down -Y. Those the same on both sides of their own middle serve left and right alike
SHOULDER, ELBOW, WRIST = V((1.5, 4.15, 0.05)), V((1.95, 3.0, 0.15)), V((2.02, 2.2, -0.2))
UPPER, LOWER = (ELBOW - SHOULDER).length, (WRIST - ELBOW).length
assert (ELBOW - SHOULDER).cross(WRIST - ELBOW).normalized().x > 0.8, "the elbow folds forward, not sideways"


def upperArm(p, step):
	d = blend(limb(p, (0, 0, 0), (0, -UPPER, 0), 0.42, 0.38), egg(p, (0, -0.1, 0), (0.5, 0.56, 0.54)), 0.4)  # the shoulder runs into the arm
	return blend(d, egg(p, (0, -UPPER * 0.6, -0.1), (0.38, 0.42, 0.36)), 0.3)


def foreArm(thumb):
	def f(p, step):
		d = blend(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.39, 0.32), egg(p, (0, -LOWER * 0.35, 0.03), (0.42, 0.55, 0.41)), 0.4)
		return blend(d, hand(p, -LOWER, 0.86, thumb, 0.25), 0.2)
	return f


mold("UpperArm", (-0.75, -1.8, -0.8), (0.75, 0.7, 0.8), 0.04, upperArm, 1200)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.8), 0.035, foreArm(thumb), 3000)

# Every leg bends alike, as the old Beetle's do: the knee forward of the hip, the foot back under it
TO_KNEE, TO_ANKLE = V((0.16, -0.83, -0.32)), V((0, -0.8, 0.3))
THIGH = TO_KNEE.length
mold("Thigh", (-0.6, -1.5, -0.6), (0.6, 0.6, 0.6), 0.035, lambda p, step: limb(p, (0, 0, 0), (0, -THIGH, 0), 0.35, 0.27), 500)


def shin(p, step):  # down to a foot that flares like a hoof, flat underneath
	d = limb(p, (0, 0, 0), TO_ANKLE, 0.28, 0.21)
	return cut(blend(d, egg(p, (0, -0.98, TO_ANKLE.z - 0.1), (0.33, 0.28, 0.38)), 0.25), -1.0 - p[1], 0.05)


mold("Shin", (-0.6, -1.15, -0.6), (0.6, 0.45, 0.9), 0.035, shin, 900)

# --- put together
molded("Body", "Body", SHELL)
molded("Belly", "Belly", SKIN)
head = molded("Head", "Head", SKIN, frame=Matrix.Translation(HEAD))
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.46, 0.06, -0.3))
	ball("Eye", eye, 0.54, WHITE, head)
	ball("Pupil", eye + V((s * -0.05, -0.04, -0.19)), 0.21, BLACK, head)
	ball(side + " Eyelid", eye + V((0, 0.16, -0.01)), (0.6, 0.34, 0.6), LID, head, Matrix.Rotation(s * 0.4, 4, "Z"))  # inner end low: a scowl
ball("Mouth", HEAD + V((0, -0.3, -0.52)), (0.4, 0.06, 0.12), BLACK, head)
for s, side, upper, lower in ((1, "Right", "WeaponArm", "WeaponForearm"), (-1, "Left", "Arm", "Forearm")):
	out = lambda v: V((s * v.x, v.y, v.z))
	g = group(side + "Arm")
	molded(upper, "UpperArm", SKIN, g, hang(out(SHOULDER), out(ELBOW)))
	molded(lower, side + "Forearm", SKIN, g, hang(out(ELBOW), out(WRIST)))
	for x, z, end in ((0.4, -0.3, "Front"), (0.5, 0.52, "Back")):
		g = group(side + end + "Leg")
		hip = V((x, 1.83, z))
		knee = out(hip + TO_KNEE)
		molded("Leg", "Thigh", SKIN, g, hang(out(hip), knee))
		molded("Shin", "Shin", SKIN, g, Matrix.Translation(knee))

save("Beetle", {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Arm": 1, "Forearm": 1, "WeaponArm": 1, "WeaponForearm": 1, "Leg": 4, "Shin": 4}, 5.2, MESH_IDS)
