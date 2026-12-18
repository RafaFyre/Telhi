-- All tuning in one place. Looks live in the models under src/shared/Models, not here. Enemy list follows the design doc's BH2 roster; stats are placeholders until we pull the real spawn tables.
return {
	AllyFaction = "Telhi",

	-- Each server picks its maps at random from Models/Maps/<mode> (World.pickMap); a city server from its own
	-- Models/Maps/Onslaught/<city id> folder when that has any. For testing, name one here to always play it,
	-- e.g. ForceMap = { Onslaught = "Ruins" }. Maps are made and saved with the Clump Tool plugin.
	ForceMap = {},

	-- Studio only: draw the walkable surfaces near the camera and their links (SurfaceView.client.luau).
	ShowSurfaces = false,

	Stash = { hp = 1000, radius = 6 },

	Hero = { range = 10, cooldown = 0.6 }, -- damage, armor piercing and HP come from the picked hero (Heroes.luau)

	-- Allied creep waves: every `every` seconds each hero gets one creep, up to what that hero commands (Heroes.luau),
	-- and the stash's General gets max(2, ceil(heroes / 2)), up to General.cap.
	-- Each is a random unit marked ally = true below, with its own stats except speed and leash, so it keeps up with you.
	Creep = { every = 1.5, speed = 16, leash = 45 },

	-- A hero's creeps from the stash form up in a platoon block of `size` by the stash, every other one ranged, then
	-- go out to the hero together. Each platoon out shows as a card on that player's Strategic View track.
	Platoon = { name = "Flea Platoon", size = 20, muster = 28 }, -- muster: studs out from the stash's edge it forms at

	-- The stash's General: an allied bug that holds the stash and sends its creeps to intercept threats to the stash
	-- and to rescue heroes in trouble (General.luau). Uses the Sword Flea model with a gold flag.
	General = {
		name = "General", keywords = { "Insect", "Small" }, model = "Sword Flea", flag = Color3.fromRGB(230, 180, 40),
		platform = 3, -- studs high; it stands on a dais by the stash so it's easy to spot
		hp = 300, light = 3, heavy = 1, speed = 0, mass = 3, heft = 3, -- holds its platform; walking off would leave it floating
		damage = 12, ap = 2, range = 4, aggro = 20, attackCooldown = 1, leash = 15,
		cap = 300, -- most creeps it commands at once
		threatRadius = 150, -- enemies this close to the stash are threats
		hurtRate = 0.08, -- a hero losing this share of max HP per second needs help
		surrounded = 5, -- ...or one with this many enemies within 12 studs
	},

	-- Blocks and their generals (Field.luau, cut down from Rafasconquest's land battles). Troops fight in blocks of
	-- `size` bugs, `files` wide (so 2 ranks), `spacing` studs apart, `gap` studs between blocks side by side. An army's
	-- front holds `filesPerWing` blocks per wing; more blocks queue `lineGap` apart behind their file, shooters
	-- `shootBack` apart between the front and the queue. A front block down to `relief` of its bugs swaps with the first
	-- queued block holding at least `fit` of its own. Front blocks march on the enemy and, once one is within `engage`,
	-- close to `contact`. A bug in a block leaves its place only for enemies it reaches within `leash` of it. New bugs
	-- gather at their wing's muster point; a block marches off once full or after `formTime` seconds. Generals stand
	-- `generalBack` behind the middle of their line, further back while an enemy is within `generalSafe`.
	-- hitboxPad: on top of their Body sizes, how far apart enemy bugs keep (Bugs.step), so lines can't walk through.
	-- The band plan (docs/band-plan.md): a block's band from its distance to the nearest hero (the server) or to your
	-- camera (your client). edges: { enter, leave } studs for bands 2-5; past band 5's leave is band 6 (regiments).
	-- liveCap: block members stepped as bugs, server wide, shared evenly by heroes; wakeRate: at most this many go
	-- live (and as many back) a second. detail: the band 2 budget (10 Hz records), shared by players, and each
	-- player's own "Nearby detail" range and defaults. meshCap: the client's "Model distance" (members drawn one by
	-- one before blocks draw whole). regimentAfter: seconds a wing stays past band 5 before it merges.
	Bands = {
		edges = { { 50, 60 }, { 120, 140 }, { 300, 330 }, { 1000, 1100 } },
		liveCap = 2500, wakeRate = 150,
		detail = { budget = 1200, min = 30, max = 150, phone = 40, pc = 60 },
		meshCap = { Low = 1000, Medium = 2500, High = 4000 },
		regimentAfter = 10, splitAt = 1000, regimentRout = 0.6,
		hitShare = 0.6, -- share of a block's shots that land (band 4 volleys)
	},

	Field = {
		size = 20, files = 10, spacing = 5, gap = 6,
		filesPerWing = 3, lineGap = 12, shootBack = 10,
		relief = 0.5, fit = 0.6, engage = 8, contact = 3, leash = 10, formTime = 8,
		generalBack = 25, generalSafe = 30, generalSpeed = 10,
		hitboxPad = 0.5,
	},

	-- Onslaught (city servers): a match always fields this many heroes; AI heroes take the seats players don't.
	-- battles: the battle types an Onslaught server takes turns at, in this order, starting over after each one ends.
	Onslaught = { heroes = 12, battles = { "Siege", "Carnage" } },

	-- Onslaught's Carnage (Director.luau): two armies of armySize creeps each, the Telhi and the Swarm, meet in the
	-- field until one side retreats. Each side is 3 armies (one per x in `armies`) of 3 wings, wingGap apart; each
	-- army's commander (a General-model bug with commanderHp) stands `back` studs behind it. Wings form on their line
	-- (z offsets from the stash) and march on the opposite wing's line. An army whose commander falls routs: it stops
	-- reinforcing and falls back. A side retreats once what it has left (alive + reserves of armies still standing)
	-- drops to `retreatAt` of armySize, if the stash is eaten (the Telhi), or, after maxTime, if it has less left.
	-- shortcut: at most fieldCap of a side are alive at once (fieldCap / 9 per wing); the rest march in as they fall.
	-- Raise it once the bug-count stress test says the server can take more.
	Carnage = {
		firstDelay = 15, maxTime = 1500,
		armySize = 100008, retreatAt = 0.6, -- 100,008 = 9 wings of 11,112
		fieldCap = 12000, burst = 20, spawnEvery = 0.5, -- up to `burst` per wing every spawnEvery seconds (raised for the band plan)
		armies = { -800, 0, 800 }, wingGap = 90, telhiLine = -60, swarmLine = -1000, back = 40,
		commanderHp = 3000,
		tier = 5, -- troops are picked as on this siege wave: every unit unlocked, elites not yet weighted up
	},

	-- Onslaught's siege (Director.luau): the attackers march from 3 camps in waves; the defenders hold the stash.
	-- Wave w's attacking army is attackers + attackersPerWave * (w - 1), and `deploy` of it takes the field. The
	-- attackers call the wave back once what's left of it (on the field + still to come) drops to `retreatAt` of what
	-- deployed, or after maxWaveTime. Hold all `waves` to win.
	-- shortcut: at most fieldCap attackers are alive at once and the rest march in as they fall; raise it once the
	-- bug-count stress test says the server can take more.
	-- Defenders: `defenders` creeps in all (heroes' and the General's). Every creep that takes the field comes out of
	-- that pool, and the pool refills to full at the start of each wave.
	-- Camps and POIs are offsets from the stash (studs). Objectives: during a wave, every `every` seconds one POI is
	-- handed out, of a random kind, for that kind's `last` seconds, and pays its `reward` in supplies:
	--   hold: a hero stands within `radius` with no attacker there for `hold` seconds.
	--   food: a food cache waits at the POI; a hero walks over it (within `pickup`) to carry it and brings it to the
	--         stash. If the carrier falls, the food drops where they fell.
	-- Supplies buy upgrades between waves.
	-- Each camp's attackers march in blocks (Config.Field) under their own general (commanderHp), `campFiles` blocks
	-- across. Kill a camp's general and that camp's attackers fall back; kill all three and the wave is called back.
	War = {
		waves = 10, firstDelay = 10, breakTime = 25, maxWaveTime = 300,
		commanderHp = 1500, campFiles = 5,
		attackers = 6000, attackersPerWave = 2000, deploy = 0.9, retreatAt = 0.22,
		fieldCap = 4000, burst = 40, spawnEvery = 0.5, -- raised from 800 for the band plan; up to `burst` attackers leave the camps every spawnEvery seconds
		defenders = 2000,
		camps = { Vector3.new(-800, 0, -940), Vector3.new(0, 0, -1040), Vector3.new(800, 0, -940) },
		pois = {
			Vector3.new(-740, 0, -480), Vector3.new(-260, 0, -430), Vector3.new(160, 0, -560),
			Vector3.new(860, 0, -560), Vector3.new(570, 0, -330),
		},
		objective = {
			every = 45, radius = 20, hold = 15, pickup = 8,
			kinds = { hold = { last = 60, reward = 4 }, food = { last = 120, reward = 6 } },
		},
		supplyPerWave = 5,
		upgrades = {
			{ id = "Reserves", label = "+500 creep reserves", cost = 5, defenders = 500 },
			{ id = "Fortify", label = "Fortify stash: +500 HP, full repair", cost = 6, stashHp = 500 },
		},
	},

	-- Team flag colors, painted on every Banner part at spawn.
	Flags = { ally = Color3.fromRGB(40, 90, 220), enemy = Color3.fromRGB(190, 30, 30) },

	-- Seconds from a bug starting an attack to the hit landing. BugAnim's swing connects at exactly this moment.
	AttackWindup = 0.2,

	-- Design doc target: ~2,000-5,000 bugs per match at 25 players. perExtraPlayer = 1: every player adds a solo-sized wave.
	-- Wave 10 is 44 solo, 1,100 at 25 players; wave 20 is 2,100 (plus up to 500 creeps).
	-- spawnTime: a whole wave arrives within about this many seconds, however big.
	Waves = { firstDelay = 10, breakTime = 8, base = 8, perWave = 4, perExtraPlayer = 1, spawnRadius = 1000, spawnTime = 10 },

	-- rise (optional): extra weight per wave past minWave, so later waves bring more elites.
	-- Weights (Rules.luau, one scale, a Flea is 1): mass, how heavy the body is (heavier pushes lighter aside); heft,
	-- its melee weapon (knocks back targets lighter than it); shell, its bullet, flying shellSpeed studs a second to
	-- where the target stood when it fired (so a hero can dodge by moving). A shell can splash (radius), lob (arc
	-- over) and stagger anything no heavier than itself; heavy ones crater (8+) and shake screens (5+).
	Enemies = {
		{
			name = "Flea", keywords = { "Insect", "Small" }, minWave = 1, weight = 10, ally = true,
			hp = 20, light = 0, heavy = 0, speed = 14, mass = 1, heft = 1, damage = 4, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			name = "Sword Flea", keywords = { "Insect", "Small" }, minWave = 2, weight = 5, rise = 1, ally = true,
			hp = 28, light = 1, heavy = 0, speed = 13, mass = 1, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			-- Ranged, like the Flea Gunner: longer reach, slower shots.
			name = "Rifle Flea", keywords = { "Insect", "Small", "Gunner" }, minWave = 3, weight = 3, rise = 0.5, ranged = true, ally = true,
			hp = 16, light = 0, heavy = 0, speed = 12, mass = 1, shell = 1, shellSpeed = 120, damage = 5, ap = 2, range = 26, aggro = 32, attackCooldown = 1.8,
		},
		{
			name = "Hungry Bug", keywords = { "Insect", "Small" }, minWave = 2, weight = 3, stashOnly = true,
			hp = 25, light = 0, heavy = 0, speed = 12, mass = 1.5, heft = 1, damage = 10, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			name = "Flea Shielder", keywords = { "Insect", "Small", "Armored" }, minWave = 3, weight = 4, rise = 1, ally = true,
			hp = 35, light = 4, heavy = 0, speed = 10, mass = 2.5, heft = 2, damage = 5, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			name = "War Snail", keywords = { "Mollusk", "Large", "Heavily Armored" }, minWave = 5, weight = 1, rise = 0.4,
			hp = 200, light = 2, heavy = 5, speed = 5, mass = 8, heft = 10, damage = 20, ap = 3, range = 5, aggro = 20, attackCooldown = 2,
		},
		{
			-- Ranged: stops at range and shoots (a tracer, hit instantly).
			name = "Flea Gunner", keywords = { "Insect", "Small", "Gunner" }, minWave = 4, weight = 3, rise = 0.6, ranged = true, ally = true,
			hp = 18, light = 0, heavy = 0, speed = 12, mass = 1, shell = 1.5, shellSpeed = 100, damage = 3, ap = 1, range = 22, aggro = 30, attackCooldown = 1.5,
		},
		{
			-- Melee. Stats are placeholders (between the Sword Flea and the Flea Shielder) until the design doc's numbers land.
			name = "Ant Warrior", keywords = { "Insect", "Medium" }, minWave = 3, weight = 4, rise = 0.8, ally = true,
			hp = 32, light = 2, heavy = 0, speed = 12, mass = 2, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			-- Summoned only (the Ant Captain's Comrades), never in a wave: minWave is never reached. The Ant Warrior
			-- holding the BasicRifle (tools/export-ant-gunner.js). range * 1.15 (We Hold Here) stays under aggro.
			name = "Ant Gunner", keywords = { "Insect", "Medium", "Gunner" }, minWave = math.huge, weight = 0, ranged = true,
			hp = 26, light = 1, heavy = 0, speed = 12, mass = 2, shell = 1.5, shellSpeed = 120, damage = 6, ap = 2, range = 24, aggro = 30, attackCooldown = 1.5,
		},
		{
			-- Artillery: lobs a heavy shell that splashes, craters and shakes the screen. Borrows the Gunner's model.
			-- range and aggro stay at 32 or under: the target grid's cell is the longest aggro (Bugs.luau).
			name = "Flea Mortar", keywords = { "Insect", "Small", "Mortar" }, model = "Flea Gunner", minWave = 6, weight = 1, rise = 0.3, ranged = true,
			hp = 18, light = 0, heavy = 0, speed = 9, mass = 1.5, shell = 12, shellSpeed = 40, splash = 6, lob = true,
			damage = 14, ap = 3, range = 30, aggro = 32, attackCooldown = 5,
		},
	},
}
