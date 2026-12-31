-- Builds clumps of cuboid homes. Homes are dropped onto the pile one at a time and land on whatever is under them,
-- so bigger clumps stack into towers. A clump is built around the origin, standing on y = 0.
local Generator = {}

-- Home counts per clump type.
Generator.TYPES = { small = { 2, 5 }, medium = { 10, 20 }, large = { 30, 60 }, huge = { 80, 120 }, mega = { 1500, 2500 } } -- mega: stack() only
Generator.ORDER = { "small", "medium", "large", "huge" }

-- tuning (studs)
local HOME_W, HOME_H = { 8, 16 }, { 7, 12 } -- footprint side and height ranges
local STACKINESS = 12 -- larger = flatter clumps. Chance a home stacks instead of going on the ground: n / (n + STACKINESS).
local YAW = 8 -- degrees of random twist per home
local WIRE_EVERY = 12 -- one wire per this many homes, from a high roof to a pole outside the clump
local POLE = 10
local COLORS = {
	Color3.fromRGB(196, 160, 120), Color3.fromRGB(170, 132, 98), Color3.fromRGB(214, 196, 160), Color3.fromRGB(150, 140, 125),
	Color3.fromRGB(188, 112, 84), Color3.fromRGB(120, 128, 110), Color3.fromRGB(205, 180, 140), Color3.fromRGB(160, 100, 80),
}
Generator.COLORS = COLORS
local MATERIALS = { Enum.Material.Concrete, Enum.Material.Concrete, Enum.Material.WoodPlanks, Enum.Material.Brick }

-- A home: centre x, z, base y, size w, h, d, yaw (radians). Footprint tests use the axis-aligned box around the twisted one.
-- fixed: an obstacle given to homes() (a tower to pile homes against): homes land on it and stop against it, but it
-- isn't one of the homes built.
type Home = { x: number, z: number, y: number, w: number, h: number, d: number, yaw: number, on: Home?, fixed: boolean? }
export type Obstacle = { x: number, z: number, w: number, h: number, d: number, yaw: number }

local function half(h: Home): (number, number)
	local c, s = math.abs(math.cos(h.yaw)), math.abs(math.sin(h.yaw))
	return (c * h.w + s * h.d) / 2, (s * h.w + c * h.d) / 2
end
local function overlaps(a: Home, b: Home): boolean
	local ax, az = half(a)
	local bx, bz = half(b)
	return math.abs(a.x - b.x) < ax + bx - 0.4 and math.abs(a.z - b.z) < az + bz - 0.4
end
local function top(h: Home): number
	return h.y + h.h
end
local function maxRadius(homes: { Home }): number
	local r = 0
	for _, h in homes do
		local hx, hz = half(h)
		r = math.max(r, math.sqrt(h.x * h.x + h.z * h.z) + math.max(hx, hz))
	end
	return r
end

