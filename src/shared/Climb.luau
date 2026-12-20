--!native
--!optimize 2
-- Bugs off the ground (docs/mobility-plan.md sections 2 and 3): climbers (Keywords.climbs) that walk into a wall
-- climb it, cross each edge they reach onto the surface it links to, and drop off when knocked (Bugs.knock).
-- A bug off the ground has b.s (its surface), b.u, b.v (its spot there), and still b.x, b.z: its world x, z, kept up
-- to date, so targeting, generals and snapshots' grids work on it as on any bug.
-- How it steers with no route (routes across surfaces are step 4): toward its goal along the surface, and on a wall
-- up it when the goal is behind (so it goes up and over) and down it when the goal is in front.
-- Shared: the server steps bugs and blocks' fronts with it, and each client its own hero on a wall (HeroClimb).
-- shortcut: bugs off the ground don't bump each other or anyone (they're out of the hit grid); reach is 3D (step 6),
-- so they don't fight through it, but they can stand in each other. Put them in a 3D hit grid if crowds on walls stack.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Keywords = require(ReplicatedStorage.Shared.Keywords)

local Climb = {}

local SPEED = { [Surfaces.GROUND] = 1, [Surfaces.ROOF] = 1, [Surfaces.WALL] = 0.6, [Surfaces.UNDER] = 0.4, [Surfaces.WIRE] = 0.8 }
Climb.SPEED = SPEED -- Routes costs its legs by these
local BOARD = 1.5 -- studs from a wire's end a bug's goal must be for it to get on there
local REACH = 6 -- studs from a step into a blocked cell to the foot of the wall it climbs (Nav pads walls a cell and a stud)
local INSET = 0.05 -- studs in from a surface's edge a bug is put, so it's on it
local UP = 0.5 -- studs up a wall a bug starts, past the seam at its foot

Climb.climbs = Keywords.climbs

-- Puts b on surface t at world point p (the ground: world x, z), clamped onto it.
local function put(b, t, p: Vector3)
	if t.kind == Surfaces.GROUND then
		b.s, b.u, b.v = 0, nil, nil
		b.x, b.z = p.X, p.Z
		return
	end
	local l = t.cf:PointToObjectSpace(p)
	b.s = t.id
	b.u, b.v = math.clamp(l.X, INSET, t.w - INSET), math.clamp(l.Z, INSET, t.d - INSET)
	local w = t.cf:PointToWorldSpace(Vector3.new(b.u, 0, b.v))
	b.x, b.z = w.X, w.Z
end
Climb.put = put -- Routes puts a block's front on a wall this way; heroes too (HeroClimb)

