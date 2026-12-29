-- The war turtle's shape. `base` is the turtle alone: the hub, the turtles that bring creeps (client/Hub.luau) and the
-- War Turtle creeps all stand on it. `fortress` is those creeps' model: the base with a gun tower on its back, solid enough
-- to walk on (client/WarTurtles.client.luau draws it), in the `sizes` below. Each size's `guns` is where its tower's guns
-- are, for the model and for the server that fires them (server/WarTurtle.luau). `facility` is the Warband Turtle, the base
-- with four levels of barracks: each equipped warband has one, round yours in the hub and bringing it to battle.
-- `dragon` is the two dragon turtles, snapping turtles with a horn (dragonBase), clumps on their backs: the Onslaught
-- attackers pour off their ramps (server/Turtles.luau).
-- `caravan` is any of the four without its tower, for the hub's to stand on (Warband.FORTRESSES).
local TurtleModel = {}
local Shellrazer = require(script.Parent.Shellrazer)
local Beasts = require(script.Parent.Beasts)

local SHELL = Color3.fromRGB(95, 120, 60)
local SKIN = Color3.fromRGB(130, 170, 80)
local WOOD = Color3.fromRGB(120, 80, 45)
local DARKWOOD = Color3.fromRGB(80, 52, 30)
local IRON = Color3.fromRGB(60, 62, 68)

-- The turtle round `o`, facing +x, its feet at o's height. part, blob: (parent, size, cframe, color) -> Part, blob's an
-- ellipsoid. Returns its legs (with their hip CFrames) and head for the walk cycle.
function TurtleModel.base(model: Model, o: Vector3, part, blob): ({ { p: Part, hip: CFrame, phase: number } }, Part)
	blob(model, Vector3.new(34, 16, 28), CFrame.new(o + Vector3.new(0, 12, 0)), SHELL)
	part(model, Vector3.new(36, 2.4, 30), CFrame.new(o + Vector3.new(0, 8, 0)), SHELL:Lerp(Color3.new(0, 0, 0), 0.3)) -- the rim, its top just over the legs' (level, they z-fight)
	for i = -1, 1 do -- plates on the shell
		blob(model, Vector3.new(9, 3, 9), CFrame.new(o + Vector3.new(i * 10, 18, 0)), SHELL:Lerp(Color3.new(1, 1, 0.6), 0.15))
	end
	local head = blob(model, Vector3.new(10, 8, 8), CFrame.new(o + Vector3.new(22, 10, 0)), SKIN)
	part(model, Vector3.new(3, 2, 2), CFrame.new(o + Vector3.new(-19, 8, 0)), SKIN) -- tail
	local legs = {}
	for _, at in { { 10, 9, 0 }, { 10, -9, math.pi }, { -10, 9, math.pi }, { -10, -9, 0 } } do
		local hip = CFrame.new(o + Vector3.new(at[1], 9, at[2]))
		local leg = part(model, Vector3.new(6, 9, 6), hip * CFrame.new(0, -4.5, 0), SKIN)
		table.insert(legs, { p = leg, hip = hip, phase = at[3] })
	end
	return legs, head
end

-- Grows a finished turtle `s` times about `o`, its legs' hips with it. model holds nothing else.
function TurtleModel.grow(model: Model, o: Vector3, s: number, legs)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local cf = p.CFrame
			p.Size *= s
			p.CFrame = cf.Rotation + o + (cf.Position - o) * s
		end
	end
	for _, l in legs do
		l.hip = l.p.CFrame * CFrame.new(0, 4.5 * s, 0)
	end
end

