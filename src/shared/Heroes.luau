-- Hero roster. shortcut: 7 placeholder heroes with placeholder models; swap in the real 39-hero roster and art once we have them.
local Config = require(script.Parent.Config)
local Keywords = require(script.Parent.Keywords)
local Progression = require(script.Parent.Progression)
local Gear = require(script.Parent.Gear)
local Units = require(script.Parent.Units)
local SpiderLord = require(script.Parent.SpiderLord)

local Heroes = {}

-- Sword swing sounds (hero_beetle_attack1-4), for your own strike (Hero.client) and every other hero's (BugAnim).
Heroes.SWING_SOUNDS = {
	"rbxassetid://84547714256802",
	"rbxassetid://104157822101044",
	"rbxassetid://134508787267546",
	"rbxassetid://137037290547602",
}

-- Voice lines (Sounds/Bug Heroes cuts): attack plays with each swing, idle every so often while standing (BugAnim).
local function ids(...: number): { string }
	local t = {}
	for i, id in { ... } do
		t[i] = "rbxassetid://" .. id
	end
	return t
end
local BEETLE_VOICE = {
	attack = ids(104806617441414, 95126814619602, 111432845710623, 81378861694594, 79790180689371, 111321562633955), -- beetle_voice_attack1-7 (6 left out: moderated, "not approved")
	idle = ids(120984719363854, 117775629087804, 119421701673280), -- beetle_voice_select_1-3
}
local ANT_VOICE = {
	idle = ids(118956015203251, 89905231433754, 115483894168757, 103416850777449, 98044131908841), -- ant_voice_select_1-5
}

-- Seconds until a standing hero's next idle line: 5 to 14, most often near 9 (triangular). r is uniform in [0, 1).
function Heroes.idleDelay(r: number): number
	local lo, peak, hi = 5, 9, 14
	local cut = (peak - lo) / (hi - lo)
	return if r < cut then lo + math.sqrt(r * (hi - lo) * (peak - lo)) else hi - math.sqrt((1 - r) * (hi - lo) * (hi - peak))
end
assert(Heroes.idleDelay(0) == 5 and math.abs(Heroes.idleDelay(4 / 9) - 9) < 1e-9 and Heroes.idleDelay(0.999999) < 14)

-- tier: "free" (from first launch) or "grind": bought for `price` Coin (Progression.luau) once the player has `bxp` Prestige.
	-- legendary: may leap off the bird into a tier 9 Fungal Incursion (Incursion.luau).
