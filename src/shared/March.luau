-- Revelation's armies (docs/revelation-plan.md section 5): where each thousand soldiers and each lobby beast is, worked out from the time
-- alone. They pour out of both ends of the landed hiveliners and form up at their fronts' live sectors, as many as the side's card sends.
-- Nothing is simulated and nothing is sent but the card and the orders: every client gets the same march (client/HiveArmies.luau draws it).
-- Who has fallen is the server's to say (Fight.luau): a "fight" event, and the files close up.
-- shortcut: they go straight through cover, Light forts and the enemy's line; give them paths when that shows.
-- Heights are over the mega map's ground.
local Layout = require(script.Parent.MegaLayout)

local March = {}

March.SOLDIERS = 1000 -- to a block, five studs apart
March.WIDE, March.DEEP = 200, 125 -- a block
March.BEAST = 50 -- one lobby beast to this many blocks
March.SPEED = 120 -- studs a second: walking, they'd be there after the assault
March.FALL = 5 -- seconds a deep strike comes down
local WIDE, DEEP = 240, 160 -- a block and the room round it
local FILES = 40 -- blocks side by side in a front's line; more soldiers stand deeper
local GAP = 150 -- from the middle of the sector to each side's first rank: near enough to fight across the capture points
local TREAD = 500 -- room a beast takes in the column
local KEEP = 0.3 -- of a wing the AI general never sends away
local HIGH = 3500 -- a deep strike drops from

local HALF, RAMP = Layout.HULL.length / 2, Layout.RAMP
local START = 300 -- the columns begin this far from the hull's middle
local INSIDE = Layout.HULL.radius - 30 -- its axis to its floor (HivelinerModel: 780)
March.LANES = { 0, -1, 1, -2, 2 } -- the five plates of its floor they walk on, the lowest first
local PLATE = math.rad(15)
-- A lane's way from the axis across the hull, and its floor's height.
function March.lane(i: number): (number, number)
	return INSIDE * math.sin(i * PLATE), Layout.HULL.radius - INSIDE * math.cos(i * PLATE)
end

