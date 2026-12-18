-- Hero roster. shortcut: 7 placeholder heroes with placeholder models; swap in the real 39-hero roster and art once we have them.
local Config = require(script.Parent.Config)
local Keywords = require(script.Parent.Keywords)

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

-- tier: "free" (from first launch), "grind" (earned by playing) or "pass" (Robux game pass), per the design doc.
-- sway: running, radians the body turns with the arms (twist) and rocks side to side (roll); BugAnim.
Heroes.list = {
	{
		id = "kett", name = "Kett", title = "Beetle Guard", tier = "free",
		keywords = { "Insect", "Large", "Armored" },
		hp = 160, damage = 20, ap = 1, lightArmor = 3, heavyArmor = 1, mass = 12, heft = 5,
		model = "Beetle",
		voice = BEETLE_VOICE,
		-- Keyframed attack (PoseSwing): seconds into the swing at which it reaches each pose of Poses/Beetle.luau. The
		-- branch is the hitbox, from mid to finish; it holds the end until hold and is back in idle by back.
		poses = { name = "Beetle", windup = 0.22, mid = 0.32, finish = 0.42, hold = 0.55, back = 1.0 },
		-- Walking chest first (BugAnim): these parts lean forward (radians), and in step with the legs the shoulders
		-- swing back and forth (swing, about the vertical) and the chest sways left and right (sway). The arms ride it.
		-- tempo: how fast he steps (legs, chest and arms together), as a fraction of the usual walk.
		chest = { parts = { "LowerBack", "Back", "LeftShoulder", "RightShoulder" }, lean = 0.12, swing = 0.15, sway = 0.06, tempo = 0.5 },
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
		id = "drum", name = "Drum", title = "Dung Roller", tier = "grind",
		keywords = { "Insect", "Large", "Armored" },
		hp = 200, damage = 16, ap = 0, lightArmor = 4, heavyArmor = 2, mass = 8, heft = 6,
		color = Color3.fromRGB(90, 60, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "nix", name = "Nix", title = "Weevil Sapper", tier = "grind",
		keywords = { "Insect", "Medium", "Sieger" },
		hp = 120, damage = 26, ap = 6, lightArmor = 1, heavyArmor = 0, mass = 4, heft = 4,
		color = Color3.fromRGB(110, 100, 130), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "oru", name = "Oru", title = "Stag Warden", tier = "pass",
		keywords = { "Insect", "Large", "Armored" },
		hp = 180, damage = 28, ap = 3, lightArmor = 3, heavyArmor = 2, mass = 7, heft = 8,
		color = Color3.fromRGB(120, 40, 30), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "lumen", name = "Lumen", title = "Moth Seer", tier = "pass",
		keywords = { "Insect", "Medium" },
		hp = 100, damage = 30, ap = 5, lightArmor = 0, heavyArmor = 0, mass = 3, heft = 3,
		color = Color3.fromRGB(210, 200, 170), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- Ranged heroes: gun replaces the sword. Each click shoots where you point (Abilities.shoot): shell, shellSpeed,
	-- splash and lob as for bugs (Config.Enemies), out to `range` studs, every `rate` seconds, `clip` shots and
	-- then `reload` seconds to refill. Damage and armor piercing are the hero's.
	-- model: borrows a bug's model (Models/Bugs), at its own size.
	{
		id = "ace", name = "Ace", title = "Ant Gunner", tier = "free",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 120, damage = 9, ap = 2, lightArmor = 2, heavyArmor = 0, mass = 4,
		model = "Ant Warrior",
		voice = ANT_VOICE,
		color = Color3.fromRGB(200, 170, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 150, range = 40, rate = 0.25, clip = 12, reload = 2 },
	},
	{
		id = "maus", name = "Maus", title = "Ant Bombardier", tier = "free",
		keywords = { "Insect", "Medium", "Mortar" },
		hp = 130, damage = 30, ap = 4, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant Warrior",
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
		gun = { shell = 3, shellSpeed = 180, range = 60, rate = 0.25, clip = 120, reload = 6, muzzle = "Top Barrel" },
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
			{ name = "Army of Platoons", platoons = 100 },
		},
		color = Color3.fromRGB(150, 60, 40),
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- Fliers, bees and ants. look: a stand-in made from the borrowed model (StandIns.dress). Passives (Abilities and
	-- HeroFlight.client): flight, hold Jump FLIGHT_HOLD seconds to fly for `time` seconds at `speed`, then glide down;
	-- burn, while flying, enemies within `radius` burn for `burnFor` seconds at `burn` damage a second; toughness,
	-- damage taken is multiplied by it; splash, each enemy a basic attack hits also hits those within that many studs;
	-- escort, keeps up to `max` of that unit with him, one more every `every` seconds; presence, Ant creeps within
	-- `radius` deal and move +presence (a fraction) more and mend `mend` HP a second up to +presence of their HP.
	{
		id = "dalgo", name = "Dalgo", title = "Fire Moth", tier = "free",
		keywords = { "Insect", "Medium" },
		hp = 120, damage = 14, ap = 3, lightArmor = 1, heavyArmor = 0, mass = 4,
		model = "Ant Warrior", voice = ANT_VOICE,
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
		model = "Beetle", voice = BEETLE_VOICE,
		look = {
			color = Color3.fromRGB(240, 200, 40), wings = Color3.fromRGB(220, 230, 255), drop = { "Weapon" }, -- he punches
			colors = { Head = Color3.fromRGB(25, 25, 25), ["Left Eyelid"] = Color3.fromRGB(25, 25, 25), ["Right Eyelid"] = Color3.fromRGB(25, 25, 25) },
		},
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = { { name = "Flight", flight = { time = 30, speed = 20 } }, { name = "Brawler", toughness = 0.9, splash = 5 } },
	},
	-- alt: Weapon Swap flips her between this (sword) and alt's fields laid over it (gun), Heroes.active.
	{
		id = "sara", name = "Sara", title = "Bee Captain", tier = "free",
		keywords = { "Insect", "Large", "Bee" },
		hp = 200, damage = 22, ap = 2, lightArmor = 0, heavyArmor = 0, mass = 8, heft = 7,
		model = "Ant Warrior", voice = ANT_VOICE,
		look = { color = Color3.fromRGB(240, 200, 40), colors = { Head = Color3.fromRGB(25, 25, 25) }, wings = Color3.fromRGB(220, 230, 255), sword = true, gun = true },
		color = Color3.fromRGB(240, 200, 40),
		sway = { twist = 0.024, roll = 0.008 },
		passives = {
			{ name = "Flight", flight = { time = 30, speed = 40 } },
			{ name = "Morale Boost", radius = 50, regen = 1 },
			{ name = "Army of Platoons", platoons = 100 },
		},
		alt = { gun = { shell = 2, shellSpeed = 150, range = 40, rate = 0.25, clip = 12, reload = 2 } },
	},
	-- Lightning: his abilities are electric blue (color), his dashes and strikes forking bolts (bolts, Abilities).
	{
		id = "kaido", name = "Kaido", title = "Bee Prince", tier = "free",
		keywords = { "Insect", "Large", "Armored", "Bee", "Royalty" },
		hp = 360, damage = 30, ap = 3, lightArmor = 6, heavyArmor = 4, mass = 12, heft = 10,
		model = "Beetle", voice = BEETLE_VOICE,
		look = {
			scale = 1.5, color = Color3.fromRGB(240, 200, 40), wings = Color3.fromRGB(220, 230, 255), drop = { "Weapon" },
			colors = { Head = Color3.fromRGB(25, 25, 25), ["Left Eyelid"] = Color3.fromRGB(25, 25, 25), ["Right Eyelid"] = Color3.fromRGB(25, 25, 25) },
		},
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
		hp = 420, damage = 34, ap = 3, lightArmor = 8, heavyArmor = 14, mass = 14, heft = 12,
		model = "Ant Warrior", voice = ANT_VOICE,
		look = { scale = 1.6, color = Color3.fromRGB(45, 30, 50), sword = true },
		color = Color3.fromRGB(200, 160, 60),
		sway = { twist = 0.024, roll = 0.008 },
		army = 10000, -- his creep cap: all his creeps (escorts aside) are his wing's, run by its own general; his Rally overrides it (Wing.luau)
		passives = {
			{ name = "Major Escorts", escort = "Ant Major", max = 5, every = 20 },
			{ name = "Royal Presence", radius = 100, presence = 0.1, mend = 1 },
		},
	},
	-- Faction heroes (Factions.luau): only members of `faction` may pick them. Each summons its faction's unit.
	-- shortcut: all borrow the Ant Warrior model and a gun kit; give each its own model and kit with the faction art.
	{
		id = "vashka", name = "Vashka", title = "Queensguard Captain", tier = "free", faction = "ant",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 140, damage = 10, ap = 2, lightArmor = 3, heavyArmor = 1, mass = 5,
		model = "Ant Warrior", voice = ANT_VOICE, color = Color3.fromRGB(60, 50, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 150, range = 40, rate = 0.25, clip = 12, reload = 2 },
	},
	{
		id = "zell", name = "Zell", title = "Royal Lancer", tier = "free", faction = "bee",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 110, damage = 12, ap = 4, lightArmor = 1, heavyArmor = 0, mass = 3,
		model = "Ant Warrior", color = Color3.fromRGB(230, 180, 30),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 200, range = 45, rate = 0.3, clip = 10, reload = 2 },
	},
	{
		id = "nim", name = "Nim", title = "Kaiju Rider", tier = "free", faction = "flea",
		keywords = { "Insect", "Small", "Gunner" },
		hp = 100, damage = 8, ap = 1, lightArmor = 0, heavyArmor = 0, mass = 2,
		model = "Ant Warrior", color = Color3.fromRGB(150, 90, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 1.5, shellSpeed = 140, range = 35, rate = 0.2, clip = 15, reload = 2 },
	},
	{
		id = "silk", name = "Silk", title = "Conclave Puppeteer", tier = "free", faction = "spider",
		keywords = { "Insect", "Medium", "Gunner" },
		hp = 115, damage = 11, ap = 2, lightArmor = 1, heavyArmor = 0, mass = 4,
		model = "Ant Warrior", color = Color3.fromRGB(110, 40, 120),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 150, range = 40, rate = 0.3, clip = 10, reload = 2 },
	},
	{
		id = "brask", name = "Brask", title = "Republic Engineer", tier = "free", faction = "rodent",
		keywords = { "Mammal", "Medium", "Gunner" },
		hp = 130, damage = 12, ap = 4, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant Warrior", color = Color3.fromRGB(120, 120, 130),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 180, range = 45, rate = 0.25, clip = 12, reload = 2.5 },
	},
}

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
	ace = { kind = "summon", name = "Rifle Block", cooldown = 25, unit = "Rifle Flea", count = 20, life = 30 },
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
	zell = { kind = "summon", name = "Drone Flight", cooldown = 25, unit = "Hive Drone", count = 20, life = 30 },
	nim = { kind = "summon", name = "Shake the Fur", cooldown = 25, unit = "Gnat Swarmer", count = 30, life = 30 },
	silk = { kind = "summon", name = "Pull the Strings", cooldown = 25, unit = "Thrall", count = 20, life = 30 },
	brask = { kind = "summon", name = "Muster the Troopers", cooldown = 25, unit = "Rat Trooper", count = 15, life = 30 },
	-- Abilities that take a spot (bomb, wall, hole, leap) go where the player points, out to `range` (ahead for AI).
	-- descent: up `height` and slam down, `radius` around, hurting yourself `self`. bomb: lob `shot` (a gun shell, as
	-- Maus fires). wall: a wall of fire `length` long across your aim for `life` seconds; enemies in it take `damage` a
	-- second and burn (as Fierce Wings) for `burnFor` more. counter: for `window` seconds the next melee hit on you is
	-- blocked and struck back at `mul` its damage; shots in that time fly back at their shooters. charge with `speed`:
	-- travels at that many studs a second instead of at once; `push`: throws everything along the dash. will: stuns
	-- bugs within `radius` without the Bee or Royalty keyword, allies `ally` seconds and enemies `enemy`. grab: seize
	-- the nearest enemy within `reach` ahead, throw it up and dash into it `hits` times (the last `slam` damage, back
	-- down), then crash on it for `finish` within `radius`. swap: flip the hero's weapon (hero.alt). summon `atBase`:
	-- they come from the stash, `count` of them a few at a time, to your rally (with hero.army: into his wing, Wing.luau). hole: an ant hole for `life` seconds
	-- sending `per` of `unit` every `every` seconds, `max` standing per hero. leap: jump with your escorts, a
	-- shockwave where each lands. claim: enemy Ant blocks within `radius` (Majors and captains aside) join you.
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
	mereum = {
		{ kind = "summon", name = "Comrades", cooldown = 60, unit = "Ant Warrior", count = 100, atBase = true },
		{ kind = "hole", name = "Ant Hole", cooldown = 15, range = 60, life = 120, every = 4, per = 2, max = 3, unit = "Ant Warrior" },
		{ kind = "leap", name = "Leap", cooldown = 12, range = 40, radius = 12, damage = 50, ap = 3, heft = 20 },
		{ kind = "smash", name = "Sovereign Gale", cooldown = 18, distance = 100, width = 30, speed = 60, damage = 40, ap = 2, heft = 25 },
		{ kind = "claim", name = "Royal Claim", cooldown = 180, radius = 100 },
	},
}
-- The Bee Captain: Weapon Swap, then all of the Ant Captain's.
ABILITIES.sara = { { kind = "swap", name = "Weapon Swap", cooldown = 1 }, table.unpack(ABILITIES.captain) }

