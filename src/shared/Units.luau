-- Every unit in the game, and how one is put together. A unit is four parts:
--   model     its character: whose body it has (Models/Bugs/<model>.rbxmx). Many units can share one.
--   weapons   what it fights with, by hand: { right = "Sword", left = "Shield" } (also rightLow and leftLow, a second pair of
--             arms), and armor, what it wears: { "Helmet" }. Both from Gear.luau. The weapon decides how the arm holds it and
--             strikes, and whether the unit shoots. {}: bare-handed. No weapons at all: whatever the model was drawn with.
--             build (optional): how big and spread its weapons are, for a body unlike an ant's (Gear.equip).
--             holds (optional): its own way of holding what others hold some other way: { shoot = "brace" } takes a gun in both hands.
--             sidearm (optional): a gun in one or more other hands (hands, weapon), in turn, that it fires by itself, `every` so many seconds, at whoever it's
--             after within `range`, with numbers of its own. It doesn't make a melee unit a shooter.
--             swap (optional): its other weapon. `to` is the row for it with that one in hand, which says the same back: it changes over once its enemy
--             is `beyond` so many studs, or `within` them, every SWAP seconds at most (Bugs.step). Both rows are one bug, on one body.
--   keywords  its kind, size and roles (Keywords.luau), which decide how it behaves (Traits.luau): an Armored unit stands in
--             front, a Shocktroop leads the assault, a Sniper picks off the toughest.
--   name      its own, which can set it apart from others with the same keywords (Traits.names).
--   flank     (optional): the flagbearer a miniboss has two of, one at each side, so he is easy to find: a block of three (Bugs.retinue), or if he is alone just by him (Bugs.accompany).
--   riders    (optional): the units on a dragonfly, in the order DragonflyCrew.luau seats them; it says what each does and what guns he's fitted with.
--             The first steers. Whoever has a mounted gun or a load to see to leaves his own at home; the troops on a bench keep theirs.
-- Then its numbers, and look (optional): the model repainted, scaled or given wings (StandIns.luau).
-- Heroes are built the same way (Heroes.buildModel): model, weapons, armor and keywords in Heroes.luau.
local Gear = require(script.Parent.Gear)
local Keywords = require(script.Parent.Keywords)
local Traits = require(script.Parent.Traits)
local SpiderLord = require(script.Parent.SpiderLord)
local DragonflyCrew = require(script.Parent.DragonflyCrew)

local Units = {}

Units.SWAP = 3 -- seconds between two changes of weapon (swap)

-- Checks a unit's four parts and works out what follows from them: ranged (its weapon shoots) and traits.
function Units.unit(u)
	assert(u.name and u.model, "a unit needs a name and a model")
	Gear.check(u.name, u.weapons, u.armor)
	if u.sidearm then
		for _, hand in u.sidearm.hands do
			Gear.check(u.name, { [hand] = u.sidearm.weapon })
		end
	end
	Keywords.check(u.name, u.keywords)
	u.ranged = Gear.ranged(u.weapons)
	for _, name in u.weapons or {} do
		local w = Gear.stats[name]
		u.gore = u.gore or w and w.gore
		u.heavyBullet = u.heavyBullet or (w and w.gun and w.gun.heavyBullet) -- its gun's tag, though its numbers are its own
	end
	u.traits = Traits.of(u)
	return u
end

