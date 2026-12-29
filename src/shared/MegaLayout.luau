-- Where everything stands on Revelation's mega map (docs/revelation-plan.md, sections 6 and 7): three fronts side by
-- side (x), each four sectors deep. The attackers come from +z, the capital is at -z. Numbers only, no parts:
-- MegaMap.luau builds it. The middle of the map is 0, 0.
local MegaLayout = {}

MegaLayout.FRONTS, MegaLayout.SECTORS = 3, 4
MegaLayout.FRONT, MegaLayout.SECTOR = 20000, 13000 -- a front's width, a sector's depth
MegaLayout.WIDTH, MegaLayout.DEPTH = MegaLayout.FRONTS * MegaLayout.FRONT, MegaLayout.SECTORS * MegaLayout.SECTOR
local HILL_R = 1000 -- hills are caps of balls this big, sunk in the ground (a part is at most 2048 across)
local COVER = 400 -- one block of cover to each square this wide
local EDGE, SIDE = 700, 1400 -- forts and hills keep this far inside their sector, and inside their front: hiveliners land on the lines between fronts

-- medium is the real fortress inside its perimeter walls. shortcut: the others are grey boxes until they're designed.
MegaLayout.FORTS = {
	light = Vector3.new(60, 25, 60), medium = Vector3.new(464, 111, 464),
	large = Vector3.new(460, 360, 460), huge = Vector3.new(1380, 900, 1380),
}
local function reach(kind: string): number -- from its middle to a corner
	return MegaLayout.FORTS[kind].X * math.sqrt(0.5)
end

-- How far from a fort's middle a marching army begins to give way, and how near it ever comes (March.luau).
function MegaLayout.room(kind: string): (number, number)
	local near = reach(kind) + 120
	return near * 1.6, near
end

-- The hiveliners (docs/revelation-plan.md section 2): five a side, three in the air and two landed. Heights are of the hull's axis.
MegaLayout.HULL = { radius = 810, length = 4860 } -- with HiveGuns.SCALE
MegaLayout.RAMP = 400 -- how far the ramps at a landed one's ends reach
local REAR = 4500 -- one landed in its side's own last sector lies this far behind the middle

-- Hiveliners land across the line between two fronts, an end in each. Is x, z within `gap` of such a place, or of the ground before its ends?
local function pad(x: number, z: number, gap: number): boolean
	if math.abs(math.abs(x) - MegaLayout.FRONT / 2) > MegaLayout.HULL.length / 2 + MegaLayout.RAMP + 200 + gap then
		return false
	end
	local edge = (MegaLayout.SECTORS - 1) / 2 * MegaLayout.SECTOR + REAR
	local near = math.abs(math.abs(z) - edge)
	for sector = 1, MegaLayout.SECTORS do
		near = math.min(near, math.abs(z - ((MegaLayout.SECTORS + 1) / 2 - sector) * MegaLayout.SECTOR))
	end
	return near < MegaLayout.HULL.radius + gap
end

-- The sector's middle.
function MegaLayout.middle(front: number, sector: number): (number, number)
	return (front - (MegaLayout.FRONTS + 1) / 2) * MegaLayout.FRONT, ((MegaLayout.SECTORS + 1) / 2 - sector) * MegaLayout.SECTOR
end

-- Forts and hills of the whole map, the same for the same seed. The extra forts stand on a front picked at random.
function MegaLayout.new(seed: number)
	local r = seed % 2147483646 + 1
	local function random(lo: number, hi: number): number
		r = r * 48271 % 2147483647
		return lo + (hi - lo) * r / 2147483647
	end
	local function pick(): number
		return math.floor(random(1, 3.999))
	end
	local layout = { forts = {}, hills = {}, random = random }
	local function inside(front: number, sector: number, more: number?): (number, number)
		local x, z = MegaLayout.middle(front, sector)
		local w, d = MegaLayout.FRONT / 2 - SIDE - (more or 0), MegaLayout.SECTOR / 2 - EDGE - (more or 0)
		return x + random(-w, w), z + random(-d, d)
	end
	-- gap: from a fort's middle, and `edge` from its corners
	local function clear(x: number, z: number, gap: number, edge: number): boolean
		for _, f in layout.forts do
			if (f.x - x) ^ 2 + (f.z - z) ^ 2 < math.max(gap, reach(f.kind) + edge) ^ 2 then
				return false
			end
		end
		return true
	end
	local function fort(kind: string, front: number, sector: number)
		local x, z
		repeat
			x, z = inside(front, sector, if kind == "huge" then 400 else 0)
		until clear(x, z, 1200, reach(kind) + 300) and not pad(x, z, (MegaLayout.room(kind)))
		table.insert(layout.forts, { kind = kind, front = front, sector = sector, x = x, z = z })
	end
	for _ = 1, 2 do
		fort("light", pick(), 1)
	end
	for front = 1, 3 do
		fort("light", front, 2)
		fort("medium", front, 3)
		fort("large", front, 4)
	end
	fort("medium", pick(), 2)
	fort("large", pick(), 3)
	fort("huge", pick(), 4)
	for front = 1, 3 do
		for sector = 1, 4 do
			for _ = 1, 40 do
				local x, z = inside(front, sector)
				if clear(x, z, 1000, 640) then -- forts stand on flat ground
					local h = random(40, 200)
					if not pad(x, z, 640) then
						table.insert(layout.hills, { x = x, z = z, h = h })
					end
				end
			end
		end
	end
	return layout
