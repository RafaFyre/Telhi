# The nine guns, chunky, with double-thick barrels, and the twenty-one other weapons to match. Looks only, not in the game yet.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-guns.py -- guns|weapons|weapons500|weapons250 ["Heavy MG" ...]
# weapons500 and weapons250: the ones for the game again, with at most that many triangles each.
# Names after the set: only their close-ups are drawn again, which is quicker.
# Writes assets/models/guns/ (or weapons/): a .blend and pictures. Sizes are centimetres of a real gun (x ahead, z up, the top of the
# grip at 0), made chunky as each piece is built (gunparts.py).
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunparts
from gunparts import WIDE, _plate, at, bar, barrel, box, camera, finish, grip, plate, rail, rod, strip, stage, start, top_handle, trigger

SET, *ONLY = sys.argv[sys.argv.index("--") + 1:]
assert SET in ("guns", "weapons", "weapons500", "weapons250"), "end the command with -- guns or -- weapons"
gunparts.DETAIL = int(SET[7:] or 1000) if SET != "guns" else 1000
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", SET)
def pick(full, half, quarter):
	"""One of these, by how many triangles the set is made to."""
	return {1000: full, 500: half, 250: quarter}[gunparts.DETAIL]


def thin(line, step):
	"""Every step-th point of a line, and its last."""
	return line[:-1:step] + line[-1:]


def carbine():
	start("Carbine", (8.3, 7.5), (-7.7, 4))
	plate([(-9, 3), (-9, 0.6), (-6, -0.6), (8.6, -0.6), (9, -4), (18.5, -4), (18.5, 3)], 3.6, "steel")
	plate([(-10, 2.8), (19, 2.8), (19, 7.4), (-7.5, 7.4), (-10, 6.2)], 4.2, "steel", 0.5)
	plate([(16.5, 1.8), (37, 2.2), (38, 3), (38, 6.8), (37, 7.6), (16.5, 7.6)], 5, "olive", 0.7)
	for i in range(4):  # vents
		x = 19.5 + 4.6 * i
		plate([(x, 3.9), (x + 2.8, 3.9), (x + 3.4, 5.5), (x + 0.6, 5.5)], 5.1, "dark", 0)
	box(0.5, 7.5, 4.2, 6.2, 4.3, "dark", 0)  # ejection port
	rail(-7, 37, 7.5)
	grip("olive")
	trigger(-0.6, 8, -0.4)
	bar([(13.2, -2.5), (13.7, -7), (15.2, -12), (17.8, -17), (19.2, -19)], 6.4, 2.7, "steel", 0.5)
	for d in (-2, 2):  # its ribs
		bar([(13.3 + d, -5), (13.8 + d, -8), (15.3 + d, -12.3), (17.5 + d, -16.4)], 0.8, 3.1, "dark", 0)
	rod((-9, 0, 4.4), (-28, 0, 4.4), 1.5, "bare")
	plate([(-15, 6.4), (-17, 7), (-31, 7.2), (-32.5, 6.2), (-32.5, -5), (-31.5, -5.8), (-29, -5.6), (-20.5, 1), (-15.5, 2)], 3.6, "olive", 0.6)
	plate([(-28.5, 1.8), (-23, 1.8), (-28.5, -2.6)], 3.7, "dark", 0)
	box(-33.6, -32.2, -5.4, 6.8, 3.8, "dark", 0.4)
	barrel(37.5, 49, 4.7, 1.9)
	plate([(31.5, 8), (35.5, 8), (34.4, 11.6), (32.8, 11.6)], 1.4, "steel", 0.2)
	plate([(-3.5, 8), (6, 8), (6, 9.4), (5, 12.8), (-2, 12.8), (-3.5, 11.4)], 3.8, "steel", 0.6)  # red dot sight
	rod((5.2, 0, 10.9), (5.75, 0, 10.9), 1.3, "lens", 16, 0)
	rod((-3.3, 0, 10.6), (-3.65, 0, 10.6), 1.2, "lens", 16, 0)


def bullpup():
	start("Bullpup", (8, 4.3), (-11, 6.4))
	plate([(-37, 7), (-34, 8.6), (-12, 8.8), (10, 7.6), (25, 6.8), (28.5, 5), (28.5, 2), (25, -0.6), (10, -1), (-9, -0.6), (-26, -1.4), (-31, -5.2), (-35, -6), (-37.5, -5)], 5.4, "brown", 1.3)
	plate([(-38.6, 7), (-36.6, 7.4), (-36.8, -5.4), (-38.6, -5)], 5, "dark", 0.4)
	top_handle(-7, 8.5, 18, 7.2, 5.2, "brown")  # carry handle
	box(-1, 12, 13.4, 14.5, 1.5, "steel", 0.2)
	grip("brown")
	bar([(-0.6, 0), (0.5, -4), (3, -7.6), (9, -7.6), (12, -5), (13, -0.4)], 1.3, 2.2, "brown", 0.4)  # a guard for the whole hand
	bar([(3, 0), (3.5, -1.8), (4.4, -3.4)], 0.8, 0.9, "bare", 0.1)
	plate([(-27, 0), (-14.8, 0), (-15.4, -4), (-26, -4)], 4.2, "steel", 0.4)
	bar([(-20.8, -3), (-20.6, -8), (-19.8, -13), (-18.4, -17.6), (-17.6, -19.6)], 6.4, 2.9, "amber", 0.6)
	for i, (x, z) in enumerate([(-20.7, -6.4), (-20.5, -9.4), (-20, -12.4), (-19.2, -15.4)]):  # the rounds inside
		tilt = 0.03 + 0.05 * i
		c, s = math.cos(tilt) * 2.6, math.sin(tilt) * 1.9
		bar([(x - c, z - s), (x + c, z + s)], 1.2, 3.1, "brass", 0)
	for i in range(5):  # honeycomb vents
		x, z = 10.5 + 2.9 * i, 4.4 if i % 2 else 2
		rod((x, -2.76, z), (x, 2.76, z), 1.25, "dark", 6, 0)
	box(-30, -22, 3.2, 5.6, 5.5, "dark", 0)
	box(-9, 3, 5.2, 5.9, 5.8, "amber", 0)
	barrel(28, 38, 3.6, 1.9)


def lmg():
	start("Box LMG", (7.55, 9), (-11, 5))
	plate([(-13, 0), (-10, -1.4), (19, -1.4), (21, 0), (21, 6.4), (20, 7.4), (-12, 7.4), (-13, 6.4)], 5.6, "steel", 0.5)
	plate([(-8, 7), (15, 7), (14, 9.6), (11, 10.2), (-4, 10.2), (-7, 9)], 5, "olive", 0.6)  # feed cover
	rail(-3, 11, 10.2)
	grip("dark")
	trigger(-0.6, 7.5, -1)
	box(8, 25, -19, -3.4, 10.5, "olive", 0.9)  # ammo box
	box(7.6, 25.4, -5.4, -4.2, 11, "steel", 0.2)
	for s in (-1, 1):
		plate([(11, -16), (22, -16), (22, -8), (11, -8)], 0.5, "steel", 0.15, y=5.3 * s)
	box(12, 21, -3.6, -1.2, 4.6, "steel", 0.2)
	for i in range(11):  # the belt, up out of the box and over into the gun's left side
		t = i / 10 * math.pi * 0.62
		y, z = 2.6 + 3.1 * math.sin(math.pi * 0.36 + t), 2.6 - 6.4 * math.cos(t * 1.55)
		rod((9.4, y, z), (14.8, y, z), 0.62, "brass", 10, 0)
		rod((14.7, y, z), (16.6, y, z), 0.36, "bare", 8, 0)
	plate([(20.5, -0.6), (39, 0), (40, 1), (40, 3.4), (20.5, 3.4)], 5.6, "olive", 0.7)  # handguard
	plate([(20.5, 6), (41, 6), (42, 6.8), (41, 7.8), (20.5, 7.8)], 4.6, "steel", 0.4)  # heat shield
	for i in range(5):
		box(23 + 3.6 * i, 25.2 + 3.6 * i, 7.3, 7.9, 2.4, "dark", 0)
	rod((39, 0, 0.7), (51, 0, 0.7), 1, "bare")  # gas tube
	barrel(20.5, 103, 4.6, 2.2)
	box(48.5, 51.5, -0.6, 8.6, 5.6, "steel", 0.5)
	plate([(49, 8.4), (51.2, 8.4), (50.6, 12.2), (49.6, 12.2)], 1.2, "steel", 0.2)
	bar([(16.5, 8), (16.5, 13), (18, 14.2), (28, 14.2)], 1.5, 1.6, "steel", 0.3)  # carry handle
	rod((19, 0, 14.2), (29, 0, 14.2), 1.5, "dark", 14, 0.4)
	for s in (-1, 1):  # bipod
		rod((50, 1.6 * s, -0.2), (53, 8.5 * s, -19), 0.85, "bare", 12)
		rod((50, 1.6 * s, -0.2), (51.3, 4.7 * s, -8.5), 1.2, "steel", 12)
		box(51, 55.6, -20, -18.6, 2.6, "dark", 0.4, y=8.6 * s)
	plate([(-12.5, 6.2), (-18, 6), (-35, 7.4), (-37.5, 6.6), (-37.5, -7), (-34, -7.4), (-28, -3), (-20, 0), (-12.5, 0)], 4.2, "olive", 0.8)
	plate([(-32, 3), (-22, 3), (-22, 2), (-32, -2.4)], 4.3, "dark", 0)
	box(-38.8, -37.2, -7, 6.8, 4.6, "dark", 0.5)


