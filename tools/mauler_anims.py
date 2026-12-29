# New animations for the refitted Mauler (Rafa, 2026-12-28), both fists always on his mace: poses his model in assets/models/rabbit-mauler/refit/ and films them there, in anims/.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-rabbits.py -- mauler-refit anims idle|walk|run|combo|block|hit|death ...
# It prints how far anything slips or goes through anything else.
# shortcut: films only. BugAnim.client.luau swings one arm at a time; to put these in the game it needs this file's inverse kinematics, and POSES as a table.
# Studs, game space: x his right, y up, -z ahead. Degrees. A pose is how far he is from holding his mace across his chest:
#   x y z       his hips
#   yaw lean tilt  his trunk, about his hips: + to his left, ahead, to his right
#   look nod cock  his head, whatever his trunk does: + to his left, down, to his right
#   hx hy hz    his right fist, on his trunk
#   side rise   where the mace points, on his trunk: 0 ahead, 90 to his right; above level
#   spin        how far the weapon's rolled about its own handle (the Hare's Masher has two faces; tools/hare_anims.py)
#   gap out     from his right fist to his left, down the handle; how far the mace has slid out through them
#   rx ry rz rt rp, lx ly lz lt lp  his feet: where, how high the lowest of the sole is, turned out, toes up
#   shut        his eyelids; mood: a face of BugFace's
import math, os, subprocess
import bpy, walkrig
from mathutils import Matrix, Vector as V

FPS = 30
REST = dict(x=0, y=0, z=0, yaw=0, lean=0, tilt=0, look=0, nod=0, cock=0, hx=0, hy=0, hz=0, side=90, rise=20, spin=0, gap=0.65, out=0,
	rx=0, ry=0, rz=0, rt=0, rp=0, lx=0, ly=0, lz=0, lt=0, lp=0, shut=0)
READY = REST | dict(y=-0.07, yaw=-10, lean=7, rx=0.08, rz=0.14, rt=22, lx=-0.04, lz=-0.16, lt=6)
wave = lambda t, turn=0: math.sin((t + turn) * math.tau)


def bump(t, at, wide):  # 0 to 1 and back, round `at`
	return max(0, math.cos(min(1, abs(t - at) / wide) * math.pi / 2)) ** 2


def idle(t):  # two breaths; he shifts his weight, looks about and hefts the mace
	b, s = wave(t * 2), wave(t)
	heft = bump(t, 0.62, 0.1)
	return READY | dict(x=0.045 * s, y=-0.08 + 0.018 * b, lean=7 - 1.6 * b, tilt=2.5 * s, yaw=-10 + 3 * wave(t, 0.1), look=9 * wave(t, -0.08) + 4 * wave(t * 2, 0.3), nod=2 + 1.5 * wave(t * 2, -0.12), cock=-2 * s,
		hy=0.025 * wave(t * 2, -0.06) + 0.09 * heft, rise=20 + 2 * wave(t * 2, -0.1) + 9 * heft, shut=max(bump(t, 0.3, 0.025), bump(t, 0.8, 0.025)))


def stride(t, planted, far, lift, kick):  # a foot, t into its step: slides back at an even speed while it's planted, then swings through
	t %= 1
	if t < planted:
		k = t / planted
		return dict(z=far * (2 * k - 1), y=0, p=16 * max(0, 1 - k * 5) - 24 * max(0, k * 3 - 2) ** 2)
	k = (t - planted) / (1 - planted)
	e = k * k * (3 - 2 * k)
	return dict(z=far * (1 - 2 * e), y=lift * math.sin(math.pi * k) ** 0.8, p=-24 - kick * math.sin(math.pi * min(1, k * 1.6)) + (40 + kick * 0) * e)


def gait(t, **g):
	r, l = (stride(t + turn, g["planted"], g["far"], g["lift"], g["kick"]) for turn in (0, 0.5))
	return dict(rx=-0.06, lx=0.06, rz=r["z"] + g["back"], ry=r["y"], rp=r["p"], lz=l["z"] + g["back"], ly=l["y"], lp=l["p"], rt=6, lt=6)


def walk(t):  # heavy: he drops onto each foot and rolls over it
	drop = math.cos((t * 2 - 0.12) * math.tau)
	side = math.cos((t - 0.3) * math.tau)  # over his right foot while it's planted
	return REST | gait(t, planted=0.6, far=0.24, lift=0.15, kick=14, back=0.02) | dict(x=0.07 * side, y=-0.085 - 0.032 * drop, lean=8 + 1.5 * drop, tilt=4.5 * side, yaw=9 * math.cos(t * math.tau), look=2 * math.cos(t * math.tau), nod=2 + 2 * math.cos((t * 2 - 0.25) * math.tau), cock=-2 * side,
		hy=-0.025 * math.cos((t * 2 - 0.22) * math.tau), rise=20 - 4 * math.cos((t * 2 - 0.27) * math.tau), side=90 + 3 * wave(t))