-- Every home rests on the ground or on a roof under its centre, and no two homes share space.
local function check(homes: { Home }, n: number)
	assert(#homes == n, "wrong home count")
	for _, h in homes do
		local o = h.on
		if o then
			local ox, oz = half(o)
			assert(math.abs(top(o) - h.y) < 1e-6 and math.abs(h.x - o.x) <= ox and math.abs(h.z - o.z) <= oz, "home floats")
		else
			assert(h.y == 0, "home floats")
		end
		for _, b in homes do
			assert(b == h or (b.fixed and h.fixed) or not (overlaps(h, b) and h.y < top(b) - 1e-6 and b.y < top(h) - 1e-6), "homes overlap")
		end
	end
end

function Generator.homes(n: number, rng: Random, obstacles: { Obstacle }?): { Home }
	local homes: { Home } = {}
	for _, o in obstacles or {} do -- standing on the ground, in the pile from the start
		table.insert(homes, { x = o.x, z = o.z, y = 0, w = o.w, h = o.h, d = o.d, yaw = o.yaw, fixed = true })
	end
	local total = n + #homes
	local function gauss()
		return math.sqrt(-2 * math.log(1 - rng:NextNumber())) * math.cos(2 * math.pi * rng:NextNumber())
	end
	local function size(r)
		return math.round(rng:NextNumber(r[1], r[2]) * 2) / 2
	end
	local function hitsAny(t: Home)
		for _, o in homes do
			if overlaps(t, o) then
				return true
			end
		end
		return false
	end
	local stack = n / (n + STACKINESS)
	local maxBase = math.sqrt(n) * 1.1 * (HOME_H[1] + HOME_H[2]) / 2 -- ~12 levels at 100 homes, 5 at 15, 3 at 3
	while #homes < total do
		local h: Home = { x = 0, z = 0, y = 0, w = size(HOME_W), d = size(HOME_W), h = size(HOME_H), yaw = math.rad(rng:NextNumber(-YAW, YAW)) }
		local near = homes[rng:NextInteger(1, math.max(1, #homes))]
		if near and rng:NextNumber() < stack then -- drop it over some ground-floor home: it lands on the tallest thing there
			local ground = {}
			for _, o in homes do
				if o.y == 0 then
					table.insert(ground, o)
				end
			end
			local g = ground[rng:NextInteger(1, #ground)]
			h.x, h.z = g.x + gauss() * g.w * 0.4, g.z + gauss() * g.d * 0.4
		elseif near then -- ground: come in from outside towards some home and stop on touching anything
			local a = rng:NextNumber() * 2 * math.pi
			local d = maxRadius(homes) + math.sqrt(near.x * near.x + near.z * near.z) + HOME_W[2]
			while d >= 0 do
				local t = table.clone(h)
				t.x, t.z = near.x + math.sin(a) * d, near.z + math.cos(a) * d
				if hitsAny(t) then
					break
				end
				h.x, h.z = t.x, t.z
				d -= 0.5
			end
		end
		-- Drop it; if it lands on a roof, slide its centre over that roof so it sits on it, then drop again.
		-- Still sliding after 4 tries, or the pile there is tall enough: throw this spot away and roll another.
		for _ = 1, 4 do
			local under: Home? = nil
			for _, o in homes do
				if overlaps(h, o) and (not under or top(o) > top(under)) then
					under = o
				end
			end
			h.on = under
			if not under then
				h.y = 0
				table.insert(homes, h)
				break
			end
			h.y = top(under)
			if h.y > maxBase then
				break
			end
			local ux, uz = half(under)
			local cx, cz = math.clamp(h.x, under.x - ux * 0.6, under.x + ux * 0.6), math.clamp(h.z, under.z - uz * 0.6, under.z + uz * 0.6)
			if cx == h.x and cz == h.z then
				table.insert(homes, h)
				break
			end
			h.x, h.z = cx, cz
		end
	end
	check(homes, total)
	local built = {}
	for _, h in homes do
		if not h.fixed then
			table.insert(built, h)
		end
	end
	return built
end

-- The radius of a stack's core: fits n homes at about the packing they settle into.
function Generator.reach(n: number): number
	return 11 * n ^ (1 / 3)
end

-- A superstructure: thousands of homes piled into one steep mass (a city's core), with a scatter of single homes
-- round its foot. homes() is O(n^2), too slow for thousands, so this keeps a height grid instead: each home lands on
-- the highest cell under its footprint and reaches down to the lowest, so nothing is hollow under it (the mass is
-- solid, as a real pile settles), and is thrown away if it would poke out of the mass's
-- outline, which is tallest in the middle, steep at the sides and ragged round the edge. Obstacles fill their
-- cells to their tops first, so homes bury them. Every home rests on the ground or on something.
local CELL = 2
-- pause: called for every home; it may yield.
function Generator.stack(n: number, rng: Random, obstacles: { Obstacle }?, pause: (() -> ())?): { Home }
	local reach = Generator.reach(n)
	local peak = reach * 1.5
	local seed = rng:NextNumber(0, 100)
	local heights: { [number]: number } = {}
	local function cells(h: Home, fn: (number) -> ())
		local hx, hz = half(h)
		for cx = math.floor((h.x - hx) / CELL), math.floor((h.x + hx) / CELL) do
			for cz = math.floor((h.z - hz) / CELL), math.floor((h.z + hz) / CELL) do
				fn((cx + 4096) * 8192 + cz + 4096)
			end
		end
	end
	-- The highest and lowest cells under a home's footprint.
	local function base(h: Home): (number, number)
		local hi, lo = 0, math.huge
		cells(h, function(k)
			local y = heights[k] or 0
			hi, lo = math.max(hi, y), math.min(lo, y)
		end)
		return hi, lo
	end
	local function raise(h: Home, y: number)
		cells(h, function(k)
			heights[k] = math.max(heights[k] or 0, y)
		end)
	end
	for _, o in obstacles or {} do
		raise({ x = o.x, z = o.z, y = 0, w = o.w, h = o.h, d = o.d, yaw = o.yaw }, o.h)
	end
	-- The outline: how high a home may reach at distance d, angle a. Past the core, one home high.
	local function outline(d: number, a: number): number
		if d > reach then
			return HOME_H[2]
		end
		local ragged = 0.7 + 0.6 * (math.noise(math.cos(a) * 1.5 + seed, math.sin(a) * 1.5, d / reach) + 0.5)
		return math.max(HOME_H[2], peak * math.sqrt(1 - (d / reach) ^ 3) * ragged)
	end
	local homes: { Home } = {}
	local slack = 1 -- grows with every miss, so a crowded outline can't stall the loop
	while #homes < n do
		if pause then
			pause()
		end
		local a = rng:NextNumber() * 2 * math.pi
		local d = if rng:NextNumber() < 0.9 then reach * math.sqrt(rng:NextNumber()) else reach * rng:NextNumber(1, 1.7)
		local h: Home = { x = math.cos(a) * d, z = math.sin(a) * d, y = 0, w = math.round(rng:NextNumber(HOME_W[1], HOME_W[2])), d = math.round(rng:NextNumber(HOME_W[1], HOME_W[2])), h = math.round(rng:NextNumber(HOME_H[1], HOME_H[2])), yaw = math.rad(rng:NextNumber(-YAW, YAW)) }
		local hi, lo = base(h)
		if hi + h.h <= outline(d, a) * slack then
			h.y, h.h = lo, hi + h.h - lo -- stands on the lowest cell, its top where it would have landed
			raise(h, h.y + h.h)
			table.insert(homes, h)
		else
			slack += 0.0005
		end
	end
	return homes
end

-- A Model of `min`..`max` homes, pivot at its base centre (the origin). Same seed and settings: same clump.
-- opts.wires = false leaves out the poles and wires; opts.obstacles are piled against (see homes()), not built.
-- opts.stack = true piles a superstructure instead (stack()), without doors.
function Generator.build(kind: string, min: number, max: number, flag: boolean, seed: number, opts: { wires: boolean?, obstacles: { Obstacle }?, stack: boolean? }?): Model
	local rng = Random.new(seed)
	local n = rng:NextInteger(min, max)
	local stacked = opts and opts.stack == true
	local homes = if stacked then Generator.stack(n, rng, opts and opts.obstacles) else Generator.homes(n, rng, opts and opts.obstacles)
	local wires = not (opts and opts.wires == false)
	local model = Instance.new("Model")
	model.Name = ("Clump_%s_%d_%d"):format(kind, n, seed)
	model:SetAttribute("Type", kind)
	model:SetAttribute("Homes", n)
	model:SetAttribute("Seed", seed)
	model:SetAttribute("Flag", flag)

	local function part(name: string, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material, collide: boolean)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.CanCollide = name, true, collide
		p.CFrame, p.Size, p.Color, p.Material = cf, size, color, material
		p.Parent = model
	end

	for _, h in homes do
		local cf = CFrame.new(h.x, h.y + h.h / 2, h.z) * CFrame.Angles(0, h.yaw, 0)
		part("Home", cf, Vector3.new(h.w, h.h, h.d), COLORS[rng:NextInteger(1, #COLORS)], MATERIALS[rng:NextInteger(1, #MATERIALS)], true)
		if not stacked and (h.y == 0 or rng:NextNumber() < 0.3) then -- a door on the face pointing out of the clump; upper ones open onto a roof
			local face = math.round((math.atan2(h.x, h.z) - h.yaw) / (math.pi / 2)) % 4 -- 0 +z, 1 +x, 2 -z, 3 -x (local)
			local lx, lz = ({ 0, 1, 0, -1 })[face + 1] * (h.w / 2 + 0.1), ({ 1, 0, -1, 0 })[face + 1] * (h.d / 2 + 0.1)
			local size = if face % 2 == 0 then Vector3.new(3, 5, 0.4) else Vector3.new(0.4, 5, 3)
			part("Door", cf * CFrame.new(lx, 2.5 - h.h / 2, lz), size, Color3.fromRGB(60, 45, 38), Enum.Material.WoodPlanks, false)
		end
	end

	local high = table.clone(homes)
	table.sort(high, function(a, b)
		return top(a) > top(b)
	end)
	local radius = maxRadius(homes)
	for i = 0, if wires then n // WIRE_EVERY - 1 else -1 do
		local h = high[(i * 2) % #high + 1]
		local from = Vector3.new(h.x, top(h) - 0.3, h.z)
		local ang = math.atan2(h.x, h.z) + (rng:NextNumber() - 0.5) * 1.2
		local reach = radius + 8 + top(h) * 0.4
		local at = Vector3.new(math.sin(ang) * reach, POLE, math.cos(ang) * reach)
		part("Pole", CFrame.new(at.X, POLE / 2, at.Z), Vector3.new(0.6, POLE, 0.6), Color3.fromRGB(70, 60, 50), Enum.Material.WoodPlanks, true)
		part("Wire", CFrame.lookAt((from + at) / 2, at), Vector3.new(0.2, 0.2, (at - from).Magnitude), Color3.fromRGB(30, 30, 30), Enum.Material.Metal, false)
	end

	if flag then
		local h = high[1]
		local y = top(h)
		part("FlagPole", CFrame.new(h.x, y + 4, h.z), Vector3.new(0.3, 8, 0.3), Color3.fromRGB(80, 80, 80), Enum.Material.Metal, false)
		part("Flag", CFrame.new(h.x + 1.65, y + 6.8, h.z), Vector3.new(3, 2, 0.1), Color3.fromRGB(190, 50, 40), Enum.Material.Fabric, false)
	end

	model.WorldPivot = CFrame.identity
	return model
end

for seed = 1, 3 do -- self-check: check() asserts inside
	for _, n in { 2, 15, 100 } do
		Generator.homes(n, Random.new(seed))
	end
	-- two overlapping towers: homes pile round them without entering them, and only homes come back
	local towers = { { x = 0, z = 0, w = 30, h = 150, d = 30, yaw = 0 }, { x = 20, z = 5, w = 30, h = 80, d = 30, yaw = 0.1 } }
	assert(#Generator.homes(40, Random.new(seed), towers) == 40, "obstacles came back as homes")
	-- a stack round the towers: all n homes, none above the outline (with room for some slack)
	local stacked = Generator.stack(300, Random.new(seed), towers)
	assert(#stacked == 300, "stack came up short")
	for _, h in stacked do
		assert(h.y >= 0 and h.y + h.h <= 11 * 300 ^ (1 / 3) * 1.5 * 2 * 1.5, "stacked home outside the outline")
	end
	-- with no towers, every home stands on the ground or exactly on an earlier home's top (the lowest one under it)
	local solid = Generator.stack(50, Random.new(seed))
	for i, h in solid do
		local onSomething = h.y == 0
		for j = 1, i - 1 do
			onSomething = onSomething or math.abs(solid[j].y + solid[j].h - h.y) < 1e-6
		end
		assert(onSomething, "stacked home standing on air")
	end
end

return Generator
