-- Roads between every home clump, clump node, the stash and the hero spawn of a map: the shortest network that joins
-- them all plus a few loops, each road going round whatever solid stands in the way and running along roads already laid.
-- Roads are for looks: thin strips that don't collide, so Nav and Surfaces don't see them. On a map
-- with Hills they're only guides: Hills.luau draws the roads into the Terrain along them, and they're hidden in play.
local Roads = {}

Roads.ORDER = { "path", "road", "avenue" }
Roads.TYPES = {
	path = { width = 4, color = Color3.fromRGB(150, 120, 86), material = Enum.Material.Ground },
	road = { width = 8, color = Color3.fromRGB(140, 128, 112), material = Enum.Material.Cobblestone },
	avenue = { width = 14, color = Color3.fromRGB(165, 155, 140), material = Enum.Material.Pavement },
}

local CELL = 4
local MARGIN = 60 -- studs of grid past the outermost points
local SOLID, NODE, LAID = 20, 4, 0.6 -- what a stud costs through a solid, over a node's clump-to-be, and along a laid road (open ground: 1)
local LOOPS = 4 -- one extra road per this many points, where the way round is over DETOUR times the straight line
local DETOUR = 2.5
local NODE_RADIUS = { small = 16, medium = 30, large = 48, huge = 70 } -- about how far each home clump type reaches
local SKIP = { Ground = true, Baseplate = true, FoodStash = true, HeroSpawn = true, Pole = true, Leaf = true, Bloom = true }

-- A part's outline on the ground: centre, half sizes, and its X axis. Parts on their side get the box round them.
function Roads.footprint(cf: CFrame, size: Vector3)
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	if math.abs(u.Y) > 0.7 then
		local len = math.sqrt(l.X * l.X + l.Z * l.Z)
		return { x = cf.X, z = cf.Z, hx = size.X / 2, hz = size.Z / 2, c = -l.Z / len, s = l.X / len }
	end
	local ex = math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z
	local ez = math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z
	return { x = cf.X, z = cf.Z, hx = ex / 2, hz = ez / 2, c = 1, s = 0 }
end
-- How far (x, z) is from a footprint (0 inside).
function Roads.distance(f, x: number, z: number): number
	local dx, dz = x - f.x, z - f.z
	local a = math.max(0, math.abs(dx * f.c + dz * f.s) - f.hx)
	local b = math.max(0, math.abs(dz * f.c - dx * f.s) - f.hz)
	return math.sqrt(a * a + b * b)
end

-- What's on a map: points to join { x, z }, solids' footprints, and nodes { x, z, r } (r: the room their clump takes).
function Roads.scan(root: Instance)
	local points, solids, nodes = {}, {}, {}
	local function join(p: Vector3)
		for _, o in points do
			if (o.x - p.X) ^ 2 + (o.z - p.Z) ^ 2 < 12 * 12 then
				return
			end
		end
		table.insert(points, { x = p.X, z = p.Z })
	end
	for _, d in root:GetDescendants() do
		if d:IsA("Model") then
			if d:GetAttribute("Homes") then
				join(d:GetPivot().Position)
			end
		elseif d:IsA("BasePart") then
			if d.Name == "ClumpNode" then
				local r = NODE_RADIUS[d:GetAttribute("Type")]
				table.insert(nodes, { x = d.Position.X, z = d.Position.Z, r = r or 12 })
				if r then -- homes; a rock or flower node needs no road
					join(d.Position)
				end
			elseif d.Name == "FoodStash" or d.Name == "HeroSpawn" then
				join(d.Position)
			elseif d.CanCollide and not SKIP[d.Name] and d.Size.Y > 1 then
				table.insert(solids, Roads.footprint(d.CFrame, d.Size))
			end
		end
	end
	return points, solids, nodes
end

