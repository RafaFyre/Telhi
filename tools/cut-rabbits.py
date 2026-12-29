# Cuts Rafa's three one-piece rabbit warriors (.stl) into closed, jointed parts in the Bumblebee's triangle budget, as tools/cut-mouse-warrior.py does his mouse.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/cut-rabbits.py -- "<the .stl>" berserker|swordsman|mauler [look <folder>]
#   writes assets/models/rabbit-<name>/: Rabbit <Name>.blend and .glb (parts hung from each other, each one's origin at its joint) and meshes/<Part>.obj. look: only pictures of who got which triangles, to that folder.
# Every part grows from a few points on it (SEED: a view, x, y on its 900 px square) and stops at the creases.
# Blender space: he faces -Y, so his right is -X. Right and Left are his own.
import bmesh, bpy, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cutparts import add, ball, ball_fit, camera, piece, read, settle, share_out, smooth_cuts, tube
from obj_names import named

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = 15968  # the Bumblebee's triangles in the game (docs/big-bugs-plan.md)
r = math.radians
view = lambda turn, tilt, x, y, z, wide: (r(turn), r(tilt), (x, y, z), wide)
ALL_ROUND = {"F": view(0, 0, 0, 0, 75, 156), "R": view(-90, 0, 0, 0, 75, 156), "B": view(180, 0, 0, 0, 75, 156), "L": view(90, 0, 0, 0, 75, 156)}
FUR_1, FUR_2, FUR_3, STEEL, WOOD, BLACK, TOOTH, GLOVE = (0.93, 0.90, 0.84), (0.66, 0.46, 0.29), (0.42, 0.42, 0.45), (0.62, 0.64, 0.68), (0.45, 0.28, 0.15), (0.1, 0.08, 0.07), (0.95, 0.91, 0.78), (0.42, 0.24, 0.13)
COLOR = {"EarInner": (0.90, 0.56, 0.52), "Eye": (0.95, 0.94, 0.9), "Pupil": (0.06, 0.05, 0.05), "Brow": BLACK, "Nose": (0.80, 0.38, 0.40)}  # my guess: the .stl files have none
# A part that isn't one of the rig's joints is there for its color, and goes with the one it's hung on (PARENT).
RABBITS = {
	"berserker": {
		"views": {"FA": view(0, 0, 0, 0, 92, 64), "RH": view(-20, 10, -61, 0, 84, 44), "RH2": view(-160, 10, -61, 0, 84, 44), "LH": view(20, 10, 61, 0, 84, 44), "LH2": view(160, 10, 61, 0, 84, 44),
			"FT": view(0, 20, 0, 0, 16, 90), "FB": view(180, 15, 0, 0, 16, 90), "SC": view(0, -10, 0, 0, 66, 70), "SL": view(-90, -20, -30, 0, 70, 60), "UN": view(0, -89, 0, 0, 30, 110)},
		# legs: the middle between them, the crotch's height and half width, then each knee's and the ankles' height (None: the crease holds). shoulder: where each arm turns
		"color": {"Ear": FUR_1, "Head": FUR_1, "Hand": FUR_1, "Finger": FUR_1, "Thumb": FUR_1, "Foot": FUR_1, "Lash": BLACK, "Teeth": TOOTH, "Tongue": (0.85, 0.38, 0.38), "Mouth": (0.30, 0.05, 0.06), "Scarf": (0.75, 0.13, 0.11),
			"Chest": (0.20, 0.33, 0.50), "UpperArm": (0.20, 0.33, 0.50), "Hem": (0.80, 0.69, 0.48), "Cuff": (0.80, 0.69, 0.48), "Forearm": (0.88, 0.62, 0.20), "Band": (0.42, 0.24, 0.13), "Hips": (0.36, 0.27, 0.20), "Thigh": (0.36, 0.27, 0.20), "Shin": (0.75, 0.13, 0.11), "Axe": STEEL, "Haft": WOOD},
		"legs": (1.7, 25, 11, {"Right": 17.9, "Left": 17.9}, 9.9), "shoulder": {"Right": (-27, 2.6, 68), "Left": (27, 2.6, 68)},
		"seed": {
			"Head": "FA 450 250 FA 120 500 FA 780 500 FA 450 730 FA 450 340 B 450 330 R 430 350 L 500 370 FA 560 460 FA 330 460 FA 270 205",
			"RightEar": "F 300 130 B 540 100", "LeftEar": "F 605 130 B 350 100", "RightEarInner": "F 365 150", "LeftEarInner": "F 540 150",
			"Nose": "FA 445 400", "Teeth": "FA 410 530 FA 490 530", "Tongue": "FA 400 625 FA 500 625", "Mouth": "FA 300 560 FA 610 560",
			"RightEye": "FA 215 360 FA 380 340 FA 290 415 FA 290 262", "LeftEye": "FA 508 340 FA 600 405", "RightPupil": "FA 290 330", "LeftPupil": "FA 597 330",
			"RightBrow": "FA 370 205", "LeftBrow": "FA 515 205", "RightLash": "FA 188 290 FA 175 315", "LeftLash": "FA 705 280 FA 715 302",
			"Scarf": "FA 250 790 FA 650 860 SC 500 430 SC 650 540 B 450 432", "Chest": "F 380 600 F 540 620 B 360 465 B 560 470 B 440 550 R 330 580 R 500 580 L 420 600 L 540 600 R 340 630 R 500 625 L 410 630 L 550 630",
			"Hem": "F 350 665 F 560 665 B 440 662 R 330 660 R 500 662 L 420 662 L 550 665 UN 447 665",
			"RightUpperArm": "F 270 470 B 620 490 SL 300 560 SL 470 560", "LeftUpperArm": "F 630 470 B 280 490", "RightCuff": "RH 800 745 RH2 80 760", "LeftCuff": "LH 100 730 LH2 820 760",
			"RightForearm": "RH 790 570 RH 770 640 RH2 60 560", "LeftForearm": "LH 90 530 LH 130 600 LH2 830 560", "RightBand": "RH 640 540 RH2 230 500", "LeftBand": "LH 260 520", "RightHand": "RH2 420 450", "LeftHand": "LH2 470 430",
			"RightFinger1": "RH 440 310", "RightFinger2": "RH 430 440", "RightFinger3": "RH 400 565", "RightThumb": "RH 610 390",
			"LeftFinger1": "LH 440 310", "LeftFinger2": "LH 460 430", "LeftFinger3": "LH 500 530", "LeftThumb": "LH 280 360",
			"RightAxe": "F 140 200 F 60 200 B 760 200 B 840 200", "LeftAxe": "F 760 200 F 840 200 B 140 200 B 60 200",
			"RightHaft": "RH 640 150 RH 390 690", "LeftHaft": "LH 240 150 LH 520 680",
			"Hips": "FT 470 360 FB 430 350 UN 460 480 FT 230 380 FT 710 380", "RightFoot": "FT 200 590", "LeftFoot": "FT 740 590",
		},
	},
	"swordsman": {
		"views": {"FA": view(10, 0, 4, 0, 96, 62), "RH": view(0, 0, -40, 0, 42, 46), "RH2": view(-90, 0, -40, 0, 42, 46), "RH3": view(-170, 0, -40, 0, 42, 46), "LH": view(-20, 0, 48, 0, 56, 50), "LH3": view(180, 10, 40, 0, 56, 60),
			"WA": view(0, -10, 8, 0, 34, 64), "FT": view(0, 10, 5, 0, 12, 80), "FB": view(180, 0, -5, 0, 18, 90), "SH": view(0, 20, 0, 0, 66, 84), "TL": view(150, 0, 30, 15, 30, 70), "UN": view(0, -89, 0, 0, 30, 100)},
		"color": {"Ear": FUR_2, "Head": FUR_2, "Finger": GLOVE, "Thumb": GLOVE, "Hand": GLOVE, "Cuff": (0.30, 0.17, 0.10), "Scarf": (0.80, 0.70, 0.50), "Mantle": (0.22, 0.38, 0.22), "Chest": (0.72, 0.60, 0.40), "UpperArm": (0.72, 0.60, 0.40), "Trim": (0.55, 0.14, 0.11),
			"Forearm": FUR_2, "Strap": (0.42, 0.24, 0.13), "Belt": (0.30, 0.17, 0.10), "Buckle": (0.83, 0.63, 0.22), "Scales": STEEL, "Skirt": (0.55, 0.14, 0.11), "Studs": (0.83, 0.63, 0.22), "Hips": (0.33, 0.30, 0.27), "Thigh": (0.33, 0.30, 0.27),
			"Shin": (0.30, 0.17, 0.10), "Foot": (0.30, 0.17, 0.10), "Tail": (0.95, 0.90, 0.82), "Blade": STEEL, "Hilt": (0.60, 0.42, 0.16), "Shield": (0.55, 0.36, 0.19), "Rim": (0.42, 0.44, 0.48), "Boss": (0.42, 0.44, 0.48)},
		"legs": (8, 22, 8, {"Right": 13, "Left": None}, 7.5), "shoulder": {"Right": (-25, 0, 68), "Left": (38, 2, 66)},
		"fill": [("Chest", (7.5, -0.5, 54), (27, 23, 19), 2), ("LeftForearm", "LeftForearm", (7, 7, 7), 1)],
		"seed": {
			"Head": "FA 300 200 FA 60 450 FA 800 450 FA 400 350 FA 430 700 FA 250 600 B 430 330 R 380 310 FA 400 560 FA 445 575 FA 370 530 FA 485 540 B 360 215",
			"RightEar": "F 345 100 B 510 90 FA 160 150 B 540 160", "LeftEar": "F 590 110 B 355 100 FA 710 150 B 330 165", "RightEarInner": "F 385 120", "LeftEarInner": "F 540 120",
			"RightEye": "FA 145 400 FA 320 400 FA 240 280 FA 240 500", "LeftEye": "FA 510 400 FA 690 400 FA 600 285 FA 620 500", "RightPupil": "FA 230 385", "LeftPupil": "FA 605 390", "Nose": "FA 425 495",
			"Scarf": "SH 400 460 SH 330 440 SH 450 500 SH 640 420 SH 560 490 FA 450 840 FA 700 770",
			"Mantle": "B 360 570 SH 150 360 SH 300 540 SH 540 590 SH 680 530 SH 800 390 SH 760 470 B 440 480 B 300 520 B 600 440 LH3 600 350 LH3 750 500 LH 130 360 LH 290 180 R 330 470 FB 370 60 B 370 500 B 360 460 LH3 790 380 LH3 480 230",
			"Chest": "F 400 580 WA 200 200 WA 750 180 LH3 700 590 B 500 610 RH2 50 400 LH3 610 620", "Strap": "WA 580 170 WA 400 150 FB 130 240 FB 235 190 FB 330 130",
			"Belt": "WA 200 345 WA 840 340 FB 480 245 LH3 540 700 RH2 100 540", "Buckle": "WA 640 330 WA 540 340", "Scales": "WA 130 425 WA 240 430 WA 330 430 WA 290 460 FB 380 305 FB 240 295 FB 290 325 FB 430 330",
			"Hips": "UN 450 430", "Skirt": "WA 300 500 WA 170 480 WA 450 660 WA 760 620 WA 800 480 FB 380 400 FB 530 420 TL 640 500 RH2 460 730 RH2 200 730 RH2 700 730 FT 180 390 FT 830 280", "Studs": "WA 115 570 WA 305 610 WA 510 630 WA 705 585 WA 860 545 FB 225 425 FB 383 432 RH2 460 805 RH2 145 850 RH2 780 830",
			"RightThigh": "WA 130 690 FB 490 490", "LeftThigh": "WA 660 640 TL 270 590", "RightFoot": "FT 230 560", "LeftFoot": "FT 720 560", "LeftShin": "TL 320 750 FT 790 480",
			"RightUpperArm": "RH 740 100 RH3 100 90", "RightTrim": "RH 600 130 RH3 230 170 RH2 560 130 RH2 180 160", "RightForearm": "RH2 350 400 RH2 380 130 RH3 260 450 RH3 480 500 RH 740 480 RH 700 330",
			"RightCuff": "RH2 570 500 RH2 515 520", "RightHand": "RH2 760 510 RH 330 500 RH3 640 480", "RightFinger1": "RH 400 380", "RightFinger2": "RH 490 460", "RightFinger3": "RH 500 600", "RightThumb": "RH 560 430",
			"Blade": "RH 320 130 RH 430 130 F 80 240 RH3 540 120 RH3 680 150", "Hilt": "RH 430 270 RH 240 330 RH3 730 340 RH 560 780 RH 520 690 RH3 410 800 RH3 440 710",
			"LeftUpperArm": "LH 330 310 LH3 490 470", "LeftTrim": "LH 370 410 LH3 480 590", "LeftForearm": "LH 340 600 LH 320 550", "LeftHand": "LH 430 540 LH 600 440", "LeftFinger1": "LH 440 400", "LeftFinger2": "LH 520 500", "LeftFinger3": "LH 540 575",
			"Shield": "LH 600 300 LH 800 600 LH 620 680 L 300 640 L 330 440 L 480 380 L 560 700 L 400 740 L 610 500 LH 450 120 L 540 420 L 270 540 LH 780 200 LH 270 80 LH 400 780 LH 440 270", "Rim": "LH3 400 300 LH3 340 700", "Boss": "L 450 540 L 365 540 L 545 560", "Tail": "TL 430 500 FB 80 340",
		},
	},
	"mauler": {
		"views": {"FA": view(0, 0, 12, 0, 88, 60), "RH": view(0, 20, -10, 0, 50, 46), "LH": view(0, -15, 14, 0, 40, 46), "RS": view(-70, 0, -10, 0, 55, 80), "LS": view(60, 0, 35, 0, 55, 80), "WA": view(0, -15, 10, 0, 32, 70),
			"FT": view(0, 10, 12, 0, 14, 70), "FB": view(180, -10, 10, 0, 18, 90), "LB": view(130, 10, 30, 0, 60, 90), "UN": view(0, -89, 0, 0, 30, 100), "ML": view(-110, 0, -10, 0, 45, 70)},
		"color": {"Ear": FUR_3, "Head": FUR_3, "Muzzle": (0.70, 0.68, 0.66), "Hand": FUR_3, "Finger": FUR_3, "Thumb": FUR_3, "Teeth": TOOTH, "UpperArm": FUR_3, "Cloak": (0.42, 0.10, 0.12), "Collar": (0.42, 0.10, 0.12), "Pauldron": (0.45, 0.47, 0.51), "Fringe": (0.62, 0.50, 0.36), "Ruff": (0.62, 0.50, 0.36),
			"Loincloth": (0.62, 0.50, 0.36), "Patch": (0.76, 0.58, 0.25), "Chest": (0.28, 0.30, 0.24), "Forearm": (0.36, 0.21, 0.13), "Belt": (0.30, 0.17, 0.10), "Skirt": (0.36, 0.21, 0.13), "Hips": (0.22, 0.21, 0.22), "Thigh": (0.22, 0.21, 0.22), "Shin": (0.30, 0.17, 0.10), "Foot": (0.30, 0.17, 0.10), "Mace": (0.34, 0.35, 0.39), "Haft": WOOD},
		"legs": (14, 21, 8, {"Right": 17.5, "Left": 17.5}, 7.5), "shoulder": {"Right": (-22, 6, 64), "Left": (38, 2, 64)},
		"fill": [("Chest", (12, 4, 48), (28, 16.5, 19), 1.6), ("LeftHand", "LeftHand", (5.5, 5.5, 5.5), 1), ("LeftForearm", "LeftForearm", (7, 7, 7), 1), ("RightForearm", "RightForearm", (6, 6, 6), 1)],
		"seed": {
			"Head": "FA 450 200 FA 120 450 FA 800 600 FA 480 460 FA 350 760 FA 240 590 B 380 390 R 370 400 L 480 370 FA 550 110 FA 250 700 FA 580 700 FA 400 800",
			"RightEar": "F 475 150 B 380 110 F 604 100 F 566 200", "LeftEar": "F 770 110 B 200 160 F 592 232 F 725 205", "RightEarInner": "F 540 130", "LeftEarInner": "F 690 170",
			"RightBrow": "FA 370 300", "LeftBrow": "FA 610 320", "RightEye": "FA 210 440 FA 400 470", "LeftEye": "FA 530 470 FA 720 460 FA 640 380", "RightPupil": "FA 320 445", "LeftPupil": "FA 630 470",
			"Nose": "FA 435 560", "Muzzle": "FA 360 610 FA 490 630", "Teeth": "FA 425 660",
			"Collar": "RH 500 200 B 380 500 R 330 510 RH 665 380 LB 650 430 F 420 540 ML 330 90 ML 480 110 RS 300 240", "Cloak": "FB 400 200 LB 620 650 ML 80 550 ML 180 400 F 320 740 F 750 700 F 770 760",
			"RightPauldron": "ML 350 250 ML 350 340 RS 300 330 RS 280 300 RS 290 430 RS 310 475 RH 290 100", "RightUpperArm": "B 615 625 RS 320 570 ML 430 470 RS 430 560 RS 400 630 RS 430 640", "RightForearm": "RS 540 600 RS 500 570 ML 640 440 ML 590 500 WA 100 290 WA 60 360",
			"RightHand": "RH 450 480 RH 575 560", "RightFinger1": "RH 310 570", "RightFinger2": "RH 410 620", "RightFinger3": "RH 540 660",
			"LeftHand": "LH 490 230 LH 280 450 LH 440 470", "LeftFinger1": "LH 290 300", "LeftFinger2": "LH 380 330", "LeftFinger3": "LH 480 400", "LeftForearm": "LH 780 590 LH 720 340 LS 250 640",
			"LeftUpperArm": "LS 450 680 LS 370 690", "LeftFringe": "LS 400 570 LS 580 560", "LeftPauldron": "LS 480 370 LS 480 290 LS 480 480 F 680 540 FA 800 800 LS 430 300", "Ruff": "FA 740 740 FA 860 720 LS 250 340 FA 640 800",
			"Patch": "LH 470 100 LH 600 70 LH 640 200 LH 510 170", "Chest": "LH 230 200 LH 100 430 R 370 640 F 470 570 RS 270 660 LS 600 620 LH 330 40",
			"Belt": "WA 250 430 LH 150 550 LH 400 530 RS 400 720 ML 250 630", "Skirt": "WA 180 540 WA 770 600 RS 380 800 ML 330 720 LS 480 830", "Loincloth": "LH 380 650 LH 600 650",
			"Hips": "UN 560 500", "RightThigh": "FT 270 360", "LeftThigh": "FT 640 370", "RightShin": "FT 250 460", "LeftShin": "FT 710 450", "RightFoot": "FT 200 600", "LeftFoot": "FT 760 600",
			"Mace": "RS 540 350 F 210 520", "Haft": "RH 160 510 RH 690 680 LH 170 230 LH 620 410 LH 700 440 LH 770 480",
		},
	},
}
ARGS = sys.argv[sys.argv.index("--") + 1:]
WHO = ARGS[1]
ME = RABBITS[WHO]
SEED, VIEWS = ME["seed"], ALL_ROUND | ME["views"]


