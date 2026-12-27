-- Generals' tactics on surfaces (docs/mobility-plan.md step 8), once a second, after each general's own orders:
--   rooftop shooters: a block of climbing shooters takes the nearest free roof near where its general put it (the
--     General's guards man the fortress's ramparts from anywhere in their ring; never a roof with a turret on it) and
--     holds it, shooting down with the high-ground reach (Bugs.step, Blocks),
--   shields to the alley: during an Onslaught objective the stash's General sends its shield blocks to the narrowest
--     point on the ground way from the nearest enemy block to the objective, facing that enemy,
--   up the wires: the attacking army nearest the objective sends a few queued melee blocks onto the roof of the clump
--     next to it (Routes.route takes the wires when they're the quick way up),
--   sorties: flanking blocks go round the enemy's line and fall on its shooters from behind: from far off they fly round, land
--     LAND studs away at least, and march in; bombing blocks fly back and forth over the enemy.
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
local FORT_NEAR = 150 -- both, for a rampart of the fortress and a block guarding it (k.guard, General.luau)
local ROOF_TOP = 30 -- studs over the ground: a shooter higher than this can't reach it (Config range x 1.5)
local LEDGE = 20 -- studs: a roof this long with something standing on its middle still has ledges worth holding
local ROOF_MIN = 6 -- studs a side a roof needs to hold a block
local ROOF_HIGH = 4 -- studs over the ground a roof must stand to be high ground
local WALL_DEEP, WALL_LONG = 50, 100 -- studs: the flat of a perimeter wall that holds a whole block: its ten ranks, its twenty files
local OBJ_ROOF = 40 -- studs from an objective a clump's roof counts as next to it
local PUSH = 2 -- blocks an army sends up onto it
local ALLEY_SEARCH = 80 -- studs out from the objective an alley is looked for
local ALLEY_MAX = 24 -- studs: a gap this narrow or narrower is an alley
local SIDE = 20 -- studs looked out to each side for the alley's walls

local WIDE = 50 -- studs out to the side a flanking block goes round its enemy at
local PASS = 40 -- studs past its enemy a bombing block flies before it turns
local HOME_SORTIE = 150 -- studs from them the General's bombers go for an enemy
local LEAD = 70 -- studs short of LAND a flying flanker comes down: its enemy closes in on it meanwhile, between two thinks
local RING = 40 -- studs further out than that it flies round

local Tactics = {}
Tactics.LAND = 250 -- studs from the enemy it's after that a flanking block lands, at least
Tactics.FLANK = 600 -- studs from a flanking block that it goes for an enemy
local DOWN = Tactics.LAND + LEAD

local roofs, roofsOf = {}, nil
local function within(r, c: Vector3): boolean
	return r ~= nil and c.X >= r.x0 and c.X <= r.x1 and c.Z >= r.z0 and c.Z <= r.z1
end

-- The foot of the ramp nearest roof s, over the roofs joined to it; nil if there's none.
local function rampFoot(s): Vector3?
	local queue, seen = { s }, { [s.id] = true }
	local i = 1
	while queue[i] do
		local t = queue[i]
		i += 1
		for _, l in t.links do
			local to = Surfaces.list[l[5]]
			if to.kind == Surfaces.GROUND and t.cf.UpVector.Y < 0.99 then
				return t.cf:PointToWorldSpace(Vector3.new((l[1] + l[3]) / 2, 0, (l[2] + l[4]) / 2))
			elseif to.kind == Surfaces.ROOF and not seen[to.id] then
				seen[to.id] = true
				table.insert(queue, to)
			end
		end
	end
	return nil
end

-- Roofs big and high enough to hold a block: { s, c (where the block stands, world), key, high, fort }, made again when
-- the map is. A big roof built on in the middle (the fortress's tiers) counts once for each side with an open ledge.
local function roofList()
	if roofsOf ~= Surfaces.list then
		roofsOf, roofs = Surfaces.list, {}
		local fort, walls = Bugs.fort, Bugs.walls
		local function add(s, side: number, u: number, v: number)
			local c = s.cf:PointToWorldSpace(Vector3.new(u, 0, v))
			local gy = Surfaces.ground(c.X, c.Z)
			if c.Y - gy >= ROOF_HIGH then
				table.insert(roofs, {
					s = s, c = c, key = s.id * 8 + side, high = c.Y - gy,
					fort = within(fort, c),
				})
			end
		end
		local function ledge(s, u: number, v: number): boolean -- ROOF_MIN square of open roof round (u, v)
			for du = -2, 2, 2 do
				for dv = -2, 2, 2 do
					if Surfaces.at(s, u + du, v + dv) ~= 0 then
						return false
					end
				end
			end
			return true
		end
		for _, s in Surfaces.list do
			if s.kind == Surfaces.ROOF and s.w >= ROOF_MIN and s.d >= ROOF_MIN and not s.turret then
				local c = s.cf:PointToWorldSpace(Vector3.new(s.w / 2, 0, s.d / 2))
				local foot = if within(walls, c) and not within(fort, c) then rampFoot(s) else nil
				if foot then -- the perimeter walls: a block on each segment's flat, none on their corners, gates and ramps
					if math.min(s.w, s.d) >= WALL_DEEP and math.max(s.w, s.d) >= WALL_LONG then
						add(s, 0, s.w / 2, s.d / 2)
						local out = if s.w < s.d then s.cf.XVector else s.cf.ZVector
						local mid = Vector3.new((walls.x0 + walls.x1) / 2, c.Y, (walls.z0 + walls.z1) / 2)
						local roof = roofs[#roofs]
						roof.fort, roof.foot, roof.out = true, foot, if out:Dot(c - mid) < 0 then -out else out
					end
				elseif Surfaces.at(s, s.w / 2, s.d / 2) == 0 then
					add(s, 0, s.w / 2, s.d / 2)
				elseif math.max(s.w, s.d) >= LEDGE then
					local e = ROOF_MIN / 2
					for side, p in { { s.w / 2, e }, { s.w / 2, s.d - e }, { e, s.d / 2 }, { s.w - e, s.d / 2 } } do
						if ledge(s, p[1], p[2]) then
							add(s, side, p[1], p[2])
						end
					end
				end
			end
		end
	end
	return roofs
end

local function flat2(a: Vector3, x: number, z: number): number
	return (a.X - x) ^ 2 + (a.Z - z) ^ 2
end

-- The roof nearest (x, z) within r (a rampart, for a `guard`, within FORT_NEAR) that shooters can fire from and no one in
-- `taken` holds.
local function nearestRoof(x: number, z: number, r: number, taken, guard: boolean?)
	local best, bestD2 = nil, math.huge
	for _, roof in roofList() do
		local d2 = flat2(roof.c, x, z)
		local reach = if guard and roof.fort then FORT_NEAR else r
		if d2 < reach * reach and roof.high <= ROOF_TOP and not taken[roof.key] then
			d2 *= if guard and roof.foot then 0.1 else 1 -- guards man the perimeter walls first
			if d2 < bestD2 then
				best, bestD2 = roof, d2
			end
		end
	end
	return best
end

-- Sends k onto roof (its centre, or `off` studs along its long side from it), facing world (fx, fz).
local function onto(k, roof, off: number, fx: number?, fz: number?)
	local s = roof.s
	local along = if s.w >= s.d then s.cf.XVector else s.cf.ZVector
	local p = roof.c + along * off
	k.foot = nil
	if roof.foot and k.guard then -- up its ramp, to stand in the middle of the flat looking out
		p += roof.out * (F.size / F.files - 1) / 2 * F.spacing
		k.foot, fx, fz = roof.foot, roof.out.X, roof.out.Z
	end
	k.ts, k.tx, k.tz, k.roof = s.id, p.X, p.Z, roof.key
	if fx then
		k.fx, k.fz = fx, fz
	end
end

-- Shooter blocks (k.ranged, all climbers): onto the nearest free roof by where their general put them (k.tx, k.tz),
-- keeping the one they hold while it's still near. Others lose any roof. taken: roof key -> true, shared this pass.
local function rooftops(blocks, taken)
	local order = {} -- snipers pick first
	for _, sniper in { true, false } do
		for _, k in blocks do
			if (k.line == "sniper") == sniper then
				table.insert(order, k)
			end
		end
	end
	for _, k in order do
		if k.gone or k.retreat or k.forming or not (k.ranged and k.climbs) then
			continue
		end
		local keep = nil
		if k.ts and not taken[k.roof] then
			for _, roof in roofList() do
				local far = if k.guard and roof.fort then FORT_NEAR else ROOF_KEEP
				if roof.key == k.roof and flat2(roof.c, k.tx, k.tz) < far * far then
					keep = roof
				end
			end
		end
		local roof = keep or nearestRoof(k.tx, k.tz, ROOF_NEAR, taken, k.guard)
		if roof then
			taken[roof.key] = true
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
			if (a.line == "shock") ~= (b.line == "shock") then
				return a.line == "shock" -- shocktroops up first
			end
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

-- A flanking or bombing block's own orders, over its general's: after the enemy block nearest it within `range` studs
-- (a flanking one: within Tactics.FLANK). k.leap: a flanking one's wings are out (Bugs.step).
-- Returns whether it has any (not for other blocks, nor with no enemy in range).
function Tactics.sortie(k, range: number): boolean
	local flank = k.line == "flank"
	k.leap = false
	if not (flank or k.line == "bomber") or k.gone or k.retreat or k.forming then
		return false
	end
	if flank then
		range = Tactics.FLANK
	end
	local foe, best = nil, range * range
	local nearby = if Bugs.spatial then Bugs.spatial.query(k.cx,k.cz,range*2,{}) else Bugs.blocks
	for _, e in nearby do
		if e.faction ~= k.faction and not e.gone and not e.retreat and #e.members > 0 then
			local d2 = (e.cx - k.cx) ^ 2 + (e.cz - k.cz) ^ 2
			if flank and not e.ranged then
				d2 *= 4 -- shooters first
			end
			if e == k.quarry then
				d2 *= 0.25 -- it finishes what it began
			end
			if d2 < best or (d2 == best and foe and Bugs.spatial and e.gridSerial < foe.gridSerial) then
				foe, best = e, d2
			end
		end
	end
	if foe ~= k.quarry then
		k.quarry, k.run, k.behind = foe, nil, false
	end
	if not foe then
		return false
	end
	k.target, k.foe, k.heroT = foe, nil, nil
	if Bugs.spatial then Bugs.spatial.engage(k,foe) end
	local ox, oz = foe.cx - k.cx, foe.cz - k.cz
	local d = math.sqrt(ox * ox + oz * oz)
	if not flank then
		-- A run right over it and on; turned round once it's gone PASS beyond.
		local run = k.run
		if not run or ox * run.dx + oz * run.dz > 0 or (run.x - k.cx) ^ 2 + (run.z - k.cz) ^ 2 < 36 then
			local dx, dz = k.fx, k.fz
			if d > 1 then
				dx, dz = ox / d, oz / d
			end
			run = { x = foe.cx + dx * PASS, z = foe.cz + dz * PASS, dx = dx, dz = dz }
			k.run = run
		end
		k.ts, k.tx, k.tz, k.fx, k.fz = nil, run.x, run.z, run.dx, run.dz
		return true
	end
	local ahead = -ox * foe.fx - oz * foe.fz -- how far out in front of its enemy it is, and to its right
	local right = ox * foe.fz - oz * foe.fx
	if not k.behind and d > DOWN and ahead > -d * 0.8 then
		-- Far off and not behind it yet: on the wing, round it on a ring, a bit of the way at a time.
		k.leap = true
		local side = if right < 0 then -1 elseif right > 0 or k.id % 2 == 0 then 1 else -1
		local a = math.acos(math.clamp(ahead / d, -1, 1)) + 0.5
		local out, off = math.cos(a) * (DOWN + RING), math.sin(a) * side * (DOWN + RING)
		local tx, tz = foe.cx + foe.fx * out - foe.fz * off, foe.cz + foe.fz * out + foe.fx * off
		local wx, wz = tx - k.cx, tz - k.cz
		local w = math.sqrt(wx * wx + wz * wz)
		if w > 1 then
			k.fx, k.fz = wx / w, wz / w
		end
		k.ts, k.tx, k.tz = nil, tx, tz
		return true
	end
	k.behind = k.behind or ahead <= 0 or math.abs(right) >= WIDE * 0.7
	local tx, tz
	if k.behind then -- past its flank: in, from the rear
		tx, tz = foe.cx - foe.fx * F.contact, foe.cz - foe.fz * F.contact
	else
		local side = if math.abs(right) > 5 then math.sign(right) elseif k.id % 2 == 0 then 1 else -1
		tx, tz = foe.cx - foe.fz * side * WIDE - foe.fx * 10, foe.cz + foe.fx * side * WIDE - foe.fz * 10
	end
	local wx, wz = tx - k.cx, tz - k.cz
	local w = math.sqrt(wx * wx + wz * wz)
	if w > 1 then
		k.fx, k.fz = wx / w, wz / w
	end
	k.ts, k.tx, k.tz = nil, tx, tz
	return true
end

-- The stash's General after its orders (General.luau): its shooter blocks onto roofs near where it put them, and
-- while there's an objective, its shield blocks to the alley that leads to it from the nearest enemy block.
function Tactics.general(blocks)
	for _, k in blocks do
		if k.line == "flank" or k.line == "bomber" then
			local s = k.sent
			if not s or k.tx ~= s.x or k.tz ~= s.z then
				k.post = { k.tx, k.tz, k.fx, k.fz } -- its general's own order, to go back to
			end
			if Tactics.sortie(k, HOME_SORTIE) then
				k.sent = { x = k.tx, z = k.tz }
			elseif s then
				k.sent = nil
				k.tx, k.tz, k.fx, k.fz = table.unpack(k.post)
			end
		end
	end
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

-- Self-check: a flanking block goes wide round its enemy, then in from behind; a bombing one over it, on, and back.
do
	local real = Bugs.blocks
	local function block(line: string, x: number, z: number)
		return { id = 2, line = line, faction = "A", members = { {} }, cx = x, cz = z, fx = 0, fz = 1, tx = x, tz = z }
	end
	local foe = block("ranged", 0, 100)
	foe.faction, foe.fz, foe.ranged = "B", -1, true -- it faces them
	Bugs.blocks = { foe }
	local k = block("flank", 10, 0)
	assert(Tactics.sortie(k, 300) and k.tx == WIDE and k.tz > foe.cz and not k.behind, "round its enemy's side, the one it's nearer")
	k.cx, k.cz = k.tx, k.tz
	assert(Tactics.sortie(k, 300) and k.behind and k.tx == 0 and k.tz == 100 + F.contact, "then in from the rear")
	assert(not Tactics.sortie(block("flank", 0, 900), 300) and not Tactics.sortie(block("melee", 0, 0), 300), "nobody in reach; not its job")
	-- From far off it flies round, its feet never down nearer than LAND, and walks in from behind.
	k = block("flank", 0, -400)
	assert(Tactics.sortie(k, 300) and k.leap, "from far off, on the wing")
	for _ = 1, 100 do
		if not k.leap then
			break
		end
		local dx, dz = k.tx - k.cx, k.tz - k.cz
		local share = math.min(1, 20 / math.sqrt(dx * dx + dz * dz))
		k.cx, k.cz = k.cx + dx * share, k.cz + dz * share
		assert(math.sqrt(k.cx ^ 2 + (k.cz - 100) ^ 2) >= Tactics.LAND, "in the air, it keeps its distance")
		Tactics.sortie(k, 300)
	end
	assert(not k.leap and k.behind and k.cz > 100 + Tactics.LAND, "down behind its enemy, far enough off")
	assert(k.tx == 0 and k.tz == 100 + F.contact, "and in on foot")
	local b = block("bomber", 0, 0)
	assert(Tactics.sortie(b, 300) and b.tz == 100 + PASS, "over its enemy and on")
	b.cz = 120
	assert(Tactics.sortie(b, 300) and b.tz == 100 + PASS and b.fz == 1, "still on its way out")
	b.cz = 100 + PASS
	assert(Tactics.sortie(b, 300) and b.tz == 100 - PASS and b.fz == -1, "and back")
	Bugs.blocks = real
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
	assert(nearestRoof(10, 0, ROOF_NEAR, { [roof.key] = true }) == nil, "a held roof isn't free")
	-- A 40 by 30 keep with a smaller tier on it: its middle is built on, so its ledges are the places to stand.
	Surfaces.build({
		{ cf = CFrame.new(0, 5, 0), size = Vector3.new(40, 10, 30) }, { cf = CFrame.new(0, 14, 3), size = Vector3.new(40, 8, 14) },
	}, { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(80, 1, 80) }, true, nil)
	local front = nearestRoof(0, -20, ROOF_NEAR, {})
	assert(front and math.abs(front.c.Z + 12) < 0.01 and math.abs(front.c.Y - 10) < 0.01, "the keep's front ledge")
	Surfaces.list = saved
end

return Tactics