def run(t):  # leaning into it, off the ground between steps
	up = math.cos((t * 2 - 0.86) * math.tau)
	side = math.cos((t - 0.18) * math.tau)
	return REST | gait(t, planted=0.36, far=0.3, lift=0.2, kick=20, back=0.06) | dict(x=0.03 * side, y=-0.05 + 0.075 * up, lean=24 - 3 * up, tilt=4 * side, yaw=15 * math.cos((t + 0.04) * math.tau), look=3 * math.cos(t * math.tau), nod=3 - 3 * up, cock=-2 * side,
		hy=0.03 - 0.045 * math.cos((t * 2 - 1.0) * math.tau), hz=0.03, rise=30 - 6 * math.cos((t * 2 - 1.05) * math.tau), side=94)


WIDE = dict(rx=0.12, rz=0.2, rt=32, lx=-0.08, lz=-0.24, lt=4)
# (when, what changes from the row before)
POSES = {
	"combo": [
		(0, READY),
		(0.2, dict(yaw=-48, lean=2, tilt=6, look=-6, x=0.08, z=0.05, y=-0.1, hx=0.03, hy=0.02, side=108, rise=22, gap=0.5, **WIDE)),
		(0.36, dict(yaw=-66, lean=-3, tilt=8, look=-10, x=0.11, z=0.07, y=-0.13, hx=0, hy=0.04, side=114, rise=28, mood="scowl")),
		(0.44, dict(yaw=-20, lean=8, tilt=2, look=0, x=0, z=-0.04, y=-0.13, hx=0.02, hy=-0.02, hz=-0.08, side=92, rise=10, gap=0.5, out=0.25, rp=-10)),
		(0.5, dict(yaw=40, lean=15, tilt=-5, look=4, x=-0.05, z=-0.1, y=-0.13, hx=-0.03, hy=-0.05, hz=-0.17, side=62, rise=6, gap=0.38, out=0.6, ry=0.07, rz=0.02, rp=-8)),  # 1: hauled round from his right, stepping into it
		(0.58, dict(yaw=80, lean=14, tilt=-8, look=16, x=-0.05, z=-0.13, y=-0.15, side=52, rise=8, out=0.68, ry=0, rz=-0.16, rp=0)),
		(0.76, dict(yaw=88, lean=11, look=18, y=-0.14, hy=-0.07, side=50, rise=4, out=0.65)),
		(0.92, dict(yaw=92, lean=12, tilt=-10, look=12, x=-0.06, y=-0.18, rise=-6, out=0.55)),
		(1.0, dict(yaw=48, lean=10, tilt=-3, look=4, x=-0.03, z=-0.1, y=-0.12, side=56, rise=2, out=0.6)),  # 2: and back the other way, rising
		(1.06, dict(yaw=-8, lean=3, tilt=4, look=0, x=0.03, z=-0.05, y=-0.09, hx=0.02, hy=0.02, hz=-0.08, side=86, rise=18, gap=0.5, out=0.4, ry=0.07, rz=0.05)),
		(1.14, dict(yaw=-52, lean=-4, tilt=9, look=-10, x=0.08, z=0.02, y=-0.08, hx=0.05, hy=0.07, hz=0, side=108, rise=34, gap=0.65, out=0.2, ry=0, rz=0.2)),
		(1.3, dict(yaw=-56, lean=-5, look=-9, y=-0.11, side=110, rise=36, out=0.12)),
		(1.52, dict(yaw=-34, lean=-11, tilt=3, look=-4, nod=-4, cock=-11, x=0.05, z=0.06, y=-0.2, hx=0.02, hy=0.14, hz=0.0, side=106, rise=50, gap=0.55)),  # coils
		(1.7, dict(yaw=-30, lean=-15, z=0.04, y=0.06, hx=0.0, hy=0.18, side=104, rise=58, out=0.15, ry=0.12, ly=0.16, rp=-22, lp=-10, lz=-0.2)),  # off his feet
		(1.8, dict(yaw=-14, lean=-4, tilt=1, look=0, nod=2, cock=-5, x=0.02, z=-0.06, y=0.07, hx=0.0, hy=0.1, hz=-0.1, side=74, rise=58, gap=0.42, out=0.3, ry=0.13, ly=0.14, lz=-0.28, rz=0.1)),
		(1.87, dict(yaw=8, lean=30, nod=8, cock=0, x=-0.02, z=-0.13, y=-0.17, hx=-0.03, hy=-0.18, hz=-0.17, side=50, rise=10, gap=0.38, out=0.5, ry=0, ly=0, rp=-26, lp=0, lz=-0.34)),  # 3: into the ground
		(1.91, dict(yaw=10, lean=34, nod=12, y=-0.23, rise=0, shut=0.7)),
		(2.0, dict(lean=31, nod=9, y=-0.19, shut=0)),
		(2.34, dict(lean=30, nod=6, y=-0.18)),
		(2.62, dict(yaw=-4, lean=15, nod=2, x=0, z=-0.06, y=-0.13, hx=0, hy=-0.02, hz=-0.04, side=80, rise=16, gap=0.6, out=0.1, rp=0, lz=-0.24)),
		(2.95, READY | dict(mood="neutral")),
		(3.2, {}),
	],
	"block": [
		(0, READY),
		(0.12, dict(yaw=4, lean=-2, y=-0.13, z=0.03, nod=8, hy=0.13, hz=-0.06, side=90, rise=6, mood="glare", **WIDE)),
		(0.42, dict(y=-0.14)),
		(0.47, dict(yaw=-6, lean=-15, z=0.15, y=-0.2, nod=14, cock=4, hy=0.1, hz=0.07, rise=-2, shut=1)),  # it lands
		(0.56, dict(lean=-11, z=0.17, y=-0.19, hz=0.03, shut=0.6)),
		(0.78, dict(yaw=2, lean=1, z=0.07, y=-0.14, nod=7, cock=0, hy=0.13, hz=-0.04, rise=6, shut=0)),
		(0.92, dict(lean=13, z=-0.07, y=-0.12, nod=5, hy=0.04, hz=-0.16, rise=8)),  # and shoves it off
		(1.02, dict(lean=12, z=-0.07)),
		(1.35, READY | dict(mood="neutral")),
		(1.55, {}),
	],
	"hit": [
		(0, READY),
		(0.06, dict(yaw=20, lean=-16, tilt=-9, look=20, nod=-13, cock=-13, x=-0.08, z=0.12, y=-0.1, hy=-0.05, side=84, rise=4, shut=1, mood="frown")),
		(0.13, dict(yaw=24, lean=-19, look=23, nod=-16, z=0.18, y=-0.12, ry=0.09, rz=0.24, rise=-2)),
		(0.24, dict(yaw=14, lean=-9, tilt=-5, look=12, nod=0, cock=-6, z=0.2, y=-0.18, ry=0, rz=0.36, rise=4, shut=0.6)),
		(0.4, dict(yaw=2, lean=5, tilt=-1, look=3, nod=9, cock=0, z=0.14, y=-0.17, hy=-0.02, side=90, rise=14, shut=0)),
		(0.55, dict(mood="scowl", lean=9, nod=5, z=0.07, ry=0.07, rz=0.26, y=-0.12)),
		(0.75, READY | dict(mood="scowl")),
		(1.0, dict(mood="neutral")),
	],
	"death": [
		(0, READY),
		(0.07, dict(yaw=14, lean=-14, look=14, nod=-12, cock=-8, z=0.12, y=-0.1, rise=6, shut=1, mood="frown")),
		(0.3, dict(yaw=4, lean=-4, look=4, nod=6, cock=6, z=0.2, y=-0.14, rz=0.34, shut=0.45, rise=8)),
		(0.62, dict(yaw=-6, lean=12, tilt=5, look=-6, nod=18, cock=9, x=0.06, z=0.12, y=-0.2, shut=0.6, hy=-0.08)),  # sways
		(0.95, dict(yaw=2, lean=-6, tilt=-4, look=6, nod=2, cock=-9, x=-0.05, z=0.24, y=-0.2, shut=0.7)),
		(1.2, dict(lean=-24, tilt=0, look=2, nod=-14, cock=-4, x=0, z=0.36, y=-0.34, rise=12, rz=0.1, rp=28, lp=24, lz=-0.2, rt=16, lt=16)),
		(1.36, dict(lean=-44, nod=-34, z=0.5, y=-0.42, hy=0.02, rise=16, rz=0.0, lz=-0.1, rp=50, lp=46)),  # sits down hard
		(1.52, dict(lean=-79, nod=-70, z=0.55, y=-0.47, hz=-0.05, ry=0.12, ly=0.16, rp=74, lp=78, rz=-0.02, lz=-0.06, rt=22, lt=22)),
		(1.58, dict(lean=-81, nod=-74, hz=0.02, ry=0.2, ly=0.24, shut=1)),
		(1.72, dict(lean=-78, nod=-68, ry=0.08, ly=0.08, hz=-0.02)),
		(1.86, dict(lean=-81, nod=-73, ry=0, ly=0, rp=64, lp=64, rt=34, lt=34, hz=0.03, cock=-7, side=102, rise=8)),
		(2.05, dict(cock=-12, look=8, side=106, rise=0)),
		(2.6, {}),
	],
}
CYCLES = {"idle": (idle, 4), "walk": (walk, 1.0), "run": (run, 0.54)}
AGAIN = {"idle": 2, "walk": 6, "run": 10, "combo": 2, "block": 2, "hit": 3, "death": 1}


