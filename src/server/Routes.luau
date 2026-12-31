--!native
--!optimize 2
-- Routes across surfaces (docs/mobility-plan.md section 4, step 4): which way a climber goes to the stash, round a
-- clump on the ground or up and over it.
-- Portals are the surfaces' links (Surfaces.luau), each at the middle of its stretch of edge, joining two surfaces.
-- Once, when the map loads, every portal gets its cost to the stash: where it touches the ground, the ground's
-- distance from there (Nav's stash field); then out over walls, roofs and undersides (a Dijkstra), each leg its
-- straight distance over the climber's speed on that surface (Climb.SPEED). It's one field for every wave bug, like
-- Nav.toStash, so following it costs a lookup, not a search.
-- A climbing wave bug on the ground compares the walk round with walking to a wall's foot plus that portal's cost;
-- on a surface it heads for the portal there with the least distance plus cost, just past it onto the next surface.
-- Blocks (step 7): a block of climbers sent onto a surface (a roof), or standing on one, gets a route there by an A*
-- over the same portals (Routes.route), each leg its distance over the speed on that surface, a wire's leg also the
-- time its block takes to file across it (members x spacing over its speed), and follows it (Routes.steer).
-- shortcut: only the stash has a field, and a block's route starts from the ground only within ROUTE_NEAR of its goal
-- (it walks there first), with at most one climb on it: down on the ground again it walks the rest. A block whose
-- goal is on the ground walks round clumps (Nav.along), never over.
-- shortcut: a leg across a surface is a straight line, through any covered cells on it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Config = require(ReplicatedStorage.Shared.Config)
local Nav = require(script.Parent.Nav)
local Climb = require(ReplicatedStorage.Shared.Climb)

local Routes = {}

local REACH = 32 -- studs a ground bug looks for a wall worth climbing
local MARGIN = 8 -- studs a climb must save over the walk round, so bugs don't dither between the two
local RETRY = 2 -- seconds between a ground bug's choices (staggered)
local INTO = 1.5 -- studs past a portal a bug on a surface aims, so it crosses
local BUCKET = 16

local nodes = {} -- { p (world), a, b (its two surfaces' ids), cost (to the stash), via, inside = { [surface id] = Vector3 } }
local onSurface = {} -- surface id -> the portals on it, except the ground's
local grounded = {} -- bucket -> the portals touching the ground
local NONE = {}
local island: { [number]: number }? = nil -- surface id -> which of the groups joined by portals it's in (nil: to be worked out)

local function isGround(id: number): boolean
	return Surfaces.list[id].kind == Surfaces.GROUND
end
local function speedOf(id: number): number
	return Climb.SPEED[Surfaces.list[id].kind] or 1
end

-- A point INTO studs inside surface x (not the ground) from portal point p.
local function insidePoint(x: number, p: Vector3): Vector3
	local s = Surfaces.list[x]
	local l = s.cf:PointToObjectSpace(p)
	local u = math.clamp(l.X, math.min(INTO, s.w / 2), math.max(s.w - INTO, s.w / 2))
	local v = math.clamp(l.Z, math.min(INTO, s.d / 2), math.max(s.d - INTO, s.d / 2))
	return s.cf:PointToWorldSpace(Vector3.new(u, 0, v))
end

local function key(x: number, z: number): number
	return (x // BUCKET) * 65536 + z // BUCKET
end

-- A binary min-heap of { cost, node }; a node may sit in it more than once (the stale ones are skipped).
local function hpush(heap, c: number, n)
	table.insert(heap, { c, n })
	local i = #heap
	while i > 1 and heap[i // 2][1] > heap[i][1] do
		heap[i // 2], heap[i] = heap[i], heap[i // 2]
		i //= 2
	end
end
local function hpop(heap)
	local top = heap[1]
	heap[1] = heap[#heap]
	heap[#heap] = nil
	local i = 1
	while true do
		local l, r, m = i * 2, i * 2 + 1, i
		if heap[l] and heap[l][1] < heap[m][1] then
			m = l
		end
		if heap[r] and heap[r][1] < heap[m][1] then
			m = r
		end
		if m == i then
			break
		end
		heap[m], heap[i] = heap[i], heap[m]
		i = m
	end
	return top
end

-- Makes the portals and their costs, after Surfaces and Nav (with its stash) are made. Returns portals, ms.
-- from (optional): only those of surfaces `from` on, structures built during the match (Surfaces.add); they stand apart
-- on the ground, so the other portals keep theirs.
-- shortcut: the map's own portals keep costs from before the structure, off by the way round it; build again if they mislead.
function Routes.build(from: number?): (number, number)
	local t0 = os.clock()
	if not from then
		nodes, onSurface, grounded = {}, {}, {}
	end
	local heap = {}
	local function push(c: number, n)
		hpush(heap, c, n)
	end
	local function pop()
		return hpop(heap)
	end
	for _, s in Surfaces.list do
		for _, l in s.links do
			if from and s.id < from and l[5] < from then
				continue
			end
			local p = Surfaces.point(s, (l[1] + l[3]) / 2, (l[2] + l[4]) / 2)
			local n = { p = p, a = s.id, b = l[5], cost = math.huge }
			n.inside = {}
			table.insert(nodes, n)
			for _, x in { n.a, n.b } do
				if isGround(x) then
					n.ground = true
				else
					onSurface[x] = onSurface[x] or {}
					table.insert(onSurface[x], n)
					n.inside[x] = insidePoint(x, p)
				end
			end
			if n.ground then
				local k = key(p.X, p.Z)
				grounded[k] = grounded[k] or {}
				table.insert(grounded[k], n)
				local fx, fz = Nav.free(p.X, p.Z) -- its foot is in the wall's blocked cells: from the open ground beside it
				n.fx, n.fz = fx, fz
				n.cost = Nav.stashDistance(fx, fz) + math.sqrt((fx - p.X) ^ 2 + (fz - p.Z) ^ 2)
				if n.cost < math.huge then
					push(n.cost, n)
				end
			end
		end
	end
	while #heap > 0 do
		local e = pop()
		local n = e[2]
		if e[1] <= n.cost and not n.done then
			n.done = true
			for _, x in { n.a, n.b } do
				local sp = if onSurface[x] then speedOf(x) else 1
				for _, m in onSurface[x] or {} do
					if not m.done then
						local c = n.cost + (m.p - n.p).Magnitude / sp
						if c < m.cost then
							m.cost, m.via = c, x -- via: the surface its way on crosses
							push(c, m)
						end
					end
				end
			end
		end
	end
	Routes.ready, island = true, nil
	return #nodes, (os.clock() - t0) * 1000
end

-- Forgets the portals of surfaces past the first `keep`: their structures are gone (Surfaces.trim).
function Routes.trim(keep: number)
	local function kept(list)
		local out = {}
		for _, n in list do
			if n.a <= keep and n.b <= keep then
				table.insert(out, n)
			end
		end
		return out
	end
	nodes, island = kept(nodes), nil
	for k, list in grounded do
		grounded[k] = kept(list)
	end
	for id in onSurface do
		if id > keep then
			onSurface[id] = nil
		end
	end
end

-- Studs to the stash for a ground bug at (x, z) walking round: from the open ground nearest it.
local function walk(x: number, z: number): number
	local fx, fz = Nav.free(x, z)
	return Nav.stashDistance(fx, fz) + math.sqrt((fx - x) ^ 2 + (fz - z) ^ 2)
end

-- Where climbing wave bug b heads for the stash now, if that's over a clump: a wall's foot to climb from the ground,
-- or past the next portal on a surface. nil: the ground way (Nav.toStash).
function Routes.toStash(b): Vector3?
	if not Routes.ready then
		return nil
	end
	if b.s ~= 0 then
		b.route, b.routeAt = nil, nil -- choose afresh once it's back on the ground
		local here = Surfaces.frame(b.s, b.u, b.v, 0).Position
		local sp = speedOf(b.s)
		local best, bestC = nil, math.huge
		for _, n in onSurface[b.s] or NONE do
			-- not a portal whose way on comes back across this surface (it only ties the one it leads to); back
			-- down to the ground must save MARGIN, as climbing had to
			local c = (n.p - here).Magnitude / sp + n.cost + (if n.ground then MARGIN else 0)
			if n.via ~= b.s and c < bestC then
				best, bestC = n, c
			end
		end
		if not best then
			return nil
		end
		-- onto a wire: its end itself (Climb.board gets it on there); else past the portal in this surface's plane, so
		-- Climb carries it over the edge (a point on the next surface can sit straight below a roof's edge, and pull
		-- nowhere along the roof)
		local other = if best.a == b.s then best.b else best.a
		if Surfaces.list[other].kind == Surfaces.WIRE and Surfaces.list[b.s].kind ~= Surfaces.WIRE then
			return best.p
		end
		return best.p * 2 - best.inside[b.s]
	end
	local now = os.clock()
	if not b.routeAt or now - b.routeAt > RETRY then
		b.routeAt = if b.routeAt then now else now - math.random() * RETRY -- staggered, so bugs don't all choose at once
		b.route = nil
		local best = walk(b.x, b.z) - MARGIN
		for bx = (b.x - REACH) // BUCKET, (b.x + REACH) // BUCKET do
			for bz = (b.z - REACH) // BUCKET, (b.z + REACH) // BUCKET do
				for _, n in grounded[bx * 65536 + bz] or NONE do
					local d = math.sqrt((n.p.X - b.x) ^ 2 + (n.p.Z - b.z) ^ 2)
					-- in a clear line on the ground, not a wall's far side measured through it
					if d < REACH and d + n.cost < best and Nav.clear(b.x, b.z, n.fx, n.fz) then
						best, b.route = d + n.cost, n
					end
				end
			end
		end
	end
	return b.route and b.route.p
end

-- Blocks over surfaces --------------------------------------------------------------------------------------------
local BUDGET = 4000 -- portals an A* may pop a tick, all blocks together, so a burst of orders spreads over ticks
local budget = BUDGET
local ROUTE_NEAR = 48 -- studs from its goal a block on the ground starts its route (it walks nearer first)
local SAME = 8 -- studs its goal may move before its route is searched again
local WALK_ROUND = 1.4 -- a ground leg with no clear line costs this times its straight distance
local SPACING = Config.Field.spacing

function Routes.tick()
	budget = BUDGET
end

local function touches(n, s: number): boolean
	return (s == 0 and n.ground == true) or n.a == s or n.b == s
end

-- The group of surfaces s belongs to: whether there's a way between two over surfaces, without searching. A search for a
-- way there isn't went through every portal it could reach, and a stuck block did that every tick.
local function islandOf(s: number): number
	local of = island
	if not of then
		of = {}
		island = of
		local function top(x: number): number
			while of[x] and of[x] ~= x do
				local up = of[x]
				of[x] = of[up] or up
				x = up
			end
			return x
		end
		for _, n in nodes do
			if not isGround(n.a) and not isGround(n.b) then
				of[top(n.a)] = top(n.b)
			end
		end
		for x in of do
			of[x] = top(x)
		end
	end
	return of[s] or s
end

-- A* over the portals from `from` (a bug-like table: s, and u, v off the ground, x, z its world x, z) to world point
-- goal on surface gs (0 the ground), for a block of `members`. Returns the portals to cross, in order ({} for straight
-- there), or nil and why: "budget" (out of A* work this tick: try again next), "long" (a whole tick's work wasn't enough,
-- nor would the next tick's be) or "none" (no way over surfaces).
function Routes.route(from, goal: Vector3, gs: number, members: number): ({ any }?, string?)
	if from.s == gs and gs ~= 0 then
		return {}, nil
	end
	local here = Surfaces.frame(from.s, if from.s ~= 0 then from.u else from.x, if from.s ~= 0 then from.v else from.z, 0).Position
	local whole = budget == BUDGET
	local isle = if gs ~= 0 then islandOf(gs) else nil
	if isle and from.s ~= 0 and islandOf(from.s) ~= isle then
		return nil, "none"
	end
	local heap, g, parent, closed = {}, {}, {}, {}
	local GOAL = {} -- the goal, as a node
	local function legCost(x: number, d: number): number
		local s = Surfaces.list[x]
		local sp = speedOf(x)
		return d / sp + (if s.kind == Surfaces.WIRE then members * SPACING / sp else 0)
	end
	local function reach(n, c: number, via)
		if c < (g[n] or math.huge) then
			g[n], parent[n] = c, via
			hpush(heap, c + (if n == GOAL then 0 else (n.p - goal).Magnitude), n)
		end
	end
	if from.s ~= 0 then
		for _, n in onSurface[from.s] or {} do
			reach(n, legCost(from.s, (n.p - here).Magnitude), false)
		end
	else
		for bx = (from.x - ROUTE_NEAR) // BUCKET, (from.x + ROUTE_NEAR) // BUCKET do
			for bz = (from.z - ROUTE_NEAR) // BUCKET, (from.z + ROUTE_NEAR) // BUCKET do
				for _, n in grounded[bx * 65536 + bz] or NONE do
					local d = math.sqrt((n.fx - from.x) ^ 2 + (n.fz - from.z) ^ 2)
					if d < ROUTE_NEAR and (not isle or islandOf(if isGround(n.a) then n.b else n.a) == isle) and Nav.clear(from.x, from.z, n.fx, n.fz) then
						reach(n, d, false)
					end
				end
			end
		end
	end
	while #heap > 0 do
		budget -= 1
		if budget <= 0 then
			return nil, if whole then "long" else "budget"
		end
		local e = hpop(heap)
		local n = e[2]
		if closed[n] then
			continue
		end
		closed[n] = true
		if n == GOAL then
			local out, at = {}, parent[GOAL]
			while at do
				table.insert(out, 1, at)
				at = parent[at]
			end
			return out, nil
		end
		local c = g[n]
		if gs ~= 0 and (n.a == gs or n.b == gs) then
			reach(GOAL, c + legCost(gs, (goal - n.p).Magnitude), n)
		elseif gs == 0 and n.ground and parent[n] ~= false then -- down to the ground (not where it just climbed from)
			local d = math.sqrt((goal.X - n.fx) ^ 2 + (goal.Z - n.fz) ^ 2)
			reach(GOAL, c + d * (if Nav.clear(n.fx, n.fz, goal.X, goal.Z) then 1 else WALK_ROUND), n)
		end
		for _, x in { n.a, n.b } do
			for _, m in onSurface[x] or NONE do
				if not closed[m] then
					reach(m, c + legCost(x, (m.p - n.p).Magnitude), n)
				end
			end
		end
	end
	return nil, "none"
end

-- The point a block's front on surface s aims at to cross portal n: past it in s's plane, or a wire's end itself.
local function aimAt(n, s: number): Vector3
	local other = if n.a == s then n.b else n.a
	if Surfaces.list[other].kind == Surfaces.WIRE and Surfaces.list[s].kind ~= Surfaces.WIRE then
		return n.p
	end
	return n.p * 2 - n.inside[s]
end

-- Moves block k up to `dist` studs toward its goal over surfaces (tx, tz on surface ts if set): along its route, its
-- front stepped like a climbing bug (Climb.step) and put onto a wall at the portals it climbs from the ground. Keeps
-- k.s, u, v, cx, cz, ufx, ufz and vx, vz (along its surface) up to date. nil when it's for the ground way instead
-- (on the ground and not sent onto a surface, not all climbers, or still far off: Nav.along walks it), else whether
-- it moved this tick.
function Routes.steer(k, dist: number, dt: number): boolean?
	local ts = k.ts or 0
	if ts ~= 0 and not Surfaces.list[ts] then
		k.ts, ts = nil, 0 -- the map was made again
	end
	if not Routes.ready or not k.climbs or (k.s == 0 and ts == 0) then
		k.route = nil
		return nil
	end
	local goal
	if ts ~= 0 then -- over (tx, tz) on its surface (shortcut: straight below it in the surface's own frame, so a flat roof)
		local s = Surfaces.list[ts]
		local l = s.cf:PointToObjectSpace(Vector3.new(k.tx, s.cf.Y, k.tz))
		goal = s.cf:PointToWorldSpace(Vector3.new(math.clamp(l.X, 0.5, math.max(0.5, s.w - 0.5)), 0, math.clamp(l.Z, 0.5, math.max(0.5, s.d - 0.5))))
	else
		goal = Vector3.new(k.tx, Surfaces.ground(k.tx, k.tz), k.tz)
	end
	local foot = if ts ~= 0 and k.foot then k.foot else goal -- (a wall's ramp: Tactics.luau)
	if k.s == 0 and (k.cx - foot.X) ^ 2 + (k.cz - foot.Z) ^ 2 > ROUTE_NEAR * ROUTE_NEAR then
		k.route = nil
		return nil -- walk nearer on the ground first
	end
	local p = k.pilot or {}
	k.pilot = p
	p.s, p.u, p.v, p.x, p.z, p.radius = k.s, k.u, k.v, k.cx, k.cz, 0.5
	local here = Surfaces.frame(p.s, if p.s ~= 0 then p.u else p.x, if p.s ~= 0 then p.v else p.z, 0).Position
	if p.s == ts and (here - goal).Magnitude < 1 then
		-- Arrived: face the way its general faces it, along the surface.
		k.vx, k.vz = 0, 0
		local s = Surfaces.list[ts]
		local f = s.cf:VectorToObjectSpace(Vector3.new(k.fx, 0, k.fz))
		local len = math.sqrt(f.X * f.X + f.Z * f.Z)
		if len > 0.1 and s.kind ~= Surfaces.WIRE then
			k.ufx, k.ufz = f.X / len, f.Z / len
		end
		return false
	end
	if not k.route or k.routeS ~= ts or (k.routeGoal - goal).Magnitude > SAME then
		local lost = k.lost
		if lost and lost.s == p.s and lost.x == p.x and lost.z == p.z and lost.ts == ts and (lost.goal - goal).Magnitude <= SAME and os.clock() - lost.at < RETRY then
			-- No way a moment ago, and it hasn't moved: a stuck block used the whole tick's budget for this, every tick.
			if k.s == 0 and lost.none then
				k.ts = nil
				return nil
			end
			return false
		end
		k.lost = nil
		local r, why = Routes.route(p, goal, ts, #k.members)
		if not r then
			if p.s ~= ts and why ~= "budget" then
				k.lost = { s = p.s, x = p.x, z = p.z, ts = ts, goal = goal, at = os.clock(), none = why == "none" }
			end
			if why == "budget" or why == "long" then
				return false -- stands this tick; searches again next
			elseif k.s == 0 then
				k.ts = nil -- no way up there: it holds the ground below instead
				return nil
			end
			r = {} -- on a surface with no way: straight at it, as a lone climber would
		end
		k.route, k.ri, k.routeGoal, k.routeS = r, 1, goal, ts
	end
	local route = k.route
	while route[k.ri] and not touches(route[k.ri], p.s) do
		k.ri += 1 -- passed it (or it was carried past): on to the next that touches where it is
	end
	local n = route[k.ri]
	if not n and p.s ~= ts then
		k.route = nil -- off its route: search again next tick
		return false
	end
	local was, u0, v0 = p.s, p.u, p.v
	if p.s == 0 then
		-- On the ground to the portal's foot, then onto the wall there.
		k.nav = k.nav or {}
		local nx, nz = Nav.along(k.nav, p.x, p.z, n.fx, n.fz, dist)
		p.x, p.z = nx, nz
		if (nx - n.fx) ^ 2 + (nz - n.fz) ^ 2 < 2.25 then
			local up = if Surfaces.list[1] then Surfaces.list[1].cf.UpVector else Vector3.yAxis
			Climb.put(p, Surfaces.list[if isGround(n.a) then n.b else n.a], n.p + up * 0.5)
		end
	else
		Climb.step(p, if n then aimAt(n, p.s) else goal, dist)
	end
	if p.s ~= was and n and touches(n, was) and touches(n, p.s) then
		k.ri += 1 -- crossed it
	end
	local moved = (p.x - k.cx) ^ 2 + (p.z - k.cz) ^ 2 > 1e-6 or p.s ~= was or p.u ~= u0 or p.v ~= v0
	k.vx, k.vz = 0, 0
	if p.s ~= 0 and p.s == was and u0 then
		local du, dv = p.u - u0, p.v - v0
		local len = math.sqrt(du * du + dv * dv)
		k.vx, k.vz = du / dt, dv / dt
		if len > 1e-3 then
			k.ufx, k.ufz = du / len, dv / len
		end
	elseif p.s == 0 then
		k.vx, k.vz = (p.x - k.cx) / dt, (p.z - k.cz) / dt
	end
	if p.s ~= 0 and Surfaces.list[p.s].kind == Surfaces.WIRE then
		k.ufx, k.ufz = if k.ufx < 0 then -1 else 1, 0 -- single file along it
	end
	k.s, k.u, k.v, k.cx, k.cz = p.s, p.u, p.v, p.x, p.z
	return moved
end

-- Self-check: a 60-stud wall 8 tall across the map, the stash behind it. From its middle, over is shorter than round;
-- from by its end, round is.
do
	local saved = Surfaces.list
	local wall = { cf = CFrame.new(0, 4, 10), size = Vector3.new(60, 8, 4) }
	Nav.build({ wall }, -40, -40, 40, 40, Vector3.new(0, 0, 30))
	Surfaces.build({ wall }, { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(80, 1, 80) }, true, nil)
	Routes.build()
	local mid = { s = 0, x = 0, z = 0 }
	local g = Routes.toStash(mid)
	if not (g and g.Z < 9 and math.abs(g.X) < 20) then
		local lines = {}
		for _, n in nodes do
			if n.ground then
				table.insert(lines, ("(%.0f,%.0f,%.0f) cost %.1f"):format(n.p.X, n.p.Y, n.p.Z, n.cost))
			end
		end
		error(("from the middle it climbs the near side of the wall: walk %.1f, picked %s, %d portals; ground ones: %s"):format(
			walk(0, 0), tostring(g), #nodes, table.concat(lines, "; ")))
	end
	assert(Routes.toStash({ s = 0, x = 38, z = 10 }) == nil, "by the wall's end it walks round")
	-- Up the wall and over: on each surface it heads past the portal toward the stash's side.
	mid.z = 5 -- walked up to the wall's foot
	assert(Climb.onto(mid, 0, 1), "at the wall's foot it climbs")
	for _ = 1, 100 do
		if mid.s == 0 then
			break
		end
		Climb.step(mid, assert(Routes.toStash(mid), "a way on from every surface"), 1)
	end
	assert(mid.s == 0 and mid.z > 11.9, ("it comes down on the stash's side (on surface %d, u %s, v %s, z %.2f)"):format(
		mid.s, tostring(mid.u), tostring(mid.v), mid.z))
	-- A block of climbers sent onto the wall's top walks to its foot, climbs, and stands on top; sent back to the
	-- ground in front, it comes down and walks the rest.
	local roof
	for _, s in Surfaces.list do
		roof = if s.kind == Surfaces.ROOF then s else roof
	end
	local k = { s = 0, cx = 4, cz = 0, tx = 4, tz = 10, ts = roof.id, climbs = true, members = { {}, {}, {} }, fx = 0, fz = 1, ufx = 0, ufz = 1 }
	local path = {}
	for i = 1, 200 do
		Routes.tick()
		Routes.steer(k, 1, 0.1)
		if i <= 30 then
			table.insert(path, ("%d:%.1f,%.1f"):format(k.s, k.cx, k.cz))
		end
	end
	assert(k.s == roof.id and math.abs(k.cx - 4) < 1.1 and math.abs(k.cz - 10) < 1.1, ("a block sent onto the roof stands on it (%s)"):format(table.concat(path, " ")))
	k.tx, k.tz, k.ts = 4, 0, nil
	for _ = 1, 100 do
		Routes.tick()
		if Routes.steer(k, 1, 0.1) == nil then
			break
		end
	end
	assert(k.s == 0 and k.cz < 8.1, "sent back to the ground, it comes down on the near side")
	-- One stuck on a roof with no way on asks once, not every tick.
	local asked, real, joined = 0, Routes.route, onSurface
	Routes.route = function(...)
		asked += 1
		return real(...)
	end
	onSurface = {}
	k = { s = roof.id, u = 2, v = 2, cx = 4, cz = 10, tx = 4, tz = 0, climbs = true, members = {}, fx = 0, fz = 1, ufx = 0, ufz = 1 }
	for _ = 1, 20 do
		Routes.tick()
		assert(Routes.steer(k, 1, 0.1) == false and k.s == roof.id, "with no way on it stands")
	end
	k.tx = 20 -- sent elsewhere: it looks again at once
	Routes.steer(k, 1, 0.1)
	assert(asked == 2, ("a stuck block looked for a way %d times"):format(asked))
	Routes.route, onSurface = real, joined
	Surfaces.list, nodes, onSurface, grounded, Routes.ready = saved, {}, {}, {}, false
	Nav.reset()
end

return Routes
