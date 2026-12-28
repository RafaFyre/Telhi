# Builds the new Beetle after the pencil sketch, a molded torso and arms on jointed legs, and renders four views of it.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-beetle.py
#   ->  assets/models/beetle/: meshes/<piece>.obj, Beetle.blend, sheet.png (front, left, three-quarter, back), Beetle.rbxmx (once MESH_IDS is filled)
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
# Approved 2026-12-19 (docs/big-bugs-plan.md), but the game still uses src/shared/Models/Bugs/Beetle.rbxmx, whose parts Kett's sword swing is keyed to.
# The Beetle molded all over is saved in assets/models/beetle/Beetle Moulded base 1, with its scripts.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bugparts
from bugparts import Matrix, V, ball, cut, fore_arm, group, hang, mold, molded, save, stick, torso, upper_arm

SKIN, LID = (40, 31, 34), (62, 48, 50)
WHITE, BLACK = (245, 242, 235), (8, 6, 10)
MESH_IDS = {"Body": "rbxassetid://111234092145543", "Antennae": "rbxassetid://119137530176751", "UpperArm": "rbxassetid://128178267841075", "RightForearm": "rbxassetid://109201296789520", "LeftForearm": "rbxassetid://77059441514012"}

# --- torso: one molded surface, an upside-down triangle from the front. Each line: (height, value), bottom to top
WIDE = [(1.4, 0.86), (2.0, 0.9), (2.6, 0.93), (3.0, 1.24), (3.5, 1.5), (4.0, 1.62), (5.1, 1.62)]  # half its width
FRONT = [(1.5, 0.1), (1.56, -0.2), (1.64, -0.4), (1.74, -0.55), (1.85, -0.66), (2.0, -0.71), (2.6, -0.76), (3.0, -0.98), (3.5, -1.08),
	(4.0, -1.05), (4.3, -1.0), (4.5, -0.88), (4.7, -0.68), (4.85, -0.43), (4.94, -0.18), (4.98, 0), (5.0, 0.2)]
# The back, traced from the red lines drawn on its side view: a hunch, a dip at the waist, then out into the butt and round under
BACK = [(1.5, 0.1), (1.54, 0.5), (1.6, 0.73), (1.66, 0.83), (1.72, 0.89), (1.78, 0.935), (1.86, 0.97), (1.97, 0.985), (2.09, 0.975), (2.24, 0.943), (2.33, 0.913), (2.42, 0.88),
	(2.51, 0.858), (2.64, 0.85), (2.78, 0.858), (2.87, 0.883), (2.96, 0.925), (3.05, 0.973), (3.2, 1.053), (3.28, 1.095), (3.47, 1.18), (3.66, 1.24), (3.81, 1.26), (3.95, 1.25), (4.14, 1.205), (4.33, 1.15), (4.52, 1.05), (4.71, 0.95),
	(4.8, 0.88), (4.88, 0.78), (4.94, 0.65), (4.98, 0.48), (5.0, 0.22)]
TOP, SHOULDERS, HIPS, BOTTOM = 5.0, 3.95, 2.0, 1.5


mold("Body", (-1.9, 1.2, -1.4), (1.9, 5.2, 1.5), 0.04, torso(WIDE, FRONT, BACK, TOP, SHOULDERS, HIPS, BOTTOM), 500, 10)
molded("Body", "Body", SKIN)

# --- head: sunk into the chest, no neck
HEAD = V((0, 4.2, -0.95))
head = ball("Head", HEAD, (1.4, 1.02, 0.95), SKIN)
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.46, 0.06, -0.3))
	ball("Eye", eye, 0.54, WHITE, head)
	ball("Pupil", eye + V((s * -0.065, -0.05, -0.245)), (0.18, 0.18, 0.1), BLACK, head)
	ball(side + " Eyelid", eye + V((0, 0.16, -0.01)), (0.6, 0.34, 0.6), LID, head, Matrix.Rotation(s * 0.4, 4, "Z"))  # inner end low: a scowl