-- The dragon turtles: one four times the War Turtle's size (2), one twice that. The rest at s = 1, like `base`:
-- ramps: where along its right flank its troop ramps are. clumps: the middle of each of its clumps, { x, z }. As the hub's,
-- its clumps (caravan) leave room for the tower, `tower` ahead of its middle.
TurtleModel.dragons = {
	["Dragon War Turtle"] = {
		scale = 8, shell = Color3.fromRGB(62, 84, 42), skin = Color3.fromRGB(72, 108, 48), ramps = { -5, 5 },
		clumps = { { -7, 0 }, { 7, 0 } }, caravan = { { -7.5, 0 } }, tower = 8,
	},
	["Great Dragon War Turtle"] = {
		scale = 16, shell = Color3.fromRGB(32, 46, 26), skin = Color3.fromRGB(20, 44, 22), ramps = { -12.6, -4.2, 4.2, 12.6 },
		clumps = { { -9.5, 0 }, { 0, 0 }, { 9.5, 0 }, { -5, -9.4 }, { 5, -9.4 }, { -5, 9.4 }, { 5, 9.4 } },
		caravan = { { -10, -6 }, { -10, 6 }, { 0, -6 }, { 0, 6 }, { 10, -9.8 }, { 10, 9.8 } }, tower = 8,
	},
}
-- A dragon's ramps, as steep as a delivery turtle's (TurtleRun.HINGE, REACH) and, whatever its size, as wide: only longer.
-- At s = 1: y, z: a ramp's top, at a doorway in the rim's side; reach: how far out from there it touches the ground.
-- width: in studs. (BugNet can't show a troop over 418 studs up: the great one's ramps start at 320.)
local RISE = 13 -- how much taller its legs are than `base`'s. It's built with its shell at `base`'s height, then raised (dragon)
TurtleModel.RAMP = { y = 7 + RISE, z = 15, reach = (7 + RISE) * 32 / 18, width = 14 }

-- Only its big parts cast shadows: dozens of these turtles can be out at once, and a rail's shadow is lost under them.
local SHADOW = 16 -- studs along its longest side
function TurtleModel.fewShadows(model: Model)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow = math.max(p.Size.X, p.Size.Y, p.Size.Z) >= SHADOW
		end
	end
end

-- The Warband Turtle round `o`, facing +x, `s` times the base's size: four levels of bunks, each set back from the one
-- below, under a tent. part, blob, and what it returns: as `base`'s. At s = 2 the delivery ramp (TurtleRun) fits it.
TurtleModel.FACILITY_TOP = 69 -- its flag pole's top, at s = 1
function TurtleModel.facility(model: Model, o: Vector3, s: number, part, blob)
	local legs, head = TurtleModel.base(model, o, part, blob)
	local CANVAS, BUNK = Color3.fromRGB(205, 180, 130), Color3.fromRGB(170, 50, 50)
	local LEVEL = 10 -- the height of one
	local levels = { { x = 12, z = 10 }, { x = 10.5, z = 9 }, { x = 9, z = 8 }, { x = 7.5, z = 7 } }
	for i, l in levels do
		local y = 19 + (i - 1) * LEVEL
		local held = levels[i + 1] or l -- posts stand under the corners of the level above
		part(model, Vector3.new(2 * l.x, 1, 2 * l.z), CFrame.new(o + Vector3.new(0, y, 0)), WOOD)
		for _, side in { -1, 1 } do
			part(model, Vector3.new(2 * l.x - 1, 0.4, 0.4), CFrame.new(o + Vector3.new(0, y + 3, side * (l.z - 0.4))), DARKWOOD) -- rails
			part(model, Vector3.new(0.4, 0.4, 2 * l.z - 1.8), CFrame.new(o + Vector3.new(side * (l.x - 0.4), y + 3, 0)), DARKWOOD)
			part(model, Vector3.new(5, 1.2, 3), CFrame.new(o + Vector3.new(side * 3.5, y + 1.1, 0)), BUNK)
			part(model, Vector3.new(5, 1.2, 3), CFrame.new(o + Vector3.new(side * 3.5, y + 5, 0)), BUNK)
			for _, x in { -1, 1 } do
				part(model, Vector3.new(1, LEVEL, 1), CFrame.new(o + Vector3.new(x * (held.x - 0.7), y + LEVEL / 2, side * (held.z - 0.7))), DARKWOOD)
			end
		end
		part(model, Vector3.new(0.6, LEVEL - 1, 3), CFrame.new(o + Vector3.new(0, y + LEVEL / 2, 0)), DARKWOOD) -- what the bunks hang from
	end
	-- The tent: two sheets leaning on a ridge, 8 out and 40 degrees up, and the flag on top.
	local roof, lean = 19 + #levels * LEVEL, math.rad(40)
	part(model, Vector3.new(2 * levels[4].x, 1, 2 * levels[4].z), CFrame.new(o + Vector3.new(0, roof, 0)), WOOD)
	for _, side in { -1, 1 } do
		local at = o + Vector3.new(0, roof + 4 * math.tan(lean), side * 4)
		part(model, Vector3.new(17, 0.6, 8 / math.cos(lean)), CFrame.new(at) * CFrame.Angles(side * lean, 0, 0), CANVAS)
	end
	part(model, Vector3.new(0.6, 10, 0.6), CFrame.new(o + Vector3.new(0, roof + 5, 0)), DARKWOOD)
	part(model, Vector3.new(5, 3, 0.3), CFrame.new(o + Vector3.new(-2.8, roof + 8.4, 0)), Color3.fromRGB(40, 90, 220))
	TurtleModel.grow(model, o, s, legs)
	TurtleModel.fewShadows(model)
	return legs, head