def look(folder, V, F, part, names):  # each part a color of its own, from all its views
	import colorsys
	bpy.ops.wm.read_factory_settings(use_empty=True)
	scene = bpy.context.scene
	me = bpy.data.meshes.new("All")
	me.from_pydata(V.tolist(), [], F.tolist())
	for k, n in enumerate(names):
		mat = bpy.data.materials.new(n)
		mat.diffuse_color = (*colorsys.hsv_to_rgb(k * 0.618 % 1, (1, 0.55)[k % 2], (1, 0.6, 0.85)[k % 3]), 1)
		me.materials.append(mat)
	me.polygons.foreach_set("material_index", part)
	scene.collection.objects.link(bpy.data.objects.new("All", me))
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light, scene.display.shading.color_type = "STUDIO", "MATERIAL"
	scene.view_settings.view_transform = "Standard"
	scene.render.resolution_x = scene.render.resolution_y = 600
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.clip_end = "ORTHO", 5000
	scene.collection.objects.link(cam)
	scene.camera = cam
	for v in VIEWS:
		d, q, c, s = camera(VIEWS[v])
		cam.location, cam.rotation_euler, cam.data.ortho_scale = c + d * 800, q.to_euler(), s
		scene.render.filepath = os.path.join(folder, f"{WHO}_{v}.png")
		bpy.ops.render.render(write_still=True)


