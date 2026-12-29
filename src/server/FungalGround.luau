-- The Fungal Incursion's own ground, in place of the battle map's (World.luau puts it down, through District.luau):
-- "fungal", a village the mould has got into, and "fungalheart" (the last tier), a forest of giant mushrooms.
-- Laid out from a seed, so a map is the same every match: change SEED for another.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Hills = require(Shared.Hills)

local Fungal = {}

local SEED = 41
local rgb, V = Color3.fromRGB, Vector3.new
local CELL = 16 -- studs between the hills' heights
local EASE = 24 -- studs from a level spot to the open hills
local MARGIN = 110 -- studs kept clear inside the map's edge

-- homes: how many clumps of each size. giants: solid mushrooms, their caps this wide. small: ones you walk through.
-- mat: patches of mycelium, painted into the Terrain; its material must not be the ground's.
local KINDS: { [string]: any } = {
	fungal = {
		ground = rgb(104, 108, 64), material = Enum.Material.LeafyGrass, mat = rgb(170, 152, 122), rise = 12,
		homes = { large = 6, medium = 13, small = 9 }, mould = 0.35, overgrown = 0.3,
		giants = 40, wide = { 14, 38 }, small = 150, mats = 26, road = true,
		caps = { rgb(176, 74, 60), rgb(196, 150, 92), rgb(150, 96, 70) },
	},
	fungalheart = {
		ground = rgb(92, 70, 82), material = Enum.Material.Ground, mat = rgb(196, 180, 164), rise = 22,
		homes = { medium = 4, small = 3 }, mould = 0.75, overgrown = 1,
		giants = 130, wide = { 30, 120 }, small = 420, mats = 60,
		caps = { rgb(150, 52, 74), rgb(112, 62, 122), rgb(196, 104, 62), rgb(206, 168, 116) },
	},
}
local HOMES = { large = { 30, 60, 92 }, medium = { 10, 20, 66 }, small = { 2, 5, 42 } } -- fewest, most, studs round them

-- Level and empty: where a drop lands, and where a push walks in (server/Incursion.luau). { x, z, studs round }
local CLEAR = { { 0, 0, 105 }, { 0, -590, 70 } }
local LANE = { half = 65, from = -700, to = 340 } -- and along x = 0 nothing tall, for what flies in

function Fungal.has(id: string?): boolean
	return id ~= nil and KINDS[id] ~= nil
end