-- rise (optional): extra weight per wave past minWave, so later waves bring more elites.
-- Weights (Rules.luau, one scale, a Flea is 1): mass, how heavy the body is (heavier pushes lighter aside); heft,
-- its melee weapon (knocks back targets lighter than it); shell, its bullet, flying shellSpeed studs a second to
-- where the target stood when it fired (so a hero can dodge by moving). A shell can splash (radius), lob (arc
-- over) and stagger anything no heavier than itself; heavy ones crater (8+) and shake screens (5+).
Units.list = {
	{
		name = "Flea",
		model = "Flea",
		weapons = { right = "Sword" }, armor = { "Armor 1" },
		keywords = { "Insect", "Small" },
		minWave = 1, weight = 10, ally = true,
		hp = 20, light = 0, heavy = 0, speed = 14, mass = 1, heft = 1, damage = 4, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "Sword Flea",
		model = "Flea",
		weapons = { right = "Sword" }, armor = { "Armor 2" },
		keywords = { "Insect", "Small" },
		minWave = 2, weight = 5, rise = 1, ally = true,
		hp = 28, light = 1, heavy = 0, speed = 13, mass = 1, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		-- Ranged, like the Flea Gunner: longer reach, slower shots.
		name = "Rifle Flea",
		model = "Flea",
		weapons = { right = "M16A4" }, armor = { "Armor 1" },
		keywords = { "Insect", "Small", "Gunner" },
		minWave = 3, weight = 3, rise = 0.5, ally = true,
		hp = 16, light = 0, heavy = 0, speed = 12, mass = 1, shell = 1, shellSpeed = 70, damage = 5, ap = 2, range = 52, aggro = 58, attackCooldown = 0.9,
	},
	{
		name = "Hungry Bug",
		model = "Hungry Bug",
		keywords = { "Insect", "Small" },
		minWave = 2, weight = 3, stashOnly = true,
		hp = 25, light = 0, heavy = 0, speed = 12, mass = 1.5, heft = 1, damage = 10, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "Flea Shielder",
		model = "Flea",
		weapons = { right = "Sword", left = "Shield" }, armor = { "Armor 3" },
		keywords = { "Insect", "Small", "Armored" },
		minWave = 3, weight = 4, rise = 1, ally = true,
		hp = 35, light = 4, heavy = 0, speed = 10, mass = 2.5, heft = 2, damage = 5, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "War Snail",
		model = "War Snail",
		keywords = { "Mollusk", "Large", "Heavily Armored" },
		minWave = 5, weight = 1, rise = 0.4,
		hp = 200, light = 2, heavy = 5, speed = 8, mass = 8, heft = 10, damage = 20, ap = 3, range = 5, aggro = 20, attackCooldown = 2,
	},
	{
		-- Ranged: stops at range and shoots (a swept projectile).
		name = "Flea Gunner",
		model = "Flea",
		weapons = { right = "UMP-9" }, armor = { "Armor 2" },
		keywords = { "Insect", "Small", "Gunner" },
		minWave = 4, weight = 3, rise = 0.6, ally = true,
		hp = 18, light = 0, heavy = 0, speed = 12, mass = 1, shell = 1.5, shellSpeed = 65, damage = 3, ap = 1, range = 44, aggro = 52, attackCooldown = 0.75,
	},
	{
		-- Melee. Stats are placeholders (between the Sword Flea and the Flea Shielder) until the design doc's numbers land.
		name = "Ant Warrior",
		model = "Ant",
		weapons = {}, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Ant" },
		minWave = 3, weight = 4, rise = 0.8, ally = true,
		hp = 32, light = 2, heavy = 0, speed = 12, mass = 2, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		-- Summoned only (the Ant Captain's Comrades), never in a wave: minWave is never reached.
		-- range * 1.15 (We Hold Here) stays under aggro.
		name = "Ant Gunner",
		model = "Ant",
		weapons = { right = "AKU-12" }, holds = { shoot = "brace" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Gunner", "Ant" },
		minWave = math.huge, weight = 0,
		hp = 26, light = 1, heavy = 0, speed = 12, mass = 2, shell = 1.5, shellSpeed = 70, damage = 6, ap = 2, range = 48, aggro = 54, attackCooldown = 0.75,
	},
	{
		-- The Ant Warrior with a big war flag (tools/build-ant.py -- bearer), one for every 200 of the ants' troops (Sides.luau).
		-- dot: his size as a far dot, an ant's, not his flag's (BugView).
		name = "Ant Banner Bearer",
		model = "Ant Banner Bearer", armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Ant" },
		minWave = math.huge, weight = 0, dot = 2.6,
		hp = 45, light = 2, heavy = 0, speed = 12, mass = 2, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		-- Rides a war snail and swings a hammer: one for every 2000 of the ants' troops (Sides.luau).
		name = "Ant Captain",
		model = "Ant Captain",
		keywords = { "Insect", "Large", "Ant" },
		minWave = math.huge, weight = 0, dot = 4.6, -- (his own size, not his flag's)
		hp = 400, light = 4, heavy = 2, speed = 12, mass = 9, heft = 12, damage = 30, ap = 3, range = 6, aggro = 28, attackCooldown = 1.5,
	},
	{
		-- Artillery: lobs a heavy shell that splashes, craters and shakes the screen.
		name = "Flea Mortar",
		model = "Flea",
		weapons = { right = "Drum Launcher" }, armor = { "Armor 2" },
		keywords = { "Insect", "Small", "Mortar" },
		minWave = 6, weight = 1, rise = 0.3,
		hp = 18, light = 0, heavy = 0, speed = 9, mass = 1.5, shell = 12, shellSpeed = 40, splash = 6, lob = true,
		damage = 14, ap = 3, range = 60, aggro = 62, attackCooldown = 2.5,
	},
	{
		-- Clash's outpost builders (Clash.luau), never in a wave: Fleas in yellow hard hats. priority: enemy blocks near
		-- one go for it first (Field.luau). Low aggro, so they keep walking to their site.
		name = "Engineer Flea",
		model = "Flea",
		weapons = { right = "Sword" }, armor = { "Armor 1", "Hard Hat" },
		keywords = { "Insect", "Small" },
		flag = Color3.fromRGB(240, 210, 40),
		minWave = math.huge, weight = 0, priority = true,
		hp = 60, light = 1, heavy = 0, speed = 10, mass = 1, heft = 1, damage = 2, ap = 0, range = 3.5, aggro = 6, attackCooldown = 1,
	},
	{
		-- Clash's enemy heroes and its champion (Clash.luau), never in a wave.
		-- shortcut: a big bug standing in for an enemy hero. PVP's enemy heroes are real ones, and a bug with these stats stands for each (Bugs.guise).
		name = "Enemy Hero",
		model = "Ant",
		weapons = {}, armor = { "Armor 1" },
		keywords = { "Insect", "Large" },
		flag = Color3.fromRGB(120, 0, 0),
		minWave = math.huge, weight = 0, hero = true, -- hero: a War Turtle can't crush it, and Telhi blocks weigh it as a hero (Field.luau)
		hp = 800, light = 4, heavy = 2, speed = 13, mass = 8, heft = 10, damage = 30, ap = 3, range = 5, aggro = 30, attackCooldown = 1.2, -- a champion has Missions.champion.hp
	},
	{
		-- Bought only (the armory's Base > Creeps), never in a wave. A walking fortress (server/WarTurtle.luau, its guns
		-- in WarTurtle above; its model, TurtleModel.luau, drawn by WarTurtles.client). girth: studs from its middle that
		-- enemies' bites and shots reach it at. static: Bugs.step leaves it alone; WarTurtle.luau walks it.
		name = "War Turtle",
		model = "War Turtle",
		keywords = { "Reptile", "Gargantuan", "Heavily Armored" },
		minWave = math.huge, weight = 0, static = true,
		hp = 20000, light = 3, heavy = 4, speed = 14, mass = 1000, heft = 30, damage = 20, ap = 3, range = 6, aggro = 25, attackCooldown = 2,
		girth = 30,
	},
	{
		-- The same at a quarter the size, off the delivery turtles once it's bought. weight: in the General's creep pool.
		name = "Baby War Turtle",
		model = "Baby War Turtle",
		keywords = { "Reptile", "Huge", "Heavily Armored" },
		minWave = math.huge, weight = 2, static = true,
		hp = 2000, light = 3, heavy = 4, speed = 12, mass = 1000, heft = 30, damage = 20, ap = 3, range = 6, aggro = 25, attackCooldown = 2,
		girth = 8,
	},
	-- Faction units (Factions.luau), never in a wave: their faction heroes summon them (Heroes.luau).
	-- shortcut: they borrow other factions' character models; give each its own once the faction art exists.
	{
		name = "Queensguard",
		model = "Ant",
		weapons = { right = "Knife", left = "Octagon Shield" }, armor = { "Armor 3" },
		keywords = { "Insect", "Medium", "Armored", "Ant" },
		minWave = math.huge, weight = 0,
		hp = 45, light = 3, heavy = 1, speed = 11, mass = 2.5, heft = 3, damage = 8, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "Gnat Swarmer",
		model = "Flea",
		weapons = { right = "Sword" },
		keywords = { "Insect", "Small" },
		minWave = math.huge, weight = 0,
		hp = 14, light = 0, heavy = 0, speed = 18, mass = 0.5, heft = 1, damage = 4, ap = 1, range = 3.5, aggro = 25, attackCooldown = 0.7,
	},
	{
		name = "Thrall",
		model = "Hungry Bug",
		keywords = { "Insect", "Small" },
		minWave = math.huge, weight = 0,
		hp = 30, light = 1, heavy = 0, speed = 12, mass = 1.5, heft = 2, damage = 6, ap = 0, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		-- shortcut: the Axe Mouse's character with a rifle. The Republic's armies field the Rabbit Gunner now; he's only hired (Warband.luau, saved by this name) and summoned (Heroes.luau, brask).
		name = "Rat Trooper",
		model = "Axe Mouse",
		weapons = { right = "SCAR-H" },
		keywords = { "Mammal", "Medium", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 30, light = 2, heavy = 0, speed = 12, mass = 2, shell = 2, shellSpeed = 90, damage = 8, ap = 3, range = 56, aggro = 60, attackCooldown = 0.6,
	},
	{
		-- The Republic's melee before it had rodents of its own; no army fields it now.
		name = "Rat Brawler",
		model = "Ant",
		weapons = { right = "Club" }, armor = { "Breastplate" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 38, light = 2, heavy = 0, speed = 12, mass = 2.5, heft = 3, damage = 8, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1.1,
	},
	{
		-- Rafa's sculpted mouse (tools/build-axe-mouse.py): the Republic's line infantry (Sides.luau). Stats are placeholders.
		name = "Axe Mouse",
		model = "Axe Mouse",
		weapons = { right = "Axe", left = "Round Shield" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 60, light = 3, heavy = 0, speed = 10, mass = 3, heft = 5, damage = 12, ap = 2, range = 4, aggro = 25, attackCooldown = 1.3,
	},
	{
		-- The baked mouse, fat (tools/sculpt-mouse-axeman.py, tools/axe-rat.py). Stats are placeholders, and no army fields him yet: he's in the Proving Grounds.
		name = "Axe Rat",
		model = "Axe Rat",
		weapons = { right = "Great Axe", left = "Quartered Shield" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 75, light = 3, heavy = 0, speed = 9, mass = 4, heft = 6, damage = 15, ap = 2, range = 4, aggro = 25, attackCooldown = 1.6,
	},
	{
		-- Rafa's three sculpted rabbits (tools/build-rabbits.py). Names and stats are placeholders, and no army fields them yet: they're in the Proving Grounds.
		name = "Rabbit Berserker",
		model = "Rabbit Berserker",
		weapons = { right = "Rabbit Axe", left = "Rabbit Left Axe" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 45, light = 2, heavy = 0, speed = 12, mass = 2.5, heft = 5, damage = 10, ap = 2, range = 4, aggro = 25, attackCooldown = 0.9,
	},
	{
		-- (see the Rabbit Berserker)
		name = "Rabbit Swordsman",
		model = "Rabbit Swordsman",
		weapons = { right = "Rabbit Sword", left = "Rabbit Shield" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 60, light = 3, heavy = 0, speed = 11, mass = 3, heft = 5, damage = 11, ap = 2, range = 4, aggro = 25, attackCooldown = 1.2,
	},
	{
		-- The rodents' standard rabbit (Rafa, 2026-12-28). His new body comes in with its meshes (docs/rodents-plan.md). Stats are placeholders.
		name = "Rabbit Mauler",
		model = "Rabbit Mauler",
		weapons = { right = "Rabbit Mace", left = "Rabbit Grip" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 75, light = 3, heavy = 0, speed = 9, mass = 4, heft = 8, damage = 16, ap = 2, range = 4, aggro = 25, attackCooldown = 1.7,
	},
	{
		-- The Republic's gunner (Rafa, 2026-12-28). Stats are the Rat Trooper's, as placeholders.
		name = "Rabbit Gunner",
		model = "Rabbit Gunner",
		weapons = { right = "Lever Gun" }, holds = { shoot = "cradle" },
		keywords = { "Mammal", "Medium", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 30, light = 2, heavy = 0, speed = 12, mass = 2, shell = 2, shellSpeed = 90, damage = 8, ap = 3, range = 56, aggro = 60, attackCooldown = 0.6,
	},
	{
		-- To the rabbits what the Ant Major is to the ants (Rafa, 2026-12-28; tools/build-rabbits.py -- mauler-hare). build: his Masher is 1.8 times what his arms would have. Stats are placeholders.
		name = "Hare",
		model = "Hare",
		weapons = { right = "Masher", left = "Rabbit Grip" }, holds = { right = "haft", left = "prop" }, build = { size = 3.14, fist = 1, upper = {} },
		keywords = { "Mammal", "Large", "Armored", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 130, light = 3, heavy = 1, speed = 10, mass = 6, heft = 12, damage = 24, ap = 3, range = 5.5, aggro = 27, attackCooldown = 2.1,
	},
	-- The Conclave's own soldiers (Rafa, 2026-12-29; tools/build-spider.py), in two outfits: a hood, or a helmet. They go through armor, hold the enemy fast,
	-- and strew webs in his way, but fall easily themselves. Stats are first guesses.
	-- stick (optional): whoever its shot hits is webbed to the spot for Web.STUN seconds (Bugs.stick). snare (optional): its shell leaves a web on the ground
	-- as wide as its splash, for so many seconds, and enemies in it are slowed (Bugs.snag).
	{
		-- The front line, a razor in each hand.
		name = "Spider Assassin",
		model = "Spider Hooded",
		weapons = { right = "Razor", left = "Razor" },
		keywords = { "Insect", "Medium", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 28, light = 1, heavy = 0, speed = 16, mass = 2, heft = 2, damage = 11, ap = 5, range = 3.5, aggro = 28, attackCooldown = 1,
	},
	{
		-- Cuts the armored ones open.
		name = "Spider Cutter",
		model = "Spider Helmet",
		weapons = { right = "Razor Sword" },
		keywords = { "Insect", "Medium" },
		minWave = math.huge, weight = 0,
		hp = 40, light = 2, heavy = 0, speed = 12, mass = 2, heft = 3, damage = 10, ap = 8, range = 4, aggro = 25, attackCooldown = 1.1,
	},
	{
		name = "Spider Trooper",
		model = "Spider Helmet",
		weapons = { right = "M16A4" }, holds = { shoot = "brace" },
		keywords = { "Insect", "Medium", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 28, light = 2, heavy = 0, speed = 12, mass = 2, shell = 1.5, shellSpeed = 75, damage = 6, ap = 4, range = 48, aggro = 54, attackCooldown = 0.75,
	},
	{
		-- A team of two: he never comes without his loader (with, as a Gunship its Dropship), and once that one is dead he fires `alone` times slower.
		name = "Spider Machinegunner",
		model = "Spider Helmet",
		weapons = { right = "M240B" }, holds = { shoot = "brace" },
		keywords = { "Insect", "Medium", "Gunner" },
		minWave = math.huge, weight = 0, with = "Spider Loader", alone = 2,
		hp = 45, light = 2, heavy = 0, speed = 9, mass = 3, shell = 2, shellSpeed = 110, damage = 5, ap = 4, range = 62, aggro = 66, attackCooldown = 0.15,
	},
	{
		-- Keeps at the gunner's side, and shoots whoever gets close. Never in an army by himself.
		name = "Spider Loader",
		model = "Spider Hooded",
		weapons = { right = "MP7" },
		keywords = { "Insect", "Medium", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 30, light = 1, heavy = 0, speed = 14, mass = 2, shell = 1.5, shellSpeed = 90, damage = 3, ap = 2, range = 30, aggro = 36, attackCooldown = 0.4,
	},
	{
		name = "Spider Sniper",
		model = "Spider Helmet",
		weapons = { right = "SRR-61" }, holds = { shoot = "brace" },
		keywords = { "Insect", "Medium", "Sniper" },
		minWave = math.huge, weight = 0,
		hp = 22, light = 1, heavy = 0, speed = 11, mass = 2, shell = 3, shellSpeed = 220, damage = 55, ap = 9, range = 125, aggro = 130, attackCooldown = 4,
	},
	{
		-- His bullets hardly hurt: they're webs.
		name = "Spider Web Sniper",
		model = "Spider Hooded",
		weapons = { right = "Long Rifle" }, holds = { shoot = "brace" },
		keywords = { "Insect", "Medium", "Sniper" },
		minWave = math.huge, weight = 0, stick = true,
		hp = 22, light = 1, heavy = 0, speed = 11, mass = 2, shell = 1.5, shellSpeed = 220, color = Color3.fromRGB(226, 226, 232), damage = 4, ap = 4, range = 105, aggro = 110, attackCooldown = 6,
	},
	{
		-- A big one, who throws balls of web.
		name = "Spider Webber",
		model = "Spider Hooded",
		weapons = { right = "Web Ball" }, look = { scale = 1.7 },
		keywords = { "Insect", "Large", "Mortar" },
		minWave = math.huge, weight = 0, snare = 8,
		hp = 130, light = 3, heavy = 1, speed = 9, mass = 6, shell = 4, shellSpeed = 40, splash = 7, lob = true, color = Color3.fromRGB(226, 226, 232),
		damage = 5, ap = 3, range = 55, aggro = 60, attackCooldown = 6,
	},
	-- Escorts (Heroes.luau passives), never in a wave: they keep spawning at their hero.
	{
		name = "Ant Major",
		model = "Ant Major",
		weapons = { right = "M240B" }, armor = { "Armor 3" },
		keywords = { "Insect", "Large", "Armored", "Ant", "Gunner", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 90, light = 3, heavy = 1, speed = 11, mass = 5, shell = 3, shellSpeed = 110, damage = 6, ap = 2, range = 60, aggro = 62, attackCooldown = 0.2,
	},
	{
		name = "Bee Guard",
		model = "Bee",
		weapons = { right = "Fork", left = "Shield" }, armor = { "Bee Armor 2" },
		keywords = { "Insect", "Medium", "Armored", "Bee", "Flyer" },
		minWave = math.huge, weight = 0,
		hp = 80, light = 3, heavy = 1, speed = 14, mass = 3, heft = 4, damage = 12, ap = 2, range = 3.5, aggro = 28, attackCooldown = 0.8,
	},
	-- The Bee Kingdom's army (Sides.luau), all of it on the wing (the Flyer keyword).
	-- shortcut: placeholder stats, between the ants' and the fleas' they replaced.
	{
		name = "Bee Swordsman",
		model = "Bee",
		weapons = { right = "Sword" }, armor = { "Bee Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer" },
		minWave = math.huge, weight = 0,
		hp = 28, light = 1, heavy = 0, speed = 16, mass = 1.5, heft = 2, damage = 9, ap = 2, range = 3.5, aggro = 28, attackCooldown = 1,
	},
	{
		name = "Bee Gunner",
		model = "Bee",
		weapons = { right = "QBZ-95-1" }, armor = { "Bee Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 22, light = 0, heavy = 0, speed = 14, mass = 1.5, shell = 1.5, shellSpeed = 70, damage = 6, ap = 2, range = 52, aggro = 58, attackCooldown = 0.8,
	},
	{
		name = "Bee Shielder",
		model = "Bee",
		weapons = { right = "Sword", left = "Shield" }, armor = { "Bee Armor 2" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 42, light = 4, heavy = 0, speed = 13, mass = 2.5, heft = 2, damage = 6, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	-- Flies wide round the enemy's line and falls on the shooters behind it (Tactics.sortie).
	{
		name = "Bee Skirmisher",
		model = "Bee",
		weapons = { right = "Sword", left = "Sword" }, armor = { "Bee Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Flanker" },
		minWave = math.huge, weight = 0,
		hp = 24, light = 0, heavy = 0, speed = 22, mass = 1.5, heft = 2, damage = 8, ap = 2, range = 3.5, aggro = 32, attackCooldown = 0.7,
	},
	-- The hive's mortar: flies back and forth over the enemy, dropping bombs. range: from up there, so about 10 studs to each side from the top of its swarm, 24 from the bottom.
	{
		name = "Bee Bombardier",
		model = "Bee",
		weapons = { right = "Bomb" }, armor = { "Bee Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Bomber" },
		minWave = math.huge, weight = 0,
		shell = 12, shellSpeed = 40, splash = 6, lob = true, hp = 22, light = 0, heavy = 0, speed = 15, mass = 2,
		damage = 14, ap = 3, range = 28, aggro = 40, attackCooldown = 5,
	},
	{
		name = "Bee Banner Bearer",
		model = "Bee Banner Bearer", armor = { "Bee Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer" },
		minWave = math.huge, weight = 0, dot = 2.6,
		hp = 45, light = 2, heavy = 0, speed = 15, mass = 1.5, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "Bumblebee Brawler",
		model = "Bumblebee",
		weapons = {},
		keywords = { "Insect", "Large", "Bee", "Flyer", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 100, light = 2, heavy = 1, speed = 13, mass = 5, heft = 8, damage = 12, ap = 2, range = 4.5, aggro = 28, attackCooldown = 0.8,
	},
	{
		name = "Bumblebee Smasher",
		model = "Bumblebee",
		weapons = { right = "Masher" }, holds = { swing = "wield" },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Armored", "Shocktroop" },
		minWave = math.huge, weight = 0,
		sidearm = { hands = { "leftLow" }, weapon = "Shorty 12g", damage = 10, ap = 2, range = 22, every = 2, shell = 2, shellSpeed = 90, flash = 0.8 }, -- (first-guess numbers)
		hp = 110, light = 3, heavy = 1, speed = 11, mass = 6, heft = 14, damage = 26, ap = 4, range = 5.5, aggro = 28, attackCooldown = 2,
	},
	{
		-- The hive's biggest (Rafa, 2026-12-29; tools/build-rumblebee.py), after the Bumblebee Smasher: slower, tougher, and his blows go through armor.
		-- First-guess stats.
		name = "Rumblebee",
		model = "Rumblebee",
		weapons = { right = "Super Masher" }, holds = { swing = "heave" }, build = { size = 2.5, fist = 1, upper = {} },
		sidearm = { hands = { "rightLow", "leftLow" }, weapon = "CBJ-MS", damage = 5, ap = 1, range = 35, every = 0.25, shell = 1.5, shellSpeed = 90, flash = 0.5 }, -- (first-guess numbers)
		keywords = { "Insect", "Large", "Bee", "Flyer", "Heavily Armored", "Shocktroop", "Miniboss", "Super Creep" },
		minWave = math.huge, weight = 0, flank = "Bee Banner Bearer",
		hp = 200, light = 4, heavy = 2, speed = 9, mass = 9, heft = 20, damage = 40, ap = 5, range = 7, aggro = 28, attackCooldown = 2.4,
	},
	{
		-- His other version (Rafa, 2026-12-29): the Super Shotgun in both big hands, and in the small left one a shield, which is his extra armor here.
		name = "Rumblebee Shotgunner",
		model = "Rumblebee Shotgunner",
		weapons = { right = "Super Shotgun", leftLow = "Octagon Shield" }, holds = { shoot = "hip", leftLow = "ward" }, build = { size = 2.5, low = 1.2, fist = 1, upper = {} },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Heavily Armored", "Shocktroop", "Miniboss" },
		minWave = math.huge, weight = 0, flank = "Bee Banner Bearer",
		hp = 200, light = 5, heavy = 3, speed = 9, mass = 9, shell = 3, shellSpeed = 90, damage = 60, ap = 3, range = 25, aggro = 30, attackCooldown = 2,
	},
	{
		-- Shoots lightning (bolt). Where a shot misses, a mortar shell goes off on the ground (miss, Bugs.luau).
		name = "Bumblebee AntiArmor",
		model = "Bumblebee",
		weapons = { right = "Screw Sniper" }, holds = { shoot = "heft" },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Sniper" },
		minWave = math.huge, weight = 0,
		hp = 90, light = 2, heavy = 1, speed = 10, mass = 6, shell = 4, shellSpeed = 400, bolt = true, color = Color3.fromRGB(150, 220, 255),
		miss = { shell = 12, shellSpeed = 60, splash = 6, damage = 14, ap = 3 },
		damage = 120, ap = 8, range = 140, aggro = 145, attackCooldown = 4,
	},
	{
		-- Short reach, but it goes through heavy armor.
		name = "Bumblebee Melta",
		model = "Bumblebee",
		weapons = { right = "Melta" }, holds = { shoot = "heft" },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Gunner", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 100, light = 2, heavy = 1, speed = 12, mass = 6, shell = 4, shellSpeed = 55, color = Color3.fromRGB(255, 120, 30),
		damage = 30, ap = 6, range = 32, aggro = 46, attackCooldown = 0.75,
	},
	-- Their engineers and heroes, in place of the Engineer Flea and the Enemy Hero (Sides.luau).
	{
		name = "Ant Engineer",
		model = "Ant",
		weapons = { right = "Miter" }, armor = { "Armor 1", "Hard Hat" },
		keywords = { "Insect", "Medium", "Ant" },
		flag = Color3.fromRGB(240, 210, 40),
		minWave = math.huge, weight = 0, priority = true,
		hp = 60, light = 1, heavy = 0, speed = 10, mass = 2, heft = 1, damage = 2, ap = 0, range = 3.5, aggro = 6, attackCooldown = 1,
	},
	{
		name = "Bee Engineer",
		model = "Bee",
		weapons = { right = "Club" }, armor = { "Bee Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer" },
		flag = Color3.fromRGB(240, 210, 40),
		minWave = math.huge, weight = 0, priority = true,
		hp = 60, light = 1, heavy = 0, speed = 10, mass = 2, heft = 1, damage = 2, ap = 0, range = 3.5, aggro = 6, attackCooldown = 1,
	},
	{
		name = "Enemy Bee Hero",
		model = "Bumblebee",
		weapons = {},
		keywords = { "Insect", "Large", "Bee", "Flyer" },
		flag = Color3.fromRGB(120, 0, 0),
		minWave = math.huge, weight = 0, hero = true,
		hp = 800, light = 4, heavy = 2, speed = 13, mass = 8, heft = 10, damage = 30, ap = 3, range = 5, aggro = 30, attackCooldown = 1.2,
	},
	{
		name = "Rodent Engineer",
		model = "Axe Mouse",
		weapons = { right = "Club" },
		keywords = { "Mammal", "Medium" },
		flag = Color3.fromRGB(240, 210, 40),
		minWave = math.huge, weight = 0, priority = true,
		hp = 60, light = 1, heavy = 0, speed = 10, mass = 2, heft = 1, damage = 2, ap = 0, range = 3.5, aggro = 6, attackCooldown = 1,
	},
	{
		name = "Enemy Rodent Hero",
		model = "Rabbit Mauler",
		weapons = { right = "Rabbit Mace", left = "Rabbit Grip" },
		keywords = { "Mammal", "Large" },
		flag = Color3.fromRGB(120, 0, 0),
		minWave = math.huge, weight = 0, hero = true,
		hp = 800, light = 4, heavy = 2, speed = 13, mass = 8, heft = 10, damage = 30, ap = 3, range = 5, aggro = 30, attackCooldown = 1.2,
	},
	-- Not in any army yet, but for the Beetle Warrior and the Roach Warrior: they stand in the Proving Grounds. To field one, add it to Sides.luau, Warband.luau or a hero's summons.
	-- shortcut: their stats are placeholders, the Ant Warrior's and the Ant Major's with a longer reach and a heavier hand.
	{
		name = "Ant Spear",
		model = "Ant",
		weapons = { right = "Spear" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Ant" },
		minWave = math.huge, weight = 0,
		hp = 32, light = 2, heavy = 0, speed = 12, mass = 2, heft = 3, damage = 7, ap = 2, range = 5, aggro = 25, attackCooldown = 1.2,
	},
	{
		name = "Beetle Warrior",
		model = "Beetle",
		weapons = { right = "Kanabo" }, armor = { "Armor 3" },
		keywords = { "Insect", "Large", "Armored", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 90, light = 3, heavy = 1, speed = 11, mass = 5, heft = 8, damage = 14, ap = 2, range = 5, aggro = 25, attackCooldown = 1.4,
	},
	{
		-- The Red Ant Empire's Beetle Warrior: lighter and quicker. Its model has plain eggs for a body until its meshes are uploaded (tools/build-roach-game.py).
		name = "Roach Warrior",
		model = "Roach",
		weapons = { right = "Club" }, armor = { "Armor 3" },
		keywords = { "Insect", "Large", "Armored", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 75, light = 2, heavy = 1, speed = 13, mass = 4, heft = 6, damage = 11, ap = 2, range = 5, aggro = 25, attackCooldown = 1.1,
	},
	{
		-- The Conclave's miniboss (Rafa, 2026-12-28; tools/build-spider-lord.py), one for every 2000 of its troops (Sides.luau). web: he shoots one at
		-- whoever he's fighting within `range`, every so many seconds, each hand in turn, and it's stuck for Web.STUN seconds (Bugs.web).
		-- shortcut: always the Loud loadout, the only one whose weapons are all in Gear.luau; and first-guess stats.
		name = "Spider Lord",
		model = "Spider Lord",
		weapons = SpiderLord.loadouts.Loud.weapons, holds = SpiderLord.loadouts.Loud.holds, build = SpiderLord.build, look = SpiderLord.look,
		keywords = { "Insect", "Huge", "Gunner", "Miniboss", "Super Creep" },
		minWave = math.huge, weight = 0, flank = "Spider Banner Bearer", web = { range = 45, every = 7 },
		hp = 1500, light = 4, heavy = 3, speed = 11, mass = 14, shell = 3, shellSpeed = 110, damage = 9, ap = 3, range = 60, aggro = 65, attackCooldown = 0.15,
	},
	-- The other factions' minibosses (Rafa, 2026-12-29; tools/build-minibosses.py), one for every 2000 or so of their troops (Sides.luau). First-guess stats.
	{
		-- Like the Ant Major, but super. A butcher's knife as long as he is tall, and for whoever is out of its reach an elephant gun, made for tanks.
		name = "Super Major",
		model = "Super Major",
		weapons = { right = "Butcher Knife" }, holds = { swing = "haul" },
		keywords = { "Insect", "Huge", "Heavily Armored", "Ant", "Shocktroop", "Miniboss", "Super Creep" },
		minWave = math.huge, weight = 0, flank = "Ant Banner Bearer", swap = { to = "Super Major Gunner", beyond = 26 },
		hp = 1500, light = 4, heavy = 4, speed = 11, mass = 13, heft = 24, damage = 70, ap = 6, range = 8, aggro = 95, attackCooldown = 2.2,
	},
	{
		name = "Super Major Gunner",
		model = "Super Major",
		weapons = { right = "Elephant Gun" }, holds = { shoot = "heft" },
		keywords = { "Insect", "Huge", "Heavily Armored", "Ant", "Shocktroop", "Miniboss", "Super Creep" },
		minWave = math.huge, weight = 0, flank = "Ant Banner Bearer", swap = { to = "Super Major", within = 16 },
		hp = 1500, light = 4, heavy = 4, speed = 11, mass = 13, shell = 12, shellSpeed = 260, pierces = 7, damage = 150, ap = 12, range = 90, aggro = 95, attackCooldown = 3.2,
	},
	{
		-- A hare the size of a house, in armor like Kett's.
		name = "Giant Rabbit",
		model = "Giant Rabbit",
		weapons = { right = "Jishin Kanabo", left = "Rabbit Grip" },
		keywords = { "Mammal", "Huge", "Heavily Armored", "Shocktroop", "Miniboss", "Super Creep" },
		minWave = math.huge, weight = 0, flank = "Rodent Banner Bearer",
		hp = 1800, light = 4, heavy = 5, speed = 12, mass = 15, heft = 26, damage = 65, ap = 5, range = 8, aggro = 32, attackCooldown = 2.2,
	},
	{
		-- No bigger than any flea, and nobody's match: the fastest blade there is, and a shot at him finds him gone (dodges: Bugs.sidestep).
		name = "Flea Blademaster",
		model = "Flea Blademaster",
		weapons = { right = "Long Sword" },
		keywords = { "Insect", "Small", "Shocktroop", "Miniboss", "Super Creep" },
		minWave = math.huge, weight = 0, flank = "Flea Banner Bearer", dodges = 1.2,
		hp = 900, light = 3, heavy = 1, speed = 22, mass = 2, heft = 8, damage = 55, ap = 8, range = 8, aggro = 40, attackCooldown = 1,
	},
	-- The rodents', the League's and the Conclave's flagbearers, only ever at a miniboss's sides (flank). shortcut: borrowed bodies and first-guess stats, until they have their own.
	{
		name = "Rodent Banner Bearer",
		model = "Rabbit Mauler",
		weapons = { right = "Rabbit Mace" }, armor = { "War Banner" },
		keywords = { "Mammal", "Medium" },
		minWave = math.huge, weight = 0, dot = 2.6,
		hp = 45, light = 2, heavy = 0, speed = 12, mass = 2, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "Flea Banner Bearer",
		model = "Flea",
		weapons = { right = "Sword" }, armor = { "Armor 1", "War Banner" },
		keywords = { "Insect", "Small" },
		minWave = math.huge, weight = 0, dot = 1.8,
		hp = 40, light = 2, heavy = 0, speed = 14, mass = 1, heft = 1, damage = 6, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	{
		name = "Spider Banner Bearer",
		model = "Spider Helmet",
		weapons = { right = "Razor" }, armor = { "War Banner" },
		keywords = { "Insect", "Medium" },
		minWave = math.huge, weight = 0, dot = 2.6,
		hp = 45, light = 2, heavy = 0, speed = 12, mass = 2, heft = 2, damage = 7, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	-- The League's two officers (Rafa, 2026-12-29; Sides.luau). shortcut: first-guess stats.
	{
		-- One for every 200 of its troops, under a big war banner: the League's flagbearer too (BugNet.bears). dot: his own size, not his flag's.
		name = "Flea Captain",
		model = "Flea",
		weapons = { right = "Sword" }, armor = { "Armor 3", "Steel Helmet", "War Banner" },
		keywords = { "Insect", "Small", "Armored" },
		minWave = math.huge, weight = 0, dot = 1.8,
		hp = 140, light = 3, heavy = 1, speed = 13, mass = 2, heft = 4, damage = 14, ap = 3, range = 4, aggro = 28, attackCooldown = 0.9,
	},
	{
		-- One for every 500: a roach under a big pack, with a razor twice an ant's.
		name = "Pack Roach",
		model = "Roach",
		weapons = { right = "Razor" }, armor = { "Armor 3", "Big Backpack" }, build = { size = 2, fist = 1, upper = {} },
		keywords = { "Insect", "Large", "Armored", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 260, light = 3, heavy = 2, speed = 12, mass = 6, heft = 9, damage = 26, ap = 4, range = 6, aggro = 28, attackCooldown = 1.2,
	},
	-- Dragonflies, wild ones broken in (Rafa, 2026-12-28; tools/build-dragonfly.py, DragonflyCrew.luau): four kinds, each with its way of flying
	-- (flight: server/Dogfight.luau). Every army flies them (Sides.luau), under its own crews: the twins below.
	-- shortcut: a stopgap until each faction has fliers of its own (Rafa, 2026-12-29).
	-- shortcut: first-guess stats; the riders fall with him; far off, as numbers (Blocks.luau), only his main weapon counts, and each bomb as one shot.
	-- leash: how far from his block he goes after an enemy. tail: the rear gunner's own gun, on whoever they fight once it's behind them (Bugs.tail).
	{
		-- Two ants in the middle load and fire a minigun, at whoever is below on his left. He circles them, that side always to them, and dodges: a shot at him
		-- makes him turn hard away, up or down, once every `dodges` seconds (Bugs.sidestep). with: he never comes without his Dropship.
		name = "Dragonfly Gunship",
		model = "Dragonfly Gunship",
		weapons = { right = "Heavy MG" }, riders = { "Ant Warrior", "Ant Gunner", "Ant Warrior" },
		keywords = { "Insect", "Huge", "Flyer", "Gunner", "Monstrum" },
		minWave = math.huge, weight = 0, dot = 6, flight = "orbit", leash = 600, dodges = 3, with = "Dragonfly Dropship",
		hp = 340, light = 2, heavy = 1, speed = 66, mass = 8, shell = 2, shellSpeed = 330, damage = 7, ap = 2, range = 480, aggro = 650, attackCooldown = 0.15,
	},
	{
		-- The pilot fires the two machine guns on his harness as he runs in. Much the fastest: by more than their speeds' standard deviation (below).
		name = "Dragonfly Fighter",
		model = "Dragonfly Fighter",
		weapons = { right = "M60E4" }, riders = { "Ant Warrior", "Ant Gunner" },
		keywords = { "Insect", "Huge", "Flyer", "Gunner", "Monstrum" },
		minWave = math.huge, weight = 0, dot = 6, flight = "runs", leash = 1200,
		tail = { damage = 7, ap = 2, range = 450, every = 0.3, shell = 2, shellSpeed = 330, flash = 0.8 },
		hp = 200, light = 1, heavy = 1, speed = 138, mass = 6, shell = 2, shellSpeed = 420, damage = 9, ap = 2, range = 500, aggro = 800, attackCooldown = 0.2,
	},
	{
		-- He dives at them and lets `racks` bombs go from the belt round his middle, to both sides by turns, a flea at the levers.
		name = "Dragonfly Dive Bomber",
		model = "Dragonfly Dive Bomber",
		weapons = { right = "Bomb" }, riders = { "Ant Warrior", "Engineer Flea", "Ant Gunner" },
		keywords = { "Insect", "Huge", "Flyer", "Monstrum" },
		minWave = math.huge, weight = 0, dot = 6, flight = "dives", leash = 1200, racks = 6,
		tail = { damage = 7, ap = 2, range = 450, every = 0.3, shell = 2, shellSpeed = 330, flash = 0.8 },
		hp = 260, light = 2, heavy = 1, speed = 90, mass = 8, shell = 12, shellSpeed = 40, splash = 6, lob = true, drop = true,
		damage = 20, ap = 3, range = 18, aggro = 750, attackCooldown = 2.5,
	},
	{
		-- Unarmed. He comes only with a Gunship, circles with it (Bugs.follow), and once it's in a fight lands his troops behind it: who sits on his benches.
		name = "Dragonfly Dropship",
		model = "Dragonfly Dropship",
		weapons = {}, riders = { "Ant Warrior", "Ant Gunner", "Ant Warrior", "Ant Warrior", "Ant Gunner" },
		keywords = { "Insect", "Huge", "Flyer", "Monstrum" },
		minWave = math.huge, weight = 0, dot = 6, flight = "hauls",
		hp = 380, light = 3, heavy = 1, speed = 66, mass = 9, heft = 0, damage = 0, ap = 0, range = 0, aggro = 0, attackCooldown = 1,
	},
	-- The fungal dead, only in a Fungal Incursion (Incursion.luau says who comes on which tier, server/Incursion.luau
	-- spawns them): other units' characters, sick and overgrown (look.fungus).
	-- shortcut: borrowed models and first-guess stats; far away they show in their model's own frames, if any.
	{
		name = "Shambler",
		model = "Ant",
		weapons = {},
		keywords = { "Insect", "Medium" },
		look = { color = Color3.fromRGB(96, 104, 72), fungus = Color3.fromRGB(196, 150, 92) },
		minWave = math.huge, weight = 0, fungal = true,
		hp = 30, light = 0, heavy = 0, speed = 9, mass = 2, heft = 2, damage = 6, ap = 0, range = 3.5, aggro = 40, attackCooldown = 1.3,
	},
	{
		name = "Spore Runner",
		model = "Flea",
		weapons = {},
		keywords = { "Insect", "Small" },
		look = { color = Color3.fromRGB(120, 112, 62), fungus = Color3.fromRGB(206, 96, 70) },
		minWave = math.huge, weight = 0, fungal = true,
		hp = 16, light = 0, heavy = 0, speed = 19, mass = 1, heft = 1, damage = 5, ap = 0, range = 3.5, aggro = 40, attackCooldown = 0.9,
	},
	{
		name = "Infected Gunner",
		model = "Ant",
		weapons = { right = "AKU-12" },
		keywords = { "Insect", "Medium", "Gunner" },
		look = { color = Color3.fromRGB(84, 98, 82), fungus = Color3.fromRGB(150, 170, 90) },
		minWave = math.huge, weight = 0, fungal = true,
		hp = 28, light = 1, heavy = 0, speed = 9, mass = 2, shell = 1, shellSpeed = 70, damage = 6, ap = 1, range = 60, aggro = 75, attackCooldown = 1,
	},
	{
		name = "Bloater",
		model = "Bumblebee",
		weapons = {},
		keywords = { "Insect", "Large" },
		look = { color = Color3.fromRGB(128, 120, 66), fungus = Color3.fromRGB(170, 88, 128), scale = 1.25 },
		minWave = math.huge, weight = 0, fungal = true,
		hp = 160, light = 0, heavy = 0, speed = 7, mass = 7, heft = 12, damage = 18, ap = 1, range = 5, aggro = 40, attackCooldown = 2,
	},
	{
		name = "Infected Beetle",
		model = "Beetle",
		weapons = {}, armor = { "Armor 3" },
		keywords = { "Insect", "Large", "Armored" },
		look = { color = Color3.fromRGB(70, 82, 62), fungus = Color3.fromRGB(196, 150, 92) },
		minWave = math.huge, weight = 0, fungal = true,
		hp = 100, light = 4, heavy = 2, speed = 10, mass = 5, heft = 8, damage = 16, ap = 2, range = 5, aggro = 40, attackCooldown = 1.5,
	},
	{
		name = "Fungal Brute",
		model = "Beetle",
		weapons = {},
		keywords = { "Insect", "Huge", "Heavily Armored", "Shocktroop" },
		look = { color = Color3.fromRGB(88, 74, 80), fungus = Color3.fromRGB(206, 96, 70), scale = 2.2 },
		minWave = math.huge, weight = 0, fungal = true,
		hp = 900, light = 5, heavy = 4, speed = 9, mass = 20, heft = 26, damage = 45, ap = 5, range = 8, aggro = 50, attackCooldown = 2.4,
	},
	{
		-- Where they come from: destroy them all to win. girth: the server stands its model, not BugView (as a War Turtle).
		name = "Fungal Nest",
		model = "Fungal Nest",
		keywords = { "Insect", "Huge" },
		minWave = math.huge, weight = 0, fungal = true, static = true,
		hp = 600, light = 2, heavy = 1, speed = 0, mass = 1000, heft = 0, damage = 0, ap = 0, range = 0, aggro = 0, attackCooldown = 1,
		girth = 4,
	},
	{
		-- What there is to hit of an outpost's machine gun (server/Structures.luau, which also fires it). girth: never drawn, so the model is only borrowed.
		name = "Outpost Gun",
		model = "Fungal Nest",
		keywords = { "Robot", "Huge" },
		minWave = math.huge, weight = 0, static = true,
		hp = 600, light = 3, heavy = 2, speed = 0, mass = 1000, heft = 0, damage = 0, ap = 0, range = 0, aggro = 0, attackCooldown = 1,
		girth = 3,
	},
}

-- The Red Ant Empire's ants (Sides.luau): the black ones' twins, name for name, in orange-red. swap: the black ants' skin and
-- eyelids (tools/build-ant.py, build-ant-major.py), and theirs. frames: what their far-view frames' names start with (BugView).
Units.RED = { frames = "Red ", swap = {
	{ Color3.fromRGB(24, 22, 26), Color3.fromRGB(230, 88, 26) },
	{ Color3.fromRGB(46, 43, 50), Color3.fromRGB(170, 58, 18) },
} }
for i = 1, #Units.list do
	local u = Units.list[i] :: any
	if (table.find(u.keywords, "Ant") and u.name ~= "Ant Spear") or u.name == "Enemy Hero" or u.riders then
		local red = table.clone(u)
		red.name, red.look = "Red " .. u.name, Units.RED
		if u.riders then -- (the fleas are the same in both)
			red.riders, red.with = {}, u.with and "Red " .. u.with
			for seat, rider in u.riders do
				red.riders[seat] = if rider:find("^Ant") then "Red " .. rider else rider
			end
		end
		red.flank = u.flank and "Red " .. u.flank
		if u.swap then
			red.swap = table.clone(u.swap)
			red.swap.to = "Red " .. u.swap.to
		end
		if u.look and u.look.scale then
			red.look = table.clone(Units.RED)
			red.look.scale = u.look.scale
		end
		red.minWave, red.weight, red.rise, red.ally = math.huge, 0, nil, nil
		table.insert(Units.list, red)
	end
end

-- The other factions' dragonflies: the ants', name for name, with who sits where an ant warrior, gunner or the engineer does.
Units.CREWS = {
	{ "Bee", "Bee Swordsman", "Bee Gunner", "Bee Engineer" },
	{ "Rodent", "Rabbit Swordsman", "Rabbit Gunner", "Rabbit Gunner" },
	{ "Spider", "Spider Assassin", "Spider Trooper", "Spider Trooper" },
	{ "Flea", "Flea", "Rifle Flea", "Engineer Flea" },
}
for i = 1, #Units.list do
	local u = Units.list[i] :: any
	if u.riders and not u.look then
		for _, crew in Units.CREWS do -- (a list: server and client must number the units alike)
			local who, own = crew[1], table.clone(u)
			own.name, own.with, own.riders = who .. " " .. u.name, u.with and who .. " " .. u.with, {}
			for seat, rider in u.riders do
				own.riders[seat] = crew[1 + table.find({ "Ant Warrior", "Ant Gunner", "Engineer Flea" }, rider) :: number]
			end
			table.insert(Units.list, own)
		end
	end
end

-- Bees don't wear clothes: their fur covers that, and the Bee Kingdom's wear armor over it. Those hired by others (Warband.luau) dress as their hosts do.
for i = 1, #Units.list do
	if Units.list[i].name == "Bee Swordsman" then
		local hired = table.clone(Units.list[i] :: any)
		hired.name, hired.armor = "Hired Bee Swordsman", { "Armor 1" }
		table.insert(Units.list, hired)
	end
end

Units.byName = {} :: { [string]: any }
for _, u in Units.list :: { any } do
	assert(not Units.byName[u.name], "two units named " .. u.name)
	Units.byName[u.name] = Units.unit(u)
end
do
	local fastest, others = Units.byName["Dragonfly Fighter"].speed, 0
	local kinds = { "Dragonfly Gunship", "Dragonfly Fighter", "Dragonfly Dive Bomber", "Dragonfly Dropship" }
	local mean, spread = 0, 0
	for _, name in kinds do
		mean += Units.byName[name].speed / #kinds
	end
	for _, name in kinds do
		local speed = Units.byName[name].speed
		spread += (speed - mean) ^ 2 / #kinds
		others = if name == "Dragonfly Fighter" then others else math.max(others, speed)
	end
	assert(fastest >= others + math.sqrt(spread), "the Fighter is the fastest dragonfly by a standard deviation")
end
for _, u in Units.list :: { any } do
	local other = u.swap and assert(Units.byName[u.swap.to], u.name .. " swaps to a unit that doesn't exist")
	if other then
		assert(other.swap.to == u.name and other.model == u.model and other.hp == u.hp and other.speed == u.speed and other.traits.line == u.traits.line, u.name .. " is one bug, whatever it holds")
		assert((u.swap.beyond or math.huge) > (other.swap.beyond or other.swap.within), u.name .. " would swap back and forth")
	end
end
for _, u in Units.list :: { any } do
	assert((u.flank ~= nil) == (table.find(u.keywords, "Miniboss") ~= nil) and (not u.flank or Units.byName[u.flank]), u.name .. ": a miniboss, and nobody else, has a flagbearer at each side")
end
for name in Traits.names do
	assert(Units.byName[name], "traits for a unit that doesn't exist: " .. name)
end

-- A copy of a unit with some of its numbers changed, also on the row it changes over to (swap).
function Units.altered(u, set: { [string]: any })
	local function with(row)
		local c = table.clone(row)
		for k, v in set do
			c[k] = v
		end
		return c
	end
	local mine = with(u)
	if u.swap then
		local other = with(Units.byName[u.swap.to])
		mine.swap, other.swap = table.clone(u.swap), table.clone(other.swap)
		mine.swap.stats, other.swap.stats = other, mine
	end
	return mine
end
do
	local major = Units.altered(Units.byName["Super Major"], { hp = 1 })
	local gunner = major.swap.stats
	assert(gunner.hp == 1 and gunner.swap.stats == major and Units.byName["Super Major"].hp > 1 and not Units.byName["Super Major"].swap.stats, "both rows are altered, and only the copies")
end

-- A fresh model of a unit (or a hero that borrows one), where its character model stands, facing -Z, with its gear on.
function Units.build(u): Model
	local source = script.Parent.Models.Bugs:FindFirstChild(u.model)
	local m = assert(source, "no character model " .. tostring(u.model) .. " (Models/Bugs)"):Clone() :: Model
	if u.look then
		require(script.Parent.StandIns).dress(m, u.look)
	end
	if u.riders then
		local riders = {}
		for i, name in u.riders do
			local rider = table.clone(Units.byName[name])
			if not DragonflyCrew.of[u.model].seats[i].at then -- (only those on a bench bring their own weapons)
				rider.weapons = {}
			end
			table.insert(riders, Units.build(rider))
		end
		DragonflyCrew.board(m, riders)
	else
		local weapons = u.weapons
		if u.sidearm then
			weapons = table.clone(weapons)
			for _, hand in u.sidearm.hands do
				weapons[hand] = u.sidearm.weapon
			end
		end
		Gear.equip(m, weapons, u.armor, u.holds, u.build)
	end
	m.Name = u.name -- (after: a suit goes by the model's own name)
	return m
end

return Units