def keyed(rows):  # a pose at any time: through every row, never past one (Fritsch and Carlson's)
	full, last = [], {"mood": "neutral"}
	for t, changes in rows:
		last = last | changes
		full.append((t, last))
	times = [t for t, _ in full]

	def slopes(ys):
		d = [(b - a) / (u - s) for a, b, s, u in zip(ys, ys[1:], times, times[1:])]
		return [0] + [0 if a * b <= 0 else 2 * a * b / (a + b) for a, b in zip(d, d[1:])] + [0]
	curves = {k: (ys, slopes(ys)) for k in REST for ys in [[p[k] for _, p in full]]}

	def at(t):
		i = max(0, min(len(times) - 2, sum(s <= t for s in times) - 1))
		h = times[i + 1] - times[i]
		k = min(1, (t - times[i]) / h)
		out = {n: ys[i] * (1 + 2 * k) * (1 - k) ** 2 + m[i] * h * k * (1 - k) ** 2 + ys[i + 1] * k * k * (3 - 2 * k) + m[i + 1] * h * k * k * (k - 1) for n, (ys, m) in curves.items()}
		return out | {"mood": full[i][1]["mood"]}
	return at, times[-1]


rot = lambda degrees, axis: Matrix.Rotation(math.radians(degrees), 4, axis)
about = lambda at, m: Matrix.Translation(at) @ m @ Matrix.Translation(-at)


