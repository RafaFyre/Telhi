-- Generals' tactics on surfaces (docs/mobility-plan.md step 8), once a second, after each general's own orders:
--   rooftop shooters: a block of climbing shooters takes the nearest free roof near where its general put it and
--     holds it, shooting down with the high-ground reach (Bugs.step, Blocks),
--   shields to the alley: during a siege objective the stash's General sends its shield blocks to the narrowest
--     point on the ground way from the nearest enemy block to the objective, facing that enemy,
--   up the wires: the attacking army nearest the objective sends a few queued melee blocks onto the roof of the clump
--     next to it (Routes.route takes the wires when they're the quick way up).
-- A block sent onto a roof has `ts` (Bugs.luau); one these tactics no longer want there has it cleared, and its
-- general's next order takes it back to the ground.
-- shortcut: roofs are found by a walk over every big enough roof (a few hundred on a full map), per shooter block.
-- Bucket them if Field.think shows in the profiler.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Bugs = require(script.Parent.Bugs)
local Nav = require(script.Parent.Nav)

local F = Config.Field
local ALLY = Config.AllyFaction
local ROOF_NEAR = 30 -- studs from where a shooter block would stand that it takes a roof
local ROOF_KEEP = 45 -- studs it may drift from it before it gives the roof up
local ROOF_MIN = 6 -- studs a side a roof needs to hold a block
local ROOF_HIGH = 4 -- studs over the ground a roof must stand to be high ground
local OBJ_ROOF = 40 -- studs from an objective a clump's roof counts as next to it
local PUSH = 2 -- blocks an army sends up onto it
local ALLEY_SEARCH = 80 -- studs out from the objective an alley is looked for
local ALLEY_MAX = 24 -- studs: a gap this narrow or narrower is an alley
local SIDE = 20 -- studs looked out to each side for the alley's walls

local Tactics = {}

local roofs, roofsOf = {}, nil
-- Roofs big and high enough to hold a block: { s, c (its centre, world) }, made again when the map is.
local function roofList()
	if roofsOf ~= Surfaces.list then
		roofsOf, roofs = Surfaces.list, {}
		local g = Surfaces.list[1]
		local gy = if g and g.kind == Surfaces.GROUND then g.cf.Y else 0
		for _, s in Surfaces.list do
			if s.kind == Surfaces.ROOF and s.w >= ROOF_MIN and s.d >= ROOF_MIN and Surfaces.at(s, s.w / 2, s.d / 2) == 0 then
				local c = s.cf:PointToWorldSpace(Vector3.new(s.w / 2, 0, s.d / 2))
				if c.Y - gy >= ROOF_HIGH then
					table.insert(roofs, { s = s, c = c })
				end
			end
		end
	end
	return roofs
end

local function flat2(a: Vector3, x: number, z: number): number
	return (a.X - x) ^ 2 + (a.Z - z) ^ 2
end

-- The roof nearest (x, z) within r that no one in `taken` holds.
local function nearestRoof(x: number, z: number, r: number, taken)
	local best, bestD2 = nil, r * r
	for _, roof in roofList() do
		local d2 = flat2(roof.c, x, z)
		if d2 < bestD2 and not taken[roof.s.id] then
			best, bestD2 = roof, d2
		end
	end
	return best
end

-- Sends k onto roof (its centre, or `off` studs along its long side from it), facing world (fx, fz).
local function onto(k, roof, off: number, fx: number?, fz: number?)
	local s = roof.s
	local along = if s.w >= s.d then s.cf.XVector else s.cf.ZVector
	local p = roof.c + along * off
	k.ts, k.tx, k.tz = s.id, p.X, p.Z
	if fx then
		k.fx, k.fz = fx, fz
	end
end

-- Shooter blocks (k.ranged, all climbers): onto the nearest free roof by where their general put them (k.tx, k.tz),
-- keeping the one they hold while it's still near. Others lose any roof. taken: roof id -> true, shared this pass.
local function rooftops(blocks, taken)
	for _, k in blocks do
		if k.gone or k.retreat or k.forming or not (k.ranged and k.climbs) then
			continue
		end
		local held = k.ts and Surfaces.list[k.ts]
		local keep = nil
		if held and not taken[k.ts] then
			for _, roof in roofList() do
				if roof.s == held and flat2(roof.c, k.tx, k.tz) < ROOF_KEEP * ROOF_KEEP then
					keep = roof
				end
			end
		end
		local roof = keep or nearestRoof(k.tx, k.tz, ROOF_NEAR, taken)
		if roof then
			taken[roof.s.id] = true
			onto(k, roof, 0)
		else
			k.ts = nil
		end
	end
end

-- The roof by the objective, if any: the nearest within OBJ_ROOF.
local function objectiveRoof(obj: Vector3)
	local best, bestD2 = nil, OBJ_ROOF * OBJ_ROOF
	for _, roof in roofList() do
		local d2 = flat2(roof.c, obj.X, obj.Z)
		if d2 < bestD2 then
			best, bestD2 = roof, d2
		end
	end
	return best
end

-- An attacking army's tactics after its general's orders (Field.luau): its shooters onto roofs, and while there's
-- an objective, PUSH of its climbing queued melee blocks up onto the clump by it. Every other block keeps the ground.
function Tactics.army(army, pushers: boolean)
	local taken = {}
	local shooters, queued = {}, {}
	for _, file in army.files do
		if file.front then
			file.front.ts = nil -- the line fights on the ground
		end
		table.move(file.shooters, 1, #file.shooters, #shooters + 1, shooters)
		table.move(file.queue, 1, #file.queue, #queued + 1, queued)
	end
	rooftops(shooters, taken)
	local obj = Bugs.objective
	local roof = pushers and obj and objectiveRoof(obj)
	local sent = 0
	if roof then
		table.sort(queued, function(a, b)
			return (a.cx - obj.X) ^ 2 + (a.cz - obj.Z) ^ 2 < (b.cx - obj.X) ^ 2 + (b.cz - obj.Z) ^ 2
		end)
	end
	for _, k in queued do
		if roof and sent < PUSH and k.climbs and not k.retreat and not k.ranged then
			sent += 1
			local to = obj - roof.c
			local len = math.sqrt(to.X * to.X + to.Z * to.Z)
			onto(k, roof, (sent - (PUSH + 1) / 2) * F.spacing * 2, if len > 0.1 then to.X / len else nil, if len > 0.1 then to.Z / len else nil)
		else
			k.ts = nil
		end
	end
end

-- Which attacking army pushes for the objective: the one whose line is nearest it (nil with no objective).
function Tactics.pusher(armies)
	local obj = Bugs.objective
	if not obj then
		return nil
	end
	local best, bestD2 = nil, math.huge
	for _, army in armies do
		if army.faction ~= ALLY and not army.routed then
			for _, file in army.files do
				local k = file.front
				if k and not k.gone then
					local d2 = (k.cx - obj.X) ^ 2 + (k.cz - obj.Z) ^ 2
					if d2 < bestD2 then
						best, bestD2 = army, d2
					end
				end
			end
		end
	end
	return best
end

-- Open studs from (x, z) along (dx, dz) before a wall, up to SIDE.
local function openRun(x: number, z: number, dx: number, dz: number): number
	for d = 2, SIDE, 2 do
		if Nav.blocked(x + dx * d, z + dz * d) then
			return d - 2
		end
	end
	return SIDE
end

-- The alley on the ground way from (fx, fz) to the objective: the narrowest point within ALLEY_SEARCH of the
-- objective where the open ground across the way is ALLEY_MAX or less. Returns its middle and the way toward the
-- enemy (unit x, z), or nil (no alley, or no path this tick).
local alleyCache = nil -- { obj, key, at, x, z, dx, dz } (a path is an A*: kept for a few seconds)
function Tactics.alley(obj: Vector3, ex: number, ez: number): (Vector3?, number?, number?)
	local key = (ex // 40) * 100003 + ez // 40
	local now = os.clock()
	local c = alleyCache
	if c and c.obj == obj and c.key == key and now - c.at < 5 then
		return c.p, c.dx, c.dz
	end
	local ox, oz = Nav.free(obj.X, obj.Z)
	local path = Nav.path(ox, oz, ex, ez)
	if not path then
		return nil, nil, nil -- no way, or out of A* budget this tick: the next think tries again
	end
	local bestW, bp, bdx, bdz = ALLEY_MAX + 0.01, nil, nil, nil
	local x, z, walked = ox, oz, 0
	for i = 1, #path, 2 do
		local nx, nz = path[i], path[i + 1]
		local sx, sz = nx - x, nz - z
		local len = math.sqrt(sx * sx + sz * sz)
		if len > 0.01 then
			local dx, dz = sx / len, sz / len
			for t = 0, len, 4 do
				if walked + t > ALLEY_SEARCH then
					break
				end
				local px, pz = x + dx * t, z + dz * t
				local left, right = openRun(px, pz, -dz, dx), openRun(px, pz, dz, -dx)
				local w = left + right
				if w < bestW and left < SIDE and right < SIDE then
					local mid = (left - right) / 2 -- to the middle of the gap
					bestW, bp, bdx, bdz = w, Vector3.new(px - dz * mid, 0, pz + dx * mid), dx, dz
				end
			end
			walked += len
		end
		if walked > ALLEY_SEARCH then
			break
		end
		x, z = nx, nz
	end
	alleyCache = { obj = obj, key = key, at = now, p = bp, dx = bdx, dz = bdz }
	return bp, bdx, bdz
end

-- The stash's General after its orders (General.luau): its shooter blocks onto roofs near where it put them, and
-- while there's an objective, its shield blocks to the alley that leads to it from the nearest enemy block.
function Tactics.general(blocks)
	rooftops(blocks, {})
	local obj = Bugs.objective
	local shields = {}
	for _, k in blocks do
		if k.shield and not k.gone then
			table.insert(shields, k)
		end
	end
	if not obj or #shields == 0 then
		return
	end
	local enemy, bestD2 = nil, math.huge
	for _, k in Bugs.blocks do
		if k.faction ~= ALLY and not k.gone and #k.members > 0 then
			local d2 = (k.cx - obj.X) ^ 2 + (k.cz - obj.Z) ^ 2
			if d2 < bestD2 then
				enemy, bestD2 = k, d2
			end
		end
	end
	if not enemy then
		return
	end
	local p, dx, dz = Tactics.alley(obj, enemy.cx, enemy.cz)
	if not p then
		return
	end
	for i, k in shields do
		local back = (i - 1) * F.lineGap
		k.ts, k.tx, k.tz, k.fx, k.fz = nil, p.X - dx * back, p.Z - dz * back, dx, dz
	end
end

-- Self-check: two walls with a 12-stud gap between them, the objective on one side and the enemy on the other: the
-- alley is the gap. A 10-stud-high roof by the objective is the one blocks push onto.
do
	Nav.build({
		{ cf = CFrame.new(-26, 4, 0), size = Vector3.new(40, 8, 4) },
		{ cf = CFrame.new(26, 4, 0), size = Vector3.new(40, 8, 4) },
	}, -60, -60, 60, 60, nil)
	local p, dx, dz = Tactics.alley(Vector3.new(0, 0, -30), 0, 40)
	assert(p and math.abs(p.Z) < 4 and math.abs(p.X) < 3 and dz > 0.9, ("the alley is the gap between the walls (%s)"):format(tostring(p)))
	alleyCache = nil
	Nav.reset()
	local saved = Surfaces.list
	Surfaces.build({ { cf = CFrame.new(10, 5, 0), size = Vector3.new(8, 10, 8) } }, { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(80, 1, 80) }, true, nil)
	local roof = objectiveRoof(Vector3.new(0, 0, 0))
	assert(roof and roof.s.kind == Surfaces.ROOF and math.abs(roof.c.Y - 10) < 0.01, "the clump's roof by the objective")
	assert(nearestRoof(10, 0, ROOF_NEAR, { [roof.s.id] = true }) == nil, "a held roof isn't free")
	Surfaces.list = saved
end

return Tactics
