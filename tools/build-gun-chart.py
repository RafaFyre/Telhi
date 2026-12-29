# The rest of the guns on Rafa's Battlefield 4 chart: all but the eight that tools/build-guns.py already covers. Its style: chunky, black,
# double-thick barrels with no muzzles, longer bodies, and barrels twice as long on snipers and LMGs. tools/export-guns.py puts them in the game.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-gun-chart.py -- rifles|smgs|lmgs|snipers|dmrs|shotguns|pistols
# Writes that class's .blend and picture to assets/models/gun-chart/. Sizes: see gunparts.py.
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gunparts
from gunparts import WIDE, _plate, bar, barrel, box, camera, grip, plate, rail, rod, stage, start, top_handle, trigger

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "gun-chart")
CLASSES = {}
BODY = ((8.3, 7), (-7.7, 4))  # where a rifle's body is made longer, and by how much
REAR = ((8, 4), (-11, 6))  # a bullpup's: its magazine is behind the grip


def gun(kind, name, *cuts):
	def add(make):
		def build():
			start(name, *cuts)
			make()
		CLASSES.setdefault(kind, []).append(build)
	return add


# Pieces ---------------------------------------------------------------------------------------------------------------------------

def post(x, z, h=3.6):
	plate([(x - 2, z), (x + 2, z), (x + 0.9, z + h), (x - 0.9, z + h)], 1.4, "steel", 0.2)


def irons(back, front, z):
	post(back, z, 3)
	post(front, z)


def dot(x, z):
	plate([(x - 5, z), (x + 5, z), (x + 5, z + 1.4), (x + 4, z + 4.8), (x - 3.4, z + 4.8), (x - 5, z + 3.4)], 3.8, "steel", 0.6)
	rod((x + 4.4, 0, z + 2.9), (x + 5, 0, z + 2.9), 1.3, "dark", 14, 0)


def scope(x0, x1, z, r=3.6):
	"""A scope on two feet standing at z."""
	up, long = z + r + 1.6, x1 - x0
	for x in (x0 + long * 0.34, x0 + long * 0.66):
		plate([(x - 1.8, z), (x + 1.8, z), (x + 1.8, up), (x - 1.8, up)], 2.4, "steel", 0.3)
	rod((x0 + 2, 0, up), (x1 - 2, 0, up), r * 0.56, "dark", 16)
	rod((x0, 0, up), (x0 + long * 0.2, 0, up), r * 0.78, "dark", 16, 0.4)
	rod((x1 - long * 0.3, 0, up), (x1, 0, up), r, "dark", 16, 0.5)
	rod((x1 - 0.2, 0, up), (x1 + 0.1, 0, up), r * 0.78, "lens", 16, 0)
	rod((x0 + long / 2, 0, up), (x0 + long / 2, 0, up + r), 1.6, "steel", 12, 0.3)


MAGS = {  # a path down from the well, and how thick
	"stanag": ([(0, 0), (0.4, -5), (1.8, -10), (4.4, -15), (5.4, -16.6)], 6.4),
	"ak": ([(0, 0), (1, -5), (4, -10.5), (9, -15.2), (11.4, -16.8)], 6.6),
	"rpk": ([(0, 0), (1, -6), (4.6, -13), (11, -19.6), (15, -22.6)], 6.8),
	"box": ([(0, 0), (0.4, -6), (0.8, -12.5)], 8),
	"short": ([(0, 0), (0.2, -3), (0.4, -6)], 8.4),
	"slim": ([(0, 0), (0.4, -7), (2.2, -14), (5, -19.6)], 5),
	"stick": ([(0, 0), (0, -9), (0, -18)], 5.2),
}


def mag(x, kind, z=-2.5, wide=2.8):
	x, cuts, gunparts.cuts = gunparts.at(x) / gunparts.LONG, gunparts.cuts, ()  # a longer body mustn't stretch it
	path, thick = MAGS[kind]
	path = [(x + a, z + b) for a, b in path]
	bar(path, thick, wide, "steel", 0.5)
	(ax, az), (bx, bz) = path[-2:]
	n = math.hypot(bx - ax, bz - az)
	ux, uz = (bx - ax) / n, (bz - az) / n
	bar([(bx - ux * 0.4, bz - uz * 0.4), (bx + ux * 1.4, bz + uz * 1.4)], thick + 1, wide + 0.5, "dark", 0.3)
	for d in (-thick * 0.32, thick * 0.32):
		bar([(px + d, pz) for px, pz in path[1:-1]] if len(path) > 3 else [(path[0][0] + d, path[0][1] - 1.5), (path[1][0] + d, path[1][1] - 1)], 0.9, wide + 0.3, "dark", 0)
	gunparts.cuts = cuts


def ammo_box(x0, x1, z0, z1, wide=8):
	box(x0, x1, z0, z1, wide, "olive", 0.9)
	box(x0 - 0.5, x1 + 0.5, z1 - 2.4, z1 - 1.2, wide + 0.5, "dark", 0.2)
	for z in (0.32, 0.54):
		box(x0 + 2, x1 - 2, z0 + (z1 - z0) * z - 0.6, z0 + (z1 - z0) * z + 0.6, wide + 0.2, "dark", 0)


def belt(x, z0=-3, z1=7.6, y=4.2):
	"""Rounds coming up the gun's left side."""
	for i in range(9):
		z = z0 + (z1 - z0) * i / 8
		out = y + 1.5 * math.sin(math.pi * i / 8)
		rod((x, out / WIDE, z), (x + 6, out / WIDE, z), 0.62, "brass", 8, 0)
		rod((x + 5.9, out / WIDE, z), (x + 8, out / WIDE, z), 0.36, "bare", 6, 0)


def bipod(x, z):
	box(x - 1.8, x + 1.8, z - 0.6, z + 5.4, 4.2, "steel", 0.4)
	for s in (-1, 1):
		rod((x, 1.4 * s, z), (x + 3, 7 * s, z - 18), 0.85, "bare", 10)
		rod((x, 1.4 * s, z), (x + 1.4, 4 * s, z - 8), 1.2, "steel", 10)
		box(x + 1, x + 5.4, z - 19, z - 17.6, 2.4, "dark", 0.3, y=7 * s)


def foregrip(x, z, h=8):
	bar([(x, z + 1), (x, z - h * 0.6), (x - 0.4, z - h)], 4, 2.8, "dark", 0.6)


def guard(x1, z0=1.8, z1=7.6, look="vents", x0=17, wide=5):
	"""What the front hand holds, from inside the body to x1."""
	plate([(x0, z0), (x1 - 1, z0 + 0.3), (x1, z0 + 1), (x1, z1 - 0.9), (x1 - 1, z1), (x0, z1)], wide, "olive", 0.7)
	mid, n = (z0 + z1) / 2, max(2, round((x1 - x0 - 4) / 4.4))
	for i in range(n):
		x = x0 + 3 + (x1 - x0 - 4) * i / n
		if look == "vents":
			plate([(x, mid - 0.8), (x + 2.6, mid - 0.8), (x + 3.2, mid + 0.9), (x + 0.6, mid + 0.9)], wide + 0.1, "dark", 0)
		elif look == "ribs":
			box(x, x + 1.6, z0 - 0.3, z1 + 0.1, wide + 0.4, "dark", 0.15)
		elif look == "rails":  # teeth below and at its sides
			box(x, x + 2.4, z0 - 1, z0 + 0.6, 2.6, "steel", 0)
			box(x, x + 2.4, mid - 1, mid + 1, wide + 1, "steel", 0)


def gas(x0, x1, z, r=1.4):
	rod((x0, 0, z), (x1, 0, z), r, "slate", 14)


def port(z=5.2, x0=0.5, x1=7.5, wide=4.3):
	box(x0, x1, z - 1, z + 1, wide, "dark", 0)


# Stocks: each runs back from x