end

-- The ground's height over the flat.
function MegaLayout.height(layout, x: number, z: number): number
	local top = 0
	for _, hill in layout.hills do
		local d2 = (hill.x - x) ^ 2 + (hill.z - z) ^ 2
		if d2 < HILL_R * HILL_R then
			top = math.max(top, math.sqrt(HILL_R * HILL_R - d2) - HILL_R + hill.h)
		end
	end
	return top
end
MegaLayout.HILL_R = HILL_R

-- A sector's three capture points, side by side between the two armies: on the middle of the sector, or as near it as there's room beside
-- the forts. Heights are over the ground's 0.
function MegaLayout.points(layout, front: number, sector: number): { Vector3 }
	local mx, z = MegaLayout.middle(front, sector)
	for i = 0, 40 do
		local x = mx + (i + 1) // 2 * 250 * (if i % 2 == 0 then 1 else -1)
		local free = true
		for _, f in layout.forts do
			local gap = if f.kind == "light" then 1000 else reach(f.kind) + 1300
			free = free and (f.x - x) ^ 2 + (f.z - z) ^ 2 > gap ^ 2
		end
		if free then
			local out = {}
			for k = -1, 1 do
				local px = x + k * MegaLayout.APART
				table.insert(out, Vector3.new(px, MegaLayout.height(layout, px, z), z))
			end
			return out
		end
	end
	error("no room for capture points")
end
MegaLayout.APART = 750 -- between two of them

-- A sector's cover: { x, y (its foot), z, size, turn }. The same every time for the same sector.
function MegaLayout.cover(layout, seed: number, front: number, sector: number)
	local random = MegaLayout.new(seed + front * 100 + sector).random
	local mx, mz = MegaLayout.middle(front, sector)
	local x0, z0 = mx - MegaLayout.FRONT / 2, mz - MegaLayout.SECTOR / 2
	local points = MegaLayout.points(layout, front, sector)
	local out = {}
	for ix = 0, MegaLayout.FRONT // COVER - 1 do
		for iz = 0, MegaLayout.SECTOR // COVER - 1 do
			local x, z = x0 + (ix + random(0.2, 0.8)) * COVER, z0 + (iz + random(0.2, 0.8)) * COVER
			local size, turn = Vector3.new(random(20, 110), random(8, 50), random(20, 110)), random(0, math.pi)
			local free = not pad(x, z, 100)
			for _, p in points do
				free = free and (p.X - x) ^ 2 + (p.Z - z) ^ 2 > 150 ^ 2
			end
			for _, f in layout.forts do
				if (f.x - x) ^ 2 + (f.z - z) ^ 2 < math.max(500, reach(f.kind) + 120) ^ 2 then
					free = false
				end
			end
			if free then
				table.insert(out, { x = x, y = MegaLayout.height(layout, x, z), z = z, size = size, turn = turn })
			end
		end
	end
	return out
end

-- live: each front's live sector (5 once its last has fallen). May this front take its sector? No front gets more than one ahead.
function MegaLayout.mayTake(live: { number }, front: number): boolean
	return live[front] <= MegaLayout.SECTORS and live[front] <= math.min(unpack(live))
end

-- Which sectors stand in full: the live one, the next (made ready before its front opens) and the last one taken.
function MegaLayout.wanted(live: { number }, front: number, sector: number): boolean
	return math.abs(sector - live[front]) <= 1
end

local R = MegaLayout.HULL.radius
local LOW, HIGH = 4000, 6500 -- the attackers fly under the defenders, so neither runs into the other
local BACK = 4875 -- how far behind the middle of its front's live sector one in the air stays
local HOP = 500 -- how high a landed one lifts to move up, still under the ones in the air