Heroes.byId = {}
for _, h in Heroes.list do
	Heroes.byId[h.id] = h
	h.command = h.command or 100 -- most creeps this hero commands; give a hero its own `command` above to change it
	local a = assert(ABILITIES[h.id], "hero has no ability: " .. h.id)
	h.abilities = if a.kind then { a } else a
	h.ability = h.abilities[1] -- the one on E
	-- mass: pushes lighter bodies aside (half of it against enemies); heft: its basic attack's weapon. Rules.luau.
	assert(h.mass and (h.heft or h.gun), "hero needs mass and heft (or a gun): " .. h.id)
	for _, ab in h.abilities do
		local hits = not table.find({ "summon", "barrage", "flag", "rush", "clip", "roll", "hunker", "bomb", "wall", "counter", "will", "swap", "hole", "claim" }, ab.kind)
		assert(ab.heft or not hits, "hero ability needs a heft: " .. h.id .. " " .. ab.name)
	end
	assert(not h.slam or h.poses, "a slam plays through PoseSwing, so the hero needs poses: " .. h.id)
	assert(h.sway and h.sway.twist and h.sway.roll, "hero needs sway = { twist, roll }: " .. h.id)
	Keywords.check(h.id, h.keywords)
	assert(not h.faction or require(script.Parent.Factions).byId[h.faction], "unknown faction on hero " .. h.id)
	h.toughness = 1 -- damage taken is multiplied by this (Bugs.luau, HeroBody falls)
	for _, p in h.passives or {} do
		h.toughness = p.toughness or h.toughness
		h.flight = p.flight or h.flight -- HeroFlight.client, HeroBody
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

