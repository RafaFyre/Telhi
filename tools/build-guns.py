# The nine guns, chunky, with double-thick barrels, and the eight other weapons to match. Looks only, not in the game yet.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-guns.py -- guns|weapons
# Writes assets/models/guns/ (or weapons/): a .blend and pictures. Sizes are centimetres of a real gun (x ahead, z up, the top of the
# grip at 0), made chunky as each piece is built (gunparts.py).
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunparts
from gunparts import WIDE, _plate, at, bar, barrel, box, camera, finish, grip, plate, rail, rod, stage, start, top_handle, trigger

SET = sys.argv[-1]
assert SET in ("guns", "weapons"), "end the command with -- guns or -- weapons"
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", SET)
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


def thread(x0, x1, z, r, out, turns, color):
	"""A screw's ridge round a barrel of radius r."""
	verts, faces, n = [], [], turns * 12
	a, b = at(x0), at(x1)
	half = (b - a) / turns * 0.24
	for i in range(n + 1):
		turn = i / 12 * math.tau
		c, k, x = math.cos(turn), math.sin(turn), a + (b - a) * i / n
		verts += [(x - half, r * c, z + r * k), (x, out * c, z + out * k), (x + half, r * c, z + r * k)]
		if i:
			j = 3 * i
			faces += [(j - 3, j, j + 1, j - 2), (j - 2, j + 1, j + 2, j - 1)]
	faces += [(0, 1, 2), (3 * n + 2, 3 * n + 1, 3 * n)]
	me = bpy.data.meshes.new("thread")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("thread", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, color, 0)


REAL = (1, 1)  # these are drawn chunky already


def handle(x0, x1, r=2.1):
	rod((x0, 0, 0), (x1, 0, 0), r, "dark", 12)
	n = round((x1 - x0) / 3.4)
	for i in range(n):  # its wrap
		x = x0 + (x1 - x0) * (i + 0.5) / n
		rod((x - 0.8, 0, 0), (x + 0.8, 0, 0), r * 1.16, "steel", 12, 0.15)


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
	start("Heavy MG")
	plate([(-22, 0), (-18, -1.6), (14, -1.6), (16, 0), (16, 9), (13, 11), (-14, 11), (-22, 8)], 6.4, "steel", 0.8)
	grip("dark")
	trigger(-0.6, 7.5, -1.4)
	rod((14, 0, 4.4), (30, 0, 4.4), 8.4, "steel", 12, 0.7)  # the motor
	for x in (17.5, 26):
		rod((x - 1.4, 0, 4.4), (x + 1.4, 0, 4.4), 8.9, "bare", 12, 0.3)
	rod((29, 0, 4.4), (84, 0, 4.4), 1.7, "dark", 10)
	for i in range(6):  # six barrels
		a = math.radians(60 * i + 30)
		y, z = 4.7 * math.cos(a) / WIDE, 4.4 + 4.7 * math.sin(a)
		rod((29, y, z), (92, y, z), 1.9, "bare", 12)
		rod((91.4, y, z), (92.08, y, z), 1.2, "dark", 10, 0)
	for x in (50, 78):
		rod((x - 2, 0, 4.4), (x + 2, 0, 4.4), 7.3, "steel", 12, 0.4)
	rod((14, -5.6, -10.5), (14, 5.6, -10.5), 10, "slate", 12, 0.8)  # drum
	for y in (-5.8, 5.8):
		rod((14, y - 0.4, -10.5), (14, y + 0.4, -10.5), 5.4, "dark", 12, 0)
		rod((14, y - 0.7, -10.5), (14, y + 0.7, -10.5), 2.2, "brass", 6, 0)
	bar([(-8, 10), (-6, 16.4), (10, 16.4), (13, 10)], 2.4, 2.6, "dark", 0.5)  # carry handle
	for s in (-1, 1):
		box(-10, 8, 3, 6.4, 0.6, "dark", 0, y=3.1 * s)
	box(-25, -21.6, -1, 8.6, 5.4, "dark", 0.6)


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
	rod((-12, 0, 15), (24, 0, 15), 2.1, "dark", 16)
	rod((-16, 0, 15), (-7, 0, 15), 3, "dark", 16, 0.4)
	rod((18, 0, 15), (32, 0, 15), 3.8, "dark", 16, 0.5)
	rod((31.8, 0, 15), (32.2, 0, 15), 3, "amber", 16, 0)


os.makedirs(OUT, exist_ok=True)
stage()
PLACES = {  # where each stands: across, up
	carbine: (0, 52), bullpup: (0, 6), smg: (0, -40), shotgun: (96, 52), lever_gun: (96, 6), hand_cannon: (96, -40),
	long_rifle: (194, 52), lmg: (194, 6), launcher: (194, -40),
} if SET == "guns" else {
	sword: (0, 60), club: (0, 20), hammer: (0, -30), shield: (110, 40), bomb: (110, -20), spear: (220, 60), heavy_mg: (200, 20), screw_sniper: (200, -30),
}
for make, (x, z) in PLACES.items():
	make()
	gunparts.gun.location = x, 0, z
guns = [o for o in bpy.data.objects if o.type == "EMPTY"]
bpy.context.view_layer.update()

deps = bpy.context.evaluated_depsgraph_get()
for g in guns:
	tris = sum(len(p.vertices) - 2 for o in g.children for p in o.evaluated_get(deps).data.polygons)
	print(f"GUN {g.name}: {len(g.children)} pieces, {len({o.data.materials[0].name for o in g.children})} colors, {tris} triangles")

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
	camera(mid + Vector((260, -300, 130)), mid, wide, os.path.join(OUT, name), (1200, 800))
	shots.append(name)
	if g.name == "Box LMG":  # its belt is on the other side
		camera(mid + Vector((260, 300, 130)), mid, wide, os.path.join(OUT, "box-lmg-belt.png"), (1200, 800))
if SET == "weapons":  # the group picture: the close-ups side by side, half size
	import numpy as np
	sheet = np.ones((800, 2400, 4), np.float32)
	for i, name in enumerate(shots):
		px = np.empty(1200 * 800 * 4, np.float32)
		bpy.data.images.load(os.path.join(OUT, name)).pixels.foreach_get(px)
		row, col = 1 - i // 4, i % 4  # (a picture's first row is its bottom one)
		sheet[row * 400:row * 400 + 400, col * 600:col * 600 + 600] = px.reshape(400, 2, 600, 2, 4).mean((1, 3))
	im = bpy.data.images.new("all", 2400, 800)
	im.pixels.foreach_set(sheet.ravel())
	im.filepath_raw, im.file_format = os.path.join(OUT, "all.png"), "PNG"
	im.save()