def buffer(x, z=4.4):  # slides on a tube
	rod((x + 1, 0, z), (x - 16, 0, z), 1.5, "bare")
	plate([(x - 5, z + 2), (x - 7, z + 2.6), (x - 20, z + 2.8), (x - 21.5, z + 1.8), (x - 21.5, z - 9.4), (x - 18, z - 10), (x - 10.5, z - 3.4), (x - 5.5, z - 2.4)], 3.6, "olive", 0.6)
	plate([(x - 18, z - 2), (x - 13, z - 2), (x - 18, z - 6.4)], 3.7, "dark", 0)
	box(x - 22.8, x - 21.2, z - 9.6, z + 2.4, 3.8, "dark", 0.4)


def solid(x, z=5):  # one long wedge
	plate([(x + 1, z + 1.6), (x - 26, z + 2.2), (x - 28, z + 1.2), (x - 28, z - 11), (x - 25.6, z - 11.6), (x - 3, z - 3), (x + 1, z - 3)], 3.8, "olive", 0.7)
	box(x - 29.4, x - 27.6, z - 11, z + 1.8, 4, "dark", 0.4)


def boot(x, z=5):  # folds; a tall cheek and a deep heel
	plate([(x + 1, z + 2.6), (x - 4, z + 3.8), (x - 19, z + 3.8), (x - 22, z + 1.4), (x - 22, z - 10), (x - 18.4, z - 10.6), (x - 16, z - 4), (x - 5, z - 2.6), (x + 1, z - 2.6)], 4, "olive", 0.8)
	box(x - 16, x - 6, z + 0.4, z + 2, 4.1, "dark", 0)
	box(x - 23.4, x - 21.4, z - 10.4, z + 1.8, 4.2, "dark", 0.4)


def skeleton(x, z=5):  # bars, with air between
	bar([(x + 1, z), (x - 20, z + 0.6)], 2.6, 2.8, "steel", 0.4)
	bar([(x + 1, z - 2), (x - 9, z - 4.6), (x - 20, z - 8.4)], 2, 2.6, "steel", 0.4)
	plate([(x - 18.6, z + 2.2), (x - 22, z + 2.2), (x - 22, z - 10), (x - 18.6, z - 9.8)], 3.8, "dark", 0.5)


def wire(x, z=5.4, long=15):
	for s in (-1, 1):
		rod((x + 1, 1.3 * s, z), (x - long, 1.3 * s, z), 0.85, "bare", 10)
	plate([(x - long + 1, z + 1.8), (x - long - 2.4, z + 1.8), (x - long - 2.4, z - 9.6), (x - long - 0.4, z - 9.6), (x - long + 1, z - 3)], 4.2, "dark", 0.5)


def thumbhole(x, z=4.4):  # you can see through it
	bar([(x + 2, z), (x - 12, z + 0.6)], 4, 4.2, "slate", 0.6)
	plate([(x - 10, z + 2.8), (x - 28, z + 3), (x - 30, z + 2), (x - 30, z - 11), (x - 27, z - 11.6), (x - 17, z - 9.4), (x - 14, z - 4)], 4.4, "slate", 0.8)
	bar([(x - 17, z - 8), (x - 9, z - 11.6), (x + 5, z - 13.8)], 3, 4, "slate", 0.6)
	box(x - 25, x - 13, z + 2.6, z + 4.6, 3.6, "dark", 0.5)
	box(x - 31.6, x - 29.6, z - 11, z + 2.4, 4.6, "dark", 0.5)


def sporter(x, z=3.4, cheek=True):  # a hunting rifle's, its wrist for a grip
	plate([(x + 6, z + 1), (x - 2, z - 0.6), (x - 7, z + 0.6 + 2.4 * cheek), (x - 26, z + 2.6), (x - 29, z + 1.6), (x - 29, z - 10), (x - 26, z - 10.6), (x - 12, z - 7.6), (x - 6, z - 9), (x - 2, z - 7), (x + 6, z - 4)], 4.2, "slate", 0.9)
	box(x - 30.6, x - 28.6, z - 10, z + 2, 4.5, "dark", 0.5)


# Bodies: grip, trigger and all

def ar(front=19):
	plate([(-9, 3), (-9, 0.6), (-6, -0.6), (8.6, -0.6), (9, -4), (18.5, -4), (18.5, 3)], 3.6, "steel")
	plate([(-10, 2.8), (front, 2.8), (front, 7.4), (-7.5, 7.4), (-10, 6.2)], 4.2, "steel", 0.5)
	port()
	grip("dark")
	trigger(-0.6, 8, -0.4)


def ak(front=20):
	plate([(-12, 4.6), (-12.6, 1.4), (-10, -1), (front - 1, -1), (front, 0), (front, 5.6), (-12, 5.6)], 4, "steel", 0.5)
	plate([(-12, 5), (front, 5), (front, 8.2), (-9, 8.2), (-12, 7)], 4, "bare", 0.5)  # its lid, level and right up to the guard: no gap under the rail
	bar([(-2, 3.4), (6, 2.6), (7.6, 1.6)], 1.2, 4.4, "dark", 0)  # the big safety lever
	port(5.6)
	grip("dark")
	trigger(-0.6, 8, -0.8)


def mono(front=21, top=9.4):  # one tall piece
	plate([(-9, 3), (-9, 0.6), (-6, -0.8), (8.6, -0.8), (9, -4), (18.8, -4), (19.4, 3)], 3.8, "olive", 0.4)
	plate([(-11, 2.6), (front, 2.6), (front, top), (-9, top), (-11, top - 1.6)], 4.6, "steel", 0.6)
	port(5.8, wide=4.7)
	grip("dark")
	trigger(-0.6, 8, -0.6)


def shell(points, wide=5.4, color="brown"):  # a bullpup's one-piece body
	plate(points, wide, color, 1)
	(x, top), low = points[0], points[-1][1]
	plate([(x - 1.4, top - 0.4), (x + 0.8, top - 0.2), (x + 0.8, low + 0.2), (x - 1.4, low + 0.4)], wide - 0.4, "dark", 0.4)
	grip("dark")
	bar([(3, 0), (3.5, -1.8), (4.4, -3.4)], 0.9, 0.9, "bare", 0.1)


def rear_mag(x, kind, z=-1):
	plate([(x - 6.4, z + 3), (x + 6.4, z + 3), (x + 5.8, z - 3), (x - 5.8, z - 3)], 4.2, "steel", 0.4)
	mag(x, kind, z - 2)


def hand_guard(x1, z=0, low=-7.4):  # one big loop for the whole hand
	bar([(-0.6, z), (0.5, z - 4), (3, low), (x1 - 4, low), (x1 - 1, low + 2.6), (x1, z)], 1.3, 2.2, "brown", 0.4)


# Rifles ---------------------------------------------------------------------------------------------------------------------------

@gun("rifles", "CZ-805", *BODY)
def _():
	mono(); guard(34, 2.6, 9.4, "rails"); rail(-8, 34, 9.4); mag(13.8, "stanag"); skeleton(-10, 6); barrel(33, 46, 5.4, 1.9); irons(-5, 31, 10); foregrip(28, 2)


@gun("rifles", "F2000", *REAR)
def _():
	shell([(-36, 8.4), (-8, 9), (18, 8.6), (28, 6.4), (30, 4), (28, 1.4), (20, -1.4), (14, -5), (9, -5.4), (7, -1), (-10, -1), (-13, -4), (-35, -4)], 6.2)
	plate([(-10, 8.4), (14, 8.4), (12, 12), (8, 13), (-6, 13), (-9, 11.4)], 4.4, "slate", 0.8)  # its hood of a sight
	box(-5, 7, 9.8, 11.4, 4.5, "dark", 0)
	mag(-21, "short", -3); trigger(-0.6, 7.6, -0.6); barrel(28, 39, 4, 1.9)
	box(18, 26, 3.4, 5, 5.9, "dark", 0)


@gun("rifles", "L85A2", *REAR)
def _():
	shell([(-35, 7.4), (14, 7.4), (14, -0.6), (-12, -0.8), (-28, -1), (-31, -4), (-35, -4)], 4.8, "olive")
	guard(29, 0.6, 7.2, "rails", 13); scope(-8, 13, 7.6, 2.8); rear_mag(-20, "stanag"); trigger(-0.6, 7.6, -0.4); barrel(28, 45, 4.4, 1.9); post(26, 7, 5)
	box(-30, -24, 2.6, 5, 4.9, "dark", 0)


