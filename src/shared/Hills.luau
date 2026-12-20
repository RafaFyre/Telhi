-- A map's hills: a StringValue named Hills in it, beside its Ground part, which is then only the map's size and colour
-- (unseen, and nothing lands on it). Its Road parts are only guides: roads are drawn into the Terrain along them. World.luau paints them as Terrain when the map loads; what bugs stand on
-- (Surfaces.luau) and where they can walk (Nav.luau) read the same numbers.
-- The value: "cell nu nv heights": a height every `cell` studs, nu by nv from the Ground's -x -z corner, a character each:
-- its byte less BYTE is half studs over the Ground's top.
-- To see them while editing the map in Studio, put it in Workspace and run this in the command bar:
--   require(game.ReplicatedStorage.Shared.Hills).paint(workspace["GlassView outskirts"])
local Hills = {}

local BYTE = 35
local RES = 4 -- Terrain's voxels, in studs
local CHUNK = 64 -- voxels painted at once, each way
local PASSES = 2 -- times it's painted, each measured to set the next right
local PATIENCE = 5 -- seconds to wait for painted Terrain to take raycasts
local DEEP = 8 -- studs of ground under the lowest of a chunk
-- The ground round homes: a stone foundation showing SLAB_OUT studs past their walls, then earth worn bare by feet, its
-- edge wandering RAGGED studs either way of WORN_OUT.
local SLAB, SLAB_COLOR, SLAB_OUT = Enum.Material.Limestone, Color3.fromRGB(158, 148, 132), 2
local WORN, WORN_COLOR, WORN_OUT, RAGGED = Enum.Material.Mud, Color3.fromRGB(150, 120, 86), 12, 5
local ROAD_OUT = 1 -- studs a road is widened each side, so the thinnest still joins up from voxel to voxel