-- What stands where, on a map `size` studs a side: { kind, x, z, r (studs round), wide (a giant's cap) }, biggest homes first.
function Fungal.sites(id: string, size: Vector3): { any }
	local kind, rng, list = KINDS[id], Random.new(SEED), {}
	local function put(name: string, r: number, gap: number, wide: number?)
		for _ = 1, 60 do -- a spot that won't come is left out
			local x, z = rng:NextNumber(-1, 1) * (size.X / 2 - MARGIN - r), rng:NextNumber(-1, 1) * (size.Z / 2 - MARGIN - r)
			local free = math.abs(x) > LANE.half + r or z < LANE.from - r or z > LANE.to + r
			for _, c in CLEAR do
				free = free and (x - c[1]) ^ 2 + (z - c[2]) ^ 2 > (c[3] + r) ^ 2
			end
			for _, s in if free then list else {} do
				if (x - s.x) ^ 2 + (z - s.z) ^ 2 < (r + s.r + gap) ^ 2 then
					free = false
					break
				end
			end
			if free then
				table.insert(list, { kind = name, x = x, z = z, r = r, wide = wide })
				return
			end
		end
	end
	for _, name in { "large", "medium", "small" } do
		for _ = 1, kind.homes[name] or 0 do
			put(name, HOMES[name][3], EASE)
		end
	end
	for _ = 1, kind.giants do
		local wide = kind.wide[1] + (kind.wide[2] - kind.wide[1]) * rng:NextNumber() ^ 2 -- few of the biggest
		put("giant", wide / 2, 8, wide)
	end
	return list
end

-- The Hills value (Hills.luau): rolling ground, level under homes and where people come in, flat at the map's edge.
function Fungal.hills(id: string, size: Vector3): string
	local rise = KINDS[id].rise
	local function open(x: number, z: number): number
		local edge = math.clamp(math.min(size.X / 2 - math.abs(x), size.Z / 2 - math.abs(z)) / 160, 0, 1)
		return math.max(0, rise * (0.5 + 0.8 * math.noise(x / 210, z / 210, SEED + 0.5) + 0.25 * math.noise(x / 80, z / 80, SEED + 9.5))) * edge
	end
	local level = {}
	for _, c in CLEAR do
		table.insert(level, { x = c[1], z = c[2], r = c[3], y = open(c[1], c[2]) })
	end
	for _, s in Fungal.sites(id, size) do
		if s.kind ~= "giant" then -- (a stalk goes down into the slope)
			table.insert(level, { x = s.x, z = s.z, r = s.r, y = open(s.x, s.z) })
		end
	end
	return Hills.write(CELL, size.X // CELL + 1, size.Z // CELL + 1, function(x, z)
		local y = open(x, z)
		for _, s in level do
			local off = math.clamp((math.sqrt((x - s.x) ^ 2 + (z - s.z) ^ 2) - s.r) / EASE, 0, 1)
			y = s.y + (y - s.y) * off
		end
		return y
	end)
end

-- Stands it all in `folder`. map: the battle map, its Hills already Fungal.hills'.
function Fungal.build(folder: Instance, map: Instance, id: string)
	local Generator, mushroom = require(Shared.ClumpGenerator), require(Shared.StandIns).mushroom
	local kind, rng = KINDS[id], Random.new(SEED + 1)
	local ground = (map :: any).Ground :: BasePart
	local size, height = ground.Size, assert(Hills.of(map), "the fungal ground needs its hills")
	ground.Color, ground.Material = kind.ground, kind.material

	local function capColor(): Color3
		return kind.caps[rng:NextInteger(1, #kind.caps)]
	end
	local function paint(shape: Enum.PartType, cf: CFrame, s: Vector3, color: Color3, material: Enum.Material)
		local p = Instance.new("Part") -- a guide Hills.paint draws into the Terrain; seen only on the battle map
		p.Name, p.Shape, p.Anchored, p.Transparency = "Road", shape, true, 1
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CFrame, p.Size, p.Color, p.Material = cf, s, color, material
		p.Parent = folder
	end
	for _ = 1, kind.mats do
		local x, z = rng:NextNumber(-0.45, 0.45) * size.X, rng:NextNumber(-0.45, 0.45) * size.Z
		for _ = 1, 3 do -- three rounds that overlap: a blot
			local wide = rng:NextNumber(40, 95)
			paint(Enum.PartType.Cylinder, CFrame.new(x + rng:NextNumber(-30, 30), 0.1, z + rng:NextNumber(-30, 30)) * CFrame.Angles(0, 0, math.pi / 2), V(0.2, wide, wide), kind.mat, Enum.Material.Snow)
		end
	end
	if kind.road then
		local function at(z: number): Vector3
			return V(26 * math.sin(z / 190), 0.2, z)
		end
		for z = -size.Z / 2, size.Z / 2 - 64, 64 do
			local a, b = at(z), at(z + 64)
			paint(Enum.PartType.Block, CFrame.lookAt((a + b) / 2, b), V(20, 0.2, (b - a).Magnitude + 6), rgb(122, 112, 92), Enum.Material.Pebble)
		end
	end

	for i, s in Fungal.sites(id, size) do
		local y = height(s.x, s.z)
		if s.kind == "giant" then
			local stalk, cap = mushroom(folder, CFrame.new(s.x, y - 0.06 * s.wide, s.z) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0), s.wide, capColor())
			stalk.CanCollide, stalk.CanQuery = true, true -- only the stalk is in the way: you walk, and climb, under the cap
			for k = 1, if s.wide > 40 then 5 else 0 do -- pale warts on it
				local out, turn = rng:NextNumber(0.3, 1.1), k * 2.4
				local spot = cap:Clone()
				spot.Name, spot.Color, spot.Size = "Spot", kind.mat, V(0.15, 0.08, 0.15) * s.wide
				spot.CFrame = cap.CFrame * CFrame.new(V(math.sin(out) * math.cos(turn) * 0.5, math.cos(out) * 0.275, math.sin(out) * math.sin(turn) * 0.5) * s.wide) * CFrame.Angles(math.sin(turn) * out * 0.6, 0, -math.cos(turn) * out * 0.6)
				spot.Parent = folder
			end
		else
			local least, most = unpack(HOMES[s.kind])
			local clump = Generator.build(s.kind, least, most, false, SEED * 100 + i, { wires = false })
			clump:PivotTo(CFrame.new(s.x, y - 0.5, s.z))
			for _, p in clump:GetChildren() do
				p.Color = p.Color:Lerp(rgb(96, 104, 70), kind.mould)
				if p.Name == "Home" and rng:NextNumber() < kind.overgrown then
					local wide = rng:NextNumber(3, 8)
					mushroom(folder, p.CFrame * CFrame.new(rng:NextNumber(-0.35, 0.35) * p.Size.X, p.Size.Y / 2 - 0.3, rng:NextNumber(-0.35, 0.35) * p.Size.Z), wide, capColor())
				end
			end
			clump.Parent = folder
		end
	end
	for _ = 1, kind.small do
		local x, z = rng:NextNumber(-0.46, 0.46) * size.X, rng:NextNumber(-0.46, 0.46) * size.Z
		mushroom(folder, CFrame.new(x, height(x, z) - 0.4, z) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), rng:NextNumber(2, 9), capColor())
	end
end

return Fungal