-- Where each belongs with the fronts as they are: attackers 1 to 3 over the fronts, 4 and 5 landed between them; then
-- the defenders the same. The landed attackers follow the slower front beside them, a sector behind it; the landed defenders wait a
-- sector ahead of the faster one, and take off once a front is through.
function MegaLayout.posts(live: { number }): { Vector3 }
	local out = {}
	local function z(sector: number): number
		return (select(2, MegaLayout.middle(1, sector)))
	end
	for _, side in { 1, -1 } do
		for front = 1, 3 do
			table.insert(out, Vector3.new(MegaLayout.middle(front, 1), if side == 1 then LOW else HIGH, z(live[front]) + side * BACK))
		end
		for i = 1, 2 do
			local x = (i - 1.5) * MegaLayout.FRONT
			local slow, fast = math.min(live[i], live[i + 1]), math.max(live[i], live[i + 1])
			table.insert(out, if side == 1 then Vector3.new(x, R, math.min(z(slow - 1), z(1) + REAR))
				elseif fast <= MegaLayout.SECTORS then Vector3.new(x, R, math.max(z(fast + 1), z(MegaLayout.SECTORS) - REAR))
				else Vector3.new(x, HIGH, z(fast) - BACK))
		end
	end
	return out
end

-- Where a hiveliner is, k (0 to 1) of the way through its flight.
function MegaLayout.flight(from: Vector3, to: Vector3, k: number): Vector3
	k = math.clamp(k, 0, 1)
	k = k * k * (3 - 2 * k)
	local p = from + (to - from) * k
	return if from.Y == R and to.Y == R then p + Vector3.new(0, HOP * math.sin(math.pi * k), 0) else p
end

-- The same as the hull's frame, its nose along -z. In the air it points at the enemy; landed it lies across, turning on the way.
function MegaLayout.hull(attacks: boolean, from: Vector3, to: Vector3, k: number): CFrame
	local s = math.clamp(k, 0, 1)
	s = s * s * (3 - 2 * s)
	local a, b = if from.Y == R then 1 else 0, if to.Y == R then 1 else 0
	return CFrame.new(MegaLayout.flight(from, to, k)) * CFrame.Angles(0, (if attacks then 0 else math.pi) + math.pi / 2 * (a + (b - a) * s), 0)
end

-- A Shellrazer's drop, in seconds after the hiveliner is over the spot: it tucks into its shell, the doors open under it, it
-- falls, lies there, and stands up. The doors stay open for `open`.
MegaLayout.DROP = { tuck = 2, doors = 1, fall = 5, rest = 1.2, stand = 4, open = 20 }
local D = MegaLayout.DROP
MegaLayout.RELEASE = D.tuck + D.doors
MegaLayout.LAND = MegaLayout.RELEASE + D.fall
MegaLayout.UP = MegaLayout.LAND + D.rest + D.stand

-- t seconds in: how far it's tucked (0 to 1), how much of the way down it has come (0 to 1), and how far the doors are open.
function MegaLayout.drop(t: number): (number, number, number)
	local tuck = if t < MegaLayout.LAND + D.rest then t / D.tuck else 1 - (t - MegaLayout.LAND - D.rest) / D.stand
	local down = math.clamp((t - MegaLayout.RELEASE) / D.fall, 0, 1) ^ 2
	local doors = math.min((t - D.tuck) / D.doors, 1 - (t - MegaLayout.RELEASE - D.open) / D.doors)
	return math.clamp(tuck, 0, 1), down, math.clamp(doors, 0, 1)
end

-- Why a Shellrazer can't be dropped at x, z (nil: it can). landed: the hiveliners' places.
MegaLayout.CRUSH = 200 -- studs round the spot it flattens
function MegaLayout.noDrop(layout, live: { number }, hulls: { Vector3 }, x: number, z: number): string?
	if math.abs(x) > MegaLayout.WIDTH / 2 - MegaLayout.CRUSH or math.abs(z) > MegaLayout.DEPTH / 2 - MegaLayout.CRUSH then
		return "That's off the map."
	end
	local front = math.floor((x + MegaLayout.WIDTH / 2) / MegaLayout.FRONT) + 1
	local sector = math.floor((MegaLayout.DEPTH / 2 - z) / MegaLayout.SECTOR) + 1
	if sector > live[front] then
		return "That sector isn't open yet. Push the front first."
	end
	for _, p in hulls do
		if p.Y < 2 * R and math.abs(p.X - x) < MegaLayout.HULL.length / 2 + MegaLayout.CRUSH and math.abs(p.Z - z) < R + MegaLayout.CRUSH then
			return "A hiveliner has landed there."
		end
	end
	for _, f in layout.forts do
		if f.kind ~= "light" and math.max(math.abs(f.x - x), math.abs(f.z - z)) < MegaLayout.FORTS[f.kind].X / 2 + MegaLayout.CRUSH then
			return "That fort is too big to crush."
		end
	end
	return nil
end

return MegaLayout