-- A wall standing on s near (u, v) and facing a bug walking along m (world): the wall, and the nearest point of its
-- foot (world). nil if there's none.
local function wallAhead(s, u: number, v: number, m: Vector3)
	local mu, mv = s.cf:VectorToObjectSpace(m).X, s.cf:VectorToObjectSpace(m).Z
	for _, c in Surfaces.linksNear(s, u, v, REACH) do
		local t = Surfaces.list[c[1][5]]
		-- ahead of it (not the edge behind it, round onto this face's own wall), and facing it
		local ahead = (c[3] - u) * mu + (c[4] - v) * mv > -0.5
		if t.kind == Surfaces.WALL and ahead and t.cf.UpVector:Dot(m) < 0 then
			return t, Surfaces.point(s, c[3], c[4])
		end
	end
	return nil, nil
end

-- From the ground: b's step along (mx, mz) runs into a wall; onto it if one stands there. false if none does.
function Climb.onto(b, mx: number, mz: number): boolean
	local g = Surfaces.list[1]
	if not g or g.kind ~= Surfaces.GROUND then
		return false
	end
	local l = g.cf:PointToObjectSpace(Vector3.new(b.x, g.cf.Y, b.z))
	local t, p = wallAhead(g, l.X, l.Z, Vector3.new(mx, 0, mz))
	if not t then
		return false
	end
	put(b, t, p + g.cf.UpVector * UP)
	return true
end

-- Gets b onto a wire whose end is by its goal (a route's goal: Routes aims at the wire's end): from the ground within
-- REACH of it (walls round a pole's foot keep bugs that far off), from a roof or wall within a stud. false if not.
local ends, endsOf = {}, nil -- 4-stud cells round every wire's end (made when Surfaces.list changes), so most bugs skip the link search
local function endKey(p: Vector3): number
	return ((p.X // 4 + 4096) * 8192 + (p.Y // 4 + 4096)) * 8192 + (p.Z // 4 + 4096)
end
function Climb.board(b, goal: Vector3): boolean
	if endsOf ~= Surfaces.list then
		endsOf, ends = Surfaces.list, {}
		for _, w in Surfaces.list do
			if w.kind == Surfaces.WIRE then
				for _, u in { 0, w.w } do
					local p = w.cf:PointToWorldSpace(Vector3.new(u, 0, w.d / 2))
					for dx = -4, 4, 4 do
						for dy = -4, 4, 4 do
							for dz = -4, 4, 4 do
								ends[endKey(p + Vector3.new(dx, dy, dz))] = true
							end
						end
					end
				end
			end
		end
	end
	if not ends[endKey(goal)] then
		return false
	end
	local s = if b.s == 0 then Surfaces.list[1] else Surfaces.list[b.s]
	if not s or s.kind == Surfaces.WIRE then
		return false
	end
	local u, v, r = b.u, b.v, 1
	if b.s == 0 then
		if s.kind ~= Surfaces.GROUND then
			return false
		end
		local l = s.cf:PointToObjectSpace(Vector3.new(b.x, s.cf.Y, b.z))
		u, v, r = l.X, l.Z, REACH
	end
	if (goal - Surfaces.point(s, u, v)).Magnitude > r + BOARD then
		return false
	end
	for _, c in Surfaces.linksNear(s, u, v, r) do
		local t = Surfaces.list[c[1][5]]
		local p = Surfaces.point(s, c[3], c[4])
		if t.kind == Surfaces.WIRE and (p - goal).Magnitude < BOARD then
			put(b, t, p)
			return true
		end
	end
	return false
end

-- Bugs on each wire last tick and this one, so they go single file (Climb.tick swaps them).
local onWire, nextWire = {}, {}
function Climb.tick()
	onWire, nextWire = nextWire, {}
end

-- Moves b (off the ground) up to `dist` studs toward goal, at its surface's speed, on over any edge it reaches.
function Climb.step(b, goal: Vector3, dist: number)
	local s = Surfaces.list[b.s]
	if not s then -- its surface is gone (the map was made again): back on the ground where it is
		b.s, b.u, b.v = 0, nil, nil
		return
	end
	if Climb.board(b, goal) then
		return
	end
	local here = s.cf:PointToWorldSpace(Vector3.new(b.u, 0, b.v))
	local l = s.cf:VectorToObjectSpace(goal - here)
	local mu, mv = l.X, l.Z
	if s.kind == Surfaces.WIRE then
		-- Only along it, single file: it waits behind the bug ahead going its way (one coming the other way passes).
		mv = 0
		local dir = if mu > 0 then 1 else -1
		if math.abs(mu) < 0.5 and (goal - here).Magnitude > 1 then
			mu = dir -- a goal off to its side (level with a pole's foot): on to the end that way
		end
		local list = nextWire[s.id] or {}
		nextWire[s.id] = list
		table.insert(list, b)
		b.wireDir = dir
		for _, o in onWire[s.id] or {} do
			if o ~= b and o.s == b.s and o.wireDir == dir then -- (one that has left the wire since may have no u)
				local ahead = (o.u - b.u) * dir
				if ahead > 0 and ahead < (b.radius or 0.5) + (o.radius or 0.5) then
					return
				end
			end
		end
	else
		-- On a wall, how far the goal is behind it turns into up (over the top), and how far in front of it into down
		-- (to the ground before it). Roofs and undersides have no up along them, so this does nothing there.
		local up = s.cf:VectorToObjectSpace(Vector3.yAxis)
		mu, mv = mu - up.X * l.Y, mv - up.Z * l.Y
	end
	local len = math.sqrt(mu * mu + mv * mv)
	if len < 0.5 then
		return
	end
	dist = math.min(dist * (SPEED[s.kind] or 1), len)
	local nu, nv = b.u + mu / len * dist, b.v + mv / len * dist
	if nu < 0 or nv < 0 or nu > s.w or nv > s.d then
		local eu, ev = math.clamp(nu, 0, s.w), math.clamp(nv, 0, s.d)
		local c = Surfaces.linksNear(s, eu, ev, 1)[1]
		if c then -- over the edge, onto what it links to
			put(b, Surfaces.list[c[1][5]], s.cf:PointToWorldSpace(Vector3.new(eu, 0, ev)))
			return
		end
		nu, nv = eu, ev -- an edge to nowhere: it stops at it
	end
	if Surfaces.at(s, nu, nv) ~= 0 and Surfaces.at(s, b.u, b.v) == 0 then
		-- Into a covered cell: up the wall standing there (a home stacked on this roof), else slide along it.
		local t, p = wallAhead(s, b.u, b.v, s.cf:VectorToWorldSpace(Vector3.new(mu, 0, mv)))
		if t then
			put(b, t, p + s.cf.UpVector * UP)
			return
		elseif Surfaces.at(s, nu, b.v) == 0 then
			nv = b.v
		elseif Surfaces.at(s, b.u, nv) == 0 then
			nu = b.u
		else
			return
		end
	end
	b.u, b.v = nu, nv
	local w = s.cf:PointToWorldSpace(Vector3.new(nu, 0, nv))
	b.x, b.z = w.X, w.Z
end

-- Takes b off its surface into the air (it was knocked): back to the ground's world x, z. Returns its height above
-- the ground there, and the surface's normal (which way it's thrown off).
-- Its flight (Bugs.luau) lands it on the first roof under it, or the ground.
function Climb.off(b): (number, Vector3)
	local s = Surfaces.list[b.s]
	local p = Surfaces.frame(b.s, b.u, b.v, 0).Position
	b.s, b.u, b.v = 0, nil, nil
	b.x, b.z = p.X, p.Z
	return math.max(0, p.Y - Surfaces.frame(0, p.X, p.Z, 0).Y), if s then s.cf.UpVector else Vector3.yAxis
end

-- Self-check: a bug walking at the 8-stud home (with a 4-stud one stacked on it) climbs up, over both and down.
do
	local saved = Surfaces.list
	Surfaces.build({
		{ cf = CFrame.new(0, 4, 0), size = Vector3.new(8, 8, 8) },
		{ cf = CFrame.new(0, 10, 0), size = Vector3.new(4, 4, 4) },
	}, { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(40, 1, 40) }, true, nil)
	local b = { s = 0, x = -5.5, z = 0 }
	assert(Climb.onto(b, 1, 0) and Surfaces.list[b.s].kind == Surfaces.WALL, "walking into the wall climbs it")
	local goal, kinds, top = Vector3.new(10, 0, 0), {}, 0
	for _ = 1, 300 do
		if b.s == 0 then
			break
		end
		Climb.step(b, goal, 1)
		if b.s ~= 0 then
			kinds[Surfaces.list[b.s].kind] = true
			top = math.max(top, Surfaces.frame(b.s, b.u, b.v, 0).Y)
		end
	end
	assert(b.s == 0 and b.x > 3.9, ("it comes down on the far side (stuck on surface %d, kind %s, u %s, v %s, x %.2f)"):format(
		b.s, tostring(Surfaces.list[b.s] and Surfaces.list[b.s].kind), tostring(b.u), tostring(b.v), b.x))
	assert(kinds[Surfaces.ROOF] and top > 11.9, "over the roof, and over the home stacked on it")
	local c = { s = 0, x = -5.5, z = 0 }
	Climb.onto(c, 1, 0)
	local h, out = Climb.off(c)
	assert(c.s == 0 and h > 0.4 and out:Dot(Vector3.new(-1, 0, 0)) > 0.99, "knocked off a wall: in the air, thrown out from it")
	-- A wire from the roof to a pole: a bug whose goal is the wire's end on the roof gets on, walks it, and down the pole.
	local from, to = Vector3.new(0, 7.7, 0), Vector3.new(16, 10, 0)
	Surfaces.build({ { cf = CFrame.new(0, 4, 0), size = Vector3.new(8, 8, 8) } }, { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(40, 1, 40) }, true, nil, {
		{ cf = CFrame.lookAt((from + to) / 2, to), size = Vector3.new(0.2, 0.2, (to - from).Magnitude) },
		{ cf = CFrame.new(16, 5, 0), size = Vector3.new(0.6, 10, 0.6) },
	})
	local roof
	for _, s in Surfaces.list do
		roof = if s.kind == Surfaces.ROOF then s else roof
	end
	local seam = roof.links[#roof.links] -- the wire's (added last, after the roof's own edges)
	local w = { s = roof.id, u = 4, v = 4, x = 0, z = 0, radius = 0.5 }
	local foot = roof.cf:PointToWorldSpace(Vector3.new((seam[1] + seam[3]) / 2, 0, (seam[2] + seam[4]) / 2))
	assert(Surfaces.list[seam[5]].kind == Surfaces.WIRE, "the roof's last link is to the wire")
	for _ = 1, 20 do
		Climb.step(w, foot, 1) -- walks to the wire's end, and on
	end
	assert(Surfaces.list[w.s].kind == Surfaces.WIRE, "with its goal at the wire's end, it gets on the wire")
	Climb.tick()
	local gone = { s = w.s, u = w.u, v = w.v, x = w.x, z = w.z, radius = 0.5 }
	Climb.step(gone, foot, 0)
	Climb.tick()
	gone.s, gone.u, gone.v = 0, nil, nil -- on the wire last tick, knocked off it since
	local far, onPole, path = Vector3.new(30, 0, 0), false, {}
	for k = 1, 100 do
		if w.s == 0 then
			break
		end
		Climb.step(w, far, 1)
		onPole = onPole or (w.s ~= 0 and Surfaces.list[w.s].cf.RightVector.Y > 0.9)
		if k <= 40 then
			table.insert(path, ("%d:%.1f"):format(w.s, w.u or -1))
		end
	end
	assert(onPole and w.s == 0 and math.abs(w.x - 16) < 0.5, ("along the wire, down the pole to its foot (on %d, x %.2f; %s)"):format(
		w.s, w.x, table.concat(path, " ")))
	-- The same clump and pole on ground 18 studs up (a map's Hills): from there it still gets on the wall and the pole.
	local lift = Vector3.new(0, 18, 0)
	Surfaces.build({ { cf = CFrame.new(0, 22, 0), size = Vector3.new(8, 8, 8) } }, { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(40, 1, 40) }, false, function()
		return 18
	end, {
		{ cf = CFrame.lookAt((from + to) / 2 + lift, to + lift), size = Vector3.new(0.2, 0.2, (to - from).Magnitude) },
		{ cf = CFrame.new(16, 23, 0), size = Vector3.new(0.6, 10, 0.6) },
	})
	local up, on = { s = 0, x = 13, z = 0, radius = 0.5 }, { s = 0, x = -5.5, z = 0 }
	assert(Climb.board(up, Vector3.new(16, 18, 0)) and Surfaces.list[up.s].kind == Surfaces.WIRE, "on a hill: onto the pole at its foot")
	assert(Climb.onto(on, 1, 0) and math.abs(Surfaces.frame(on.s, on.u, on.v, 0).Y - 18.5) < 0.01, "on a hill: onto the wall at its foot")
	assert((Surfaces.over(Vector3.new(9, 0, 9), Vector3.new(0, 26, 0)) - Vector3.new(9, 26, 9)).Magnitude < 0.01, "over: as high over the ground")
	Surfaces.list = saved
end

return Climb