@gun("rifles", "M16A4", *BODY)
def _():
	ar(); guard(45, 1, 8, "ribs"); mag(13.4, "stanag"); solid(-9); barrel(44, 66, 4.6, 1.9)
	top_handle(-5, 7.4, 14, 7.4, 5.4, "slate"); plate([(46, 5), (52, 5), (49.6, 12.6), (48.4, 12.6)], 1.8, "steel", 0.2)


@gun("rifles", "QBZ-95-1", *REAR)
def _():
	shell([(-34, 7.6), (-30, 8.6), (12, 8), (16, 6), (30, 5.6), (32, 4), (30, 0.6), (14, -1), (-10, -1), (-27, -1.4), (-30, -5), (-34, -5)], 5)
	top_handle(-6, 8.4, 10, 8, 5.2, "slate"); rear_mag(-20, "ak"); hand_guard(13, -0.6, -6.4); barrel(30, 44, 3.6, 1.9); post(26, 5, 6)
	for x in (18, 22.4, 26.8):
		box(x, x + 2.4, 2, 4.4, 5.1, "dark", 0)


@gun("rifles", "SAR-21", *REAR)
def _():
	shell([(-35, 8), (-10, 8.6), (16, 7.8), (28, 6), (30, 4), (28, 0.8), (14, -1), (-10, -1), (-26, -1.4), (-29, -7), (-35, -7)], 5.2, "slate")
	plate([(-12, 8), (-8, 12), (10, 12), (18, 7)], 3.4, "brown", 0.8)  # the sight is built into its hump
	rod((10, 0, 10), (13.4, 0, 9.8), 1.5, "dark", 14, 0); rear_mag(-19, "stanag"); hand_guard(14); barrel(28, 42, 3.8, 1.9)
	for i in range(4):
		box(14 + 3.6 * i, 15.8 + 3.6 * i, 1.4, 5.4, 5.3, "dark", 0)


@gun("rifles", "SCAR-H", *BODY)
def _():
	mono(31, 9.8); rail(-8, 40, 9.8); guard(41, 3, 9.8, "vents", 26, 4.8); mag(13.8, "box", -3, 3); boot(-10, 6); barrel(40, 59, 6, 2.1); irons(-5, 38, 10.4)


@gun("rifles", "A-91", *REAR)
def _():
	shell([(-31, 8), (12, 8), (16, 6), (22, 5.4), (22, 0), (12, -1.2), (-10, -1.2), (-26, -1.6), (-28, -6), (-31, -6)], 5, "slate")
	top_handle(-7, 8, 8.4, 8, 5.2, "slate"); rear_mag(-18, "ak"); trigger(-0.6, 7.6, -0.8); foregrip(17, 0); barrel(21, 34, 3.4, 1.9); post(19, 5, 6)
	rod((14, 0, 7), (26, 0, 7), 2.4, "steel", 14)  # its launcher tube
	rod((25.6, 0, 7), (26.1, 0, 7), 1.6, "dark", 14, 0)


@gun("rifles", "ACE 21 CQB", *BODY)
def _():
	ak(); rail(-9, 28, 8.2); guard(30, 0.6, 8.2, "rails", 18); mag(13.6, "stanag", -1); buffer(-11.5); barrel(29, 37, 4.6, 1.9); irons(-5, 26, 9)


@gun("rifles", "ACE 52 CQB", *BODY)
def _():
	ak(); rail(-9, 36, 8.2); guard(38, 0.4, 8.2, "ribs", 18, 5.2); mag(13.6, "box", -1, 3.1); buffer(-11.5); barrel(37, 48, 4.6, 2.1); gas(37, 43, 7.2); irons(-5, 34, 9)


@gun("rifles", "ACW-R", *BODY)
def _():
	mono(22, 8.8); guard(38, 2.4, 8.8, "vents", 20); rail(-8, 38, 8.8); mag(13.8, "stanag"); solid(-10, 5.6); plate([(-32, 2), (-22, 4.6), (-32, 4.6)], 3.9, "dark", 0)
	barrel(37, 50, 5.4, 1.9); irons(-5, 35, 9.4)


@gun("rifles", "AK 5C", *BODY)
def _():
	plate([(-11, 1), (-8, -1), (19, -1), (20, 0), (20, 8), (-6, 8), (-11, 6.4)], 4.2, "olive", 0.6); port(5.4); grip("olive"); trigger(-0.6, 8, -0.8)
	guard(39, 1, 8, "plain", 18, 5.4); rail(2, 20, 8); mag(13.8, "stanag", -1); boot(-10, 5); barrel(38, 50, 4.6, 1.9); post(41, 5.6, 5.4); gas(38, 43, 7.2)


@gun("rifles", "AKU-12", *BODY)
def _():
	ak(); rail(-9, 28, 8.2); guard(29, 1, 8.2, "vents", 18); mag(13, "ak", -0.6); buffer(-11.5); barrel(28, 38, 4, 1.9); gas(28, 33, 7); irons(-5, 31, 8.4)


@gun("rifles", "Groza-4", *REAR)
def _():
	shell([(-30, 7), (14, 7.4), (16, 6), (16, 0), (12, -1), (-10, -1), (-25, -1), (-27, -5), (-30, -5)], 4.8, "steel")
	top_handle(-6, 7.1, 10, 7.3, 5.2, "slate"); rear_mag(-18, "ak"); trigger(-0.6, 7.6, -0.6); guard(23, 0.2, 7, "vents", 14, 4.8); rod((22, 0, 4), (56, 0, 4), 3.3, "slate", 18, 0.5)  # a fat silenced barrel
	rod((55.6, 0, 4), (56.1, 0, 4), 1.6, "dark", 16, 0)


# SMGs -----------------------------------------------------------------------------------------------------------------------------

@gun("smgs", "CBJ-MS", (8, 4), (-10.5, 2.4))
def _():
	plate([(-15, 1), (-13, 0), (19, 0), (20, 1), (20, 7.4), (18, 8.4), (-13, 8.4), (-15, 7.4)], 4.8, "steel", 0.7); port(5.6, 1, 7, 4.9)
	grip("dark"); _plate([(-9.2, -8), (-2.6, -9.4), (-5.4, -17.6), (-12, -16.4)], 4, "steel", 0.5); trigger(-0.6, 8, 0); foregrip(14.6, 0, 11)
	wire(-14, 5.4, 12); barrel(19.5, 26, 4.4, 1.8); irons(-8, 16, 8.2); rail(-6, 12, 8.4)


@gun("smgs", "CZ-3A1", (8.3, 5), (-7.7, 3))
def _():
	plate([(-11, 1), (-8, -0.8), (9, -0.8), (9.6, -4), (17.4, -4), (18, 0), (28, 1.4), (32, 4), (30, 7.6), (24, 8.6), (-8, 8.6), (-11, 7)], 4.8, "slate", 0.9)
	port(5.6, 0, 7.5, 4.9); grip("slate"); trigger(-0.6, 8, -0.6); mag(13.4, "slim", -3); skeleton(-10); rail(-7, 23, 8.5); barrel(30, 36, 4.6, 1.8); irons(-4, 21, 9)
	for x in (19, 22.6, 26.2):
		box(x, x + 1.8, 2.8, 5.6, 4.9, "dark", 0)


@gun("smgs", "JS2", *REAR)
def _():
	shell([(-28, 7), (12, 7.6), (18, 6), (22, 5), (22, 1), (16, -0.8), (-10, -1), (-24, -1), (-28, -2.4)], 4.8, "steel")
	rear_mag(-17, "slim"); hand_guard(12, -0.6, -6); barrel(21, 29, 3.4, 1.8); irons(-6, 14, 7); rail(-3, 11, 7.6); foregrip(17, 0, 6)


