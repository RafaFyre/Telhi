# Builds Bumblebee (Kleet) after the pencil sketch: the Beetle's kind of body, rounder, with four fists, two legs and wings.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-bumblebee.py
#   ->  assets/models/bumblebee/: meshes/<piece>.obj, Bumblebee.blend, sheet.png (front, left, three-quarter, back), Bumblebee.rbxmx (once MESH_IDS is filled)
# Approved 2026-12-19 (docs/big-bugs-plan.md); not in the game yet.
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
import math, os, random, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import DARK, MANE, SKIN, bee_head, foot, grow, leg_fur, near, skins, stripe
from bugparts import Matrix, V, ball, cut, fore_arm, group, hang, keep, load, mold, molded, molds, save, sphere, stick, torso, turned, upper_arm

WING = (220, 230, 255)
MESH_IDS = {"Body": "rbxassetid://77951323277386", "Round": "rbxassetid://81970724207068", "Mane": "rbxassetid://85033381794215", "Eyelid": "rbxassetid://84660014598646", "UpperFur": "rbxassetid://128895396375415", "UpperStripe": "rbxassetid://96725992349069", "ForearmFur": "rbxassetid://71294111478914", "ForearmStripe": "rbxassetid://131083088733919", "LegFur": "rbxassetid://107500725635924", "LegStripe": "rbxassetid://93380448587076", "Foot": "rbxassetid://139683412499775", "RightForearm": "rbxassetid://114989524803481", "LeftForearm": "rbxassetid://90578568930260",
	"Antennae": "rbxassetid://107243245960517"}

# --- torso: a big round chest and back over a small belly. Each line: (height, value), bottom to top
WIDE = [(1.4, 0.82), (2.0, 0.88), (2.4, 0.98), (2.8, 1.3), (3.2, 1.55), (3.6, 1.66), (4.0, 1.68), (5.1, 1.68)]  # half its width
FRONT = [(1.5, 0.1), (1.56, -0.2), (1.64, -0.4), (1.74, -0.55), (1.85, -0.66), (2.0, -0.73), (2.3, -0.79), (2.6, -0.92), (3.0, -1.12), (3.4, -1.22),
	(3.8, -1.2), (4.2, -1.06), (4.5, -0.86), (4.7, -0.65), (4.85, -0.42), (4.94, -0.18), (4.98, 0), (5.0, 0.2)]
BACK = [(1.5, 0.1), (1.54, 0.45), (1.62, 0.7), (1.74, 0.86), (1.9, 0.95), (2.1, 0.98), (2.35, 1.02), (2.6, 1.13), (2.9, 1.31), (3.2, 1.45), (3.5, 1.53), (3.8, 1.53),
	(4.1, 1.44), (4.4, 1.26), (4.6, 1.09), (4.75, 0.91), (4.87, 0.7), (4.95, 0.48), (5.0, 0.22)]

mold("Body", (-1.95, 1.2, -1.5), (1.95, 5.2, 1.8), 0.04, torso(WIDE, FRONT, BACK, 5.0, 3.8, 2.0, 1.5), 700, 10)

# --- head: a dark face set low in the chest, its round eyes out at the sides
HEAD = V((0, 3.62, -1.33))
bee_head(HEAD)

# --- four arms, all fists: the lower pair is the upper one at half size, so both share the same meshes
UPPER, LOWER = 1.24, 0.88
mold("UpperArm", (-0.75, -1.8, -0.8), (0.75, 0.7, 0.8), 0.04, upper_arm(UPPER), 150)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.95), 0.035, fore_arm(LOWER, thumb, 1.6), 450)

# Fur down to the wrists, brown with yellow stripes, each color its own mesh; the fists are bare and black. Grown on the right arm, it serves both
stripe("UpperArm", "UpperFur", "UpperStripe", [(-0.62, -0.15)], 0.5, -UPPER - 0.05, 0.3)
del molds["UpperArm"]  # its fur covers all of it
stripe("RightForearm", "ForearmFur", "ForearmStripe", [(-0.3, 0), (-LOWER + 0.02, -0.6)], 0.2, -LOWER + 0.02, 0.2)

for pair, scale, shoulder, down, out in (
		("Arm", (1, 1, 1), (1.55, 4.0, 0.05), (0.42, -1.12, 0.12), (-0.28, 0.42, -0.72)),
		("LowerArm", (0.5, 0.5, 0.5), (0.9, 2.5, -0.35), (0.34, -0.46, -0.12), (-0.28, 0.24, -0.6))):
	for s, side in ((1, "Right"), (-1, "Left")):
		g = group(side + pair)
		main = s > 0 and pair == "Arm"  # the arm the game swings for an attack
		a, d, o = (V((s * x, y, z)) for x, y, z in (shoulder, down, out))
		elbow = a + d.normalized() * UPPER * scale[0]
		frame = hang(a, elbow)
		upper = molded("WeaponArm" if main else "Arm", "UpperFur", MANE, g, frame, scale)
		molded("Stripe", "UpperStripe", SKIN, upper, frame, scale)  # rides on the arm
		# turned about itself, so the palms face each other and the thumbs are on top
		frame = hang(elbow, elbow + o) @ Matrix.Rotation(s * -1.3, 4, "Y")
		lower = molded("WeaponForearm" if main else "Forearm", side + "Forearm", DARK, g, frame, scale)
		molded("Fur", "ForearmFur", MANE, lower, frame, scale)
		molded("Stripe", "ForearmStripe", SKIN, lower, frame, scale)