-- Pairs of points to join: Prim's shortest tree, then loops.
local function pairsToJoin(points): { { number } }
	local n = #points
	local function dist(a: number, b: number): number
		return math.sqrt((points[a].x - points[b].x) ^ 2 + (points[a].z - points[b].z) ^ 2)
	end
	local out, way = {}, {} -- way[a][b]: how far it is from a to b along the tree
	local joined = { 1 }
	way[1] = { [1] = 0 }
	while #joined < n do
		local from, to, best = 0, 0, math.huge
		for _, a in joined do
			for b = 1, n do
				if not way[b] and dist(a, b) < best then
					from, to, best = a, b, dist(a, b)
				end
			end
		end
		way[to] = { [to] = 0 }
		for _, a in joined do
			way[a][to] = way[a][from] + best
			way[to][a] = way[a][to]
		end
		table.insert(joined, to)
		table.insert(out, { from, to })
	end
	local extra = {}
	for a = 1, n do
		for b = a + 1, n do
			if way[a][b] > dist(a, b) * DETOUR then
				table.insert(extra, { a, b })
			end
		end
	end
	table.sort(extra, function(p, q)
		return dist(p[1], p[2]) < dist(q[1], q[2])
	end)
	for i = 1, math.min(#extra, n // LOOPS) do
		table.insert(out, extra[i])
	end
	return out
end

-- The roads' centre lines, each { x1, z1, x2, z2, ... }.
function Roads.plan(points, solids, nodes, width: number): { { number } }
	if #points < 2 then
		return {}
	end
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	for _, p in points do
		minX, maxX = math.min(minX, p.x), math.max(maxX, p.x)
		minZ, maxZ = math.min(minZ, p.z), math.max(maxZ, p.z)
	end
	local ox, oz = minX - MARGIN, minZ - MARGIN
	local W, H = math.ceil((maxX + MARGIN - ox) / CELL), math.ceil((maxZ + MARGIN - oz) / CELL)
	local cost, laid = table.create(W * H, 1), {} -- by cell, from 1
	local function cellAt(x: number, z: number): number
		return math.clamp((z - oz) // CELL, 0, H - 1) * W + math.clamp((x - ox) // CELL, 0, W - 1) + 1
	end
	local function centre(i: number): (number, number)
		return ox + ((i - 1) % W + 0.5) * CELL, oz + ((i - 1) // W + 0.5) * CELL
	end
	local function raise(f, pad: number, to: number)
		local reach = math.abs(f.hx) + math.abs(f.hz) + pad
		for gz = math.max(0, (f.z - reach - oz) // CELL), math.min(H - 1, (f.z + reach - oz) // CELL) do
			for gx = math.max(0, (f.x - reach - ox) // CELL), math.min(W - 1, (f.x + reach - ox) // CELL) do
				local i = gz * W + gx + 1
				if cost[i] < to and Roads.distance(f, centre(i)) <= pad then
					cost[i] = to
				end
			end
		end
	end
	for _, o in nodes do
		raise({ x = o.x, z = o.z, hx = 0, hz = 0, c = 1, s = 0 }, o.r, NODE)
	end
	for _, f in solids do
		raise(f, width / 2 + 1, SOLID)
	end

	-- A* from cell to cell; the cells from goal back to start.
	local function search(start: number, goal: number): { number }
		local tx, tz = (goal - 1) % W, (goal - 1) // W
		local g, parent, closed = { [start] = 0 }, {}, {}
		local heap, keys = { start }, { 0 }
		while true do -- the goal is always reached: nothing is shut, only dear
			local cur = heap[1]
			local n = #heap
			local last, lastKey = heap[n], keys[n]
			heap[n], keys[n] = nil, nil
			n -= 1
			if n > 0 then
				local i = 1
				while i * 2 <= n do
					local c = i * 2
					if c < n and keys[c + 1] < keys[c] then
						c += 1
					end
					if keys[c] >= lastKey then
						break
					end
					heap[i], keys[i] = heap[c], keys[c]
					i = c
				end
				heap[i], keys[i] = last, lastKey
			end
			if cur == goal then
				break
			end
			if not closed[cur] then
				closed[cur] = true
				local gx, gz = (cur - 1) % W, (cur - 1) // W
				for dz = -1, 1 do
					for dx = -1, 1 do
						local nx, nz = gx + dx, gz + dz
						local to = nz * W + nx + 1
						if (dx ~= 0 or dz ~= 0) and nx >= 0 and nz >= 0 and nx < W and nz < H and not closed[to] then
							local here, there = if laid[cur] then LAID else cost[cur], if laid[to] then LAID else cost[to]
							local ng = g[cur] + (here + there) / 2 * (if dx ~= 0 and dz ~= 0 then 1.4142 else 1)
							if not g[to] or ng < g[to] then
								g[to], parent[to] = ng, cur
								local key = ng + LAID * math.sqrt((nx - tx) ^ 2 + (nz - tz) ^ 2)
								local i = #heap + 1
								while i > 1 and keys[i // 2] > key do
									heap[i], keys[i] = heap[i // 2], keys[i // 2]
									i //= 2
								end
								heap[i], keys[i] = to, key
							end
						end
					end
				end
			end
		end
		local cells = { goal }
		while cells[#cells] ~= start do
			table.insert(cells, parent[cells[#cells]])
		end
		return cells
	end
	-- Calls fn(cell, studs) along the line between two cells' centres.
	local function walk(a: number, b: number, fn: (number, number) -> ())
		local ax, az = centre(a)
		local bx, bz = centre(b)
		local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		local steps = math.max(1, math.ceil(len / (CELL / 2)))
		for k = 0, steps - 1 do
			local t = (k + 0.5) / steps
			fn(cellAt(ax + (bx - ax) * t, az + (bz - az) * t), len / steps)
		end
	end
	local function price(a: number, b: number): number
		local sum = 0
		walk(a, b, function(i, studs)
			sum += cost[i] * studs
		end)
		return sum
	end

	local lines = {}
	-- Cells first..last of a path as one road, pulled straight wherever the straight line costs no more.
	local function lay(cells: { number }, first: number, last: number)
		local line, corners = {}, { cells[first] }
		local at = first
		while at < last do
			local to, along = at + 1, price(cells[at], cells[at + 1])
			while to < last do
				local further = along + price(cells[to], cells[to + 1])
				if price(cells[at], cells[to + 1]) > further * 1.02 then
					break
				end
				to, along = to + 1, further
			end
			table.insert(corners, cells[to])
			at = to
		end
		for k, c in corners do
			local x, z = centre(c)
			table.insert(line, x)
			table.insert(line, z)
			if k > 1 then
				walk(corners[k - 1], c, function(i)
					laid[i] = true
				end)
			end
		end
		table.insert(lines, line)
	end
	for _, pair in pairsToJoin(points) do
		local a, b = points[pair[1]], points[pair[2]]
		local cells = search(cellAt(a.x, a.z), cellAt(b.x, b.z))
		-- Only the stretches not on a road already, each from the road it leaves to the one it meets.
		local isLaid, from = {}, nil
		for k, c in cells do
			isLaid[k] = laid[c] == true
		end
		for k = 1, #cells do
			if not isLaid[k] and not from then
				from = math.max(1, k - 1)
			elseif isLaid[k] and from then
				lay(cells, from, k)
				from = nil
			end
		end
		if from and from < #cells then
			lay(cells, from, #cells)
		end
	end
	return lines
end

-- The planned lines as a Model of strips lying on the ground. height(x, z): the ground's height there.
function Roads.build(lines: { { number } }, kind: string, height: (number, number) -> number): Model
	local t = Roads.TYPES[kind]
	local model = Instance.new("Model")
	model.Name = "Roads"
	model:SetAttribute("Type", kind)
	local function part(cf: CFrame, size: Vector3): Part
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = "Road", true, false, false, false, false
		p.CFrame, p.Size, p.Color, p.Material = cf, size, t.color, t.material
		p.Parent = model
		return p
	end
	for i, line in lines do
		local lift = 0.02 + i % 8 * 0.012 -- crossing roads at their own heights, so they don't flicker
		local function at(x: number, z: number): Vector3
			return Vector3.new(x, height(x, z) + lift, z)
		end
		local function joint(p: Vector3)
			local disc = part(CFrame.new(p + Vector3.new(0, 0.004, 0)) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.2, t.width, t.width))
			disc.Shape = Enum.PartType.Cylinder
		end
		local function strip(a: Vector3, b: Vector3) -- halved until it follows the ground
			local len = (b - a).Magnitude
			local bends = len > 500
			for k = 1, if len > 8 then len // 4 - 1 else 0 do
				local p = a:Lerp(b, k * 4 / len)
				bends = bends or math.abs(at(p.X, p.Z).Y - p.Y) > 0.15
			end
			if bends then
				local mid = (a + b) / 2
				mid = at(mid.X, mid.Z)
				strip(a, mid)
				strip(mid, b)
			else
				part(CFrame.lookAt((a + b) / 2, b), Vector3.new(t.width, 0.2, len))
				joint(b)
			end
		end
		joint(at(line[1], line[2]))
		for k = 3, #line, 2 do
			strip(at(line[k - 2], line[k - 1]), at(line[k], line[k + 1]))
		end
	end
	return model
end

do -- self-check: a road from one side of a wall to the other goes round it, and a third point is joined on
	local wall = Roads.footprint(CFrame.new(0, 5, 0), Vector3.new(60, 10, 4))
	assert(Roads.distance(wall, 0, 1) == 0 and Roads.distance(wall, 33, 6) == 5, "distance to a footprint")
	local lines = Roads.plan({ { x = 0, z = -40 }, { x = 0, z = 40 }, { x = 80, z = 40 } }, { wall }, {}, 8)
	assert(#lines >= 2, "three points need two roads")
	for _, line in lines do
		for k = 3, #line, 2 do
			for t = 0, 1, 0.05 do
				local x, z = line[k - 2] + (line[k] - line[k - 2]) * t, line[k - 1] + (line[k + 1] - line[k - 1]) * t
				assert(Roads.distance(wall, x, z) > 2, "a road runs through the wall")
			end
		end
	end
end

return Roads
