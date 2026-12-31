--!native
--!optimize 2
-- The hides of the war beasts (Shellrazer.build's rig.hide), which heroes and creeps that climb (Keywords.climbs) scale.
-- A beast walks, so it's in no Surfaces list: its hide is a few round shapes that move with its limbs, and whoever is on it
-- keeps to the nearest point of them. Heroes: HeroClimb.client, on the limbs as drawn. Creeps: server Scaling.luau, on the
-- beast standing square, and BugView draws them on the drawn limbs.
-- A piece: { group, cf, half, round, rest }: its limb (a key of rig.motions), its middle there and half its size, in studs;
-- round: an ellipsoid (a body), else a box with rounded edges; rest: its place on the beast standing square (the server's).
-- shortcut: necks, heads and jaws are left out: you pass through them. Add them to rig.hide if anyone wants to stand there.
local Scale = {}

Scale.ID = 65535 -- the "surface" (HeroSurface, BugNet's onto) of who's on a beast; no map has so many
Scale.TOP = 0.6 -- a normal at least this upright is a top: you walk there, and climb the rest
Scale.beasts = {} -- the client's (WarTurtles.client): id -> { rig, base, ... }

-- How far l (in the piece's space) is outside it, less than 0 inside, and which way is out.
local function out(e, l: Vector3): (number, Vector3)
	local h = e.half
	if e.round then
		local ax, ay, az = l.X / h.X, l.Y / h.Y, l.Z / h.Z
		local k0 = math.sqrt(ax * ax + ay * ay + az * az)
		if k0 < 1e-3 then
			return -math.min(h.X, h.Y, h.Z), Vector3.yAxis
		end
		local n = Vector3.new(ax / h.X, ay / h.Y, az / h.Z)
		local k1 = n.Magnitude
		return k0 * (k0 - 1) / k1, n / k1
	end
	local r = math.min(h.X, h.Y, h.Z) * 0.4
	local qx, qy, qz = math.abs(l.X) - h.X + r, math.abs(l.Y) - h.Y + r, math.abs(l.Z) - h.Z + r
	local sx, sy, sz = if l.X < 0 then -1 else 1, if l.Y < 0 then -1 else 1, if l.Z < 0 then -1 else 1
	local ox, oy, oz = math.max(qx, 0), math.max(qy, 0), math.max(qz, 0)
	local d = math.sqrt(ox * ox + oy * oy + oz * oz)
	if d > 1e-4 then
		return d - r, Vector3.new(sx * ox / d, sy * oy / d, sz * oz / d)
	elseif qx >= qy and qx >= qz then
		return qx - r, Vector3.new(sx, 0, 0)
	elseif qy >= qz then
		return qy - r, Vector3.new(0, sy, 0)
	end
	return qz - r, Vector3.new(0, 0, sz)
end

-- Where piece e is. motions: the drawn limbs' (world); nil: standing square, in the beast's own space.
function Scale.frame(e, motions): CFrame
	return if motions then motions[e.group] * e.cf else e.rest
end

-- The hide nearest to p: how far it is (less than 0 inside), which way is out of it, and the piece.
function Scale.nearest(hide, motions, p: Vector3): (number, Vector3, any)
	local best, normal, piece = math.huge, Vector3.yAxis, nil
	for _, e in hide do
		local f = Scale.frame(e, motions)
		if (p - f.Position).Magnitude - e.half.Magnitude < best then
			local d, n = out(e, f:PointToObjectSpace(p))
			if d < best then
				best, normal, piece = d, f:VectorToWorldSpace(n), e
			end
		end
	end
	return best, normal, piece
end

-- The point of the hide by p, which way is out of it there, and the piece.
function Scale.onto(hide, motions, p: Vector3): (Vector3, Vector3, any)
	local n, e
	for _ = 1, 5 do
		local d
		d, n, e = Scale.nearest(hide, motions, p)
		p -= n * d
		if math.abs(d) < 0.02 then
			break
		end
	end
	return p, n, e
end

-- From p on the hide, where n is out, `dist` studs over it toward `dir`.
function Scale.move(hide, motions, p: Vector3, n: Vector3, dir: Vector3, dist: number): (Vector3, Vector3, any)
	local e
	local steps = math.ceil(dist)
	for _ = 1, steps do
		local along = dir - n * dir:Dot(n)
		if along.Magnitude < 0.05 then
			break
		end
		p, n, e = Scale.onto(hide, motions, p + along.Unit * (dist / steps))
	end
	return p, n, e
end

-- Where a creep the server has at p is on the beasts as they're drawn: there, which way is out, and the beast. p itself, upright, by none.
function Scale.skin(p: Vector3): (Vector3, Vector3, any)
	for _, t in Scale.beasts do
		if t.rig and t.base and (t.base.Position - p).Magnitude < t.rig.unit * 25 then
			local d, n = Scale.nearest(t.rig.hide, t.rig.motions, p)
			if math.abs(d) < t.rig.unit * 2 then -- (a leg swings that far from where the server has it)
				return p - n * d, n, t
			end
		end
	end
	return p, Vector3.yAxis, nil
end

-- A creep's way over a beast standing square, `dist` studs of it: out from under it, up its sides, and over its top to
-- `goal`, down and up again where something lies between (a knee and the body, two floors), stopping at the outer edge.
-- Returns where it is then, and which way is out.
function Scale.climb(hide, p: Vector3, n: Vector3, goal: Vector3, dist: number): (Vector3, Vector3)
	local steps = math.ceil(dist)
	for _ = 1, steps do
		local to = Vector3.new(goal.X - p.X, 0, goal.Z - p.Z)
		local far = to.Magnitude
		local low = p.Y < goal.Y / 2
		local dir
		local down = false
		if n.Y < -0.1 then
			dir = Vector3.new(if p.X < 0 then -1 else 1, 0, 0)
		elseif n.Y < Scale.TOP then
			down = not low and far > 1 and n:Dot(to / far) > 0.3
			dir = if down then (to / far - Vector3.yAxis).Unit else Vector3.yAxis
		elseif low then -- on a hoof or a toe: to the limb over it
			local near, over = math.huge, Vector3.zero
			for _, e in hide do
				local by = e.rest.Position - p
				if by.Y > 1 and by.Magnitude < near then
					near, over = by.Magnitude, by
				end
			end
			dir = Vector3.new(over.X, 0.1, over.Z).Unit
		elseif far <= 1 then
			break
		else
			dir = to / far
		end
		local q, m
		if down then -- off this side as well as down it, so it isn't caught where it meets the next
			q, m = Scale.onto(hide, nil, p + dir * (dist / steps))
		else
			q, m = Scale.move(hide, nil, p, n, dir, dist / steps)
		end
		if n.Y >= Scale.TOP and m.Y > -0.1 and q.Y - p.Y < 0.1 and (q - p):Dot(dir) < dist / steps / 2 and q.Y > p.Y - 0.1 then -- up against a side: onto it
			q, m = Scale.onto(hide, nil, p + dir + Vector3.yAxis)
		elseif not low and n.Y >= Scale.TOP and m.Y < Scale.TOP and q.Y < p.Y and p.X * dir.X + p.Z * dir.Z > 0 then
			break -- the outer edge
		end
		p, n = q, m
	end
	return p, n
end

do -- self-check: up a leg, round the overhang and onto the top of a body on it
	local hide = {
		{ group = "leg", cf = CFrame.new(0, 5, 0), rest = CFrame.new(0, 5, 0), half = Vector3.new(2, 7, 2) },
		{ group = "body", cf = CFrame.new(0, 14, 0), rest = CFrame.new(0, 14, 0), half = Vector3.new(8, 4, 8), round = true },
	}
	local d, n = Scale.nearest(hide, nil, Vector3.new(5, 5, 0))
	assert(math.abs(d - 3) < 1e-3 and n.X > 0.99, "Scale: beside the leg")
	local p
	p, n = Scale.onto(hide, nil, Vector3.new(5, 2, 0))
	for _ = 1, 40 do
		p, n = Scale.climb(hide, p, n, Vector3.new(0, 18, 0), 1)
	end
	assert(math.abs(p.X) <= 1.1 and p.Y > 17.8 and n.Y > 0.9, "Scale: up the leg and onto the back")
	local moved = { leg = CFrame.new(100, 0, 0), body = CFrame.new(100, 0, 0) }
	assert(select(3, Scale.nearest(hide, moved, Vector3.new(105, 5, 0))) == hide[1], "Scale: the limbs as they are now")
end

return Scale