@gun("smgs", "MP7", (8, 4), (-10.5, 2))
def _():
	plate([(-13, 2), (-11, 0), (20, 0), (22, 1.6), (22, 7), (20, 8), (-11, 8), (-13, 6.4)], 4.4, "slate", 0.8); port(5.4, 0, 7, 4.5)
	grip("slate"); _plate([(-9.2, -8), (-2.8, -9.4), (-7.4, -23), (-13.6, -21.6)], 3.6, "steel", 0.5); trigger(-0.6, 7.6, 0)
	foregrip(17, 0, 10); wire(-12, 5.4, 19); barrel(21.5, 29, 4.4, 1.8); rail(-9, 19, 7.9); irons(-6, 17, 8.6)


@gun("smgs", "UMP-9", (8, 5), (-8, 3))
def _():
	plate([(-11, 0), (-9, -1), (22, -1), (26, 1), (26, 6.4), (22, 8.4), (-9, 8.4), (-11, 7)], 5, "slate", 0.8); port(5.2, -2, 7, 5.1); rail(-7, 17, 8.3); grip("slate"); trigger(-0.6, 7.5, -0.8)
	plate([(8.5, 0), (19, 0), (18.2, -5), (9.3, -5)], 4, "slate", 0.4); mag(13.8, "slim", -4); skeleton(-10); barrel(25, 32, 4, 1.8); irons(-5, 23, 8)


# LMGs -----------------------------------------------------------------------------------------------------------------------------

def lmg_body(top=10, color="olive"):
	plate([(-13, 0), (-10, -1.4), (19, -1.4), (21, 0), (21, 6.4), (20, 7.4), (-12, 7.4), (-13, 6.4)], 5.6, "steel", 0.5)
	plate([(-8, 7), (15, 7), (14, top - 0.6), (11, top), (-4, top), (-7, top - 1)], 5, color, 0.6)  # the lid over the belt
	grip("dark")
	trigger(-0.6, 7.5, -1)


LMG = ((7.55, 9), (-11, 5))


@gun("lmgs", "M240B", *LMG)
def _():
	lmg_body(); rail(-3, 11, 10); ammo_box(9, 23, -17, -1, 7); belt(10); guard(43, -0.4, 5, "vents", 20, 5.4); rod((20, 0, 5.4), (46, 0, 5.4), 3.4, "slate", 16)
	barrel(20.5, 112, 5.4, 2.2); bipod(56, 0.8); gas(42, 56, 1.8); post(52, 7, 5.6); solid(-12, 5); top_handle(24, 8.6, 45, 8.6, 4.8, "slate")


@gun("lmgs", "AWS", (8.3, 8), (-7.7, 5))
def _():
	ar(20); rail(-7, 34, 7.5); guard(36, 1, 7.6, "rails", 18, 5.2); ammo_box(9, 21.6, -18, -3, 7.6); buffer(-9); barrel(35, 80, 4.6, 2); post(38, 6, 6); dot(0, 8); foregrip(30, 0.6, 7)


@gun("lmgs", "L86A1", *REAR)
def _():
	shell([(-35, 7.4), (14, 7.4), (14, -0.6), (-12, -0.8), (-28, -1), (-31, -4), (-35, -4)], 4.8, "olive")
	guard(31, 0.6, 7.2, "ribs", 13); scope(-8, 13, 7.6, 2.8); rear_mag(-20, "stanag"); trigger(-0.6, 7.6, -0.4); barrel(30, 86, 4.4, 2); bipod(54, 1.6)
	bar([(29, 1.4), (54, 1.8)], 1.8, 2, "steel", 0.3); foregrip(-29.5, -3, 7); post(26, 7, 5)


@gun("lmgs", "LSAT", *LMG)
def _():
	plate([(-13, 0), (-10, -1), (20, -1), (21, 0), (21, 8), (19, 9), (-11, 9), (-13, 7.6)], 5, "slate", 0.6); port(5.4, 0, 7, 5.1); grip("slate"); trigger(-0.6, 7.5, -0.8)
	for i in range(4):  # lightened
		box(8 + 3 * i, 9.6 + 3 * i, 3.6, 7, 5.1, "dark", 0)
	ammo_box(9, 19, -20, -1, 5.6); guard(37, 1.4, 8.6, "vents", 20); rail(-8, 36, 8.9); barrel(36, 96, 5, 2); bipod(44, 1.4); thumbhole(-12, 5); irons(-5, 34, 9.4)


@gun("lmgs", "M60E4", *LMG)
def _():
	lmg_body(9.6, "slate"); ammo_box(9.6, 21, -13.4, -0.8, 9); belt(10); guard(40, 0, 4, "ribs", 20, 5.6); foregrip(35, 0.4, 9); barrel(20.5, 98, 5.6, 2.2); gas(39, 56, 2, 1.9); bipod(70, 2)
	plate([(-12, 7.4), (-34, 9), (-37, 8), (-37, -6), (-33, -6.6), (-24, -1), (-12, 0)], 4.8, "slate", 1); box(-38.6, -36.6, -6, 8, 5, "dark", 0.5); post(66, 7, 5); post(18, 9, 4)


@gun("lmgs", "MG4", *LMG)
def _():
	lmg_body(9.4, "steel"); rail(-6, 12, 9.4); ammo_box(9.4, 19, -18.4, -0.8, 6.6); belt(9.6)
	plate([(20, -1), (32, -0.4), (44, 2.4), (44, 6), (40, 7.8), (20, 7.8)], 5.2, "olive", 0.8)
	for i in range(5):
		box(22.6 + 3.8 * i, 25 + 3.8 * i, 4.4, 6.2, 5.3, "dark", 0)
	barrel(43, 98, 4.6, 2); bipod(47, 1); boot(-12, 4.6); irons(-4, 40, 7.8); bar([(17, 8), (17, 13), (19, 14), (29, 14)], 1.6, 1.8, "dark", 0.3)


@gun("lmgs", "PKP Pecheneg", *LMG)
def _():
	lmg_body(9.6, "bare"); ammo_box(9, 20, -19.4, -0.8, 8); belt(9.8); rod((20, 0, 5), (58, 0, 5), 3.8, "slate", 12, 0.4)  # its barrel's jacket
	for i in range(8):
		rod((25 + 4.2 * i, 0, 5), (26.4 + 4.2 * i, 0, 5), 4.2, "steel", 12, 0.15)
	barrel(57, 106, 5, 2.2); gas(20, 62, 0.6, 1.7); bipod(84, 1.4); post(80, 7, 5.4); top_handle(27, 8.8, 46, 8.8, 4.8, "slate")
	bar([(-12, 5.4), (-34, 6.6)], 3, 4, "wood", 0.6); bar([(-12, 1.6), (-22, -1), (-34, -5)], 3, 4, "wood", 0.6); plate([(-31, 8), (-37, 8), (-37, -7), (-31, -6.6)], 4.2, "wood", 0.7)


@gun("lmgs", "QBB-95-1", *REAR)
def _():
	shell([(-34, 7.6), (-30, 8.6), (12, 8), (16, 6), (30, 5.6), (32, 4), (30, 0.6), (14, -1), (-10, -1), (-27, -1.4), (-30, -5), (-34, -5)], 5)
	top_handle(-6, 8.4, 10, 8, 5.2, "slate"); hand_guard(13, -0.6, -6.4); barrel(30, 84, 3.6, 2); bipod(48, 0.4); post(26, 5, 6)
	plate([(-25, 1), (-15, 1), (-15.6, -6), (-24.4, -6)], 4, "steel", 0.4)
	for r, w, c in ((8.6, 4, "steel"), (5.4, 4.3, "dark"), (2, 4.6, "brass")):  # a drum
		rod((-20, -w, -12), (-20, w, -12), r, c, 14, 0.4)


@gun("lmgs", "RPK-12", *BODY)
def _():
	ak(); rail(-9, 34, 8.2); guard(37, 1, 8.2, "vents", 18); mag(13, "rpk", -0.6); buffer(-11.5); barrel(36, 92, 4, 2.1); gas(36, 48, 7); post(46, 8, 4); bipod(62, 0.8); post(-5, 9, 3)


