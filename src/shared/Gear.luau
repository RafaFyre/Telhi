-- Weapons and armor: the second of a unit's four parts (Units.luau). A unit names a weapon per hand, and that decides
-- everything about it: it's put in that hand, the arm holds it the weapon's way (HOLDS), and that arm strikes with it
-- (BugAnim reads the hold off the arm). Armor goes on over a part of the model.
--
-- To add a weapon: give it a hold and its parts, gripped at the origin, pointing down -Z, its top +Y, sized for an ant or
-- a flea; longer arms carry it bigger. Nothing else needs to change.
local Gear = {}

-- The hands a weapon can go in. Low: the lowest pair of arms; Mid: the one between, on six arms.
Gear.HANDS = { "right", "left", "rightMid", "leftMid", "rightLow", "leftLow" }
local ARM = { right = "RightArm", left = "LeftArm", rightMid = "RightMiddleArm", leftMid = "LeftMiddleArm", rightLow = "RightLowerArm", leftLow = "LeftLowerArm" } -- (BugAnim reads MiddleArm and LowerArm)

-- How a weapon is held and used. Directions are the model's, for a right hand: +X out from its side, -Z ahead (a left
-- hand's are mirrored). upper, fore: which way each half of the arm points. aim: where the weapon's -Z points; top: its +Y.
-- sway: how much of a walk's arm swing it keeps. attack: how it strikes (BugAnim's ATTACKS), nil: it doesn't.
-- ready: the same three directions as it strikes, for a weapon carried some other way: the arm goes there for the blow and back.
-- support: where the other hand takes it, in the weapon's own space (its arm must be free), which way that elbow goes, and how far
-- its shoulder slides round the chest to reach (studs, on an ant's arms).
export type Hold = { upper: Vector3, fore: Vector3, aim: Vector3, top: Vector3, sway: number, attack: string?, ranged: boolean?, support: { at: Vector3, elbow: Vector3, shoulder: Vector3 }?, ready: { upper: Vector3, fore: Vector3, aim: Vector3 }? }
Gear.holds = {
	-- Upright in a bent arm, chopping down: swords, clubs.
	swing = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3), top = Vector3.zAxis, sway = 0.5, attack = "chop" },
	-- Level at the hip, jabbing straight ahead: spears.
	thrust = { upper = Vector3.new(0.4, -0.85, 0.3), fore = Vector3.new(0.05, -0.3, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.2, attack = "jab" },
	-- Level, kicking as it fires: guns.
	shoot = { upper = Vector3.new(0.4, -0.85, 0.2), fore = Vector3.new(0, -0.1, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.12, attack = "kick", ranged = true },
	-- The same in both hands, its stock under the arm and its muzzle turned in, as far as short arms need to meet on it.
	brace = {
		upper = Vector3.new(0.75, -0.6, 0.25), fore = Vector3.new(-0.35, 0, -0.94), aim = Vector3.new(-0.26, 0, -0.97), top = Vector3.yAxis, sway = 0.06, attack = "kick", ranged = true,
		support = { at = Vector3.new(0, 0, -0.42), elbow = Vector3.new(-0.5, -0.3, -0.87), shoulder = Vector3.new(0.04, -0.12, -0.36) },
	},
	-- The Bumblebee's: a long hammer held across him in both upper hands, its head up by his left shoulder; and a heavy gun, before his chest.
	wield = {
		upper = Vector3.new(0.35, -0.75, -0.55), fore = Vector3.new(-0.45, -0.1, -0.9), aim = Vector3.new(-0.72, 0.66, -0.2), top = Vector3.new(0.6, 0.7, 0.3), sway = 0.1, attack = "chop",
		support = { at = Vector3.new(0, 0, -0.62), elbow = Vector3.new(-0.7, -0.7, -0.4), shoulder = Vector3.new(0.04, -0.12, -0.3) },
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	heft = {
		upper = Vector3.new(0.45, -0.8, -0.35), fore = Vector3.new(-0.4, 0, -0.92), aim = Vector3.new(-0.22, 0, -0.98), top = Vector3.yAxis, sway = 0.06, attack = "kick", ranged = true,
		support = { at = Vector3.new(0, 0, -0.62), elbow = Vector3.new(-0.7, -0.6, -0.4), shoulder = Vector3.new(0.04, -0.12, -0.3) },
	},
	-- The same for the rabbits' shorter reach: the gun before his chest, turned in for his left hand (tools/build-rabbits.py -- mauler-gunner).
	cradle = {
		upper = Vector3.new(0.61, -0.76, 0.08), fore = Vector3.new(-0.53, 0.03, -0.85), aim = Vector3.new(-0.502, 0.060, -0.863), top = Vector3.yAxis, sway = 0.06, attack = "kick", ranged = true,
		support = { at = Vector3.new(0, 0.16, -0.87), elbow = Vector3.new(-0.6, -1, 0), shoulder = Vector3.new(0.06, -0.12, -0.36) },
	},
	-- A scythe upright before him, its blade curling over ahead; to chop; and one held out low, its blade down, to hook with.
	-- (The fist is square to the shaft, so none of these points along its forearm.)
	reap = { upper = Vector3.new(0.6, -0.8, 0), fore = Vector3.new(0.25, 0.1, -1), aim = Vector3.new(0.05, 0.95, -0.25), top = Vector3.zAxis, sway = 0.3, attack = "chop" },
	sweep = { upper = Vector3.new(0.6, -0.8, 0), fore = Vector3.new(0.35, -0.5, -0.75), aim = Vector3.new(0.65, 0.2, -0.75), top = Vector3.yAxis, sway = 0.3, attack = "jab" },
	-- A big knife for a hand among many: its point up and turned out; and level ahead from an arm hanging down.
	prong = { upper = Vector3.new(0.6, -0.8, 0), fore = Vector3.new(0.55, -0.8, -0.4), aim = Vector3.new(0.06, 0.1, -0.99), top = Vector3.yAxis, sway = 0.25, attack = "jab" },
	bristle = { upper = Vector3.new(0.6, -0.8, 0), fore = Vector3.new(0.3, 0, -1), aim = Vector3.new(0.4, 0.62, -0.68), top = Vector3.new(0, 0.7, 0.7), sway = 0.4, attack = "chop" },
	-- Hanging from a hand out in front, let go with a flick: bombs.
	carry = { upper = Vector3.new(0.4, -0.85, -0.3), fore = Vector3.new(-0.1, -0.5, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.2, attack = "kick", ranged = true },
	-- Out in front of the body: shields.
	guard = { upper = Vector3.new(0.5, -0.8, -0.3), fore = Vector3.new(-0.1, -0.25, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.12 },
	-- Axe Mouse's, as he was sculpted (printed by tools/build-axe-mouse.py): his axe across his shoulders, brought over his head to chop; his shield before his chest.
	shoulder = {
		upper = Vector3.new(0.597, -0.641, -0.483), fore = Vector3.new(0.306, 0.833, -0.460), aim = Vector3.new(-0.838, 0.414, 0.356), top = Vector3.new(0.443, 0.897, -0.001), sway = 0.1, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	-- The same arm, for his other weapons: straight back over the shoulder beside his head, which would swallow anything shorter than the axe.
	haul = {
		upper = Vector3.new(0.597, -0.641, -0.483), fore = Vector3.new(0.306, 0.833, -0.460), aim = Vector3.new(0.054, 0.489, 0.870), top = Vector3.new(0, -0.870, 0.489), sway = 0.1, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	-- The Rumblebee's, after Rafa's pictures: his masher held low out in front, its head up behind his mane.
	heave = {
		upper = Vector3.new(0.3, -0.9, -0.3), fore = Vector3.new(0.05, 0.12, -1), aim = Vector3.new(-0.18, 0.88, 0.42), top = Vector3.new(0, -0.43, 0.9), sway = 0.1, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	-- And his other version's: the big gun low at his hip, under his chin, in both big hands.
	hip = {
		upper = Vector3.new(0.4, -0.95, 0.2), fore = Vector3.new(-0.2, -0.75, -0.65), aim = Vector3.new(-0.35, 0, -0.93), top = Vector3.yAxis, sway = 0.06, attack = "kick", ranged = true,
		support = { at = Vector3.new(0, -0.08, -1.1), elbow = Vector3.new(-0.9, -0.8, 0.2), shoulder = Vector3.new(0.04, -0.12, -0.3) },
	},
	ward = { upper = Vector3.new(0.85, -0.45, -0.75), fore = Vector3.new(-0.35, -0.5, -0.8), aim = Vector3.new(0.6, 0.2, -0.775), top = Vector3.yAxis, sway = 0.12, shield = true }, -- (his shield, clear of the fur on his big arm)
	-- The Flea Blademaster's: a sword far longer than he is, held out low behind him, brought over to cut.
	trail = {
		upper = Vector3.new(0.75, -0.5, 0.3), fore = Vector3.new(0.6, -0.65, -0.3), aim = Vector3.new(0.62, 0.16, 0.77), top = Vector3.yAxis, sway = 0.15, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	strap = { upper = Vector3.new(0.577, -0.641, -0.505), fore = Vector3.new(-0.617, -0.334, -0.713), aim = Vector3.new(0.595, 0.221, -0.772), top = Vector3.new(0, 1, 0), sway = 0.12, shield = true },
	-- The Axe Rat's (tools/axe-rat.py prints them: his arms as sculpted). A great axe laid back over the shoulder, and a big round shield.
	lug = { upper = Vector3.new(0.738, -0.671, -0.067), fore = Vector3.new(0.107, 0.991, 0.08), aim = Vector3.new(-0.249, 0.449, 0.858), top = Vector3.new(0.125, 0.894, -0.431), sway = 0.15, attack = "cleave" },
	targe = { upper = Vector3.new(0.685, -0.717, 0.130), fore = Vector3.new(0.260, 0.314, -0.913), aim = Vector3.new(0.611, 0.059, -0.789), top = Vector3.yAxis, sway = 0.12, shield = true },
	-- The three rabbits', as they were sculpted (printed by tools/build-rabbits.py), but for the axes: a sword up beside him and a shield out to his left; a mace across him, his left hand resting on its handle.
	sides = { -- arms down, an axe pointing ahead from each fist (Rafa, 2026-12-28: "at her side, like a normal person"; she was sculpted with them high)
		upper = Vector3.new(0.5, -1, 0.08), fore = Vector3.new(0.1, -1, -0.22), aim = Vector3.new(0, 0.215, -0.977), top = Vector3.new(0, 1, 0), sway = 0.25, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	upright = {
		upper = Vector3.new(0.048, -0.979, 0.199), fore = Vector3.new(0.466, -0.496, -0.733), aim = Vector3.new(0.347, 0.924, 0.163), top = Vector3.new(-0.841, 0.230, 0.490), sway = 0.3, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	flank = { upper = Vector3.new(0.311, -0.933, 0.182), fore = Vector3.new(0.278, -0.043, -0.960), aim = Vector3.new(0.948, 0.191, 0.254), top = Vector3.new(0.000, 1.000, 0.000), sway = 0.12, shield = true },
	across = {
		upper = Vector3.new(0.514, -0.290, -0.807), fore = Vector3.new(-0.837, -0.194, -0.512), aim = Vector3.new(0.940, 0.342, 0), top = Vector3.new(-0.266, 0.565, 0.781), sway = 0, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	-- The Hare's big masher, across his belly in both fists (printed by tools/build-rabbits.py -- mauler-hare).
	haft = {
		upper = Vector3.new(0.210, -0.268, -0.940), fore = Vector3.new(-0.709, -0.215, -0.671), aim = Vector3.new(0.959, 0.282, 0), top = Vector3.new(-0.2, 0.9, -0.35), sway = 0, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	prop = { upper = Vector3.new(-0.093, -0.541, -0.836), fore = Vector3.new(-0.428, -0.476, -0.768), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0 },
	rest = { upper = Vector3.new(0.397, -0.555, -0.731), fore = Vector3.new(-0.729, -0.360, -0.583), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0 },
} :: { [string]: Hold }

local WOOD, STEEL, GRIP, GOLD, BLACK = Color3.fromRGB(110, 70, 40), Color3.fromRGB(200, 205, 210), Color3.fromRGB(80, 50, 30), Color3.fromRGB(200, 170, 60), Color3.fromRGB(17, 17, 17)
local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- parts: size, at (its middle), color, tilt (radians about X), shape ("round": a cylinder along Z; "ball"; "disc": one facing
-- -Z). from: its parts are those of a group (or of one part) in a bug model instead, held at `grip`, where -Z is ahead. scale: on top of
-- the arm's.
-- parts beside a `from` go on it, as they lie in its space.
-- only: just the parts of that name in `from`. fist: how many times as big a fist it takes (a hand with a Palm grows to it).
Gear.weapons = {
	Sword = { hold = "swing", parts = {
		{ size = v(0.09, 0.09, 0.3), at = v(0, 0, 0), color = GRIP },
		{ size = v(0.08, 0.4, 0.06), at = v(0, 0, -0.18), color = GOLD },
		{ size = v(0.05, 0.16, 1.5), at = v(0, 0, -0.96), color = STEEL },
	} },
	Club = { hold = "swing", parts = {
		{ size = v(0.16, 0.16, 0.9), at = v(0, 0, -0.1), color = WOOD, shape = "round" },
		{ size = v(0.42, 0.42, 1.2), at = v(0, 0, -1.1), color = WOOD, shape = "round" },
	} },
	Spear = { hold = "thrust", parts = {
		{ size = v(0.09, 0.09, 3.6), at = v(0, 0, -0.5), color = WOOD, shape = "round" },
		{ size = v(0.05, 0.2, 0.5), at = v(0, 0, -2.5), color = STEEL },
	} },
	Rifle = { hold = "shoot", parts = {
		{ size = v(0.12, 0.16, 0.68), at = v(0, 0.05, 0.07), color = WOOD },
		{ size = v(0.06, 0.06, 1.12), at = v(0, 0.1, -0.83), color = Color3.fromRGB(50, 50, 55) },
	} },
	Gun = { hold = "shoot", parts = { -- the old Flea Gunner's and Ant Gunner's: stock, barrel, sight, pump, magazine
		{ size = v(0.32, 0.32, 0.33), at = v(0, 0.01, 0.99), color = BLACK, tilt = 0.436 },
		{ size = v(0.32, 0.32, 0.7), at = v(0, 0.12, 0.57), color = BLACK, tilt = 0.175 },
		{ size = v(0.32, 0.32, 1.24), at = v(0, 0.15, -0.32), color = BLACK },
		{ size = v(0.16, 0.16, 0.12), at = v(0, 0.34, -0.84), color = Color3.fromRGB(27, 42, 53) },
		{ size = v(0.41, 0.28, 0.62), at = v(0, 0.08, -0.43), color = Color3.fromRGB(223, 223, 222) },
		{ size = v(0.24, 0.41, 0.41), at = v(0, -0.26, -0.45), color = Color3.fromRGB(99, 95, 98) },
	} },
	Pistol = { hold = "shoot", parts = { -- every melee hero's second weapon (Heroes.luau): grip, slide
		{ size = v(0.18, 0.42, 0.22), at = v(0, -0.05, 0.04), color = BLACK, tilt = 0.2 },
		{ size = v(0.22, 0.24, 0.85), at = v(0, 0.22, -0.25), color = BLACK },
	} },
	-- Short and fat, for burning through armor: grip, stock, receiver, barrel, its hot vents, nozzle, the glow in it, two fuel tanks, sight.
	Melta = { hold = "shoot", parts = {
		{ size = v(0.16, 0.36, 0.2), at = v(0, -0.06, 0.04), color = BLACK, tilt = 0.25 },
		{ size = v(0.24, 0.3, 0.4), at = v(0, 0.14, 0.42), color = BLACK },
		{ size = v(0.36, 0.4, 0.85), at = v(0, 0.24, -0.2), color = Color3.fromRGB(38, 38, 42) },
		{ size = v(0.34, 0.34, 0.75), at = v(0, 0.26, -0.95), color = Color3.fromRGB(58, 58, 64), shape = "round" },
		{ size = v(0.37, 0.07, 0.1), at = v(0, 0.28, -0.8), color = Color3.fromRGB(255, 120, 30) },
		{ size = v(0.37, 0.07, 0.1), at = v(0, 0.28, -1), color = Color3.fromRGB(255, 120, 30) },
		{ size = v(0.48, 0.48, 0.24), at = v(0, 0.26, -1.4), color = BLACK, shape = "round" },
		{ size = v(0.3, 0.3, 0.03), at = v(0, 0.26, -1.53), color = Color3.fromRGB(255, 120, 30), shape = "round" },
		{ size = v(0.18, 0.18, 0.6), at = v(-0.1, -0.02, -0.66), color = Color3.fromRGB(150, 118, 52), shape = "round" },
		{ size = v(0.18, 0.18, 0.6), at = v(0.1, -0.02, -0.66), color = Color3.fromRGB(150, 118, 52), shape = "round" },
		{ size = v(0.1, 0.1, 0.45), at = v(0, 0.49, -0.25), color = BLACK },
	} },
	["Heavy MG"] = { hold = "shoot", from = { "Pillbug", "Heavy MG" }, grip = CFrame.new(-2.24, 1.9, -6.4), scale = 0.25 }, -- the Pillbug's autocannon
	-- A long rifle whose barrel is a screw, as tools/build-guns.py draws it: grip, stock, receiver, battery, its coil, barrel, thread (added below), scope.
	["Screw Sniper"] = { hold = "shoot", parts = {
		{ size = v(0.13, 0.32, 0.17), at = v(0, -0.06, 0.03), color = BLACK, tilt = 0.25 },
		{ size = v(0.12, 0.26, 0.6), at = v(0, 0.12, 0.62), color = BLACK },
		{ size = v(0.17, 0.27, 0.85), at = v(0, 0.2, -0.08), color = Color3.fromRGB(38, 38, 42) },
		{ size = v(0.15, 0.28, 0.26), at = v(0, -0.04, -0.33), color = Color3.fromRGB(58, 58, 64) },
		{ size = v(0.24, 0.24, 0.3), at = v(0, 0.22, -0.64), color = Color3.fromRGB(150, 118, 52), shape = "round" },
		{ size = v(0.13, 0.13, 2.7), at = v(0, 0.22, -2.1), color = Color3.fromRGB(38, 38, 42), shape = "round" },
		{ size = v(0.14, 0.14, 0.75), at = v(0, 0.47, -0.1), color = BLACK, shape = "round" },
		{ size = v(0.05, 0.12, 0.3), at = v(0, 0.36, -0.1), color = BLACK },
	} },
	-- The Ant Captain's, held by the grip, its head ahead.
	Hammer = {
		hold = "swing", from = { "Ant Captain", "Weapon" }, scale = 0.8,
		grip = CFrame.lookAt(v(1.041, 4.024, -1.313), v(1.794, 2.962, -3.988)), -- (printed by tools/build-ant-captain.py)
	},
	-- The Axe Rat's.
	["Great Axe"] = {
		hold = "lug", from = { "Axe Rat", "Weapon" }, scale = 0.8355,
		grip = CFrame.lookAt(v(1.369, 2.281, 0.071), v(1.119, 2.73, 0.929), v(0.125, 0.894, -0.431)),
	},
	["Quartered Shield"] = { hold = "targe", from = { "Axe Rat", "Shield" }, grip = CFrame.lookAt(v(-1.407, 1.552, -0.408), v(-2.018, 1.612, -1.197)) },
	Bomb = { hold = "carry", parts = {
		{ size = v(0.75, 0.75, 0.75), at = v(0, -0.3, 0), color = BLACK, shape = "ball" },
		{ size = v(0.22, 0.2, 0.22), at = v(0, 0.1, 0), color = GOLD },
	} },
	["Web Ball"] = { hold = "carry", parts = { -- the Spider Webber's: thread wound into a ball
		{ size = v(0.75, 0.75, 0.75), at = v(0, -0.3, 0), color = Color3.fromRGB(226, 226, 232), shape = "ball" },
		{ size = v(0.8, 0.12, 0.8), at = v(0, -0.3, 0), color = Color3.fromRGB(176, 176, 186), tilt = 0.5 },
	} },
	Axe = { hold = "shoulder", from = { "Axe Mouse Gear", "Axe" }, grip = CFrame.identity, scale = 0.9697 }, -- (scale: at his arms' length, as sculpted)
	["Round Shield"] = { hold = "strap", from = { "Axe Mouse Gear", "Shield" }, grip = CFrame.identity, scale = 0.9089 },
	-- The Ant Captain's, strapped along the forearm as his is, for a hero who isn't drawn wearing it (Heroes' shield).
	["Octagon Shield"] = {
		hold = "strap", from = { "Ant Captain", "LeftUpperArm" }, only = "Targe", scale = 1.25,
		grip = CFrame.lookAt(v(-0.875, 4.408, -1.272), v(-1.799, 4.607, -1.598), v(0.379, 0.593, -0.71)) * CFrame.new(0.35, -0.15, 0.34), -- (its middle, that far from his palm)
	},
	-- The rabbits'. The Berserker's left axe is its own, as a hold isn't mirrored about the edge; the Grip is the Mauler's left hand, empty.
	["Rabbit Axe"] = { hold = "sides", from = { "Rabbit Berserker Gear", "Axe" }, grip = CFrame.identity, scale = 1.0000 },
	["Rabbit Left Axe"] = { hold = "sides", from = { "Rabbit Berserker Gear", "LeftAxe" }, grip = CFrame.identity, scale = 1.0000 },
	["Rabbit Sword"] = { hold = "upright", from = { "Rabbit Swordsman Gear", "Sword" }, grip = CFrame.identity, scale = 1.0000 },
	["Rabbit Shield"] = { hold = "flank", from = { "Rabbit Swordsman Gear", "Shield" }, grip = CFrame.identity, scale = 1.0000 },
	["Rabbit Mace"] = { hold = "across", from = { "Rabbit Mauler Gear", "Mace" }, grip = CFrame.identity, scale = 1.0000 },
	["Rabbit Grip"] = { hold = "rest", parts = {} },
	Shield = { hold = "guard", parts = {
		{ size = v(1.53, 1.53, 0.11), at = v(0, 0, -0.3), color = Color3.fromRGB(130, 130, 145), shape = "disc" },
	} },
}
-- The modelled melee weapons (tools/build-weapons.py).
for i = 0, 8 do
	table.insert(Gear.weapons["Screw Sniper"].parts, { size = v(0.24, 0.24, 0.09), at = v(0, 0.22, -1.05 - 0.28 * i), color = Color3.fromRGB(80, 80, 88), shape = "round" })
end
for _, name in { "Masher", "Fork", "Knife", "Razor Dagger", "Miter", "Straight Hammer", "Razor", "Razor Sword", "Kanabo", "Sledge Hammer", "Storm Axe", "Great Kanabo", "Jishin Kanabo", "Super Masher", "Butcher Knife", "Long Sword", "Elephant Gun" } do
	Gear.weapons[name] = { hold = "swing", from = { "Weapons", name }, grip = CFrame.identity }
end
Gear.weapons.Knife.scale, Gear.weapons.Knife.fist = 2, 1.7 -- a cleaver of a knife, too thick for an ordinary fist
Gear.weapons.Miter.scale, Gear.weapons.Miter.fist = 2, 1.5
Gear.weapons.Fork.scale = 3 -- as long as a trident
Gear.weapons["Long Sword"].hold, Gear.weapons["Elephant Gun"].hold = "trail", "shoot"

-- Weapon tags: every weapon by category and how heavy it is (its weight, not its role). A hero's two (Heroes.luau, weaponTags) decide which permanent weapon
-- upgrades it can get. A new weapon goes in here too. Shields have none. Mounted guns (Shellrazer rooms and cannons,
-- turrets) are all Ranged, Super Heavy; no hero carries one, so they aren't listed.
Gear.classes = {
	Melee = {
		Light = { "Claws", "Light Fists", "Fork", "Knife", "Razor Dagger" },
		Medium = { "Sword", "Long Sword", "Spear", "Club", "Blades", "Miter", "Straight Hammer", "Razor", "Razor Sword", "Rabbit Axe", "Rabbit Left Axe", "Rabbit Sword" },
		Heavy = { "Axe", "Great Axe", "Hammer", "Masher", "Fists", "Kanabo", "Sledge Hammer", "Storm Axe", "Rabbit Mace" },
		["Super Heavy"] = { "Branch", "Scepter", "Great Kanabo", "Jishin Kanabo", "Super Masher", "Butcher Knife" },
	},
	Ranged = {
		Light = { "Pistol", "Fireball" },
		Medium = { "Gun", "Rapid Gun", "Long Gun", "Piercing Gun", "Rifle" },
		Heavy = { "Mortar", "Bomb", "Web Ball" }, -- ordinary snipers go here
		["Super Heavy"] = { "Heavy MG", "Screw Sniper", "Melta", "Elephant Gun" },
	},
}
Gear.tags = {} :: { [string]: { category: string, weight: string } } -- by weapon
for category, weights in Gear.classes :: { [string]: { [string]: { string } } } do
	for weight, names in weights do
		for _, name in names do
			assert(not Gear.tags[name], name .. " is in two weapon classes")
			Gear.tags[name] = { category = category, weight = weight }
		end
	end
end

-- What each weapon does in a hero's hands: heroes have no damage of their own (units do: Units.luau). heft: how hard it
-- knocks back (Rules.knockback). gun: it shoots, where you point (Abilities.shoot): shell, shellSpeed, splash, lob and
-- piercing as for bugs, out to `range` studs, every `rate` seconds, `clip` shots, then `reload` seconds to refill. blast:
-- bursts on the first enemy in its path. pierces: hits up to this many enemies in a line, each at full damage (Flight). heavyBullet: the Heavy Bullet tag, full posture damage and stun (Defense.bullet). pellets: a shotgun's, this many a shot, fanned over `spread` degrees side to side; damage is each one's. projectileRadius: how thick its shots are (Flight). sound: Soundscape.luau's, "rifle" if not said. How a weapon moves, and what a melee one hits: Swings.luau. gore: what its kills leave (client/Corpses.luau): "cleave", cut in half, or "smash", in bits; a whole body if not said. muzzle: shots leave from the hero model's front-most part of that name, else the root.
Gear.stats = {
	Claws = { damage = 24, ap = 4, heft = 3 },
	Sword = { damage = 22, ap = 2, heft = 5 },
	Blades = { damage = 32, ap = 2, heft = 5 },
	Hammer = { damage = 24, ap = 2, heft = 8 },
	Masher = { damage = 24, ap = 2, heft = 8 }, -- as the Hammer
	Fists = { damage = 24, ap = 2, heft = 8 },
	["Light Fists"] = { damage = 24, ap = 2, heft = 8 }, -- Kaido's: as Fists, but quick
	Branch = { damage = 20, ap = 1, heft = 5 },
	Scepter = { damage = 34, ap = 3, heft = 12 },
	Fork = { damage = 18, ap = 5, heft = 2 },
	Knife = { damage = 24, ap = 3, heft = 2 },
	["Razor Dagger"] = { damage = 20, ap = 5, heft = 2 },
	Miter = { damage = 22, ap = 3, heft = 5 },
	["Straight Hammer"] = { damage = 22, ap = 4, heft = 5 },
	Razor = { damage = 30, ap = 2, heft = 4 },
	["Razor Sword"] = { damage = 26, ap = 6, heft = 5 },
	Kanabo = { damage = 26, ap = 2, heft = 8 },
	["Sledge Hammer"] = { damage = 28, ap = 2, heft = 11 },
	["Storm Axe"] = { damage = 30, ap = 4, heft = 9 },
	["Great Kanabo"] = { damage = 30, ap = 3, heft = 12 },
	["Jishin Kanabo"] = { damage = 32, ap = 3, heft = 14, gore = "smash" },
	["Super Masher"] = { damage = 34, ap = 3, heft = 13 },
	-- own: sculpted for its bearer's hands, so no other hero is given it (Heroes.canWield).
	Axe = { damage = 24, ap = 2, heft = 8, own = true }, -- as the Hammer
	["Rabbit Axe"] = { damage = 32, ap = 2, heft = 5, own = true }, -- the pair, as the Blades
	["Rabbit Sword"] = { damage = 22, ap = 2, heft = 5, own = true }, -- as the Sword
	["Rabbit Mace"] = { damage = 24, ap = 2, heft = 8, own = true }, -- as the Hammer
	["Butcher Knife"] = { damage = 40, ap = 5, heft = 16, own = true, gore = "cleave" }, -- the miniboss heroes'
	["Long Sword"] = { damage = 34, ap = 6, heft = 5, own = true },
	["Elephant Gun"] = { damage = 110, ap = 12, own = true, gun = { sound = "sniper", shell = 12, projectileRadius = 0.4, shellSpeed = 260, pierces = 7, range = 90, rate = 1, clip = 2, reload = 3 } },
	Pistol = { damage = 8, ap = 1, gun = { sound = "pistol", shell = 1.5, projectileRadius = 0.15, shellSpeed = 90, range = 35, rate = 0.15, clip = 10, reload = 1.5 } },
	Fireball = { damage = 14, ap = 3, gun = { sound = "fireball", shell = 2, projectileRadius = 0.8, shellSpeed = 90, splash = 2.5, blast = true, color = Color3.fromRGB(255, 120, 30), range = 45, rate = 0.225, clip = 10, reload = 1.5 } },
	Gun = { damage = 9, ap = 2, gun = { shell = 2, projectileRadius = 0.25, shellSpeed = 90, range = 40, rate = 0.125, clip = 12, reload = 2 } },
	["Rapid Gun"] = { damage = 8, ap = 1, gun = { sound = "smg", shell = 1.5, projectileRadius = 0.15, shellSpeed = 85, range = 35, rate = 0.1, clip = 15, reload = 2 } },
	["Long Gun"] = { damage = 12, ap = 4, gun = { sound = "marksman", shell = 2, projectileRadius = 0.2, shellSpeed = 110, range = 45, rate = 0.125, clip = 12, reload = 2.5 } },
	["Piercing Gun"] = { damage = 12, ap = 4, gun = { shell = 2, projectileRadius = 0.3, shellSpeed = 150, piercing = true, range = 45, rate = 0.15, clip = 10, reload = 2 } },
	Mortar = { damage = 30, ap = 4, gun = { sound = "mortar", shell = 15, shellSpeed = 45, splash = 7, lob = true, range = 45, rate = 0.2, clip = 1, reload = 2.5 } },
	["Heavy MG"] = { damage = 8, ap = 2, gun = { sound = "lmg", shell = 3, projectileRadius = 0.35, shellSpeed = 110, range = 60, rate = 0.125, clip = 120, reload = 6, muzzle = "Top Barrel", heavyBullet = true } },
}
for name, s in Gear.stats :: { [string]: any } do
	assert((Gear.tags[name].category == "Ranged") == (s.gun ~= nil) and (s.heft or s.gun), name .. ": a ranged weapon needs a gun, a melee one a heft (Gear.stats)")
	assert(not s.gun or (s.gun.pellets == nil) == (s.gun.spread == nil), name .. ": pellets need a spread, and a spread pellets (Gear.stats)")
end

-- on: the part it goes over. size and at are in that part's own sizes, in its own space.
-- shortcut: plain domes; give each its own mesh once there's art.
Gear.armor = {
	Helmet = { on = "Head", size = v(1.14, 0.66, 1.1), at = v(0, 0.3, 0.14), color = Color3.fromRGB(150, 154, 160) },
	-- over a suit with a helmet, that helmet in this color; else this ball
	["Hard Hat"] = { paint = true, on = "Head", size = v(1.14, 0.66, 1.1), at = v(0, 0.3, 0.14), color = Color3.fromRGB(240, 210, 40) }, -- engineers
	["Steel Helmet"] = { paint = true, on = "Head", size = v(1.14, 0.66, 1.1), at = v(0, 0.3, 0.14), color = Color3.fromRGB(150, 154, 160) }, -- the Flea Captain's
	-- The Pack Roach's: the Conclave's backpack grown and in olive canvas, a bedroll on top and a pouch at each side. hang: where its middle is from the Body's, in studs.
	["Big Backpack"] = { on = "Body", from = { "Spider Hooded", "Pack" }, grip = CFrame.new(0, 1.46, 0.93), canvas = Color3.fromRGB(92, 96, 62), scale = 2, hang = CFrame.new(0, 0.5, 1.35) * CFrame.Angles(-0.45, 0, 0), parts = {
		{ size = v(0.42, 0.42, 1.5), at = v(0, 0.86, -0.02), color = Color3.fromRGB(120, 92, 60), shape = "roll" },
		{ size = v(0.46, 0.46, 0.1), at = v(0.42, 0.86, -0.02), color = Color3.fromRGB(56, 44, 34), shape = "roll" },
		{ size = v(0.46, 0.46, 0.1), at = v(-0.42, 0.86, -0.02), color = Color3.fromRGB(56, 44, 34), shape = "roll" },
		{ size = v(0.24, 0.55, 0.36), at = v(0.66, -0.2, 0), color = Color3.fromRGB(76, 80, 52) },
		{ size = v(0.24, 0.55, 0.36), at = v(-0.66, -0.2, 0), color = Color3.fromRGB(76, 80, 52) },
	} },
	-- The ants' war flag, held up in both left hands (Gear.hoist). foot: where its pole's foot is; scale: how much of the ants' it is; grips: how far up the pole the upper and the lower hand are, in studs.
	["War Banner"] = { on = "Body", banner = true, foot = v(-0.95, 0.35, -1.15), scale = 0.75, grips = { 1.6, 0.95 } },
	Breastplate = { on = "Body", size = v(1.16, 0.62, 1.2), at = v(0, 0.14, 0), color = Color3.fromRGB(150, 154, 160) },
	-- Whole sets, cut for the ant models that wear them (tools/build-ant-clothes.py): shirt, trousers, scarf, belt, boots, helmet;
	-- and on the third, for the Ant Major, a padded vest, a chestplate, arm guards and shin plates over them. The second has the vest
	-- without the plates. The Bug Armors are the same three for the Beetle, the Bee, its Banner Bearer, the Roach and Flea1 (tools/build-bug-armor.py).
	-- suit: the files of cuts, a model in one of them for each character that can wear it. An empty one: its meshes aren't all uploaded yet.
	["Armor 1"] = { suit = { "Ant Clothes", "Bug Armor 1" } },
	["Armor 2"] = { suit = { "Bug Armor 2" } },
	["Armor 3"] = { suit = { "Ant Armor 3", "Bug Armor 3" } },
	-- The Bee Kingdom's: bees don't wear clothes, so it goes over the fur, which stays (tools/build-bee-armor.py). Helmet and chestplate;
	-- and in the second, for armored bees, plates on the shoulders, forearms and shins.
	["Bee Armor 1"] = { suit = { "Bee Armor 1" }, fur = true },
	["Bee Armor 2"] = { suit = { "Bee Armor 2" }, fur = true },
}

-- The modelled guns (Guns.luau): each a weapon, with its class and its stats.
for name, g in require(script.Parent.Guns).list do
	assert(not Gear.weapons[name] and not Gear.tags[name], name .. " is a weapon already")
	Gear.weapons[name] = { hold = "shoot", from = { "Guns", g.looks or name }, grip = CFrame.identity, scale = g.scale }
	table.insert(Gear.classes.Ranged[g.class], name)
	Gear.tags[name] = { category = "Ranged", weight = g.class }
	local gun = table.clone(require(script.Parent.Guns).kinds[g.kind])
	for k, v in g do
		gun[k] = v
	end
	Gear.stats[name] = { damage = gun.damage, ap = gun.ap, gun = gun }
	assert((gun.pellets == nil) == (gun.spread == nil), name .. ": pellets need a spread, and a spread pellets")
end

-- Whether a unit's weapons shoot.
function Gear.ranged(weapons: { [string]: string }?): boolean
	for _, name in weapons or {} do
		if Gear.holds[Gear.weapons[name].hold].ranged then
			return true
		end
	end
	return false
end

-- Errors on a hand, weapon or piece of armor that doesn't exist.
function Gear.check(name: string, weapons: { [string]: string }?, armor: { string }?)
	for hand, w in weapons or {} do
		assert(table.find(Gear.HANDS, hand), `{name}: no such hand: {hand}`)
		assert(Gear.weapons[w], `{name}: no such weapon: {w} (Gear.weapons)`)
	end
	for _, a in armor or {} do
		assert(Gear.armor[a], `{name}: no such armor: {a} (Gear.armor)`)
	end
end

-- A stick's two ends along its longest axis with the part at `cf`, the one nearest `to` first.
function Gear.ends(part: BasePart, cf: CFrame, to: Vector3): (Vector3, Vector3)
	local z = part.Size
	local h = if z.X >= z.Y and z.X >= z.Z then Vector3.new(z.X / 2, 0, 0) elseif z.Y >= z.Z then Vector3.new(0, z.Y / 2, 0) else Vector3.new(0, 0, z.Z / 2)
	local e1, e2 = cf * h, cf * -h
	if (e1 - to).Magnitude <= (e2 - to).Magnitude then
		return e1, e2
	end
	return e2, e1
end

-- A molded stick's joint and a point down it from there (it hangs down its own -Y), if it has one: its ends are rounded
-- and carry a hand, so `ends` would be off.
function Gear.joint(part: BasePart, cf: CFrame): (Vector3?, Vector3?)
	local joint = part:FindFirstChild("Joint") :: Attachment?
	if not joint then
		return nil, nil
	end
	local at = cf * joint.Position
	return at, at - cf.YVector
end

type Arm = { upper: BasePart, lower: BasePart }
local LOWER = { Arm = "Forearm", WeaponArm = "WeaponForearm", FlagArm = "FlagForearm" }

-- The model's arms by hand: on each side the one with the higher shoulder, then the one below it.
local function armsOf(m: Model): { [string]: Arm }
	local mid = (m:FindFirstChild("Body") :: BasePart).Position.X
	local sides: { { Arm } } = { {}, {} } -- right, left (it faces -Z)
	for _, p in m:GetDescendants() do
		local low = LOWER[p.Name]
		if low and p:IsA("BasePart") then
			local right = p.Position.X > mid
			for _, q in (p.Parent :: Instance):GetChildren() do
				if q.Name == low and q:IsA("BasePart") and (q.Position.X > mid) == right then
					table.insert(sides[if right then 1 else 2], { upper = p, lower = q })
					break
				end
			end
		end
	end
	for _, side in sides do
		table.sort(side, function(a, b)
			return a.upper.Position.Y > b.upper.Position.Y
		end)
	end
	local r, l = sides[1], sides[2]
	return { right = r[1], rightMid = r[3] and r[2], rightLow = r[3] or r[2], left = l[1], leftMid = l[3] and l[2], leftLow = l[3] or l[2] }
end

-- Puts an arm in a Model of its own, named for its hand, which makes it a limb of its own to BugAnim.
local function groupOf(m: Model, hand: string, arm: Arm): Model
	local group = arm.upper.Parent :: Instance
	if group == m or not group:IsA("Model") then
		group = Instance.new("Model")
		group.Parent = m
		arm.upper.Parent, arm.lower.Parent = group, group
	end
	group.Name = ARM[hand]
	return group :: Model
end

local function move(part: BasePart, by: CFrame) -- with all that's in it (a hand, its fingers)
	part.CFrame = by * part.CFrame
	for _, p in part:GetDescendants() do
		if p:IsA("BasePart") then
			p.CFrame = by * p.CFrame
		end
	end
end

local function about(at: Vector3, from: Vector3, to: Vector3): CFrame -- the turn about `at` that takes one direction to another
	return CFrame.new(at) * CFrame.fromRotationBetweenVectors(from.Unit, to.Unit) * CFrame.new(-at)
end

-- A part made from a row of `parts`, as it lies in the weapon's own space.
local function make(row): BasePart
	local p = Instance.new("Part")
	p.Size, p.Color = row.size, row.color
	p.Material = Enum.Material.Concrete -- matte, as the bugs are (tools/matte.py)
	p.CFrame = CFrame.new(row.at) * CFrame.Angles(row.tilt or 0, 0, 0)
	if row.shape == "roll" then -- a rod lying across him
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(row.size.Z, row.size.Y, row.size.X)
	elseif row.shape == "ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	elseif row.shape then -- a Roblox cylinder lies along its X
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(row.size.Z, row.size.Y, row.size.X)
		p.CFrame *= CFrame.Angles(0, math.pi / 2, 0)
	end
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return p
end

Gear.block = make -- (DragonflyCrew's mounts)

local function partsOf(w): { BasePart }
	local out = {}
	if w.from then
		local source = (script.Parent :: Instance).Models.Bugs[w.from[1]]:FindFirstChild(w.from[2], true) :: Instance
		local copy = source:Clone()
		local all = copy:GetDescendants()
		table.insert(all, copy)
		for _, p in all do
			if p:IsA("BasePart") and (not w.only or p.Name == w.only) then
				p.Name = if w.only then "Weapon" else p.Name -- (BugAnim carries these with the arm)
				p.CFrame = w.grip:Inverse() * p.CFrame
				table.insert(out, p)
			end
		end
	end
	for _, row in w.parts or {} do
		local p = make(row)
		p.Name = "Weapon" -- BugAnim carries these with the arm they're grouped with
		table.insert(out, p)
	end
	return out
end

local function wear(p: BasePart, parent: Instance)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
end

-- What a big model may bring of its own: how many times an ant's its weapons are, whatever its arms' length (low: those in its lowest hands, if not the same); how much of a weapon's `fist` its hands need; and which way each pair's upper arms point ("", Mid, Low).
type Build = { size: number, low: number?, fist: number, upper: { [string]: Vector3 } }
local ARM_LENGTH = 1.3 -- an arm up to this long carries a weapon at its own size
local FIST = 0.82 -- how far down a molded forearm the middle of its fist is

-- The middle of the fist molded onto the end of a jointed forearm.
function Gear.palm(lower: BasePart, cf: CFrame): Vector3
	local joint = (lower :: any).Joint.Position
	return cf * joint - cf.YVector * (joint.Y + lower.Size.Y / 2) * FIST
end

local function jointsOf(a: Arm): (Vector3, Vector3, Vector3) -- shoulder, elbow and palm
	local shoulder = Gear.joint(a.upper, a.upper.CFrame) or select(2, Gear.ends(a.upper, a.upper.CFrame, a.lower.Position))
	local elbow = Gear.joint(a.lower, a.lower.CFrame)
	local palm
	if elbow then
		palm = Gear.palm(a.lower, a.lower.CFrame)
	else
		elbow, palm = Gear.ends(a.lower, a.lower.CFrame, shoulder)
	end
	local palmPart = a.lower:FindFirstChild("Hand")
	if palmPart and palmPart:IsA("BasePart") then
		local wrist = palmPart:FindFirstChild("Joint") :: Attachment? -- (a hand that turns there: `arm` closes it on the weapon)
		palm = if wrist then palmPart.CFrame * wrist.Position else palmPart.Position
	end
	return shoulder, elbow, palm
end

local PISTOL = { at = Vector3.new(0, -0.09, 0.03), way = Vector3.new(0, 1, -0.29) } -- a gun's grip: its middle, and which way it runs up (alike on all in Guns.rbxmx)

-- Bends arm `a` so its palm is at `to`, its elbow out toward `way`.
local function reach(a: Arm, to: Vector3, way: Vector3)
	local shoulder, elbow, palm = jointsOf(a)
	local bent, tip = require(script.Parent.Mace).elbow(to - shoulder, (elbow - shoulder).Magnitude, (palm - elbow).Magnitude, way)
	move(a.upper, about(shoulder, elbow - shoulder, bent))
	move(a.lower, CFrame.new(shoulder + bent - elbow) * about(elbow, palm - elbow, tip - bent))
end
-- The same by the model's hand (Gear.HANDS).
function Gear.reach(m: Model, hand: string, to: Vector3, way: Vector3)
	reach(armsOf(m)[hand], to, way)
end

-- How far `to` is out of that hand's reach (0 or less: it can get there).
function Gear.short(m: Model, hand: string, to: Vector3): number
	local shoulder, elbow, palm = jointsOf(armsOf(m)[hand])
	return (to - shoulder).Magnitude - (elbow - shoulder).Magnitude - (palm - elbow).Magnitude
end

-- Poses one arm in the weapon's hold (or `holds`' own in place of it, by hand or by hold) and puts the weapon in its hand.
-- other: his free arm on the other side, for a hold that wants both.
local function arm(m: Model, hand: string, a: Arm, w, holds: { [string]: string }?, other: Arm?, build: Build?)
	local how = holds and (holds[hand] or holds[w.hold]) or w.hold
	local hold = Gear.holds[how]
	local up = build and build.upper[hand:gsub("^%l+", "")] or hold.upper
	local side = if hand:find("right") then 1 else -1
	local function out(d: Vector3): Vector3
		return Vector3.new(d.X * side, d.Y, d.Z)
	end
	local shoulder, elbow, palm = jointsOf(a)
	local long, short = (elbow - shoulder).Magnitude, (palm - elbow).Magnitude
	move(a.upper, about(shoulder, elbow - shoulder, out(up)))
	local bent = shoulder + out(up).Unit * long
	move(a.lower, CFrame.new(bent - elbow) * about(elbow, palm - elbow, out(hold.fore)))
	palm = bent + out(hold.fore).Unit * short

	if w.fist and a.lower:FindFirstChild("Palm") then
		for _, p in a.lower:GetChildren() do
			if p:IsA("BasePart") and (p.Name == "Hand" or p.Name == "Palm") then
				p.Size *= w.fist
				p.CFrame = p.CFrame.Rotation + palm + (p.Position - palm) * w.fist
			end
		end
	end

	local group = groupOf(m, hand, a)
	group:SetAttribute("Hold", how)
	a.upper.Name, a.lower.Name = "WeaponArm", "WeaponForearm"
	local at = CFrame.lookAt(palm, palm + out(hold.aim), hold.top)
	local size = (if build then hand:find("Low") and build.low or build.size else math.max(1, (long + short) / ARM_LENGTH)) * (w.scale or 1)
	local fist = a.lower:FindFirstChild("Hand") :: BasePart?
	local wrist = fist and fist:FindFirstChild("Joint") :: Attachment?
	if fist and wrist then -- a fist round a handle that runs through its middle along its X, thumb first, the knuckles going on from the forearm
		local grown = math.max(1, (w.fist or 1) * (if build then build.fist else 1))
		local handle = if hold.ranged then at:VectorToWorldSpace(PISTOL.way.Unit) else at.LookVector
		local fore = out(hold.fore).Unit
		local knuckles = fore - handle * fore:Dot(handle)
		assert(knuckles.Magnitude > 0.6, `{how}: no wrist bends that far (fore and aim lie too near each other)`)
		local turned = CFrame.fromMatrix(Vector3.zero, handle * side, -knuckles.Unit)
		fist.Size *= grown
		wrist.Position *= grown
		fist.CFrame = turned + (palm - turned * wrist.Position)
		at = at.Rotation + fist.Position
		if hold.ranged then
			at *= CFrame.new(-PISTOL.at * size)
		end
	end
	for _, p in partsOf(w) do
		p.Size *= size
		p.CFrame = at * (p.CFrame.Rotation + p.CFrame.Position * size)
		wear(p, group)
	end
	if hold.support and other then
		local slid = CFrame.new(out(hold.support.shoulder) * math.max(1, (long + short) / ARM_LENGTH))
		move(other.upper, slid)
		move(other.lower, slid)
		reach(other, at * (hold.support.at * size), out(hold.support.elbow))
		groupOf(m, if side > 0 then "left" else "right", other):SetAttribute("Support", true) -- (BugAnim keeps the hand on the weapon)
	end
end

local SHIRT = Color3.fromRGB(70, 64, 54) -- the ants' uniform shirt, as painted in Ant Clothes
-- Puts a suit on a model as it was drawn (before its arms take up a weapon), each piece on the part that carries it: the nearest of
-- its name. Boots go in place of his feet. hat: he wears a helmet of his own, so not the suit's. paint: the color of the suit's, if not
-- its own. fur: it's worn over a bee's fur. Returns whether it has one.
local function dress(m: Model, suit: { string }, hat: boolean, paint: Color3?, fur: boolean?): boolean
	local cut
	for _, file in suit do
		cut = cut or (script.Parent :: Instance).Models.Bugs[file]:FindFirstChild(m.Name)
	end
	assert(cut, `no {table.concat(suit, " or ")} cut for the {m.Name}`)
	local feet, on = {}, {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			on[p.Name] = on[p.Name] or {}
			table.insert(on[p.Name], p)
		end
	end
	if on.Mane and not fur and #cut:GetChildren() > 0 then -- a bee's fur would stick out of it: the suit is cut for the smooth body underneath
		on.Body[1].Transparency = 1 -- (its mesh is furry too; kept, as all the rest hangs on it)
		for _, tuft in { "Mane", "Fur", "Stripe" } do
			for _, p in on[tuft] or {} do
				p:Destroy()
			end
		end
	end
	if on.Abdomen and m.Name:find("^Ant") then -- an ant's round rear would stick out of the trousers: it goes, and what shows of his body is shirt
		on.Abdomen[1]:Destroy()
		on.Body[1].Color, on.Body[1].Material = SHIRT, Enum.Material.Fabric
	end
	for _, piece in cut:GetChildren() do
		if hat and piece.Name == "Head" then
			continue
		end
		local best, d = nil, math.huge
		for _, p in assert(on[piece.Name], `{m.Name} has no {piece.Name} to wear`) do
			local dd = ((Gear.joint(p, p.CFrame) or p.Position) - piece.Position).Magnitude -- (a molded arm's middle is well down it: its hand is in it)
			if dd < d then
				best, d = p, dd
			end
		end
		local p = piece:Clone()
		if p.Name == "Foot" then
			feet = on.Foot
			wear(p, best.Parent)
		else
			if paint and p.Name == "Head" then
				local own = p:FindFirstChildOfClass("SurfaceAppearance")
				if own then
					own:Destroy()
				end
				p.TextureID, p.Color = "", paint
			end
			p.Name = "Armor" -- (no limb's name, or BugAnim would take it for one)
			wear(p, best)
		end
	end
	for _, p in feet do
		p:Destroy()
	end
	return cut:FindFirstChild("Head") ~= nil
end

-- Puts the ants' war flag in his left hands (or hand), its strips and emblem in the model itself, where Flag.luau looks for them.
local function hoist(m: Model, piece)
	local bearer = (script.Parent :: Instance).Models.Bugs["Ant Banner Bearer"]
	local pole: BasePart -- the long one: the knob on its top is a Pole too, and a client may have it first
	for _, p in bearer:GetChildren() do
		if p.Name == "Pole" and (not pole or p.Size.X > pole.Size.X) then
			pole = p
		end
	end
	local way = pole.CFrame.XVector * (if pole.CFrame.XVector.Y > 0 then 1 else -1)
	local foot = pole.Position - way * pole.Size.X / 2
	local arms = armsOf(m)
	local hands = if arms.leftLow then { "left", "leftLow" } else { "left" } -- (a rodent has the one)
	local stand = piece.foot -- nearer him if his arms are too short for it there
	for i, hand in hands do
		local to = stand + way * piece.grips[i]
		stand += (jointsOf(arms[hand]) - to).Unit * math.max(0, Gear.short(m, hand, to))
	end
	for _, was in bearer:GetChildren() do
		if was:IsA("BasePart") and (was.Name == "Pole" or was.Name == "Banner" or was.Name == "Mark") then
			local p = was:Clone()
			p.Size *= piece.scale
			p.CFrame = p.CFrame.Rotation + stand + (p.Position - foot) * piece.scale
			wear(p, m)
		end
	end
	for i, hand in hands do
		reach(arms[hand], stand + way * piece.grips[i], Vector3.new(-1, -0.6, 0))
		arms[hand].upper.Name, arms[hand].lower.Name = "FlagArm", "FlagForearm" -- (BugAnim holds these still)
	end
end

-- Gives a model its unit's weapons (hand -> name) and armor (names), taking away any weapon it was drawn holding. With
-- weapons nil it keeps what it was drawn with; with an empty table it's bare-handed and strikes with its own WeaponArm.
-- The model stands facing -Z, its arms an upper stick and a lower one (Arm and Forearm, WeaponArm and WeaponForearm).
-- holds: its own way of holding what others hold some other way (hold -> hold, or hand -> hold). build: see Build.
function Gear.equip(m: Model, weapons: { [string]: string }?, armor: { string }?, holds: { [string]: string }?, build: Build?)
	local suit, hat, paint, fur = nil, false, nil :: Color3?, false
	for _, name in armor or {} do
		suit = Gear.armor[name].suit or suit
		fur = fur or Gear.armor[name].fur == true
		if Gear.armor[name].paint then
			paint = Gear.armor[name].color
		else
			hat = hat or Gear.armor[name].on == "Head"
		end
	end
	local painted = false
	if suit then
		painted = dress(m, suit, hat, paint, fur) and paint ~= nil
	end
	if weapons then
		m:SetAttribute("Weapon", weapons.right or "Fists") -- BugAnim: whose swing or kick it is
		for _, p in m:GetDescendants() do
			if p.Name == "Weapon" or p.Name == "Shield" then
				p:Destroy()
			end
		end
		local arms, strikes = armsOf(m), false
		for hand, name in weapons do
			local w = Gear.weapons[name]
			arm(m, hand, assert(arms[hand], `{m.Name} has no {hand} arm to hold a {name}`), w, holds, if hand == "right" and not weapons.left then arms.left elseif hand == "left" and not weapons.right then arms.right else nil, build)
			local group: any = arms[hand].upper.Parent
			group:SetAttribute("Item", name) -- (BugAnim: which arms strike)
			strikes = strikes or Gear.holds[w.hold].attack ~= nil
		end
		if strikes then -- the hand it strikes with bare is an ordinary one now
			for hand, a in arms do
				if not weapons[hand] and a.upper.Name == "WeaponArm" then
					groupOf(m, hand, a)
					a.upper.Name, a.lower.Name = "Arm", "Forearm"
				end
			end
		end
	end
	for _, name in armor or {} do
		local piece = Gear.armor[name]
		if piece.suit or piece.paint and painted then
			continue
		end
		if piece.banner then
			hoist(m, piece)
			continue
		end
		local on = assert(m:FindFirstChild(piece.on, true), `{m.Name} has no {piece.on} to wear a {name} on`) :: BasePart
		if piece.from then
			for _, p in partsOf(piece) do
				if p.Name ~= "Weapon" then -- (what's from the model, not a row of `parts`)
					local own = p:FindFirstChildOfClass("SurfaceAppearance")
					if own then
						own:Destroy()
					end
					p.Color = piece.canvas
				end
				p.Name = "Armor"
				p.Size *= piece.scale
				p.CFrame = CFrame.new(on.Position) * piece.hang * (p.CFrame.Rotation + p.Position * piece.scale)
				wear(p, on)
			end
			continue
		end
		local p = make({ size = on.Size * piece.size, at = Vector3.zero, color = piece.color, shape = "ball" })
		p.Name = name
		p.CFrame = on.CFrame * CFrame.new(on.Size * piece.at)
		wear(p, on)
	end
end

-- A weapon by itself, as it lies in its own space (pointing down -Z), to look at.
function Gear.model(name: string): Model
	local m = Instance.new("Model")
	for _, p in partsOf(Gear.weapons[name]) do
		wear(p, m)
	end
	return m
end

local BUTT = 0.3 -- studs of it left showing behind his palm
-- Gives the weapon a model was drawn holding the look of another, for a hero whose keyframes swing the drawn one. The drawn
-- shaft stays, unseen, for them to move. as: the drawn part the new one's head goes on (its -Z ahead, +Y up), how many
-- studs from there to the palm, and the new one's scale.
function Gear.redraw(m: Model, name: string, as: { head: string, out: number, scale: number })
	local shaft = m:FindFirstChild("Weapon", true) :: BasePart
	local at = (shaft:FindFirstChild(as.head) :: BasePart).CFrame * CFrame.new(0, 0, as.out)
	local all, butt = partsOf(Gear.weapons[name]), -math.huge -- butt: its near end, behind where a hand usually holds it
	for _, p in all do
		local cf, half = p.CFrame, p.Size / 2
		butt = math.max(butt, cf.Z + math.abs(cf.XVector.Z) * half.X + math.abs(cf.YVector.Z) * half.Y + math.abs(cf.ZVector.Z) * half.Z)
	end
	at *= CFrame.new(0, 0, BUTT - butt * as.scale) -- he holds it by the end
	for _, p in shaft:GetChildren() do
		if p:IsA("BasePart") then
			p:Destroy()
		end
	end
	shaft.Transparency = 1
	shaft.CastShadow = false
	for _, p in all do
		p.Name = "Look" -- (no pose of its own: BugAnim moves it with the shaft)
		p.Size *= as.scale
		p.CFrame = at * (p.CFrame.Rotation + p.CFrame.Position * as.scale)
		wear(p, shaft)
	end
end

do
	for name, w in Gear.weapons :: { [string]: any } do
		assert(Gear.holds[w.hold], name .. ": no such hold")
		assert(w.parts or w.from, name .. " needs parts")
		local hold, tag = Gear.holds[w.hold], Gear.tags[name]
		assert((tag ~= nil) == (hold.attack ~= nil), name .. ": a weapon that strikes needs a class (Gear.classes), a shield has none")
		assert(not tag or (tag.category == "Ranged") == (hold.ranged == true), name .. " is in the wrong category (Gear.classes)")
	end
	assert(Gear.ranged({ left = "Gun" }) and Gear.ranged({ right = "Sword", left = "Rifle" }) and not Gear.ranged({ right = "Sword" }) and not Gear.ranged(nil), "a unit that holds a gun shoots")
end

return Gear