def own_rules(V, F, part):  # where he has no crease to go by. (A part with no seed of its own, like a thigh, starts here)
	C, k = V[F].mean(1), {n: i for i, n in enumerate(names)}
	middle, crotch, gap, knee, ankle = ME["legs"]
	legs = np.isin(part, [k[n] for n in names if n == "Hips" or n[-4:] in ("high", "Shin", "Foot")])
	for s, side in (("Right", -1), ("Left", 1)):
		out = (C[:, 0] - middle) * side
		mine = legs & (out > 0)
		up = C[:, 2] > crotch + np.maximum(0, out - gap) * 0.7
		if knee[s]:
			part[mine] = np.where(C[mine, 2] > knee[s], k[s + "Thigh"], k[s + "Shin"])
		part[mine & up] = k["Hips"]
		part[mine & ~up & (part == k["Hips"])] = k[s + "Thigh"]
		part[mine & (C[:, 2] < ankle)] = k[s + "Foot"]
		part[mine & (C[:, 2] > ankle) & (part == k[s + "Foot"])] = k[s + "Shin"]
	if "Mouth" in k:  # its lip is round, so what lies deeper than the head's own egg is its inside
		near = np.isin(part, [k["Head"], k["Mouth"]])
		own = near & (part == k["Head"]) & ~((abs(C[:, 0]) < 17) & (abs(C[:, 2] - 83) < 10) & (C[:, 1] < 0))
		terms = lambda P: np.c_[P ** 2, P]
		egg = np.linalg.lstsq(terms(C[own]), np.ones(own.sum()), rcond=None)[0]
		mid = -egg[3:] / (2 * egg[:3])
		deep = 1 - np.sqrt(((C - mid) ** 2 @ egg[:3]) / (1 + mid ** 2 @ egg[:3]))
		part[near] = np.where((deep[near] > 0.035) & (abs(C[near, 0]) < 16) & (abs(C[near, 2] - 83.5) < 9) & (C[near, 1] < 0), k["Mouth"], k["Head"])
		for s, side in (("Right", -1), ("Left", 1)):  # his jacket's sleeves run into it
			cloth = np.isin(part, [k["Chest"], k[s + "UpperArm"]]) & (C[:, 0] * side > 0)
			part[cloth] = np.where((C[cloth, 0] * side > 25.5) & (C[cloth, 2] > 56), k[s + "UpperArm"], k["Chest"])
			along = lambda x, z: (C[:, 0] * side - x) * 0.92 + (C[:, 2] - z) * 0.38  # down his arm from there
			arm = np.isin(part, [k[s + "Band"], k[s + "Forearm"]])
			part[arm] = np.where(along(49.5, 79)[arm] > 0, k[s + "Band"], k[s + "Forearm"])
			part[(part == k[s + "Cuff"]) & (along(41.7, 77) > 0.8)] = k[s + "Forearm"]
	if "Rim" in k:
		disc = np.isin(part, [k["Shield"], k["Rim"]])
		P = C[disc]
		axes = np.linalg.eigh(np.cov(P.T))[1]
		Q = P @ axes[:, 1:]
		off = np.linalg.norm(Q - (Q.min(0) + Q.max(0)) / 2, axis=1)
		part[disc] = np.where(off > off.max() * 0.935, k["Rim"], k["Shield"])
	return part


