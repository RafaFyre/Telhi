-- Fungal Incursion: players against the fungal dead, on ground of its own (server/FungalGround.luau). Nine tiers, each played one of two ways: "push"
-- (you walk in from outside the zone) or "drop" (you're set down in the middle of it from the air). Destroy every nest
-- before time or the shared lives run out. This is what the server (server/Incursion.luau) and clients
-- (client/Incursion.client.luau) must agree on; everything here is plain sums, so tools/test-incursion.mjs can run it.
local Incursion = {}

Incursion.TIME = 15 * 60 -- seconds to clear the zone
Incursion.RADIUS = 420 -- studs: the furthest nest from the middle
Incursion.SEATS = 6 -- players to a vehicle

-- nests: how many to destroy. alive: zombies on the field at once for one player, half as many again for each more.
-- tough: their health and damage, times this. lives: respawns each player brings to the shared pool.
-- shortcut: first guesses, never played; tune them here.
Incursion.TIERS = {
	{ nests = 3, alive = 25, tough = 1, lives = 5, by = "dragonfly" },
	{ nests = 3, alive = 40, tough = 1.1, lives = 5, by = "dragonfly" },
	{ nests = 4, alive = 60, tough = 1.2, lives = 4, by = "dragonfly" },
	{ nests = 4, alive = 90, tough = 1.35, lives = 4, by = "dragonfly" },
	{ nests = 5, alive = 130, tough = 1.5, lives = 3, by = "helicopter" },
	{ nests = 6, alive = 180, tough = 1.7, lives = 3, by = "helicopter" },
	{ nests = 7, alive = 250, tough = 2, lives = 2, by = "airship" },
	{ nests = 8, alive = 340, tough = 2.4, lives = 2, by = "airship" },
	{ nests = 9, alive = 450, tough = 3, lives = 1, by = "bird" },
}
local MOST = 1500 -- zombies at once, however many players

-- Who comes on which tier, as Sides' troops: { unit, first tier, weight, extra weight per tier past it }.
Incursion.ZOMBIES = {
	{ "Shambler", 1, 10, 0 },
	{ "Spore Runner", 2, 4, 0.5 },
	{ "Infected Gunner", 4, 2, 0.4 },
	{ "Bloater", 5, 1.5, 0.3 },
	{ "Infected Beetle", 6, 1.5, 0.5 },
	{ "Fungal Brute", 8, 0.3, 0.2 },
}

function Incursion.valid(tier: any, kind: any): boolean
	return type(tier) == "number" and Incursion.TIERS[tier] ~= nil and (kind == "push" or kind == "drop")
end

-- What it's fought on (server/FungalGround.luau): a village gone mouldy, and on the last tier the fungus's own forest.
function Incursion.ground(tier: number): string
	return if tier == #Incursion.TIERS then "fungalheart" else "fungal"
end

-- The drop from the bird is for legendary heroes (Heroes.luau `legendary`).
function Incursion.needsLegend(tier: number, kind: string): boolean
	return kind == "drop" and Incursion.TIERS[tier].by == "bird"
end

function Incursion.alive(tier: number, players: number): number
	return math.min(MOST, math.floor(Incursion.TIERS[tier].alive * (1 + 0.5 * (math.max(1, players) - 1))))
end

-- Nest i of n, from the zone's middle: spread evenly round it (the golden angle), none near where a drop lands.
local GOLDEN = math.pi * (3 - math.sqrt(5))
function Incursion.nestAt(i: number, n: number, radius: number, turn: number): (number, number)
	local r = radius * math.sqrt(0.2 + 0.8 * (i - 0.5) / n)
	local a = turn + i * GOLDEN
	return math.cos(a) * r, math.sin(a) * r
end

------------------------------------------------------------------ the flight in

-- Every vehicle flies toward -z over its spot. Times are seconds from when the flight begins. length: when it's gone.
-- jump: when the first rider leaves, each next one `gap` later; fall: how long each is in the air.
-- seat: riders' feet from the vehicle's own middle: x to either side, y, z of the first row and studs between rows.
local IN, STAY, OUT = 5, 3, 5 -- the ones that land
local PASS = 7 -- when the airship is over its spot
Incursion.FLIGHTS = {
	dragonfly = { length = IN + STAY + OUT, jump = IN + 0.4, gap = 0.2, fall = 0.8, seat = { 1.6, 7, -4, 5 }, far = 260, high = 110 },
	helicopter = { length = IN + STAY + OUT, jump = IN + 0.4, gap = 0.2, fall = 0.8, seat = { 3, 3, -5, 5 }, far = 300, high = 130 },
	airship = { length = PASS * 2, jump = PASS - 0.6, gap = 0.2, fall = 1.4, seat = { 7, 1, -10, 10 }, speed = 45, low = 26, high = 60 },
	bird = { length = 10, jump = 4, gap = 0.12, fall = 3, seat = { 3, 5, -6, 6 }, speed = 120, low = 650, high = 0 },
} :: { [string]: any }

-- Where the vehicle is t seconds in, from its spot on the ground.
function Incursion.fly(by: string, t: number): Vector3
	local f = Incursion.FLIGHTS[by]
	if f.speed then -- never stops
		local mid = if by == "bird" then f.jump else PASS
		return Vector3.new(0, f.low + f.high * ((t - mid) / mid) ^ 2, (mid - t) * f.speed)
	end
	local left = 1 - math.clamp(t / IN, 0, 1)
	local gone = math.clamp((t - IN - STAY) / OUT, 0, 1)
	return Vector3.new(0, f.high * (left * left + gone * gone), f.far * (left * left - gone * gone))
end

local function place(i: number): (number, number)
	return if i % 2 == 1 then -1 else 1, (i - 1) // 2
end

function Incursion.seat(by: string, i: number): Vector3
	local side, row = place(i)
	local s = Incursion.FLIGHTS[by].seat
	return Vector3.new(side * s[1], s[2], s[3] + row * s[4])
end

function Incursion.jumpAt(by: string, i: number): number
	local f = Incursion.FLIGHTS[by]
	return f.jump + (i - 1) * f.gap
end
function Incursion.landAt(by: string, i: number): number
	return Incursion.jumpAt(by, i) + Incursion.FLIGHTS[by].fall
end

-- Where rider i comes down, from the vehicle's spot.
function Incursion.landing(by: string, i: number): Vector3
	local side, row = place(i)
	if by == "airship" then -- carried on a little by its speed
		return Vector3.new(side * 9, 0, Incursion.fly(by, Incursion.jumpAt(by, i)).Z - 14 + row * 4)
	elseif by == "bird" then
		return Vector3.new(side * (9 + row * 7), 0, (row - 1) * 14)
	end
	return Vector3.new(side * 15, 0, (row - 1) * 7)
end

-- Rider i's feet, t seconds in: in its seat, then through the air to `land`. spot, land: on the ground, in the world.
function Incursion.rider(by: string, i: number, spot: Vector3, land: Vector3, t: number): Vector3
	local jump, f = Incursion.jumpAt(by, i), Incursion.FLIGHTS[by]
	local from = spot + Incursion.fly(by, math.min(t, jump)) + Incursion.seat(by, i)
	local u = math.clamp((t - jump) / f.fall, 0, 1)
	local at = from + (land - from) * u
	local y = if f.speed then from.Y + (land.Y - from.Y) * u * u else at.Y + 16 * u * (1 - u) -- a fall, or a hop
	return Vector3.new(at.X, y, at.Z)
end

function Incursion.selfTest()
	assert(#Incursion.TIERS == 9 and not Incursion.valid(10, "push") and not Incursion.valid(1.5, "drop") and not Incursion.valid(1, "swim") and Incursion.valid(9, "drop"), "nine tiers, two kinds")
	assert(Incursion.needsLegend(9, "drop") and not Incursion.needsLegend(9, "push") and not Incursion.needsLegend(8, "drop"), "only the bird wants a legend")
	assert(Incursion.ground(1) == "fungal" and Incursion.ground(8) == "fungal" and Incursion.ground(9) == "fungalheart", "only the last tier is all fungus")
	for tier, t in Incursion.TIERS do
		assert(Incursion.FLIGHTS[t.by], "a way in for tier " .. tier)
		assert(tier == 1 or Incursion.alive(tier, 1) > Incursion.alive(tier - 1, 1), "harder every tier")
		for i = 1, t.nests do
			local x, z = Incursion.nestAt(i, t.nests, Incursion.RADIUS, 1)
			local r = math.sqrt(x * x + z * z)
			assert(r > 180 and r <= Incursion.RADIUS, "nests stay in the zone, off the landing")
			for j = 1, i - 1 do
				local x2, z2 = Incursion.nestAt(j, t.nests, Incursion.RADIUS, 1)
				assert((x - x2) ^ 2 + (z - z2) ^ 2 > 90 * 90, "nests keep apart")
			end
		end
	end
	assert(Incursion.alive(9, 50) == MOST, "never more than the server can step")
	local spot = Vector3.new(10, 2, 30)
	for by, f in Incursion.FLIGHTS do
		assert((Incursion.fly(by, 0) - Incursion.fly(by, f.length)).Magnitude > 200, by .. " comes and goes")
		for i = 1, Incursion.SEATS do
			local land = spot + Incursion.landing(by, i)
			local jump, down = Incursion.jumpAt(by, i), Incursion.landAt(by, i)
			local seat = spot + Incursion.fly(by, jump) + Incursion.seat(by, i)
			assert((Incursion.rider(by, i, spot, land, jump) - seat).Magnitude < 0.01, by .. ": in its seat until it jumps")
			assert((Incursion.rider(by, i, spot, land, down) - land).Magnitude < 0.01, by .. ": then on the ground")
			assert(down < f.length and (f.speed or down < IN + STAY), by .. ": off before it leaves")
		end
	end
	assert(Incursion.fly("dragonfly", IN + 1).Magnitude < 0.01 and Incursion.fly("helicopter", IN + 1).Magnitude < 0.01, "these two land")
	for t = 0, 13 do
		assert(math.abs(Incursion.fly("airship", t + 1).Z - Incursion.fly("airship", t).Z + 45) < 0.01, "the airship keeps moving")
	end
	assert(Incursion.fly("bird", 4).Y > 600, "the bird is very high")
end

return Incursion