ball("Mouth", HEAD + V((0, -0.27, -0.38)), (0.4, 0.06, 0.12), BLACK, head)
# Antennae: out sideways over the eyes, then drooping, as heavy brows. Both in one mesh: four-sided tubes
verts, faces = [], []
for s in (1, -1):
	bends = [V((s * x, y, z)) for x, y, z in ((0.12, 0.36, -0.3), (0.34, 0.42, -0.58), (0.62, 0.5, -0.78), (0.92, 0.47, -0.92), (1.18, 0.3, -1.0), (1.34, 0.04, -1.03))]
	n = len(verts)
	for i, at in enumerate(bends):
		along = (bends[min(i + 1, 5)] - bends[max(i - 1, 0)]).normalized()
		up = along.cross(V((0, 0, 1))).normalized()
		verts += [at + way * (0.085 - i * 0.011) for way in (up, along.cross(up), -up, -along.cross(up))]
	faces += [[n + i + j, n + i + (j + 1) % 4, n + i + 4 + (j + 1) % 4, n + i + 4 + j] for i in range(0, 20, 4) for j in range(4)] + [[n + 3, n + 2, n + 1, n], [n + 20, n + 21, n + 22, n + 23]]
cut("Antennae", verts, faces, 88)
molded("Antenna", "Antennae", SKIN, head, Matrix.Translation(HEAD))

# --- arms: molded
SHOULDER, ELBOW, WRIST = V((1.5, 4.15, 0.05)), V((1.95, 3.0, 0.15)), V((2.02, 2.2, -0.2))
UPPER, LOWER = (ELBOW - SHOULDER).length, (WRIST - ELBOW).length
assert (ELBOW - SHOULDER).cross(WRIST - ELBOW).normalized().x > 0.8, "the elbow folds forward, not sideways"


mold("UpperArm", (-0.75, -1.8, -0.8), (0.75, 0.7, 0.8), 0.04, upper_arm(UPPER), 170)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.8), 0.035, fore_arm(LOWER, thumb, 0.25), 380)

for s, side, upper, lower in ((1, "Right", "WeaponArm", "WeaponForearm"), (-1, "Left", "Arm", "Forearm")):
	g = group(side + "Arm")
	shoulder, elbow, wrist = (V((s * v.x, v.y, v.z)) for v in (SHOULDER, ELBOW, WRIST))
	molded(upper, "UpperArm", SKIN, g, hang(shoulder, elbow))
	molded(lower, side + "Forearm", SKIN, g, hang(elbow, wrist) @ Matrix.Rotation(s * -1.3, 4, "Y"))  # thumbs forward, palms to his sides

# --- four thick legs, all bent alike, as the old Beetle's are: the knee forward of the hip, the foot back under it
for s, side in ((1, "Right"), (-1, "Left")):
	for x, z, end in ((0.4, -0.3, "Front"), (0.5, 0.52, "Back")):
		g = group(side + end + "Leg")
		hip, knee, ankle = V((s * x, 1.85, z)), V((s * (x + 0.16), 1.0, z - 0.32)), V((s * (x + 0.18), 0.27, z - 0.02))
		leg = stick("Leg", hip, knee, 0.58, SKIN, g)
		ball("Hip", hip, 0.58, SKIN, leg)
		shin = stick("Shin", knee, ankle, 0.52, SKIN, g)
		ball("Knee", knee, 0.6, SKIN, shin)
		ball("Ankle", ankle, 0.52, SKIN, shin)  # the heel
		for t in (1, -1):  # two toes, splayed as the ant's are
			ball("Foot", ankle + V((t * 0.18, -0.09, -0.12)), (0.4, 0.36, 0.8), SKIN, g, Matrix.Rotation(t * -0.3, 4, "Y"))

save("Beetle", {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Antenna": 1, "Arm": 1, "Forearm": 1, "WeaponArm": 1, "WeaponForearm": 1,
	"Leg": 4, "Shin": 4, "Foot": 8}, 5.2, MESH_IDS, "beetle")
