-- The photo scene's sums, with nothing of Studio in them, so tools/test-photo.mjs can run them.
local Layout = {}

Layout.BAR = 16 -- pixels: the coded strip over the pictures (tools/photo.mjs finds them by it)
local TOP = 60 -- clear of Roblox's own buttons
local LEFT = 8 -- at the left, as Claude's own window sits over the right while it runs this
local BLOCKS = 50 -- the strip's: a magenta one at each end, and a bit in each of the others

-- Where the 4 x 2 pictures go on a screen this big: the first one's corner, and the pixels across each.
function Layout.grid(w: number, h: number): (number, number, number)
	local c = math.floor(math.min((w - LEFT) / 4, (h - TOP - Layout.BAR) / 2))
	c -= c % 25 -- so the strip's blocks are whole pixels
	return LEFT, TOP + Layout.BAR, c
end

-- What a page's strip says, a bit a block (highest first): what it shows, and its scale and lift in 64ths of a stud.
function Layout.bits(page: { warm: boolean, white: boolean, broken: boolean, unit: number, enemy: boolean, view: number, size: number, lift: number }): { boolean }
	local bits, sum = {}, 0
	local function put(v: number, n: number)
		assert(v >= 0 and v < 2 ^ n and v % 1 == 0, "won't fit the strip")
		for i = n - 1, 0, -1 do
			table.insert(bits, v // 2 ^ i % 2 == 1)
		end
	end
	local function one(b: boolean): number
		return if b then 1 else 0
	end
	put(one(page.warm), 1)
	put(one(page.white), 1)
	put(one(page.broken), 1)
	put(page.unit, 6)
	put(one(page.enemy), 1)
	put(page.view, 2)
	put(math.round(page.size * 64), 13)
	put(math.round((page.lift + 64) * 64), 13)
	for i, b in bits do
		sum += if b then i * i + 7 else 0
	end
	put(sum % 251, 8)
	put(1, 2)
	assert(#bits == BLOCKS - 2)
	return bits
end

export type Shot = { t: number, at: { Vector3 } } -- when, and where each part was, measured from the bug

local function apart(a: { Vector3 }, b: { Vector3 }): number
	local sum = 0
	for i, p in a do
		local d = p - b[i]
		sum += d:Dot(d)
	end
	return sum
end

-- Where the parts were at time t, between the shots either side of it.
local function between(shots: { Shot }, t: number): { Vector3 }
	local lo, hi = 1, #shots
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if shots[mid].t <= t then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b, out = shots[lo], shots[hi], {}
	local k = math.clamp((t - a.t) / (b.t - a.t), 0, 1)
	for i, p in a.at do
		out[i] = p:Lerp(b.at[i], k)
	end
	return out
end

-- Four shots a quarter of a stride apart, the first and third with its legs furthest from each other's place, and the stride's seconds.
function Layout.stride(shots: { Shot }): ({ number }, number)
	local from, long = shots[1].t, shots[#shots].t - shots[1].t
	local errs, worst = {}, 0
	local max = long / 2
	for lag = 0.2, max, 0.01 do
		local err = 0
		for k = 0, 7 do
			local t = from + k / 8 * (long - max)
			err += apart(between(shots, t), between(shots, t + lag))
		end
		table.insert(errs, err)
		worst = math.max(worst, err)
	end
	local best = math.min(table.unpack(errs))
	local period = 0.2 + (table.find(errs, best) :: number - 1) * 0.01
	for i, err in errs do -- the first lag it all comes round again at, not two strides: near enough to the best, as eyes and breath never quite do
		if i > 1 and i < #errs and err <= best + (worst - best) * 0.2 and err <= errs[i - 1] and err <= errs[i + 1] then
			period = 0.2 + (i - 1) * 0.01
			break
		end
	end
	local start, wide = from, -1
	for k = 0, 23 do
		local t = from + k / 24 * period
		local d = apart(between(shots, t), between(shots, t + period / 2))
		if d > wide then
			start, wide = t, d
		end
	end
	local picks = {}
	for k = 0, 3 do
		local t, near = start + k * period / 4, 1
		for i, s in shots do
			if math.abs(s.t - t) < math.abs(shots[near].t - t) then
				near = i
			end
		end
		picks[k + 1] = near
	end
	return picks, period
end

return Layout