def smg():
	start("Stubby SMG", (8, 5), (-8, 3))
	plate([(-11, 0), (-9, -1), (20, -1), (21, 0), (21, 7), (19, 8.4), (-9, 8.4), (-11, 7)], 5, "sand", 0.8)
	box(-2, 7, 4, 6.2, 5.1, "dark", 0)
	rail(-7, 17, 8.3)
	grip("dark")
	trigger(-0.6, 7.5, -0.8)
	plate([(8.5, 0), (19, 0), (18.2, -5), (9.3, -5)], 4, "sand", 0.4)
	bar([(13.8, -4), (13.8, -12), (13.8, -23)], 5.6, 2.9, "steel", 0.5)  # long and straight
	bar([(13.8, -22), (13.8, -24)], 6.8, 3.4, "dark", 0.4)
	for z in (-9, -13, -17):
		box(11, 16.6, z - 0.6, z + 0.6, 3.1, "dark", 0)
	for s in (-1, 1):
		rod((-10, 1.3 * s, 6), (-24, 1.3 * s, 6), 0.85, "bare", 12)
	plate([(-23, 7.8), (-26.5, 7.8), (-26.5, -4), (-24.5, -4), (-23, 3)], 4.4, "dark", 0.5)
	barrel(20.5, 30, 4, 2)
	plate([(15, 9), (19.5, 9), (18.6, 12.4), (16, 12.4)], 1.5, "steel", 0.2)
	plate([(-7, 9), (-2.5, 9), (-3.4, 12.4), (-6, 12.4)], 2.6, "steel", 0.2)


def shotgun():
	start("Shotgun", (12.5, 9), (-8.5, 5))
	plate([(-12, 5), (-10, 0), (-7, -1), (17, -1), (19, 0), (19, 7.6), (17, 9), (-7, 9), (-12, 7)], 5, "steel", 0.7)
	box(2, 12, 4.4, 7, 5.1, "dark", 0)
	grip("dark")
	trigger(-0.6, 8, -0.8)
	barrel(18, 60, 6.4, 2.6)
	rod((18, 0, 0.9), (55, 0, 0.9), 2.2, "steel", 20)  # the tube under it
	rod((54, 0, 0.9), (58, 0, 0.9), 2.6, "dark", 20)
	box(50, 54, -0.6, 8, 3.4, "steel", 0.4)
	plate([(26, -2.4), (44, -2.4), (46, -1), (46, 3), (44, 4), (26, 4), (24, 3), (24, -1)], 5.6, "rust", 0.8)  # pump
	for i in range(4):
		box(27.2 + 4.6 * i, 29.4 + 4.6 * i, -2.8, 3.2, 5.9, "dark", 0.15)
	plate([(-11, 7.4), (-20, 6.6), (-36, 7.4), (-38, 6.4), (-38, -6), (-35, -6.6), (-24, -1), (-11, 0.6)], 4.4, "rust", 0.9)
	box(-40, -37.6, -6, 6.8, 4.7, "dark", 0.5)
	for i in range(4):  # spare shells
		x = -31 + 4.6 * i
		for s in (-1, 1):
			rod((x, 2.7 * s, 0.6 + (0.6 * i if i else 0)), (x, 2.7 * s, 5.2), 1.25, "lens", 12, 0)
			rod((x, 2.7 * s, 0), (x, 2.7 * s, 1.6 + 0.4 * i), 1.35, "brass", 12, 0)
	plate([(51, 8), (54, 8), (53.4, 11.4), (51.8, 11.4)], 1.3, "lens", 0.2)


def long_rifle():
	start("Long Rifle", (8.5, 15), (-9.5, 5))
	plate([(-12, 0), (-9, -1), (30, -1), (44, 0.6), (46, 2), (46, 4.4), (-12, 4.4)], 5, "slate", 0.7)
	plate([(-10, 4), (24, 4), (24, 8), (22, 8.8), (-8, 8.8), (-10, 7.6)], 4, "steel", 0.6)
	box(1, 8, 5, 7.4, 4.1, "dark", 0)
	grip("slate")
	trigger(-0.6, 8, -0.8)
	plate([(9, 0), (21, 0), (20.4, -8.4), (9.8, -7.4)], 3.4, "steel", 0.5)
	plate([(-11.5, 4), (-16, 3.4), (-20, 7.6), (-38, 7.6), (-40, 6.4), (-40, -6.4), (-37, -7), (-28, -2.4), (-18, -1.4), (-11.5, 0)], 4.4, "slate", 0.8)
	plate([(-34, 2.6), (-24, 2.6), (-24, 0.8), (-34, -2.4)], 4.5, "dark", 0)
	box(-33, -21, 7.2, 9.4, 3.6, "dark", 0.6)  # cheek rest
	box(-42, -39.6, -6.4, 7, 4.7, "dark", 0.5)
	barrel(23, 184, 6.2, 2.2)  # twice as long as it was, as the Box LMG's: Rafa's call
	for i in range(9):  # flutes
		box(52 + 13 * i, 61 + 13 * i, 5.6, 6.8, 3.2, "dark", 0)
	rod((-3, -2.4, 6), (-5, -6, 4.6), 0.8, "bare", 12)  # bolt
	rod((-5, -5.6, 4.8), (-5.4, -7, 4.2), 1.5, "dark", 12, 0.4)
	for x in (1, 17):  # scope
		plate([(x - 2, 8.4), (x + 2, 8.4), (x + 2, 13), (x - 2, 13)], 2.4, "steel", 0.3)
	rod((-8, 0, 13.6), (26, 0, 13.6), 2, "dark", 20)
	rod((-9.4, 0, 13.6), (-1.5, 0, 13.6), 2.8, "dark", 20, 0.4)
	rod((20, 0, 13.6), (35, 0, 13.6), 3.7, "dark", 20, 0.5)
	rod((34.8, 0, 13.6), (35.2, 0, 13.6), 2.9, "lens", 20, 0)
	rod((9, 0, 13.6), (9, 0, 17.4), 1.7, "steel", 14, 0.3)
	rod((9, -2.6, 13.6), (9, 2.6, 13.6), 1.6, "steel", 14, 0.3)


def hand_cannon():
	start("Hand Cannon", (5, 5.3), (15.5, 2.2))
	plate([(-11, 1), (-9, -1), (13, -1), (15, 0.6), (15, 2.6), (-11, 2.6)], 3.2, "bare", 0.5)
	plate([(-11, 1), (-4, 1), (-4, 9.8), (-8, 9.8), (-11, 6)], 3.6, "bare", 0.6)
	plate([(-6, 8.6), (17, 8.6), (17, 10.6), (-6, 10.6)], 2.6, "bare", 0.4)  # top strap
	rod((-3.6, 0, 5), (11.5, 0, 5), 4.7, "steel", 12, 0.5)  # the wheel
	for i in range(6):
		a = math.radians(60 * i + 30)
		y, z = 3.95 * math.cos(a), 5 + 3.95 * math.sin(a)
		rod((2, y / WIDE, z), (9.6, y / WIDE, z), 0.95, "dark", 8, 0)
	plate([(12, -0.4), (38, 1.6), (40, 3), (40, 10), (38, 11), (12, 11)], 3, "bare", 0.7)  # shroud
	for i in range(3):
		box(19 + 6 * i, 22.4 + 6 * i, 8.6, 9.9, 3.1, "dark", 0)
	rod((39, 0, 6.6), (40.1, 0, 6.6), 1.6, "dark", 20, 0)
	_plate([(-7.6, 1.4), (-0.6, 1.4), (-1.4, -3.6), (-4.4, -10.6), (-11.6, -9.4), (-9.6, -3.6)], 5.2, "wood", 0.9)
	trigger(-0.4, 9, -0.6)
	bar([(-9.5, 7), (-13, 9.8), (-16, 10.4)], 1.8, 1.8, "steel", 0.3)  # hammer
	plate([(33, 10.6), (38, 10.6), (37, 13.2), (35.6, 13.2)], 1.1, "lens", 0.2)


def lever_gun():
	start("Lever Gun", (10.5, 11))
	plate([(-11, 1), (-8, -1), (16, -1), (18, 0), (18, 7.6), (-4, 8.4), (-11, 5.4)], 4, "brass", 0.6)
	box(1, 10, 4, 6.4, 4.1, "dark", 0)
	plate([(-9, 5.8), (-15, 4.4), (-24, 0.4), (-30, -4), (-31, -8), (-27, -10.4), (-21, -7), (-14, -2), (-9, 0.4)], 3.8, "wood", 0.9)  # sawn off
	for x, z in ((-17, 0.2), (-20.6, -1.8)):  # tape round the crack
		bar([(x - 2, z + 3.5), (x + 2, z - 3.5)], 1.9, 4, "tape", 0.2)
	bar([(8, -1), (7, -4), (1, -5), (-5, -5.6), (-12, -8), (-14.5, -11.5), (-10, -14.6), (-2, -13), (3, -9), (6.5, -4.6)], 1.2, 1.8, "steel", 0.15)  # loop lever
	bar([(1, -0.6), (1.6, -2), (2.8, -3.6)], 0.9, 0.9, "bare", 0.1)
	barrel(17.5, 50, 5.8, 2)
	rod((17.5, 0, 1.6), (46, 0, 1.6), 1.6, "rust", 16)
	plate([(18, -0.8), (35, 0), (36.4, 1), (36.4, 5), (18, 5.4)], 4.4, "wood", 0.8)
	for x in (38, 44.5):  # pipe clamps
		box(x, x + 2.6, -0.4, 8.4, 3.4, "steel", 0.4)
	for i in range(3):
		box(23 + 2.6 * i, 25.2 + 2.6 * i, -0.9, 8, 4.6, "tape", 0.3)
	bar([(-7, 7), (-10, 9.4), (-12.6, 10)], 1.7, 1.7, "steel", 0.3)
	plate([(45, 8), (47.4, 8), (46.8, 10.8), (45.6, 10.8)], 1.1, "bare", 0.1)


