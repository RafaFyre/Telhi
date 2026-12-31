-- Where Revelation's armies are to stand (docs/revelation-plan.md section 5): each front's line, and who answers which order. The soldiers themselves are the
-- game's own, near and far (server MegaArmy.luau); here a division of them is one record: { side, front, home (its place in the line), order, spot (where that
-- sent it), x, z (where it is), men, dead }. Nothing here moves anybody.
-- They come out of the landed hives by the ramps: March.deck is the floor they walk on there, March.ENDS which end feeds which front.
-- Heights are over the mega map's ground.
local Layout = require(script.Parent.MegaLayout)

local March = {}

March.SOLDIERS = 10000 -- to a division
March.BEAST = 50000 -- soldiers to one lobby beast
March.BEASTS = { "Elder Shellrazer", "Adult Shellrazer", "Juvenile Shellrazer" }
local WIDE, DEEP = 1040, 320 -- a division and the room round it
March.WIDE = WIDE
local FILES = 9 -- divisions side by side in a front's line; more stand deeper
local GAP = 150 -- from the middle of the sector to each side's first rank: near enough to fight across the capture points
local KEEP = 0.3 -- of a wing the AI general never sends away

local INSIDE = Layout.HULL.radius - 30 -- its axis to its floor (HivelinerModel: 780)
March.LANES = { 0, -1, 1, -2, 2 } -- the five plates of its floor they walk on, the lowest first
local PLATE = math.rad(15)
-- A lane's way from the axis across the hull, and its floor's height.
function March.lane(i: number): (number, number)
	return INSIDE * math.sin(i * PLATE), Layout.HULL.radius - INSIDE * math.cos(i * PLATE)
end

