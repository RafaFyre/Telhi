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
local SLICE = 0.05 -- seconds of painting between frames
local DEEP = 8 -- studs of ground under the lowest of a chunk
-- The ground round homes: a stone foundation showing SLAB_OUT studs past their walls, then earth worn bare by feet, its
-- edge wandering RAGGED studs either way of WORN_OUT.
local SLAB, SLAB_COLOR, SLAB_OUT = Enum.Material.Limestone, Color3.fromRGB(158, 148, 132), 2
local WORN, WORN_COLOR, WORN_OUT, RAGGED = Enum.Material.Mud, Color3.fromRGB(150, 120, 86), 12, 5
local ROAD_OUT = 1 -- studs a road is widened each side, so the thinnest still joins up from voxel to voxel

-- The grand field uses the same half-stud encoding as Glasshollow. At 32 studs
-- per sample its 481 x 401 grid fits in one replicated Hills value.
function Hills.cinderveil(width: number, depth: number): string
	local cell = 32
	local nx, nz = width / cell + 1, depth / cell + 1
	assert(nx%1 == 0 and nz%1 == 0)
	return Hills.write(cell,nx,nz,function(x,z)
		local broad = math.noise(x/510,z/510,4.7)
		local rolls = math.noise(x/172,z/172,13.3)
		local detail = math.noise(x/85,z/85,8.2)
		local ridge = math.max(0,1-math.abs(math.abs(x)-width/5+90*broad)/360)
		local edge = math.clamp(math.min(width/2-math.abs(x),depth/2-math.abs(z))/320,0,1)
		return (19+22*broad+12*rolls+3*detail+13*ridge*ridge)*edge
	end)
end

-- The value for `height(x, z)`, studs over the Ground's top at (x, z) from its middle: 0 to 45.
function Hills.write(cell: number, nx: number, nz: number, height: (number, number) -> number): string
	local data = buffer.create(nx*nz)
	for j=0,nz-1 do
		for i=0,nx-1 do
			local y = height((i-(nx-1)/2)*cell,(j-(nz-1)/2)*cell)
			buffer.writeu8(data,j*nx+i,BYTE+math.clamp(math.round(y*2),0,90))
		end
	end
	return `{cell} {nx} {nz} ` .. buffer.tostring(data)
end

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