# Snipers --------------------------------------------------------------------------------------------------------------------------

SNIPER = ((8.5, 15), (-9.5, 5))


def bolt_action(front=26, stock_to=48, color="slate", r=2.2, tip=176, low=-1):
	"""Its stock's fore-end, its action and bolt, and a very long barrel."""
	plate([(-12, 0), (-9, low), (stock_to - 16, low), (stock_to - 2, 0.6), (stock_to, 2), (stock_to, 4.4), (-12, 4.4)], 4.8, color, 0.7)
	plate([(-10, 4), (front, 4), (front, 8), (front - 2, 8.8), (-8, 8.8), (-10, 7.6)], 4, "steel", 0.6)
	port(6.2, 1, 8, 4.1)
	rod((-3, -2.4, 6), (-5, -6, 4.6), 0.8, "bare", 10)
	rod((-5, -5.6, 4.8), (-5.4, -7, 4.2), 1.5, "dark", 12, 0.4)
	barrel(front - 1, tip, 6.2, r)


@gun("snipers", "GOL Magnum", *SNIPER)
def _():
	bolt_action(24, 44, tip=186); grip("slate"); trigger(-0.6, 8, -0.8); thumbhole(-11, 3.4); scope(-9.4, 34, 8.6, 3.8)
	rod((-34, 0, -8), (-34, 0, -15), 1.2, "bare", 10); rod((-34, 0, -14), (-34, 0, -16), 2.4, "dark", 10, 0.3)  # a rear foot
	mag(14, "short", 0)


@gun("snipers", "JNG-90", *SNIPER)
def _():
	plate([(-11, 0), (-8, -1), (22, -1), (24, 1), (24, 9), (-9, 9), (-11, 7)], 4.8, "steel", 0.6); port(6, 0, 8, 4.9); guard(56, 1.4, 9, "vents", 22, 5.2); rail(-8, 56, 9)
	grip("dark"); trigger(-0.6, 8, -0.8); mag(14.4, "short", 0); barrel(55, 172, 5.4, 2.3); scope(-9.4, 32, 10, 3.8); bipod(60, 1.6)
	rod((-3, -2.4, 6.4), (-5, -6.4, 4.8), 0.9, "bare", 10); rod((-5, -6, 5), (-5.4, -7.4, 4.4), 1.6, "dark", 12, 0.4)
	bar([(-10, 6), (-26, 6)], 3, 3.8, "steel", 0.4); box(-26, -14, 7, 9.6, 3.8, "dark", 0.5); bar([(-15, 5), (-16, -4), (-26, -5.4)], 2.6, 3.4, "steel", 0.4); plate([(-24, 8), (-30, 8), (-30, -8), (-24, -7.4)], 4.4, "dark", 0.6)


@gun("snipers", "L96A1", *SNIPER)
def _():
	bolt_action(24, 52, "olive", tip=178, low=-2); grip("olive"); trigger(-0.6, 8, -1.8); mag(14, "short", -1); scope(-9.4, 32, 8.6, 3.4)
	plate([(-11, 4.2), (-15, 5), (-19, 7.4), (-38, 7.4), (-40, 6), (-40, -8.4), (-37, -9), (-30, -7), (-22, -7), (-17, -3), (-11, -1)], 5, "olive", 1)
	rod((-19, -2.55, 0), (-19, 2.55, 0), 3, "dark", 14, 0); box(-41.6, -39.6, -8, 7, 5, "dark", 0.5)


@gun("snipers", "M40A5", *SNIPER)
def _():
	bolt_action(24, 56, "sand", tip=170); sporter(-9); trigger(0, 8, -0.8); mag(14, "short", 0.6); rail(-8, 24, 8.8); scope(-9.4, 34, 10, 3.8); bipod(50, 0.6)
	_plate([(-5, 3), (2, 3), (0, -5), (-4, -8), (-9, -7)], 5.6, "sand", 0.9)
	for z in (-3, 0.4):
		box(-33, -24, z - 0.7, z + 0.7, 4.3, "dark", 0)


@gun("snipers", "SR338", *SNIPER)
def _():
	mono(24, 9.6); guard(54, 2, 9.6, "vents", 22, 5.2); rail(-8, 54, 9.6); ammo_box(9.4, 20, -14, -2, 3.6); barrel(53, 160, 5.8, 2.3); scope(-9.4, 32, 10.6, 3.8); skeleton(-10, 6); bipod(58, 1.8)
	plate([(-14, 5), (-28, 5.4), (-28, -1.4), (-22, 0)], 3, "olive", 0.5)


@gun("snipers", "SRR-61", *SNIPER)
def _():
	plate([(-11, 0), (-8, -1), (26, -1), (30, 2), (30, 8), (27, 9), (-9, 9), (-11, 7)], 5.2, "slate", 0.8); port(6, 0, 8, 5.3); rail(-8, 28, 9); grip("dark"); trigger(-0.6, 8, -0.8); mag(15, "box", 0, 3.4)
	barrel(29, 190, 5.2, 2.7); scope(-9.4, 34, 10, 4.2); wire(-10, 5.6, 24); box(-26, -14, 6, 8.6, 3.6, "dark", 0.5); bar([(31, 7), (33, 13), (44, 13)], 2, 2.2, "dark", 0.5); bipod(44, 1.4)
	rod((-3, -2.6, 6.4), (-5, -6.6, 4.6), 1, "bare", 10); rod((-5, -6, 5), (-5.4, -7.6, 4.2), 1.8, "dark", 12, 0.4)
	for i in range(8):
		rod((52 + 7 * i, 0, 5.2), (54.4 + 7 * i, 0, 5.2), 3.1, "steel", 16, 0.15)


@gun("snipers", "SV98", *SNIPER)
def _():
	bolt_action(24, 60, "wood", tip=176, low=-1.6); grip("wood"); trigger(-0.6, 8, -1.4); mag(14, "short", 0); scope(-9.4, 30, 8.6, 3.2); thumbhole(-11, 3.4)
	for x in (34, 40, 46):
		box(x, x + 3.4, 0.8, 2.6, 4.9, "dark", 0)
	post(168, 8, 4)


@gun("snipers", "Scout Elite", *SNIPER)
def _():
	bolt_action(24, 54, "sand", 1.8, 146); sporter(-9, 3.4, False); trigger(0, 8, -0.8); mag(14, "short", 1.4); _plate([(-5, 3), (2, 3), (0, -4), (-4, -7), (-9, -6)], 5.4, "sand", 0.9)
	scope(12, 44, 8.6, 2.6); bar([(44, 0.6), (47, -3), (52, -3)], 1.4, 1.6, "dark", 0.2)


# Marksman rifles ------------------------------------------------------------------------------------------------------------------

@gun("dmrs", "ACE 53 SV", *BODY)
def _():
	ak(); rail(-9, 38, 8.2); guard(40, 0.4, 8.2, "ribs", 18, 5.2); mag(13.6, "box", -1, 3.1); buffer(-11.5); barrel(39, 76, 4.6, 2.2); gas(39, 50, 7.2); scope(-9, 22, 9.2, 3); post(48, 8, 3.6)


@gun("dmrs", "M39 EMR", *BODY)
def _():
	plate([(-11, 1), (-8, -1), (20, -1), (21, 0), (21, 7.8), (-7, 7.8), (-11, 6)], 4.2, "steel", 0.6); port(6.4, 0, 8, 4.3); grip("dark"); trigger(-0.6, 8, -0.8); mag(14, "box", -1, 3)
	guard(46, 0.6, 7.8, "rails", 19, 5); rail(12, 46, 7.8); barrel(45, 82, 4.8, 2.1); gas(45, 62, 1.8, 1.5); box(60, 64, 0.4, 8, 2.6, "steel", 0.3); scope(-9, 24, 8, 3.2); boot(-10, 5); bipod(50, 0.2)