-- The ends that feed each front: { which of the side's two landed hives, the way out along x }.
local ENDS = { { { 1, -1 } }, { { 1, 1 }, { 2, -1 } }, { { 2, 1 } } }

local CELL = 2000
local function ground(army, x: number, z: number): number
	local key = math.floor(x / CELL) * 1000 + math.floor(z / CELL)
	local hills = army.cells[key]
	if not hills then
		hills = {}
		local cx, cz = (math.floor(x / CELL) + 0.5) * CELL, (math.floor(z / CELL) + 0.5) * CELL
		for _, h in army.layout.hills do
			if math.max(math.abs(h.x - cx), math.abs(h.z - cz)) < CELL / 2 + Layout.HILL_R then
				table.insert(hills, h)
			end
		end
		army.cells[key] = hills
	end
	return Layout.height({ hills = hills }, x, z)
end

-- Slots are { x, z, fx, fz }: a place and the way it faces.
local function sector(live: { number }, front: number): number
	return math.min(live[front], Layout.SECTORS)
end
local function toward(side: string): number
	return if side == "attack" then -1 else 1
end
local function free(army, x: number, z: number): boolean
	for _, f in army.layout.forts do
		local _, near = Layout.room(f.kind)
		if (f.x - x) ^ 2 + (f.z - z) ^ 2 < (near + 160) ^ 2 then
			return false
		end
	end
	return true
end

-- The battle line of a side's front, for the blocks and beasts that come out of one of its ends, the first out first.
local function line(army, side: string, front: number, e: number, blocks: number, beasts: number)
	local mx, mz = Layout.middle(front, sector(army.live, front))
	local f, ends = toward(side), ENDS[front]
	local out = ends[e][2]
	local files = FILES / #ends
	local slots, big = {}, {}
	local span = FILES * WIDE / #ends
	for k = 1, beasts do -- in the first ranks, their noses level with the front
		local x = mx + out * ((if #ends == 1 then 0.5 else 0) - (k - 0.5) / beasts) * span
		while not free(army, x, mz - f * (GAP + 130)) do
			x += WIDE
		end
		table.insert(big, { x, mz - f * (GAP + 130), 0, f })
	end
	local function open(x: number, z: number): boolean -- no beast stands there
		for _, b in big do
			if math.abs(b[1] - x) < 195 and math.abs(b[2] - z) < 245 then
				return false
			end
		end
		return free(army, x, z)
	end
	local rank = 0
	while #slots < blocks do
		for j = 1, files do -- the far ones first, so nobody waits behind those who have halted
			local x = mx + out * ((if #ends == 1 then files / 2 else 0) - (j - 0.5)) * WIDE
			local z = mz - f * (GAP + rank * DEEP)
			if #slots < blocks and open(x, z) then
				table.insert(slots, { x, z, 0, f })
			end
		end
		rank += 1
	end
	return slots, big
end

-- A way through `points`; on each stretch but the first `straight` ones it bends round the forts.
local function way(army, points, straight: number)
	local leg = { points = points, long = {}, forts = {}, length = 0 }
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local d = math.sqrt(dx * dx + dz * dz)
		leg.long[i], leg.length = d, leg.length + d
		if i > straight and d > 1 then
			for _, f in army.layout.forts do
				local wide, near = Layout.room(f.kind)
				-- the bend begins no farther out than either end stands, so it's nothing there
				wide = math.min(wide, math.sqrt((f.x - a[1]) ^ 2 + (f.z - a[2]) ^ 2), math.sqrt((f.x - b[1]) ^ 2 + (f.z - b[2]) ^ 2))
				local along = ((f.x - a[1]) * dx + (f.z - a[2]) * dz) / d
				local off = ((f.x - a[1]) * dz - (f.z - a[2]) * dx) / d
				if wide > near and along > 0 and along < d and math.abs(off) < wide then
					leg.forts[i] = leg.forts[i] or {}
					table.insert(leg.forts[i], { along = along, off = off, wide = wide, near = near })
				end
			end
		end
	end
	return leg
end

-- Where a leg is, `s` studs along it.
local function where(leg, s: number): (number, number)
	s = math.clamp(s, 0, leg.length)
	local i = 1
	while i < #leg.long and s > leg.long[i] do
		s -= leg.long[i]
		i += 1
	end
	local a, b, d = leg.points[i], leg.points[i + 1], math.max(leg.long[i], 1e-6)
	local ux, uz = (b[1] - a[1]) / d, (b[2] - a[2]) / d
	local x, z = a[1] + ux * s, a[2] + uz * s
	for _, f in leg.forts[i] or {} do
		local along = s - f.along
		if math.abs(along) < f.wide then
			-- Off to its side by as much as the fort is wide there, less for those who pass farther off: water round a rock.
			local outer = math.sqrt(f.wide ^ 2 - along ^ 2)
			local inner = f.near * (1 - (along / f.wide) ^ 2) -- wider than the circle it goes round, and never a sharp turn
			local side = if f.off > 0 then 1 else -1
			local gap = math.abs(f.off) -- (to the fort, so the other way from it)
			if gap < outer then
				local push = inner * (1 - gap / outer)
				x -= uz * push * side
				z += ux * push * side
			end
		end
	end
	return x, z
end

-- The way out of a hive and on to a slot. from: where the hive lies, if not where the fronts have it now.
local function leave(army, b, slot, out: number, from: Vector3?)
	local e = ENDS[b.front][b.e]
	local post = from or Layout.posts(army.live)[(if b.side == "attack" then 3 else 8) + e[1]]
	local across, floor = March.lane(b.lane)
	local z = post.Z + across
	local leg = way(army, {
		{ post.X + e[2] * START, z }, { post.X + e[2] * (HALF + RAMP + 200), z },
		{ slot[1] - slot[3] * 150, slot[2] - slot[4] * 150 }, slot,
	}, 1)
	leg.hull, leg.floor, leg.tilt, leg.start, leg.post = e[2], floor, b.lane * PLATE, out, post
	b.leg, b.out = leg, out
end

-- Where b is at t: its frame and how far it has walked, and whether it's on the move. nil while it's still in its hive.
function March.at(army, b, t: number): (CFrame?, number, boolean)
	local leg = b.leg
	if t < b.out then
		return nil, 0, false
	elseif t < leg.start then
		return leg.held, leg.walked, false
	end
	local s = (t - leg.start) * March.SPEED
	if leg.fall then
		local k = math.clamp((t - leg.start) / March.FALL, 0, 1)
		local slot = leg.fall
		local p = Vector3.new(slot[1], ground(army, slot[1], slot[2]) + HIGH * (1 - k), slot[2])
		return CFrame.lookAt(p, p + Vector3.new(slot[3], 0, slot[4])), leg.walked, k < 1
	end
	local moving = s < leg.length
	s = math.min(s, leg.length)
	local tilt = 0
	local function point(at: number): Vector3
		local x, z = where(leg, at)
		if leg.hull and at < HALF - START + RAMP then
			local k = math.clamp((at - (HALF - START)) / RAMP, 0, 1)
			return Vector3.new(x, leg.floor * (1 - k), z)
		end
		return Vector3.new(x, ground(army, x, z), z)
	end
	if leg.hull then
		tilt = leg.tilt * (1 - math.clamp((s - (HALF - START)) / RAMP, 0, 1))
	end
	local a, c = point(math.max(0, s - 40)), point(math.min(leg.length, s + 40))
	local p = point(s)
	local up = Vector3.new(0, math.cos(tilt), -math.sin(tilt)) -- to the hull's axis
	return CFrame.lookAt(p, p + (if (c - a).Magnitude > 1 then c - a else Vector3.new(0, 0, toward(b.side))), up), (leg.walked or 0) + s, moving
end

-- Sends b on from where it is at t.
local function go(army, b, slot, t: number)
	local cf, walked = March.at(army, b, t)
	local p = (cf :: CFrame).Position
	local leg = way(army, { { p.X, p.Z }, { slot[1] - slot[3] * 150, slot[2] - slot[4] * 150 }, slot }, 0)
	leg.start, leg.walked = t, walked
	b.leg = leg
end

-- Where b stands or walks at t on the flat, and whether it has halted; nil while it's in its hive or falling. Cheaper than March.at.
function March.place(b, t: number): (number?, number?, boolean)
	local leg = b.leg
	if t < b.out or (leg.fall and t < March.arrives(b)) then
		return nil, nil, false
	elseif leg.fall then
		return leg.fall[1], leg.fall[2], true
	end
	local x, z = where(leg, (t - leg.start) * March.SPEED)
	return x, z, t >= March.arrives(b)
end

-- Closes up the files these blocks were in: whoever is there takes the places at the front, those away on an order get the ones behind.
local function close(army, touched, t: number)
	local function key(b): string
		return `{b.side}{b.front}{b.e} {b.home[1]}`
	end
	local files = {}
	for _, b in touched do
		if b.home and not b.beast then
			files[key(b)] = { f = toward(b.side), slots = {}, here = {}, away = {} }
		end
	end
	if not next(files) then
		return
	end
	for _, b in army.blocks do
		local file = b.home and not b.beast and files[key(b)]
		if file then
			table.insert(file.slots, b.home)
			if b.dead then
				b.home = nil
			else
				table.insert(if b.order then file.away else file.here, b)
			end
		end
	end
	for _, file in files do
		local f = file.f
		table.sort(file.slots, function(p, q) return p[2] * f > q[2] * f end)
		for _, list in { file.here, file.away } do
			table.sort(list, function(p, q) return p.home[2] * f > q.home[2] * f end)
		end
		for i, b in file.here do
			local slot = file.slots[i]
			if b.home ~= slot then
				b.home = slot
				if b.leg.hull and t < b.leg.start + b.leg.long[1] / March.SPEED then -- still aboard, or on the ramp
					leave(army, b, slot, b.out, b.leg.post)
				else
					go(army, b, slot, t)
				end
			end
		end
		for i, b in file.away do
			b.home = file.slots[#file.here + i]
		end
	end
end

-- live: each front's live sector. split: side -> thousands of soldiers to each front. start: when they set off.
function March.new(layout, live: { number }, split: { [string]: { number } }, start: number)
	local army = { layout = layout, live = table.clone(live), cells = {}, blocks = {}, start = start }
	for _, side in { "attack", "defend" } do
		for front = 1, Layout.FRONTS do
			local count = split[side][front] * 1000 // March.SOLDIERS
			local beasts = count // March.BEAST
			for e in ENDS[front] do
				local function part(n: number): number -- this end's share
					return if #ENDS[front] == 1 then n else (n + 2 - e) // 2
				end
				local slots, big = line(army, side, front, e, part(count), part(beasts))
				-- The side with the shorter way sets off later, so both get there together.
				local posts, hive = Layout.posts(army.live), ENDS[front][e][1]
				local _, mz = Layout.middle(front, sector(army.live, front))
				local mine, theirs = math.abs(posts[3 + hive].Z - mz), math.abs(posts[8 + hive].Z - mz)
				if side == "defend" then
					mine, theirs = theirs, mine
				end
				local due = {}
				for _, lane in March.LANES do
					due[lane] = start + math.max(0, theirs - mine) / March.SPEED
				end
				for i = 1, #big + #slots do
					local beast = i <= #big
					local lane = 0
					if not beast then
						for _, l in March.LANES do
							lane = if due[l] < due[lane] - 1e-6 then l else lane
						end
					end
					local b = { side = side, front = front, e = e, lane = lane, beast = if beast then i else nil, n = i }
					b.home = if beast then big[i] else slots[i - #big]
					leave(army, b, b.home, due[lane])
					if beast then -- as wide as three lanes
						local after = due[0] + TREAD / March.SPEED
						due[0], due[-1], due[1] = after, after, after
					else
						due[lane] += DEEP / March.SPEED
					end
					table.insert(army.blocks, b)
				end
			end
		end
	end
	return army
end

-- When the last of them stands in its line.
function March.done(army): number
	local last = 0
	for _, b in army.blocks do
		last = math.max(last, March.arrives(b))
	end
	return last
end

-- The places n blocks take for an order at x, z. f: the way to the enemy along z.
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
local function ring(n: number, x: number, z: number, r: number)
	local out = {}
	while #out < n do
		local here = math.min(n - #out, math.floor(2 * math.pi * r / WIDE))
		for i = 1, here do
			local a = i / here * 2 * math.pi
			table.insert(out, { x + math.sin(a) * r, z + math.cos(a) * r, -math.sin(a), -math.cos(a) })
		end
		r += DEEP + 40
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
function SHAPES.encircle(n, x, z)
	return (ring(n, x, z, 800))
end
function SHAPES.bombard(n, x, z)
	local half = n // 2
	local out, r = ring(half, x, z, 800)
	return table.move((ring(n - half, x, z, r + 120)), 1, n - half, half + 1, out), half
end
function SHAPES.hide(n, x, z, f) -- scattered
	local out = {}
	for i = 0, n - 1 do
		local a, r = i * 2.39996, 190 * math.sqrt(i)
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

-- How many blocks of a wing go when `share` of it is ordered off: it has `all`, and `idle` of them are out and free.
function March.sends(all: number, idle: number, share: number): number
	return math.clamp(math.floor(all * share), 0, math.max(0, math.floor(idle - all * KEEP)))
end

-- When b gets where it's going.
function March.arrives(b): number
	return b.leg.start + (if b.leg.fall then March.FALL else b.leg.length / March.SPEED)
end

-- What the armies do about something that happened at e.t. Give them in the order they happened.
--   { kind = "push", live, delay, front }   the fronts moved; delay: seconds the hives take to follow; front: this one draws up anew where it is
--   { kind = "order", id, order, share, side, front, x, z }   troops of that wing answer it
--   { kind = "go", id, x, z }   those forming up for it push on to there
--   { kind = "end", id }   they go back to their line
--   { kind = "fight", dead, seen }   these have fallen, and these came out of hiding: their numbers in army.blocks, with commas
function March.event(army, e)
	local t = e.t
	if e.kind == "push" then
		local before, was = Layout.posts(army.live), army.live
		army.live = table.clone(e.live)
		local after = Layout.posts(army.live)
		for _, side in { "attack", "defend" } do
			for front = 1, Layout.FRONTS do
				local moved = front == e.front or sector(was, front) ~= sector(army.live, front)
				for i, out in ENDS[front] do
					local theirs, blocks = {}, 0
					for _, b in army.blocks do
						if b.side == side and b.front == front and b.e == i and not b.dead then
							table.insert(theirs, b)
							blocks += if b.beast then 0 else 1
						end
					end
					local hive = (if side == "attack" then 3 else 8) + out[1]
					local wait = if before[hive] ~= after[hive] then e.delay else 0
					local slots, big
					if moved then
						slots, big = line(army, side, front, i, blocks, #theirs - blocks)
					end
					for n, b in theirs do
						if moved then
							b.home = if b.beast then big[n] else slots[n - #big]
						end
						if t < b.out then
							leave(army, b, b.home, b.out + wait)
						elseif moved and not b.order then
							go(army, b, b.home, t)
						end
					end
				end
			end
		end
	elseif e.kind == "order" then
		local here, all, idle = {}, 0, 0
		for _, b in army.blocks do
			if b.side == e.side and b.front == e.front and not b.beast and not b.dead then
				all += 1
				if t >= b.out and not b.order then
					idle += 1
					local p = (March.at(army, b, t) :: CFrame).Position
					table.insert(here, { b = b, d = (p.X - e.x) ^ 2 + (p.Z - e.z) ^ 2, n = all })
				end
			end
		end
		table.sort(here, function(a, b)
			return if a.d ~= b.d then a.d < b.d else a.n < b.n
		end)
		local n = March.sends(all, idle, e.share)
		local slots, melee = SHAPES[e.order](n, e.x, e.z, toward(e.side))
		local sent = {}
		for i, slot in slots do
			local b = here[i].b
			sent[i] = b
			slot = outside(army, slot)
			b.order, b.spot, b.hides = e.id, slot, e.order == "hide"
			b.arm = if melee then (if i <= melee then "melee" else "ranged") else nil
			if e.order == "deep" then
				local cf, walked = March.at(army, b, t)
				b.leg = { fall = slot, start = t + 3 + i * 0.2, length = 0, held = cf, walked = walked }
			else
				go(army, b, slot, t)
			end
		end
		close(army, sent, t)
		return n
	elseif e.kind == "fight" then
		local dead = {}
		for i in e.dead:gmatch("%d+") do
			local b = army.blocks[tonumber(i)]
			b.dead, b.order = true, nil
			table.insert(dead, b)
		end
		for i in e.seen:gmatch("%d+") do
			army.blocks[tonumber(i)].hides = nil
		end
		close(army, dead, t)
	elseif e.kind == "go" or e.kind == "end" then

		for _, b in army.blocks do
			if b.order == e.id then
				if e.kind == "go" then

					local s = b.spot
					b.spot = outside(army, { s[1] + e.x - e.fromX, s[2] + e.z - e.fromZ, s[3], s[4] })
					go(army, b, b.spot, t)
				else
					b.order, b.spot, b.arm, b.hides = nil, nil, nil, nil
					go(army, b, b.home, t)
				end
			end
		end
	end
	return 0
end

return March