V, F, E = read(ARGS[0])
names = list(SEED) + [s + n for n in ("Thigh", "Shin") for s in ("Right", "Left") if s + n not in SEED]
part = settle(own_rules(V, F, share_out(V, F, E, SEED, VIEWS)), E)
print({n: int((part == k).sum()) for k, n in enumerate(names)})
if "look" in ARGS:
	look(ARGS[-1], V, F, part, names)
	sys.exit()

V = smooth_cuts(V, F, E, part)
ALL = {(int(f[i]), int(f[(i + 1) % 3])): n for n, f in enumerate(F) for i in range(3)}
kind = lambda n: n.removeprefix("Right").removeprefix("Left").rstrip("0123456789")

# what each part hangs from; {s}: its own side
UNDER = {"Hips": None, "Chest": "Hips", "Head": "Chest", "Eye": "Head", "Pupil": "{s}Eye", "EarInner": "{s}Ear", "UpperArm": "Chest", "Forearm": "{s}UpperArm", "Hand": "{s}Forearm", "Finger": "{s}Hand", "Thumb": "{s}Hand", "Thigh": "Hips", "Shin": "{s}Thigh", "Foot": "{s}Shin",
	"Haft": "{s}Hand", "Axe": "{s}Haft", "Hilt": "RightHand", "Blade": "Hilt", "Mace": "Haft", "Shield": "LeftForearm", "Rim": "Shield", "Boss": "Shield", "Tail": "Hips", "Skirt": "Hips", "Studs": "Skirt", "Loincloth": "Hips",
	"Band": "{s}Forearm", "Cuff": "{s}UpperArm" if WHO == "berserker" else "{s}Forearm", "Trim": "{s}UpperArm", "Fringe": "{s}UpperArm", "Pauldron": "{s}UpperArm"}