-- A hero has no damage: it brings skills, health, armor and walking speed (by its size, Heroes.SPEED, or its own `speed`), and its weapons hit for their own (Gear.stats).
-- arsenal: what it fights with, by category (names in Gear.classes), where its `weapons` don't say: a weapon that's part of
-- the model, bare hands, a gun that isn't an ordinary one. A category with nothing in it is the issued Sword or Pistol.
-- wields: the weapons it may be given besides (docs/hero-weapons.md), by class or by kind of gun (Heroes.canWield).
-- sway: running, radians the body turns with the arms (twist) and rocks side to side (roll); BugAnim.
Heroes.list = {
	{
		id = "kett", name = "Kett", title = "Beetle Guard", tier = "free",
		keywords = { "Insect", "Large", "Armored" },
		arsenal = { Melee = "Branch", Ranged = "Hand Cannon" },
		wields = { Melee = { "Heavy", "Super Heavy" }, Ranged = { "Light" } },
		hp = 160, lightArmor = 3, heavyArmor = 1, mass = 12,
		voice = BEETLE_VOICE, -- his model and swing are built by tools/build-kett.py
		-- Keyframed attack (PoseSwing): seconds into the swing at which it reaches each pose of Poses/Kett.luau. The
		-- branch is the hitbox, from mid to finish; it holds the end until hold and is back in idle by back.
		poses = { name = "Kett", windup = 0.22, mid = 0.32, finish = 0.42, hold = 0.55, back = 1.0 },
		color = Color3.fromRGB(70, 110, 60), -- tints ability effects
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "sira", name = "Sira", title = "Mantis Blade", tier = "free",
		keywords = { "Insect", "Medium" },
		arsenal = { Melee = "Blades", Ranged = "Compact 45" },
		wields = { Melee = { "Light", "Medium" }, Ranged = { "Pistol" } },
		hp = 110, lightArmor = 1, heavyArmor = 0, mass = 4,
		color = Color3.fromRGB(140, 200, 80), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "vey", name = "Vey", title = "Firefly Scout", tier = "free",
		keywords = { "Insect", "Small" },
		arsenal = { Melee = "Claws", Ranged = "Stubby SMG" },
		wields = { Melee = { "Light" }, Ranged = { "Light" } },
		hp = 90, lightArmor = 0, heavyArmor = 0, mass = 3,
		color = Color3.fromRGB(60, 50, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "drum", name = "Drum", title = "Dung Roller", tier = "grind", price = 3000, bxp = 150,
		keywords = { "Insect", "Large", "Armored" },
		arsenal = { Melee = "Fists", Ranged = "Shorty 12g" },
		wields = { Melee = { "Heavy" }, Ranged = { "Light", "Shotgun" } },
		hp = 200, lightArmor = 4, heavyArmor = 2, mass = 8,
		color = Color3.fromRGB(90, 60, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "nix", name = "Nix", title = "Weevil Sapper", tier = "grind", price = 5000, bxp = 400,
		keywords = { "Insect", "Medium", "Sieger" },
		arsenal = { Melee = "Claws", Ranged = "Drum Launcher" },
		wields = { Melee = { "Light" }, Ranged = { "Light", "Launcher" } },
		hp = 120, lightArmor = 1, heavyArmor = 0, mass = 4,
		color = Color3.fromRGB(110, 100, 130), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "oru", name = "Oru", title = "Stag Warden", tier = "grind", price = 10000, bxp = 900,
		keywords = { "Insect", "Large", "Armored" },
		arsenal = { Melee = "Fists", Ranged = "Hand Cannon" },
		wields = { Melee = { "Heavy" }, Ranged = { "Light" } },
		hp = 180, lightArmor = 3, heavyArmor = 2, mass = 7,
		color = Color3.fromRGB(120, 40, 30), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "lumen", name = "Lumen", title = "Moth Seer", tier = "grind", price = 15000, bxp = 1500,
		keywords = { "Insect", "Medium" },
		arsenal = { Melee = "Claws", Ranged = "Compact 45" },
		wields = { Melee = { "Light" }, Ranged = { "Pistol" } },
		hp = 100, lightArmor = 0, heavyArmor = 0, mass = 3,
		color = Color3.fromRGB(210, 200, 170), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- Ranged heroes: their own weapon is a gun (Gear.stats), so each click shoots where you point.
	-- model: the character model he borrows (Models/Bugs), at its own size. weapons, armor: as a unit's (Units.luau).
	{
		id = "ace", name = "Ace", title = "Ant Gunner", tier = "free",
		keywords = { "Insect", "Medium", "Gunner" },
		arsenal = { Ranged = "Carbine" },
		wields = { Melee = { "Light", "Medium" }, Ranged = { "Rifle", "LMG" } },
		hp = 120, lightArmor = 2, heavyArmor = 0, mass = 4,
		model = "Ant", weapons = { right = "Carbine" }, armor = { "Armor 1" },
		voice = ANT_VOICE,
		color = Color3.fromRGB(200, 170, 60),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "maus", name = "Maus", title = "Ant Bombardier", tier = "free",
		keywords = { "Insect", "Medium", "Mortar" },
		arsenal = { Ranged = "Mortar" },
		wields = { Melee = { "Medium" }, Ranged = { "Launcher" } },
		hp = 130, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant", weapons = { right = "Gun" }, armor = { "Armor 1" },
		voice = ANT_VOICE,
		color = Color3.fromRGB(110, 90, 70),
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- A gigantic autocannon. settle passive (Abilities): it fires only after standing still that many seconds.
	{
		id = "pillbug", name = "Pillbug", title = "Pillbug Autocannon", tier = "free",
		keywords = { "Insect", "Large", "Heavily Armored", "Gunner" },
		arsenal = { Melee = "Masher", Ranged = "Heavy MG" }, shoots = true,
		wields = { Melee = { "Heavy" }, Ranged = { "LMG" } },
		hp = 200, lightArmor = 4, heavyArmor = 2, mass = 10,
		model = "Pillbug",
		color = Color3.fromRGB(120, 120, 130),
		sway = { twist = 0.024, roll = 0.008 },
		heavyGun = true, -- BugAnim: walking, the gun bobs up and down instead of swinging
		passives = { { name = "Mobile Turret", settle = 2 } },
	},
	-- Rides a war snail (the model's Snail group; BugAnim slithers it and sways the shell, the Ant group rides on top).
	-- drawn: the weapon he was drawn with, which any other melee one takes the look of (Gear.redraw).
	-- His hammer swings as any Heavy weapon does (Swings.luau). slam: the Smash, keyframed as Kett's swing is (PoseSwing)
	-- (keys slamwindup, slammid, slamfinish of Poses/AntCaptain.luau). lookAround: standing, he turns his head to
	-- look over his troops (BugAnim). passives (Abilities): with `regen`, creeps within `radius` regen that many HP a
	-- second; with `platoons`, summons that stay (Comrades) go up to that many platoons (Config.Platoon.size each)
	-- instead of stopping at `command`, which still caps the creeps the stash sends him.
	{
		id = "captain", name = "Captain", title = "Army Ant Captain", tier = "free",
		keywords = { "Insect", "Large", "Armored" },
		arsenal = { Melee = "Masher", Ranged = "Shotgun" },
		wields = { Melee = { "Heavy" }, Ranged = { "Light", "Shotgun" } },
		drawn = { weapon = "Hammer", head = "HammerHead", out = 3.3, scale = 2.2 },
		hp = 220, lightArmor = 3, heavyArmor = 1, mass = 10,
		model = "Ant Captain",
		voice = ANT_VOICE,
		slam = { name = "AntCaptain", prefix = "slam", windup = 0.4, mid = 0.52, finish = 0.58, hold = 0.85, back = 1.4 },
		lookAround = true,
		passives = {
			{ name = "Morale Boost", radius = 50, regen = 1 },
			{ name = "Army of Platoons", platoons = 10 },
		},
		color = Color3.fromRGB(150, 60, 40),
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- Fliers, bees and ants. look: a stand-in made from the borrowed model (StandIns.dress). Passives (Abilities and
	-- HeroFlight.client): flight, double-tap Jump to fly for `time` seconds at `speed`, then glide down;
	-- burn, while flying, enemies within `radius` burn for `burnFor` seconds at `burn` damage a second; toughness,
	-- damage taken is multiplied by it; splash, each enemy a basic attack hits also hits those within that many studs;
	-- escort, keeps up to `max` of that unit with him, one more every `every` seconds (burrow: up out of the
	-- ground beside him); presence, Ant creeps within
	-- `radius` deal and move +presence (a fraction) more and mend `mend` HP a second up to +presence of their HP;
	-- leap (Leap.client, Abilities), jump `height` up and `time` seconds to a spot out to `range` with your escorts, a
	-- shockwave where each lands; `crouch` seconds down before takeoff, `land` held where he lands. It replaces his jump: a tap leaps where you point, holding picks the spot from above.
	{
		id = "dalgo", name = "Dalgo", title = "Fire Moth", tier = "free",
		keywords = { "Insect", "Medium" },
		arsenal = { Ranged = "Fireball" }, shoots = true,
		wields = { Melee = { "Light", "Medium" }, Ranged = { "Light" } },
		hp = 120, lightArmor = 1, heavyArmor = 0, mass = 4,
		model = "Ant", voice = ANT_VOICE,
		look = { color = Color3.fromRGB(190, 40, 30), wings = Color3.fromRGB(255, 150, 60) },
		color = Color3.fromRGB(255, 110, 30),
		sway = { twist = 0.024, roll = 0.008 },
		passives = { { name = "Flight", flight = { time = 30, speed = 40 } }, { name = "Fierce Wings", burn = 1, radius = 4, burnFor = 4 } },
	},
	{
		id = "kleet", name = "Kleet", title = "RumbleBee", tier = "free",
		keywords = { "Insect", "Large", "Bee" },
		arsenal = { Melee = "Fists", Ranged = "Shorty 12g" },
		wields = { Melee = { "Heavy", "Super Heavy" }, Ranged = { "Light" } },
		hp = 190, lightArmor = 2, heavyArmor = 1, mass = 9,
		voice = BEETLE_VOICE, -- his model is built by tools/build-bumblebee.py; he punches
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = { { name = "Flight", flight = { time = 30, speed = 20 } }, { name = "Brawler", toughness = 0.9, splash = 5 } },
	},
	{
		id = "sara", name = "Sara", title = "Bee Captain", tier = "free",
		keywords = { "Insect", "Large", "Bee" },
		arsenal = { Melee = "Sword", Ranged = "Bullpup" },
		wields = { Melee = { "Medium" }, Ranged = { "SMG", "Rifle" } },
		hp = 200, lightArmor = 0, heavyArmor = 0, mass = 8,
		model = "Bee", voice = ANT_VOICE,
		weapons = { right = "Sword" },
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = {
			{ name = "Flight", flight = { time = 30, speed = 40 } },
			{ name = "Morale Boost", radius = 50, regen = 1 },
			{ name = "Army of Platoons", platoons = 10 },
		},
	},
	-- Lightning: his abilities are electric blue (color), his dashes and strikes forking bolts (bolts, Abilities).
	{
		id = "kaido", name = "Kaido", title = "Bee Prince", tier = "free", legendary = true,
		keywords = { "Insect", "Large", "Armored", "Bee", "Royalty" },
		arsenal = { Melee = "Light Fists", Ranged = "Hand Cannon" },
		wields = { Melee = { "Light" }, Ranged = { "Light" } },
		hp = 360, lightArmor = 6, heavyArmor = 4, mass = 12,
		model = "Bumblebee", weapons = {}, voice = BEETLE_VOICE, -- he punches
		look = { scale = 1.7 },
		color = Color3.fromRGB(120, 200, 255), bolts = true,
		sway = { twist = 0.024, roll = 0.008 },
		passives = {
			{ name = "Intrepid Guards", escort = "Bee Guard", max = 3, every = 15 },
			{ name = "Flight", flight = { time = 60, speed = 80 } },
			-- Ending a flight (or running out) he dives straight down instead of gliding, says `line`, and blows up
			-- where he hits: `damage` within `radius`, thrown out by heft, and a large crater (HeroFlight.client, Abilities).
			{ name = "Violent Landing", crash = { line = "I don't feel like flying anymore", radius = 20, damage = 80, ap = 4, heft = 30 } },
		},
	},
	{
		id = "mereum", name = "Mereum", title = "Ant King", tier = "free", legendary = true,
		keywords = { "Insect", "Large", "Heavily Armored", "Ant", "Royalty" },
		arsenal = { Melee = "Scepter", Ranged = "Hand Cannon" },
		wields = { Melee = {}, Ranged = { "Pistol" } },
		hp = 210, lightArmor = 8, heavyArmor = 12, mass = 14,
		voice = ANT_VOICE, -- his model is built by tools/build-mereum.py
		color = Color3.fromRGB(200, 160, 60),
		sway = { twist = 0.1, roll = 0.035 }, -- keyed walk: roll is how far he lists over each foot
		-- A keyed walk (Walk.luau, BugAnim). reach: how far his legs swing, as a multiple of the walk's own. stride: studs
		-- he covers in two steps, so a bigger one is a slower, statelier pace. His feet cover about 6 x reach; past that
		-- they slide a little.
		walk = { stride = 14, reach = 1.45 },
		mace = true, -- he swings his scepter as Sauron does his mace (Mace.luau, BugAnim), and what it hits goes flying
		army = 10000, -- his creep cap: all his creeps (escorts aside) are his wing's, run by its own general; his Rally overrides it (Wing.luau)
		passives = {
			{ name = "Major Escorts", escort = "Ant Major", max = 5, every = 20, burrow = true },
			{ name = "Royal Presence", radius = 100, presence = 0.1, mend = 1 },
			{ name = "Leap", leap = { kind = "leap", name = "Leap", cooldown = 12, range = 400, height = 180, crouch = 0.5, time = 2.5, land = 0.5, move = "leap", radius = 12, damage = 50, ap = 3, heft = 20 } },
		},
	},
	-- The Conclave's miniboss (Units.luau) as a hero: six weapons out at once, one of SpiderLord's loadouts (`kit`, the one he starts with). Q
	-- switches which two kinds of them he fights with (its `uses`), and his peons bring him the next set (Heroes.byId's `kits`).
	-- shortcut: numbers are first guesses.
	{
		id = "zil", name = "Zil", title = "Spider Lord", tier = "free", legendary = true,
		keywords = { "Insect", "Huge", "Gunner" },
		arsenal = { Melee = "Knife", Ranged = "M240B" },
		wields = { Melee = {}, Ranged = {} },
		hp = 320, lightArmor = 5, heavyArmor = 4, mass = 14, speed = 14,
		reach = 1.5, -- his arms are long
		model = "Spider Lord", kit = "Loud", weapons = SpiderLord.loadouts.Loud.weapons, holds = SpiderLord.loadouts.Loud.holds, build = SpiderLord.build, look = SpiderLord.look,
		color = Color3.fromRGB(110, 25, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = {
			{ name = "Leap", leap = { kind = "leap", name = "Leap", cooldown = 10, range = 120, height = 45, crouch = 0.5, time = 1.2, land = 0.5, move = "leap", radius = 10, damage = 40, ap = 3, heft = 18 } },
		},
	},
	-- Faction heroes (Factions.luau): only members of `faction` may pick them. Each summons its faction's unit.
	-- shortcut: all borrow the Ant model and a gun kit; give each its own model and kit with the faction art.
	{
		id = "vashka", name = "Vashka", title = "Queensguard Captain", tier = "free", faction = "ant",
		keywords = { "Insect", "Medium", "Gunner" },
		arsenal = { Ranged = "Bullpup" },
		wields = { Melee = { "Medium" }, Ranged = { "Rifle", "Shotgun" } },
		hp = 140, lightArmor = 3, heavyArmor = 1, mass = 5,
		model = "Ant", weapons = { right = "Bullpup" }, armor = { "Armor 1" }, voice = ANT_VOICE, color = Color3.fromRGB(60, 50, 60),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "zell", name = "Zell", title = "Royal Lancer", tier = "free", faction = "bee",
		keywords = { "Insect", "Medium", "Gunner" },
		arsenal = { Ranged = "Piercing Gun" },
		wields = { Melee = { "Medium" }, Ranged = { "Marksman" } },
		hp = 110, lightArmor = 1, heavyArmor = 0, mass = 3,
		model = "Ant", weapons = { right = "Gun" }, color = Color3.fromRGB(230, 180, 30),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "nim", name = "Nim", title = "Kaiju Rider", tier = "free", faction = "flea",
		keywords = { "Insect", "Small", "Gunner" },
		arsenal = { Ranged = "Stubby SMG" },
		wields = { Melee = { "Light" }, Ranged = { "SMG" } },
		hp = 100, lightArmor = 0, heavyArmor = 0, mass = 2,
		model = "Ant", weapons = { right = "Stubby SMG" }, color = Color3.fromRGB(150, 90, 60),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "silk", name = "Silk", title = "Conclave Puppeteer", tier = "free", faction = "spider",
		keywords = { "Insect", "Medium", "Gunner" },
		arsenal = { Ranged = "Lever Gun" },
		wields = { Melee = { "Light" }, Ranged = { "Light", "Marksman" } },
		hp = 115, lightArmor = 1, heavyArmor = 0, mass = 4,
		model = "Ant", weapons = { right = "Lever Gun" }, color = Color3.fromRGB(110, 40, 120),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "brask", name = "Brask", title = "Republic Engineer", tier = "free", faction = "rodent",
		keywords = { "Mammal", "Medium", "Gunner" },
		arsenal = { Ranged = "Shotgun" },
		wields = { Melee = { "Medium" }, Ranged = { "Shotgun", "LMG" } },
		hp = 130, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant", weapons = { right = "Shotgun" }, color = Color3.fromRGB(120, 120, 130),
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- The rodents, open to everyone: Rafa's sculpts, as their units (Units.luau). Names, numbers and skills are placeholders.
	-- shortcut: the Axe Rat isn't one yet, his meshes aren't uploaded; add him (Great Axe, Quartered Shield) once tools/axe-rat.py has their IDs.
	{
		id = "axemouse", name = "Axe Mouse", title = "Mouse Warrior", tier = "free",
		keywords = { "Mammal", "Medium", "Armored" },
		arsenal = { Melee = "Axe", Ranged = "Hand Cannon" },
		wields = { Melee = { "Heavy" }, Ranged = { "Light" } },
		hp = 160, lightArmor = 3, heavyArmor = 1, mass = 5,
		holds = { swing = "haul" }, -- any other melee weapon goes over his shoulder, as his axe does (Gear.equip)
		shield = "Octagon Shield", -- stays on his left arm whatever he has out
		model = "Axe Mouse", weapons = { right = "Axe", left = "Octagon Shield" }, color = Color3.fromRGB(200, 160, 70),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "berserker", name = "Rabbit Berserker", title = "Twin Axes", tier = "free",
		keywords = { "Mammal", "Medium", "Armored" },
		arsenal = { Melee = "Rabbit Axe", Ranged = "Stubby SMG" },
		wields = { Melee = { "Medium" }, Ranged = { "Light" } },
		hp = 135, lightArmor = 2, heavyArmor = 0, mass = 4,
		model = "Rabbit Berserker", weapons = { right = "Rabbit Axe", left = "Rabbit Left Axe" }, color = Color3.fromRGB(170, 60, 50),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "swordsman", name = "Rabbit Swordsman", title = "Sword and Shield", tier = "free",
		keywords = { "Mammal", "Medium", "Armored" },
		arsenal = { Melee = "Rabbit Sword", Ranged = "Hand Cannon" },
		wields = { Melee = { "Medium" }, Ranged = { "Light" } },
		hp = 160, lightArmor = 3, heavyArmor = 1, mass = 5,
		model = "Rabbit Swordsman", weapons = { right = "Rabbit Sword", left = "Rabbit Shield" }, color = Color3.fromRGB(90, 120, 160),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "mauler", name = "Rabbit Mauler", title = "Mace Bearer", tier = "free",
		keywords = { "Mammal", "Medium", "Armored" },
		arsenal = { Melee = "Rabbit Mace", Ranged = "Shorty 12g" },
		wields = { Melee = { "Heavy" }, Ranged = { "Light" } },
		hp = 190, lightArmor = 3, heavyArmor = 2, mass = 7,
		model = "Rabbit Mauler", weapons = { right = "Rabbit Mace", left = "Rabbit Grip" }, color = Color3.fromRGB(110, 90, 80),
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- The other minibosses (Units.luau) as heroes, legendary as Zil is (Rafa, 2026-12-29).
	-- shortcut: numbers and skills are first guesses.
	{
		id = "supermajor", name = "Super Major", title = "The Black Ant Empire's Champion", tier = "free", legendary = true,
		keywords = { "Insect", "Huge", "Heavily Armored", "Ant" },
		arsenal = { Melee = "Butcher Knife", Ranged = "Elephant Gun" },
		wields = { Melee = { "Heavy", "Super Heavy" }, Ranged = { "LMG", "Sniper" } },
		hp = 320, lightArmor = 4, heavyArmor = 4, mass = 13, speed = 13,
		model = "Super Major", weapons = { right = "Butcher Knife" }, holds = { swing = "haul", shoot = "heft" }, voice = ANT_VOICE,
		color = Color3.fromRGB(60, 50, 60),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "rumblebee", name = "Rumblebee", title = "The Bee Kingdom's Champion", tier = "free", legendary = true,
		keywords = { "Insect", "Large", "Heavily Armored", "Bee" },
		arsenal = { Melee = "Super Masher", Ranged = "Super Shotgun" },
		wields = { Melee = { "Super Heavy" }, Ranged = { "Shotgun" } },
		hp = 280, lightArmor = 4, heavyArmor = 2, mass = 12, speed = 13,
		model = "Rumblebee", weapons = { right = "Super Masher" }, holds = { swing = "heave", shoot = "hip" }, build = { size = 2.5, fist = 1, upper = {} }, voice = BEETLE_VOICE,
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = { { name = "Flight", flight = { time = 30, speed = 20 } } },
	},
	{
		id = "giantrabbit", name = "Giant Rabbit", title = "The Rodent Republic's Champion", tier = "free", legendary = true,
		keywords = { "Mammal", "Huge", "Heavily Armored" },
		arsenal = { Melee = "Jishin Kanabo", Ranged = "Shorty 12g" },
		wields = { Melee = { "Heavy", "Super Heavy" }, Ranged = { "Light" } },
		hp = 340, lightArmor = 4, heavyArmor = 5, mass = 15, speed = 14,
		model = "Giant Rabbit", weapons = { right = "Jishin Kanabo", left = "Rabbit Grip" },
		color = Color3.fromRGB(110, 90, 80),
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "blademaster", name = "Flea Blademaster", title = "The Flea League's Champion", tier = "free", legendary = true,
		keywords = { "Insect", "Small" },
		arsenal = { Melee = "Long Sword", Ranged = "Compact 45" },
		wields = { Melee = { "Medium" }, Ranged = { "Pistol" } },
		hp = 180, lightArmor = 3, heavyArmor = 1, mass = 4, speed = 20,
		model = "Flea Blademaster", weapons = { right = "Long Sword" },
		color = Color3.fromRGB(150, 90, 60),
		sway = { twist = 0.024, roll = 0.008 },
	},
}

-- move (optional): the keyed move (Moves.luau) he makes as he uses it, in place of a swing; for heroes with a keyed walk.
-- Abilities: one per hero, or a list (slot i on key i; Hero.client). Kinds:
-- charge: dash forward `distance`, hitting bugs along the way; whirl: hit everything within `radius` around you;
-- flare: hit everything within `radius` of a spot `distance` ahead. heft: how hard it knocks bugs back (Rules.knockback).
-- summon: `count` of `unit` (a Config.Enemies name; or `units`, taking turns) join you as creeps for `life` seconds
-- (no life: they stay, up to what you command).
-- flag: plant a flag; for `life` seconds creeps within `radius` of it deal +`damage` and reach +`range` (fractions).
-- rush: you and creeps within `radius` go +`boost` faster for `fast` seconds, then -`drag` slower for `slow` more; for
-- `healFor` seconds each enemy you hit heals creeps within `radius` of you by `heal`.
-- smash: a shockwave `distance` ahead and `width` wide, travelling `speed` studs a second (played with hero.slam);
-- with `bursts`, drawn as a chain of electric blasts that many studs apart instead of one streak.
-- barrage: your next `shots` shots skip the clip, so they never wait on a reload.
-- clip: dump the gun's clip for a full one of special rounds (`tag` on the HUD; `ap`, `splash`, `shell`, `blast` replace the
-- gun's). Loading another clip loses it; once it's spent the gun reloads its own. blast: bursts at the first enemy in its path (or the ground), with a fireball ring.
-- roll: walk +`boost` faster for `fast` seconds (not while hunkered).
-- hunker: toggle. Immobile at once; after `delay` seconds shots fly +`speed` faster and reach +`range` farther.
-- Toggling off drops the bonus at once and frees you `delay` seconds later.
local ABILITIES = {
	kett = { kind = "charge", name = "Horn Charge", cooldown = 6, distance = 18, damage = 30, ap = 2, heft = 12 },
	sira = { kind = "whirl", name = "Blade Whirl", cooldown = 7, radius = 9, damage = 28, ap = 2, heft = 9 },
	vey = { kind = "flare", name = "Firefly Flare", cooldown = 5, distance = 20, radius = 7, damage = 26, ap = 5, heft = 7 },
	drum = { kind = "charge", name = "Dung Roll", cooldown = 8, distance = 24, damage = 24, ap = 1, heft = 14 },
	nix = { kind = "flare", name = "Acid Bomb", cooldown = 7, distance = 16, radius = 6, damage = 30, ap = 8, heft = 8 },
	oru = { kind = "whirl", name = "Mandible Sweep", cooldown = 8, radius = 11, damage = 34, ap = 4, heft = 11 },
	ace = { kind = "summon", name = "Rifle Block", cooldown = 25, unit = "Ant Gunner", count = 20, life = 30 },
	maus = { kind = "barrage", name = "Barrage", cooldown = 18, shots = 8 },
	captain = {
		{ kind = "summon", name = "Comrades", cooldown = 30, units = { "Ant Gunner", "Ant Warrior" }, count = Config.Platoon.size },
		{ kind = "flag", name = "We Hold Here", cooldown = 35, life = 20, radius = 50, damage = 0.25, range = 0.15 },
		{ kind = "rush", name = "Charge", cooldown = 40, radius = 50, boost = 0.5, fast = 10, drag = 0.5, slow = 15, heal = 8, healFor = 15 },
		{ kind = "smash", name = "Smash", cooldown = 12, distance = 100, width = 6, speed = 150, damage = 100, ap = 3, heft = 15 },
	},
	pillbug = {
		{ kind = "clip", name = "Load Armor Piercing", cooldown = 45, tag = "AP", ap = 50 },
		{ kind = "clip", name = "Load High Explosive", cooldown = 45, tag = "HE", splash = 4, shell = 4, blast = true },
		{ kind = "roll", name = "Reposition", cooldown = 80, boost = 1, fast = 4 },
		{ kind = "hunker", name = "Hunker Down", cooldown = 3, delay = 3, speed = 0.3, range = 0.3 },
	},
	lumen = { kind = "flare", name = "Moonbeam", cooldown = 6, distance = 24, radius = 9, damage = 28, ap = 5, heft = 7 },
	vashka = { kind = "summon", name = "Call the Queensguard", cooldown = 25, unit = "Queensguard", count = 15, life = 30 },
	zell = { kind = "summon", name = "Drone Flight", cooldown = 25, unit = "Bee Swordsman", count = 20, life = 30 },
	nim = { kind = "summon", name = "Shake the Fur", cooldown = 25, unit = "Gnat Swarmer", count = 30, life = 30 },
	silk = { kind = "summon", name = "Pull the Strings", cooldown = 25, unit = "Thrall", count = 20, life = 30 },
	brask = { kind = "summon", name = "Muster the Troopers", cooldown = 25, unit = "Rat Trooper", count = 15, life = 30 },
	axemouse = { kind = "charge", name = "Shield Rush", cooldown = 7, distance = 18, damage = 28, ap = 2, heft = 14 },
	berserker = { kind = "whirl", name = "Twin Axe Whirl", cooldown = 7, radius = 9, damage = 32, ap = 2, heft = 9 },
	swordsman = { kind = "counter", name = "Riposte", cooldown = 10, window = 3, mul = 1.5 },
	mauler = { kind = "smash", name = "Mace Quake", cooldown = 12, distance = 40, width = 8, speed = 100, damage = 60, ap = 3, heft = 18 },
	-- Abilities that take a spot (bomb, wall, hole, and the leap passive) go where the player points, out to `range` (ahead for AI).
	-- descent: up `height` and slam down, `radius` around, hurting yourself `self`. bomb: lob `shot` (a gun shell, as
	-- Maus fires). wall: a wall of fire `length` long across your aim for `life` seconds; enemies in it take `damage` a
	-- second and burn (as Fierce Wings) for `burnFor` more. counter: for `window` seconds the next melee hit on you is
	-- blocked and struck back at `mul` its damage; shots in that time fly back at their shooters. charge with `speed`:
	-- travels at that many studs a second instead of at once; `push`: throws everything along the dash. will: stuns
	-- bugs within `radius` without the Bee or Royalty keyword, allies `ally` seconds and enemies `enemy`. grab: seize
	-- the nearest enemy within `reach` ahead, throw it up and dash into it `hits` times (the last `slam` damage, back
	-- down), then crash on it for `finish` within `radius`. power: one blow or shot of the weapon it has out, `mul` times its
	-- damage and with `ap` more armor piercing (melee: farther and knocking harder; a gun: no round spent). summon `burrow`
	-- (hero.army only): `count` of them dig up out of the ground on both sides of him, ten at a time, into his wing
	-- (Wing.luau). hole: an ant hole for `life` seconds
	-- sending `per` of `unit` every `every` seconds, `max` standing per hero. claim: enemy
	-- Ant blocks within `radius` (Majors and captains aside) join you.
	-- web: a web out of one wrist after another at the enemy pointed at, or that spot, out to `range`: each enemy within `radius` of where it
	-- lands is stuck for Web.STUN seconds. `shots` of them, each back `recharge` seconds after it went. bite: seize the nearest enemy within
	-- `reach` ahead and bite it, healing yourself by `heal` (a fraction) of the damage done. grapple: a web to the wall, roof or ground pointed at,
	-- out to `range`, that pulls you there at `speed` studs a second. trap: a web on the ground for `life` seconds, up to `max` (one more takes
	-- the oldest's place): once an enemy comes within `trigger`, each within `radius` is stuck as by a web. kit: your next set of weapons.
	-- wrath: a blow all round you, stronger the longer its key is held: `charge` seconds for each of `levels` past the
	-- first. A level: `radius`, `damage`, `heft` against creeps and `heroHeft` against enemy heroes (none: they stand),
	-- its own `cooldown`, what he roars (`lines`), and what it costs him: for `tired` seconds his light and heavy armor
	-- are multiplied by `light` and `heavy` (and with `vulnerable` he has that keyword), for `slowFor` he walks `slow`
	-- slower. Its own radius is its widest level's, its cooldown its shortest.
	dalgo = {
		{ kind = "descent", name = "Descent", cooldown = 10, height = 25, radius = 12, damage = 60, ap = 4, heft = 18, self = 8 },
		{
			kind = "bomb", name = "Firebomb", cooldown = 8, range = 50,
			shot = { shell = 12, shellSpeed = 45, splash = 8, lob = true, damage = 55, ap = 4, blast = true, color = Color3.fromRGB(255, 120, 30) },
		},
		{ kind = "wall", name = "Burning Wall", cooldown = 16, range = 40, length = 24, life = 6, damage = 10, burn = 1, burnFor = 4 },
	},
	kleet = {
		{ kind = "flare", name = "Jab", cooldown = 6, distance = 4, radius = 5, damage = 45, ap = 3, heft = 35, blast = true },
		{ kind = "counter", name = "Counter", cooldown = 10, window = 3, mul = 1.5 },
		{ kind = "charge", name = "Rumblebee Special", cooldown = 12, distance = 30, speed = 30, damage = 40, ap = 3, heft = 20 },
	},
	kaido = {
		{ kind = "will", name = "Royal Will", cooldown = 30, radius = 40, ally = 5, enemy = 10 },
		{ kind = "smash", name = "Slam", cooldown = 14, distance = 300, width = 12, speed = 75, damage = 100, ap = 3, heft = 15, bursts = 12 },
		{ kind = "charge", name = "Royal Lariat", cooldown = 12, distance = 30, speed = 60, push = true, damage = 50, ap = 3, heft = 60 },
		{ kind = "grab", name = "Flying Thunder God", cooldown = 40, reach = 10, hits = 8, damage = 25, ap = 5, slam = 80, radius = 16, finish = 120, heft = 30 },
	},
	zil = {
		{ kind = "web", name = "Webshooters", cooldown = 0.4, range = 60, radius = 3, shots = 6, recharge = 60 },
		{ kind = "bite", name = "Bite", cooldown = 14, reach = 9, damage = 150, ap = 6, heal = 0.5, move = "bite" },
		{ kind = "grapple", name = "Grapple", cooldown = 8, range = 120, speed = 120 },
		{ kind = "trap", name = "Webspinner", cooldown = 12, range = 25, trigger = 5, radius = 9, life = 120, max = 3 },
		{ kind = "kit", name = "Adaptable Peons", cooldown = 6 },
	},
	supermajor = {
		{ kind = "smash", name = "Smash", cooldown = 12, distance = 60, width = 10, speed = 120, damage = 100, ap = 4, heft = 20 },
		{ kind = "power", name = "Overpower", cooldown = 8, mul = 3, ap = 2 },
		{ kind = "summon", art = "Comrades", name = "Majors", cooldown = 45, unit = "Ant Major", count = 5, life = 30 },
		{ kind = "rush", name = "Charge", cooldown = 40, radius = 50, boost = 0.5, fast = 10, drag = 0.5, slow = 15, heal = 8, healFor = 15 },
	},
	rumblebee = {
		{ kind = "charge", art = "Rumblebee Special", name = "Rumble", cooldown = 10, distance = 30, speed = 30, push = true, damage = 50, ap = 3, heft = 40 },
		{ kind = "descent", name = "Descent", cooldown = 14, height = 25, radius = 14, damage = 80, ap = 4, heft = 24, self = 0 },
		{ kind = "smash", name = "Smash", cooldown = 12, distance = 60, width = 10, speed = 120, damage = 80, ap = 4, heft = 20 },
	},
	giantrabbit = {
		{ kind = "descent", art = "Descent", name = "Great Leap", cooldown = 10, height = 40, radius = 16, damage = 90, ap = 4, heft = 26, self = 0 },
		{ kind = "smash", name = "Smash", cooldown = 12, distance = 80, width = 10, speed = 120, damage = 90, ap = 4, heft = 20 },
		{ kind = "whirl", art = "Blade Whirl", name = "Kanabo Whirl", cooldown = 8, radius = 13, damage = 45, ap = 3, heft = 20 },
	},
	blademaster = {
		{ kind = "charge", art = "Horn Charge", name = "Quick Cut", cooldown = 5, distance = 30, damage = 45, ap = 6, heft = 6 },
		{ kind = "whirl", art = "Blade Whirl", name = "Dance of Blades", cooldown = 7, radius = 11, damage = 50, ap = 5, heft = 6 },
		{ kind = "counter", name = "Counter", cooldown = 8, window = 3, mul = 2 },
		{ kind = "roll", name = "Reposition", cooldown = 14, boost = 1, fast = 4 },
	},
	-- torrent: his slash is a travelling wedge of green spikes, whose widest part stands this many seconds at the end
	-- while the rest catches up to it (Fx.torrent).
	mereum = {
		{ kind = "summon", art = "Royal Comrades", name = "Comrades", cooldown = 60, unit = "Ant Warrior", count = 100, burrow = true, move = "raise" },
		{ kind = "hole", name = "Ant Hole", cooldown = 15, range = 60, life = 120, every = 4, per = 2, max = 3, unit = "Ant Warrior", move = "tap" },
		{
			kind = "wrath", name = "Kingswrath", cooldown = 10, radius = 100, ap = 3, charge = 1,
			levels = {
				{
					radius = 25, damage = 60, heft = 30, cooldown = 10, tired = 10, light = 0.5, heavy = 0.5, slow = 0.1, slowFor = 8,
					lines = { "Know your place.", "You're in the way" },
				},
				{
					radius = 50, damage = 120, heft = 30, heroHeft = 80, cooldown = 60, tired = 20, light = 0.5, heavy = 0, slow = 0.2, slowFor = 10,
					lines = { "This is getting interesting.", "Time to get serious.", "Not bad. Let's see how you handle this" },
				},
				{
					radius = 100, damage = 180, heft = 30, heroHeft = 80, cooldown = 180, tired = 10, light = 1, heavy = 0, vulnerable = true, slow = 0.5, slowFor = 10,
					lines = {
						"You know nothing of the strength of a king!", "I'll show you a king's wrath!",
						"Know the taste of royalty!", "Feel the weight of the crown!",
					},
				},
			},
		},
		{ kind = "smash", name = "Sovereign Gale", cooldown = 18, distance = 100, width = 30, speed = 120, torrent = 0.5, damage = 40, ap = 2, heft = 25 },
		{ kind = "claim", name = "Royal Claim", cooldown = 180, radius = 100 },
	},
}
-- The Bee Captain: a stronger go with whatever weapon she has out, then all of the Ant Captain's.
ABILITIES.sara = { { kind = "power", name = "Overpower", cooldown = 8, mul = 3, ap = 2 }, table.unpack(ABILITIES.captain) }

-- Which of a charged ability's levels its key has been held long enough for.
function Heroes.chargeLevel(a, held: number): number
	return math.clamp(1 + held // a.charge, 1, #a.levels)
end
do
	local a = { charge = 1, levels = { {}, {}, {} } }
	assert(Heroes.chargeLevel(a, 0) == 1 and Heroes.chargeLevel(a, 0.9) == 1 and Heroes.chargeLevel(a, 1) == 2 and Heroes.chargeLevel(a, 9) == 3, "charge levels")
end

-- Starter variants share animation rigs and the regular battle ability implementations.
Heroes.starters = {"kett","armet","clovis","gnar","astra"}
local originals = {}
for _,h in Heroes.list do originals[h.id]=h end
local function starter(id,name,title,base,kit,arms)
	local h=table.clone(originals[base])
	for k,v in arms or {} do h[k]=v end -- its own weapons, where they aren't its base's
	h.id,h.name,h.title,h.tier=id,name,title,"free"
	h.price,h.bxp,h.template=nil,nil,base
	if id=="kett" then
		originals.kett.title=title
	else
		table.insert(Heroes.list,h)
	end
	ABILITIES[id]=kit
end
local dash=ABILITIES.kett
local spin=ABILITIES.sira
local flare=ABILITIES.vey
local ward={kind="counter",name="Counter",cooldown=10,window=3,mul=1.5}
local evade={kind="roll",name="Reposition",cooldown=14,boost=1,fast=4}
local moon=ABILITIES.lumen
local cmd=ABILITIES.captain
starter("kett","Kett","Beetle Warrior","kett",{dash,spin,ward,evade,moon})
starter("armet","Armet","Army Ant Captain","captain",{cmd[1],cmd[2],cmd[3],cmd[4],ward})
starter("clovis","Clovis","Spider Assassin","sira",{spin,evade,ABILITIES.nix,ward,dash},{wields={Melee={"Light","Medium"},Ranged={"Light"}}})
starter("gnar","Gnar","Army Ant Ranger","ace",{flare,evade,ward,ABILITIES.nix,ABILITIES.ace},{
	arsenal={Ranged="Long Rifle"},weapons={right="Long Rifle"},wields={Melee={"Light","Medium"},Ranged={"Marksman","Sniper"}},
})
starter("astra","Astra","Moth Magician","lumen",{moon,flare,ward,evade,ABILITIES.nix})

-- Puts a weapon in a hero's hands: what it does is what the hero's basic attack does. Skills and match weapons add to it
-- (Progression.with, server/Armory.luau).
local function wield(h, name: string)
	local w = assert(Gear.stats[name], `{h.id}: {name} has no Gear.stats`) :: any
	h.weapon, h.damage, h.ap, h.heft, h.gore, h.gun = name, w.damage, w.ap, w.heft, w.gore, nil
	if w.gun then
		h.gun = table.clone(w.gun)
		h.gun.damage, h.gun.ap = h.damage, h.ap -- a shot carries what Bugs.shoot needs
	end
end

-- A copy of a hero with one of Gear.weapons in its right hand in place of what it has out (and its `shield`, if it has one, on its left arm).
local function holding(h, name: string)
	local other = table.clone(h)
	wield(other, name)
	other.weapons = if h.kit then h.weapons else { right = name, left = h.shield } -- (six hands hold both already)
	other.resting = if h.kit then h.weapon else nil -- the kind he has out but isn't fighting with (BugAnim)
	other.heavyGun, other.poses, other.mace, other.secondary = nil, nil, nil, nil -- (they go with its own weapon)
	return other
end

-- Studs a second a hero walks, by its size keyword. shortcut: Medium stays 16, which the tutorial tells a sprint by (Drill).
Heroes.SPEED = { Small = 18, Medium = 16, Large = 14 }

-- Whether a weapon is one of those a hero's `wields` lets it carry: its class, or its kind of gun (Guns.luau), is in there.
local function wields(h, name: string): boolean
	local tag, stats = Gear.tags[name], Gear.stats[name] :: any
	local may = h.wields and tag and h.wields[tag.category]
	return may ~= nil and stats ~= nil and not stats.own and (table.find(may, tag.weight) ~= nil or stats.gun ~= nil and table.find(may, stats.gun.kind) ~= nil)
end

-- Whether a hero can be given a weapon: its own two, and those its `wields` lets it carry. Never one with no Gear.stats (a
-- unit's only) or one that's part of another hero's body (no Gear.weapons) or made for its hands (Gear.stats' own).
function Heroes.canWield(h, name: string): boolean
	local own = Heroes.byId[h.id].arsenal
	return name == own.Melee or name == own.Ranged or Gear.weapons[name] ~= nil and wields(h, name)
end

local GUN_KINDS = {}
for _, s in Gear.stats :: { [string]: any } do
	if s.gun and s.gun.kind then
		GUN_KINDS[s.gun.kind] = true
	end
end

Heroes.byId = {}
for _, h in Heroes.list do
	for _, k in h.keywords do
		h.speed = h.speed or Heroes.SPEED[k]
	end
	assert(h.speed, "hero needs a size keyword in Heroes.SPEED, or a speed: " .. h.id)
	Heroes.byId[h.id] = h
	h.command = h.command or 100 -- most creeps this hero commands; give a hero its own `command` above to change it
	local a = assert(ABILITIES[h.id], "hero has no ability: " .. h.id)
	h.abilities = if a.kind then { a } else a
	h.ability = h.abilities[1] -- the one on 1
	-- arsenal, filled in: its melee and its ranged weapon. weaponTags: how heavy each is ({ Melee = weight, Ranged = weight }),
	-- which decides the permanent weapon upgrades it can get. It starts with its gun out if its `weapons` or `shoots` say so.
	local own = {}
	for _, name in h.weapons or {} do
		local tag = Gear.tags[name]
		if tag then
			own[tag.category] = name
		end
	end
	for category, name in h.arsenal or {} do
		own[category] = name
	end
	h.arsenal = { Melee = own.Melee or "Sword", Ranged = own.Ranged or "Pistol" }
	h.weaponTags = {}
	for category, name in h.arsenal do
		local tag = Gear.tags[name]
		assert(tag and tag.category == category, `{h.id}: {name} is not a {category} weapon (Gear.classes)`)
		h.weaponTags[category] = tag.weight
	end
	for category, may in h.wields or {} do
		for _, k in may do
			assert(Gear.classes[category][k] or category == "Ranged" and GUN_KINDS[k], `{h.id}: no such class or kind of gun: {k}`)
		end
	end
	wield(h, if h.shoots or Gear.ranged(h.weapons) then h.arsenal.Ranged else h.arsenal.Melee)
	-- mass: pushes lighter bodies aside (half of it against enemies). Rules.luau.
	assert(h.tier == "free" or h.price and h.bxp, "a hero that isn't free needs a price and bxp: " .. h.id)
	assert(h.mass, "hero needs mass: " .. h.id)
	for _, ab in h.abilities do
		local hits = not table.find({ "summon", "barrage", "flag", "rush", "clip", "roll", "hunker", "bomb", "wall", "counter", "will", "power", "hole", "claim", "wrath", "web", "bite", "grapple", "trap", "kit" }, ab.kind)
		assert(ab.heft or not hits, "hero ability needs a heft: " .. h.id .. " " .. ab.name)
		assert(not ab.burrow or h.army, "a burrowing summon joins a royal army: " .. h.id)
		assert(not ab.levels or ab ~= h.ability, "slot 1's key can't be held to charge (Hero.client): " .. h.id)
	end
	assert(h.sway and h.sway.twist and h.sway.roll, "hero needs sway = { twist, roll }: " .. h.id)
	Keywords.check(h.id, h.keywords)
	assert(not h.faction or require(script.Parent.Factions).byId[h.faction], "unknown faction on hero " .. h.id)
	h.toughness = 1 -- damage taken is multiplied by this (Bugs.luau, HeroBody falls)
	for _, p in h.passives or {} do
		h.toughness = p.toughness or h.toughness
		h.flight = p.flight or h.flight -- HeroFlight.client, HeroBody
		h.leap = p.leap or h.leap -- Leap.client, Abilities, AiHeroes
	end
	for _, p in h.passives or {} do
		if p.crash then
			assert(h.flight, "Violent Landing needs a flight passive: " .. h.id)
			h.flight.crash = p.crash
		end
	end
end
Heroes.default = "kett"
-- Every hero's second weapon, switched to with Q: melee for one who shoots, a gun for one who doesn't.
for _,h in Heroes.list do
	h.secondary=holding(h,if h.gun then h.arsenal.Melee else h.arsenal.Ranged)
	if h.kit then -- one hero for each set of weapons he can have
		h.resting,h.kits=h.secondary.weapon,{[h.kit]=h}
		for name,l in SpiderLord.loadouts do
			if name~=h.kit then
				local k=table.clone(h)
				k.kit,k.weapons,k.holds,k.resting=name,l.weapons,l.holds,l.uses[2]
				k.arsenal,k.weaponTags=table.clone(h.arsenal),table.clone(h.weaponTags)
				for i=2,1,-1 do -- (its upgrades go by the first of a category)
					local tag=Gear.tags[l.uses[i]]
					k.arsenal[tag.category],k.weaponTags[tag.category]=l.uses[i],tag.weight
				end
				wield(k,l.uses[1])
				k.secondary=holding(k,l.uses[2])
				h.kits[name]=k
			end
		end
	end
end

-- The weapons a hero can be given in a category ("Melee" or "Ranged"), lightest first.
local WEIGHTS = { "Light", "Medium", "Heavy", "Super Heavy" }
function Heroes.choices(hero, category: string): { string }
	local out = {}
	for name, tag in Gear.tags do
		if tag.category == category and Heroes.canWield(hero, name) then
			table.insert(out, name)
		end
	end
	table.sort(out, function(a, b)
		local x, y = table.find(WEIGHTS, Gear.tags[a].weight), table.find(WEIGHTS, Gear.tags[b].weight)
		return if x == y then a < b else x < y
	end)
	return out
end

-- A hero (from Heroes.byId) with the weapons picked for it, { Melee = name, Ranged = name }, in place of its own; one that's
-- missing, or it can't be given, leaves its own. The same table each time for the same weapons: callers compare heroes.
local armed = {}
function Heroes.equip(h, picks: { [string]: string }?)
	local arsenal, tags = {}, {}
	for category, own in h.arsenal do
		local name = picks and picks[category]
		local tag = name and Gear.tags[name]
		arsenal[category] = if tag and tag.category == category and Heroes.canWield(h, name) then name else own
		tags[category] = Gear.tags[arsenal[category]].weight
	end
	if arsenal.Melee == h.arsenal.Melee and arsenal.Ranged == h.arsenal.Ranged then
		return h
	end
	local key = `{h.id}|{arsenal.Melee}|{arsenal.Ranged}`
	if not armed[key] then
		local e = table.clone(h)
		e.arsenal, e.weaponTags = arsenal, tags
		local first, second = arsenal.Melee, arsenal.Ranged
		if h.gun then
			first, second = second, first
		end
		if h.drawn and not h.gun then
			wield(e, first) -- swung as its own is (buildModel gives that one its look)
		elseif first ~= h.weapon then
			e = holding(e, first)
		end
		e.secondary = holding(e, second)
		armed[key] = e
	end
	return armed[key]
end

-- plr's hero `h` with the weapons they equipped on it (their record's `arsenal`: Progression.luau).
function Heroes.equipped(plr: Player, h)
	local rec = Progression.of(plr)[h.id]
	return Heroes.equip(h, rec and rec.arsenal)
end
-- Whether a hero (either weapon out) has a second weapon to switch to.
function Heroes.canSwitch(hero): boolean
	return Heroes.byId[hero.id].secondary ~= nil
end
-- Ability kinds struck with the body or the weapon in hand: a parry stops them too (server/Defense.luau).
local MELEE = { charge = true, whirl = true, smash = true, bite = true, grab = true }
function Heroes.melee(hero, a): boolean
	return MELEE[a.kind] or (a.kind == "power" and not hero.gun)
end
Heroes.GUN_ONLY = { barrage = true, clip = true } -- ability kinds that load the gun: no use with the sword out

-- Free, or bought (a record in plr's HeroProgress). A faction hero also needs plr to be in its faction (the Faction
-- attribute, server/Standing.luau).
function Heroes.unlocked(hero, plr: Player?): boolean
	local owned = hero.tier == "free" or (plr ~= nil and Progression.of(plr)[hero.id] ~= nil)
	return owned and (not hero.faction or (plr ~= nil and plr:GetAttribute("Faction") == hero.faction))
end

-- The heroes plr has equipped, by priority, up to Config.HeroSlots (the HeroLoadout attribute; Session sets it). The
-- first is the Hero attribute, the one they play.
-- shortcut: only the first is ever played; switching to the others in battle isn't built (Config.HeroSlots is 1).
function Heroes.loadout(plr: Player): { string }
	local first = plr:GetAttribute("Hero") or Heroes.default
	local list = string.split(plr:GetAttribute("HeroLoadout") or first, ",")
	return if list[1] == first then list else { first } -- Hero was set elsewhere since (a city server, a left faction)
end
Heroes.legends = {} -- their names, for whoever needs one
for _, h in Heroes.list do
	if h.legendary then
		table.insert(Heroes.legends, h.name)
	end
end
assert(Heroes.byId[Heroes.default] and Heroes.unlocked(Heroes.byId[Heroes.default]), "default hero must exist and be free")

-- Ranged heroes aim through a reticle this high up the screen (0 top, 1 bottom), not the centre: the camera looks
-- down past the hero, at the ground close ahead. ShiftLock draws it there, Hero.client aims through it.
Heroes.GUN_AIM_Y = 0.3

Heroes.drillGunner = table.clone(Heroes.byId.ace)
Heroes.drillGunner.hp = 26
wield(Heroes.drillGunner, "Gun") -- the tutorial counts its 12 rounds (Drill)
Heroes.drillGunner.weapons = {right="Gun"}
Heroes.drillSword = table.clone(Heroes.drillGunner)
wield(Heroes.drillSword, "Sword")
Heroes.drillSword.weapons = {right="Sword"}

-- The hero a player is fighting as right now: in Proving Grounds any hero can be tried, locked ones included.
function Heroes.active(plr: Player)
	local id = if plr:GetAttribute("Mode") == "ProvingGrounds" then plr:GetAttribute("TrialHero") else nil
	local h = Heroes.byId[id or plr:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
	if h.id=="ace" and plr:GetAttribute("DrillSword")~=nil then
		return if plr:GetAttribute("DrillSword") then Heroes.drillSword else Heroes.drillGunner
	end
	if plr:GetAttribute("Mode") ~= "ProvingGrounds" then
		h = Heroes.equipped(plr, h) -- (the Proving Grounds try every hero as it comes)
	end
	h = h.kits and h.kits[plr:GetAttribute("Kit")] or h
	if h.secondary and plr:GetAttribute("Secondary") then return h.secondary end
	return h
end

-- That hero with what the player has bought for it (skills, weapon upgrades), as the server has it fight. The Proving
-- Grounds try every hero as it comes.
function Heroes.mine(plr: Player)
	local h = Heroes.active(plr)
	return if plr:GetAttribute("Mode") == "ProvingGrounds" then h else Progression.apply(plr, h)
end

local templates = script.Parent.Models.Heroes
local function template(hero): Instance?
	return if hero.model then script.Parent.Models.Bugs:FindFirstChild(hero.model) else templates:FindFirstChild(hero.template or hero.id)
end
for _, h in Heroes.list do
	local m = template(h)
	assert(m and m:FindFirstChild("Body"), "missing hero model with a Body part: " .. (h.model or h.id))
	Gear.check(h.id, h.weapons, h.armor)
end

-- The back banner (hero.banner, Progression.banners): a copy of the old Ant Captain's (Models/Bugs/Creep Flag), standing on
-- the hero's back. The Captain's own war flag just changes color. Its parts get their own names, so BugAnim's poses and the team color skip them.
local BACK_FLAG = script.Parent.Models.Bugs:FindFirstChild("CreepFlag", true) :: BasePart
assert(BACK_FLAG and BACK_FLAG:FindFirstChild("Banner"), "Models/Bugs needs a CreepFlag with a Banner (hero banners copy it)")
local function wearBanner(m: Model, color: Color3)
	local flag, cloth = Heroes.buildBanner(color)
	local back = (m:FindFirstChild("Back", true) or m:FindFirstChild("Body")) :: BasePart
	local k = back.Size.Y / 1.5 -- the flag was made for a Body of 1.5 studs
	flag:ScaleTo(k)
	local pole = flag.PrimaryPart :: BasePart
	local off = pole.CFrame:PointToObjectSpace(cloth.Position)
	-- Turned so the cloth spreads across the hero's back, its middle over the spine.
	local at = back.Position + Vector3.new(-math.sqrt(off.X ^ 2 + off.Z ^ 2), pole.Size.Y * 0.45, back.Size.Y * 0.55)
	flag:PivotTo(CFrame.new(at) * CFrame.Angles(0, math.atan2(off.Z, off.X), 0))
	pole.Parent = m
	flag:Destroy()
end

-- The banner by itself, anchored and upright at the origin, and its cloth.
function Heroes.buildBanner(color: Color3): (Model, BasePart)
	local flag = Instance.new("Model")
	local pole = BACK_FLAG:Clone()
	local cloth = pole:FindFirstChild("Banner") :: BasePart
	pole.Name, cloth.Name, cloth.Color = "BackBanner", "BackCloth", color
	local mark = pole:FindFirstChild("Mark", true)
	if mark then
		mark.Name = "BackMark"
	end
	pole.Parent = flag
	flag.PrimaryPart = pole
	for _, p in flag:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
		end
	end
	flag:PivotTo(CFrame.identity)
	return flag, cloth
end

-- A fresh copy of the hero's model (src/shared/Models/Heroes/<id>.rbxmx, or its borrowed bug model; a unit's too): standing on
-- y = 0, facing -Z, all parts anchored.
function Heroes.buildModel(hero): Model
	local m
	if hero.model then
		m = Units.build(hero)
	else
		m = (template(hero) :: Model):Clone()
		Gear.equip(m, hero.weapons, hero.armor)
	end
	m.PrimaryPart = m.Body -- hero select spins the model around its pivot
	if hero.model then
		-- A bug model isn't saved at the origin (the Flea's sits at 54, 0, 48): centre its Body there, feet on y = 0.
		-- Lowest point over every part in world space: GetBoundingBox leans with the tilted Body, which sank the feet.
		local bottom = math.huge
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				local c, s = p.CFrame, p.Size / 2
				bottom = math.min(bottom, c.Y - math.abs(c.XVector.Y) * s.X - math.abs(c.YVector.Y) * s.Y - math.abs(c.ZVector.Y) * s.Z)
			end
		end
		local at = m.Body.Position
		m:PivotTo(m:GetPivot() - Vector3.new(at.X, bottom, at.Z))
	end
	if hero.drawn and not hero.weapons and hero.arsenal.Melee ~= hero.drawn.weapon then
		Gear.redraw(m, hero.arsenal.Melee, hero.drawn)
	end
	if hero.id=="clovis" or hero.id=="astra" then
		local function feature(size,frame,color)
			local p=Instance.new("Part")
			p.Name="Carapace"
			p.Shape=Enum.PartType.Ball
			p.Size,p.CFrame,p.Color=size,frame,color
			p.CanCollide,p.CanQuery,p.CanTouch=false,false,false
			p.Parent=m
		end
		local body=m.Body
		local at=CFrame.new(body.Position)
		local v=Vector3.new
		if hero.id=="clovis" then
			local shell=Color3.fromRGB(49,36,65)
			body.Color=shell
			feature(v(1.8,1.45,2),at*CFrame.new(0,0,1),shell)
			for _,side in {-1,1} do
				for j=0,2 do
					feature(v(.2,.2,.2),at*CFrame.new(side*(.18+j*.2),.7-j*.07,-body.Size.Z*.48),Color3.fromRGB(249,85,54))
				end
				for j=0,2 do
					local joint=body.Position+v(side*1.65,.55,j-.2)
					local foot=body.Position+v(side*2.3,-body.Position.Y+.1,1.5*j-.6)
					for _,endAt in {body.Position,foot} do
						feature(v(.17,.17,(endAt-joint).Magnitude+.14),CFrame.lookAt((joint+endAt)/2,endAt),shell)
					end
				end
			end
		else
			for _,side in {-1,1} do
				for j=0,1 do
					feature(v(1.9,3-j,.24),at*CFrame.new(side*(1.3-j*.25),1-j*1.6,.75)*CFrame.Angles(0,side*-.35,side*(-.7+j*1.3)),if j==0 then Color3.fromRGB(214,197,244) else Color3.fromRGB(128,107,177))
				end
			end
		end
	end
	local banner = Progression.bannerById[hero.banner or ""]
	local own = hero.model == "Ant Captain" -- his snail carries a war flag already
	if banner and not own then
		wearBanner(m, banner.color)
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true -- a borrowed bug model has loose parts (bugs weld them in BugView)
			if p.Name == "Banner" then
				p.Color = if banner and own then banner.color else Config.Flags.ally -- heroes fly the player's team flag
			elseif p.Name == "TeamBand" then
				p.Color = Config.Flags.ally
			end
		end
	end
	return m
end

return Heroes