def frame(x, y):
	x = x.normalized()
	y = (y - x * x.dot(y)).normalized()
	return Matrix((x, y, x.cross(y))).transposed().to_4x4()


def bend(a, b, long, short, pole):  # where the joint between a and b goes, toward the pole; b, if it's in reach; and how far out of reach it was
	to = b - a
	far = min(to.length, (long + short) * 0.999)
	way = to.normalized()
	along = (long ** 2 - short ** 2 + far ** 2) / (2 * far)
	return a + way * along + (pole - way * pole.dot(way)).normalized() * math.sqrt(max(0, long ** 2 - along ** 2)), a + way * far, to.length - far


class Lag:  # a point on a spring: what hangs from him comes after him
	def __init__(self, rate, damp):
		self.k, self.c, self.at, self.v = (rate * math.tau) ** 2, 2 * damp * rate * math.tau, None, V((0, 0, 0))

	def follow(self, to):
		if self.at is None:
			self.at = to.copy()
		for _ in range(8):
			self.v += ((to - self.at) * self.k - self.v * self.c) / (FPS * 8)
			self.at += self.v / (FPS * 8)
		return self.at


class Mauler:
	NECK, SOLE, EAR = V((0, 1.87, 0.02)), (-0.62, 0.2), 1.5  # his toes and heel, ahead of and behind his ankle; how long his ears are

	def __init__(self, mouse):
		path = os.path.join(mouse.OUT, mouse.NAME + ".rbxmx")
		held, bare = walkrig.Rig(path, mouse.HOLDING, mouse.OUT), walkrig.Rig(path, None, mouse.OUT)
		body = bare.body["cf"]
		self.body, self.parts = body, held.parts
		loose = {}
		for p in bare.parts:
			loose.setdefault((p["name"].removeprefix("Weapon"), p["cf"].translation.x > 0, p.get("mesh")), p)
		self.legs, self.arms = {}, {}
		for c in bare.limbs:
			s = "r" if c["pivot"].x > 0 else "l"
			(self.legs if c["kind"] == "leg" else self.arms)[s] = [body @ c[k] for k in ("pivot", "elbow", "tip")]
		self.palms = {}
		for p in self.parts:
			p["base"] = p["cf"]
			p["s"] = "r" if p["cf"].translation.x > 0 else "l"
			if p["name"] == "Hand":
				self.palms[p["s"]] = p["cf"].translation.copy()
			if p["name"] == "Weapon":
				p["does"] = "mace"
			elif p["name"] == "Hand":
				p["does"] = "hand"
			elif "limb" in p and p["limb"]["kind"] == "leg":
				p["does"] = {"upper": "thigh", "lower": "shin", "end": "foot"}[p["on"]]
			elif "limb" in p:
				p["does"] = "arm" if p["on"] == "upper" else "fore"
				p["base"] = loose[p["name"].removeprefix("Weapon"), p["s"] == "r", p.get("mesh")]["cf"]
			else:
				p["does"] = p["name"] if p["name"] in ("Ear", "EarInner") else p["on"]
		for s, (shoulder, elbow, tip) in self.arms.items():
			p = next(p for p in bare.parts if p["name"] == "Hand" and (p["cf"].translation.x > 0) == (s == "r"))
			self.arms[s] = shoulder, elbow, p["cf"].translation.copy()
		self.fores = {}  # which way each forearm points as he holds it, for its fist
		for c in held.limbs:
			if c["kind"] != "leg":
				s = "r" if c["pivot"].x > 0 else "l"
				self.fores[s] = self.palms[s] - body @ c["elbow"]
		self.aim = (self.palms["r"] - self.palms["l"]).normalized()
		self.hips = (self.legs["r"][0] + self.legs["l"][0]) / 2
		self.neck = self.NECK
		self.ends, self.clear = [self.palms["r"] + self.aim * 0.98], 0.38  # his mace's ball, and how high it stays
		self.up = V((0, 1, 0))  # which way of it is up, at no spin
		self.cape = body @ next(p for p in self.parts if p["name"] == "WingRoot")["rest"].translation
		self.ears = {p["s"]: p["cf"].translation - V((0, p["size"].y * 0.42, 0)) for p in self.parts if p["name"] == "Ear"}
		self.start()

	def start(self):
		self.lags = {"cape": Lag(1.7, 0.42), "r": Lag(3.3, 0.24), "l": Lag(3.0, 0.24)}

	def pose(self, k, check):
		trunk = Matrix.Translation(V((k["x"], k["y"], k["z"]))) @ about(self.hips, rot(k["yaw"], "Y") @ rot(-k["lean"], "X") @ rot(-k["tilt"], "Z"))
		pelvis = trunk @ about(self.hips, rot(-0.45 * k["yaw"], "Y"))  # his waist takes some of the turn
		neck = trunk @ self.neck
		head = Matrix.Translation(neck) @ rot(k["look"], "Y") @ rot(-k["nod"], "X") @ rot(-k["cock"], "Z") @ Matrix.Translation(-self.neck)
		m = {"body": trunk, "tail": trunk, "head": head}
		# his mace, and both fists on it
		a, rise = math.radians(k["side"]), k["rise"]
		held = trunk @ (self.palms["r"] + V((k["hx"], k["hy"], k["hz"])))
		while True:
			b = math.radians(rise)
			aim_ = V((math.cos(b) * math.sin(a), math.sin(b), -math.cos(b) * math.cos(a)))
			aim = trunk.to_3x3() @ aim_
			right = self.within(trunk, held, aim * k["gap"])
			turned = trunk.to_3x3().to_4x4() @ frame(aim_, V((0, 1, 0)) if abs(aim_.y) < 0.98 else V((0, 0, 1))) @ rot(k["spin"], "X") @ frame(self.aim, self.up).transposed()
			m["mace"] = Matrix.Translation(right + aim * k["out"]) @ turned @ Matrix.Translation(-self.palms["r"])
			if min((m["mace"] @ v).y for v in self.ends) > self.clear or rise > k["rise"] + 60:  # it stops at the ground
				break
			rise += 0.25
		palms = {"r": right, "l": right - aim * k["gap"]}
		for s, (shoulder, elbow, palm) in self.arms.items():
			sign = 1 if s == "r" else -1
			at = trunk @ shoulder
			joint, end, over = bend(at, palms[s], (elbow - shoulder).length, (palm - elbow).length, trunk.to_3x3() @ V((sign, 0.1, 0.25)))
			check("fist off the handle", over)
			square = trunk.to_3x3().inverted()
			up, low = square @ (joint - at), square @ (end - joint)
			m["arm" + s] = Matrix.Translation(at) @ trunk.to_3x3().to_4x4() @ (elbow - shoulder).rotation_difference(up).to_matrix().to_4x4() @ Matrix.Translation(-shoulder)
			m["fore" + s] = Matrix.Translation(joint) @ trunk.to_3x3().to_4x4() @ (palm - elbow).rotation_difference(low).to_matrix().to_4x4() @ Matrix.Translation(-elbow)
			m["hand" + s] = Matrix.Translation(palms[s]) @ frame(aim, end - joint) @ frame(self.aim, self.fores[s]).transposed() @ Matrix.Translation(-self.palms[s])
		# his feet, then his legs to them
		for s, (hip, knee, ankle) in self.legs.items():
			sign = 1 if s == "r" else -1
			foot = rot(-sign * k[s + "t"], "Y") @ rot(k[s + "p"], "X")
			low = min((foot @ v).y for v in (V((0, -ankle.y, self.SOLE[0])), V((0, -ankle.y, self.SOLE[1]))))
			to = V((ankle.x + k[s + "x"], k[s + "y"] - low, ankle.z + k[s + "z"]))
			at = pelvis @ hip
			ahead = rot(k["yaw"] * 0.4 - sign * k[s + "t"], "Y") @ V((0, 0.15 if k["lean"] > -40 else 1, -1))
			joint, end, over = bend(at, to, (knee - hip).length, (ankle - knee).length, ahead)
			check("foot off its spot", over)
			for n, a_, b_, c, d in (("thigh", hip, knee, at, joint), ("shin", knee, ankle, joint, end)):
				m[n + s] = Matrix.Translation(c) @ frame(d - c, ahead) @ frame(b_ - a_, V((0, 0, -1))).transposed() @ Matrix.Translation(-a_)
			m["foot" + s] = Matrix.Translation(end) @ foot @ Matrix.Translation(-ankle)
		# what hangs from him
		hem = self.cape + V((0, -1.4, 0.45))
		root, hung = trunk @ self.cape, trunk.to_3x3() @ (hem - self.cape)
		down = hung.lerp(V((0, -hung.length, 0)), 0.55 if k["lean"] < 40 else 0.2)
		blown = trunk.inverted().to_3x3() @ (self.lags["cape"].follow(root + down.normalized() * hung.length) - root)
		back = math.degrees(math.atan2(blown.z, -blown.y) - math.atan2(0.45, 1.4))
		m["wing"] = trunk @ about(self.cape, rot(max(-2, min(50, back)), "X").inverted() @ rot(max(-14, min(14, math.degrees(math.atan2(blown.x, 1.45)))), "Z"))
		for s, base in self.ears.items():
			tip = base + V((0, self.EAR, 0))
			at = head @ base
			lagged = head.inverted().to_3x3() @ (self.lags[s].follow(head @ tip) - at)
			q = V((0, 1, 0)).rotation_difference(lagged)
			if q.angle > math.radians(32):
				q = V((0, 1, 0)).rotation_difference(lagged).slerp(Matrix().to_quaternion(), 1 - math.radians(32) / q.angle)
			m["Ear" + s] = m["EarInner" + s] = head @ about(base, q.to_matrix().to_4x4())
		for p in self.parts:
			p["by"] = m.get(p["does"]) or m[p["does"] + p["s"]]
			p["now"] = p["by"] @ p["base"]
		return self.clashes(k, check, trunk, head, palms, right, aim)

	def within(self, trunk, right, apart):  # his right fist, somewhere both his arms can reach
		return right

	def clashes(self, k, check, trunk, head, palms, right, aim):  # does anything go through anything?
		ball = next(p for p in self.parts if p["name"] == "Weapon" and p["size"].y > 1)["now"].translation
		inside = lambda v, by, at, r: (1 - V([(a - b) / c for a, b, c in zip(by.inverted() @ v, at, r)]).length) * min(r)
		skull, chest = (head, V((0, 2.6, 0)), V((0.77, 0.74, 0.68))), (trunk, V((0, 1.35, -0.02)), V((0.6, 0.72, 0.48)))
		check("mace in the ground", 0.36 - ball.y)
		check("left fist past the end of the handle", k["gap"] + k["out"] - 1.27)
		check("mace in his head", inside(ball, skull[0], skull[1], skull[2] + V((0.38,) * 3)))
		for s in "rl":
			check("fist in his head", inside(palms[s], *skull) + 0.1)
			check("fist in his chest", inside(palms[s], *chest) + 0.05)
		for i in range(16):
			at = right + aim * (k["out"] + 0.5 - i * 0.12)
			check("handle in his head", inside(at, *skull))
			check("handle in his chest", inside(at, *chest))
			check("handle in the ground", 0.1 - at.y)
		return ball