def launcher():
	start("Drum Launcher", (20, 8), (-7, 5.3))
	plate([(-12, 1), (-9, -1), (8, -1), (8, 14), (4, 14), (-6, 9), (-12, 8)], 4.4, "steel", 0.7)
	rod((7.5, 0, 5.4), (29, 0, 5.4), 9, "sand", 12, 0.8)  # the drum
	rod((11.5, 0, 5.4), (13.5, 0, 5.4), 9.3, "steel", 12, 0.2)
	rod((23.5, 0, 5.4), (25.5, 0, 5.4), 9.3, "steel", 12, 0.2)
	for i in range(6):
		a = math.radians(60 * i + 90)
		y, z = 5.5 * math.cos(a) / WIDE, 5.4 + 5.5 * math.sin(a)
		rod((28, y, z), (29.4, y, z), 2.3, "dark", 14, 0)
		rod((28, y, z), (29.8, y, z), 1.5, "amber", 12, 0)
	plate([(5, 13.6), (33, 13.6), (33, 16.4), (7, 16.4)], 3, "steel", 0.5)
	rail(7, 31, 16.2)
	plate([(30.5, 0), (34, 0), (34, 15), (30.5, 15)], 4.4, "steel", 0.5)
	barrel(33, 55, 9.6, 3.8)
	plate([(33, 0.6), (46, 2), (46, 5.4), (33, 5.4)], 3.8, "sand", 0.6)
	bar([(40, 3), (40, -4), (39.4, -9)], 4.6, 3.2, "dark", 0.7)  # front grip
	grip("dark")
	trigger(-0.6, 8, -0.8)
	rod((-11, 0, 4.6), (-26, 0, 4.6), 1.7, "bare")
	plate([(-22, 7.4), (-35, 8), (-37, 7), (-37, -6), (-33, -6.4), (-22, 1.6)], 4.2, "sand", 0.8)
	box(-39, -36.6, -6, 7.4, 4.6, "dark", 0.5)
	plate([(24, 17), (28, 17), (28, 22), (24, 22)], 3, "steel", 0.4)
	rod((27.8, 0, 19.8), (28.3, 0, 19.8), 1.4, "lens", 14, 0)


def slab(points, x0, x1, color, bevel=0.35):
	"""An outline seen from ahead, [(y, z)], from x0 to x1."""
	ob = _plate(points, x1 - x0, color, bevel, -(x0 + x1) / 2)
	ob.rotation_euler.z = math.pi / 2
	return ob


def thread(x0, x1, z, r, out, turns, color, way=1):
	"""A screw's ridge round a barrel of radius r. way: -1 winds it the other way."""
	if gunparts.DETAIL == 250:
		return tube(x0, x1, out * 0.95, color, out * 0.95)
	if gunparts.DETAIL == 500:  # bands: so few steps would sink into the barrel
		long = (x1 - x0) / (2 * turns)
		for i in range(2 * turns):
			tube(x0 + long * (i + 0.2), x0 + long * (i + 0.8), r * 1.18, color, r * 1.18)
		return
	verts, faces, n = [], [], turns * 8
	a, b = at(x0), at(x1)
	half = (b - a) / turns * 0.24
	for i in range(n + 1):
		turn = way * i / 8 * math.tau
		c, k, x = math.cos(turn), math.sin(turn), a + (b - a) * i / n
		verts += [(x - half, r * c, z + r * k), (x, out * c, z + out * k), (x + half, r * c, z + r * k)]
		if i:
			j = 3 * i
			faces += [(j - 3, j, j + 1, j - 2), (j - 2, j + 1, j + 2, j - 1)]
	faces += [(0, 1, 2), (3 * n + 2, 3 * n + 1, 3 * n)]
	me = bpy.data.meshes.new("thread")
	me.from_pydata(verts, [], [f[::way] for f in faces])
	ob = bpy.data.objects.new("thread", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, color, 0)


REAL = (1, 1)  # these are drawn chunky already


def tube(x0, x1, r, color, tip):
	"""Eight sides with no ends, for a piece whose ends are inside others."""
	ob = rod((x0, 0, 0), (x1, 0, 0), r, color, 8, 0, tip=tip)
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if len(f.verts) != 4], context="FACES_ONLY")
	bm.to_mesh(ob.data)
	bm.free()


def handle(x0, x1, r=2.1):
	rod((x0, 0, 0), (x1, 0, 0), r, "dark", 12)
	n = pick(round((x1 - x0) / 3.4), round((x1 - x0) / 3.4), 3)
	for i in range(n):  # its wrap
		x = x0 + (x1 - x0) * (i + 0.5) / n
		rod((x - 0.8, 0, 0), (x + 0.8, 0, 0), r * 1.16, "steel", 12, 0)


def sword():
	start("Sword", chunk=REAL)
	handle(-9, 5)
	rod((-11.5, -2.6, 0), (-11.5, 2.6, 0), 3.8, "bare", 8, 0.5)  # pommel
	plate([(4, -3), (4.6, -10), (8.6, -12.4), (8.6, -4), (9.6, 0), (8.6, 4), (8.6, 12.4), (4.6, 10), (4, 3)], 4.6, "bare", 0.6)  # guard
	plate([(8, -4.6), (30, -4.4), (52, -5.8), (68, 0), (52, 5.8), (30, 4.4), (8, 4.6)], 2.8, "brass", 0.85)
	plate([(9, -1.2), (46, -1.2), (50, 0), (46, 1.2), (9, 1.2)], 2.95, "dark", 0)


def club():
	start("Club", chunk=REAL)
	handle(-10, 8, 2.3)
	rod((-12.6, 0, 0), (-9.6, 0, 0), 3.3, "bare", 8, 0.4)
	rod((7.5, 0, 0), (26, 0, 0), 2.3, "wood", 8, 0.2, tip=4.4)
	rod((25.5, 0, 0), (52, 0, 0), 5.6, "wood", 8, 0.7, tip=7.4)
	for x, r in ((27.5, 6.1), (38, 6.9), (48, 7.6)):
		rod((x - 1.5, 0, 0), (x + 1.5, 0, 0), r, "steel", 8, 0.3)
	for row, x in enumerate((32.8, 43)):  # spikes, in the middle of its flats
		for i in range(4):
			a = math.radians(90 * i + 22.5 + 45 * row)
			c, k = math.cos(a), math.sin(a)
			rod((x, 5 * c, 5 * k), (x, 11.6 * c, 11.6 * k), 1.9, "brass", 6, 0, tip=0.25)
	rod((51.5, 0, 0), (58, 0, 0), 2.6, "brass", 6, 0, tip=0.3)


def studs(spots, rings, sides, color):
	"""Studs or spikes as one mesh, open where they stand: spots is [(foot, which way it points)], rings [(height, radius)] going up, 0 for a point."""
	if gunparts.DETAIL < 1000:  # three-sided points
		rings, sides = [(rings[0][0], rings[0][1] * 1.15), (max(h for h, _ in rings) + 0.3, 0)], 3
	verts, faces = [], []
	for foot, up in spots:
		up = Vector(up).normalized()
		a = up.cross((1, 0, 0))
		b, below = up.cross(a), None
		for high, r in rings:
			j, n = len(verts), sides if r else 1
			for i in range(n):
				turn = math.tau * (i + 0.5) / sides
				verts.append(Vector(foot) + up * high + (a * math.cos(turn) + b * math.sin(turn)) * r)
			if below is not None:
				faces += [(below + i, below + (i + 1) % sides, j + (i + 1) % sides, j + i) if r else (below + i, below + (i + 1) % sides, j) for i in range(sides)]
			below = j
		if r:
			faces.append(tuple(range(below, below + sides)))
	me = bpy.data.meshes.new("studs")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("studs", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, color, 0)


def kanabo():
	start("Kanabo", chunk=REAL)
	rod((-13, 0, 0), (13, 0, 0), 2.5, "dark", 8, 0)
	thread(-12.4, 12.4, 0, 2.4, 3.2, 4, "steel")  # its wrap
	rod((-15, 0, 0), (-12.4, 0, 0), 3.5, "bare", 8, 0)
	rod((-14.8, 0, 0), (-18, 0, 0), 2.9, "steel", 8, 0, tip=1.5)
	rod((12.4, 0, 0), (15, 0, 0), 3.5, "bare", 8, 0)
	rod((14.6, 0, 0), (24, 0, 0), 2.9, "oak", 8, 0, tip=3.3)  # the bare wood
	rod((23.4, 0, 0), (34.4, 0, 0), 3.7, "steel", 8, 0, tip=5.4)
	rod((34.3, 0, 0), (120.8, 0, 0), 5.4, "steel", 8, 0, tip=6.6)
	rod((120.7, 0, 0), (123.8, 0, 0), 6.55, "steel", 8, 0, tip=4.6)
	spots = []
	flats, along = pick(8, 8, 6), pick(8, 8, 5)
	for i in range(flats):  # studs down the middle of its flats, every other row half a step on
		a = math.radians(360 * (i + pick(0.5, 0.5, 0)) / flats)
		c, k = math.cos(a), math.sin(a)
		for j in range(along):
			x = 39.5 + 82.4 / along * (j + 0.5 * (i % 2))
			r = (5.4 + 1.2 * (x - 34.3) / 86.5) * math.cos(math.pi / flats)  # out to the flat
			spots.append(((x, r * c, r * k), (0, c, k)))
	studs(spots, [(-0.4, 2.1), (1.5, 1.1)], 4, "brass")


