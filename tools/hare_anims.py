# The Hare's animations (Rafa, 2026-12-28), both fists always on his Masher: mauler_anims.py's rig and camera, with his own measures and poses.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-rabbits.py -- mauler-hare anims idle|walk|run|combo ...
# He's slower than the Mauler: twice as long in the leg, and the Masher weighs. His shoulders are wide and his arms aren't long, so his fists keep well apart and he swings from the hips.
# "anims bake" writes src/shared/Poses/Hare.luau for the game (Clips.luau).
import math
import mauler_anims as A
import walkrig
from mathutils import Matrix, Vector as V

wave, bump = A.wave, A.bump
REST = A.REST | dict(y=-0.05, rise=16.4, gap=2.08)
READY = REST | dict(y=-0.13, yaw=-10, lean=6, rx=0.1, rz=0.26, rt=18, lx=-0.08, lz=-0.32, lt=8)
WIDE = dict(rx=0.26, rz=0.42, rt=28, lx=-0.18, lz=-0.4, lt=6)


def idle(t):  # two slow breaths; he shifts his weight, looks about and hefts the Masher
	b, s = wave(t * 2), wave(t)
	heft = bump(t, 0.62, 0.09)
	return READY | dict(x=0.1 * s, y=-0.15 + 0.03 * b, lean=6 - 1.5 * b, tilt=2 * s, yaw=-10 + 2.5 * wave(t, 0.1), look=10 * wave(t, -0.08) + 4 * wave(t * 2, 0.3), nod=2 + 1.5 * wave(t * 2, -0.12), cock=-2 * s,
		hy=0.05 * wave(t * 2, -0.06) + 0.16 * heft, rise=16.4 + 1.5 * wave(t * 2, -0.1) + 6 * heft, shut=max(bump(t, 0.3, 0.022), bump(t, 0.8, 0.022)))


def walk(t):  # he drops onto each foot, and the Masher's head comes down after him
	drop = math.cos((t * 2 - 0.12) * math.tau)
	side = math.cos((t - 0.3) * math.tau)
	return REST | A.gait(t, planted=0.62, far=0.5, lift=0.26, kick=10, back=0.04) | dict(rx=-0.1, lx=0.1, rt=8, lt=8, x=0.2 * side, y=-0.2 - 0.06 * drop, lean=8 + 1.5 * drop, tilt=4 * side, yaw=8 * math.cos(t * math.tau), look=2 * math.cos(t * math.tau), nod=2 + 2 * math.cos((t * 2 - 0.25) * math.tau), cock=-2 * side,
		hy=-0.06 * math.cos((t * 2 - 0.24) * math.tau), rise=16 - 4 * math.cos((t * 2 - 0.3) * math.tau), side=90 + 2 * wave(t))


def run(t):  # a charge, off the ground between steps
	up = math.cos((t * 2 - 0.86) * math.tau)
	side = math.cos((t - 0.18) * math.tau)
	return REST | A.gait(t, planted=0.38, far=0.6, lift=0.4, kick=18, back=0.12) | dict(rx=-0.1, lx=0.1, rt=8, lt=8, x=0.08 * side, y=-0.12 + 0.13 * up, lean=21 - 3 * up, tilt=4 * side, yaw=13 * math.cos((t + 0.04) * math.tau), look=3 * math.cos(t * math.tau), nod=3 - 3 * up, cock=-2 * side,
		hy=0.05 - 0.08 * math.cos((t * 2 - 1.02) * math.tau), rise=25 - 5 * math.cos((t * 2 - 1.08) * math.tau), side=92)


