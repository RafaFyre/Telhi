-- Heaps of the dead: where enough bugs fall close together they make a pile that troops and heroes climb and fight on,
-- until the battle is cleared (Bugs.clear). Bodies are counted by the nearest corner of a 6-stud grid (Surfaces.MOUND): one by
-- one, or for blocks and regiments fighting as numbers (Blocks.luau) a whole batch at once, along their front rank.
-- Every heap rises, wherever it is, unless Config.Corpses.limit is on: then only the MOST nearest to players do.
-- The heights go to every client as attributes of the map, "Mound_<tile>" each (Surfaces.raise), so bugs, bodies and effects all stand
-- on them, and one that grows sends only its own tile. Heroes walk on wedges made only round each of them (Shared/MoundFloor.luau).
-- They're too gentle to stop anyone, so Nav's grid stays as it is; but a high one stops shots, as a hill does (Surfaces.clear).
-- None of it is seen: the pile is the bodies, which each client lays (Corpses.luau), and this is only the top of them to stand on.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Nav = require(script.Parent.Nav)

local Mounds = {}

local CELL, F = Surfaces.MOUND, Config.Field
local FEW = 4 -- bodies (an ordinary bug's) that lie about a corner before it rises: twice as many cover the ground
local EACH = 4 -- more of them for every half stud after that: as much as they fill
local TOP = 10 -- half studs, the highest (Surfaces.raise reads one hex digit): as high as bodies lie on each other (Corpses.luau), so nobody wades in them
local WALL = 5 -- the highest by a wall: under a turret's barrels
local LOW = 6 -- the highest at a corner that's no peak. Every other one each way is a peak, and what falls on a low one past this rolls to it: so pyramids
local STEP = 4 -- half studs, the most a corner rises in one look: a hero over it stays on top
local MOST = 600 -- corners raised at once
local RATE = 1 -- seconds between two looks
local RINGS = 30 -- corners each way round a player that are looked at: 180 studs
local GROWN = 60 -- most corners changed a look: the rest wait for the next
local NEARER = 40 -- studs nearer to a player a heap must be to take another's place
local HIGH = 5000 -- as Bugs.HIGH: a player up there is on the mega map

local bodies = {} :: { [number]: any } -- corner -> { i, j, n (bodies), h (half studs, as raised), key, open }
local looked, turn, shown = 0, 0, 0 -- shown: the corners raised
local risen = 0 -- goes up when a corner has bodies enough to rise further
local grown, waits = {} :: { any }, {} :: { [any]: boolean } -- with no limit: the corners that are to rise further, the longest waiting first
local seen = setmetatable({}, { __mode = "k" }) :: any -- player -> `risen` and the corner they were at when there was nothing to do round them
local up = {} :: { [number]: number } -- the corners raised now -> half studs
local tiles = {} :: { [number]: boolean } -- those with an attribute (Surfaces.tile)

-- How high the ground can rise at corner (i, j), in half studs: TOP, or WALL by a wall or building. False off the map, at the stash, or by a wall
-- so thin that the pile would come out behind it.
local function open(i: number, j: number): number | boolean
	local map, g = workspace:FindFirstChild("Map"), Surfaces.list[1]
	if not (map and g and g.kind == Surfaces.GROUND) then
		return false
	end
	local stash = map:FindFirstChild("FoodStash")
	local walled = false
	for x = (i - 1) * CELL, (i + 1) * CELL, CELL / 4 do
		for z = (j - 1) * CELL, (j + 1) * CELL, CELL / 4 do
			local l = g.cf:PointToObjectSpace(Vector3.new(x, g.cf.Y, z))
			if l.X < 0 or l.Z < 0 or l.X > g.w or l.Z > g.d then
				return false
			elseif stash and math.abs(x - stash.Position.X) < stash.Size.X / 2 + 2 and math.abs(z - stash.Position.Z) < stash.Size.Z / 2 + 2 then
				return false
			end
			walled = walled or Nav.blocked(x, z)
		end
	end
	if not walled then
		return TOP
	end
	for _, way in { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } } do
		local first, last = nil, nil -- the furthest open spots each way of a wall between them
		local wall = false
		for s = -CELL, CELL, CELL / 4 do
			if Nav.blocked(i * CELL + way[1] * s, j * CELL + way[2] * s) then
				wall = first ~= nil
			elseif wall then
				last = s
			else
				first = s
			end
		end
		if last then
			return false
		end
	end
	return WALL
