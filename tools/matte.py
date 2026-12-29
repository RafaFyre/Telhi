# What the characters' and their weapons' parts are made of, so they don't shine: SmoothPlastic and Metal reflect the sky. The builders of src/shared/Models/Bugs and Heroes use it.
WET = {"Eye", "Main Eye", "Secondary Eye", "Pupil", "Main Pupil", "Secondary Pupil", "Mouth", "Dark", "Gums", "Teeth", "Tongue"}  # these keep SmoothPlastic: wet
CLOTH = {"Fur", "Stripe", "Mane", "Banner", "Cloak", "Wing"}
FUR = {(240, 200, 40), (58, 40, 24), (220, 175, 36), (172, 173, 178), (238, 230, 215), (170, 118, 72), (107, 107, 115)}  # the bees' yellow and brown, the Axe Mouse's, the Axe Rat's, the three rabbits'
ROUGH = "rbxassetid://9466554186"  # Roblox's own roughness map of Concrete


def of(name, color):  # the Material token of a part
	return 272 if name in WET else 1312 if name in CLOTH or tuple(color) in FUR else 816


def paint(picture):  # goes in a painted MeshPart: its Material may not count there, so a roughness map takes the shine off
	return ('<Item class="SurfaceAppearance"><Properties><string name="Name">SurfaceAppearance</string>'
		f'<Content name="ColorMap"><url>{picture}</url></Content><Content name="RoughnessMap"><url>{ROUGH}</url></Content></Properties></Item>')
