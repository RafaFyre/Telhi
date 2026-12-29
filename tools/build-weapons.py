# The melee weapons' game models (src/shared/Models/Bugs/Weapons.rbxmx), from what tools/export-weapons.py exported and Rafa uploaded. Gear.luau holds each by its name.
# Usage: python tools/build-weapons.py     (any Python 3; it needs no Blender)
# The IDs come from assets/models/big-bugs-upload/ids.txt, a line each: BB_weapon_Fork = rbxassetid://123.
# BB_weapon_Colors is the picture they share: its Image ID, not its Decal's (that one shows grey). Without it they're all plain iron.
import json, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import matte

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UPLOAD = os.path.join(ROOT, "assets", "models", "big-bugs-upload")
IRON, STORM = (58, 60, 64), (90, 220, 255)
NEON = 288
with open(os.path.join(UPLOAD, "ids.txt"), encoding="utf8") as f:
	ids = dict(l.strip().split(" = ") for l in f if " = " in l)
with open(os.path.join(UPLOAD, "weapons", "places.json"), encoding="utf8") as f:
	places = json.load(f)
picture = ids.get("BB_weapon_Colors")


GAME_NAMES = {"Heavy MG": "Minigun"}  # (the Pillbug's Heavy MG is still the autocannon he was drawn with; this one is on the Dragonfly Gunship)


def mesh_part(name):  # named Weapon: BugAnim carries it with the arm
	xyz = lambda v: "".join(f"<{t}>{a:.5f}</{t}>" for t, a in zip("XYZ", v))
	turn = "".join(f"<R{i}{j}>{int(i == j)}</R{i}{j}>" for i in range(3) for j in range(3))
	glow, size = name.endswith(" Glow"), xyz(places[name]["size"])
	r, g, b = STORM if glow else IRON
	painted = picture and not glow
	return ('<Item class="MeshPart"><Properties><string name="Name">Weapon</string>'
		'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{xyz(places[name]["middle"])}{turn}</CoordinateFrame><Color3uint8 name="Color3uint8">{255 << 24 | r << 16 | g << 8 | b}</Color3uint8>'
		f'<token name="Material">{NEON if glow else matte.of("Weapon", ())}</token><Content name="MeshId"><url>{ids["BB_weapon_" + name.replace(" ", "_")]}</url></Content>'
		+ (f'<Content name="TextureID"><url>{picture}</url></Content>' if painted else "")
		+ f'<Vector3 name="InitialSize">{size}</Vector3><Vector3 name="size">{size}</Vector3></Properties>{matte.paint(picture) if painted else ""}</Item>')


names = [n for n in places if not n.endswith(" Glow") and "BB_weapon_" + n.replace(" ", "_") in ids]  # (the Scythe waits for its upload)
with open(os.path.join(ROOT, "src", "shared", "Models", "Bugs", "Weapons.rbxmx"), "w", encoding="utf8", newline="\n") as f:
	f.write('<roblox version="4">\n<Item class="Model"><Properties><string name="Name">Weapons</string></Properties>\n' + "".join(
		f'<Item class="Model"><Properties><string name="Name">{GAME_NAMES.get(n, n)}</string></Properties>{"".join(mesh_part(m) for m in (n, n + " Glow") if m in places)}</Item>\n' for n in names) + "</Item>\n</roblox>\n")
print("WEAPONS in the game's file:", len(names), "" if picture else "- all plain iron till BB_weapon_Colors, the picture's Image ID, is in ids.txt")
