# What the characters' and their weapons' parts are made of, so they don't shine: SmoothPlastic and Metal reflect the sky. The builders of src/shared/Models/Bugs and Heroes use it.
WET = {"Eye", "Main Eye", "Secondary Eye", "Pupil", "Main Pupil", "Secondary Pupil", "Mouth", "Dark", "Gums", "Teeth", "Tongue"}  # these keep SmoothPlastic: wet
CLOTH = {"Fur", "Stripe", "Mane", "Banner", "Cloak", "Wing"}
EXACT = {(240, 200, 40), (58, 40, 24), (105, 195, 255), (220, 230, 255), (45, 135, 215), (220, 175, 36), (61, 22, 13), (173, 174, 179)}  # the bees' yellow and brown fur, their wings and veins; the Axe Mouse's fur and cloak; the Axe Rat's eyelids: Fabric's dark weave (Concrete's, on the lids) dulled them, so they get plain() instead
FUR = {(172, 173, 178), (238, 230, 215), (170, 118, 72), (107, 107, 115)}  # the Axe Rat's, the three rabbits'
ROUGH = "rbxassetid://9466554186"  # Roblox's own roughness map of Concrete


def of(name, color):  # the Material token of a part
	return 272 if name in WET or tuple(color) in EXACT else 1312 if name in CLOTH or tuple(color) in FUR else 816


def plain(color):  # goes in an unpainted MeshPart: one of EXACT shows its exact Color, and a roughness map alone takes the shine off
	return ('<Item class="SurfaceAppearance"><Properties><string name="Name">SurfaceAppearance</string>'
		f'<Content name="RoughnessMap"><url>{ROUGH}</url></Content></Properties></Item>') if tuple(color) in EXACT else ""


def paint(picture):  # goes in a painted MeshPart: its Material may not count there, so a roughness map takes the shine off
	return ('<Item class="SurfaceAppearance"><Properties><string name="Name">SurfaceAppearance</string>'
		f'<Content name="ColorMap"><url>{picture}</url></Content><Content name="RoughnessMap"><url>{ROUGH}</url></Content></Properties></Item>')
