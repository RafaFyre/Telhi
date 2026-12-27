# Gives each .obj its file's name inside too, as object and as group. Blender writes no group, and Roblox then lists the uploaded mesh as "default".
# Usage: from obj_names import named; named(path) after an export. Or: python tools/obj_names.py <folder or .obj> ...
import os, sys


def named(path):
	name = os.path.splitext(os.path.basename(path))[0].replace(" ", "_")
	with open(path, encoding="utf8") as f:
		lines = [l for l in f if not l.startswith(("o ", "g "))]
	start = next(i for i, l in enumerate(lines) if l.startswith("v "))
	faces = next(i for i, l in enumerate(lines) if l.startswith(("s ", "f ", "usemtl ")))
	lines[faces:faces] = [f"g {name}\n"]
	lines[start:start] = [f"o {name}\n"]
	with open(path, "w", encoding="utf8", newline="\n") as f:
		f.writelines(lines)


if __name__ == "__main__":
	for at in sys.argv[1:]:
		files = [os.path.join(at, n) for n in os.listdir(at) if n.endswith(".obj")] if os.path.isdir(at) else [at]
		for file in files:
			named(file)
		print(len(files), "named in", at)
