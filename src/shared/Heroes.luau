-- Hero roster. shortcut: 7 placeholder heroes with placeholder models; swap in the real 39-hero roster and art once we have them.
local Config = require(script.Parent.Config)
local Keywords = require(script.Parent.Keywords)
local Progression = require(script.Parent.Progression)
local Gear = require(script.Parent.Gear)
local Units = require(script.Parent.Units)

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

-- tier: "free" (from first launch) or "grind": bought for `price` Coin (Progression.luau) once the player has `bxp` battle experience.
-- sway: running, radians the body turns with the arms (twist) and rocks side to side (roll); BugAnim.
Heroes.list = {
	{
		id = "kett", name = "Kett", title = "Beetle Guard", tier = "free",
		keywords = { "Insect", "Large", "Armored" },
		hp = 160, damage = 20, ap = 1, lightArmor = 3, heavyArmor = 1, mass = 12, heft = 5,
		voice = BEETLE_VOICE, -- his model and swing are built by tools/build-beetle.py
		-- Keyframed attack (PoseSwing): seconds into the swing at which it reaches each pose of Poses/Kett.luau. The
		-- branch is the hitbox, from mid to finish; it holds the end until hold and is back in idle by back.
		poses = { name = "Kett", windup = 0.22, mid = 0.32, finish = 0.42, hold = 0.55, back = 1.0 },
		color = Color3.fromRGB(70, 110, 60), -- tints ability effects
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "sira", name = "Sira", title = "Mantis Blade", tier = "free",
		keywords = { "Insect", "Medium" },
		hp = 110, damage = 32, ap = 2, lightArmor = 1, heavyArmor = 0, mass = 4, heft = 5,
		color = Color3.fromRGB(140, 200, 80), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "vey", name = "Vey", title = "Firefly Scout", tier = "free",
		keywords = { "Insect", "Small" },
		hp = 90, damage = 22, ap = 4, lightArmor = 0, heavyArmor = 0, mass = 3, heft = 3,
		color = Color3.fromRGB(60, 50, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "drum", name = "Drum", title = "Dung Roller", tier = "grind", price = 3000, bxp = 150,
		keywords = { "Insect", "Large", "Armored" },
		hp = 200, damage = 16, ap = 0, lightArmor = 4, heavyArmor = 2, mass = 8, heft = 6,
		color = Color3.fromRGB(90, 60, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "nix", name = "Nix", title = "Weevil Sapper", tier = "grind", price = 5000, bxp = 400,
		keywords = { "Insect", "Medium", "Sieger" },
		hp = 120, damage = 26, ap = 6, lightArmor = 1, heavyArmor = 0, mass = 4, heft = 4,
		color = Color3.fromRGB(110, 100, 130), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "oru", name = "Oru", title = "Stag Warden", tier = "grind", price = 10000, bxp = 900,
		keywords = { "Insect", "Large", "Armored" },
		hp = 180, damage = 28, ap = 3, lightArmor = 3, heavyArmor = 2, mass = 7, heft = 8,
		color = Color3.fromRGB(120, 40, 30), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "lumen", name = "Lumen", title = "Moth Seer", tier = "grind", price = 15000, bxp = 1500,
		keywords = { "Insect", "Medium" },
		hp = 100, damage = 30, ap = 5, lightArmor = 0, heavyArmor = 0, mass = 3, heft = 3,
		color = Color3.fromRGB(210, 200, 170), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- Ranged heroes: gun replaces the sword. Each click shoots where you point (Abilities.shoot): shell, shellSpeed,
	-- splash and lob as for bugs (Config.Enemies), out to `range` studs, every `rate` seconds, `clip` shots and
	-- then `reload` seconds to refill. Damage and armor piercing are the hero's.
	-- model: the character model he borrows (Models/Bugs), at its own size. weapons, armor: as a unit's (Units.luau).
	{
		id = "ace", name = "Ace", title = "Ant Gunner", tier = "free",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 120, damage = 9, ap = 2, lightArmor = 2, heavyArmor = 0, mass = 4,
		model = "Ant", weapons = { right = "Gun" },
		voice = ANT_VOICE,
		color = Color3.fromRGB(200, 170, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 90, range = 40, rate = 0.25, clip = 12, reload = 2 },
	},
	{
		id = "maus", name = "Maus", title = "Ant Bombardier", tier = "free",
		keywords = { "Insect", "Medium", "Mortar" },
		hp = 130, damage = 30, ap = 4, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant", weapons = { right = "Gun" },
		voice = ANT_VOICE,
		color = Color3.fromRGB(110, 90, 70),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 15, shellSpeed = 45, splash = 7, lob = true, range = 45, rate = 0.4, clip = 1, reload = 2.5 },
	},
	-- A gigantic autocannon. muzzle: shots leave from the hero model's part of that name (the front-most, its top barrel),
	-- else the root. settle passive (Abilities): it fires only after standing still that many seconds.
	{
		id = "pillbug", name = "Pillbug", title = "Pillbug Autocannon", tier = "free",
		keywords = { "Insect", "Large", "Heavily Armored", "Gunner" },
		hp = 200, damage = 8, ap = 2, lightArmor = 4, heavyArmor = 2, mass = 10,
		model = "Pillbug",
		color = Color3.fromRGB(120, 120, 130),
		sway = { twist = 0.024, roll = 0.008 },
		heavyGun = true, -- BugAnim: walking, the gun bobs up and down instead of swinging
		passives = { { name = "Mobile Turret", settle = 2 } },
		gun = { shell = 3, shellSpeed = 110, range = 60, rate = 0.25, clip = 120, reload = 6, muzzle = "Top Barrel" },
	},
	-- Rides a war snail (the model's Snail group; BugAnim slithers it and sways the shell, the Ant group rides on top).
	-- poses: his hammer swing, right to left in front of him (as Kett's, PoseSwing); slam: the Smash, the same way
	-- (keys slamwindup, slammid, slamfinish of Poses/AntCaptain.luau). lookAround: standing, he turns his head to
	-- look over his troops (BugAnim). passives (Abilities): with `regen`, creeps within `radius` regen that many HP a
	-- second; with `platoons`, summons that stay (Comrades) go up to that many platoons (Config.Platoon.size each)
	-- instead of stopping at `command`, which still caps the creeps the stash sends him.
	{
		id = "captain", name = "Captain", title = "Army Ant Captain", tier = "free",
		keywords = { "Insect", "Large", "Armored" },
		hp = 220, damage = 24, ap = 2, lightArmor = 3, heavyArmor = 1, mass = 10, heft = 8,
		model = "Ant Captain",
		voice = ANT_VOICE,
		poses = { name = "AntCaptain", windup = 0.25, mid = 0.35, finish = 0.47, hold = 0.6, back = 1.0 },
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
		hp = 120, damage = 14, ap = 3, lightArmor = 1, heavyArmor = 0, mass = 4,
		model = "Ant", voice = ANT_VOICE,
		look = { color = Color3.fromRGB(190, 40, 30), wings = Color3.fromRGB(255, 150, 60) },
		color = Color3.fromRGB(255, 110, 30),
		sway = { twist = 0.024, roll = 0.008 },
		passives = { { name = "Flight", flight = { time = 30, speed = 40 } }, { name = "Fierce Wings", burn = 1, radius = 4, burnFor = 4 } },
		-- A magician: fireballs from his hand, bursting on the first enemy in their path (blast).
		gun = { shell = 2, shellSpeed = 90, splash = 2.5, blast = true, color = Color3.fromRGB(255, 120, 30), range = 45, rate = 0.45, clip = 10, reload = 1.5 },
	},
	{
		id = "kleet", name = "Kleet", title = "RumbleBee", tier = "free",
		keywords = { "Insect", "Large", "Bee" },
		hp = 190, damage = 22, ap = 2, lightArmor = 2, heavyArmor = 1, mass = 9, heft = 9,
		voice = BEETLE_VOICE, -- his model is built by tools/build-bumblebee.py; he punches
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = { { name = "Flight", flight = { time = 30, speed = 20 } }, { name = "Brawler", toughness = 0.9, splash = 5 } },
	},
	-- alt: Weapon Swap flips her between this (sword) and alt's fields laid over it (gun), Heroes.active.
	{
		id = "sara", name = "Sara", title = "Bee Captain", tier = "free",
		keywords = { "Insect", "Large", "Bee" },
		hp = 200, damage = 22, ap = 2, lightArmor = 0, heavyArmor = 0, mass = 8, heft = 7,
		model = "Bee", voice = ANT_VOICE,
		weapons = { right = "Sword", left = "Gun" }, -- the arm with the one she's using strikes
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = {
			{ name = "Flight", flight = { time = 30, speed = 40 } },
			{ name = "Morale Boost", radius = 50, regen = 1 },
			{ name = "Army of Platoons", platoons = 10 },
		},
		alt = { gun = { shell = 2, shellSpeed = 90, range = 40, rate = 0.25, clip = 12, reload = 2 } },
	},
	-- Lightning: his abilities are electric blue (color), his dashes and strikes forking bolts (bolts, Abilities).
	{
		id = "kaido", name = "Kaido", title = "Bee Prince", tier = "free",
		keywords = { "Insect", "Large", "Armored", "Bee", "Royalty" },
		hp = 360, damage = 30, ap = 3, lightArmor = 6, heavyArmor = 4, mass = 12, heft = 10,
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
		id = "mereum", name = "Mereum", title = "Ant King", tier = "free",
		keywords = { "Insect", "Large", "Heavily Armored", "Ant", "Royalty" },
		hp = 210, damage = 34, ap = 3, lightArmor = 8, heavyArmor = 12, mass = 14, heft = 12,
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
	-- Faction heroes (Factions.luau): only members of `faction` may pick them. Each summons its faction's unit.
	-- shortcut: all borrow the Ant model and a gun kit; give each its own model and kit with the faction art.
	{
		id = "vashka", name = "Vashka", title = "Queensguard Captain", tier = "free", faction = "ant",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 140, damage = 10, ap = 2, lightArmor = 3, heavyArmor = 1, mass = 5,
		model = "Ant", weapons = { right = "Gun" }, voice = ANT_VOICE, color = Color3.fromRGB(60, 50, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 90, range = 40, rate = 0.25, clip = 12, reload = 2 },
	},
	{
		id = "zell", name = "Zell", title = "Royal Lancer", tier = "free", faction = "bee",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 110, damage = 12, ap = 4, lightArmor = 1, heavyArmor = 0, mass = 3,
		model = "Ant", weapons = { right = "Gun" }, color = Color3.fromRGB(230, 180, 30),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 150, piercing = true, range = 45, rate = 0.3, clip = 10, reload = 2 },
	},
	{
		id = "nim", name = "Nim", title = "Kaiju Rider", tier = "free", faction = "flea",
		keywords = { "Insect", "Small", "Gunner" },
		hp = 100, damage = 8, ap = 1, lightArmor = 0, heavyArmor = 0, mass = 2,
		model = "Ant", weapons = { right = "Gun" }, color = Color3.fromRGB(150, 90, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 1.5, shellSpeed = 85, range = 35, rate = 0.2, clip = 15, reload = 2 },
	},
	{
		id = "silk", name = "Silk", title = "Conclave Puppeteer", tier = "free", faction = "spider",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 115, damage = 11, ap = 2, lightArmor = 1, heavyArmor = 0, mass = 4,
		model = "Ant", weapons = { right = "Gun" }, color = Color3.fromRGB(110, 40, 120),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 90, range = 40, rate = 0.3, clip = 10, reload = 2 },
	},
	{
		id = "brask", name = "Brask", title = "Republic Engineer", tier = "free", faction = "rodent",
		keywords = { "Mammal", "Medium", "Gunner" },
		hp = 130, damage = 12, ap = 4, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant", weapons = { right = "Gun" }, color = Color3.fromRGB(120, 120, 130),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 110, range = 45, rate = 0.25, clip = 12, reload = 2.5 },
	},
}

-- move (optional): the keyed move (Moves.luau) he makes as he uses it, in place of a swing; for heroes with a keyed walk.
-- Abilities: one per hero, or a list (slot 1 on E or 1, the rest on 2, 3, 4; Hero.client). Kinds:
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
	-- Abilities that take a spot (bomb, wall, hole, and the leap passive) go where the player points, out to `range` (ahead for AI).
	-- descent: up `height` and slam down, `radius` around, hurting yourself `self`. bomb: lob `shot` (a gun shell, as
	-- Maus fires). wall: a wall of fire `length` long across your aim for `life` seconds; enemies in it take `damage` a
	-- second and burn (as Fierce Wings) for `burnFor` more. counter: for `window` seconds the next melee hit on you is
	-- blocked and struck back at `mul` its damage; shots in that time fly back at their shooters. charge with `speed`:
	-- travels at that many studs a second instead of at once; `push`: throws everything along the dash. will: stuns
	-- bugs within `radius` without the Bee or Royalty keyword, allies `ally` seconds and enemies `enemy`. grab: seize
	-- the nearest enemy within `reach` ahead, throw it up and dash into it `hits` times (the last `slam` damage, back
	-- down), then crash on it for `finish` within `radius`. swap: flip the hero's weapon (hero.alt). summon `burrow`
	-- (hero.army only): `count` of them dig up out of the ground on both sides of him, ten at a time, into his wing
	-- (Wing.luau). hole: an ant hole for `life` seconds
	-- sending `per` of `unit` every `every` seconds, `max` standing per hero. claim: enemy
	-- Ant blocks within `radius` (Majors and captains aside) join you.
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
-- The Bee Captain: Weapon Swap, then all of the Ant Captain's.
ABILITIES.sara = { { kind = "swap", name = "Weapon Swap", cooldown = 1 }, table.unpack(ABILITIES.captain) }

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
local function starter(id,name,title,base,kit)
	local h=table.clone(originals[base])
	h.id,h.name,h.title,h.tier=id,name,title,"free"
	h.price,h.bxp,h.template=nil,nil,base
	if id=="gnar" then h.heft=4 end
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
starter("clovis","Clovis","Spider Assassin","sira",{spin,evade,ABILITIES.nix,ward,dash})
starter("gnar","Gnar","Army Ant Ranger","ace",{flare,evade,ward,ABILITIES.nix,ABILITIES.ace})
starter("astra","Astra","Moth Magician","lumen",{moon,flare,ward,evade,ABILITIES.nix})

Heroes.byId = {}
for _, h in Heroes.list do
	Heroes.byId[h.id] = h
	h.command = h.command or 100 -- most creeps this hero commands; give a hero its own `command` above to change it
	local a = assert(ABILITIES[h.id], "hero has no ability: " .. h.id)
	h.abilities = if a.kind then { a } else a
	h.ability = h.abilities[1] -- the one on E
	-- mass: pushes lighter bodies aside (half of it against enemies); heft: its basic attack's weapon. Rules.luau.
	assert(h.tier == "free" or h.price and h.bxp, "a hero that isn't free needs a price and bxp: " .. h.id)
	assert(h.mass and (h.heft or h.gun), "hero needs mass and heft (or a gun): " .. h.id)
	for _, ab in h.abilities do
		local hits = not table.find({ "summon", "barrage", "flag", "rush", "clip", "roll", "hunker", "bomb", "wall", "counter", "will", "swap", "hole", "claim", "wrath" }, ab.kind)
		assert(ab.heft or not hits, "hero ability needs a heft: " .. h.id .. " " .. ab.name)
		assert(not ab.burrow or h.army, "a burrowing summon joins a royal army: " .. h.id)
		assert(not ab.levels or ab ~= h.ability, "slot 1's key can't be held to charge (Hero.client): " .. h.id)
	end
	assert(not h.slam or h.poses, "a slam plays through PoseSwing, so the hero needs poses: " .. h.id)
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
	assert((h.alt ~= nil) == (h.abilities[1].kind == "swap"), "a swap hero needs an alt, and its swap in slot 1: " .. h.id)
	if h.alt then
		-- The other weapon: the same hero with alt's fields over it (alt.gun: she shoots instead of swinging).
		local other = table.clone(h)
		for k, v in h.alt do
			other[k] = v
		end
		other.alt = nil
		h.alt = other
	end
	for _, x in { h, h.alt } do
		if x.gun then
			x.gun.damage, x.gun.ap = x.damage, x.ap -- a shot carries what Bugs.shoot needs
		end
	end
end
Heroes.default = "kett"
for _,id in Heroes.starters do
	local h=Heroes.byId[id]
	local other=table.clone(h)
	if h.gun then
		other.gun=nil
		other.weapons={right="Sword"}
	else
		other.gun=table.clone(Heroes.byId.ace.gun)
		other.gun.damage,other.gun.ap=h.damage,h.ap
		other.poses=nil
		other.weapons={right="Gun"}
	end
	h.secondary=other
end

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
assert(Heroes.byId[Heroes.default] and Heroes.unlocked(Heroes.byId[Heroes.default]), "default hero must exist and be free")

-- Ranged heroes aim through a reticle this high up the screen (0 top, 1 bottom), not the centre: the camera looks
-- down past the hero while shots go out level. ShiftLock draws it there, Hero.client aims through it.
Heroes.GUN_AIM_Y = 0.3

Heroes.drillGunner = table.clone(Heroes.byId.ace)
Heroes.drillGunner.hp = 26
Heroes.drillSword = table.clone(Heroes.drillGunner)
Heroes.drillSword.gun = nil
Heroes.drillSword.weapons = {right="Sword"}
Heroes.drillSword.heft = 4

-- The hero a player is fighting as right now: in Proving Grounds any hero can be tried, locked ones included.
function Heroes.active(plr: Player)
	local id = if plr:GetAttribute("Mode") == "ProvingGrounds" then plr:GetAttribute("TrialHero") else nil
	local h = Heroes.byId[id or plr:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
	if h.id=="ace" and plr:GetAttribute("DrillSword")~=nil then
		return if plr:GetAttribute("DrillSword") then Heroes.drillSword else Heroes.drillGunner
	end
	if h.secondary and plr:GetAttribute("Secondary") then return h.secondary end
	return if h.alt and plr:GetAttribute("AltWeapon") then h.alt else h -- Weapon Swap (Abilities) sets AltWeapon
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

-- The back banner (hero.banner, Progression.banners): a copy of one of the Ant Captain's, standing on the hero's back. The
-- Captain's own two just change color. Its parts get their own names, so BugAnim's poses and the team color skip them.
local BACK_FLAG = script.Parent.Models.Bugs:FindFirstChild("CreepFlag", true) :: BasePart
assert(BACK_FLAG and BACK_FLAG:FindFirstChild("Banner"), "Ant Captain model needs a CreepFlag with a Banner (hero banners copy it)")
local function wearBanner(m: Model, color: Color3)
	local own = false
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Banner" and (p.Parent :: Instance).Name == "CreepFlag" then
			p.Color, own = color, true
		end
	end
	if own then
		return
	end
	local flag, cloth = Heroes.buildBanner(color)
	local back = (m:FindFirstChild("Back", true) or m:FindFirstChild("Body")) :: BasePart
	local k = back.Size.Y / 1.5 -- the Captain's Body is 1.5 studs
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
	if banner then
		wearBanner(m, banner.color)
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true -- a borrowed bug model has loose parts (bugs weld them in BugView)
			if p.Name == "Banner" and not (banner and (p.Parent :: Instance).Name == "CreepFlag") then
				p.Color = Config.Flags.ally -- heroes fly the player's team flag
			end
		end
	end
	return m
end

return Heroes
