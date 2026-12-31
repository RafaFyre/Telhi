-- Creeps on war beasts: a live one that climbs (Keywords.climbs) runs to a foot, goes up over the hide (Scale.climb) and rides
-- along, up there with its hero or biting the beast it is on. Bugs.luau says who goes up and when; it leaps down by itself.
-- On one, b.mount = { t (the beast, as in WarTurtle.luau), p, n: its spot on the hide and which way is out, in the beast's space },
-- b.x, b.z are kept up to date, and b.hover is its height over the ground.
-- shortcut: creeps on a beast don't bump each other, as bugs on walls don't; they spread over its back by id.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Scale = require(ReplicatedStorage.Shared.Scale)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Climb = require(ReplicatedStorage.Shared.Climb)

local Scaling = {}

local GRAB = 3 -- studs from a leg it gets on
local BACK = 15.2 -- units up: the floors on its back
local LEAP, HOP = 20, 15 -- studs a second out and up as it leaps down

local function standing(t): CFrame
	local x, z = t.b.x, t.b.z
	return CFrame.new(x, Surfaces.ground(x, z) + (t.b.hover or 0), z) * CFrame.Angles(0, math.atan2(-t.fx, -t.fz), 0)
end

local function put(b, base: CFrame)
	local w = base * b.mount.p
	b.x, b.z = w.X, w.Z
	b.hover = math.max(0, w.Y - Surfaces.ground(w.X, w.Z))
end

-- Down off it, in a soft fall.
function Scaling.drop(b)
	local t, h = b.mount.t, b.hover or 0
	local dx, dz = b.x - t.b.x, b.z - t.b.z
	local d = math.max(0.01, math.sqrt(dx * dx + dz * dz))
	b.mount, b.hover = nil, nil
	b.air = { vx = dx / d * LEAP, vz = dz / d * LEAP, vy = HOP, h = h, bowled = {}, top = h, soft = true }
end

-- Along with its beast. If that's dead, it falls off.
function Scaling.carry(b)
	if b.mount.t.b.hp <= 0 then
		Scaling.drop(b)
	else
		put(b, standing(b.mount.t))
	end
end

-- Gets b on beast t if it's by a leg. Else the foot nearest to it, to run to.
function Scaling.board(b, t): Vector3?
	local g, base = t.geometry, standing(t)
	local at = base:PointToObjectSpace(Vector3.new(b.x, Surfaces.ground(b.x, b.z) + 2, b.z))
	if Scale.nearest(g.hide, nil, at) <= GRAB then
		local p, n = Scale.onto(g.hide, nil, at)
		b.mount = { t = t, p = p, n = n }
		put(b, base)
		return nil
	end
	local foot, near = at, math.huge
	for _, f in g.feet do
		local d = (f.X - at.X) ^ 2 + (f.Z - at.Z) ^ 2
		if d < near then
			foot, near = f, d
		end
	end
	return base * foot
end

-- `dist` studs over it toward goal (world), or to its own spot on the back.
function Scaling.step(b, goal: Vector3?, dist: number)
	local m = b.mount
	local base, u = standing(m.t), m.t.geometry.unit
	local to
	if goal then
		to = base:PointToObjectSpace(goal)
	else
		local a, r = b.id * 2.4, u * (0.5 + b.id % 7 / 2)
		to = Vector3.new(math.cos(a) * r, BACK * u, math.sin(a) * r)
	end
	m.p, m.n = Scale.climb(m.t.geometry.hide, m.p, m.n, to, dist * (if m.n.Y < Scale.TOP then Climb.SPEED[Surfaces.WALL] else 1))
	put(b, base)
end

return Scaling