def great_kanabo():
	start("Great Kanabo", chunk=REAL)
	rod((-26, 0, 0), (17, 0, 0), 2.8, "dark", 8, 0)  # long enough for two hands
	thread(-25, 16, 0, 2.7, 3.5, pick(4, 2, 0), "oak")
	rod((-28.6, 0, 0), (-25, 0, 0), 4.4, "bare", 8, 0)
	if gunparts.DETAIL == 1000:
		rod((-28.4, 0, 0), (-32, 0, 0), 3.4, "steel", 8, 0, tip=1.8)
	rod((15.4, 0, 0), (18.4, 0, 0), 4.4, "bare", 8, 0)
	rod((18, 0, 0), (25, 0, 0), 4, "steel", 8, 0, tip=6.4)
	rod((24.6, 0, 0), (27.4, 0, 0), 7.6, "oak", 8, 0)
	spots = []
	flats, tiers = pick(8, 8, 6), pick(8, 4, 2)
	long = 83.2 / tiers
	for i in range(tiers):  # its tiers, each wider than the last, a band ahead of each, a stud on each flat
		x, r = 27 + long * i, 7.2 + 10 / tiers * i
		tip = r + 0.6 + 10 / tiers - 1.25
		tube(x, x + long - 2, r, "steel", tip)
		rod((x + long - 2.4, 0, 0), (x + long + 0.2, 0, 0), tip + 0.6, "oak", 8, 0)
		flat = (r + tip) / 2 * math.cos(math.pi / flats)
		for j in range(flats):
			a = math.radians(360 * (j + pick(0.5, 0.5, 0)) / flats)
			c, k = math.cos(a), math.sin(a)
			spots.append(((x + long / 2 - 1, flat * c, flat * k), (0, c, k)))
	studs(spots, [(-0.4, 2.3), (1.9, 0)], 4, "brass")
	rod((110, 0, 0), (113.4, 0, 0), 15, "steel", 8, 0)  # its stepped end
	rod((113, 0, 0), (116, 0, 0), 10.5, "bare", 8, 0)


def cutlery_handle():
	"""Black scales riveted to a steel tang: the kitchen set's."""
	shape = [(-22, -4.2), (-19, -4.6), (-10, -2.9), (0, -3.2), (7, -2.4), (7, 2.6), (-8, 3), (-20, 2.4), (-23, 0.6)]
	if gunparts.DETAIL > 250:
		plate(shape, 1.6, "bare", 0.2)
	plate([(x * 0.98, z * 0.88) for x, z in shape], 4.8, "dark", 0.8)
	for x in pick((-15, -7, 1), (-15, -7, 1), ()):
		rod((x, -2.6, -0.4), (x, 2.6, -0.4), 1, "brass", 10, 0)
	plate([(6, -3.2), (10, -2.4), (10, 2.8), (6, 3.2)], 4.8, "bare", 0.6)


def bend(ob):
	"""A fork's curve: down past the handle, then up to the tips."""
	for v in ob.data.vertices:
		if v.co.x > 10:
			v.co.y += 4.5 * math.sin((v.co.x - 10) / 46 * math.pi)


def fork():
	start("Fork", chunk=REAL)
	cutlery_handle()
	line = [(9, 2.1), (14, 1.7), (19, 1.7), (24, 2), (28, 3.2), (31, 5.4), (34, 7), (38, 7.6), (43, 7.6)]
	line = thin(line, pick(1, 1, 2))
	bend(strip([(x, z) for x, z in line], [(x, -z) for x, z in line], 2.2, "bare", 0.3))
	for i in range(4):
		z = -6.45 + 4.3 * i
		line = [(39, 1.15), (47, 1.15), (52, 1.1), (57, 1.05), (62, 0.95), (66, 0.75), (69, 0.25)]
		line = thin(line, pick(1, 1, 2))
		bend(strip([(x, z + w) for x, w in line], [(x, z - w) for x, w in line], 2, "bare", 0.25))


def knife():
	detail = gunparts.DETAIL
	gunparts.DETAIL = 250 if detail == 250 else 1000  # (the full one has under 500)
	start("Knife", chunk=REAL)
	cutlery_handle()
	plate([(10, -8.6), (44, -8.4), (56, -6.6), (65, -3.4), (71, 0.4), (60, 2.6), (46, 3.2), (10, 3.2)], 1, "brass", 0.3)  # its edge
	plate([(9.4, -6.6), (43, -6.4), (54, -4.8), (63, -1.9), (69, 0.9), (60, 2.9), (46, 3.5), (9.4, 3.5)], 2.4, "bare", 0.5)
	gunparts.DETAIL = detail


def square(x0, x1, half, color, bevel=0.3, tip=None):
	"""A square rod with its flats up, down and to the sides, `half` from its middle to a flat."""
	ob = rod((x0, 0, 0), (x1, 0, 0), half * math.sqrt(2), color, 4, bevel, tip=None if tip is None else tip * math.sqrt(2))
	ob.rotation_euler.rotate_axis("Z", math.pi / 4)
	return ob


def jishin_kanabo():
	start("Jishin Kanabo", chunk=REAL)
	rod((-28, 0, 0), (18, 0, 0), 2.8, "dark", 8, 0)  # long enough for two hands
	thread(-27, 17, 0, 2.7, 3.5, pick(8, 4, 0), "red")
	square(-31, -27, 3.8, "bare", 0)
	if gunparts.DETAIL > 250:
		bar([(-30, 0), (-34, -1), (-36, -5), (-36, -10)], 1, 1, "red", 0)  # its tassel, on a cord
		rod((-36, 0, -9), (-36, 0, -11.6), 1.8, "bare", 8, 0)
		rod((-36, 0, -11.4), (-36, 0, -22), 1.5, "red", 8, 0, tip=2.8)
	else:
		rod((-30, 0, 0), (-36, 0, -22), 0.6, "red", 8, 0, tip=2.8)
	square(16, 19, 4.4, "bare", 0)
	square(18.6, 27, 3.8, "steel", 0, tip=6.4)
	square(26, 29.4, 7.6, "red", 0)

	def half(x):
		return 6.4 + 5.8 * (x - 28) / 84

	square(28, 112, half(28), "steel", 0.6, tip=half(112))
	for x in (54.5, 82.5, 109.5):
		square(x, x + 3.4, half(x) + 1.3, "red", 0)
	spots = []
	for tier in range(3):  # spikes, nine to a tier on each of the four flats
		for row in pick((6.4, 13.8, 21.2), (8, 20), (14,)):
			x = 28 + 28 * tier + row
			for side in range(4):
				a = math.radians(90 * side)
				c, k = math.cos(a), math.sin(a)
				for across in pick((-0.62, 0, 0.62), (-0.5, 0.5), (-0.5, 0.5)):
					h = half(x)
					spots.append(((x, h * c - across * h * k, h * k + across * h * c), (0, c, k)))
	studs(spots, [(-0.5, 2.1), (4.6, 0)], 4, "brass")
	square(112, 115.4, 9.4, "bare", 0.6)
	square(115, 122, 5, "brass", 0, tip=0.2)


def block(x, profile, sides, color, bevel):
	"""A masher's head, standing on the handle's end at x: profile is [(z, half its width there)]. Four sides, or round."""
	grow = 1 / math.cos(math.pi / sides)  # from a flat out to a corner
	verts = [(x + r * grow * math.cos(a), r * grow * math.sin(a), z) for z, r in profile for a in (math.tau * (i + 0.5) / sides for i in range(sides))]
	n, last = sides, sides * (len(profile) - 1)
	faces = [tuple(range(n))[::-1], tuple(range(last, last + n))]
	faces += [(k + i, k + (i + 1) % n, k + n + (i + 1) % n, k + n + i) for k in range(0, last, n) for i in range(n)]
	me = bpy.data.meshes.new("block")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("block", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, color, bevel)