HEAD = ("Ear", "Nose", "Teeth", "Tongue", "Mouth", "Brow", "Lash", "Muzzle")
def under(n):
	s = "Left" if n.startswith("Left") else "Right"
	p = UNDER.get(kind(n), "Head" if kind(n) in HEAD else "Chest")
	return p and p.format(s=s)
PARENT = {n: under(n) for n in names}
JOINTED = ("Hips", "Chest", "Head", "Ear", "UpperArm", "Forearm", "Hand", "Finger", "Thumb", "Thigh", "Shin", "Foot", "Cloak", "Tail")  # these turn at the line they were cut along
group = {}
for n in names:  # the jointed part each one moves with
	g = n
	while kind(g) not in JOINTED + ("Haft", "Hilt", "Shield"):
		g = PARENT[g]
	group[n] = g

# How far a cut end bulges out into its neighbor, in radii of the cut, so a joint shows no gap as it bends
BULGE = {("Head", "Scarf"): 0.5, ("Head", "Collar"): 0.5, ("Forearm", "UpperArm"): 0.7, ("Forearm", "Cuff"): 0.7, ("Forearm", "Trim"): 0.7, ("Hand", "Forearm"): 0.6, ("Hand", "Band"): 0.6, ("Hand", "Cuff"): 0.6, ("UpperArm", "Forearm"): 0.3, ("UpperArm", "Chest"): 0.6,
	("Thigh", "Hips"): 0.8, ("Thigh", "Shin"): 0.45, ("Shin", "Thigh"): 0.4, ("Shin", "Foot"): 0.6, ("Foot", "Shin"): 0.6, ("Hips", "Thigh"): 0.3, ("Finger", "Hand"): 0.4, ("Thumb", "Hand"): 0.4}
mesh, HEAD_MIDDLE = {}, V[F[part == names.index("Head")]].mean((0, 1))
for n in names:
	v, f, _ = piece(n, V, F, part, names, ALL, BULGE, kind, [m for m in names if group[m] == group[n] or {group[m], group[n]} <= {"Head", "RightEar", "LeftEar"}],
		{"Head": (HEAD_MIDDLE - V[F[part == names.index(n)]].mean((0, 1))) * 0.09} if "Ear" in n else {})  # (an ear's hollow runs down into his head, so no cap there; the ear goes on into it, so it can lean)
	mesh[n] = [list(v), f]

