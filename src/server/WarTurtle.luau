-- The War Turtle creeps (Config.Enemies, Config.WarTurtle): walking fortresses in the General's service, in two sizes.
-- The War Turtle is as big as the turtles that deliver creeps: the armory sells slots for it, and it comes in through the
-- same line as the deliveries (Turtles.luau) and walks straight on into battle. The Baby War Turtle is one of the
-- General's creeps, and comes off a delivery turtle like the rest. The General uses both as super heroes: each is
-- deployed to an objective (Bugs.objectives) or to plug a gap in the frontline, whichever matters most (think). They fight
-- in no block. There they walk over the enemies round the spot, crushing every enemy creep they step on, heroes excepted,
-- while the tower's guns (TurtleModel.sizes) fire on their own, each out of its side.
-- It's walked here, not by Bugs.step: it turns slowly, and goes round anything taller than its belly (route), over the rest.
-- Every client draws it, solid, from the WarTurtles remote, and players ride it (client/WarTurtles.client.luau).
-- shortcut: they keep apart only by the later one waiting behind the earlier; two can still cross through each other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Nav = require(script.Parent.Nav)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)
local Bugs = require(script.Parent.Bugs)
local HeroBody = require(script.Parent.HeroBody)

local LENGTH = require(ReplicatedStorage.Shared.ShellrazerSpec).elder.length
local W = Config.WarTurtle
local F = Config.Field
local ALLY = Config.AllyFaction
local AIM = 0.5 -- seconds between looks at who's in range
local STATS = nil -- the War Turtle's
for _, e in Config.Enemies do
	if e.name == "War Turtle" then
		STATS = e
	end
end
local remote = require(script.Parent.Remote)("WarTurtles")