def teeth(x, z, spots, half, tall):
	"""Pyramids on both ends of a head that reaches z up and down, one at each (ahead, across) of spots."""
	verts, faces = [], []
	for up in (1, -1):
		for u, w in spots:
			j = len(verts)
			verts += [(x + u + half * a, w + half * b, up * (z - 0.1)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] + [(x + u, w, up * (z + tall))]
			faces += [(j + i, j + (i + 1) % 4, j + 4)[::up] for i in range(4)]
	me = bpy.data.meshes.new("teeth")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("teeth", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, "brass", 0)


def masher():
	start("Masher", chunk=REAL)
	square(-27, 11, 3.3, "bare", 0.9)
	square(10.4, 16, 2.9, "bare", 0.2, tip=1.9)
	rod((15, 0, 0), (45, 0, 0), 2.2, "bare", 12)
	rod((40, 0, 0), (46, 0, 0), 2.3, "bare", 12, 0, tip=4)
	side = [(15, 8), (11.4, 8), (7.4, 6.5), (3, 5.7)]
	block(50, [(-z, r) for z, r in side] + side[::-1], 4, "steel", 0.5)
	n = pick(2, 2, 1)
	teeth(50, 15, [(5.6 / n * i, 5.6 / n * j) for i in range(-n, n + 1) for j in range(-n, n + 1)], pick(1.35, 1.35, 2.3), 2.4)


def super_masher():
	start("Super Masher", chunk=REAL)
	rod((-36, 0, 0), (18, 0, 0), 3.8, "bare", 12, 0.6)  # long enough for two hands
	rod((17.6, 0, 0), (23, 0, 0), 3.7, "bare", 12, 0, tip=2.8)
	rod((22.6, 0, 0), (62, 0, 0), 2.8, "bare", 12)
	rod((57, 0, 0), (61, 0, 0), 4, "steel", 12, 0.3)
	block(74, [(-21, 15), (21, 15)], pick(16, 16, 10), "steel", 0.7)
	step = pick(4, 4, 7)
	teeth(74, 21, [(step * i, step * j) for i in range(-3, 4) for j in range(-3, 4) if i * i + j * j <= pick(9, 9, 2)], step / 2 - 0.05, 3.6)


def claw(outer, inner, split):
	"""A hammer's claw between two lines in the side view: whole up to point `split`, then two prongs."""
	strip(outer[:split + 1], inner[:split + 1], 7, "steel", 0.4)
	for y in (-2.15, 2.15):
		strip(outer[split - 1:], inner[split - 1:], 2.6, "steel", 0.35, y)


def claw_hammer():
	start("Miter", chunk=REAL)
	plate([(-30, -3.6), (-28, -4.4), (-14, -4), (4, -3.2), (24, -2.9), (46, -3.8), (46, 3.8), (24, 3), (4, 3.4), (-14, 3.6), (-28, 4), (-30, 3.2)], 5.4, "oak", 0.9)
	for i in range(pick(6, 6, 0)):  # the grooves of its grip
		x = -22 + 4 * i
		bar([(x + 1.6, -2), (x, 0), (x + 1.6, 2)], 0.7, 5.5, "dark", 0)
	plate([(43, -4.6), (46, -6), (56, -6), (58, -3), (58, 4), (56, 7), (46, 7), (43, 4.6)], 7.4, "steel", 0.8)
	box(57.6, 58.5, -2.6, 3, 4, "oak", 0)  # the handle's end, showing through, and its ring
	if gunparts.DETAIL > 250:
		rod((58.3, 0, 0.2), (58.8, 0, 0.2), 1.2, "bare", 10, 0)
	rod((51, 0, -5), (51, 0, -12), 4.5, "steel", 8, 0.2, tip=3.6)
	rod((51, 0, -11.4), (51, 0, -18), 5.4, "bare", 12, 0.6)
	claw([(57.6, 4), (57.2, 11), (54.8, 17), (50, 22.5), (43, 27), (35, 29.6)], [(46.4, 4), (47.6, 9), (47.2, 13.4), (44.8, 18.4), (40.4, 23.6), (34.4, 28.4)], 2)


def straight_hammer():
	start("Straight Hammer", chunk=REAL)
	plate([(12, -2.9), (50, -2.7), (50, 2.9), (16, 3)], 4.2, "steel", 0.6)
	if gunparts.DETAIL > 250:
		plate([(26, -1.2), (46, -1.2), (46, 1.3), (28, 1.3)], 4.4, "dark", 0)
		plate([(54, -5.6), (60, -5.6), (60.4, 5.6), (54, 5.6), (51.4, 2.4), (51.4, -2)], 7.2, "dark", 0)
	plate([(-28, 3.4), (-10, 3.8), (8, 3.7), (19, 3.4), (12, -3.5), (2, -3.8), (-13, -3.2), (-21, -4.4), (-27, -7), (-30, -5)], 5.4, "yellow", 0.8)
	plate([(9, -3.9), (15, -3.7), (22.6, 3.5), (17, 3.9)], 5.8, "dark", 0.5)
	plate([(-26.6, 3.9), (-30, 3.1), (-33, -2.4), (-31.6, -7), (-26.6, -7.7), (-29.4, -2.4)], 5.8, "dark", 0.5)
	plate([(47, -3.2), (53, -9), (62, -9), (63.4, -4), (63.4, 7), (61, 11), (54, 11), (47, 3.4)], 7, "steel", 0.8)
	for z in pick((-2.4, 1, 4.4), (-2.4, 1, 4.4), (1,)):  # its ribs
		box(62.6, 64.6, z - 0.9, z + 0.9, 5, "bare", 0.2)
	rod((57.6, 0, -8), (57.6, 0, -12), 4.2, "steel", 12)
	rod((57.6, 0, -11.4), (57.6, 0, -18), 5.4, "bare", 12, 0.6)
	claw([(63.2, 8), (62.8, 15), (61.4, 22), (59.6, 29), (57.4, 35)], [(54.2, 8), (55.8, 14), (56.8, 21), (57, 28), (56.6, 35)], 2)


def sledge_hammer():
	start("Sledge Hammer", chunk=REAL)
	rod((-46, 0, 0), (84, 0, 0), 2.9, "yellow", 8, 0)
	rod((-44, 0, 0), (6, 0, 0), 3.4, "dark", 8, 0)  # its grip
	n = pick(12, 8, 3)
	for i in range(n):
		x = -41 + 45.6 / n * i
		rod((x, 0, 0), (x + 1.6, 0, 0), 3.8, "steel", 8, 0)
	rod((-44, 0, 0), (-50, 0, 0), 3.7, "yellow", 8, 0.5, tip=4.6)
	rod((56, 0, 0), (84, 0, 0), 3.6, "dark", 8, 0, tip=4.6)  # its collar
	if gunparts.DETAIL > 250:
		box(68, 77, -1.3, 1.3, 9, "yellow", 0.2)
	block(88, [(-15, 7.4), (15, 7.4)], pick(8, 8, 6), "steel", 0.7)
	for up in (1, -1):
		for z in pick((9.5, 12.5), (9.5, 12.5), (11.5,)):
			rod((88, 0, up * (z - 0.8)), (88, 0, up * (z + 0.8)), 8.7, "steel", 8, 0)
		rod((88, 0, up * 14.6), (88, 0, up * 20), 7.8, "bare", 8, 0.8, tip=7)


def storm_axe():
	"""Our own axe and hammer in one: a crescent blade, roots round the haft, lightning let into it."""
	start("Storm Axe", chunk=REAL)
	rod((-38, 0, 0), (58, 0, 0), 2.9, "dark", 8, 0)
	thread(-37, 55, 0, 2.8, 3.9, pick(7, 3, 0), "oak")
	rod((-37, 0, 0), (-43, 0, 0), 4.4, "bare", 8, 0, tip=2.6)
	edge = [(83, -22), (79.4, -28.4), (72, -33), (62, -35), (52, -33), (44.6, -28.4), (41, -22)]
	edge = thin(edge, pick(1, 1, 2))
	if gunparts.DETAIL > 250:
		plate([(56, -3), (55, -9), (50, -15), *[(x, z) for x, z in edge[::-1]], (74, -15), (69, -9), (68, -3)], 1.4, "brass", 0.4)
	inner = [(62 + (x - 62) * 0.9, z + 2.8) for x, z in edge]
	plate([(56, -3), (55.4, -8), (51, -13.6), *inner[::-1], (73, -13.6), (68.6, -8), (68, -3)], 4.4, "steel", 0.8)
	bar([(62 + (x - 62) * 0.76, z + 5.6) for x, z in edge[1:-1]], 0.9, 4.8, "storm", 0)
	bar([(63, -8), (59.6, -14), (64.4, -17.4), (61.4, -24)][::pick(1, 1, 3)], 1.3, 4.8, "storm", 0)
	rod((62, 0, 4), (62, 0, 23), 6, "steel", 8, 0, tip=9.4)
	rod((62, 0, 22.8), (62, 0, 24.2), 9.9, "storm", 8, 0)
	rod((62, 0, 24), (62, 0, 28), 9.8, "bare", 8, 0.7, tip=8.2)
	rod((53, 0, 0), (71, 0, 0), 6.6, "dark", 10, 0)  # the roots knotted round its head
	for way in pick((1, -1), (1,), (1,)):
		thread(53, 71, 0, 6.2, 8.2, 3, "oak", way)
	rod((70.6, 0, 0), (80, 0, 0), 5, "bare", 6, 0, tip=0.4)


def razor():
	start("Razor", chunk=REAL)
	rod((-34, 0, 0), (41, 0, 0), 2.6, "oak", 8, 0)
	n = pick(5, 2, 1)
	for i in range(n):  # cord, round the grip and through the blade
		x = -12 + 22 / n * i
		rod((x, 0, 0), (x + 22 / n - 1.4, 0, 0), 3.1, "dark", 8, 0)
	for x in pick((28, 32.4, 36.8), (29, 36), (29, 36)):
		rod((x - 1.6, 0, 0), (x + 1.6, 0, 0), 3.5, "dark", 8, 0)

	def on(u, w):  # from the picture's pixels, out from the blade's middle
		return 56 + u / 7, w / 7

	slot = [(0, 27), (13, 23), (21, 11), (73, 11), (75, 29), (79, 32), (87, 32), (91, 29), (93, 11), (104, 11), (122, 31), (134, 31), (150, 11), (153, 29), (157, 32), (167, 32), (171, 29)]
	slot = [(-u, w) for u, w in slot[:0:-1]] + slot
	slot = thin(slot, pick(1, 2, 8))
	end = [(170, -100), (180, -100), (180, -84), (173, -80), (173, -68), (180, -62), (210, -62), (210, 62), (180, 62), (173, 68), (173, 80), (180, 84), (180, 100), (170, 100)]
	if gunparts.DETAIL == 250:
		end = [(170, -90), (180, -62), (210, -62), (210, 62), (180, 62), (170, 90)]
	for s in (1, -1):
		strip([on(u, s * 100) for u, _ in slot], [on(u, s * w) for u, w in slot], 2, "bare", 0)
		_plate([on(s * u, w) for u, w in end], 2, "bare", 0)
		_plate([on(-179, s * 96), on(179, s * 96), on(179, s * 114), on(-179, s * 114)], 1, "brass", 0.25)  # its edges


def razor_sword():
	"""Rafa's spider's: broad in the middle, swept over to a long point, sharp down the outside of the curve."""
	start("Razor Sword", chunk=REAL)
	handle(-16, 7, 2.3)
	rod((-19, 0, 0), (-15.6, 0, 0), 3.4, "bare", 8, 0)
	plate([(6, -7.6), (9.6, -8.2), (10, 7), (6, 6.6)], 5, "bare", 0.6)

	def on(s, w):  # s along the blade's middle, w across it to the outside: straight, then round a curve
		turn = max(s - 22, 0) / 68
		x, z = (9 + s, 0) if s < 22 else (31 + 68 * math.sin(turn), 68 * (1 - math.cos(turn)))
		return x + w * math.sin(turn), z - w * math.cos(turn)

	line = [(0, 4.6), (12, 5), (24, 5.9), (36, 7.2), (48, 8.4), (58, 8.9), (68, 8.6), (78, 7.4), (88, 5.4), (97, 3), (104, 0.4)]
	line = thin(line, pick(1, 1, 2))
	strip([on(s, w * 0.68) for s, w in line], [on(s, -w) for s, w in line], 2.6, "bare", 0.5)
	strip([on(s, w + 0.6) for s, w in line], [on(s, w * 0.4) for s, w in line], 1, "brass", 0.25)  # its edge
	slot = [(8, 1), (10, 2), (12, 1), (18, 1), (22, 3), (26, 1), (33, 1), (35, 2), (37, 1), (43, 1), (47, 3), (51, 1), (57, 1), (59, 2), (61, 1), (66, 0.8)][::pick(1, 1, 3)]  # a razor's slot down its middle
	strip([on(s, w - 1) for s, w in slot], [on(s, -w - 1) for s, w in slot], 2.8, "dark", 0)


def scythe():
	"""The Spider Lord's: a long haft, held below its middle, and a blade swept out and back like a mandible."""
	start("Scythe", chunk=REAL)
	rod((-52, 0, 0), (64, 0, 0), 2.5, "dark", 8, 0)
	rod((-60, 0, 0), (-51, 0, 0), 0.5, "bare", 8, 0, tip=3.8)  # its spiked foot
	for i in range(n := pick(5, 3, 1)):  # the wraps his fist goes on
		x = -11 + 22 / n * i
		rod((x, 0, 0), (x + 22 / n - 1.4, 0, 0), 3.1, "steel", 8, 0)
	for x in (22, 48):
		rod((x, 0, 0), (x + 3, 0, 0), 3.4, "bare", 8, 0)
	plate([(55, -5), (70, -5), (74, 0), (71, 6), (64, 12), (60, 5), (55, 4)], 7, "steel", 0.9)  # the head, a short spur behind

	def on(t, w):  # t: 0 at the haft to 1 at the point; w: how far out from the blade's back
		a = -0.03 + 1.43 * t
		return 20 + (47 - w) * math.cos(a), -(4 + (72 - w) * math.sin(a))

	line = thin([(i / 10, 15.5 * (1 - (i / 10) ** 2.2) + 0.3) for i in range(11)], pick(1, 2, 3))
	strip([on(t, -0.6) for t, _ in line], [on(t, w * 0.62) for t, w in line], 3.6, "steel", 0.6)
	strip([on(t, w * 0.5) for t, w in line], [on(t, w) for t, w in line], 1.2, "brass", 0.25)  # its edge, inside the curve
	bar([on(t, 3.4 - 2.4 * t) for t in (0.12, 0.3, 0.48, 0.66)], 1.5, 3.9, "dark", 0)  # a groove along its back


def belly_at(line, x):  # how high a line of points, right to left, is there
	return next(a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]) for a, b in zip(line, line[1:]) if b[0] <= x <= a[0])