index = {n: i for i, n in enumerate(names)}
own = lambda ns: V[np.unique(F[np.isin(part, [index[n] for n in ns])])]


def seam(a, b):  # the middle of the line where what moves with a meets what moves with b
	A, B = ([index[n] for n in names if group[n] == g] for g in (a, b))
	line = [(V[u] + V[v]) / 2 for f, g, u, v, _ in E if (part[f] in A and part[g] in B) or (part[f] in B and part[g] in A)]
	if line:
		return Vector((np.min(line, axis=0) + np.max(line, axis=0)) / 2)
	p, mid = own([a]), own([b]).mean(0)  # they don't touch: a's nearest point
	return Vector(p[np.linalg.norm(p - mid, axis=1).argmin()])


JOINT = {}
for n in names:
	k = kind(n)
	if k == "UpperArm":
		JOINT[n] = Vector(ME["shoulder"][n[:-8]])
	elif k == "Hips":
		JOINT[n] = seam("Chest", "Hips")
	elif k in ("Haft", "Hilt"):
		JOINT[n] = seam(n, PARENT[n])
	elif k in JOINTED or k == "Shield":
		JOINT[n] = seam(n, group[PARENT[n]])
for s in ("Right", "Left"):  # whole balls, where the sculpt had the front of one; the pupil lies along it
	eye, pupil = s + "Eye", s + "Pupil"
	mid, radius = ball_fit(own([eye]))
	print(eye, "a ball of", round(radius, 2), "at", mid.round(1), "wide", np.ptp(own([eye]), axis=0).round(1), "off by", np.abs(np.linalg.norm(own([eye]) - mid, axis=1) - radius).max().round(2), "; pupil at", np.linalg.norm(own([pupil]) - mid, axis=1).min().round(2), np.linalg.norm(own([pupil]) - mid, axis=1).max().round(2))
	JOINT[eye] = JOINT[pupil] = Vector(mid)
	radius *= 0.97  # so the rim round it stands out of it
	mesh[eye] = [*map(list, ball(mid, radius))]
	P = own([pupil])
	ahead = Vector(P.mean(0) - mid).normalized()
	x = Vector((0, 0, 1)).cross(ahead).normalized()
	up = ahead.cross(x)
	wide, tall = (np.ptp(P @ np.array(a)) / 2 for a in (x, up))
	rings = [(1, 0.9), (1, 1.035), (0.6, 1.04)]  # from inside the eye out, then over it
	verts = [Vector(mid) + (ahead * math.sqrt(max(0, radius ** 2 - (wide * t * math.cos(a)) ** 2 - (tall * t * math.sin(a)) ** 2)) + x * wide * t * math.cos(a) + up * tall * t * math.sin(a)) * out for t, out in rings for a in np.arange(20) * math.tau / 20]
	mesh[pupil] = [verts + [Vector(mid) + ahead * radius * 1.042], [[i * 20 + j, i * 20 + (j + 1) % 20, i * 20 + 20 + (j + 1) % 20] for i in (0, 1) for j in range(20)] + [[i * 20 + j, i * 20 + 20 + (j + 1) % 20, i * 20 + 20 + j] for i in (0, 1) for j in range(20)] + [[40 + j, 40 + (j + 1) % 20, 60] for j in range(20)]]
for n, at, half, square in ME.get("fill", ()):  # behind what his arms cover in the sculpt, where it has nothing: a rounded box (square 1: an egg) inside this part, at a place or a joint
	p = np.array(ball((0, 0, 0), 1)[0])
	size = lambda p: (abs(p) ** (2 * square)).sum(1)[:, None] ** (1 / (2 * square))
	p /= size(p)
	k, mid = len(mesh[n][0]), np.array(JOINT[at] if isinstance(at, str) else at)
	if WHO == "mauler" and n == "Chest":  # strips of it ran out along his arms: drawn in to him
		far = size((np.array(mesh[n][0]) - mid) / half)
		mesh[n][0] = [Vector(v) for v in mid + (np.array(mesh[n][0]) - mid) / np.maximum(1, far / 1.12)]
	mesh[n][1] = [*mesh[n][1], *([k + i for i in f] for f in ball((0, 0, 0), 1)[1])]
	mesh[n][0] += [Vector(v) for v in p * half + mid]
if "Mace" in names:  # its handle had nothing inside his fists, and he lets go with one to swing it: a rod all along it
	P = own(["Haft"])
	mid, along = P.mean(0), np.linalg.eigh(np.cov(P.T))[1][:, 2]
	t = (P - mid) @ along
	mid = mid + np.median(P - mid - np.outer(t, along), 0)
	thick = np.median(np.linalg.norm(P - mid - np.outer(t, along), axis=1)) * 0.97
	v, f = tube([Vector(mid + along * a) for a in np.linspace(t.min() + 1, t.max() - 1, 6)], [thick] * 6)
	k = len(mesh["Haft"][0])
	mesh["Haft"] = [mesh["Haft"][0] + list(v), [*mesh["Haft"][1], *([k + i for i in g] for g in f)]]
for n in names:  # the rest: where what they hang from turns
	if n not in JOINT:
		JOINT[n] = JOINT[group[n]] if kind(n) != "Boss" else JOINT["Shield"]
print({n: tuple(round(c, 1) for c in JOINT[n]) for n in names if group[n] == n})

# all in one mesh, so the triangles go where the shape needs them
verts, faces, whose = [], [], []
for k, n in enumerate(names):
	whose += [k] * len(mesh[n][1])
	faces += [[i + len(verts) for i in f] for f in mesh[n][1]]
	verts += [tuple(v) for v in mesh[n][0]]