# --- wings: folded back over him, the tips raised, sloping down to the outside, traced from Rafa's red lines on the side and front views
WING_SIZE, ROOT, TIP, SLOPE = (0.93, 1.96, 0.12), (0.92, 4.74, -0.12), (1.17, 5.42, 1.74), 0.5


def wing(s):  # its frame: X across it, Y from root to tip
	root, tip = (V((s * x, y, z)) for x, y, z in (ROOT, TIP))
	along = (tip - root).normalized()
	across = V((s * math.cos(SLOPE), -math.sin(SLOPE), 0))
	across = (across - along * across.dot(along)).normalized()
	return Matrix.Translation((root + tip) / 2) @ Matrix((across, along, across.cross(along))).transposed().to_4x4()


TO_WING = wing(1).inverted()


def under_wing(p):  # where a clump would stab up through it. Those in front of it fall over its root, so it grows out of the fur
	at = TO_WING @ V((abs(p.x), p.y, p.z))
	return abs(at.z) < 0.6 and at.y < 0.35 and (at.x / WING_SIZE[0]) ** 2 + (at.y / WING_SIZE[1]) ** 2 < 0.25


# --- the torso's fur, combed away from his face: a yellow ruff round it, a dark mane behind that, then yellow with two
# brown stripes (in the mane's mesh, for its color)
def is_mane(p):
	d = (p - V((0, 3.5, 0.1))).normalized()
	return p.y > 2.45 and math.radians(58) < math.acos(max(-1, min(1, -d.z))) < math.radians(108)


def is_stripe(p):  # traced from Rafa's purple lines: one arched across his back, one all the way round his belly, lower in front
	return (p.z > 0.1 and 3.47 - 0.16 * p.x ** 2 < p.y < 4.1 - 0.25 * p.x ** 2) or 2.11 + 0.12 * p.z < p.y < 2.54 + 0.16 * p.z


def coat(p):
	if under_wing(p) or (p - HEAD).length < 0.62 or any(near(V((abs(p.x), p.y, p.z)), V(m), V(n)) < r for m, n, r in (  # bare under the wings, head, arms and legs
			((1.55, 4.0, 0.05), (1.9, 3.0, 0.15), 0.42), ((0.9, 2.5, -0.35), (1.2, 2.1, -0.45), 0.24), ((0.48, 1.85, 0.1), (0.6, 1.05, -0.22), 0.3))):
		return None
	mane = is_mane(p)
	brown = mane or is_stripe(p - V((0, 0.15, 0)))  # a clump shows lower than its root
	return fur["Mane" if brown else "Body"], (p - HEAD).normalized() + V((0, -0.5, 0)), 0.56 if mane else 0.4 if p.z > -0.4 else 0.34


fur = skins(lambda p: is_mane(p) or is_stripe(p))
grow("Body", 0.219, coat)


def chin(p):  # the strip the coat leaves bare under his head
	x, y, _ = p - HEAD
	if p.z < 0 and y < 0.05 and (p - HEAD).length < 0.66 and math.hypot(x / 0.575, y / 0.44) > 0.9:
		return fur["Body"], V((x, y - 0.1, 0)), 0.34


grow("Body", 0.15, chin, size=0.219)
for name, color in (("Body", SKIN), ("Mane", MANE)):
	keep(name, *fur[name])
	molded(name, name, color)
for name, (_, faces, _, _) in molds.items():
	print("mesh", name, len(faces), "faces")
	assert len(faces) < 20000, "more triangles than Roblox takes in one mesh"

# --- two legs on blocky feet, bent as the Beetle's are, striped as the arms are. Thigh and shin are as long, so the same two
# meshes cover all four
leg_fur()
foot()
for s, side in ((1, "Right"), (-1, "Left")):
	g = group(side + "Leg")
	hip, knee, ankle = V((s * 0.48, 1.85, 0.1)), V((s * 0.6, 1.05, -0.22)), V((s * 0.62, 0.24, 0.1))
	leg = stick("Leg", hip, knee, 0.48, MANE, g)
	ball("Hip", hip, 0.48, MANE, leg)
	molded("Fur", "LegFur", MANE, leg, hang(hip, knee), (0.8, 1, 0.8))
	molded("Stripe", "LegStripe", SKIN, leg, hang(hip, knee), (0.8, 1, 0.8))
	shin = stick("Shin", knee, ankle, 0.43, MANE, g)
	ball("Knee", knee, 0.5, MANE, shin)
	molded("Fur", "LegFur", MANE, shin, hang(knee, ankle), (0.8, 1, 0.8))
	molded("Stripe", "LegStripe", SKIN, shin, hang(knee, ankle), (0.8, 1, 0.8))
	molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((s * 0.66, 0.2, -0.12))) @ Matrix.Rotation(s * -0.15, 4, "Y"))

for s, side in ((1, "Right"), (-1, "Left")):
	ball("Wing", (0, 0, 0), WING_SIZE, WING, group(side + "Wing"), wing(s), "Round")

save("Bumblebee", {"Body": 1, "Mane": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1,
	"Leg": 2, "Shin": 2, "Foot": 2, "Stripe": 12, "Fur": 8, "Wing": 2, "Antenna": 1}, 6.0, MESH_IDS, "bumblebee")