def butcher_knife():
	"""The Super Major's: a butcher's knife as long as he is tall, after Zaraki's Nozarashi (Bleach): a wrapped haft and one great slab of a blade."""
	start("Butcher Knife", chunk=REAL)
	rod((-36, 0, 0), (24, 0, 0), 2.7, "dark", 8, 0)
	for i in range(n := pick(9, 5, 2)):  # rags wound round it, loose toward the end
		x = -33 + 50 / n * i
		rod((x, 0, 0), (x + 50 / n - 1.2, 0, 0), 3.5 - 0.25 * (i % 2), "steel", 8, 0)
	rod((-42, 0, 0), (-35.4, 0, 0), 4.6, "bare", 8, 0.6, tip=3.6)
	plate([(17, -5), (28, -7.4), (28, 6.6), (17, 4.6)], 7.4, "steel", 0.8)  # the bolster
	back = [(26, 6), (60, 8.4), (94, 9.4), (113, 8.4), (121, 3.6)]
	belly = [(122, -7), (118, -18), (106, -26.4), (88, -30), (66, -30), (46, -28), (31, -25)]
	plate([*back, *belly, (28.6, -20), (26.6, -9)], 4.2, "bare", 0.9)
	nicks = ((57, 1.8), (79, 3.2), (99, 2.2))  # hacked out of its edge: he never sharpens it
	line = sorted([(x, z, 0) for x, z in belly] + [(x + d, belly_at(belly, x + d), n if d == 0 else 0) for x, n in nicks for d in (-1.6, 0, 1.6)])
	strip([(x + (72 - x) * 0.03, z + 5) for x, z, _ in line], [(x + (x - 72) * 0.03, z - 2.4 + n) for x, z, n in line], 1.5, "brass", 0)  # ground along the belly
	rod((110, -2.3, -1.4), (110, 2.3, -1.4), 3.4, "dark", 10, 0)  # the hole it hangs by
	bar([(34, 2), (64, 4.2), (94, 5)], 1.1, 4.4, "dark", 0)


def long_sword():
	"""The old flea's: a slender blade twice his height, after the Hand of Malenia (Elden Ring)."""
	start("Long Sword", chunk=REAL)
	rod((-26, 0, 0), (8, 0, 0), 1.7, "dark", 8, 0)
	for i in range(n := pick(10, 6, 3)):
		x = -25 + 32 / n * i
		rod((x, 0, 0), (x + 32 / n - 1, 0, 0), 2, "steel", 8, 0)
	rod((-31, 0, 0), (-25.6, 0, 0), 1, "bare", 8, 0, tip=2.7)
	for s in (1, -1):  # the guard: two wings swept forward, one longer
		plate([(6, 0), (7.6, s * 4), (13, s * 7.6), (21, s * (9.4 if s < 0 else 7.6)), (14, s * 4.4), (11, 0)], 3, "bare", 0.4)

	def on(t, w):  # t: 0 at the guard to 1 at the point; w: across, + to the back. It sweeps up a little, as a katana does
		return 9 + 156 * t, 9 * t * t + w

	line = [0, 0.1, 0.22, 0.34, 0.46, 0.58, 0.7, 0.82, 0.91, 0.96, 1]
	wide = lambda t: 3.3 * (1 - 0.35 * t) * min(1, ((1 - t) / 0.09) ** 0.6) + 0.12
	strip([on(t, wide(t)) for t in line], [on(t, -wide(t) * 0.45) for t in line], 1.9, "bare", 0.35)
	strip([on(t, -wide(t) * 0.3) for t in line], [on(t, -wide(t)) for t in line], 0.8, "brass", 0.15)
	bar([on(t, 1.1) for t in (0.02, 0.25, 0.5, 0.72)], 0.6, 2.1, "dark", 0)


def elephant_gun():
	"""The Super Major's other: two barrels side by side, thick as drainpipes, to go through a War Turtle."""
	start("Elephant Gun", chunk=REAL)
	plate([(-13, 0), (-9, -2.4), (17, -2.4), (22, 0.4), (22, 10.6), (-6, 10.6), (-13, 7)], 11.6, "steel", 1)
	_plate([(-7, 1), (0, 1), (-1, -4), (-3.6, -12), (-10.6, -11), (-7.8, -3.5)], 5.6, "dark", 0.9)
	bar([(-1, -2), (0, -6), (7, -6), (8, -2)], 1.2, 1.9, "steel", 0)
	plate([(-11.6, 6.6), (-19, 4.4), (-46, 4.6), (-47, 3.6), (-47, -13), (-43, -13.6), (-30, -5.6), (-17, -2.6), (-11.6, 0.4)], 6.6, "slate", 1.2)  # stock
	box(-51, -46.4, -13.8, 5.2, 7.6, "dark", 0.8)
	for s in (1, -1):
		rod((20, s * 4.1, 6), (92, s * 4.1, 6), 4, "bare", 10, 0)
		rod((88, s * 4.1, 6), (96, s * 4.1, 6), 5, "steel", 10, 0)
		rod((95.6, s * 4.1, 6), (96.15, s * 4.1, 6), 3.4, "dark", 10, 0)
		rod((-13, s * 4.4, 11), (-7.6, s * 3.6, 9), 1.4, "bare", 6, 0)  # hammers
	box(22, 92, 9.2, 11, 2.6, "steel", 0)
	plate([(22, 2.6), (54, 2.6), (57, 1), (52, -3), (24, -4), (22, -2)], 13, "slate", 0)  # fore-end
	for x in (62, 78):
		plate([(x - 1.6, 0.8), (x + 1.6, 0.8), (x + 1.6, 11.2), (x - 1.6, 11.2)], 18.4, "steel", 0)
	plate([(-3, 10), (3, 10), (2, 15.6), (-1, 15.6)], 6, "dark", 0)  # sights
	plate([(84, 10.6), (89, 10.6), (88, 15)], 1.8, "dark", 0)
	for i, x in enumerate((-41, -36, -31)):  # spare rounds in the stock's cuff
		rod((x, 4.2, -5 + i), (x, 4.2, 2.4 + i / 2), 1.7, "brass", 8, 0)


