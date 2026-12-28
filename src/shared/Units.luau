-- Every unit in the game, and how one is put together. A unit is four parts:
--   model     its character: whose body it has (Models/Bugs/<model>.rbxmx). Many units can share one.
--   weapons   what it fights with, by hand: { right = "Sword", left = "Shield" } (also rightLow and leftLow, a second pair of
--             arms), and armor, what it wears: { "Helmet" }. Both from Gear.luau. The weapon decides how the arm holds it and
--             strikes, and whether the unit shoots. {}: bare-handed. No weapons at all: whatever the model was drawn with.
--             holds (optional): its own way of holding what others hold some other way: { shoot = "brace" } takes a gun in both hands.
--   keywords  its kind, size and roles (Keywords.luau), which decide how it behaves (Traits.luau): an Armored unit stands in
--             front, a Shocktroop leads the assault, a Sniper picks off the toughest.
--   name      its own, which can set it apart from others with the same keywords (Traits.names).
-- Then its numbers, and look (optional): the model repainted, scaled or given wings (StandIns.luau).
-- Heroes are built the same way (Heroes.buildModel): model, weapons, armor and keywords in Heroes.luau.
local Gear = require(script.Parent.Gear)
local Keywords = require(script.Parent.Keywords)
local Traits = require(script.Parent.Traits)

local Units = {}