@gun("dmrs", "MK11 MOD 0", *BODY)
def _():
	ar(20); guard(50, 1, 7.8, "rails", 18, 5); rail(-7, 50, 7.6); mag(13.8, "box", -3, 3); solid(-9); barrel(49, 84, 4.6, 2.1); scope(-8, 26, 8.6, 3.6); bipod(44, -0.6)


@gun("dmrs", "QBU-88", *REAR)
def _():
	shell([(-36, 7.6), (12, 8), (22, 7), (30, 6), (30, 0.4), (12, -1), (-10, -1), (-28, -1.4), (-31, -6), (-36, -6)], 5); rear_mag(-20, "short"); trigger(-0.6, 7.6, -0.6)
	guard(38, 0.6, 6.8, "vents", 28, 4.8); rail(-12, 14, 8); scope(-13, 16, 9, 3.4); barrel(37, 78, 3.8, 2.1); bipod(44, 0.4); post(34, 6.4, 5)


# Shotguns -------------------------------------------------------------------------------------------------------------------------

@gun("shotguns", "Hawk 12g", *BODY)
def _():
	plate([(-13, 5), (-11, 0), (-8, -1), (20, -1), (20, 8), (-6, 8.6), (-13, 7)], 4.8, "steel", 0.7); port(5, 0, 8, 4.9); grip("dark"); trigger(-0.6, 8, -0.8); mag(14, "box", 0, 3.6)
	guard(46, -0.4, 8.6, "ribs", 19, 5.2); barrel(45, 60, 5.4, 2.6); buffer(-12, 4.6); post(50, 7, 5)


@gun("shotguns", "M1014", (12.5, 9), (-8.5, 5))
def _():
	plate([(-12, 5), (-10, 0), (-7, -1), (18, -1), (19, 0), (19, 7.6), (17, 8.6), (-7, 8.6), (-12, 7)], 4.8, "steel", 0.7); port(5.6, 2, 12, 4.9); grip("dark"); trigger(-0.6, 8, -0.8)
	guard(38, -1.6, 4, "plain", 18, 5.2); barrel(18, 66, 6, 2.6); rod((18, 0, 1), (56, 0, 1), 2.2, "steel", 18); rod((55, 0, 1), (58, 0, 1), 2.5, "dark", 18); box(50, 53, -0.6, 8, 3.2, "steel", 0.4)
	solid(-11, 5.4); rail(-6, 14, 8.6); post(62, 8, 3.6); post(-6, 8, 3.4)


@gun("shotguns", "QBS-09", (12.5, 9), (-8.5, 5))
def _():
	plate([(-12, 5), (-10, 0), (-7, -1), (18, -1), (19, 0), (19, 8), (-7, 8.6), (-12, 7)], 4.8, "steel", 0.7); port(5.6, 2, 12, 4.9); grip("dark"); trigger(-0.6, 8, -0.8)
	guard(42, -1.6, 7.6, "vents", 18, 5.8); barrel(41, 62, 5.4, 2.6); rod((41, 0, 0.8), (57, 0, 0.8), 2.1, "steel", 18); rod((56, 0, 0.8), (59, 0, 0.8), 2.5, "dark", 18); skeleton(-11, 5.4); irons(-4, 40, 7.8)


@gun("shotguns", "Saiga 12K", *BODY)
def _():
	ak(); guard(40, 0.6, 8.2, "vents", 18, 5.2); mag(13.8, "box", -0.6, 3.6); mag(13.8 + 0.4, "short", -7, 3.6); barrel(39, 54, 4.6, 2.5); gas(39, 46, 7.4, 1.6); skeleton(-11, 4.6); irons(-5, 43, 8.6)


@gun("shotguns", "Shorty 12g", (12.5, 5), (-8.5, 2))
def _():
	plate([(-11, 3), (-9, 0), (-6, -1), (17, -1), (18, 0), (18, 7.4), (-5, 8), (-11, 6)], 4.8, "steel", 0.7); port(5.2, 2, 12, 4.9); trigger(-0.6, 8, -0.8)
	_plate([(-10, 5), (0, 2), (-3, -4), (-8, -11), (-15, -9), (-12, -3)], 5.4, "wood", 1); barrel(17, 38, 5.6, 2.6); rod((17, 0, 1), (35, 0, 1), 2.2, "steel", 18)
	guard(35, -1.6, 3.8, "ribs", 22, 5.4); foregrip(30, -1, 12)


@gun("shotguns", "UTS 15", *REAR)
def _():
	shell([(-38, 9), (30, 9.6), (32, 8), (32, 0), (30, -1.4), (24, -1.4), (-10, -1), (-28, -1.6), (-32, -8), (-38, -8)], 6.6, "steel"); trigger(-0.6, 8, -0.8)
	rail(-18, 28, 9.5); irons(-14, 26, 10); barrel(31, 40, 6, 2.6)
	for s in (-1, 1):  # two magazine tubes over the shoulder
		rod((-26, 2.4 * s, 8.6), (10, 2.4 * s, 8.6), 2.3, "slate", 14, 0.4)
	plate([(14, 2), (30, 2), (31, -3), (28, -4.6), (15, -4.6), (13, -3)], 6.2, "olive", 0.9)  # pump
	for i in range(4):
		box(16 + 3.4 * i, 17.6 + 3.4 * i, -5, 0, 6.4, "dark", 0.1)
	box(-34, -22, 2, 6, 6.7, "dark", 0)


def drum(x0, x1, z, r=9.5):
	"""A drum magazine from x0 to x1 on the finished gun, and the neck it hangs by. Its round faces look ahead and back: the shells in it lie along the barrel."""
	cuts, gunparts.cuts = gunparts.cuts, ()  # a longer body mustn't stretch it
	x0, x1 = x0 / gunparts.LONG, x1 / gunparts.LONG
	long = x1 - x0
	box(x0 + 2, x1 - 2, z + r - 3, 0, 5.8, "steel", 0.4)
	rod((x0, 0, z), (x1, 0, z), r, "steel", 20, 0.5)
	for a, b in ((0.14, 0.26), (0.74, 0.86)):
		rod((x0 + long * a, 0, z), (x0 + long * b, 0, z), r + 0.5, "dark", 20, 0)
	for face, out in ((x0, -1), (x1, 1)):
		rod((face - out, 0, z), (face + out * 0.9, 0, z), 2.9, "bare", 6, 0.3)  # the key that winds it
	gunparts.cuts = cuts


def auto_body():  # the Auto-Shotgun behind its barrel, but for its stock: receiver, grip and drum
	plate([(-13, 5.4), (-11, -0.6), (-8, -2), (19, -2), (20, -1), (20, 9), (18, 10.4), (-7, 10.4), (-13, 8)], 6.6, "steel", 0.9); grip("dark"); trigger(-0.6, 8, -1.8); drum(8.5, 21.5, -8.5)
	box(-7.5, 17, 10, 11.8, 4.2, "slate", 0.4); rail(-2, 16, 11.8); post(-5, 11.6, 3.6)
	# the receiver's sides
	box(1.5, 12, 5.4, 8.4, 6.7, "dark", 0); box(7, 12.4, 5.8, 8, 6.9, "bare", 0.2)  # port, and the bolt in it
	rod((9, -3.2, 7), (9, -5, 7), 1.1, "dark", 8, 0.2)  # its handle
	plate([(-9, 0), (-1, 0), (0, 1.2), (0, 7), (-1.4, 8.2), (-9, 7)], 7.1, "slate", 0.4)
	box(13, 18.6, -0.8, 3.6, 7.2, "slate", 0.4)
	for x, z in ((-7.6, 1.6), (-7.6, 5.6), (-2.2, 5.6), (17.4, 1.4), (17.4, 8)):  # bolts
		rod((x, -3.8, z), (x, 3.8, z), 0.75, "bare", 6, 0)
	for i in range(3):  # spare shells, on the left
		rod((1.6 + 3.6 * i, 3.9, -0.4), (1.6 + 3.6 * i, 3.9, 4.4), 1.2, "lens", 8, 0); rod((1.6 + 3.6 * i, 3.9, -1), (1.6 + 3.6 * i, 3.9, 0.8), 1.35, "brass", 8, 0)