local Battery=require(script.Parent.ShellrazerBattery)
local Rooms=require(ReplicatedStorage.Shared.WeaponRooms)
local Sides=require(ReplicatedStorage.Shared.Sides)
local WarTurtle = {}
-- { b, cfg (its Config.WarTurtle.sizes), guns, k (its size, the War Turtle's 1), grid (below), fx, fz (its heading),
-- ready (a time per gun), sides, aimAt, job (where it's deployed), way (x, z it walks to now), inZ (still walking in, to this z) }
local turtles = {}
local respawnAt = setmetatable({}, {__mode="k"})
local players=game:GetService("Players")
local thinkAt, told = 0, false

-- (dx, dz) from a turtle heading along unit (fx, fz): studs ahead of it, and to its right.
local function relative(fx: number, fz: number, dx: number, dz: number): (number, number)
	return dx * fx + dz * fz, dz * fx - dx * fz
end
local function sideOf(ahead: number, right: number): string
	if math.abs(ahead) >= math.abs(right) then
		return if ahead >= 0 then "front" else "back"
	end
	return if right > 0 then "right" else "left"
end
local function under(crush: Vector2, ahead: number, right: number): boolean
	return math.abs(ahead) <= crush.X and math.abs(right) <= crush.Y
end
do
	local ahead, right = relative(0, -1, 10, 0) -- heading -z, +x is to its right, as the model has it
	assert(ahead == 0 and right == 10 and sideOf(ahead, right) == "right" and sideOf(5, 2) == "front", "sides")
	local c = Vector2.new(9, 7)
	assert(under(c, 0, 0) and not under(c, 10, 0) and not under(c, 0, 8), "underfoot")
end

-- Ways round tall things, on a grid of CELL studs, one for each size. tall: a roof over `high` studs stands there; its
-- belly clears lower. wide: too near one for it to stand, `near` being the cells it covers round its own. Both are worked
-- out as they're asked for, anew when the map's surfaces change.
local CELL, CLOSE = 20, 12 -- CLOSE: studs from where it's going that count as there (a War Turtle's)
local grids = {}
for name, size in TurtleModel.sizes do
	local r = size.scale -- cells: 2 for the War Turtle, its own alone for the baby
	local near = {}
	for dx = -2, 2 do
		for dz = -2, 2 do
			if dx * dx + dz * dz <= r * r then
				table.insert(near, { dx, dz })
			end
		end
	end
	grids[name] = { high = 6 * size.scale, near = near, tall = {}, wide = {}, of = nil }
end
local function tall(grid, cx: number, cz: number): boolean
	local k = cx * 100003 + cz
	if grid.tall[k] == nil then
		grid.tall[k] = false
		for _, o in { { 5, 5 }, { 15, 5 }, { 5, 15 }, { 15, 15 } } do
			local x, z = cx * CELL + o[1], cz * CELL + o[2]
			local roof, _, _, y = Surfaces.below(x, 2000, z)
			if roof and y - Surfaces.ground(x, z) > grid.high then
				grid.tall[k] = true
				break
			end
		end
	end
	return grid.tall[k]
end
local function wide(grid, cx: number, cz: number): boolean
	if grid.of ~= Surfaces.list then
		grid.of, grid.tall, grid.wide = Surfaces.list, {}, {}
	end
	local k = cx * 100003 + cz
	if grid.wide[k] == nil then
		grid.wide[k] = false
		for _, o in grid.near do
			if tall(grid, cx + o[1], cz + o[2]) then
				grid.wide[k] = true
				break
			end
		end
	end
	return grid.wide[k]
end
local function clear(grid, ax: number, az: number, bx: number, bz: number): boolean
	local n = math.ceil(math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) / (CELL / 2))
	for i = 1, n do
		if wide(grid, (ax + (bx - ax) * i / n) // CELL, (az + (bz - az) * i / n) // CELL) then
			return false
		end
	end
	return true
end

function WarTurtle.count(name: string): number
	local n = 0
	for _, t in turtles do
		n += if not t.owner and t.b.hp > 0 and t.b.stats.name == name then 1 else 0
	end
	return n
end

-- Takes over a bug just spawned (either size).
function WarTurtle.add(b,personal)
	local size = TurtleModel.sizes[b.stats.name]
	local k = size.scale / TurtleModel.sizes["War Turtle"].scale
	local t = { b = b, cfg = W.sizes[b.stats.name], guns = size.guns, k = k, grid = grids[b.stats.name], fx = 0, fz = -1, ready = table.create(#size.guns, 0), sides = {}, aimAt = 0 }
	if b.stats.name=="War Turtle" then
		local name=personal and personal.name or Rooms.defaultName
		Battery.fit(t,name,personal and personal.layout or Rooms.defaultLayout(name))
		t.k=t.geometry.unit/5
		if name=="Elder Shellrazer" then
			t.cfg=table.clone(t.cfg)
			t.cfg.turn*=.5
		end
	end
	b.beast = t -- (Scaling: its attackers climb it)
	table.insert(turtles, t)
	return t
end

-- elder: it has an Elder's health, whatever its name (a beast in an Elder's place).
function WarTurtle.armyShellrazer(faction, at, fz, goal, name, elder)
	local stats=table.clone(STATS)
	if elder then stats.hp=STATS.hp*4 end
	local t=WarTurtle.add(Bugs.spawn(faction,stats,at),{name=name,layout=Rooms.defaultLayout(name)})
	t.fx,t.fz,t.armyGoal=-fz,0,goal
	if name~="Elder Shellrazer" then t.cfg=table.clone(t.cfg) end
	t.cfg.crush=t.cfg.crush*t.k
	stats.girth=STATS.girth*t.k
	return t
end

-- Personal deployments do not consume the General's shared slots.
function WarTurtle.personal(player,personal)
	for _,t in turtles do
		if t.owner==player.UserId then
			if t.layout~=personal.layout then Battery.fit(t,personal.name,personal.layout) end
			t.personal=personal
			return
		end
	end
	if os.clock()<(respawnAt[personal] or 0) then return end
	local home=Bugs.home or Bugs.stash
	local index=0
	local occupied={}
	for _,t in turtles do if t.berth then occupied[t.berth]=true end end
	while occupied[index] do index+=1 end
	local at=home.pos+Vector3.new((index%2==0 and 1 or -1)*(115+math.floor(index/2)*160),0,-(home.reach or home.radius)-100)
	local t=WarTurtle.add(Bugs.spawn(ALLY,STATS,at),personal)
	t.berth=index
	t.owner=player.UserId
	t.master=player -- its kills count as his creeps'
	t.personal=personal
end

-- A War Turtle sets off from where deliveries do, on the side they come in by, and walks straight in past `stop`, where
-- they stop. A side with beasts sends those by turns, bigger: they keep further from the deliveries.
local entered = 0
function WarTurtle.enter(stop: Vector3)
	local T = Config.Turtle
	local beasts = Sides.ours.beasts
	entered += 1
	local name = beasts and beasts[entered % #beasts + 1]
	local at = stop + Vector3.new(if name then 250 else T.radius, 0, T.inset + T.out)
	WarTurtle.add(Bugs.spawn(ALLY, STATS, at), name and { name = name, layout = Rooms.defaultLayout(name) }).inZ = stop.Z
end

-- The beast a point is on board, if any. legs: or by its legs, which reach out past its body.
-- The Juvenile's ramp runs to port from the rear tower. Keep the extra area narrow.
local function boarded(at: Vector3, legs: boolean?)
	for _, t in turtles do
		local ahead, right = relative(t.fx, t.fz, at.X - t.b.x, at.Z - t.b.z)
		local geo=t.geometry
		local u=geo and geo.unit or 5*t.k
		local ramp=geo and geo.ramp
		local overBody=if geo then ahead > -9*u and ahead < 12*u and math.abs(right)<7.5*u
			else ahead > -82*t.k and ahead < 56*t.k and math.abs(right)<33*t.k
		local overRamp=ramp and t.boarding and math.abs(ahead+ramp.rear*u)<ramp.width*u/2+1
			and right<0 and right>-(ramp.hinge+ramp.reach)*u-3
		local byLegs=legs and geo and math.abs(ahead)<20*u and math.abs(right)<20*u
		if (overBody or overRamp or byLegs) and at.Y-Surfaces.ground(t.b.x,t.b.z)<(if geo then 32*u else 120*t.k) then
			return t
		end
	end
	return nil
end
HeroBody.aboard = function(at: Vector3, legs: boolean?): boolean
	return boarded(at, legs) ~= nil
end
-- The one a hero is up on, for the creeps that go up with him or after him: not one he only walks under.
Bugs.beastAt = function(at: Vector3)
	local t = boarded(at, true)
	return if t and t.geometry and at.Y - Surfaces.ground(at.X, at.Z) > 4 * t.geometry.unit then t else nil
end

-- Where to walk next on the way from (x, z) to (gx, gz): there itself if nothing tall is between, else the farthest point
-- in sight along the shortest way round. Where there's no room for it, it makes for the nearest spot it can reach.
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
local DETOUR = 15 -- cells round the two ends it looks for a way in
local function route(grid, x: number, z: number, gx: number, gz: number): (number, number)
	if clear(grid, x, z, gx, gz) then
		return gx, gz
	end
	local sx, sz, ex, ez = x // CELL, z // CELL, gx // CELL, gz // CELL
	local x0, x1, z0, z1 = math.min(sx, ex) - DETOUR, math.max(sx, ex) + DETOUR, math.min(sz, ez) - DETOUR, math.max(sz, ez) + DETOUR
	local queue, from = { { sx, sz } }, { [sx * 100003 + sz] = 0 } -- from: cell -> the queue index it was reached from
	local best, bestD = 1, (sx - ex) ^ 2 + (sz - ez) ^ 2
	local i = 1
	while queue[i] and bestD > 0 do
		local cx, cz = queue[i][1], queue[i][2]
		for _, d in DIRS do
			local nx, nz = cx + d[1], cz + d[2]
			local k = nx * 100003 + nz
			-- (from a spot too near something tall it may walk on to another: that's how it gets out)
			if not from[k] and nx >= x0 and nx <= x1 and nz >= z0 and nz <= z1 and (not wide(grid, nx, nz) or wide(grid, cx, cz)) then
				from[k] = i
				queue[#queue + 1] = { nx, nz }
				local dist = (nx - ex) ^ 2 + (nz - ez) ^ 2
				if dist < bestD then
					best, bestD = #queue, dist
				end
			end
		end
		i += 1
	end
	local at, nextX, nextZ = best, x, z
	while at ~= 0 do
		local c = queue[at]
		nextX, nextZ = (c[1] + 0.5) * CELL, (c[2] + 0.5) * CELL
		if clear(grid, x, z, nextX, nextZ) then
			break -- the farthest in sight
		end
		local before = from[c[1] * 100003 + c[2]]
		if before <= 1 then
			break -- none is: the first step out
		end
		at = before
	end
	return nextX, nextZ
end

-- The point t walks at on its way to (gx, gz). On the mega map the tall things are Nav's.
local function steer(t, gx: number, gz: number): (number, number)
	if Surfaces.aloft then
		t.nav = t.nav or { side = math.min(Nav.HALF, t.cfg.crush.Y) }
		local x, z = Nav.corner(t.nav, t.b.x, t.b.z, gx, gz)
		while (x - t.b.x) ^ 2 + (z - t.b.z) ^ 2 < (1.5 * CLOSE * t.k) ^ 2 and t.nav.pts and t.nav.i * 2 < #t.nav.pts do
			t.nav.i += 1 -- (nearer than that is there, for one so big: on to the next corner)
			x, z = Nav.corner(t.nav, t.b.x, t.b.z, gx, gz)
		end
		return x, z
	end
	return route(t.grid, t.b.x, t.b.z, gx, gz)
end

-- Hold a rival through a pass so two nearby opponents cannot cause oscillation.
local function broadside(t)
	if not t.armyGoal and t.name~="Elder Shellrazer" then return false end
	local b=t.b
	local rival=t.rival
	if rival and (rival.hp<=0 or (t.opponent and t.opponent.reserveRange)
		or (not t.armyGoal and (rival.x-b.x)^2+(rival.z-b.z)^2>(1.5*LENGTH)^2)) then
		rival,t.opponent=nil,nil
	end
	if not rival then
		local best=if not t.armyGoal then (1.25*LENGTH)^2 elseif Surfaces.aloft then 1500^2 else math.huge -- (the mega map's fronts are miles apart)
		for _,o in turtles do
			local other=o.b
			if not o.reserveRange and (o.name==t.name or (t.armyGoal and o.battery)) and other.faction~=b.faction and other.hp>0 then
				local d2=(other.x-b.x)^2+(other.z-b.z)^2
				if d2<best then rival,best,t.opponent=other,d2,o end
			end
		end
	end
	t.rival=rival
	if not rival then return false end
	local dx,dz=rival.x-b.x,rival.z-b.z
	local d=math.sqrt(dx*dx+dz*dz)
	if d>1.25*LENGTH then
		-- Bound the route search even across the grand battlefield.
		local step=math.min(600,d)/d
		local x,z=steer(t,b.x+dx*step,b.z+dz*step)
		t.way,t.passSpeed=Vector3.new(x,0,z),1
		return true
	end
	if d<.01 then dx,dz,d=t.fx,t.fz,1 end
	-- Opposing headings on the same circle. Close from afar and peel away inside gun range.
	local inward=math.clamp((d-.53*LENGTH)/(.24*LENGTH),-1.6,2)
	local scale=.55*LENGTH/(d*math.sqrt(1+inward*inward))
	local x,z=steer(t,b.x+(dz+dx*inward)*scale,b.z+(-dx+dz*inward)*scale)
	t.way=Vector3.new(x,0,z)
	t.passSpeed=math.clamp(.42+math.abs(inward)*.4,.42,1)
	return true
end

-- One tick's walk toward its way: it turns at its size's `turn`, and walks only as far as it faces where it's going.
-- Returns whether it moved.
local function walk(t, i: number, dt: number): boolean
	local b = t.b
	local speed, dx, dz = t.run or b.stats.speed, 0, -1
	if t.rival then speed*=t.passSpeed end
	if t.inZ then
		speed = Config.Turtle.speed -- in line with the deliveries, at their pace
		if b.z <= t.inZ then
			t.inZ = nil
		end
	else
		if not t.way then
			return false
		end
		dx, dz = t.way.X - b.x, t.way.Z - b.z
		local d = math.sqrt(dx * dx + dz * dz)
		if d < CLOSE * t.k then
			return false
		end
		dx, dz = dx / d, dz / d
		for j = 1, i - 1 do -- wait behind an earlier one that's in the way
			local o = turtles[j]
			local ahead, right = relative(t.fx, t.fz, o.b.x - b.x, o.b.z - b.z)
			if ahead > 0 and ahead < 65 * (t.k + o.k) and math.abs(right) < 31 * (t.k + o.k) then
				speed = 0
			end
		end
	end
	local ahead, right = relative(t.fx, t.fz, dx, dz)
	local a = math.clamp(math.atan2(right, ahead), -t.cfg.turn * dt, t.cfg.turn * dt)
	local c, s = math.cos(a), math.sin(a)
	t.fx, t.fz = t.fx * c - t.fz * s, t.fz * c + t.fx * s -- toward its right by a
	local go = speed * math.max(0, ahead) * dt
	b.x += t.fx * go
	b.z += t.fz * go
	return go > 0.05 or math.abs(a) > 0.001
end

-- Every enemy block (as one point) and loose enemy bug: { x, z, block or bug }.
local function enemies(faction, nearby)
	faction=faction or ALLY
	local out = {}
	for _, k in nearby or Bugs.blocks do
		if k.faction ~= faction and #k.members > 0 then
			table.insert(out, { x = k.cx, z = k.cz, block = k })
		end
	end
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction ~= faction and not b.block and not b.stats.static then
			table.insert(out, { x = b.x, z = b.z, bug = b })
		end
	end
	return out
end

-- Gaps in the frontline, lane by lane across it (the Swarm comes from -z): { at (its foremost enemies there), worth (how
-- many blocks we're short) }. Near the base only, unless the battle has a front of its own (Carnage).
local function gaps(foes, home, reach: number)
	local lanes = {}
	local function count(e): number
		return if e.block then #e.block.members else 1
	end
	for _, e in foes do
		if Bugs.front or (e.x - home.pos.X) ^ 2 + (e.z - home.pos.Z) ^ 2 < reach * reach then
			local i = e.x // W.lane
			local l = lanes[i] or { foes = {}, at = e, short = 0 }
			lanes[i] = l
			table.insert(l.foes, e)
			if e.z > l.at.z then
				l.at = e
			end
		end
	end
	for _, l in lanes do
		for _, e in l.foes do
			if l.at.z - e.z < W.depth then
				l.short += count(e)
			end
		end
	end
	local function friend(x: number, z: number, n: number)
		local l = lanes[x // W.lane]
		if l and math.abs(z - l.at.z) < W.depth then
			l.short -= n
		end
	end
	for _, k in Bugs.blocks do
		if k.faction == ALLY then
			friend(k.cx, k.cz, #k.members)
		end
	end
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction == ALLY and not b.block and not b.stats.girth then
			friend(b.x, b.z, 1)
		end
	end
	for _, r in Bugs.regiments do -- spread along its line
		if r.faction == ALLY then
			local n = math.max(1, math.ceil(math.abs(r.x2 - r.x1) / W.lane))
			for i = 1, n do
				local a = (i - 0.5) / n
				friend(r.x1 + (r.x2 - r.x1) * a, r.z1 + (r.z2 - r.z1) * a, r.count / n)
			end
		end
	end
	local out = {}
	for _, l in lanes do
		if l.short > 0 then
			table.insert(out, { at = Vector3.new(l.at.x, 0, l.at.z), worth = l.short / F.size })
		end
	end
	return out
end

-- The enemy nearest (x, z) within r of `at`.
local function nearest(foes, x: number, z: number, at: Vector3, r: number)
	local best, bestD = nil, math.huge
	for _, e in foes do
		if (e.x - at.X) ^ 2 + (e.z - at.Z) ^ 2 < r * r then
			local d = (e.x - x) ^ 2 + (e.z - z) ^ 2
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best
end

-- One spatial query per deployed hull per command pass. Only formations in
-- its projected path get a temporary sideways order. Both sides clear it.
local function clearPath(t,orders)
	local b,fx,fz = t.b,t.fx,t.fz
	local aheadLimit = LENGTH*.6 + b.stats.speed*4
	local width = LENGTH*.32
	local function steer(k,x,z)
		local ahead,right = relative(fx,fz,x-b.x,z-b.z)
		if ahead < -LENGTH*.53 or ahead > aheadLimit or math.abs(right)>width then return end
		local shift = (if right<0 then -1 else 1)*(width+25)-right
		orders[k] = Vector3.new(x-fz*shift,0,z+fx*shift)
	end
	for _,k in Bugs.spatial.query(b.x,b.z,aheadLimit+width,{}) do
		if k.army and k.army.clash and not k.forming and not k.gone and not k.broken and #k.members>0 then
			steer(k,k.cx,k.cz)
		end
	end
	for _,r in Bugs.regiments do
		if not r.gone and not r.routed then steer(r,(r.x1+r.x2)*.5,(r.z1+r.z2)*.5) end
	end
end

local function attackColumn(t)
	local b = t.b
	local goal = t.armyGoal
	local x,z,d2 = goal.X,goal.Z,if Surfaces.aloft then 1500^2 else math.huge
	if Bugs.spatial then
		local k,dist = Bugs.spatial.closest(b.faction,b.x,b.z)
		if k then x,z,d2 = k.cx,k.cz,dist end
	end
	for _,r in Bugs.regiments do
		if r.faction~=b.faction and not r.gone and not r.routed then
			local rx,rz=(r.x1+r.x2)*.5,(r.z1+r.z2)*.5
			local d=(rx-b.x)^2+(rz-b.z)^2
			if d<d2 then x,z,d2=rx,rz,d end
		end
	end
	local dx,dz=x-b.x,z-b.z
	local step=600/math.max(600,math.sqrt(dx*dx+dz*dz))
	x,z=steer(t,b.x+dx*step,b.z+dz*step)
	t.way=Vector3.new(x,0,z)
end

-- The General's orders, once a second: the most important jobs each get the War Turtle that's nearest, or already on
-- it; any left over guard the base.
local SAME = 90 -- studs: a job this near a turtle's last one is the same job, moved on
local function think(foes)
	local ordersByUnit = Bugs.shellOrders
	if ordersByUnit then table.clear(ordersByUnit) end
	for _,t in turtles do
		if t.armyGoal and not t.reserveRange and Bugs.spatial then
			ordersByUnit = ordersByUnit or {}
			clearPath(t,ordersByUnit)
		end
	end
	Bugs.shellOrders = ordersByUnit
	if not foes then
		for _,t in turtles do
			if not t.reserveRange and not broadside(t) then attackColumn(t) end
		end
		return
	end
	local home = Bugs.home or Bugs.stash
	local reach = home.radius + Config.General.threatRadius
	local jobs = if foes then gaps(foes, home, reach) else {}
	for i, at in Bugs.objectives do
		table.insert(jobs, { at = Vector3.new(at.X, 0, at.Z), worth = W.objective - i * 0.01 }) -- in their order
	end
	local function on(t, job): boolean
		return t.job ~= nil and (t.job - job.at).Magnitude < SAME
	end
	for _, j in jobs do
		for _, t in turtles do
			if on(t, j) then
				j.worth *= 1.5 -- seen through, unless something much worse comes up
				break
			end
		end
	end
	table.sort(jobs, function(a, b)
		return a.worth > b.worth
	end)
	local free = {}
	for _,t in turtles do if not t.armyGoal then table.insert(free,t) end end
	local orders = {}
	for _, j in jobs do
		if #free == 0 then
			break
		end
		local taken = false
		for _, at in orders do
			taken = taken or (at - j.at).Magnitude < SAME -- one's on its way there: a gap at an objective, or the next lane
		end
		if not taken then
			local best, bestD = 1, math.huge
			for i, t in free do
				local d = if on(t, j) then 0 else (j.at.X - t.b.x) ^ 2 + (j.at.Z - t.b.z) ^ 2
				if d < bestD then
					best, bestD = i, d
				end
			end
			orders[table.remove(free, best)] = j.at
		end
	end
	for i, t in turtles do
		local b = t.b
		if t.reserveRange or broadside(t) then continue end
		if t.armyGoal then
			attackColumn(t)
			continue
		end
		t.job = orders[t]
		local to, r = t.job, t.cfg.roam
		if not to then
			to, r = home.pos + Vector3.new((i - (#turtles + 1) / 2) * W.apart, 0, -home.radius - W.ahead), reach
		end
		-- On the spot (or on guard): over the nearest enemy round it.
		if not t.job or (to.X - b.x) ^ 2 + (to.Z - b.z) ^ 2 < r * r then
			local e = nearest(foes, b.x, b.z, if t.job then to else home.pos, r)
			if e then
				to = Vector3.new(e.x, 0, e.z)
			end
		end
		local x, z = route(t.grid, b.x, b.z, to.X, to.Z)
		t.way = Vector3.new(x, 0, z)
	end
end

-- Kills every enemy creep under a turtle that's walking: live ones on the ground, and block members kept as numbers.
local function crush(t)
	local b = t.b
	local function step(o, x: number, z: number)
		if under(t.cfg.crush, relative(t.fx, t.fz, x - b.x, z - b.z)) then
			local dealt = Bugs.hit(o, o.hp, math.huge) -- through any armor
			if t.master then
				Bugs.credit(t.master, o, dealt)
			end
		end
	end
	local r = t.cfg.crush.Magnitude + 1 -- past this no corner of it reaches: most of the field, and cheap to rule out
	local bx, bz, r2 = b.x, b.z, r * r
	for _, o in Bugs.list do
		local dx, dz = o.x - bx, o.z - bz
		if dx * dx + dz * dz < r2 and o.hp > 0 and o.faction ~= b.faction and o.s == 0 and not o.mount and not o.air and (o.hover or 0) < 3 and not o.stats.static and not o.stats.hero then
			step(o, o.x, o.z)
		end
	end
	local near = t.cfg.crush.Magnitude + F.files * F.spacing
	if t.armyGoal and #Bugs.regiments>0 then
		Bugs.regimentRows(b.faction,b.x,b.z,near,function(reg,first,last)
			for i=first,last do
				local m=reg.members[i]
				if m.hp>0 then step(m,Bugs.regimentSlot(reg,i)) end
			end
		end)
	end
	local candidates = if Bugs.spatial then Bugs.spatial.query(b.x,b.z,near,{},b.faction) else Bugs.blocks
	for _, k in candidates do
		if k.faction ~= b.faction and k.s == 0 and not k.flies and (k.cx - b.x) ^ 2 + (k.cz - b.z) ^ 2 < near * near then
			for _, m in k.members do
				if not m.live and m.hp > 0 and not m.stats.hero then
					step(m, Bugs.place(k, m.rank))
				end
			end
		end
	end
end

-- One of `foes` ({ d2 }) within `range`, or nil: the first from a random place in the list on.
local function pick(foes, range: number)
	local from = math.random(#foes)
	for n = 0, #foes - 1 do
		local e = foes[(from + n - 1) % #foes + 1]
		if e.d2 < range * range then
			return e
		end
	end
	return nil
end
do
	local close, far = { d2 = 100 }, { d2 = 10000 }
	for _ = 1, 10 do
		assert(pick({ far, close, far }, 50) == close, "a gun picks the enemy in its range")
	end
	assert(pick({ far }, 50) == nil, "a gun with no one in range holds fire")
end

-- Every gun that's ready, with an enemy on its side, in its range and a clear line to it, fires.
local function fire(t, now: number)
	local b = t.b
	for i, g in t.guns do
		local foes = t.sides[g.side]
		if now < t.ready[i] or not foes then
			continue
		end
		local s = t.cfg.guns[g.kind]
		local e = pick(foes, s.range)
		local target = e and (e.bug or e.block.members[math.random(math.max(1, #e.block.members))])
		t.ready[i] = now + 0.3 -- no shot: another look soon
		if target and target.hp > 0 then
			local m = g.muzzle -- its -Z is ahead, its +X to the right
			local from = Vector3.new(b.x - t.fx * m.Z - t.fz * m.X, Surfaces.ground(b.x, b.z) + m.Y, b.z - t.fz * m.Z + t.fx * m.X)
			local aim = Bugs.aimOf(target)
			if Surfaces.clear(from, aim) then
				Bugs.shoot(if t.master then Bugs.owned(s, t.master) else s, b.faction, from, aim, target, true)
				t.ready[i] = now + s.cooldown * (0.8 + 0.4 * math.random()) -- so they don't all go off at once
			end
		end
	end
end

-- Every War Turtle for the clients, ten times a second: where each is in a buffer, 24 bytes apiece (id, x, y, z, yaw (models face -Z), share
-- of its health left), and a card with the rest (id, name, weapons, boarding, owner, ours) only when that changes, and once a second for
-- whoever has just come. WarTurtles.client.luau puts them together again.
local carded, cardsAt = {}, 0 -- by id: the card everyone has, as text; and when they all go out next
local volleyPhase=0
local function tell()
	if #turtles == 0 and not told then
		return
	end
	local now = workspace:GetServerTimeNow()
	local all = now >= cardsAt
	if all then
		cardsAt = now + 1
		table.clear(carded)
	end
	local places, cards = buffer.create(#turtles * 24), nil
	for i, t in turtles do
		local b = t.b
		local at = (i - 1) * 24
		buffer.writeu32(places, at, b.id)
		buffer.writef32(places, at + 4, b.x)
		buffer.writef32(places, at + 8, Surfaces.ground(b.x, b.z) + (b.hover or 0))
		buffer.writef32(places, at + 12, b.z)
		buffer.writef32(places, at + 16, math.atan2(-t.fx, -t.fz))
		buffer.writef32(places, at + 20, math.max(0, b.hp) / b.stats.hp)
		local card = { b.id, t.name or b.stats.name, t.code or "", t.boarding or false, t.owner or false, b.faction == ALLY }
		local text = `{card[2]} {card[3]} {card[4]} {card[5]} {card[6]}`
		if carded[b.id] ~= text then
			carded[b.id] = text
			cards = cards or {}
			table.insert(cards, card)
		end
	end
	told = #turtles > 0 -- once more when the last is gone
	remote:FireAllClients(now, places, cards)
end

local actions={}
-- Every simulation tick, after Bugs.step.
function WarTurtle.tick(dt: number, now: number)
	for i = #turtles, 1, -1 do
		local owner=turtles[i].owner
		if owner then
			local player=players:GetPlayerByUserId(owner)
			if not player or not player:GetAttribute("Mode") then turtles[i].b.hp=0 end
		end
		if turtles[i].b.hp <= 0 then
			local personal=turtles[i].personal
			if personal then respawnAt[personal]=now+Config.Turtle.every end
			table.remove(turtles, i)
		end
	end
	if Bugs.combatPaused or #turtles==0 then Bugs.shellOrders=nil end
	if Bugs.combatPaused then
		for _,t in turtles do t.boarding=t.b.faction==ALLY and t.battery~=nil end
	end
	if #turtles > 0 and not Bugs.combatPaused then
		local foes = nil
		if now >= thinkAt then
			thinkAt = now + 1
			-- Army Shellrazers have their own orders. Build global defensive jobs
			-- only if a free turtle can actually take one.
			for _,t in turtles do
				if not t.armyGoal then foes = enemies(); break end
			end
			think(foes)
		end
		for i, t in turtles do
			local b = t.b
			if b.hover then
				continue -- still on the ramp of the turtle that brought it (Turtles.tick moves it)
			end
			t.boarding=t.battery~=nil and not t.inZ and ReplicatedStorage:GetAttribute("UpgradeOpen")==true
			if t.boarding then
				t.resume=now+1.6
				continue
			end
			if not t.reserveRange and now >= (t.resume or 0) and walk(t, i, dt)
				and (not t.armyGoal or now >= (t.crushAt or 0)) then
				t.crushAt=now+.2
				crush(t)
			end
			-- Phase the initial salvo across five simulation ticks, including after deployment.
			if t.armyGoal and not t.aimStarted then
				t.aimStarted=true
				t.aimAt=now+volleyPhase*.1
				volleyPhase=(volleyPhase+1)%5
			end
			local scan=now>=t.aimAt
			if scan then
				t.aimAt = now + AIM
				if t.battery and not Battery.ready(t,now) then
					Battery.step(t,now,false,actions) -- trained shots need no fresh scan
					continue
				end
				if t.reserveRange then
					-- Share one nearby formation across the artillery rooms for this salvo.
					local closest,block=t.reserveRange^2,nil
					if Bugs.spatial then
						block=Bugs.spatial.artillery(b.faction,b.x,b.z,t.reserveRange)
					else
						for _,k in Bugs.blocks do
							if k.faction==b.faction or k.gone or #k.members==0 then continue end
							local d=(k.cx-b.x)^2+(k.cz-b.z)^2
							if d<closest then closest,block=d,k end
						end
					end
					t.sides=if block then {{{block=block}}} else {}
					Battery.step(t,now,true,actions)
					continue
				end
				local range = if t.battery then 230+8*t.geometry.unit else t.cfg.range
				local range2 = range*range
				-- Recycle the previous scan's records, retaining no old enemies.
				local pool=t.contactPool or {}
				t.contactPool=pool
				for _,list in t.sides or {} do
					for _,entry in list do
						entry.bug,entry.block=nil,nil
						table.insert(pool,entry)
					end
				end
				t.sides = {}
				local function consider(x,z,bug,block)
					local ex,ez=x-b.x,z-b.z
					local d2=ex*ex+ez*ez
					if d2>=range2 then return end
					local side=sideOf(relative(t.fx,t.fz,ex,ez))
					local list=t.sides[side]
					if not list then list={}; t.sides[side]=list end
					local entry=table.remove(pool) or {}
					entry.d2,entry.bug,entry.block=d2,bug,block
					list[#list+1]=entry
				end
				-- Reject distant candidates before allocating target records.
				if Bugs.spatial then
					t.scanBuffer=t.scanBuffer or {}
					table.clear(t.scanBuffer)
					for _,k in Bugs.spatial.query(b.x,b.z,range,t.scanBuffer,b.faction) do
						if k.faction~=b.faction and #k.members>0 then consider(k.cx,k.cz,nil,k) end
					end
					table.clear(t.scanBuffer)
					for _,o in Bugs.list do
						if o.hp>0 and o.faction~=b.faction and not o.block and not o.stats.static then
							consider(o.x,o.z,o,nil)
						end
					end
				else
					local targets = if b.faction == ALLY then foes or enemies() else enemies(b.faction)
					for _,e in targets do consider(e.x,e.z,e.bug,e.block) end
				end
				if t.armyGoal and #Bugs.regiments>0 then
					-- Sample one actual gun target per nearby regiment, on the battery scan.
					local sampled = {}
					Bugs.regimentRows(b.faction,b.x,b.z,range,function(reg,first,last)
						if sampled[reg] or first>last then return end
						local i = (first+last)//2
						local m = reg.members[i]
						local x,z = Bugs.regimentSlot(reg,i)
						if m.hp>0 and (x-b.x)^2+(z-b.z)^2<range^2 then
							sampled[reg]=true
							consider(x,z,m,nil)
						end
					end)
				end
			end
			if t.battery then Battery.step(t,now,scan,actions) else fire(t,now) end
		end
	end
	Battery.flush(actions)
	tell()
end

return WarTurtle