-- shortcut: only free heroes unlock; earning grind heroes and checking game passes isn't wired up yet.
-- A faction hero also needs plr to be in its faction (the Faction attribute, server/Standing.luau).
function Heroes.unlocked(hero, plr: Player?): boolean
	return hero.tier == "free" and (not hero.faction or (plr ~= nil and plr:GetAttribute("Faction") == hero.faction))
end
assert(Heroes.byId[Heroes.default] and Heroes.unlocked(Heroes.byId[Heroes.default]), "default hero must exist and be free")

-- Ranged heroes aim through a reticle this high up the screen (0 top, 1 bottom), not the centre: the camera looks
-- down past the hero while shots go out level. ShiftLock draws it there, Hero.client aims through it.
Heroes.GUN_AIM_Y = 0.3

-- The hero a player is fighting as right now: in Proving Grounds any hero can be tried, locked ones included.
function Heroes.active(plr: Player)
	local id = if plr:GetAttribute("Mode") == "ProvingGrounds" then plr:GetAttribute("TrialHero") else nil
	local h = Heroes.byId[id or plr:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
	return if h.alt and plr:GetAttribute("AltWeapon") then h.alt else h -- Weapon Swap (Abilities) sets AltWeapon
end

local templates = script.Parent.Models.Heroes
local function template(hero): Instance?
	return if hero.model then script.Parent.Models.Bugs:FindFirstChild(hero.model) else templates:FindFirstChild(hero.id)
end
for _, h in Heroes.list do
	local m = template(h)
	assert(m and m:FindFirstChild("Body"), "missing hero model with a Body part: " .. (h.model or h.id))
end

-- A fresh copy of the hero's model (src/shared/Models/Heroes/<id>.rbxmx, or its borrowed bug model): standing on
-- y = 0, facing -Z, all parts anchored.
function Heroes.buildModel(hero): Model
	local m = (template(hero) :: Model):Clone()
	if hero.look then
		require(script.Parent.StandIns).dress(m, hero.look)
	end
	m.PrimaryPart = m.Body -- hero select spins the model around its pivot
	if hero.model then
		-- A bug model isn't saved at the origin (the Ant Warrior's sits at 60, 0, 48): centre its Body there, feet on y = 0.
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
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true -- a borrowed bug model has loose parts (bugs weld them in BugView)
			if p.Name == "Banner" then
				p.Color = Config.Flags.ally -- heroes fly the player's team flag
			end
		end
	end
	return m
end

return Heroes
