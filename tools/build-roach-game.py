# The Roach's game model: runs build-roach.py as it stands and writes src/shared/Models/Bugs/Roach.rbxmx.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-roach-game.py
# In the game its arms are the Beetle's and the Major's, in one piece: run node tools/finish-bugs.mjs after this script
# shortcut: until build-roach.py's MESH_IDS are filled, its body is two plain eggs and its antennae are sticks; upload the two meshes
# (assets/models/big-bugs-upload/roach-stickbug-pillbug/BB_roach_*.obj), fill them in and run this again for the real shape.
import math, os, runpy, sys
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bugparts
from mathutils import Matrix, Vector as V

BUGS = os.path.join(os.path.dirname(HERE), "src", "shared", "Models", "Bugs")


LONG, SLIM = 1.03, 0.97  # how much longer than its rings an egg is, as its ends are narrow, and how much thinner: no more, or it sticks out of his uniform


def standins(roach):  # roach: build-roach.py's own numbers
	one = lambda name: next(p for p in bugparts.parts if p["name"] == name)
	body, head, antennae = one("Body"), one("Head"), one("Antenna")

	def egg(first, last):  # an egg over those of its rings: where, and its size
		spines = [sum(roach["ring"](u), V((0, 0, 0))) / roach["AROUND"] for u in (first, last)]
		way = (spines[0] - spines[1]).normalized()
		turn = Matrix.Rotation(math.atan2(way.z, way.y), 4, "X")
		points = [turn.inverted() @ p for u in range(first, last + 1) for p in roach["ring"](u)]
		low, high = (V([f(p[i] for p in points) for i in range(3)]) for f in (min, max))
		size = high - low
		return turn @ Matrix.Translation((low + high) / 2), V((size.x, size.y * LONG, size.z)) * SLIM

	body["piece"] = "Round"
	body["cf"], body["size"] = egg(0, roach["PINCH"])
	abdomen = bugparts.ball("Abdomen", (0, 0, 0), 1, roach["SKIN"], piece="Round")
	abdomen["cf"], abdomen["size"] = egg(roach["PINCH"], len(roach["RINGS"]) - 1)
	head["kids"] = [k for k in head["kids"] if k is not antennae]
	for s in (1, -1):
		bends = [V((s * x, y, z)) for x, y, z in roach["FEELER"]]
		for i, (a, b) in enumerate(zip(bends, bends[1:])):
			bugparts.stick("Antenna", a, b, 0.13 - 0.025 * i, roach["BLACK"], head)


def save(name, counts, tall, ids, gait, gear=()):
	ids = bugparts.SHARED_IDS | ids
	if not all(ids.values()):
		print("stand-ins for", [k for k, v in ids.items() if not v])
		standins(sys._getframe(1).f_globals)
	bugparts.rbxmx(BUGS, name, {k: v for k, v in ids.items() if v}, gait)
	print("built the Roach ->", BUGS)


bugparts.save = save
runpy.run_path(os.path.join(HERE, "build-roach.py"), run_name="__main__")