GROUPS = ("body", "head", "wing", "earr", "earl", "mace", "armr", "arml", "forer", "forel", "handr", "handl", "thighr", "thighl", "shinr", "shinl", "footr", "footl")  # Clips.luau's
# the combo's three blows apart, for the game, each from the way he stands and back to it: clip, from (already in the combo: chain), wound up, lands, over
VIEW = 6.2, 2.15  # how much the camera sees, and what height it looks at
STRIKES = (("fore", 0, 0.2, 0.36, 0.47, 1.35), ("back", 0, 0.45, 0.5, 0.61, 1.3), ("slam", 0, 0.2, 0.6, 0.79, 1.75))


def blows():
	at, rows = {}, {}
	for t, changes in POSES["combo"]:  # each row whole
		at = at | changes
		rows[t] = at
	some = lambda a, b, by: [(round(t + by, 3), r) for t, r in rows.items() if a <= t <= b]
	across = READY | dict(yaw=35, lean=11, y=-0.13, hy=-0.03, hz=-0.12, side=72, rise=8, gap=0.48, out=0.35)  # between his left and the way he stands
	return {
		"fore": some(0, 0.76, 0) + [(1.05, across), (1.35, READY)],
		"back": [(0, READY), (0.25, across)] + some(0.92, 1.3, -0.42) + [(1.3, READY)],
		"slam": [(0, READY)] + some(1.3, 2.95, -1.1),
	}