end

local function heightOf(c): number
	return math.clamp((c.n - FEW) // EACH, 0, math.min(c.open or TOP, if c.i % 2 == 0 and c.j % 2 == 0 then TOP else LOW))
end

-- Raises c towards that. False if there's more to come.
local function lift(c): boolean
	local to = heightOf(c)
	c.h = math.min(to, c.h + STEP)
	up[c.key] = c.h
	return c.h == to
end

-- `n` ordinary bugs' worth of bodies fell at world (x, z).
local function count(x: number, z: number, n: number)
	local i, j = math.round(x / CELL), math.round(z / CELL)
	local key = Surfaces.corner(i, j)
	local c = bodies[key]
	if c and heightOf(c) == LOW and c.open == nil then
		c.open = open(i, j)
	end
	if c and heightOf(c) == LOW and c.open == TOP then -- (not from beside a wall)
		i, j = math.round(x / CELL / 2) * 2, math.round(z / CELL / 2) * 2
		key = Surfaces.corner(i, j)
		c = bodies[key]
	end
	if not c then
		c = { i = i, j = j, n = 0, h = 0, key = key }
		bodies[key] = c
	end
	local was = heightOf(c)
	c.n += n
	if heightOf(c) > was then
		risen += 1
		if not Config.Corpses.limit and not waits[c] then
			waits[c] = true
			table.insert(grown, c)
		end
	end
end

local function leaves(stats): number? -- how many ordinary bodies one of these leaves
	return if stats.girth or stats.static then nil else math.clamp(stats.mass / 2, 0.5, 8) -- (an ant's mass is 2)
end

-- `n` of a block or regiment's numbers died: a few drops along its front rank, however many they were.
function Mounds.fallen(side, n: number)
	local first = side.members[1]
	local size = first and leaves(first.stats)
	if n <= 0 or not size or (side.s or 0) ~= 0 or Surfaces.aloft then -- (no piles on the mega map: they're made for the battle map's own ground)
		return
	end
	local x1, z1, x2, z2 = side.x1, side.z1, side.x2, side.z2
	if not x1 then
		local half = math.min(side.files or F.files, #side.members) * F.spacing / 2
		x1, z1, x2, z2 = side.cx - side.fz * half, side.cz + side.fx * half, side.cx + side.fz * half, side.cz - side.fx * half
	end
	local drops = math.clamp(math.min(n // 4, math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) // CELL), 1, 16)
	for d = 1, drops do
		local t = (d - math.random()) / drops
		count(x1 + (x2 - x1) * t, z1 + (z2 - z1) * t, n * size / drops)
	end
end

-- A bug `b` died at `pos`.
function Mounds.add(b, pos: Vector3)
	local drill = Surfaces.drillOrigin
	local size = leaves(b.stats)
	if size and (b.s or 0) == 0 and not Surfaces.aloft and not (drill and (pos - drill).Magnitude < 600) then -- (not on a roof or wall)
		count(pos.X, pos.Z, size)
	end
end

-- How far, squared, corner c is from the nearest of the players.
local function away(c, eyes: { Vector3 }): number
	local best = math.huge
	for _, p in eyes do
		best = math.min(best, (c.i * CELL - p.X) ^ 2 + (c.j * CELL - p.Z) ^ 2)
	end
	return best
end

-- Raises the corners that have waited longest: gives those that changed.
local function longest(): { any }
	local changed, more = {}, {}
	for _, c in grown do
		if #changed == GROWN then
			break
		end
		waits[c] = nil
		if c.open == nil then
			c.open = open(c.i, c.j)
		end
		if c.open and not lift(c) then
			table.insert(more, c)
		end
		table.insert(changed, c)
	end
	table.move(grown, #changed + 1, #grown + #changed, 1) -- (and nil after them)
	for _, c in more do
		waits[c] = true
		table.insert(grown, c)
	end
	return changed
end

-- Raises those nearest to players, in place of the furthest once there are MOST: gives those that changed.
local function nearest(): { any }
	local eyes, who = {}, {}
	for _, plr in Players:GetPlayers() do
		local root = plr.Character and plr.Character.PrimaryPart
		if root and root.Position.Y < HIGH then
			table.insert(eyes, root.Position)
			table.insert(who, plr)
		end
	end
	local changed = {}
	-- c rises; once there are MOST, in place of the one furthest from everybody, if c is well nearer. False if it can't.
	local function rise(c): boolean
		if c.open == nil then
			c.open = open(c.i, c.j)
		end
		if not c.open then
			return true
		elseif c.h == 0 and shown >= MOST then
			local last, far = nil, math.sqrt(away(c, eyes)) + NEARER
			for key in up do
				local o = bodies[key]
				local d = math.sqrt(away(o, eyes))
				if d > far then
					last, far = o, d
				end
			end
			if not last then
				return false
			end
			last.h, up[last.key] = 0, nil
			table.insert(changed, last)
		elseif c.h == 0 then
			shown += 1
		end
		if not lift(c) then
			risen += 1 -- (looked at again)
		end
		table.insert(changed, c)
		return true
	end
	-- A few of the players a look, by turns; round each, ring by ring, the nearest first.
	for _ = 1, math.ceil(#eyes / 8) do
		turn += 1
		local p, plr = eyes[turn % #eyes + 1], who[turn % #eyes + 1]
		local pi, pj = math.round(p.X / CELL), math.round(p.Z / CELL)
		local last = seen[plr]
		if last and last.risen == risen and last.at == Surfaces.corner(pi, pj) then
			continue
		end
		local full = false
		for r = 0, RINGS do
			for i = pi - r, pi + r do
				for j = pj - r, pj + r, if math.abs(i - pi) == r then 1 else 2 * r do
					local c = bodies[Surfaces.corner(i, j)]
					if c and heightOf(c) > c.h and not full and #changed < GROWN then
						full = not rise(c)
					end
				end
			end
			if full or #changed >= GROWN then
				break
			end
		end
		seen[plr] = if full or #changed >= GROWN then nil else { risen = risen, at = Surfaces.corner(pi, pj) }
	end
	return changed
end

function Mounds.step(now: number)
	if now - looked < RATE or not next(bodies) then
		return
	end
	looked = now
	local map = workspace:FindFirstChild("Map")
	if not map then
		return
	end
	local changed = if Config.Corpses.limit then nearest() else longest()
	if #changed == 0 then
		return
	end
	local only, texts = {}, {}
	for _, c in changed do
		only[Surfaces.tile(c.key)] = true
	end
	for tile in only do
		local here = {}
		for k in Surfaces.tileCorners(tile) do
			here[k] = up[k]
		end
		local text = Surfaces.mounds(here)
		table.insert(texts, text)
		tiles[tile] = true
		map:SetAttribute(`Mound_{tile}`, text)
	end
	Surfaces.raise(table.concat(texts, ";"), only)
end

function Mounds.clear()
	table.clear(bodies)
	table.clear(seen)
	table.clear(grown)
	table.clear(waits)
	shown = 0
	table.clear(up)
	Surfaces.raise("")
	local map = workspace:FindFirstChild("Map")
	if map then
		for tile in tiles do
			map:SetAttribute(`Mound_{tile}`, nil)
		end
	end
	table.clear(tiles)
end

return Mounds