end

-- The fortress is laid out like the base (facing +x, the base's size), then scaled and turned to face -Z like every bug.
-- The War Turtle is the delivery turtles' size (Hub.model's), with ramps up it.
TurtleModel.sizes = {
	["War Turtle"] = { scale = 2, ramps = true, guns = {} },
	["Baby War Turtle"] = { scale = 0.5, ramps = false, guns = {} },
}
local TURN = CFrame.Angles(0, math.pi / 2, 0) -- +x to -Z, +z (its right) to +X
local DECK, FLOOR = 19, 10 -- the shell's top; the height of a level
-- The tower's levels, bottom up: half its size along x and z, and what its guns are (the kinds in Config.WarTurtle.sizes). Each is set
-- back from the one below, which leaves room at the back for the ramp up to it (none from the top one: ramp = false).
local LEVELS = {
	{ x = 12, z = 10, gun = "cannon", ramp = true },
	{ x = 10, z = 8.5, gun = "machinegun", ramp = true },
	{ x = 8, z = 7, gun = "machinegun", ramp = false },
}
local BARREL = { cannon = Vector3.new(8, 2.4, 2.4), machinegun = Vector3.new(6, 1, 1) } -- along x, its length

-- Two guns a side on every level, but none at the back where a ramp is, all pointing straight out: { kind, side ("front",
-- "back", "left", "right"), cf (its barrel's middle, pointing +x, in the layout above), muzzle (from the finished
-- model's feet, facing -Z) }.
for _, size in TurtleModel.sizes do
	for i, l in LEVELS do
		local y = DECK + (i - 1) * FLOOR + 4.5
		for _, s in { -0.5, 0.5 } do
			for _, g in {
				{ "front", Vector3.new(l.x, y, s * l.z), 0 },
				{ "back", Vector3.new(-l.x, y, s * l.z), math.pi },
				{ "right", Vector3.new(s * l.x, y, l.z), -math.pi / 2 },
				{ "left", Vector3.new(s * l.x, y, -l.z), math.pi / 2 },
			} do
				if g[1] == "back" and l.ramp and size.ramps then
					continue
				end
				local cf = CFrame.new(g[2]) * CFrame.Angles(0, g[3], 0)
				local muzzle = (cf * CFrame.new(BARREL[l.gun].X / 2, 0, 0)).Position
				table.insert(size.guns, { kind = l.gun, side = g[1], cf = cf, muzzle = TURN * (muzzle * size.scale) })
			end
		end
	end
end

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, name: string?): Part
	local p = Instance.new("Part")
	p.Name = name or "Part"
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = if name == "Eye" or name == "Pupil" then Enum.Material.SmoothPlastic else Enum.Material.Concrete -- matte, but for wet eyes
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, true, true, false
	p.Parent = parent
	return p
end
local function blob(parent: Instance, size: Vector3, cf: CFrame, color: Color3, name: string?): Part
	local p = part(parent, size, cf, color, name)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.CanCollide, p.CanQuery = false, false -- it'd collide as its box, not the round it looks
	return p
end
-- For looks only: you walk through it.
local function thin(p: Part): Part
	p.CanCollide, p.CanQuery = false, false
	return p
end
-- A ramp `width` across whose top runs from a up to b.
local function ramp(m: Model, a: Vector3, b: Vector3, width: number)
	part(m, Vector3.new(width, 1, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.5, 0), DARKWOOD)
end

local TAN, BONE = Color3.fromRGB(176, 150, 84), Color3.fromRGB(225, 215, 185)

-- How high a dragon's shell is at (x, z), at s = 1: a half sphere, squarish from above, whose edge is inside the rim, or the
-- rim's top round it. The same surface as dome() in tools/build-dragon-shell.py: change both.
local function shellTop(x: number, z: number): number
	local ax, az = math.abs(x) / 18.5, math.abs(z) / 13.8
	local r = (ax ^ 3 + az ^ 3) ^ (1 / 3)
	if r >= 1 then
		return 9.2
	end
	local edge = 8.2 + (if x > 0 then 7 else 5.1) * (ax / math.max(r, 1e-6)) ^ 6 -- it rises to the rim's tips, front and back
	return edge + (20 - edge) * math.sqrt(1 - r * r)
end

-- A plate (an ellipsoid: across, along `up`, thick) lying on the shell at (x, z), sunk in it by `sink`, its lower edge lifted
-- by `lift` degrees.
local function plate(m: Model, x: number, z: number, size: Vector3, up: Vector3, sink: number, lift: number, color: Color3)
	local at, e = Vector3.new(x, shellTop(x, z), z), 0.05
	local out = Vector3.new(shellTop(x - e, z) - shellTop(x + e, z), 2 * e, shellTop(x, z - e) - shellTop(x, z + e))
	blob(m, size, CFrame.lookAt(at, at + out, up) * CFrame.new(0, 0, sink) * CFrame.Angles(math.rad(lift), 0, 0), color)
end

-- The shell's rim out of blocks: a plate at a time, arched over the neck, saw-toothed at the back. Where plates overlap their
-- tops differ, or they z-fight. Only drawn, with two balls for the dome, until Models has the molded ones (DragonShell, tools/build-dragon-shell.py).
local function blockRim(m: Model, rim: Color3)
	for _, side in { -1, 1 } do
		for i = -2, 2 do
			part(m, Vector3.new(5.4, 2.4, 3.5), CFrame.new(i * 5.6, 8, side * 13.25), rim)
		end
		for _, fore in { -1, 1 } do
			for _, i in { -1, 1 } do
				part(m, Vector3.new(4, 2.2, 3.5), CFrame.new(fore * 14.7, 8, side * 10.55) * CFrame.Angles(0, math.rad(58) * side * fore, 0) * CFrame.new(i * 2.1, 0, 0), rim)
			end
		end
		part(m, Vector3.new(3.5, 2.2, 5.4), CFrame.new(16.4, 9.5, side * 5.2) * CFrame.Angles(math.rad(20) * side, 0, 0), rim)
	end
	part(m, Vector3.new(3.5, 2.2, 6), CFrame.new(16.8, 10.6, 0), rim)
	part(m, Vector3.new(3.5, 2, 16), CFrame.new(-16.4, 8, 0), rim)
	for i = -2, 2 do
		part(m, Vector3.new(3.6, 1.4, 3.6), CFrame.new(-17.8, 8.6, i * 3.6) * CFrame.Angles(0, 0, math.rad(-12)) * CFrame.Angles(0, math.rad(45), 0), rim)
	end
end

-- A dragon turtle's body at s = 1, after a snapping turtle: round the origin, facing +x, feet at y = -RISE. Returns what `base`
-- does, but its head and legs are each several parts, the rest in the one returned: they move with it.
-- The shell is a dome (shellTop), and the rim's sides reach z = 15 as far as the ramps go (RAMP, dragons).
local function dragonBase(m: Model, shell: Color3, skin: Color3): ({ { p: Part, hip: CFrame, phase: number } }, Part)
	local rim, scute = shell:Lerp(Color3.new(0, 0, 0), 0.3), shell:Lerp(Color3.new(1, 1, 0.6), 0.15)
	local fold = skin:Lerp(Color3.new(0, 0, 0), 0.25)
	blob(m, Vector3.new(31, 10, 23), CFrame.new(0, 6.5, 0), skin)
	part(m, Vector3.new(20, 1.2, 12), CFrame.new(0, 1.9, 0), TAN) -- the belly plate
	for _, at in { { -12, 0 }, { -6, 0 }, { 0, 0 }, { 6, 0 }, { 12, 0 }, { -9, 8.5 }, { -3, 8.5 }, { 3, 8.5 }, { 9, 8.5 }, { -9, -8.5 }, { -3, -8.5 }, { 3, -8.5 }, { 9, -8.5 } } do -- the big plates on top
		plate(m, at[1], at[2], Vector3.new(10.5, 8.4, 2.4), Vector3.new(1, 0, 0), 0.5, 0, scute)
	end
	for row, at in { { 55, 5.8, 0.2 }, { 69, 5.2, 0.4 }, { 81, 4.8, 0.6 } } do -- three rows down into the rim: how far down the dome (degrees), how tall, how dark
		for i = 1, 16 do
			local a = math.rad((i + row / 2) * 22.5)
			local c, s = math.cos(a), math.sin(a)
			local k = math.sin(math.rad(at[1])) / (math.abs(c) ^ 3 + math.abs(s) ^ 3) ^ (1 / 3)
			if row < 3 or math.abs(c) < 0.8 then -- the dome is shallower at the front and back: no room for the third, the rest shorter
				local x, z = 18.5 * c * k, 13.8 * s * k
				plate(m, x, z, Vector3.new(8.6, at[2] * (1 - 0.4 * c ^ 4), 1.6), Vector3.new(-x, 14, -z), 0.3, 6, scute:Lerp(rim, at[3]))
			end
		end
	end

	part(m, Vector3.new(28, 1.6, 29.6), CFrame.new(0, 8, 0), rim) -- closes the gap between the rim and the shell, and it's the floor there
	part(m, Vector3.new(29.4, 1.5, 17), CFrame.new(0, 8, 0), rim)
	for _, side in { -1, 1 } do
		part(m, Vector3.new(27, 0.9, 3), CFrame.new(0, 6.5, side * 12.9), TAN)
	end
	local molded = script.Parent.Models:FindFirstChild("DragonShell")
	if molded then
		for name, color in { Rim = rim, Dome = shell } do
			local p = molded[name]:Clone()
			p.Color, p.CanQuery = color, false
			p.Parent = m
		end
	else
		blob(m, Vector3.new(34, 15, 27.2), CFrame.new(0, 11.6, 0), shell)
		blob(m, Vector3.new(36, 9, 20), CFrame.new(0, 11.5, 0), shell) -- under the plates at the front and back
		blockRim(m, rim)
	end

	-- The neck, then the head: a wedge with a hooked beak, and the horn.
	blob(m, Vector3.new(12, 8, 13), CFrame.new(15.5, 6.4, 0), skin)
	for i, n in { { 19.3, 8.4, 30 }, { 21.3, 9.9, 40 }, { 23.1, 11.7, 47 }, { 24.6, 13.6, 53 }, { 25.7, 15.6, 62 }, { 26.2, 17.7, 72 } } do -- x, y, tilt: it curves up into the head from below, thinner each time, every other one a fold
		blob(m, Vector3.new(5.5, 8 - i * 0.45, 9.5 - i * 0.5), CFrame.new(n[1], n[2], 0) * CFrame.Angles(0, 0, math.rad(n[3])), if i % 2 == 1 then fold else skin)
	end
	local face = CFrame.new(28.1, 20.1, 0)
	local head = blob(m, Vector3.new(9, 6.4, 7.6), face, skin)
	blob(head, Vector3.new(7, 4.4, 5.4), face * CFrame.new(3.2, -0.2, 0) * CFrame.Angles(0, 0, math.rad(-8)), skin) -- snout
	part(head, Vector3.new(5.6, 0.9, 4.4), face * CFrame.new(3.2, -1.5, 0), skin)
	part(head, Vector3.new(1.2, 2.2, 1.6), face * CFrame.new(6, -1.6, 0) * CFrame.Angles(0, 0, math.rad(-12)), skin) -- the beak's hook
	part(head, Vector3.new(6.4, 1.2, 4), face * CFrame.new(2, -2.9, 0) * CFrame.Angles(0, 0, math.rad(-6)), skin) -- jaw
	for _, side in { -1, 1 } do
		blob(head, Vector3.new(1.7, 1.7, 1.2), face * CFrame.new(2.8, 1, side * 2.5), Color3.fromRGB(235, 165, 40))
		blob(head, Vector3.new(0.7, 1.2, 0.6), face * CFrame.new(3.1, 1, side * 2.95), Color3.new(0, 0, 0))
		part(head, Vector3.new(4, 0.9, 1.8), face * CFrame.new(2.2, 2.1, side * 2.3) * CFrame.Angles(0, 0, math.rad(-14)), fold) -- brow
	end
	local at = face * CFrame.new(5, 0.5, 0) * CFrame.Angles(0, 0, math.rad(20))
	for i = 0, 2 do -- the horn curves up off the snout, as a rhino's, thinner each joint
		at *= CFrame.Angles(0, 0, math.rad(25))
		part(head, Vector3.new(4, 2.6 - i * 0.8, 2.6 - i * 0.8), at * CFrame.new(2, 0, 0), BONE)
		at *= CFrame.new(3.5, 0, 0)
	end

	for _, t in { { -17, 7, 8.4, 22 }, { -21.5, 5.2, 7, 22 }, { -26, 3.6, 5.6, 18 }, { -30.5, 2.4, 4.3, 14 }, { -35, 1.6, 3, 8 }, { -39.5, 1.1, 1.9, 4 } } do -- the tail: x, y, how thick, its tilt
		local cf = CFrame.new(t[1], t[2], 0) * CFrame.Angles(0, 0, math.rad(t[4]))
		blob(m, Vector3.new(7.4, t[3], t[3]), cf, skin)
		part(m, Vector3.new(0.4 * t[3], 0.4 * t[3], 0.8), cf * CFrame.new(-1, 0.46 * t[3], 0) * CFrame.Angles(0, 0, math.rad(45)), rim) -- its crest
	end

	local legs = {}
	for _, at in { { 11, 9, 0 }, { 11, -9, math.pi }, { -11, 9, math.pi }, { -11, -9, 0 } } do -- columns, set a little outward at the foot
		local hip = CFrame.new(at[1], 9, at[2])
		local fore, side = math.sign(at[1]), math.sign(at[2])
		local leg = blob(m, Vector3.new(9, 14, 8), hip * CFrame.new(0, -4.5, 0), skin) -- the thigh
		blob(leg, Vector3.new(7.4, 13, 7.4), hip * CFrame.new(fore * 0.5, -8.5, side * 0.2), skin) -- knee
		blob(leg, Vector3.new(6.8, 13, 7), hip * CFrame.new(fore * 0.8, -15, side * 0.3), skin) -- shin
		for _, y in { -11, -16 } do -- wrinkles, under the knee and over the foot
			for i = 0, 2 do
				blob(leg, Vector3.new(6.9 - i * 0.2, 2, 7.1 - i * 0.2), hip * CFrame.new(fore * (0.8 + i * 0.1), y - i * 1.5, side * 0.3), if i == 1 then skin else fold)
			end
		end
		blob(leg, Vector3.new(8.6, 3.6, 8), hip * CFrame.new(fore + 0.6, -20.2, side * 0.4), skin) -- foot
		for i = -1.5, 1.5 do
			part(leg, Vector3.new(2.4, 1, 1), hip * CFrame.new(fore + 4.6, -21.2, side * 0.4 + i * 1.7) * CFrame.Angles(0, 0, math.rad(-15)), BONE) -- claws
		end
		table.insert(legs, { p = leg, hip = hip, phase = at[3] })
	end
	return legs, head
end

-- A huge clump (the Clump Tool's, at its own size) with its middle at `ground` (a row of `clumps`), its homes standing on the shell.
-- shortcut: no doors or wires, half its parts; keep them if you want it to match the map's up close.
local function settle(m: Model, ground: { number }, s: number, seed: number)
	local Generator = require(script.Parent.ClumpGenerator)
	local range = Generator.TYPES.huge
	local clump = Generator.build("huge", range[1], range[2], false, seed, { wires = false })
	for _, p in clump:GetChildren() do
		if p.Name ~= "Home" then
			p:Destroy()
		end
	end
	local cf = clump:GetBoundingBox()
	local top = shellTop(ground[1], ground[2]) * s
	for _, p in clump:GetChildren() do
		local at = p.CFrame.Position + Vector3.new(ground[1] * s - cf.X, top, ground[2] * s - cf.Z)
		local half = p.Size / 2
		local foot = at.Y - half.Y
		if foot < top + 0.1 then -- on its ground floor: down to the shell, which falls away under it
			for _, x in { -half.X, half.X } do
				for _, z in { -half.Z, half.Z } do
					foot = math.min(foot, shellTop((at.X + x) / s, (at.Z + z) / s) * s)
				end
			end
		end
		local roof = at.Y + half.Y
		p.Size = Vector3.new(p.Size.X, roof - foot, p.Size.Z)
		p.CFrame = p.CFrame.Rotation + Vector3.new(at.X, (roof + foot) / 2, at.Z)
	end
	clump.Name = "Clump"
	clump.Parent = m
end

-- A dragon turtle (a name in `dragons`), standing on y = 0 at its full size, facing +x, its ramps down; caravan: the
-- hub's, with no ramps out. Returns it, and its legs and head as `base` does.
function TurtleModel.dragon(name: string, caravan: boolean?): (Model, { { p: Part, hip: CFrame, phase: number } }, Part)
	local d, R = TurtleModel.dragons[name], TurtleModel.RAMP
	local m = Instance.new("Model")
	m.Name = name
	local legs, head = dragonBase(m, d.shell, d.skin)
	TurtleModel.grow(m, Vector3.zero, d.scale, legs)
	local rise = RISE * d.scale
	local y, z, reach = R.y * d.scale - rise, R.z * d.scale, R.reach * d.scale
	for _, at in d.ramps do
		local x = at * d.scale
		part(m, Vector3.new(R.width + 2, 14, 3), CFrame.new(x, y + 7, z), Color3.fromRGB(30, 22, 16)) -- the doorway
		if not caravan then
			ramp(m, Vector3.new(x, y, z), Vector3.new(x, -rise, z + reach), R.width)
		end
	end
	for i, ground in if caravan then d.caravan else d.clumps do
		settle(m, ground, d.scale, i)
	end
	m:TranslateBy(Vector3.new(0, rise, 0)) -- up onto its feet
	for _, l in legs do
		l.hip += Vector3.new(0, rise, 0)
	end
	TurtleModel.fewShadows(m)
	return m, legs, head
end

-- The hub's turtle (a name in Warband.FORTRESSES) without the tower, standing on y = 0 facing +x: its model, legs, head and
-- size, and where the middle of the tower's lobby floor goes.
function TurtleModel.caravan(name: string): (Model, { { p: Part, hip: CFrame, phase: number } }, Part, number, Vector3)
	local d = TurtleModel.dragons[name]
	local s = (d or TurtleModel.sizes[name]).scale
	local m, legs, head
	if d then
		m, legs, head = TurtleModel.dragon(name, true)
	else
		m = Instance.new("Model")
		legs, head = TurtleModel.base(m, Vector3.zero, part, blob)
		TurtleModel.grow(m, Vector3.zero, s, legs)
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanQuery = false, false -- the camera passes through it
		end
	end
	return m, legs, head, s, if d then Vector3.new(d.tower * s, (20 + RISE) * s + 1, 0) else Vector3.new(0, DECK * s, 0)
end

-- The model of a War Turtle creep (a name in `sizes`), standing on y = 0 facing -Z, and its legs as `base` gives them,
-- for the walk cycle.
function TurtleModel.fortress(name: string, cosmetics: any?)
	if Beasts.kinds[name] then
		return Shellrazer.build(true, cosmetics, false, false, nil, nil, name)
	end
	if name == "War Turtle" or name == "Juvenile Shellrazer" or name == "Adult Shellrazer" or name == "Elder Shellrazer" then
		local model, legs, rig = Shellrazer.build(name ~= "Juvenile Shellrazer" and name ~= "War Turtle", cosmetics, false, name == "Elder Shellrazer")
		model.Name = name -- preserve the server's template key for legacy War Turtle units
		return model, legs, rig
	end
	local m = Instance.new("Model")
	m.Name = name
	local size = TurtleModel.sizes[name]
	local scale = size.scale
	-- Its Body is a small core inside the shell, the hitbox bugs bump into: they pass between its legs. Enemies reach it
	-- from its shell's edge, by its `girth` (Config.Enemies).
	blob(m, Vector3.new(2.8, 2, 2.8), CFrame.new(0, 10, 0), SHELL, "Body")
	local legs = TurtleModel.base(m, Vector3.zero, part, blob)
	for _, s in { { Vector3.new(28, 8, 22), 12 }, { Vector3.new(20, 2.5, 16), 17.25 } } do -- what you stand on where it's shell
		local solid = part(m, s[1], CFrame.new(0, s[2], 0), SHELL)
		solid.Transparency, solid.CastShadow = 1, false
	end
	for _, side in { -1, 1 } do
		blob(m, Vector3.new(2, 2, 2), CFrame.new(25, 12, side * 2.6), Color3.new(1, 1, 1), "Eye")
		blob(m, Vector3.new(1, 1, 1), CFrame.new(25.8, 12.2, side * 2.8), Color3.new(0, 0, 0), "Pupil")
	end

	for i, l in LEVELS do
		local y = DECK + (i - 1) * FLOOR
		part(m, Vector3.new(2 * l.x, 1, 2 * l.z), CFrame.new(0, y, 0), WOOD)
		part(m, Vector3.new(1.1 * l.x, FLOOR, 1.1 * l.z), CFrame.new(0, y + FLOOR / 2, 0), DARKWOOD) -- the magazine the guns stand round
		part(m, Vector3.new(0.6, 2.5, 2 * l.z), CFrame.new(l.x, y + 1.5, 0), DARKWOOD) -- parapets, open at the back for any ramps
		local ramps = l.ramp and size.ramps
		if not size.ramps then
			part(m, Vector3.new(0.6, 2.5, 2 * l.z), CFrame.new(-l.x, y + 1.5, 0), DARKWOOD)
		end
		local held = LEVELS[i + 1] or l -- posts stand under the corners of the level above
		for _, side in { -1, 1 } do
			part(m, Vector3.new(2 * l.x + 0.2, 2.5, 0.6), CFrame.new(0, y + 1.5, side * l.z), DARKWOOD) -- 0.2: its ends stand proud of the deck's edge, or they z-fight
			for _, x in if ramps then { 1 } else { -1, 1 } do
				part(m, Vector3.new(1, FLOOR, 1), CFrame.new(x * (held.x - 0.6), y + FLOOR / 2, side * (held.z - 0.6)), DARKWOOD) -- 0.1 in from the decks' edges, or they z-fight
			end
		end
	end
	-- Up from the ground behind it, then across its back from level to level, each ramp beside the edge it leads to.
	if size.ramps then
		local top1, top2, top3 = DECK + 0.5, DECK + FLOOR + 0.5, DECK + 2 * FLOOR + 0.5
		ramp(m, Vector3.new(-39.5, 0, 6), Vector3.new(-12, top1, 6), 6)
		ramp(m, Vector3.new(-11, top1, -9), Vector3.new(-11, top2, 8), 1.8) -- 1.8: clear of the deck's edge, or they z-fight
		ramp(m, Vector3.new(-9, top2, 7.5), Vector3.new(-9, top3, -6.5), 1.8)
	end
	local top = LEVELS[#LEVELS]
	local roof = DECK + #LEVELS * FLOOR
	part(m, Vector3.new(2 * top.x + 2, 1, 2 * top.z + 2), CFrame.new(0, roof, 0), Color3.fromRGB(150, 60, 40))
	thin(part(m, Vector3.new(0.6, 12, 0.6), CFrame.new(0, roof + 6, 0), DARKWOOD, "Pole"))
	thin(part(m, Vector3.new(6, 4, 0.3), CFrame.new(-3, roof + 10, 0), Color3.new(1, 1, 1), "Banner")) -- its team's color (WarTurtles.client)
	for _, g in size.guns do
		thin(part(m, BARREL[g.kind], g.cf, IRON, "Barrel")).Shape = Enum.PartType.Cylinder
	end

	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			local cf = p.CFrame
			p.Size *= scale
			p.CFrame = TURN * (cf.Rotation + cf.Position * scale)
		end
	end
	for _, l in legs do
		l.hip = TURN * (l.hip.Rotation + l.hip.Position * scale)
	end
	return m, legs
end

for _, size in TurtleModel.sizes do
	local sides = {}
	for _, g in size.guns do
		sides[g.side] = (sides[g.side] or 0) + 1
		local at = g.muzzle
		assert((g.side == "front") == (at.Z < -math.abs(at.X)) and (g.side == "right") == (at.X > math.abs(at.Z)), "a gun's muzzle is on its side")
	end
	assert(sides.front == 6 and sides.back == (if size.ramps then 2 else 6) and sides.left == 6 and sides.right == 6, "two guns a side, none over a ramp")
end

return TurtleModel
