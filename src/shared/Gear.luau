-- Weapons and armor: the second of a unit's four parts (Units.luau). A unit names a weapon per hand, and that decides
-- everything about it: it's put in that hand, the arm holds it the weapon's way (HOLDS), and that arm strikes with it
-- (BugAnim reads the hold off the arm). Armor goes on over a part of the model.
--
-- To add a weapon: give it a hold and its parts, gripped at the origin, pointing down -Z, its top +Y, sized for an ant or
-- a flea; longer arms carry it bigger. Nothing else needs to change.
local Gear = {}

-- The hands a weapon can go in. Low: the second pair of arms.
Gear.HANDS = { "right", "left", "rightLow", "leftLow" }
local ARM = { right = "RightArm", left = "LeftArm", rightLow = "RightLowerArm", leftLow = "LeftLowerArm" } -- (BugAnim reads LowerArm)

-- How a weapon is held and used. Directions are the model's, for a right hand: +X out from its side, -Z ahead (a left
-- hand's are mirrored). upper, fore: which way each half of the arm points. aim: where the weapon's -Z points; top: its +Y.
-- sway: how much of a walk's arm swing it keeps. attack: how it strikes (BugAnim's ATTACKS), nil: it doesn't.
-- ready: the same three directions as it strikes, for a weapon carried some other way: the arm goes there for the blow and back.
export type Hold = { upper: Vector3, fore: Vector3, aim: Vector3, top: Vector3, sway: number, attack: string?, ranged: boolean?, ready: { upper: Vector3, fore: Vector3, aim: Vector3 }? }
Gear.holds = {
	-- Upright in a bent arm, chopping down: swords, clubs.
	swing = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3), top = Vector3.zAxis, sway = 0.5, attack = "chop" },
	-- Level at the hip, jabbing straight ahead: spears.
	thrust = { upper = Vector3.new(0.4, -0.85, 0.3), fore = Vector3.new(0.05, -0.3, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.2, attack = "jab" },
	-- Level, kicking as it fires: guns.
	shoot = { upper = Vector3.new(0.4, -0.85, 0.2), fore = Vector3.new(0, -0.1, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.12, attack = "kick", ranged = true },
	-- Hanging from a hand out in front, let go with a flick: bombs.
	carry = { upper = Vector3.new(0.4, -0.85, -0.3), fore = Vector3.new(-0.1, -0.5, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.2, attack = "kick", ranged = true },
	-- Out in front of the body: shields.
	guard = { upper = Vector3.new(0.5, -0.8, -0.3), fore = Vector3.new(-0.1, -0.25, -1), aim = -Vector3.zAxis, top = Vector3.yAxis, sway = 0.12 },
	-- Axe Mouse's, as he was sculpted (printed by tools/build-axe-mouse.py): his axe across his shoulders, brought over his head to chop; his shield before his chest.
	shoulder = {
		upper = Vector3.new(0.597, -0.641, -0.483), fore = Vector3.new(0.306, 0.833, -0.460), aim = Vector3.new(-0.838, 0.414, 0.356), top = Vector3.new(0.443, 0.897, -0.001), sway = 0.1, attack = "chop",
		ready = { upper = Vector3.new(0.4, -0.85, -0.2), fore = Vector3.new(0.2, -0.1, -1), aim = Vector3.new(0, 0.95, -0.3) },
	},
	strap = { upper = Vector3.new(0.577, -0.641, -0.505), fore = Vector3.new(-0.617, -0.334, -0.713), aim = Vector3.new(0.595, 0.221, -0.772), top = Vector3.new(0, 1, 0), sway = 0.12 },
	-- The Axe Rat's (tools/axe-rat.py prints them: his arms as sculpted). A great axe laid back over the shoulder, and a big round shield.
	lug = { upper = Vector3.new(0.738, -0.671, -0.067), fore = Vector3.new(0.107, 0.991, 0.08), aim = Vector3.new(-0.249, 0.449, 0.858), top = Vector3.new(0.125, 0.894, -0.431), sway = 0.15, attack = "cleave" },
	targe = { upper = Vector3.new(0.685, -0.717, 0.130), fore = Vector3.new(0.260, 0.314, -0.913), aim = Vector3.new(0.611, 0.059, -0.789), top = Vector3.yAxis, sway = 0.12 },
} :: { [string]: Hold }

local WOOD, STEEL, GRIP, GOLD, BLACK = Color3.fromRGB(110, 70, 40), Color3.fromRGB(200, 205, 210), Color3.fromRGB(80, 50, 30), Color3.fromRGB(200, 170, 60), Color3.fromRGB(17, 17, 17)
local IRON = Color3.fromRGB(58, 60, 64)
local METAL = Enum.Material.Metal
local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- parts: size, at (its middle), color, tilt (radians about X), shape ("round": a cylinder along Z; "ball"; "disc": one facing
-- -Z), metal. from: its parts are those of a group (or of one part) in a bug model instead, held at `grip`, where -Z is ahead. scale: on top of
-- the arm's. paint: one color for all of them. stretch: the parts whose middles are past `past` (studs along its Z) are made `by` times as long, from `from` on.
Gear.weapons = {
	Sword = { hold = "swing", parts = {
		{ size = v(0.09, 0.09, 0.3), at = v(0, 0, 0), color = GRIP },
		{ size = v(0.08, 0.4, 0.06), at = v(0, 0, -0.18), color = GOLD, metal = true },
		{ size = v(0.05, 0.16, 1.5), at = v(0, 0, -0.96), color = STEEL, metal = true },
	} },
	Club = { hold = "swing", parts = {
		{ size = v(0.16, 0.16, 0.9), at = v(0, 0, -0.1), color = WOOD, shape = "round" },
		{ size = v(0.42, 0.42, 1.2), at = v(0, 0, -1.1), color = WOOD, shape = "round" },
	} },
	Spear = { hold = "thrust", parts = {
		{ size = v(0.09, 0.09, 3.6), at = v(0, 0, -0.5), color = WOOD, shape = "round" },
		{ size = v(0.05, 0.2, 0.5), at = v(0, 0, -2.5), color = STEEL, metal = true },
	} },
	Rifle = { hold = "shoot", parts = {
		{ size = v(0.12, 0.16, 0.68), at = v(0, 0.05, 0.07), color = WOOD },
		{ size = v(0.06, 0.06, 1.12), at = v(0, 0.1, -0.83), color = Color3.fromRGB(50, 50, 55), metal = true },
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
	["Heavy MG"] = { hold = "shoot", from = { "Pillbug", "Heavy MG" }, grip = CFrame.new(-2.24, 1.9, -6.4), scale = 0.25 }, -- the Pillbug's autocannon
	-- Twice the autocannon, its barrels six times as long, all white.
	["Screw Sniper"] = {
		hold = "shoot", from = { "Pillbug", "Heavy MG" }, grip = CFrame.new(-2.24, 1.9, -6.4), scale = 0.5,
		paint = Color3.fromRGB(255, 255, 255), stretch = { past = -0.5, from = -0.145, by = 6 },
	},
	-- The Ant Captain's, held by the grip, its head ahead.
	Hammer = {
		hold = "swing", from = { "Ant Captain", "Weapon" }, scale = 0.8,
		grip = CFrame.lookAt(v(0.834, 4.312, -0.568), v(1.587, 3.251, -3.243)), -- (printed by tools/build-ant-captain.py)
	},
	-- shortcut: blocks in the approved model's proportions, use its mesh (big-bugs-upload/weapons/BB_weapon_Masher.obj) once it's uploaded.
	Masher = { hold = "swing", parts = { -- grip, rod, waist, two ends, their teeth
		{ size = v(0.15, 0.15, 0.855), at = v(0, 0, 0.18), color = IRON, metal = true },
		{ size = v(0.1, 0.1, 0.79), at = v(0, 0, -0.641), color = IRON, shape = "round", metal = true },
		{ size = v(0.275, 0.34, 0.275), at = v(0, 0, -1.125), color = IRON, metal = true },
		{ size = v(0.36, 0.17, 0.36), at = v(0, 0.253, -1.125), color = IRON, metal = true },
		{ size = v(0.36, 0.17, 0.36), at = v(0, -0.253, -1.125), color = IRON, metal = true },
		{ size = v(0.3, 0.054, 0.3), at = v(0, 0.365, -1.125), color = Color3.fromRGB(85, 87, 92), metal = true },
		{ size = v(0.3, 0.054, 0.3), at = v(0, -0.365, -1.125), color = Color3.fromRGB(85, 87, 92), metal = true },
	} },
	-- The Axe Rat's.
	["Great Axe"] = {
		hold = "lug", from = { "Axe Rat", "Weapon" }, scale = 0.8355,
		grip = CFrame.lookAt(v(1.369, 2.281, 0.071), v(1.119, 2.73, 0.929), v(0.125, 0.894, -0.431)),
	},
	["Quartered Shield"] = { hold = "targe", from = { "Axe Rat", "Shield" }, grip = CFrame.lookAt(v(-1.407, 1.552, -0.408), v(-2.018, 1.612, -1.197)) },
	Bomb = { hold = "carry", parts = {
		{ size = v(0.75, 0.75, 0.75), at = v(0, -0.3, 0), color = BLACK, shape = "ball" },
		{ size = v(0.22, 0.2, 0.22), at = v(0, 0.1, 0), color = GOLD, metal = true },
	} },
	Axe = { hold = "shoulder", from = { "Axe Mouse Gear", "Axe" }, grip = CFrame.identity, scale = 0.9697 }, -- (scale: at his arms' length, as sculpted)
	["Round Shield"] = { hold = "strap", from = { "Axe Mouse Gear", "Shield" }, grip = CFrame.identity, scale = 0.9089 },
	Shield = { hold = "guard", parts = {
		{ size = v(1.53, 1.53, 0.11), at = v(0, 0, -0.3), color = Color3.fromRGB(130, 130, 145), shape = "disc", metal = true },
	} },
}

-- Weapon tags: every weapon by category and how heavy it is (its weight, not its role). A hero's two (Heroes.luau, weaponTags) decide which permanent weapon
-- upgrades it can get. A new weapon goes in here too. Shields have none. Mounted guns (Shellrazer rooms and cannons,
-- turrets) are all Ranged, Super Heavy; no hero carries one, so they aren't listed.
Gear.classes = {
	Melee = {
		Light = { "Claws", "Light Fists" }, -- knives go here
		Medium = { "Sword", "Spear", "Club", "Axe", "Blades" },
		Heavy = { "Great Axe", "Hammer", "Masher", "Fists" },
		["Super Heavy"] = { "Branch", "Scepter" },
	},
	Ranged = {
		Light = { "Pistol", "Fireball" },
		Medium = { "Gun", "Rapid Gun", "Long Gun", "Piercing Gun", "Rifle" },
		Heavy = { "Mortar", "Bomb" }, -- ordinary snipers go here
		["Super Heavy"] = { "Heavy MG", "Screw Sniper" }, -- (the Screw Sniper is twice the Heavy MG's size)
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
-- bursts on the first enemy in its path. pellets: a shotgun's, this many a shot, fanned over `spread` degrees side to side; damage is each one's. projectileRadius: how thick its shots are (Flight). How a weapon moves, and what a melee one hits: Swings.luau. muzzle: shots leave from the hero model's front-most part of that name, else the root.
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
	Pistol = { damage = 8, ap = 1, gun = { shell = 1.5, projectileRadius = 0.15, shellSpeed = 90, range = 35, rate = 0.3, clip = 10, reload = 1.5 } },
	Fireball = { damage = 14, ap = 3, gun = { shell = 2, projectileRadius = 0.8, shellSpeed = 90, splash = 2.5, blast = true, color = Color3.fromRGB(255, 120, 30), range = 45, rate = 0.45, clip = 10, reload = 1.5 } },
	Gun = { damage = 9, ap = 2, gun = { shell = 2, projectileRadius = 0.25, shellSpeed = 90, range = 40, rate = 0.25, clip = 12, reload = 2 } },
	["Rapid Gun"] = { damage = 8, ap = 1, gun = { shell = 1.5, projectileRadius = 0.15, shellSpeed = 85, range = 35, rate = 0.2, clip = 15, reload = 2 } },
	["Long Gun"] = { damage = 12, ap = 4, gun = { shell = 2, projectileRadius = 0.2, shellSpeed = 110, range = 45, rate = 0.25, clip = 12, reload = 2.5 } },
	["Piercing Gun"] = { damage = 12, ap = 4, gun = { shell = 2, projectileRadius = 0.3, shellSpeed = 150, piercing = true, range = 45, rate = 0.3, clip = 10, reload = 2 } },
	Mortar = { damage = 30, ap = 4, gun = { shell = 15, shellSpeed = 45, splash = 7, lob = true, range = 45, rate = 0.4, clip = 1, reload = 2.5 } },
	["Heavy MG"] = { damage = 8, ap = 2, gun = { shell = 3, projectileRadius = 0.35, shellSpeed = 110, range = 60, rate = 0.25, clip = 120, reload = 6, muzzle = "Top Barrel" } },
}
for name, s in Gear.stats :: { [string]: any } do
	assert((Gear.tags[name].category == "Ranged") == (s.gun ~= nil) and (s.heft or s.gun), name .. ": a ranged weapon needs a gun, a melee one a heft (Gear.stats)")
	assert(not s.gun or (s.gun.pellets == nil) == (s.gun.spread == nil), name .. ": pellets need a spread, and a spread pellets (Gear.stats)")
end

-- on: the part it goes over. size and at are in that part's own sizes, in its own space.
-- shortcut: plain domes; give each its own mesh once there's art.
Gear.armor = {
	Helmet = { on = "Head", size = v(1.14, 0.66, 1.1), at = v(0, 0.3, 0.14), color = Color3.fromRGB(150, 154, 160) },
	["Hard Hat"] = { on = "Head", size = v(1.14, 0.66, 1.1), at = v(0, 0.3, 0.14), color = Color3.fromRGB(240, 210, 40) }, -- engineers
	Breastplate = { on = "Body", size = v(1.16, 0.62, 1.2), at = v(0, 0.14, 0), color = Color3.fromRGB(150, 154, 160) },
	-- Whole sets, cut for the ant models that wear them (tools/build-ant-clothes.py): shirt, trousers, scarf, belt, boots, helmet;
	-- and on the third, for the Ant Major, a padded vest, a chestplate, arm guards and shin plates over them.
	["Armor 1"] = { suit = "Ant Clothes" },
	["Armor 3"] = { suit = "Ant Armor 3" },
}

-- The modelled guns (Guns.luau): each a weapon, with its class and its stats.
for name, g in require(script.Parent.Guns).list do
	assert(not Gear.weapons[name] and not Gear.tags[name], name .. " is a weapon already")
	Gear.weapons[name] = { hold = "shoot", from = { "Guns", name }, grip = CFrame.identity }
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
	return { right = sides[1][1], rightLow = sides[1][2], left = sides[2][1], leftLow = sides[2][2] }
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
	p.Material = if row.metal then METAL else Enum.Material.SmoothPlastic
	p.CFrame = CFrame.new(row.at) * CFrame.Angles(row.tilt or 0, 0, 0)
	if row.shape == "ball" then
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

local function partsOf(w): { BasePart }
	local out = {}
	if w.from then
		local source = (script.Parent :: Instance).Models.Bugs[w.from[1]]:FindFirstChild(w.from[2], true) :: Instance
		local copy = source:Clone()
		local all = copy:GetDescendants()
		table.insert(all, copy)
		for _, p in all do
			if p:IsA("BasePart") then
				p.CFrame = w.grip:Inverse() * p.CFrame
				p.Color = w.paint or p.Color
				local s = w.stretch
				if s and p.Position.Z < s.past then -- (the parts ahead of there lie square to it)
					p.Size *= Vector3.new(1, 1, s.by)
					p.Position = Vector3.new(p.Position.X, p.Position.Y, s.from + (p.Position.Z - s.from) * s.by)
				end
				table.insert(out, p)
			end
		end
	else
		for _, row in w.parts do
			local p = make(row)
			p.Name = "Weapon" -- BugAnim carries these with the arm they're grouped with
			table.insert(out, p)
		end
	end
	return out
end

local function wear(p: BasePart, parent: Instance)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
end

local ARM_LENGTH = 1.3 -- an arm up to this long carries a weapon at its own size
local FIST = 0.82 -- how far down a molded forearm the middle of its fist is

-- Poses one arm in the weapon's hold and puts the weapon in its hand.
local function arm(m: Model, hand: string, a: Arm, w)
	local hold = Gear.holds[w.hold]
	local side = if hand:find("right") then 1 else -1
	local function out(d: Vector3): Vector3
		return Vector3.new(d.X * side, d.Y, d.Z)
	end
	local shoulder = Gear.joint(a.upper, a.upper.CFrame) or select(2, Gear.ends(a.upper, a.upper.CFrame, a.lower.Position))
	local elbow = Gear.joint(a.lower, a.lower.CFrame)
	local palm
	if elbow then
		palm = elbow - a.lower.CFrame.YVector * ((a.lower :: any).Joint.Position.Y + a.lower.Size.Y / 2) * FIST
	else
		elbow, palm = Gear.ends(a.lower, a.lower.CFrame, shoulder)
	end
	local palmPart = a.lower:FindFirstChild("Hand")
	if palmPart and palmPart:IsA("BasePart") then
		palm = palmPart.Position
	end
	local long, short = (elbow - shoulder).Magnitude, (palm - elbow).Magnitude
	move(a.upper, about(shoulder, elbow - shoulder, out(hold.upper)))
	local bent = shoulder + out(hold.upper).Unit * long
	move(a.lower, CFrame.new(bent - elbow) * about(elbow, palm - elbow, out(hold.fore)))
	palm = bent + out(hold.fore).Unit * short

	local group = groupOf(m, hand, a)
	group:SetAttribute("Hold", w.hold)
	a.upper.Name, a.lower.Name = "WeaponArm", "WeaponForearm"
	local at = CFrame.lookAt(palm, palm + out(hold.aim), hold.top)
	local size = math.max(1, (long + short) / ARM_LENGTH) * (w.scale or 1)
	for _, p in partsOf(w) do
		p.Size *= size
		p.CFrame = at * (p.CFrame.Rotation + p.CFrame.Position * size)
		wear(p, group)
	end
end

-- Puts a suit on a model as it was drawn (before its arms take up a weapon), each piece on the part that carries it: the nearest of
-- its name. Boots go in place of his feet. hat: he wears a helmet of his own, so not the suit's.
local function dress(m: Model, suit: string, hat: boolean)
	local cut = assert((script.Parent :: Instance).Models.Bugs[suit]:FindFirstChild(m.Name), `no {suit} cut for the {m.Name}`)
	local feet, on = {}, {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			on[p.Name] = on[p.Name] or {}
			table.insert(on[p.Name], p)
		end
	end
	for _, piece in cut:GetChildren() do
		if hat and piece.Name == "Head" then
			continue
		end
		local best, d = nil, math.huge
		for _, p in assert(on[piece.Name], `{m.Name} has no {piece.Name} to wear`) do
			local dd = (p.Position - piece.Position).Magnitude
			if dd < d then
				best, d = p, dd
			end
		end
		local p = piece:Clone()
		if p.Name == "Foot" then
			feet = on.Foot
			wear(p, best.Parent)
		else
			p.Name = "Armor" -- (no limb's name, or BugAnim would take it for one)
			wear(p, best)
		end
	end
	for _, p in feet do
		p:Destroy()
	end
end

-- Gives a model its unit's weapons (hand -> name) and armor (names), taking away any weapon it was drawn holding. With
-- weapons nil it keeps what it was drawn with; with an empty table it's bare-handed and strikes with its own WeaponArm.
-- The model stands facing -Z, its arms an upper stick and a lower one (Arm and Forearm, WeaponArm and WeaponForearm).
function Gear.equip(m: Model, weapons: { [string]: string }?, armor: { string }?)
	local suit, hat = nil, false
	for _, name in armor or {} do
		suit = Gear.armor[name].suit or suit
		hat = hat or Gear.armor[name].on == "Head"
	end
	if suit then
		dress(m, suit, hat)
	end
	if weapons then
		for _, p in m:GetDescendants() do
			if p.Name == "Weapon" or p.Name == "Shield" then
				p:Destroy()
			end
		end
		local arms, strikes = armsOf(m), false
		for hand, name in weapons do
			local w = Gear.weapons[name]
			arm(m, hand, assert(arms[hand], `{m.Name} has no {hand} arm to hold a {name}`), w)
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
		if piece.suit then
			continue
		end
		local on = assert(m:FindFirstChild(piece.on, true), `{m.Name} has no {piece.on} to wear a {name} on`) :: BasePart
		local p = make({ size = on.Size * piece.size, at = Vector3.zero, color = piece.color, shape = "ball", metal = true })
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

-- Gives the weapon a model was drawn holding the look of another, for a hero whose keyframes swing the drawn one. The drawn
-- shaft stays, unseen, for them to move. as: the drawn part the new one's head goes on (its -Z ahead, +Y up), how many
-- studs from there to the palm, and the new one's scale.
function Gear.redraw(m: Model, name: string, as: { head: string, out: number, scale: number })
	local shaft = m:FindFirstChild("Weapon", true) :: BasePart
	local at = (shaft:FindFirstChild(as.head) :: BasePart).CFrame * CFrame.new(0, 0, as.out)
	for _, p in shaft:GetChildren() do
		if p:IsA("BasePart") then
			p:Destroy()
		end
	end
	shaft.Transparency = 1
	shaft.CastShadow = false
	for _, p in partsOf(Gear.weapons[name]) do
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