GAME = "RabbitMauler", "Rabbit Mace", "mauler-refit", Matrix()  # its file in Poses, the weapon, how it's built, and how the game's mesh of the weapon lies on the rig's


def bake(mouse):  # for the game: where each group's main part is, frame by frame, from the Body at rest
	him, home = Mauler(mouse), None
	mains = {}
	for p in him.parts:
		n = {"tail": "body"}.get(p["does"], p["does"]).lower()
		n = n if n in GROUPS else n + p["s"]
		if n in GROUPS and p["name"] in ("Body", "Head", "Cloak", "Ear", "Weapon", "WeaponArm", "Arm", "WeaponForearm", "Forearm", "Hand", "Leg", "Shin", "Foot") and (n not in mains or p["size"].length > mains[n]["size"].length):
			mains[n] = p
	mains.setdefault("wing", mains["body"])  # no cloak
	assert set(mains) == set(GROUPS), set(GROUPS) - set(mains)
	file, weapon, built, lies = GAME
	home, poses = him.body.inverted(), POSES | blows()
	worst = {}
	lines = []
	for name, fps in (("idle", 10), ("walk", 30), ("run", 30), ("fore", 30), ("back", 30), ("slam", 30), ("block", 30)):
		loops = name in CYCLES
		if loops:
			cycle, long = CYCLES[name]
			at = lambda t: cycle((t / long) % 1)
		else:
			at, long = keyed(poses[name])
		him.start()
		n = round(long * FPS)

		def check(what, by):
			if by > worst.get((name, what), 0.02):
				worst[name, what] = round(by, 3)
		for f in range(-n * 3 if loops else -FPS, 0):
			him.pose(at(f / FPS if loops else 0), lambda *_: None)
		rows = []
		for f in range(n):
			him.pose(at(f / FPS), check)
			if f % (FPS // fps) or name == "block" and f != 12:  # (the block's just held)
				continue
			row = []
			for g in GROUPS:
				where, turn, _ = (home @ mains[g]["now"] @ (lies if g == "mace" else Matrix())).decompose()
				axis, angle = turn.to_axis_angle()
				angle = (angle + math.pi) % math.tau - math.pi
				row += [round(v * 1000) for v in (*where, *(axis * angle))]
			rows.append("{" + ",".join(map(str, row)) + "},")
		lines += [f"\t\t{name} = {{ fps = {fps}, loops = {str(loops).lower()}, frames = {{", *rows, "\t\t} },"]
	strikes = " ".join("{ clip = \"%s\", from = %g, chain = %g, wound = %g, hit = %g, to = %g }," % s for s in STRIKES)
	path = os.path.join(walkrig.ROOT, "src", "shared", "Poses", file + ".luau")
	with open(path, "w", encoding="utf8", newline="\n") as f:
		f.write("-- Made by tools/mauler_anims.py (build-rabbits.py -- " + built + " anims bake); played by Clips.luau. Don't edit.\n"
			+ f"return {{\n\theight = {mains['body']['size'].y:.4f},\n\tweapon = \"{weapon}\",\n\tstrikes = {{ {strikes} }},\n\tclips = {{\n" + "\n".join(lines) + "\n\t},\n}\n")
	assert os.path.getsize(path) < 199000, "Studio takes no script over 200,000 characters"
	print("BAKED", os.path.getsize(path), "bytes; wrong by:", worst or "nothing")


def film(mouse, names):
	walkrig.mesh_files = lambda: {f"rbxassetid://{i + 1}": os.path.join(mouse.OUT, "meshes", n + ".obj") for i, n in enumerate(mouse.MESH_IDS)} | {mouse.bugparts.SHARED_IDS["Ball"]: os.path.join(walkrig.MODELS, "ant-major", "meshes", "Ball.obj")}
	if names == ["bake"]:
		return bake(mouse)
	scene = bpy.context.scene
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight, sh.show_backface_culling, sh.show_shadows, sh.shadow_intensity = "STUDIO", "TEXTURE" if mouse.PICTURE else "OBJECT", True, "BOTH", False, not mouse.BOTH, True, 0.35
	scene.display.light_direction = (-0.35, 0.45, 0.82)
	scene.display.render_aa = "8"
	scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.9
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.clip_end, cam.data.ortho_scale = "ORTHO", 2000, VIEW[0]
	scene.collection.objects.link(cam)
	scene.camera = cam
	scene.render.resolution_x = scene.render.resolution_y = 600
	world = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
	bpy.ops.mesh.primitive_plane_add(size=900)
	bpy.context.object.color = (1, 1, 0.96, 1)
	him = Mauler(mouse)
	for p in him.parts:
		verts, faces = walkrig.load_obj(p["mesh"])
		me = bpy.data.meshes.new(p["name"])
		me.from_pydata(verts, [], faces)
		me.transform(Matrix.Diagonal((*p["size"], 1)))
		me.shade_smooth()
		me.set_sharp_from_angle(angle=math.radians(40))
		p["ob"] = bpy.data.objects.new(p["name"], me)
		p["ob"].color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1)
		mouse.clothe(p["ob"], p)
		scene.collection.objects.link(p["ob"])
	moods, out = mouse.moods_of()[0], os.path.join(mouse.OUT, "anims")
	os.makedirs(out, exist_ok=True)
	views = [math.pi / 5, math.pi / 2] if "back" not in names else [math.pi, -math.pi / 3]
	for name in names:
		if name == "back":
			continue
		if name in CYCLES:
			cycle, long = CYCLES[name]
			at = lambda t: {"mood": "neutral"} | cycle((t / long) % 1)
		else:
			at, long = keyed(POSES[name])
		n, worst, now = round(long * FPS), {}, 0

		def check(what, by):
			if by > worst.get(what, (0.02,))[0]:
				worst[what] = round(by, 3), round(now, 2)
		him.start()
		for f in range(-n * 3 if name in CYCLES else -FPS, 0):  # what hangs from him has settled
			him.pose(at(f / FPS if name in CYCLES else 0), lambda *_: None)
		folder = os.path.join(bpy.app.tempdir, name)
		os.makedirs(folder, exist_ok=True)
		face, low = moods["neutral"], 9
		for f in range(n):
			now = f / FPS
			k = at(now)
			low = min(low, him.pose(k, check).y)
			face = {i: v + (moods[k["mood"]][i] - v) * 0.3 for i, v in face.items()}
			for p in him.parts:
				p["ob"].matrix_world = world @ p["now"]
				if "roll" in p:
					p["ob"].hide_render, on = mouse.emote(p, him.parts, face, max(0, min(1, k["shut"])))
					p["ob"].matrix_world = world @ p["by"] @ him.body @ on
			for i, yaw in enumerate(views):
				cam.matrix_world = Matrix.Translation((0, {"death": -1.0, "combo": 0.25}.get(name, 0), VIEW[1])) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Rotation(math.radians(-7), 4, "X") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
				scene.render.filepath = os.path.join(folder, f"{i}-{f:03}.png")
				bpy.ops.render.render(write_still=True)
		print("ANIM", name, n, "frames; lowest the mace gets", round(low, 2), "; wrong by, at:", worst or "nothing")
		reel = os.path.join(out, name + ("-back" if "back" in names else "") + ".mp4")
		each = [x for i in range(2) for x in ("-framerate", str(FPS), "-i", os.path.join(folder, f"{i}-%03d.png"))]
		subprocess.run(["ffmpeg", "-v", "error", "-y", *each, "-filter_complex", f"[0][1]hstack,loop={AGAIN[name] - 1}:{n}:0,format=yuv420p", "-crf", "16", reel], check=True)