@gun("shotguns", "Auto-Shotgun", (12.5, 9), (-8.5, 5))
def _():  # the M1014, the longest of them, a third thicker, with a drum and a lot bolted on
	auto_body()
	# stock
	plate([(-10, 7.8), (-38, 8.4), (-40, 7.4), (-40, -6.6), (-37, -7.4), (-15, 1), (-10, 1)], 5.2, "olive", 0.8); box(-42, -39.4, -7, 8, 5.6, "dark", 0.5)
	box(-34, -18, 7.6, 10, 4.2, "dark", 0.6); plate([(-36, 1.6), (-24, 1.6), (-36, -3.8)], 5.3, "dark", 0)
	for x in (-31, -21):
		rod((x, -2.75, 5), (x, 2.75, 5), 0.9, "bare", 6, 0)
	post(62, 9, 4.6); barrel(20, 66, 6.4, 3.4); rod((19, 0, -0.4), (57, 0, -0.4), 2.5, "steel", 14); rod((56, 0, -0.4), (60, 0, -0.4), 2.9, "dark", 14); box(53, 56.4, -2.4, 10.4, 4.2, "steel", 0.5)
	plate([(19, 3), (48, 3), (50, 4.4), (50, 9), (48, 10.6), (19, 10.6)], 5.8, "slate", 0.7)  # heat shield
	for i in range(5):
		x = 23 + 5 * i
		plate([(x, 5.4), (x + 2.6, 5.4), (x + 3.8, 8.8), (x + 1.2, 8.8)], 5.9, "dark", 0)
		box(x, x + 2.6, 10, 10.7, 2.6, "dark", 0)
	guard(45, -3, 3.6, "ribs", 19, 6.6); foregrip(38, -2.6, 11)
	for s in (-1, 1):  # gas pipes
		rod((17, 3.6 * s, 2.4), (50, 3.1 * s, 2.4), 0.9, "bare", 8, 0)
	rod((37, -4.3, 5.6), (49, -4.3, 5.6), 1.7, "dark", 10, 0.3); rod((48.8, -4.3, 5.6), (49.2, -4.3, 5.6), 1.2, "amber", 10, 0); box(40, 45, 4.4, 6.8, 2.4, "steel", 0.2, y=-3.4)  # lamp


# The Super Shotgun: Rafa, 2026-12-29, "a scaled up auto-shotgun model, but with 3 barrels, and triangle shaped with sharp cut corners for a military look (so it technically has 6 faces). Make it pump action"; no stock (the same day).
AXIS = 4.2  # how high the middle of its three barrels is
BORE, APART = 2.9, 3.5  # a barrel's radius, and how far its middle is from theirs
FACE, CORNER = 5.35, 7.1  # how far out its three long faces are, and its three cut corners


def wedge(x0, x1, more, color, bevel=0.3, top=None):
	"""A length of a triangle with cut corners, flat side up, `more` thicker than the shroud; top: how high above the middle it stops, if not at its flat side."""
	corners = []
	for i in range(6):  # where each face meets the next, counted round from the top one
		a, near, far = math.radians(90 - 60 * i), *((FACE, CORNER) if i % 2 == 0 else (CORNER, FACE))
		along = (far + more - (near + more) / 2) / math.sin(math.radians(60))
		corners.append(((near + more) * math.cos(a) + along * math.sin(a), (near + more) * math.sin(a) - along * math.cos(a)))
	if top is not None:  # cut off level
		cut = []
		for (y, z), (y2, z2) in zip(corners, corners[1:] + corners[:1]):
			if z <= top:
				cut.append((y, z))
			if (z <= top) != (z2 <= top):
				k = (top - z) / (z2 - z)
				cut.append((y + (y2 - y) * k, top))
		corners = cut
	n = len(corners)
	me = bpy.data.meshes.new("wedge")
	me.from_pydata([(gunparts.at(x), y, AXIS + z) for x in (x0, x1) for y, z in corners], [], [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)])
	ob = bpy.data.objects.new("wedge", me)
	bpy.context.collection.objects.link(ob)
	return gunparts.finish(ob, color, bevel)


@gun("shotguns", "Super Shotgun", (12.5, 9), (-8.5, 5))
def _():
	auto_body()
	for a in (30, 150, 270):  # two over one
		y, z = APART * math.cos(math.radians(a)) / gunparts.WIDE, AXIS + APART * math.sin(math.radians(a))
		rod((20, y, z), (67, y, z), BORE, "bare", 18); rod((66.6, y, z), (67.05, y, z), BORE * 0.68, "dark", 18, 0)
	wedge(19, 62, 0, "slate"); wedge(16.5, 23, 1.1, "steel", 0.5); wedge(55, 59, 0.8, "steel", 0.4)
	rail(25, 53, AXIS + FACE); post(60, AXIS + FACE, 4)
	for i in range(2):  # vents along the shroud's upper corners
		wedge(51.4 + 1.8 * i, 52.2 + 1.8 * i, 0.08, "dark", 0)
	old = set(bpy.data.objects)
	wedge(32, 50, 1.5, "olive", 0.6, top=3.4)
	for i in range(5):
		wedge(34 + 3.2 * i, 35.4 + 3.2 * i, 1.9, "dark", 0.15, top=2.9)
	for s in (-1, 1):  # its two bars, which run back into the receiver
		rod((12, 3.1 * s, 1.6), (33, 3.1 * s, 1.6), 0.9, "bare", 8, 0)
	for ob in set(bpy.data.objects) - old:
		ob["pump"] = True  # slides, so export-guns.py makes it a mesh of its own


# Pistols --------------------------------------------------------------------------------------------------------------------------

PISTOL = ((8.4, 3),)
SLANT = [(-7.4, 1.4), (-0.6, 1.4), (-1.4, -3.6), (-4.6, -11), (-11.8, -9.8), (-9.4, -3.6)]
UPRIGHT = [(-7.2, 1.4), (-0.6, 1.4), (-1, -4), (-2.8, -11.4), (-9.4, -10.4), (-8.2, -4)]


def pistol(tip=26, high=5.2, handle_=SLANT, frame="slate", slide="steel", hammer=False, light_rail=True, round_=0.5, wide=3.4, color="dark"):
	low = 2.4
	plate([(-9.4, 0.6), (-7, -1), (tip - 5, -1), (tip - 3, 0), (tip - 3, low + 0.4), (-9.4, low + 0.4)], wide - 0.2, frame, 0.4)
	plate([(-10, low), (tip, low), (tip, low + high - 0.4), (tip - 0.6, low + high), (-9, low + high), (-10, low + high - 1)], wide, slide, round_)
	for i in range(4):  # where you pull it back
		box(-8.4 + 1.8 * i, -7.5 + 1.8 * i, low + 0.6, low + high - 1, wide + 0.15, "dark", 0)
	box(2, 8, low + high - 2, low + high + 0.1, wide * 0.7, "dark", 0)  # where the empties come out
	z = low + high * 0.52
	rod((tip - 0.5, 0, z), (tip + 0.1, 0, z), min(1.6, high * 0.36), "dark", 16, 0)
	_plate(handle_, 5, color, 0.8)
	x, zz = handle_[3]
	_plate([(x + 0.4, zz + 0.6), (handle_[4][0] - 0.4, handle_[4][1] + 0.6), (handle_[4][0] - 0.7, handle_[4][1] - 0.8), (x + 0.1, zz - 0.8)], 5.2, "steel", 0.2)
	trigger(-0.4, 9, -0.6)
	post(tip - 3, low + high - 0.3, 1.9)
	box(-9, -6.4, low + high - 0.3, low + high + 1.6, 2, "steel", 0.1)
	if hammer:
		bar([(-9, 5), (-12, 7.4), (-14, 7.4)], 1.7, 1.5, "steel", 0.2)
	if light_rail:
		for x in (tip - 13, tip - 10, tip - 7):
			box(x, x + 1.4, -1.6, 0, 2, "dark", 0)
	return low + high