-- Checks a unit's four parts and works out what follows from them: ranged (its weapon shoots) and traits.
function Units.unit(u)
	assert(u.name and u.model, "a unit needs a name and a model")
	Gear.check(u.name, u.weapons, u.armor)
	Keywords.check(u.name, u.keywords)
	u.ranged = Gear.ranged(u.weapons)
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
		hp = 16, light = 0, heavy = 0, speed = 12, mass = 1, shell = 1, shellSpeed = 70, damage = 5, ap = 2, range = 26, aggro = 32, attackCooldown = 1.8,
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
		hp = 18, light = 0, heavy = 0, speed = 12, mass = 1, shell = 1.5, shellSpeed = 65, damage = 3, ap = 1, range = 22, aggro = 30, attackCooldown = 1.5,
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
		hp = 26, light = 1, heavy = 0, speed = 12, mass = 2, shell = 1.5, shellSpeed = 70, damage = 6, ap = 2, range = 24, aggro = 30, attackCooldown = 1.5,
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
		damage = 14, ap = 3, range = 30, aggro = 32, attackCooldown = 5,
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
		-- shortcut: a big bug standing in for an enemy hero; make it a real HeroBody once heroes can fight for the Swarm.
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
		-- shortcut: the Axe Mouse's character with a rifle, until the Republic has a gunner of its own.
		name = "Rat Trooper",
		model = "Axe Mouse",
		weapons = { right = "SCAR-H" },
		keywords = { "Mammal", "Medium", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 30, light = 2, heavy = 0, speed = 12, mass = 2, shell = 2, shellSpeed = 90, damage = 8, ap = 3, range = 28, aggro = 32, attackCooldown = 1.2,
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
		-- (see the Rabbit Berserker)
		name = "Rabbit Mauler",
		model = "Rabbit Mauler",
		weapons = { right = "Rabbit Mace", left = "Rabbit Grip" },
		keywords = { "Mammal", "Medium", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 75, light = 3, heavy = 0, speed = 9, mass = 4, heft = 8, damage = 16, ap = 2, range = 4, aggro = 25, attackCooldown = 1.7,
	},
	-- Escorts (Heroes.luau passives), never in a wave: they keep spawning at their hero.
	{
		name = "Ant Major",
		model = "Ant Major",
		weapons = { right = "M240B" }, armor = { "Armor 3" },
		keywords = { "Insect", "Large", "Armored", "Ant", "Gunner", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 90, light = 3, heavy = 1, speed = 11, mass = 5, shell = 3, shellSpeed = 110, damage = 6, ap = 2, range = 30, aggro = 32, attackCooldown = 0.4,
	},
	{
		name = "Bee Guard",
		model = "Bee",
		weapons = { right = "Spear", left = "Shield" }, armor = { "Armor 1", "Breastplate" },
		keywords = { "Insect", "Medium", "Armored", "Bee", "Flyer" },
		minWave = math.huge, weight = 0,
		hp = 80, light = 3, heavy = 1, speed = 14, mass = 3, heft = 4, damage = 12, ap = 2, range = 3.5, aggro = 28, attackCooldown = 0.8,
	},
	-- The Bee Kingdom's army (Sides.luau), all of it on the wing (the Flyer keyword).
	-- shortcut: placeholder stats, between the ants' and the fleas' they replaced.
	{
		name = "Bee Swordsman",
		model = "Bee",
		weapons = { right = "Sword" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer" },
		minWave = math.huge, weight = 0,
		hp = 28, light = 1, heavy = 0, speed = 16, mass = 1.5, heft = 2, damage = 9, ap = 2, range = 3.5, aggro = 28, attackCooldown = 1,
	},
	{
		name = "Bee Gunner",
		model = "Bee",
		weapons = { right = "QBZ-95-1" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Gunner" },
		minWave = math.huge, weight = 0,
		hp = 22, light = 0, heavy = 0, speed = 14, mass = 1.5, shell = 1.5, shellSpeed = 70, damage = 6, ap = 2, range = 26, aggro = 32, attackCooldown = 1.6,
	},
	{
		name = "Bee Shielder",
		model = "Bee",
		weapons = { right = "Sword", left = "Shield" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Armored" },
		minWave = math.huge, weight = 0,
		hp = 42, light = 4, heavy = 0, speed = 13, mass = 2.5, heft = 2, damage = 6, ap = 1, range = 3.5, aggro = 25, attackCooldown = 1,
	},
	-- Flies wide round the enemy's line and falls on the shooters behind it (Tactics.sortie).
	{
		name = "Bee Skirmisher",
		model = "Bee",
		weapons = { right = "Sword", left = "Sword" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Flanker" },
		minWave = math.huge, weight = 0,
		hp = 24, light = 0, heavy = 0, speed = 22, mass = 1.5, heft = 2, damage = 8, ap = 2, range = 3.5, aggro = 32, attackCooldown = 0.7,
	},
	-- The hive's mortar: flies back and forth over the enemy, dropping bombs. range: from up there, so about 10 studs to each side from the top of its swarm, 24 from the bottom.
	{
		name = "Bee Bombardier",
		model = "Bee",
		weapons = { right = "Bomb" }, armor = { "Armor 1" },
		keywords = { "Insect", "Medium", "Bee", "Flyer", "Bomber" },
		minWave = math.huge, weight = 0,
		shell = 12, shellSpeed = 40, splash = 6, lob = true, hp = 22, light = 0, heavy = 0, speed = 15, mass = 2,
		damage = 14, ap = 3, range = 28, aggro = 40, attackCooldown = 5,
	},
	{
		name = "Bee Banner Bearer",
		model = "Bee Banner Bearer", armor = { "Armor 1" },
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
		weapons = { right = "Hammer" },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Armored", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 110, light = 3, heavy = 1, speed = 11, mass = 6, heft = 14, damage = 26, ap = 4, range = 5.5, aggro = 28, attackCooldown = 2,
	},
	{
		-- Shoots lightning (bolt). Where a shot misses, a mortar shell goes off on the ground (miss, Bugs.luau).
		name = "Bumblebee AntiArmor",
		model = "Bumblebee",
		weapons = { right = "SRR-61" },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Sniper" },
		minWave = math.huge, weight = 0,
		hp = 90, light = 2, heavy = 1, speed = 10, mass = 6, shell = 4, shellSpeed = 400, bolt = true, color = Color3.fromRGB(150, 220, 255),
		miss = { shell = 12, shellSpeed = 60, splash = 6, damage = 14, ap = 3 },
		damage = 120, ap = 8, range = 70, aggro = 75, attackCooldown = 8,
	},
	{
		-- Short reach, but it goes through heavy armor.
		name = "Bumblebee Melta",
		model = "Bumblebee",
		weapons = { right = "UTS 15" },
		keywords = { "Insect", "Large", "Bee", "Flyer", "Gunner", "Shocktroop" },
		minWave = math.huge, weight = 0,
		hp = 100, light = 2, heavy = 1, speed = 12, mass = 6, shell = 4, shellSpeed = 55, color = Color3.fromRGB(255, 120, 30),
		damage = 30, ap = 6, range = 16, aggro = 30, attackCooldown = 1.5,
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
		weapons = { right = "Club" }, armor = { "Armor 1", "Hard Hat" },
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
		hp = 28, light = 1, heavy = 0, speed = 9, mass = 2, shell = 1, shellSpeed = 70, damage = 6, ap = 1, range = 30, aggro = 45, attackCooldown = 2,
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
}

-- The Red Ant Empire's ants (Sides.luau): the black ones' twins, name for name, in orange-red. swap: the black ants' skin and
-- eyelids (tools/build-ant.py, build-ant-major.py), and theirs. frames: what their far-view frames' names start with (BugView).
Units.RED = { frames = "Red ", swap = {
	{ Color3.fromRGB(24, 22, 26), Color3.fromRGB(230, 88, 26) },
	{ Color3.fromRGB(46, 43, 50), Color3.fromRGB(170, 58, 18) },
} }
for i = 1, #Units.list do
	local u = Units.list[i] :: any
	if (table.find(u.keywords, "Ant") and u.name ~= "Ant Spear") or u.name == "Enemy Hero" then
		local red = table.clone(u)
		red.name, red.look = "Red " .. u.name, Units.RED
		red.minWave, red.weight, red.rise, red.ally = math.huge, 0, nil, nil
		table.insert(Units.list, red)
	end
end

Units.byName = {} :: { [string]: any }
for _, u in Units.list :: { any } do
	assert(not Units.byName[u.name], "two units named " .. u.name)
	Units.byName[u.name] = Units.unit(u)
end
for name in Traits.names do
	assert(Units.byName[name], "traits for a unit that doesn't exist: " .. name)
end

-- A fresh model of a unit (or a hero that borrows one), where its character model stands, facing -Z, with its gear on.
function Units.build(u): Model
	local source = script.Parent.Models.Bugs:FindFirstChild(u.model)
	local m = assert(source, "no character model " .. tostring(u.model) .. " (Models/Bugs)"):Clone() :: Model
	if u.look then
		require(script.Parent.StandIns).dress(m, u.look)
	end
	Gear.equip(m, u.weapons, u.armor, u.holds)
	m.Name = u.name -- (after: a suit goes by the model's own name)
	return m
end

return Units
