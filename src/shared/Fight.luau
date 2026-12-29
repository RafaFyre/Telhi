-- How Revelation's armies fight (docs/revelation-plan.md section 5): each block shoots at the nearest enemy in reach, marching or not, and loses
-- soldiers to whoever shoots at it; what's left of a broken one is gone. Numbers only: MegaMap.luau runs it once a second on the server,
-- March.luau closes the files behind the fallen, and client/HiveArmies.luau draws what `write` says.
-- shortcut: every kind of soldier fights alike, both sides the same; the rates are guesses, to be tuned.
local March = require(script.Parent.March)

local Fight = {}

Fight.REACH, Fight.FAR = 420, 900 -- studs a block reaches, and a lobby beast: a first rank, not the ranks behind it
Fight.RATE = 0.02 -- enemies each soldier fells a second: two even blocks last some two minutes
Fight.BEAST = 6000 -- soldiers a lobby beast is worth, in what it takes and what it deals
Fight.BREAKS = 0.1 -- of a block left: it's gone
-- What a strike fells a second in each enemy block that has its middle within r of the spot.
Fight.STRIKES = { bomb = { r = 420, men = 40 }, artillery = { r = 320, men = 40 }, bombard = { r = 450, men = 8 } }
Fight.QUIET, Fight.AGAIN = 8, 20 -- a front with fewer blocks fighting than this draws up anew, at most once in so many seconds
local CELL = 450
local LEVELS = 25

local function full(b): number
	return if b.beast then Fight.BEAST else March.SOLDIERS
end

-- Before the first step. random: 0 up to 1.
function Fight.muster(army, random: () -> number)
	for _, b in army.blocks do
		b.men = full(b)
		b.grit = 0.75 + 0.5 * random() -- or a whole rank would fall in the same second
	end
end

local function key(cx: number, cz: number): number
	return cx * 1000 + cz
end

-- dt seconds of it, up to t. strikes: id -> the order that called it. Returns the numbers of the blocks that fell, and of those in hiding
-- that opened fire; March.event takes both.
function Fight.step(army, t: number, dt: number, strikes: { [number]: any }): ({ number }, { number })
	local out = {} -- everyone on the field
	local cells = { attack = {}, defend = {} }
	for i, b in army.blocks do
		b.fights = false
		if b.dead then
			continue
		end
		local x, z, still = March.place(b, t)
		if x then
			local m = { b = b, i = i, x = x, z = z, still = still, hurt = 0 }
			table.insert(out, m)
			if not (b.hides and still) then -- nobody shoots at those in hiding
				local cell = key(x // CELL, (z :: number) // CELL)
				local own = cells[b.side]
				own[cell] = own[cell] or {}
				table.insert(own[cell], m)
			end
		end
	end
	local seen, dead = {}, {}
	for _, m in out do
		local b = m.b
		local reach = if b.beast then Fight.FAR else Fight.REACH
		local foes, n = cells[if b.side == "attack" then "defend" else "attack"], math.ceil(reach / CELL)
		local best, near = nil, reach * reach
		for cx = m.x // CELL - n, m.x // CELL + n do
			for cz = m.z // CELL - n, m.z // CELL + n do
				for _, foe in foes[key(cx, cz)] or {} do
					local d = (foe.x - m.x) ^ 2 + (foe.z - m.z) ^ 2
					if d < near then
						best, near = foe, d
					end
				end
			end
		end
		if best then
			best.hurt += b.men * Fight.RATE * b.grit * dt
			b.fights = true
			if b.hides then
				table.insert(seen, m.i)
			end
		end
	end
	for id, s in strikes do
		local how, on = Fight.STRIKES[s.order], s.order ~= "bombard"
		if not on then -- once its shooters stand in their ring
			for _, m in out do
				on = on or (m.b.order == id and m.b.arm == "ranged" and m.still)
			end
		end
		for _, m in if on then out else {} do
			if m.b.side ~= s.side and (m.x - s.x) ^ 2 + (m.z - s.z) ^ 2 < how.r ^ 2 then
				m.hurt += how.men * dt
			end
		end
	end
	for _, m in out do
		m.b.men -= m.hurt
		if m.b.men < full(m.b) * Fight.BREAKS then
			m.b.men = 0
			table.insert(dead, m.i)
		end
	end
	return dead, seen
end

-- After a step: the fronts where the lines have worn gaps in each other and mostly stand facing nobody. They draw up anew, a "push" in place.
function Fight.quiet(army, t: number): { number }
	local fronts = {}
	for front = 1, 3 do
		fronts[front] = { attack = 0, defend = 0, fights = 0, still = true }
	end
	for _, b in army.blocks do
		local f = fronts[b.front]
		if not b.dead and not b.beast and not b.order then
			f[b.side] += 1
			f.fights += if b.fights then 1 else 0
			f.still = f.still and t >= b.out and t >= March.arrives(b)
		end
	end
	army.anew = army.anew or {}
	local out = {}
	for front, f in fronts do
		if f.still and f.fights < Fight.QUIET and f.attack > 0 and f.defend > 0 and t - (army.anew[front] or -math.huge) > Fight.AGAIN then
			army.anew[front] = t
			table.insert(out, front)
		end
	end
	return out
end

-- Soldiers left to each side at each front, those still in their hives too. (Beasts aren't soldiers.)
function Fight.left(army): { [string]: { number } }
	local left = { attack = { 0, 0, 0 }, defend = { 0, 0, 0 } }
	for _, b in army.blocks do
		if not b.beast then
			left[b.side][b.front] += b.men
		end
	end
	return left
end

-- Every block's strength in a letter, for the clients: A (gone) to Z (whole), small while it fights.
function Fight.write(army): string
	local out = table.create(#army.blocks)
	for i, b in army.blocks do
		out[i] = string.char((if b.fights then 97 else 65) + math.ceil(b.men / full(b) * LEVELS))
	end
	return table.concat(out)
end
-- Block i's: how much of it is left (0 to 1), and whether it fights.
function Fight.read(men: string, i: number): (number, boolean)
	local c = men:byte(i) or 65
	return (if c >= 97 then c - 97 else c - 65) / LEVELS, c >= 97
end

return Fight