def longer_mag(handle_, more):
	(ax, az), (bx, bz) = handle_[3], handle_[4]
	_plate([(ax - 0.4, az + 1), (bx + 0.6, bz + 1), (bx + 0.6 - more * 0.34, bz - more), (ax - 0.4 - more * 0.34, az - more)], 4, "steel", 0.3)


@gun("pistols", "93R", *PISTOL)
def _():
	top = pistol(32, 4.8, UPRIGHT, hammer=True, light_rail=False); longer_mag(UPRIGHT, 5); bar([(19, 0), (17, -6), (14, -11)], 1.8, 2, "steel", 0.3)
	for x in (22, 25, 28):
		box(x, x + 1.4, top - 1, top + 0.1, 2, "dark", 0)


@gun("pistols", "CZ-75", *PISTOL)
def _():
	pistol(25, 4.2, UPRIGHT, hammer=True, light_rail=False, color="wood"); plate([(-13, 1.6), (-8, 3), (-8, 0)], 2.6, "slate", 0.3); box(-9, 22, 1.4, 3, 3.8, "slate", 0.3)


@gun("pistols", "Compact 45", *PISTOL)
def _():
	pistol(19, 5.8, SLANT, slide="steel", round_=0.8, wide=3.7)


@gun("pistols", "Deagle 44", *PISTOL)
def _():
	pistol(34, 5, SLANT, "bare", "bare", True, False, 0.4, 3.8)
	plate([(5, 7), (34, 7), (34, 9.6), (32.6, 10.4), (5, 10.4)], 2.6, "bare", 0.7)  # its great ribbed barrel
	for i in range(6):
		box(8 + 4 * i, 10 + 4 * i, 10, 10.9, 2, "dark", 0)
	post(31, 10, 2)


@gun("pistols", "FN57", *PISTOL)
def _():
	pistol(28, 5, UPRIGHT, round_=1, wide=3.6, slide="slate"); plate([(8, -1), (22, -1), (20, -2.6), (10, -3.4)], 3, "slate", 0.4)
	for i in range(3):
		box(12 + 3.6 * i, 14 + 3.6 * i, 4.6, 6, 3.75, "dark", 0)


@gun("pistols", "G18", *PISTOL)
def _():
	pistol(25, 5.4, SLANT, round_=0.25, wide=3.7); longer_mag(SLANT, 11)


@gun("pistols", "M1911", *PISTOL)
def _():
	pistol(28, 4.8, UPRIGHT, "bare", "bare", True, False, 0.7, 3.2, "wood"); plate([(-14, 2.6), (-8, 3.4), (-8, 0.4)], 2.4, "bare", 0.3)
	for z in (-2, -8):
		_plate([(-5.6, z - 0.8), (-4, z - 0.8), (-4, z + 0.8), (-5.6, z + 0.8)], 5.3, "brass", 0)


@gun("pistols", "M9", *PISTOL)
def _():  # its slide is cut open over the barrel
	pistol(25, 2.6, UPRIGHT, hammer=True, light_rail=False, round_=0.3)
	plate([(-10, 4.6), (4, 4.6), (4, 7.4), (3, 8), (-9, 8), (-10, 7)], 3.4, "steel", 0.4); rod((2, 0, 5.4), (29, 0, 5.4), 2.1, "bare", 18); rod((28.6, 0, 5.4), (29.06, 0, 5.4), 1.3, "dark", 16, 0)
	box(20, 25, 4.6, 8, 3.4, "steel", 0.4); post(22.6, 7.8, 2)


@gun("pistols", "MP412 Rex", (5, 3), (15.5, 1))
def _():
	plate([(-10, 1), (-8, -1), (12, -1), (14, 0.6), (14, 2.6), (-10, 2.6)], 3.2, "slate", 0.5); plate([(-10, 1), (-4, 1), (-4, 9), (-7, 9), (-10, 6)], 3.5, "slate", 0.6); plate([(-6, 8), (15, 8), (15, 9.8), (-6, 9.8)], 2.6, "slate", 0.3)
	rod((-3.6, 0, 4.8), (11, 0, 4.8), 4.4, "steel", 12, 0.5)
	for i in range(6):
		a = math.radians(60 * i + 30)
		rod((2, 3.7 * math.cos(a) / WIDE, 4.8 + 3.7 * math.sin(a)), (9, 3.7 * math.cos(a) / WIDE, 4.8 + 3.7 * math.sin(a)), 0.9, "dark", 8, 0)
	plate([(11.4, 0), (27, 2.4), (28, 3.4), (28, 9.4), (26.6, 10), (11.4, 10)], 3, "slate", 0.6); rod((27, 0, 6.8), (28.1, 0, 6.8), 1.6, "dark", 18, 0)
	_plate([(-8, 2), (-0.6, 1.4), (-1.6, -4), (-6, -11.6), (-13.4, -9), (-11, -3)], 5.2, "dark", 1.3); trigger(-0.4, 8, -0.6); bar([(-9, 6.4), (-12, 9), (-14.4, 9.4)], 1.7, 1.6, "steel", 0.3); post(25, 9.8, 2.2)


@gun("pistols", "MP443", *PISTOL)
def _():
	pistol(25, 5, UPRIGHT, "steel", "bare", True, False, 0.2, 3.7); box(10, 22, -1.8, 0.6, 3, "steel", 0.3)


@gun("pistols", "P226", *PISTOL)
def _():
	pistol(26, 5.4, UPRIGHT, "slate", "steel", True, True, 0.9, 3.4); rod((2.6, -1.9, 1.2), (2.6, 1.9, 1.2), 1.1, "bare", 10, 0)


# Build one class and take its picture ---------------------------------------------------------------------------------------------

KIND = sys.argv[-1]
assert KIND in CLASSES, f"end the command with -- and one of {', '.join(CLASSES)}"
COLUMNS, CELL = 4, (600, 400)
os.makedirs(OUT, exist_ok=True)
stage()
label = bpy.data.materials.new("label")
label.use_nodes = True
label.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0, 0, 0, 1)

guns = []
for build in CLASSES[KIND]:
	build()
	guns.append(gunparts.gun)
bpy.context.view_layer.update()
deps = bpy.context.evaluated_depsgraph_get()
spans = []
for g in guns:
	tris = sum(len(p.vertices) - 2 for o in g.children for p in o.evaluated_get(deps).data.polygons)
	corners = [o.matrix_world @ Vector(c) for o in g.children for c in o.bound_box]
	low, high = (Vector([pick(p[i] for p in corners) for i in range(3)]) for pick in (min, max))
	spans.append((low, high))
	print(f"GUN {g.name}: {len(g.children)} pieces, {tris} triangles, {high.x - low.x:.0f} long")
wide = max(high.x - low.x for low, high in spans) + 14
high_ = max(wide * CELL[1] / CELL[0], max(high.z - low.z for low, high in spans) + 16)
wide = high_ * CELL[0] / CELL[1]
rows = math.ceil(len(guns) / COLUMNS)
look = Vector((0.3, -1, 0.28)).normalized()  # a bit from ahead and above
turn = (-look).to_track_quat("-Z", "Y")
right, up = turn @ Vector((1, 0, 0)), turn @ Vector((0, 1, 0))
for i, (g, (low, high)) in enumerate(zip(guns, spans)):
	cell = right * ((i % COLUMNS - (COLUMNS - 1) / 2) * wide) + up * (((rows - 1) / 2 - i // COLUMNS) * high_)
	g.location = cell - (low + high) / 2
	text = bpy.data.objects.new(g.name + " label", bpy.data.curves.new(g.name, "FONT"))
	text.data.body, text.data.size, text.data.align_x = g.name, high_ * 0.085, "CENTER"
	text.data.materials.append(label)
	text.rotation_euler = turn.to_euler()
	text.location = cell - up * high_ * 0.46 + look * 60
	text.visible_shadow = False
	bpy.context.collection.objects.link(text)
camera(look * 900, (0, 0, 0), wide * COLUMNS, os.path.join(OUT, KIND + ".png"), (CELL[0] * COLUMNS, CELL[1] * rows))
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, KIND.capitalize() + ".blend"))
