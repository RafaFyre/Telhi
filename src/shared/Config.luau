-- All tuning in one place. Looks live in the models under src/shared/Models, not here. Enemy list follows the design doc's BH2 roster; stats are placeholders until we pull the real spawn tables.
return {
	AllyFaction = "Telhi",

	-- Each server picks its maps at random from Models/Maps/<mode> (World.pickMap); a city server from its own
	-- Models/Maps/Onslaught/<city id> folder when that has any, and Studio from the start city's (Glasshollow). For testing, name one here to always play it,
	-- e.g. ForceMap = { Onslaught = "Ruins" }. Maps are made and saved with the Clump Tool plugin.
	ForceMap = {},

	-- Studio only: draw the walkable surfaces near the camera and their links (SurfaceView.client.luau).
	ShowSurfaces = false,

	Stash = { hp = 1000, radius = 6 },

	-- A map with a Fortress model: attackers hit its walls as well as the stash, and both cost this HP instead of the
	-- stash's (server/Structures.luau).
	Fortress = { hp = 5000 },
	-- The turret on every tower: range is flat studs; shell, shellSpeed as bugs' (below); one shot every cooldown seconds.
	Turret = { damage = 20, ap = 3, range = 110, cooldown = 0.5, shell = 2, shellSpeed = 220 },

	Hero = { range = 10, cooldown = 0.6 }, -- damage, armor piercing and HP come from the picked hero (Heroes.luau)
	HeroSlots = 1, -- heroes a player may equip at once (Heroes.loadout); above 1, hero select numbers them by priority

	-- Creeps: each hero has up to what that hero commands (Heroes.luau) and the stash's General up to General.cap.
	-- War turtles bring them (Turtle, below), a platoon at a time to whoever has the fewest, the General counting as
	-- max(2, ceil(heroes / 2)) heroes. A royal army (the Ant King's) burrows up by the stash instead, 1 to 3 at a time
	-- every `every` seconds (Main). In the Proving Grounds each hero just gets one every `every` seconds.
	-- Each is a random unit marked ally = true below, with its own stats except speed and leash, so it keeps up with you.
	Creep = { every = 1.5, speed = 16, leash = 45 },

	-- A hero's creeps off a turtle form up in a platoon block of `size` by the stash, every other one ranged, then
	-- go out to the hero together. Each platoon out shows as a card on that player's Strategic View track.
	-- muster: studs out from the stash's edge it forms at; spacing: between creeps in a Strategic View formation
	Platoon = { name = "Flea Platoon", size = 20, muster = 28, spacing = 3.5 },

	-- The warband (Warband.luau lists its creeps): the first withYou slots come into a battle with the player; each of the
	-- others rides in on a Warband Turtle, one at a time. The delivery turtles replace the fallen, in place of as many of
	-- the stash's creeps.
	-- most: how many times what their hero commands (Heroes.luau) a warband may number; the creeps that replace the fallen
	-- keep it at that. load: about the most troops one Warband Turtle carries.
	-- shortcut: a player's creeps are all simulated one by one, up to 1000 a player; lower `most` if full servers lag.
	-- unlockAll: every player has every creep, without hiring. Not saved: turned off, they have only those they hired.
	-- shortcut: on for testing, set it to false before release
	Warband = { withYou = 4, most = 10, load = 1000, unlockAll = true },

	-- War turtles bring the creeps (server Turtles.luau, shared TurtleRun.luau): every `every` seconds (any less and
	-- they'd walk into each other), while anyone has room for creeps and the defenders' pool isn't empty, one sets off
	-- from `out` studs past the map's edge behind the stash, fading in over `fade` seconds (it fades out from
	-- that far out again, walking on), at `speed` studs a second (`brake` seconds to stop or start), turns left on a
	-- `radius` circle, stops `inset`
	-- studs inside the edge, lowers its ramp (`ramp` seconds), and `load` creeps run off it over `unload` seconds, at
	-- `run` times their speed until they reach the stash.
	Turtle = { every = 21, load = 100, speed = 24, brake = 2, radius = 80, out = 300, inset = 60, ramp = 1.5, unload = 8, run = 2, fade = 4 },

	-- The War Turtle creeps (server/WarTurtle.luau; their health and speed are in Enemies). The War Turtle is as big as a
	-- delivery turtle: the armory sells `most` slots for it, so that's the most on the field at once, and a fallen one's slot
	-- brings another. The Baby War Turtle is bought once and joins the General's creep pool, up to `most` at once.
	-- The General deploys each to an objective or to a gap in the line. A gap: in a `lane` studs wide, the enemies within
	-- `depth` of their foremost outnumber ours there. It's worth the blocks we're short by, an objective is worth `objective`
	-- blocks, and the most is served first. Spare ones guard the base, `ahead` studs in front and `apart` from each other.
	-- sizes: cost (Coin); turn: radians a second it turns; crush: half the length and width of the ground it tramples; roam:
	-- studs round its job it runs enemies down in; range: how far it looks for targets, the longest of its guns'; guns: what
	-- each kind on its tower fires, as a bug's shots (below), each gun every `cooldown` seconds.
	WarTurtle = { lane = 60, depth = 60, objective = 3, ahead = 90, apart = 90, sizes = {
		["War Turtle"] = { most = 5, cost = 1000, turn = 0.4, crush = Vector2.new(37, 29), roam = 120, range = 180, guns = {
			cannon = { damage = 60, ap = 4, range = 180, cooldown = 4, shell = 4, shellSpeed = 200, splash = 8 },
			machinegun = { damage = 8, ap = 1, range = 140, cooldown = 0.8, shell = 1, shellSpeed = 260 },
		} },
		["Baby War Turtle"] = { most = 3, cost = 1000, turn = 1.2, crush = Vector2.new(9, 7.5), roam = 60, range = 110, guns = {
			cannon = { damage = 60, ap = 4, range = 110, cooldown = 4, shell = 4, shellSpeed = 160, splash = 5 },
			machinegun = { damage = 8, ap = 1, range = 80, cooldown = 0.8, shell = 1, shellSpeed = 220 },
		} },
	} },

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
		heroWorth = 20, -- creeps a hero at full HP stands in for against a threat it's at (less as it's hurt)
	},

	-- Blocks and their generals (Field.luau, cut down from Rafasconquest's land battles). Troops fight in blocks of
	-- `size` bugs, `files` wide (so 2 ranks), `spacing` studs apart, `gap` studs between blocks side by side. An army's
	-- front holds `filesPerWing` blocks per wing; more blocks queue `lineGap` apart behind their file, shooters
	-- `shootBack` apart between the front and the queue. A front block down to `relief` of its bugs swaps with the first
	-- queued block holding at least `fit` of its own. Front blocks march on the enemy and, once one is within `engage`,
	-- close to `contact`. A bug in a block leaves its place only for enemies it reaches within `leash` of it. New bugs
	-- gather at their wing's muster point; a block marches off once full or after `formTime` seconds. Generals stand
	-- `generalBack` behind the middle of their line, further back while an enemy is within `generalSafe`.
	-- As a battle goes on, blocks of one army within `join` studs of each other consolidate into big blocks of `big` bugs,
	-- and those into huge ones of `huge` (Mass.luau; Field.luau for armies in wings: a wing's files pair up at `big`, the
	-- whole army marches as one at `huge`). One worn below half its size breaks up and is gathered again.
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
		size = 20, files = 10, spacing = 5, gap = 6, big = 200, huge = 2000, join = 300,
		filesPerWing = 3, lineGap = 12, shootBack = 10,
		relief = 0.5, fit = 0.6, engage = 8, contact = 3, leash = 10, formTime = 8,
		generalBack = 25, generalSafe = 30, generalSpeed = 10,
		hitboxPad = 0.5,
		heroHits = 3, -- foes a hero's attack is taken to hit at once, when shooters weigh it against a block
	},

	-- Onslaught (city servers): a match always fields this many heroes; AI heroes take the seats players don't.
	-- battles: the battle types an Onslaught server takes turns at, in this order, starting over after each one ends.
	Onslaught = { heroes = 12, battles = { "Clash", "Onslaught", "Carnage" } },

	-- The hub (client/Hub.luau): Onslaught's five-room tower on a walking turtle, walked by your hero. enabled = false
	-- goes straight to the world map, as before. speed: studs per second the scenery scrolls past. origin: where it's
	-- built (beside the world map at 0, 3002, 0, far from the battle map). spawn: on the lobby floor's top (origin.Y
	-- + 39: the hub is built at double size), beside the map table, where your hero arrives. mapSpeed: world-map studs
	-- per second the turtle crawls toward the place you picked on the world map (client/Journey.luau).
	Hub = { enabled = true, speed = 12, origin = Vector3.new(6000, 3000, 0), spawn = Vector3.new(5984, 3039, 12), mapSpeed = 2 },

	-- Onslaught's Clash (Clash.luau): both sides start with `tickets`; the first to run out loses (or, after maxTime,
	-- whoever has fewer). Capture points: the Onslaught match's POIs. A side alone within `radius` of one (heroes and Telhi creeps
	-- against Swarm bugs) flips it after `capture` seconds; every `bleedEvery` seconds the side holding fewer points
	-- loses the difference. The Swarm marches on the points from the Onslaught match's 3 camps (left, center, right wing; War.camps),
	-- `campFiles` blocks across, at most fieldCap alive. Losing the stash costs the Telhi all their tickets.
	-- Missions: every `every` seconds, if none is running, one of Config.Missions for its `last` seconds; done, the
	-- Swarm loses `reward` tickets; failed, the Telhi lose `penalty` (if any).
	-- The Swarm fields `heroes` enemy heroes of its own (Enemy Hero bugs), back `heroRespawn` seconds after they fall.
	-- They roam to defend: half to the running mission (its cache, site, engineers, general or champion), the rest
	-- spread over the capture points. Swarm blocks within reach of an engineer go for it first, unless a hero is within
	-- `heroNear` of the block (Field.luau).
	Clash = {
		tickets = 400, maxTime = 1800, firstDelay = 10,
		radius = 25, capture = 10, bleedEvery = 5,
		fieldCap = 2500, burst = 20, spawnEvery = 1, campFiles = 2,
		every = 30, heroNear = 25,
		heroes = 12, heroRespawn = 15,
		tier = 5, -- troops are picked as on this Onslaught wave
		missions = {
			stash = { last = 150, reward = 40 },
			outpost = { last = 300, reward = 60 },
			sabotage = { last = 300, reward = 50, penalty = 60 },
			assassinate = { last = 180, reward = 60 },
			champion = { last = 180, reward = 60 },
		},
	},

	-- Missions (Missions.luau), played in Clash and the Onslaught match; each mode says how long they last and what they pay.
	--   stash: a cache of food, coin or scrap waits at a POI; walk over it (within `pickup`) to carry it, bring it to
	--          the stash. If the carrier falls, it drops where they fell. Coin also pays every player `coin`.
	--   hold: a hero stands within `radius` of a POI with no Swarm bug there for `time` seconds.
	--   outpost: `engineers` Engineer Fleas wait by the stash until a player right-clicks the General's dais, then walk
	--            to a site `near` studs off a POI; there, with no enemy hero within `radius`, they build for `build`
	--            seconds. All engineers dead or out of time: failed.
	--   sabotage: Swarm engineers walk from a camp to a site and, with no hero within `radius`, build; kill them all.
	--             If they finish, the mission fails.
	--   assassinate: an enemy general and `guards` bugs take the field `out` studs in front of a wing's camp. Its morale
	--                heals Swarm bugs within `aura` studs `regen` HP a second.
	--   champion: an enemy hero with `hp` marches on the stash; slay it.
	-- Generals and champions are marked with a red arrow for `arrow` seconds. `tier`: guards are picked as on this
	-- Onslaught wave.
	Missions = {
		arrow = 20, tier = 5,
		stash = { pickup = 8, coin = 100 },
		hold = { radius = 20, time = 15 },
		outpost = { engineers = 8, build = 30, radius = 20, near = 40 },
		sabotage = { engineers = 8, build = 40, radius = 20, near = 40 },
		assassinate = { guards = 60, out = 350, aura = 50, regen = 1 },
		champion = { hp = 2500 },
	},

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
		tier = 5, -- troops are picked as on this Onslaught wave: every unit unlocked, elites not yet weighted up
	},

	-- The Onslaught match (Director.luau): the attackers march from 3 camps in waves; the defenders hold the stash.
	-- Wave w's attacking army is attackers + attackersPerWave * (w - 1), and `deploy` of it takes the field. The
	-- attackers call the wave back once what's left of it (on the field + still to come) drops to `retreatAt` of what
	-- deployed, or after maxWaveTime. Hold all `waves` to win.
	-- shortcut: at most fieldCap attackers are alive at once and the rest march in as they fall; raise it once the
	-- bug-count stress test says the server can take more.
	-- Defenders: `defenders` creeps in all (heroes' and the General's). Every creep that takes the field comes out of
	-- that pool, and the pool refills to full at the start of each wave.
	-- Camps: at each a dragon turtle (TurtleModel.dragons) stands just off the map's edge opposite the defenders', `x` studs
	-- along it from the stash, and that camp's attackers pour down its ramps, which end `inset` studs inside the edge
	-- (Turtles.stand). Clash's troops come off them too. POIs are offsets from the stash (studs). Objectives: missions (Config.Missions) during a wave, at most
	-- `max` at once, `retrieval` of them stash retrievals and the rest of the other kinds. Every `every` seconds one more
	-- starts if there's room; each runs for its kind's `last` seconds and pays `reward` supplies when done, and a failed
	-- one costs `penalty` supplies. A wave's missions end when it's called back. Supplies buy upgrades between waves.
	-- Each camp's attackers march in blocks (Config.Field) under their own general (commanderHp), `campFiles` blocks
	-- across. Kill a camp's general and that camp's attackers fall back; kill all three and the wave is called back.
	War = {
		waves = 10, firstDelay = 10, breakTime = 25, maxWaveTime = 360,
		commanderHp = 1500, campFiles = 5,
		attackers = 6000, attackersPerWave = 2000, deploy = 0.9, retreatAt = 0.22,
		fieldCap = 4000, burst = 40, spawnEvery = 0.5, -- raised from 800 for the band plan; up to `burst` attackers leave the camps every spawnEvery seconds
		defenders = 2000,
		camps = { { x = -800, turtle = "Dragon War Turtle" }, { x = 0, turtle = "Great Dragon War Turtle" }, { x = 800, turtle = "Dragon War Turtle" } },
		inset = 40,
		pois = {
			Vector3.new(-740, 0, -480), Vector3.new(-260, 0, -430), Vector3.new(160, 0, -560),
			Vector3.new(860, 0, -560), Vector3.new(570, 0, -330),
		},
		objective = {
			every = 15, max = 8, retrieval = 5,
			kinds = {
				stash = { last = 120, reward = 3 },
				hold = { last = 60, reward = 4 },
				outpost = { last = 240, reward = 8 },
				sabotage = { last = 240, reward = 6, penalty = 4 },
				assassinate = { last = 180, reward = 8 },
				champion = { last = 180, reward = 8 },
			},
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
	-- The same for a hero's slow overhead blow (Kingswrath).
	OverheadWindup = 0.8,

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
			name = "Ant Warrior", keywords = { "Insect", "Medium", "Ant" }, minWave = 3, weight = 4, rise = 0.8, ally = true,
			hp = 32, light = 2, heavy = 0, speed = 12, mass = 2, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			-- Summoned only (the Ant Captain's Comrades), never in a wave: minWave is never reached. The Ant Warrior
			-- holding the BasicRifle (tools/export-ant-gunner.js). range * 1.15 (We Hold Here) stays under aggro.
			name = "Ant Gunner", keywords = { "Insect", "Medium", "Gunner", "Ant" }, minWave = math.huge, weight = 0, ranged = true,
			hp = 26, light = 1, heavy = 0, speed = 12, mass = 2, shell = 1.5, shellSpeed = 120, damage = 6, ap = 2, range = 24, aggro = 30, attackCooldown = 1.5,
		},
		{
			-- Artillery: lobs a heavy shell that splashes, craters and shakes the screen. Borrows the Gunner's model.
			-- range and aggro stay at 32 or under: the target grid's cell is the longest aggro (Bugs.luau).
			name = "Flea Mortar", keywords = { "Insect", "Small", "Mortar" }, model = "Flea Gunner", minWave = 6, weight = 1, rise = 0.3, ranged = true,
			hp = 18, light = 0, heavy = 0, speed = 9, mass = 1.5, shell = 12, shellSpeed = 40, splash = 6, lob = true,
			damage = 14, ap = 3, range = 30, aggro = 32, attackCooldown = 5,
		},
		{
			-- Clash's outpost builders (Clash.luau), never in a wave: yellow-flagged Fleas. priority: enemy blocks near
			-- one go for it first (Field.luau). Low aggro, so they keep walking to their site.
			name = "Engineer Flea", keywords = { "Insect", "Small" }, model = "Flea", flag = Color3.fromRGB(240, 210, 40),
			minWave = math.huge, weight = 0, priority = true,
			hp = 60, light = 1, heavy = 0, speed = 10, mass = 1, heft = 1, damage = 2, ap = 0, range = 3.5, aggro = 6, attackCooldown = 1,
		},
		{
			-- Clash's enemy heroes and its champion (Clash.luau), never in a wave.
			-- shortcut: a big bug standing in for an enemy hero; make it a real HeroBody once heroes can fight for the Swarm.
			name = "Enemy Hero", keywords = { "Insect", "Large" }, model = "Ant Warrior", flag = Color3.fromRGB(120, 0, 0),
			minWave = math.huge, weight = 0, hero = true, -- hero: a War Turtle can't crush it, and Telhi blocks weigh it as a hero (Field.luau)
			hp = 800, light = 4, heavy = 2, speed = 13, mass = 8, heft = 10, damage = 30, ap = 3, range = 5, aggro = 30, attackCooldown = 1.2, -- a champion has Missions.champion.hp
		},
		{
			-- Bought only (the armory's Base > Creeps), never in a wave. A walking fortress (server/WarTurtle.luau, its guns
			-- in WarTurtle above; its model, TurtleModel.luau, drawn by WarTurtles.client). girth: studs from its middle that
			-- enemies' bites and shots reach it at. static: Bugs.step leaves it alone; WarTurtle.luau walks it.
			name = "War Turtle", keywords = { "Reptile", "Gargantuan", "Heavily Armored" }, minWave = math.huge, weight = 0, static = true,
			hp = 20000, light = 3, heavy = 4, speed = 14, mass = 1000, heft = 30, damage = 20, ap = 3, range = 6, aggro = 25, attackCooldown = 2,
			girth = 30,
		},
		{
			-- The same at a quarter the size, off the delivery turtles once it's bought. weight: in the General's creep pool.
			name = "Baby War Turtle", keywords = { "Reptile", "Huge", "Heavily Armored" }, minWave = math.huge, weight = 2, static = true,
			hp = 2000, light = 3, heavy = 4, speed = 12, mass = 1000, heft = 30, damage = 20, ap = 3, range = 6, aggro = 25, attackCooldown = 2,
			girth = 8,
		},
		-- Faction units (Factions.luau), never in a wave: their faction heroes summon them (Heroes.luau).
		-- shortcut: they borrow existing bug models; give each its own once the faction art exists.
		{
			name = "Queensguard", keywords = { "Insect", "Medium", "Armored", "Ant" }, model = "Ant Warrior", minWave = math.huge, weight = 0,
			hp = 45, light = 3, heavy = 1, speed = 11, mass = 2.5, heft = 3, damage = 8, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			name = "Hive Drone", keywords = { "Insect", "Small", "Bee" }, model = "Sword Flea", minWave = math.huge, weight = 0,
			hp = 24, light = 0, heavy = 0, speed = 16, mass = 1, heft = 2, damage = 9, ap = 3, range = 3.5, aggro = 28, attackCooldown = 1,
		},
		{
			name = "Gnat Swarmer", keywords = { "Insect", "Small" }, model = "Flea", minWave = math.huge, weight = 0,
			hp = 14, light = 0, heavy = 0, speed = 18, mass = 0.5, heft = 1, damage = 4, ap = 1, range = 3.5, aggro = 25, attackCooldown = 0.7,
		},
		{
			name = "Thrall", keywords = { "Insect", "Small" }, model = "Hungry Bug", minWave = math.huge, weight = 0,
			hp = 30, light = 1, heavy = 0, speed = 12, mass = 1.5, heft = 2, damage = 6, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
		},
		{
			name = "Rat Trooper", keywords = { "Mammal", "Medium", "Gunner" }, model = "Ant Gunner", minWave = math.huge, weight = 0, ranged = true,
			hp = 30, light = 2, heavy = 0, speed = 12, mass = 2, shell = 2, shellSpeed = 160, damage = 8, ap = 3, range = 28, aggro = 32, attackCooldown = 1.2,
		},
		{
			-- The Republic's melee (Sides.luau), so its army has a front rank.
			name = "Rat Brawler", keywords = { "Mammal", "Medium", "Armored" }, model = "Ant Warrior", minWave = math.huge, weight = 0,
			hp = 38, light = 2, heavy = 0, speed = 12, mass = 2.5, heft = 3, damage = 8, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1.1,
		},
		-- Escorts (Heroes.luau passives), never in a wave: they keep spawning at their hero. Their models are made at
		-- start-up (StandIns.luau): a black Beetle holding the Pillbug's autocannon, and a yellow, winged Ant Warrior.
		{
			name = "Ant Major", keywords = { "Insect", "Large", "Armored", "Ant", "Gunner" }, minWave = math.huge, weight = 0, ranged = true,
			hp = 90, light = 3, heavy = 1, speed = 11, mass = 5, shell = 3, shellSpeed = 180, damage = 6, ap = 2, range = 30, aggro = 32, attackCooldown = 0.4,
		},
		{
			name = "Bee Guard", keywords = { "Insect", "Medium", "Armored", "Bee" }, minWave = math.huge, weight = 0,
			hp = 80, light = 3, heavy = 1, speed = 14, mass = 3, heft = 4, damage = 12, ap = 2, range = 3.5, aggro = 28, attackCooldown = 0.8,
		},
	},
}