COCKED = dict(hx=0.36, hy=0.5, hz=0.36, side=100, rise=22, gap=1.7, out=0, spin=90)  # over his right shoulder, a face of it leading
POSES = {
	"combo": [
		(0, READY),
		(0.26, dict(yaw=-44, lean=1, tilt=5, look=-6, x=0.16, z=0.1, y=-0.2, **COCKED, **WIDE)),
		(0.46, dict(yaw=-64, lean=-4, tilt=7, look=-10, x=0.24, z=0.14, y=-0.27, rise=28, mood="scowl")),
		(0.55, dict(yaw=-22, lean=8, tilt=2, look=-2, x=0.02, z=-0.06, y=-0.26, hx=0.05, hy=0.1, hz=0.06, side=88, rise=12, gap=1.4, out=0.4, spin=90, rp=-8)),
		(0.62, dict(yaw=36, lean=14, tilt=-4, look=4, x=-0.1, z=-0.2, y=-0.27, hx=-0.24, hy=-0.06, hz=-0.05, side=74, rise=4, gap=1.15, out=1.0, ry=0.12, rz=0.08, rp=-8)),  # 1: hauled round from his right, stepping into it
		(0.71, dict(yaw=76, lean=13, tilt=-7, look=16, x=-0.1, z=-0.22, y=-0.42, rise=4, out=1.15, ry=0, rz=-0.14, rp=0)),
		(0.92, dict(yaw=86, lean=10, look=20, y=-0.44, hy=-0.1, rise=2, out=1.1)),
		(1.14, dict(yaw=90, lean=11, tilt=-8, look=14, x=-0.12, y=-0.48, rise=-4, out=0.9)),
		(1.24, dict(yaw=46, lean=10, tilt=-3, look=4, x=-0.06, z=-0.2, y=-0.26, side=76, rise=2, out=0.95)),  # 2: and back the other way, rising
		(1.31, dict(yaw=-8, lean=3, tilt=3, look=0, x=0.06, z=-0.1, y=-0.2, hx=0.05, hy=0.1, hz=0.06, side=88, rise=14, gap=1.4, out=0.6, ry=0.12, rz=0.12)),
		(1.41, dict(yaw=-50, lean=-3, tilt=7, look=-10, x=0.16, z=0.04, y=-0.2, **COCKED | dict(rise=30, out=0.2), ry=0, rz=0.42)),
		(1.64, dict(yaw=-54, lean=-5, look=-10, y=-0.25, rise=34, out=0.1)),
		(1.94, dict(yaw=-34, lean=-9, tilt=2, look=-6, nod=-4, cock=-8, x=0.1, z=0.12, y=-0.42, hx=-0.1, hy=1.3, hz=0.38, side=100, rise=46, gap=1.5, out=0, spin=0)),  # coils
		(2.14, dict(yaw=-26, lean=-13, z=0.08, y=0.12, hx=-0.13, hy=1.52, hz=0.43, rise=52, out=0.2, ry=0.26, ly=0.34, rp=-20, lp=-10, lz=-0.36)),  # off his feet
		(2.25, dict(yaw=-2, lean=-2, tilt=1, look=-6, nod=2, cock=-4, x=0.04, z=-0.12, y=0.14, hx=-0.12, hy=0.9, hz=0.15, side=92, rise=48, gap=1.3, out=0.6, ry=0.28, ly=0.3, lz=-0.56, rz=0.2)),
		(2.33, dict(yaw=30, lean=26, nod=8, cock=0, look=-8, x=-0.04, z=-0.26, y=-0.32, hx=-0.18, hy=-0.35, hz=0.02, side=76, rise=2, gap=1.12, out=1.1, ry=0, ly=0, rp=-14, lp=0, lz=-0.68)),  # 3: into the ground
		(2.38, dict(yaw=32, lean=30, nod=12, y=-0.42, rise=-4, shut=0.7)),
		(2.5, dict(lean=27, nod=9, y=-0.36, shut=0)),
		(2.95, dict(lean=26, nod=6, y=-0.34)),
		(3.3, dict(yaw=2, lean=13, nod=2, x=0, z=-0.1, y=-0.25, hx=0, hy=0, hz=0, side=88, rise=14, gap=1.8, out=0.2, rp=0, lz=-0.46)),
		(3.7, READY | dict(mood="neutral")),
		(3.95, {}),
	],
	"block": [  # only held: the frame at 0.4 s
		(0, READY),
		(0.12, dict(yaw=4, lean=-2, y=-0.25, z=0.06, nod=8, hy=0.24, hz=-0.1, side=90, rise=6, mood="glare", **WIDE)),
		(0.6, {}),
	],
}
STRIKES = (("fore", 0, 0.26, 0.46, 0.62, 1.7), ("back", 0, 0.5, 0.72, 0.82, 1.6), ("slam", 0, 0.3, 1.03, 1.22, 2.3))