-- Grand fields are too large to repaint every voxel. Conform the shared height
-- grid to the finished Terrain once, before publishing it to Nav and Surfaces.
function Hills.fitTerrain(text, top, probe, checkpoint)
	local cell, nx, nz, start = text:match("^(%d+) (%d+) (%d+) ()")
	cell,nx,nz = tonumber(cell),tonumber(nx),tonumber(nz)
	local data = buffer.fromstring(text:sub(start))
	local sum, worst, count = 0,0,0
	local missing = {}
	local function fit(index)
		local x = (index%nx-(nx-1)/2)*cell
		local z = (index//nx-(nz-1)/2)*cell
		-- The outside edge of the last voxel can be empty.
		local hit = probe(top.X+math.clamp(x, -(nx-1)*cell/2+2,(nx-1)*cell/2-2),
			top.Z+math.clamp(z, -(nz-1)*cell/2+2,(nz-1)*cell/2-2))
		if not hit then return false end
		local y = hit-top.Y
		local offset = y-(buffer.readu8(data,index)-BYTE)/2
		sum += offset
		count += 1
		worst = math.max(worst,math.abs(offset))
		buffer.writeu8(data,index,math.clamp(BYTE+math.round(y*2),32,126))
		return true
	end
	for index=0,nx*nz-1 do
		if not fit(index) then table.insert(missing,index) end
		if index%512==511 then checkpoint() end
	end
	if #missing>0 then
		checkpoint(true)
		for i,index in missing do
			fit(index)
			if i%512==0 then checkpoint() end
		end
	end
	return text:sub(1,start-1)..buffer.tostring(data),sum/math.max(1,count),worst,nx*nz-count
end

-- Paints a map's hills as Terrain, in its Ground's material and colour with its roads and the ground round its homes
-- drawn in (cover), in place of any there. Returns how far over
-- the hills its surface came out, in studs: on average, and the worst; and how many of the columns it checked couldn't be
-- measured. Yields.
function Hills.paint(map: Instance, grand: boolean?): (number, number, number)
	local height, ground = Hills.of(map), map:FindFirstChild("Ground") :: BasePart
	assert(height, "Hills: the map has none")
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(ground.Material, ground.Color)
	local low, high = ground.Position - ground.Size / 2, ground.Position + ground.Size / 2
	if grand then
		local half = Vector3.new(map:GetAttribute("BattleWidth"),0,map:GetAttribute("BattleDepth"))/2
		low, high = ground.Position-half,ground.Position+half
	end
	local x0, x1, z0, z1 = math.round(low.X / RES), math.round(high.X / RES), math.round(low.Z / RES), math.round(high.Z / RES)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	local nz0 = z1 - z0
	local columns = (x1 - x0) * nz0
	local covered, colors = {}, {}
	if not grand then covered, colors = cover(map, x0, x1, z0, z1) end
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
			local deadline = os.clock() + SLICE
			for i, k in left do
				if i % 512 == 0 and os.clock() >= deadline then
					task.wait()
					deadline = os.clock() + SLICE
				end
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
	-- Avoid allocating a second field of 12 million corrections or measuring
	-- every voxel by ray for the grand field. Yield between batches of tiles.
	local over = if grand then {} else table.create(columns, 0)
	local slice = if grand then 0.008 else SLICE
	local deadline = os.clock()+slice
	for pass = 1, (if grand then 1 else PASSES) do
		if grand then terrain:Clear() else clear() end
		for cx = x0, x1 - 1, CHUNK do
			for cz = z0, z1 - 1, CHUNK do
				local nx, nz = math.min(CHUNK, x1 - cx), math.min(CHUNK, z1 - cz)
				local tops, lo, hi = {}, math.huge, -math.huge
				for i = 1, nx do
					local row = table.create(nz, 0)
					for k = 1, nz do
						local correction = if grand then 0 else over[(cx + i - 1 - x0) * nz0 + cz + k - z0]
						local y = height((cx + i - 0.5) * RES, (cz + k - 0.5) * RES) - correction
						row[k], lo, hi = y, math.min(lo, y), math.max(hi, y)
					end
					tops[i] = row
				end
				local y0 = (lo - DEEP) // RES
				local ny = math.ceil(hi / RES) + 1 - y0
				local material, filled = table.create(nx), table.create(nx)
				-- Most layers are all ground or all air: those share their rows, and only the surface's are worked out.
				local base, air = ground.Material, Enum.Material.Air
				local airs, empty, whole = table.create(nz, air), table.create(nz, 0), table.create(nz, 1)
				for i = 1, nx do
					local ms, fs = table.create(ny), table.create(ny)
					local row, solid, least, most = tops[i], table.create(nz, base), math.huge, -math.huge
					for k = 1, nz do
						solid[k] = covered[(cx + i - 1 - x0) * nz0 + cz + k - z0] or base
						least, most = math.min(least, row[k]), math.max(most, row[k])
					end
					for j = 1, ny do
						local foot = (y0 + j - 1) * RES
						if least >= foot + RES then
							ms[j], fs[j] = solid, whole
						elseif most <= foot then
							ms[j], fs[j] = airs, empty
						else
							local m, f = table.create(nz, air), table.create(nz, 0)
							for k = 1, nz do
								local full = math.clamp((row[k] - foot) / RES, 0, 1)
								if full > 0 then
									m[k], f[k] = solid[k], full
								end
							end
							ms[j], fs[j] = m, f
						end
					end
					material[i], filled[i] = ms, fs
				end
				terrain:WriteVoxels(Region3.new(Vector3.new(cx, y0, cz) * RES, Vector3.new(cx + nx, y0 + ny, cz + nz) * RES), RES, material, filled)
				if os.clock() >= deadline then
					task.wait()
					deadline = os.clock()+slice
				end
			end
		end
		if grand then
			task.wait()
			local grid = map:FindFirstChild("Hills") :: StringValue
			local top = ground.Position+Vector3.yAxis*(ground.Size.Y/2)
			local fitted,mean,worst,missed = Hills.fitTerrain(grid.Value,top,function(x,z)
				local hit = workspace:Raycast(Vector3.new(x,top.Y+80,z),Vector3.new(0,-112,0),params)
				return hit and hit.Position.Y
			end,function(force)
				if force or os.clock()>=deadline then
					task.wait()
					deadline=os.clock()+0.008
				end
			end)
			grid.Value = fitted
			if missed>0 then warn("Cinderveil: missing terrain samples",missed) end
			return mean,worst,missed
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