-- The ends that feed each front: { which of the side's two landed hives, the way out along x }.
March.ENDS = { { { 1, -1 } }, { { 1, 1 }, { 2, -1 } }, { { 2, 1 } } }
-- How high the floor and the ramps of a hive landed at 0, 0 are over the ground at x, z; nil beside them. (HivelinerModel draws them.)
local INNER, OUTER = Layout.HULL.length / 2 - 40, Layout.HULL.length / 2 + Layout.RAMP
function March.deck(x: number, z: number): number?
	x = math.abs(x)
	if x >= OUTER or math.abs(z) > 500 then
		return nil
	end
	local i = math.clamp(math.round(math.asin(z / INSIDE) / PLATE), -2, 2)
	local across, high = March.lane(i)
	high += (z - across) * math.tan(i * PLATE)
	return if x > INNER then high * (OUTER - x) / (OUTER - INNER) else high
end
March.landed = {} :: { Vector3 } -- where hives lie on the ground now: the server's MegaArmy.land and the client's SurfaceView keep it

local CELL = 2000
local function ground(army, x: number, z: number): number
	local key = math.floor(x / CELL) * 1000 + math.floor(z / CELL)
	local cell = army.cells[key]
	if not cell then
		local hills = {}
		cell = { hills = hills }
		local cx, cz = (math.floor(x / CELL) + 0.5) * CELL, (math.floor(z / CELL) + 0.5) * CELL
		for _, h in army.layout.hills do
			if math.max(math.abs(h.x - cx), math.abs(h.z - cz)) < CELL / 2 + Layout.HILL_R then
				table.insert(hills, h)
			end
		end
		army.cells[key] = cell
	end
	return Layout.height(cell, x, z)
end
March.ground = ground -- quicker than Layout.height, for many
-- The mega map as the ground everything stands on, its flat at y (Surfaces.sky).
function March.surface(layout, y: number)
	local own = { layout = layout, cells = {} }
	return { y = y, w = Layout.WIDTH, d = Layout.DEPTH, height = function(x: number, z: number): number
		local top = ground(own, x, z)
		for _, p in March.landed do
			top = math.max(top, March.deck(x - p.X, z - p.Z) or 0)
		end
		return top
	end }
end

-- Slots are { x, z, fx, fz }: the middle of its first rank, and the way it faces.
local function sector(live: { number }, front: number): number
	return math.min(live[front], Layout.SECTORS)
end
local function toward(side: string): number
	return if side == "attack" then -1 else 1
end
local function free(army, x: number, z: number): boolean
	for _, f in army.layout.forts do
		local _, near = Layout.room(f.kind)
		if (f.x - x) ^ 2 + (f.z - z) ^ 2 < (near + WIDE / 2) ^ 2 then
			return false
		end
	end
	return true
end

-- The battle line of a side's front, the first rank first and each from its middle out; its beasts stand behind the last.
local function line(army, side: string, front: number, divisions: number, beasts: number)
	local mx, mz = Layout.middle(front, sector(army.live, front))
	local f = toward(side)
	local slots, big = {}, {}
	local rank = 0
	while #slots < divisions do
		for j = 1, FILES do
			local x = mx + (if j % 2 == 0 then 1 else -1) * (j // 2) * WIDE
			local z = mz - f * (GAP + rank * DEEP)
			if #slots < divisions and free(army, x, z) then
				table.insert(slots, { x, z, 0, f })
			end
		end
		rank += 1
	end
	for k = 1, beasts do
		table.insert(big, { mx + (k - (beasts + 1) / 2) * 500, mz - f * (GAP + rank * DEEP + 200), 0, f })
	end
	return slots, big
end

-- A side's front draws up in its line: the first places go to whoever is nearest, so gaps close from behind.
local function draw(army, side: string, front: number)
	local here, beasts = {}, {}
	for _, b in army.blocks do
		if b.side == side and b.front == front and not b.dead and not b.order then
			table.insert(if b.beast then beasts else here, b)
		end
	end
	local slots, big = line(army, side, front, #here, #beasts)
	for i, b in beasts do
		b.home = big[i]
	end
	for _, slot in slots do
		local best, near = 1, math.huge
		for i, b in here do
			local d = if b.x then (b.x - slot[1]) ^ 2 + (b.z - slot[2]) ^ 2 else 1e12 + i -- (still in its hive: behind those who are out)
			if d < near then
				best, near = i, d
			end
		end
		table.remove(here, best).home = slot
	end
end
March.draw = draw

-- live: each front's live sector. split: side -> thousands of soldiers to each front.
function March.new(layout, live: { number }, split: { [string]: { number } })
	local army = { layout = layout, live = table.clone(live), cells = {}, blocks = {} }
	for _, side in { "attack", "defend" } do
		for front = 1, Layout.FRONTS do
			local men = split[side][front] * 1000
			for i = 1, men // March.SOLDIERS do
				table.insert(army.blocks, { side = side, front = front, men = March.SOLDIERS })
			end
			for i = 1, men // March.BEAST do
				table.insert(army.blocks, { side = side, front = front, men = 0, beast = i })
			end
			draw(army, side, front)
		end
	end
	return army
end

-- The places n divisions take for an order at x, z. f: the way to the enemy along z.
local SHAPES = {}
local function ranks(n: number, x: number, z: number, f: number, files: number)
	local out = {}
	for i = 0, n - 1 do
		local rank = i // files
		local inRank = math.min(files, n - rank * files)
		table.insert(out, { x + (i % files - (inRank - 1) / 2) * WIDE, z - f * rank * DEEP, 0, f })
	end
	return out
end
local function ring(n: number, x: number, z: number, r: number, f: number)
	local out = {}
	while #out < n do
		local here = math.min(n - #out, math.floor(2 * math.pi * r / WIDE))
		for i = 1, here do
			local a = i / here * 2 * math.pi
			table.insert(out, { x + math.sin(a) * r, z + math.cos(a) * r, 0, f })
		end
		r += WIDE + 60 -- (they all face the enemy, so side by side they need their width)
	end
	return out, r
end
local function square(n: number): number
	return math.max(1, math.ceil(math.sqrt(n * 0.7)))
end
function SHAPES.capture(n, x, z, f)
	local files = square(n)
	return ranks(n, x, z + f * (n / files - 1) / 2 * DEEP, f, files)
end
SHAPES.form, SHAPES.deep = SHAPES.capture, SHAPES.capture
function SHAPES.hold(n, x, z, f)
	return ranks(n, x, z, f, math.max(1, math.ceil(n / 5)))
end
function SHAPES.attack(n, x, z, f) -- a wedge, its point on the spot
	local out, rank = {}, 0
	while #out < n do
		for i = 0, math.min(rank, n - #out - 1) do
			table.insert(out, { x + (i - rank / 2) * WIDE, z - f * rank * DEEP, 0, f })
		end
		rank += 1
	end
	return out
end
function SHAPES.gap(n, x, z, f) -- drawn up on both sides, a way open between
	local half = math.ceil(n / 2)
	local files = math.max(1, math.ceil(half / 6))
	local off = 400 + files * WIDE / 2
	local out = ranks(half, x - off, z, f, files)
	return table.move(ranks(n - half, x + off, z, f, files), 1, n - half, half + 1, out)
end
function SHAPES.encircle(n, x, z, f)
	return (ring(n, x, z, 800, f))
end
function SHAPES.bombard(n, x, z, f)
	local half = n // 2
	local out, r = ring(half, x, z, 800, f)
	return table.move((ring(n - half, x, z, r, f)), 1, n - half, half + 1, out), half
end
function SHAPES.hide(n, x, z, f) -- scattered
	local out = {}
	for i = 0, n - 1 do
		local a, r = i * 2.39996, 800 * math.sqrt(i)
		table.insert(out, { x + math.sin(a) * r, z + math.cos(a) * r, 0, f })
	end
	return out
end

-- Out of a fort: what's near its middle stands round it instead.
local function outside(army, slot)
	for _, f in army.layout.forts do
		local wide, near = Layout.room(f.kind)
		local dx, dz = slot[1] - f.x, slot[2] - f.z
		local d = math.sqrt(dx * dx + dz * dz)
		if d < wide and f.kind ~= "light" then
			local want = near + d * (wide - near) / wide
			dx, dz = if d > 1 then dx / d else 1, if d > 1 then dz / d else 0
			slot[1], slot[2] = f.x + dx * want, f.z + dz * want
		end
	end
	return slot
end

-- How many divisions of a wing go when `share` of it is ordered off: it has `all`, and `idle` of them are free.
function March.sends(all: number, idle: number, share: number): number
	return math.clamp(math.floor(all * share + 0.5), 0, math.max(0, math.floor(idle - all * KEEP)))
end

-- Soldiers left to each side at each front. (Beasts aren't soldiers.)
function March.left(army): { [string]: { number } }
	local left = { attack = { 0, 0, 0 }, defend = { 0, 0, 0 } }
	for _, b in army.blocks do
		if not b.dead then
			left[b.side][b.front] += b.men
		end
	end
	return left
end

-- What the armies do about something that happened. Returns how many divisions an order sends.
--   { kind = "push", t, live, delay }   the fronts moved; delay: seconds the hives take to follow, before they carry anyone on
--   { kind = "order", id, order, share, side, front, x, z }   divisions of that wing answer it
--   { kind = "go", id, x, z, fromX, fromZ }   those forming up for it push on to there
--   { kind = "end", id }   they go back to their line
function March.event(army, e): number
	if e.kind == "push" then
		local was = army.live
		army.live = table.clone(e.live)
		for front = 1, Layout.FRONTS do
			if sector(was, front) ~= sector(army.live, front) then
				for _, b in army.blocks do
					if b.front == front then
						b.waits = e.t + e.delay
					end
				end
				draw(army, "attack", front)
				draw(army, "defend", front)
			end
		end
	elseif e.kind == "order" then
		local here, all = {}, 0
		for i, b in army.blocks do
			if b.side == e.side and b.front == e.front and not b.beast and not b.dead then
				all += 1
				if not b.order then
					local x, z = b.x or b.home[1], b.z or b.home[2]
					table.insert(here, { b = b, d = (x - e.x) ^ 2 + (z - e.z) ^ 2, n = i })
				end
			end
		end
		table.sort(here, function(a, b)
			return if a.d ~= b.d then a.d < b.d else a.n < b.n
		end)
		local n = March.sends(all, #here, e.share)
		if n == 0 then
			return 0
		end
		local slots, melee = SHAPES[e.order](n, e.x, e.z, toward(e.side))
		for i, slot in slots do
			local b = here[i].b
			b.order, b.duty, b.spot, b.hides = e.id, e.order, outside(army, slot), e.order == "hide"
			b.shoots = melee ~= nil and i > melee
			b.drops = e.order == "deep" -- out of the sky, whoever is looking
		end
		draw(army, e.side, e.front)
		return n
	elseif e.kind == "go" or e.kind == "end" then
		local side, front
		for _, b in army.blocks do
			if b.order == e.id then
				if e.kind == "go" then
					local s = b.spot
					b.spot = outside(army, { s[1] + e.x - e.fromX, s[2] + e.z - e.fromZ, s[3], s[4] })
				else
					side, front = b.side, b.front
					b.order, b.duty, b.spot, b.shoots, b.hides, b.drops = nil, nil, nil, nil, nil, nil
				end
			end
		end
		if side then
			draw(army, side, front)
		end
	end
	return 0
end

return March