def blows():  # mauler_anims', at his own times
	at, rows = {}, {}
	for t, changes in POSES["combo"]:
		at = at | changes
		rows[t] = at
	some = lambda a, b, by: [(round(t + by, 3), r) for t, r in rows.items() if a <= t <= b]
	across = READY | dict(yaw=35, lean=10, y=-0.24, side=80, rise=8, gap=1.5, out=0.6)
	rows[1.14] = rows[1.14] | dict(side=66, hz=-0.3)  # drawn back further to his left than in the film, so it lands ahead of him
	return {
		"fore": some(0, 0.92, 0) + [(1.32, across), (1.7, READY)],
		"back": [(0, READY), (0.3, across)] + some(1.14, 1.64, -0.42) + [(1.6, READY)],
		"slam": [(0, READY)] + some(1.41, 2.95, -1.11) + [(2.3, READY)],
	}


class Hare(A.Mauler):
	NECK, SOLE, EAR = V((0, 3.75, 0)), (-1.25, 0.42), 3

	def __init__(self, mouse):
		super().__init__(mouse)
		p = next(p for p in self.parts if p["name"] == "Weapon")
		self.masher = [p["base"] @ V([a * b for a, b in zip(v, p["size"])]) for v in walkrig.load_obj(p["mesh"])[0]]
		self.up = p["base"].to_3x3() @ V((0, 1, 0))  # through its two faces
		along = lambda v: (v - self.palms["r"]).dot(self.aim)
		self.end = -min(map(along, self.masher))  # how far its handle goes on past his right fist
		self.ends, self.clear = [v for v in self.masher if along(v) > max(map(along, self.masher)) - 1.25], -0.12  # its head: the spikes bite into the ground
		assert 100 < len(self.ends) < len(self.masher), "the Masher's head is its far end"

	def start(self):
		self.lags = {"cape": A.Lag(1.7, 0.42), "r": A.Lag(2.3, 0.26), "l": A.Lag(2.1, 0.26)}

	def within(self, trunk, right, apart):  # pulled in toward whichever shoulder it's too far from
		for _ in range(12):
			for s, off in (("r", V((0, 0, 0))), ("l", apart)):
				shoulder, elbow, palm = self.arms[s]
				to = right - off - trunk @ shoulder
				reach = ((elbow - shoulder).length + (palm - elbow).length) * 0.985
				if to.length > reach:
					right = right - to * (1 - reach / to.length)
		return right

	def clashes(self, k, check, trunk, head, palms, right, aim):
		def inside(v, by, at, r):  # how deep, about
			return (1 - V([(a - b) / c for a, b, c in zip(by @ v, at, r)]).length) * min(r)
		skull, chest = (head.inverted(), V((0, 4.74, 0.03)), V((1.09, 1.04, 0.94))), (trunk.inverted(), V((0, 2.79, -0.06)), V((1.36, 1.57, 1.15)))
		mace = next(p for p in self.parts if p["name"] == "Weapon")["by"]
		top = [mace @ v for v in self.ends]
		check("left fist past the end of the handle", k["gap"] + k["out"] + 0.3 - self.end)
		check("Masher in the ground", -0.15 - min(v.y for v in top))
		check("Masher in his head", max(inside(v, *skull) for v in top))
		check("Masher in his trunk", max(inside(v, *chest) for v in top))
		for p in self.parts:
			if p["name"] == "Ear":
				tall = p["size"] / 2
				check("Masher in his ear", max(inside(v, p["now"].inverted(), V((0, 0, 0)), tall) for v in top))
		for s in "rl":
			check("fist in his head", inside(palms[s], *skull) + 0.3)
			check("fist in his belly", inside(palms[s], *chest) + 0.3)
		for i in range(24):
			at = right + aim * (k["out"] + 1.9 - i * 0.18)
			check("handle in his head", inside(at, *skull) + 0.1)
			check("handle in his belly", inside(at, *chest) + 0.1)
			check("handle in the ground", 0.15 - at.y)
		return min(top, key=lambda v: v.y)


A.REST, A.READY, A.POSES, A.Mauler, A.VIEW = REST, READY, POSES, Hare, (12.8, 4.1)
A.CYCLES = {"idle": (idle, 5), "walk": (walk, 1.3), "run": (run, 0.74)}
A.AGAIN |= {"walk": 5, "run": 8}
A.STRIKES, A.blows = STRIKES, blows
A.GAME = "Hare", "Masher", "mauler-hare", Matrix.Rotation(math.pi, 4, "Y")  # (the build turns the Masher's mesh round)
film = A.film