-- The hills' height at world (x, z), in world studs. top: the middle of the Ground's top.
function Hills.read(text: string, top: Vector3): (number, number) -> number
	local cell, nu, nv, at = text:match("^(%d+) (%d+) (%d+) ()")
	cell, nu, nv = tonumber(cell) :: number, tonumber(nu) :: number, tonumber(nv) :: number
	assert(#text - at + 1 == nu * nv, "Hills: the heights don't fill the grid")
	local h = table.create(nu * nv, 0)
	for i = 1, nu * nv do
		h[i] = (string.byte(text, at + i - 1) - BYTE) / 2
	end
	local x0, z0 = top.X - (nu - 1) * cell / 2, top.Z - (nv - 1) * cell / 2
	return function(x, z)
		local u, v = math.clamp((x - x0) / cell, 0, nu - 1), math.clamp((z - z0) / cell, 0, nv - 1)
		local i, j = math.min(u // 1, nu - 2), math.min(v // 1, nv - 2)
		local a, b, k = u - i, v - j, j * nu + i + 1
		return top.Y + (h[k] * (1 - a) + h[k + 1] * a) * (1 - b) + (h[k + nu] * (1 - a) + h[k + nu + 1] * a) * b
	end
end

-- The same for a map; nil if it has none.
function Hills.of(map: Instance): ((number, number) -> number)?
	local value, ground = map:FindFirstChild("Hills") :: StringValue?, map:FindFirstChild("Ground") :: BasePart?
	if not (value and ground) then
		return nil
	end
	return Hills.read(value.Value, ground.Position + Vector3.new(0, ground.Size.Y / 2, 0))
end

-- How far world (x, z) is from a part seen from above, in studs; 0 or less under it. Roads' joints are cylinders on end.
local function away(p: BasePart, x: number, z: number): number
	if p:IsA("Part") and p.Shape == Enum.PartType.Cylinder then
		return math.sqrt((x - p.Position.X) ^ 2 + (z - p.Position.Z) ^ 2) - p.Size.Z / 2
	end
	local o = p.CFrame:PointToObjectSpace(Vector3.new(x, p.Position.Y, z))
	local dx, dz = math.max(0, math.abs(o.X) - p.Size.X / 2), math.max(0, math.abs(o.Z) - p.Size.Z / 2)
	return math.sqrt(dx * dx + dz * dz)
end

-- What covers the ground in place of its own material, by column (numbered as in Hills.paint), and those materials'
-- colours: roads along the map's Road parts, in their material, and foundations and worn earth round its Home parts.
local function cover(map: Instance, x0: number, x1: number, z0: number, z1: number): ({ [number]: Enum.Material }, { [Enum.Material]: Color3 })
	local base = (map:FindFirstChild("Ground") :: BasePart).Material
	local at, colors = {}, { [SLAB] = SLAB_COLOR, [WORN] = WORN_COLOR }
	local roads, homes = {}, {}
	for _, p in map:GetDescendants() do
		if p:IsA("BasePart") and (p.Name == "Road" or p.Name == "Home") then
			table.insert(if p.Name == "Road" then roads else homes, p)
		end
	end
	local function lay(parts: { BasePart }, out: number, ragged: number, material: Enum.Material?)
		for _, p in parts do
			local m = material or p.Material
			if m == base then -- Terrain has one colour per material, so the road's would go on all the ground
				m = WORN
			end
			colors[m] = colors[m] or p.Color
			local reach = p.Size.Magnitude / 2 + out + ragged
			for i = math.max(x0, (p.Position.X - reach) // RES), math.min(x1 - 1, (p.Position.X + reach) // RES) do
				for k = math.max(z0, (p.Position.Z - reach) // RES), math.min(z1 - 1, (p.Position.Z + reach) // RES) do
					local x, z = (i + 0.5) * RES, (k + 0.5) * RES
					if away(p, x, z) <= out + math.clamp(math.noise(x / 13, z / 13) * 2, -1, 1) * ragged then
						at[(i - x0) * (z1 - z0) + k - z0 + 1] = m
					end
				end
			end
		end
	end
	lay(homes, WORN_OUT, RAGGED, WORN)
	lay(roads, ROAD_OUT, 0)
	lay(homes, SLAB_OUT, 0, SLAB)
	return at, colors
end

-- Paints a map's hills as Terrain, in its Ground's material and colour with its roads and the ground round its homes
-- drawn in (cover), in place of any there. Returns how far over
-- the hills its surface came out, in studs: on average, and the worst; and how many of the columns it checked couldn't be
-- measured. Yields.
function Hills.paint(map: Instance): (number, number, number)
	local height, ground = Hills.of(map), map:FindFirstChild("Ground") :: BasePart
	assert(height, "Hills: the map has none")
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(ground.Material, ground.Color)
	local low, high = ground.Position - ground.Size / 2, ground.Position + ground.Size / 2
	local x0, x1, z0, z1 = math.round(low.X / RES), math.round(high.X / RES), math.round(low.Z / RES), math.round(high.Z / RES)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	local nz0 = z1 - z0
	local columns = (x1 - x0) * nz0
	local covered, colors = cover(map, x0, x1, z0, z1)
	for m, color in colors do
		terrain:SetMaterialColor(m, color)
	end
	-- How far the Terrain's surface stands over the hills in column k (from 1); nil if there's none to hit.
	local function off(k: number): number?
		local x, z = (x0 + (k - 1) // nz0 + 0.5) * RES, (z0 + (k - 1) % nz0 + 0.5) * RES
		local hit = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), params)
		return if hit then hit.Position.Y - height(x, z) else nil
	end
	-- Calls got(k, off) for every `step`th column. Rays go through Terrain written this frame, so it waits for those that
	-- miss; returns how many still did when its patience ran out.
	local function measure(step: number, got: (number, number) -> ()): number
		local left = {}
		for k = 1, columns, step do
			table.insert(left, k)
		end
		local till = os.clock() + PATIENCE
		while true do
			while not off(left[1]) and os.clock() < till do
				task.wait()
			end
			local missed = {}
			for _, k in left do
				local d = off(k)
				if d then
					got(k, d)
				else
					table.insert(missed, k)
				end
			end
			left = missed
			if #left == 0 or os.clock() >= till then
				return #left
			end
			task.wait()
		end
	end
	-- Takes away the Terrain, and waits till rays no longer hit what was there (they'd measure the old hills).
	local function clear()
		terrain:Clear()
		local till = os.clock() + PATIENCE
		for k = 1, columns, 1021 do
			while off(k) and os.clock() < till do
				task.wait()
			end
		end
	end
	-- Roblox doesn't draw the surface just where a voxel's fill says, which buried whatever stands on the hills: so paint
	-- them, measure how far over it came out in each column, and paint again that much lower.
	local over = table.create(columns, 0)
	for pass = 1, PASSES do
		clear()
		for cx = x0, x1 - 1, CHUNK do
			for cz = z0, z1 - 1, CHUNK do
				local nx, nz = math.min(CHUNK, x1 - cx), math.min(CHUNK, z1 - cz)
				local tops, lo, hi = {}, math.huge, -math.huge
				for i = 1, nx do
					local row = table.create(nz, 0)
					for k = 1, nz do
						local y = height((cx + i - 0.5) * RES, (cz + k - 0.5) * RES) - over[(cx + i - 1 - x0) * nz0 + cz + k - z0]
						row[k], lo, hi = y, math.min(lo, y), math.max(hi, y)
					end
					tops[i] = row
				end
				local y0 = (lo - DEEP) // RES
				local ny = math.ceil(hi / RES) + 1 - y0
				local material, filled = table.create(nx), table.create(nx)
				for i = 1, nx do
					local ms, fs = table.create(ny), table.create(ny)
					for j = 1, ny do
						local m, f, foot = table.create(nz, Enum.Material.Air), table.create(nz, 0), (y0 + j - 1) * RES
						for k = 1, nz do
							local full = math.clamp((tops[i][k] - foot) / RES, 0, 1)
							if full > 0 then
								m[k], f[k] = covered[(cx + i - 1 - x0) * nz0 + cz + k - z0] or ground.Material, full
							end
						end
						ms[j], fs[j] = m, f
					end
					material[i], filled[i] = ms, fs
				end
				terrain:WriteVoxels(Region3.new(Vector3.new(cx, y0, cz) * RES, Vector3.new(cx + nx, y0 + ny, cz + nz) * RES), RES, material, filled)
			end
		end
		if pass < PASSES then
			measure(1, function(k, d)
				over[k] += d
			end)
		end
	end
	local sum, worst, n = 0, 0, 0
	local missed = measure(49, function(_, d)
		sum, worst, n = sum + d, math.max(worst, math.abs(d)), n + 1
	end)
	return sum / math.max(1, n), worst, missed
end

do -- self-check: a 3 by 2 grid, 10 studs a cell, round (100, 0)
	local h = Hills.read("10 3 2 #%##-#", Vector3.new(100, 5, 0)) -- 0 1 0 / 0 5 0
	assert(h(100, -5) == 6 and h(100, 5) == 10 and h(90, 5) == 5, "Hills: the grid's own points")
	local map = Instance.new("Model")
	local function part(name: string, at: Vector3, size: Vector3, material: Enum.Material)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Position, p.Material, p.Parent = name, size, at, material, map
	end
	part("Ground", Vector3.zero, Vector3.new(160, 2, 160), Enum.Material.Grass)
	part("Road", Vector3.new(-40, 0, 0), Vector3.new(8, 0.2, 100), Enum.Material.Cobblestone)
	part("Home", Vector3.new(42, 5, 2), Vector3.new(8, 10, 8), Enum.Material.Brick)
	local at = cover(map, -20, 20, -20, 20)
	local function on(x: number, z: number): Enum.Material? -- what covers world (x, z)
		return at[(x // RES + 20) * 40 + z // RES + 21]
	end
	assert(on(-42, 2) == Enum.Material.Cobblestone and not on(-42, 62) and not on(2, 2), "Hills: a road along its guide only")
	assert(on(42, 2) == SLAB and on(46, 2) == SLAB and on(50, 2) == WORN and not on(78, 2), "Hills: a foundation, then worn earth, then none")
	map:Destroy()
	assert(h(95, -5) == 5.5 and h(100, 0) == 8 and h(500, 500) == 5, "Hills: eased between them, the edge's height past it")
end

return Hills