me = bpy.data.meshes.new("All")
me.from_pydata(verts, [], faces)
me.attributes.new("whose", "INT", "FACE").data.foreach_set("value", whose)
whole = bpy.data.objects.new("All", me)
bpy.context.scene.collection.objects.link(whole)
m = whole.modifiers.new("Fewer", "DECIMATE")
m.ratio = (TARGET - 370) / len(faces)  # less his eyelids, which tools/build-rabbits.py adds
small = whole.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
whose = np.zeros(len(small.polygons), int)
small.attributes["whose"].data.foreach_get("value", whose)
points, tris = [v.co.copy() for v in small.vertices], [list(p.vertices) for p in small.polygons]
tree = BVHTree.FromPolygons(points, tris)
off = np.sort([tree.find_nearest(v)[3] for v in own([n for n in names if kind(n) not in ("Eye", "Pupil")])[::7]])
print("off the .stl by", off.mean().round(2), "on average,", off[int(len(off) * 0.99)].round(2), "at 99%, of 150 tall")
assert off[int(len(off) * 0.99)] < 1, "he keeps his shape"


# The berserker's mouth: her sculpt's was open, all in one with her head. It's made shut, with a jaw of its own that drops from there.
def split(verts, faces, g):  # a mesh cut along g = 0: the verts, its faces outside (g > 0), those inside, and the verts on the cut
	verts, faces = [Vector(v) for v in verts], [list(f) for f in faces]
	d = [g(v) for v in verts]

	def cross(a, b):  # where the edge meets the cut
		out, in_ = (verts[a], verts[b]) if d[a] > 0 else (verts[b], verts[a])
		for _ in range(14):
			mid = (out + in_) / 2
			out, in_ = (mid, in_) if g(mid) > 0 else (out, mid)
		return (out + in_) / 2
	for f in faces:  # a vert close to the cut moves onto it, so it leaves no slivers
		for a, b in zip(f, f[1:] + f[:1]):
			for a, b in ((a, b), (b, a)):
				if d[a] * d[b] < 0 and ((at := cross(a, b)) - verts[a]).length < 0.25 * (verts[b] - verts[a]).length:
					verts[a], d[a] = at, 0
	new, sides = {}, ([], [])
	for f in faces:
		halves = ([], [])
		for a, b in zip(f, f[1:] + f[:1]):
			for sign, half in zip((1, -1), halves):
				if d[a] * sign >= 0:
					half.append(a)
			if d[a] * d[b] < 0:
				e = frozenset((a, b))
				if e not in new:
					new[e] = len(verts)
					verts.append(cross(a, b))
					d.append(0)
				for half in halves:
					half.append(new[e])
		for half, side in zip(halves, sides):
			if len(half) > 2 and (any(d[i] for i in half) or side is sides[0]):
				side += [[half[0], half[i], half[i + 1]] for i in range(1, len(half) - 1)]
	return verts, *sides, {i for i, x in enumerate(d) if x == 0}


def rim(faces, on):  # the edges a cut left open
	edges = {(a, b) for f in faces for a, b in zip(f, f[1:] + f[:1])}
	return [(a, b) for a, b in edges if (b, a) not in edges and a in on and b in on]


def fewer(verts, faces, count):
	me = bpy.data.meshes.new("Part")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("Part", me)
	bpy.context.scene.collection.objects.link(ob)
	ob.modifiers.new("Fewer", "DECIMATE").ratio = min(1, count / len(faces))
	me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
	return [v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons]


