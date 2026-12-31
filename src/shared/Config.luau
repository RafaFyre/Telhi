-- All tuning in one place. Looks live in the models under src/shared/Models, not here. The units are in Units.luau; their list follows the design doc's BH2 roster; stats are placeholders until we pull the real spawn tables.
local Units = require(script.Parent.Units)

local BLOCK_SIZE = 200
local Config = {
	DrillOrigin = Vector3.new(3000, 256, 1500), -- the camp's middle: its ground is 2,000 studs square and must miss the Proving Grounds
	AllyFaction = "Telhi",

	-- Each server picks its maps at random from Models/Maps/<mode> (World.pickMap); a city server from its own
	-- Models/Maps/Onslaught/<city id> folder when that has any, and Studio from the start city's (Glasshollow). For testing, name one here to always play it,
	-- e.g. ForceMap = { Onslaught = "Ruins" }. Maps are made and saved with the Clump Tool plugin.
	ForceMap = {},

	-- The walls round a map's fortress, where it has some (Models/Walls/<map>): "Towers on corners" or "Corner towers"; nil: either, at random.
	Perimeter = nil :: string?,
	-- Revelation's war room: "lowered" (the lobby sunk in the creeps' gallery) or "raised" (the lobby over it). /room swaps them in a match.
	WarRoom = "lowered",

	-- Studio only: draw the walkable surfaces near the camera and their links (SurfaceView.client.luau).
	ShowSurfaces = false,

	Stash = { hp = 1000, radius = 6 },

	-- A map with a Fortress model: attackers hit its walls as well as the stash, and both cost this HP instead of the
	-- stash's (server/Structures.luau).
	Fortress = { hp = 5000 },
	-- The fortress's own guns (Structures.luau; its casemates and watchtower have the towers' guns): range is flat studs; shell, shellSpeed as bugs' (below); one shot every cooldown seconds.
	Turret = { damage = 20, ap = 3, range = 155, cooldown = 0.5, shell = 2, shellSpeed = 220, flash = 2 },

	Hero = { cooldown = 0.6 }, -- (what a weapon reaches: Swings.luau) damage, armor piercing and HP come from the picked hero (Heroes.luau)
	HeroSlots = 1, -- heroes a player may equip at once (Heroes.loadout); above 1, hero select numbers them by priority

	-- Creeps: each hero has up to what that hero commands (Heroes.luau) and the stash's General up to General.cap.
	-- War turtles bring them (Turtle, below), a platoon at a time to whoever has the fewest, the General counting as
	-- max(2, ceil(heroes / 2)) heroes. A royal army (the Ant King's) burrows up by the stash instead, 1 to 3 at a time
	-- every `every` seconds (Main). In the Proving Grounds each hero just gets one every `every` seconds.
	-- Each is a random unit marked ally = true below, with its own stats except speed and leash, so it keeps up with you.
	-- follow: studs their hero may go from its place in their formation before they come after it (server Follow.luau)
	-- guard: a hero's first this many creeps are always live bugs, close round it; in a full server fewer, so all the
	-- guards together take at most guardShare of Bands.liveCap. The rest follow in blocks (server Wing.luau), numbers
	-- when no hero is near.
	Creep = { every = 1.5, speed = 16, leash = 45, follow = 12, guard = 100, guardShare = 0.5 },

	-- A hero's creeps off a turtle form up in a platoon block of `size` by the stash, every other one ranged, then
	-- go out to the hero together. Each platoon out shows as a card on that player's Strategic View track.
	-- muster: studs out from the stash's edge it forms at; spacing: between creeps in a Strategic View formation
	Platoon = { name = "Platoon", size = BLOCK_SIZE, muster = 28, spacing = 3.5 },

	-- The warband (Warband.luau lists its creeps): the first withYou slots come into a battle with the player; each of the
	-- others rides in on a Warband Turtle, one at a time. The delivery turtles replace the fallen, in place of as many of
	-- the stash's creeps.
	-- most: how many times what their hero commands (Heroes.luau) a warband may number; the creeps that replace the fallen
	-- keep it at that. load: about the most troops one Warband Turtle carries.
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
	Turtle = { every = 26, load = 100, speed = 24, brake = 2, radius = 80, out = 300, inset = 60, ramp = 1.5, unload = 8, run = 2, fade = 4 },

	-- The War Turtle creeps (server/WarTurtle.luau; their health and speed are in Enemies). The War Turtle is as big as a
	-- delivery turtle: the armory sells `most` slots for it, so that's the most on the field at once, and a fallen one's slot
	-- brings another. The Baby War Turtle is bought once and joins the General's creep pool, up to `most` at once.
	-- The General deploys each to an objective or to a gap in the line. A gap: in a `lane` studs wide, the enemies within
	-- `depth` of their foremost outnumber ours there. It's worth the blocks we're short by, an objective is worth `objective`
	-- blocks, and the most is served first. Spare ones guard the base, `ahead` studs in front and `apart` from each other.
	-- sizes: cost (Requisition); turn: radians a second it turns; crush: half the length and width of the ground it tramples; roam:
	-- studs round its job it runs enemies down in; range: how far it looks for targets, the longest of its guns'; guns: what
	-- each kind on its tower fires, as a bug's shots (below), each gun every `cooldown` seconds.
	WarTurtle = { lane = 60, depth = 60, objective = 3, ahead = 90, apart = 90, sizes = {
		["War Turtle"] = { most = 5, cost = 1000, turn = 0.4, crush = Vector2.new(37, 29), roam = 120, range = 180, guns = {
			cannon = { damage = 60, ap = 4, range = 180, cooldown = 4, shell = 4, shellSpeed = 200, splash = 8, flash = 3 },
			machinegun = { damage = 8, ap = 1, range = 140, cooldown = 0.8, shell = 1, shellSpeed = 260, flash = 1.5 },
		} },
		["Baby War Turtle"] = { most = 3, cost = 1000, turn = 1.2, crush = Vector2.new(9, 7.5), roam = 60, range = 110, guns = {
			cannon = { damage = 60, ap = 4, range = 110, cooldown = 4, shell = 4, shellSpeed = 160, splash = 5, flash = 2 },
			machinegun = { damage = 8, ap = 1, range = 80, cooldown = 0.8, shell = 1, shellSpeed = 220, flash = 1 },
		} },
	} },

	-- The stash's General: an allied bug that holds the stash and sends its creeps to intercept threats to the stash
	-- and to rescue heroes in trouble (General.luau). A flea in steel plates on a gold dais; ants, bees and rodents have their own (Generals, below).
	General = Units.unit({
		name = "General", model = "Flea", weapons = { right = "Sword" }, armor = { "Armor 3" }, keywords = { "Insect", "Small" }, flag = Color3.fromRGB(230, 180, 40),
		platform = 3, -- studs high; it stands on a dais by the stash so it's easy to spot
		hp = 300, light = 3, heavy = 1, speed = 0, mass = 3, heft = 3, -- holds its platform; walking off would leave it floating
		damage = 12, ap = 2, range = 4, aggro = 20, attackCooldown = 1, leash = 15,
		cap = 300, -- most creeps it commands at once
		threatRadius = 150, -- enemies this close to the stash are threats
		hurtRate = 0.08, -- a hero losing this share of max HP per second needs help
		surrounded = 5, -- ...or one with this many enemies within 12 studs
		heroWorth = 20, -- creeps a hero at full HP stands in for against a threat it's at (less as it's hurt)
	}),

	-- Blocks and their generals (Field.luau, cut down from Rafasconquest's land battles). Troops fight in blocks of
	-- `size` bugs, `files` wide (10 ranks at full strength), `spacing` studs apart, `gap` studs between blocks side by side. An army's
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

	-- The dead and their piles (client Corpses.luau, server Mounds.luau). limit: false draws every body and raises every pile, wherever they are;
	-- true, for slow machines, keeps only the nearest: the furthest bodies go for good, and piles rise only near players.
	Corpses = { limit = false },

	Field = {
		size = BLOCK_SIZE, files = 20, spacing = 5, gap = 6, big = BLOCK_SIZE, huge = 2000, join = 300,
		filesPerWing = 3, lineGap = 12, shootBack = 10,
		relief = 0.5, fit = 0.6, engage = 8, contact = 3, leash = 10, formTime = 8,
		generalBack = 25, generalSafe = 30, generalSpeed = 10,
		hitboxPad = 0.5,
		heroHits = 3, -- foes a hero's attack is taken to hit at once, when shooters weigh it against a block
	},

	-- Onslaught (city servers): a match always fields this many heroes; AI heroes take the seats players don't.
	-- battles: the battle types an Onslaught server takes turns at, in this order, starting over after each one ends.
	Onslaught = { heroes = 12, battles = { "Onslaught", "Clash", "Carnage" } },

	-- PVP (the switch on the main menu, a player's Pvp attribute): in these battles and in a Revelation both sides field a team of heroes, `team` or
	-- `revelation` of them, AI heroes in the seats no player takes. Never in an Onslaught match or a Fungal Incursion.
	-- shortcut: in Clash and Carnage every player is still on the defenders' side; only a Revelation has players on both.
	Pvp = { team = 6, revelation = 8, battles = { "Clash", "Carnage" } },

	-- The hub (client/Hub.luau): Onslaught's five-room tower on a walking turtle, walked by your hero. enabled = false
	-- goes straight to the world map, as before. speed: studs per second the scenery scrolls past. origin: where it's
	-- built (beside the world map at 0, 3002, 0, far from the battle map). spawn: on the lobby floor's top (origin.Y
	-- + 39: the hub is built at double size), beside the map table, where your hero arrives. mapSpeed: world-map studs
	-- per second the turtle crawls toward the place you picked on the world map (client/Journey.luau).
	Hub = { enabled = true, speed = 12, origin = Vector3.new(6000, 3000, 0), spawn = Vector3.new(5984, 3039, 12), mapSpeed = 2 },

	-- Clash is a persistent pitched battle. Every soldier, including reserves, deploys on the field.
	Clash = {
		grand = { armySize = 500000, blockSize = BLOCK_SIZE, width = 15360, depth = 12800 },
		armySize = 50000, armies = 3, widthMultiplier = 5, reserveShare = 0.5,
		routLoss = 0.25, reinforcementInterval = 30, reinforcementShare = 0.05,
		deployment = 60, dayLength = 600, nightLength = 120, titleLength = 6,
		commanderHp = 3000, tier = 5, heroNear = 25,
	},

	-- Onslaught missions only. Food deliveries repair the fortress.
	--   hold: a hero stands within `radius` of a POI with no Swarm bug there for `time` seconds.
	--   outpost: `engineers` of the side's engineers wait by the stash until a player right-clicks the General's dais, then walk
	--            to a site `near` studs off a POI; there, with no enemy hero within `radius`, they build for `build`
	--            seconds. All engineers dead or out of time: failed.
	--   sabotage: Swarm engineers walk from a camp to a site and, with no hero within `radius`, build; kill them all.
	--             If they finish, the mission fails.
	--   assassinate: an enemy general and `guards` bugs take the field `out` studs in front of a wing's camp. Its morale
	--                heals Swarm bugs within `aura` studs `regen` HP a second.
	--   champion: an enemy hero with `hp` marches on the stash; slay it.
	--   miniboss: so does one of the attackers' minibosses (Units.luau), with `hp`.
	-- Generals and champions are marked with a red arrow for `arrow` seconds. `tier`: guards are picked as on this
	-- Onslaught wave.
	Missions = {
		arrow = 20, tier = 5,
		stash = { pickup = 8, coin = 100 },
		hold = { radius = 20, time = 15 },
		outpost = { engineers = 8, build = 30, radius = 36, near = 60 },
		sabotage = { engineers = 8, build = 40, radius = 36, near = 60 },
		assassinate = { guards = 60, out = 350, aura = 50, regen = 1 },
		champion = { hp = 2500 },
		miniboss = { hp = 4000 },
	},

	-- Onslaught's Carnage (server/Carnage.luau): two hosts fight over five flags. Each flag a side holds scores it `perPoint` a second; first to
	-- `win`, or whoever has more after `maxTime`. All places are studs from the middle of the map; the defenders' side is +z.
	-- Each side takes the field armySize strong, as 3 armies (one per x in `armies`) of 3 wings of `files` files, formed up `line` studs from
	-- the middle, each under a commander (commanderHp) `back` studs behind it. An army whose commander falls routs, and the next wave brings a
	-- new one. Once a side is down to waveAt, `wave` more march in from off the map, in blocks. A side `behind` points or more
	-- gets a lobby beast with its wave, one at a time. ranged: the share of shooter blocks.
	-- points: `clump` ones go to the nearest big clump (within clumpReach) on whatever map it is, the rest stay in the open. A side
	-- stronger within `radius` of a flag takes it: captureTime seconds from neutral if it's alone there. A hero counts as heroWorth troops.
	Carnage = {
		firstDelay = 15, maxTime = 1800,
		win = 1000, perPoint = 0.25, -- all five flags: 13 minutes; three: 22
		armySize = 30000, waveAt = 20000, wave = 10000, behind = 50, ranged = 0.32,
		armies = { -680, 0, 680 }, files = 2, line = 450, back = 40,
		points = {
			{ at = Vector3.new(-450, 0, -60), clump = true }, { at = Vector3.new(300, 0, -470), clump = true },
			{ at = Vector3.new(0, 0, 0) }, { at = Vector3.new(-300, 0, 470), clump = true }, { at = Vector3.new(470, 0, 60) },
		},
		corner = 150, -- each side's own outpost, where its heroes come back: this far in from its corner (ours the map's bottom right, theirs the top left)
		clumpReach = 350, radius = 110, captureTime = 20, heroWorth = 200,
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
	-- starts if there's room; each runs for its kind's `last` seconds and pays `reward` supplies, and `coin` saved Coin to everyone in the battle, when done, and a failed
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
				stash = { last = 120, reward = 3, coin = 100 },
				hold = { last = 60, reward = 4, coin = 150 },
				outpost = { last = 240, reward = 8, coin = 300 },
				sabotage = { last = 240, reward = 6, penalty = 4, coin = 250 },
				assassinate = { last = 180, reward = 8, coin = 300 },
				champion = { last = 180, reward = 8, coin = 300 },
				miniboss = { last = 240, reward = 10, coin = 400 },
			},
		},
		supplyPerWave = 5,
		upgrades = {
			{ id = "Reserves", label = "+500 creep reserves", cost = 5, defenders = 500 },
			{ id = "Fortify", label = "Fortify fortress: +500 maximum HP", cost = 6, stashHp = 500 },
		},
	},

	-- Team flag colors, painted on every Banner part at spawn.
	Flags = { ally = Color3.fromRGB(40, 90, 220), enemy = Color3.fromRGB(190, 30, 30) },

	-- Tint of every decal showing a flipbook frame. Their images have Blender's shading baked in (a yellow of 240 comes
	-- out about 170) and the game lights them again, so over 1 cancels the first. shortcut: Roblox does not promise
	-- tints over 1 work; render flat colors plus normal maps (Decal.NormalMapContent) if it stops, or for true shading.
	FrameTint = Color3.new(1.4, 1.4, 1.4),

	-- Seconds from a bug starting an attack to the hit landing. BugAnim's swing connects at exactly this moment.
	AttackWindup = 0.2,
	-- The same for a hero's slow overhead blow (Kingswrath).
	OverheadWindup = 0.8,

	-- Design doc target: ~2,000-5,000 bugs per match at 25 players. perExtraPlayer = 1: every player adds a solo-sized wave.
	-- Wave 10 is 44 solo, 1,100 at 25 players; wave 20 is 2,100 (plus up to 500 creeps).
	-- spawnTime: a whole wave arrives within about this many seconds, however big.
	Waves = { firstDelay = 10, breakTime = 8, base = 8, perWave = 4, perExtraPlayer = 1, spawnRadius = 1000, spawnTime = 10 },

	Enemies = Units.list, -- every unit but the General
}

-- A faction's own general, in place of the flea: its flagbearer, under his gold flag. The others' is Config.General.
Config.Generals = {}
for id, name in { ant = "Ant", bee = "Bee" } do
	local g = table.clone(Config.General) :: any
	g.name, g.model, g.weapons, g.armor, g.keywords, g.dot = name .. " General", name .. " Banner Bearer", nil, nil, { "Insect", "Medium" }, 2.6
	Config.Generals[id] = Units.unit(g)
end
do -- the red ants': the black ones' in orange-red
	local g = table.clone(Config.Generals.ant)
	g.name, g.look = "Red Ant General", Units.RED
	Config.Generals.redant = Units.unit(g)
end
do -- shortcut: the rodents have no flagbearer yet, so a Rabbit Swordsman leads them
	local g = table.clone(Config.General) :: any
	g.name, g.model, g.armor, g.keywords = "Rodent General", "Rabbit Swordsman", nil, { "Mammal", "Medium" }
	g.weapons = { right = "Rabbit Sword", left = "Rabbit Shield" }
	Config.Generals.rodent = Units.unit(g)
end

return Config