def razor_dagger():
	gunparts.BEVELLED = gunparts.DETAIL == 500
	start("Razor Dagger", chunk=REAL)  # goes with the Razor Sword, in the spider's other hand
	handle(-11, 6, 2.1)
	rod((-13.6, 0, 0), (-10.6, 0, 0), 3.1, "bare", 8, 0.4)
	plate([(5, -5.6), (3.6, -7.4), (7, -7.8), (8.6, -4), (8.6, 4), (7, 7.8), (3.6, 7.4), (5, 5.6)], 4.4, "bare", 0.5)
	plate([(8, -4.2), (30, -5.6), (42, -5), (54, -2.4), (65, 1.4), (50, 4.2), (34, 5), (8, 4.2)], 0.9, "brass", 0.2)  # its edges
	plate([(8, -3), (30, -4), (41, -3.5), (52, -1.4), (61, 1.1), (49, 3), (34, 3.6), (8, 3)], 2.6, "bare", 0.6)
	plate([(11, -0.8), (38, -0.7), (50, 0.5), (38, 0.8), (11, 0.8)], 2.8, "dark", 0)
	gunparts.BEVELLED = False


def spear():
	start("Spear", chunk=REAL)
	rod((-52, 0, 0), (74, 0, 0), 1.7, "wood", 10)
	handle(-8, 9, 2)
	for x in (-46, 40, 66):
		rod((x - 1.6, 0, 0), (x + 1.6, 0, 0), 2.4, "steel", 8, 0.3)
	rod((-51, 0, 0), (-61, 0, 0), 2.4, "brass", 6, 0, tip=0.3)  # butt spike
	rod((69, 0, 0), (82, 0, 0), 3, "steel", 8, 0.3, tip=2.2)  # socket
	plate([(74, -2), (71, -8.6), (77.4, -5), (79.4, 0), (77.4, 5), (71, 8.6), (74, 2)], 2.6, "bare", 0.4)  # lugs, so it doesn't go in too deep
	plate([(79, -2.4), (86, -7), (92, -6.2), (112, 0), (92, 6.2), (86, 7), (79, 2.4)], 3, "brass", 0.9)
	plate([(82, -0.9), (102, -0.4), (102, 0.4), (82, 0.9)], 3.3, "dark", 0)


def shield():
	start("Shield", chunk=REAL)
	rod((0, 0, -6), (0, 0, 6), 1.9, "dark", 12)  # its handle, in the fist
	for z in (-7, 7):
		box(-2, 8, z - 1.6, z + 1.6, 3.4, "steel", 0.3)
	shape = [(-20, -20), (-9, -35), (9, -35), (20, -20), (20, 25), (13, 33), (-13, 33), (-20, 25)]
	slab(shape, 7, 10, "bare", 0.7)
	slab([(y * 0.82, z * 0.86) for y, z in shape], 9, 12, "steel", 0.7)
	slab([(-11, 15), (11, 15), (12.4, 17.5), (11, 20), (-11, 20), (-12.4, 17.5)], 11, 12.2, "dark", 0)  # view slit
	slab([(-13, 21), (13, 21), (13, 23.4), (-13, 23.4)], 11, 14, "bare", 0.4)  # its brow
	for y in (-9.6, 9.6):
		slab([(y - 1.4, -20), (y + 1.4, -20), (y + 1.4, 11), (y - 1.4, 11)], 11, 13.2, "bare", 0.4)
	rod((11, 0, -4), (14.6, 0, -4), 7.4, "brass", 8, 0.5, tip=5.4)  # boss
	rod((14, 0, -4), (20, 0, -4), 3, "brass", 8, 0, tip=0.4)
	for y, z in ((-17.6, 22), (17.6, 22), (-17.6, 0), (17.6, 0), (-17.6, -17), (17.6, -17), (0, -32), (0, 30.4)):
		rod((9.6, y, z), (11.2, y, z), 1.2, "brass", 6, 0)


def bomb():
	start("Bomb", chunk=REAL)
	bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=13.5, location=(0, 0, -19))
	finish(bpy.context.object, "steel", 0)
	rod((0, 0, -20.8), (0, 0, -17.2), 14, "bare", 12, 0.4)
	for i in range(6):
		a = math.radians(60 * i + 15)
		c, k = math.cos(a), math.sin(a)
		rod((13 * c, 13 * k, -19), (14.6 * c, 14.6 * k, -19), 1.5, "brass", 6, 0)
	rod((0, 0, -7.4), (0, 0, -3.4), 5, "bare", 8, 0.5)
	bar([(-4, -4.4), (-5.4, 0), (-3.4, 3), (3.4, 3), (5.4, 0), (4, -4.4)], 1.9, 3, "dark", 0.3)  # carried by this
	rod((9, 0, -9.4), (12.6, 0, -5.4), 1.9, "bare", 8, 0.2)
	bar([(11.8, -6.4), (14.4, -2.4), (14.6, 1), (17.2, 4)], 1.1, 1.1, "tape", 0)  # fuse


def hammer():
	start("Hammer", chunk=REAL)
	handle(-14, 10, 2.3)
	rod((-17.6, 0, 0), (-13.6, 0, 0), 3.6, "bare", 8, 0.5)
	rod((9.5, 0, 0), (46, 0, 0), 2.4, "wood", 10)
	for x in (13, 34):
		rod((x - 1.6, 0, 0), (x + 1.6, 0, 0), 3.2, "steel", 8, 0.3)
	plate([(37, -3), (40, -7), (58, -7), (60, -4), (60, 4), (58, 7), (40, 7), (37, 3)], 11, "steel", 0.8)
	plate([(39, -6), (59, -6), (62, -11), (62, -19), (36, -19), (36, -11)], 16, "steel", 1.2)  # the face it strikes with, down its -z
	box(35, 63, -22.6, -19.6, 18, "brass", 0.8)
	box(35.4, 62.6, -14, -12, 16.6, "dark", 0.2)
	plate([(41, 6), (57, 6), (52, 14), (46, 25), (43, 13)], 6, "brass", 1)  # and the spike behind it
	rod((59, 0, 0), (70, 0, 0), 3, "brass", 6, 0, tip=0.3)
	for x in (44, 54):
		rod((x, -6.4, 0), (x, 6.4, 0), 1.6, "brass", 6, 0)


def heavy_mg():
	"""A minigun carried by the bow behind it, from Rafa's picture: its trigger at the top of the grip, its drum lying under it, a belt between."""
	start("Heavy MG", chunk=REAL)
	mid = -13  # how high its barrels turn
	rod((0, 0, 1), (0, 0, -15), 2.2, "dark", 6, 0)
	for i in range(pick(3, 0, 0)):
		rod((0, 0, -4 - 4 * i), (0, 0, -6.4 - 4 * i), 2.7, "steel", 6, 0)
	if gunparts.DETAIL == 1000:
		bar([(3.4, 0), (4.4, -4.8)], 1.4, 1.6, "brass", 0)  # trigger
	bar(pick([(-2, 1), (7, 1), (18, -4.4), (36, -5)], [(-2, 1), (7, 1), (25, -7)], [(-2, 1), (7, 1), (25, -7)]), 2.2, 3, "steel", 0)  # the bow
	bar([(0, -14), (1, -19), (6, -23), (14, -23.4), (26, -20)][::pick(1, 2, 4)], 2.2, 3, "steel", 0)
	for x0, x1, r, tip, color, bevel in pick(((9, 14, 4.6, 6.8, "dark", 0), (13.6, 32, 7, 8.4, "steel", 0), (31.6, 38, 8, 7, "steel", 0), (37.6, 57, 8.2, 8.2, "steel", 0), (56, 67, 8.8, 8.8, "steel", 0)), ((9, 32, 5, 8.4, "steel", 0), (31.6, 67, 8.4, 8.8, "steel", 0)), ((9, 32, 5, 8.4, "steel", 0), (31.6, 67, 8.4, 8.8, "steel", 0))):
		rod((x0, 0, mid), (x1, 0, mid), r, color, 8, bevel, tip=tip)
	box(39, 52, mid + 6, mid + 11, 9, "steel", 0)  # where the belt goes in
	if gunparts.DETAIL == 1000:
		plate([(57.6, mid + 13), (60.6, mid + 13), (60.6, mid - 14), (57.6, mid - 14)], 7, "bare", 0)
	if gunparts.DETAIL == 1000:
		rod((66, 0, mid), (145.3, 0, mid), 1.6, "dark", 6, 0)
	if gunparts.DETAIL == 250:
		rod((66, 0, mid), (155.3, 0, mid), 5.6, "bare", 6, 0)
	for i in range(pick(6, 6, 0)):  # six barrels
		a = math.radians(60 * i + 30)
		y, z = 4.6 * math.cos(a), mid + 4.6 * math.sin(a)
		rod((66, y, z), (155.3, y, z), 1.7, "bare", pick(5, 4, 4), 0)
		if gunparts.DETAIL == 1000:
			rod((154.7, y, z), (155.38, y, z), 1, "dark", 3, 0)
	for x, r in pick(((104.9, 6.8), (139.8, 6.8), (151.4, 7.4)), ((104.9, 6.8), (148, 7.4)), ((104.9, 6.8), (148, 7.4))):  # its rings, each back from here
		rod((x - 9, 0, mid), (x, 0, mid), r, "steel", 8, 0)
	if gunparts.DETAIL == 1000:
		box(40, 51, mid + 5.6, mid + 11.4, 3, "bare", 0, y=-4.8)  # its mouth
	low = -38  # the drum
	rod((20, 0, low), (62, 0, low), 14, "slate", 10, 0)
	for x in pick((22.6, 59.4), (22.6, 59.4), (59.4,)):
		rod((x - 1.4, 0, low), (x + 1.4, 0, low), 14.8, "steel", 10, 0)
	if gunparts.DETAIL > 250:
		rod((61.6, 0, low), (63, 0, low), 9, "dark", 10, 0)
	if gunparts.DETAIL == 1000:
		rod((62.6, 0, low), (64.4, 0, low), 3, "brass", 6, 0)
		bar([(22, low + 10), (14, low + 9), (14, low - 9), (22, low - 10)], 2, 3, "dark", 0)
	for x in pick((28, 52), (40,), (40,)):
		box(x - 3, x + 3, low + 12, mid - 6, 7, "steel", 0)
	belt = [Vector(p) for p in ((45.5, -3.6, -4.3), (45.5, -6.8, -4.9), (45.1, -9.4, -8.2), (44, -10.6, -14), (42, -12.4, -20.6), (40.2, -14.4, -27), (39.4, -15.6, -33.6), (41, -15.6, -40), (45.6, -15.2, -46), (52, -14.6, -49), (60, -14.6, -50))]
	belt = thin(belt, pick(1, 2, 5))
	for a, b in zip(belt, belt[1:]):
		n = round((b - a).length / pick(4.8, 9, 1000))
		out = Vector((a.z - b.z, 0, b.x - a.x)).normalized() * 4.2  # across the belt
		for i in range(n):
			p = a.lerp(b, i / n)
			rod(p - out, p + out, 1.6, "brass", 3, 0, tip=0.25)
	left, right, sides = [], [], []
	for i, p in enumerate(belt):  # the strap that holds the bullets together, over the outside of them
		a, b = belt[max(i - 1, 0)], belt[min(i + 1, len(belt) - 1)]
		out = Vector((a.z - b.z, 0, b.x - a.x)).normalized()
		off = (b - a).normalized().cross(out)  # away from the gun
		left.append(p - out * 2.9)
		right.append(p + out * 0.9)
		sides.append(off)
	strap = strip([(p.x, p.z) for p in left], [(p.x, p.z) for p in right], 1.5, "yellow", 0)
	bm = bmesh.new()
	bm.from_mesh(strap.data)
	n = len(belt)
	for i, v in enumerate(bm.verts):  # (strip's order: the near side's left and right lines, then the far side's)
		v.co = (left + right)[i % (2 * n)] + sides[i % n] * (1.85 if i < 2 * n else 0.35)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(strap.data)
	bm.free()
	box(58.6, 64, -55, -45, 6, "steel", 0, y=-13.4)  # and where it comes out