if "Mouth" in names:
	import bugparts
	FACE = ("Head", "Mouth", "Teeth", "Tongue")  # only these change: her other meshes stay as uploaded
	spare = int(np.isin(whose, [index[n] for n in FACE]).sum())
	skin = own(["Head"])
	middle, _ = ball_fit(skin[(skin[:, 1] < 0) & (skin[:, 2] > 68)])
	middle[0] = 0.3
	hinge = Vector(middle)  # her head is near a ball, so a jaw that turns about its middle slides along in its slot and opens no gap
	hole = lambda p: max((abs((p[0] - 0.4) / 17) ** 2.5 + abs((p[2] - 83.9) / 8.4) ** 2.5) ** 0.4 - 1, (p[1] + 8) / 20)  # her open mouth and its lips
	slot = lambda p: max(abs(p[0] - 0.3) - 14.5, p[2] - 87 + 5 * ((p[0] - 0.3) / 14.5) ** 2, p[1] + 9)  # the jaw: its sides, her lips (a scowl), its back
	v, f, _, on = split(*mesh["Head"], hole)

	# a smooth skin over the hole: how far out her head is all round it, carried on across (a thin plate through those points)
	def turned(p):
		q = np.array(p) - middle
		return (math.atan2(q[0], -q[1]), math.asin(q[2] / np.linalg.norm(q))), np.linalg.norm(q)
	near = [turned(p) for p in v if 0 <= hole(p) < 0.3]
	near = near[::max(1, len(near) // 400)]
	A, R = np.array([a for a, _ in near]), np.array([x for _, x in near])
	flat = lambda a: np.c_[np.ones(len(a)), a]
	def bend(a, b):
		d = ((a[:, None] - b[None]) ** 2).sum(2)
		return d * np.log(d + 1e-12)
	fit = np.linalg.solve(np.block([[bend(A, A) + np.eye(len(A)) * 1e-3, flat(A)], [flat(A).T, np.zeros((3, 3))]]), np.r_[R, 0, 0, 0])
	edge = {b: a for a, b in rim(f, on)}
	loop = [next(iter(edge))]
	while (n := edge[loop[-1]]) != loop[0]:
		loop.append(n)
	assert len(loop) == len(edge), "one hole"
	ring, last = np.array([turned(v[i])[0] for i in loop]), loop
	for t in np.linspace(1, 0, 13)[1:]:
		a = ring.mean(0) + (ring - ring.mean(0)) * t if t else ring.mean(0)[None]
		now = list(range(len(v), len(v) + len(a)))
		v += [Vector(middle + x * np.array((math.sin(u) * math.cos(w), -math.cos(u) * math.cos(w), math.sin(w)))) for (u, w), x in zip(a, np.c_[bend(a, A), flat(a)] @ fit)]
		for j in range(len(loop)):
			k = (j + 1) % len(loop)
			f += [[last[j], last[k], now[k]], [last[j], now[k], now[j]]] if t else [[last[j], last[k], now[0]]]
		last = now
	lips = []  # drawn in the skin where they meet, or her shut mouth wouldn't show
	tree = BVHTree.FromPolygons(v, f)
	for x in np.linspace(-14.2, 14.2, 17):
		lips.append(tree.ray_cast(Vector((x + 0.3, -100, 87.1 - 5 * (x / 14.5) ** 2)), Vector((0, 1, 0)))[0])
	v, f = fewer(v, f, spare - 1150)
	v, head, jaw, on = split(v, f, slot)
	count = len(v)

	def deeper(k):  # her skin again, k of the way out from the hinge
		v.extend([hinge + (p - hinge) * k for p in v[:count]])
		return len(v) - count
	walls = lambda faces, n: [t for a, b in rim(faces, on) for t in ([b, a, a + n], [b, a + n, b + n])]
	n = deeper(0.78)
	head += walls(head, n)
	dark = [[i + n for i in t] for t in jaw if max(v[i].z for i in t) > 72]
	n = deeper(0.86)
	jaw += walls(jaw, n) + [[i + n for i in t[::-1]] for t in jaw]
	assert not rim(jaw, set(range(len(v)))), "her jaw is closed all round"
	line = tube(lips, [0.25] + [0.55] * 15 + [0.25], 6)
	dark += [[i + len(v) for i in t] for t in line[1]]
	v += line[0]
	bugparts.mold("Tongue", (-12, -32, 74), (12, -10, 90), 0.4, lambda p, step: bugparts.egg(p, (0.3, -20.8, 82), (8.5, 5.2, 3.2)), 90, 2)
	tongue, quads, mid, _ = bugparts.molds["Tongue"]
	made = {"Head": (v, head), "LowerJaw": (v, jaw), "Mouth": (v, dark), "Tongue": ([p + mid for p in tongue], [[t[0], t[i], t[i + 1]] for t in quads for i in range(1, len(t) - 1)]),
		"Teeth": ([Vector((p.x, p.y - 1.9 - 0.08 * max(0, p.z - 85), min(87.2, p.z - 1.4))) for p in points], [tris[i] for i in np.flatnonzero(whose == index["Teeth"])])}  # down from under her upper lip and out over the lower one
	stay = ~np.isin(whose, [index[n] for n in FACE])
	tris, whose = [t for t, s in zip(tris, stay) if s], whose[stay]
	index["LowerJaw"] = len(names)
	names.append("LowerJaw")
	JOINT |= {"LowerJaw": hinge, "Tongue": hinge}
	PARENT |= {"LowerJaw": "Head", "Tongue": "LowerJaw"}
	group |= {"LowerJaw": "LowerJaw", "Tongue": "LowerJaw"}
	ME["color"]["LowerJaw"] = ME["color"]["Head"]
	for n, (v, f) in made.items():
		tris += [[i + len(points) for i in t] for t in f]
		points += v
		whose = np.append(whose, [index[n]] * len(f))
	print("her face:", {n: len(f) for n, (_, f) in made.items()}, "triangles, was", spare, "; hinge", hinge)

TITLE = "Rabbit " + WHO.title()
OUT = os.path.join(ROOT, "assets", "models", "rabbit-" + WHO)
os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene, obs, total = bpy.context.scene, {}, 0
paint = COLOR | ME["color"]
for k, n in enumerate(names):
	fs = [tris[i] for i in np.flatnonzero(whose == k)]
	used = {v: i for i, v in enumerate(sorted({v for f in fs for v in f}))}
	me = bpy.data.meshes.new(n)
	me.from_pydata([points[v] - JOINT[n] for v in used], [], [[used[v] for v in f] for f in fs])
	assert len(fs) > 3, (n, "has nothing left")
	me.shade_smooth()
	me.set_sharp_from_angle(angle=r(40))
	mat = bpy.data.materials.new(n)
	mat.diffuse_color = (*[c ** 2.2 for c in paint[kind(n)]], 1)
	mat.use_nodes = True
	next(x for x in mat.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs[0].default_value = mat.diffuse_color
	me.materials.append(mat)
	ob = obs[n] = bpy.data.objects.new(n, me)
	ob["moves with"] = group[n]
	scene.collection.objects.link(ob)
	total += len(fs)
	ob.select_set(True)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(OUT, "meshes", n + ".obj")), export_selected_objects=True, export_materials=False)
	named(file)
	ob.select_set(False)
print({n: len(o.data.polygons) for n, o in obs.items()})
assert total <= TARGET, total
for n, ob in obs.items():
	ob.rotation_mode = "QUATERNION"
	ob.parent = obs.get(PARENT[n])
	ob.location = JOINT[n] - (JOINT[PARENT[n]] if PARENT[n] else Vector())
print("cut into", len(obs), "parts,", total, "triangles")
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, TITLE + ".blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, TITLE + ".glb"), export_animations=False)