def screw_sniper():
	start("Screw Sniper")
	plate([(-16, 0), (-12, -1.4), (22, -1.4), (28, 1), (28, 8), (24, 10), (-10, 10), (-16, 7)], 5.4, "steel", 0.8)
	grip("dark")
	trigger(-0.6, 7.5, -1.2)
	plate([(-15, 7), (-22, 5.4), (-42, 8), (-44, 7), (-44, -7), (-40, -7.6), (-32, -2), (-15, 0.6)], 4.4, "slate", 0.8)
	plate([(-37, 3.4), (-26, 2.6), (-26, 1), (-37, -2.6)], 4.5, "dark", 0)
	box(-46, -43.4, -7, 7.4, 4.8, "dark", 0.5)
	plate([(10, -1), (23, -1), (22, -12), (11, -12)], 5, "slate", 0.7)  # its battery
	for z in (-4.4, -7.2, -10):
		box(11.6, 21.4, z - 0.6, z + 0.6, 5.2, "brass", 0)
	for i in range(4):  # the coils that charge the bolt
		x = 29 + 4.6 * i
		rod((x, 0, 4.6), (x + 2.8, 0, 4.6), 6.6 - 0.5 * i, "brass", 12, 0.4)
	barrel(27, 182, 4.6, 2.4)
	thread(48, 176, 4.6, 2.2, 4.5, 14, "bare")
	for x in (-2, 14):  # scope
		plate([(x - 2, 9.6), (x + 2, 9.6), (x + 2, 14.4), (x - 2, 14.4)], 2.4, "steel", 0.3)
	rod((-12, 0, 15), (24, 0, 15), 2.1, "dark", 12, 0)
	rod((-16, 0, 15), (-7, 0, 15), 3, "dark", 12, 0.4)
	rod((18, 0, 15), (32, 0, 15), 3.8, "dark", 12, 0.5)
	rod((31.8, 0, 15), (32.2, 0, 15), 3, "amber", 12, 0)


os.makedirs(OUT, exist_ok=True)
stage()
for name, c in (("oak", (0.075, 0.024, 0.012)), ("red", (0.10, 0.004, 0.005)), ("yellow", (0.62, 0.30, 0.01)), ("storm", (0.03, 0.30, 0.95))):  # wood, wraps, bands and grips, colored as in Rafa's pictures; all else is black
	m = bpy.data.materials["wood"].copy()
	m.name = name
	m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*c, 1)
glow = bpy.data.materials["storm"].node_tree.nodes["Principled BSDF"].inputs
glow["Emission Color"].default_value, glow["Emission Strength"].default_value = (0.05, 0.35, 1, 1), 1.2
PLACES = {  # where each stands: across, up
	carbine: (0, 52), bullpup: (0, 6), smg: (0, -40), shotgun: (96, 52), lever_gun: (96, 6), hand_cannon: (96, -40),
	long_rifle: (194, 52), lmg: (194, 6), launcher: (194, -40),
} if SET == "guns" else {
	sword: (0, 60), club: (0, 20), hammer: (0, -30), shield: (110, 40), bomb: (110, -20), spear: (220, 60), heavy_mg: (0, -290), screw_sniper: (200, -30), kanabo: (0, -75), great_kanabo: (110, -75), fork: (0, -110), knife: (110, -110), jishin_kanabo: (220, -75), masher: (220, -115), super_masher: (0, -150), claw_hammer: (110, -150), straight_hammer: (220, -160), sledge_hammer: (0, -200), storm_axe: (150, -205), razor: (0, -240), razor_dagger: (240, -205), razor_sword: (130, -250), scythe: (0, -330), butcher_knife: (0, -420), elephant_gun: (200, -420), long_sword: (0, -480),
}
if gunparts.DETAIL < 1000:
	PLACES = {make: at_ for make, at_ in PLACES.items() if make not in (sword, club, hammer, shield, bomb, spear, screw_sniper)}
for make, (x, z) in PLACES.items():
	make()
	gunparts.gun.location = x, 0, z
guns = [o for o in bpy.data.objects if o.type == "EMPTY"]
bpy.context.view_layer.update()

deps = bpy.context.evaluated_depsgraph_get()
for g in guns:
	tris = sum(len(p.vertices) - 2 for o in g.children for p in o.evaluated_get(deps).data.polygons)
	over = " OVER" if SET != "guns" and gunparts.DETAIL < 1000 and tris > gunparts.DETAIL else ""
	print(f"GUN {g.name}:{over} {len(g.children)} pieces, {len({o.data.materials[0].name for o in g.children})} colors, {tris} triangles")

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, SET.capitalize() + ".blend"))
if SET == "guns":
	camera((150, -400, 5), (150, 0, 5), 405, os.path.join(OUT, "side.png"), (2000, 1100))
	camera((290, -400, 175), (150, 0, 5), 390, os.path.join(OUT, "all.png"), (2000, 1250))
shots = []
for g in guns:
	for o in bpy.data.objects:
		if o.type == "MESH":
			o.hide_render = o.parent != g
	at_ = [o.matrix_world @ Vector(c) for o in g.children for c in o.bound_box]
	low, high = (Vector([pick(p[i] for p in at_) for i in range(3)]) for pick in (min, max))
	mid, wide = (low + high) / 2, max(high.x - low.x, 55, (high.z - low.z) * 1.5) * 1.12
	name = g.name.lower().replace(" ", "-") + ".png"
	if not ONLY or g.name in ONLY:
		camera(mid + Vector((260, -300, 130)), mid, wide, os.path.join(OUT, name), (1200, 800))
	shots.append(name)
	if g.name == "Box LMG":  # its belt is on the other side
		camera(mid + Vector((260, 300, 130)), mid, wide, os.path.join(OUT, "box-lmg-belt.png"), (1200, 800))
if SET != "guns":  # the group picture: the close-ups side by side, half size
	import numpy as np
	rows = math.ceil(len(shots) / 4)
	sheet = np.ones((400 * rows, 2400, 4), np.float32)
	for i, name in enumerate(shots):
		px = np.empty(1200 * 800 * 4, np.float32)
		bpy.data.images.load(os.path.join(OUT, name)).pixels.foreach_get(px)
		sheet[:] = px[:4] if i == 0 else sheet  # (any empty places at the end get the background)
		row, col = rows - 1 - i // 4, i % 4  # (a picture's first row is its bottom one)
		sheet[row * 400:row * 400 + 400, col * 600:col * 600 + 600] = px.reshape(400, 2, 600, 2, 4).mean((1, 3))
	im = bpy.data.images.new("all", 2400, 400 * rows)
	im.pixels.foreach_set(sheet.ravel())
	im.filepath_raw, im.file_format = os.path.join(OUT, "all.png"), "PNG"
	im.save()
