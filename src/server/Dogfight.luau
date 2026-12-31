-- How the dragonflies fly, by a unit's `flight` (Units.luau): like planes. They only ever go forward, turn no faster than their kind can, circle where a
-- bug would stop, and lose speed climbing and gain it diving. Bugs.step asks for it once a tick for each live one. (Bees hover: they don't come here.)
--   orbit  the Gunship: round and round its enemy, a pylon turn, its left side (its gun) always to it
--   runs   the Fighter: down at its enemy, guns ahead, over it, up, and round again; another dragonfly it chases, at that one's height
--   dives  the Dive Bomber: the same from high up, down to drop its bombs right over it
--   hauls  the Dropship: circles out of the fight, and lands and takes off along the ground (Bugs.follow)
-- b.hx, b.hz: the way it's heading. b.ringX, b.ringZ: what it circles.
local Dogfight = {}

local STAND = 0.2 -- of its range: how far off a Gunship circles
local LEAD = 0.6 -- radians on along its circle that it steers for
local WIDE = 1.6 -- times its tightest turn: how wide it circles while it waits
local ROOM = 4 -- studs wider for the next one, up to three times, so those over one spot keep apart
local AHEAD = 120 -- studs ahead it's told to go: never there, so it never stops
local ROLL, FLARE = 0.12, 20 -- the share of its pace it touches down at; studs up from which it slows to that
Dogfight.SINK = 8 -- studs a second it comes down to land
Dogfight.LOW = 14 -- studs up a Dropship circles while it looks for a place to
Dogfight.CLIMB = 120 -- studs a second they rise and drop
local RUN = { -- turn: radians a second
	orbit = { turn = 1.4 },
	hauls = { turn = 1.4 },
	runs = { turn = 2.4, out = 200, over = 27, high = 200, low = 100, cone = 0.94, tilt = 200 }, -- out: how far past its enemy it goes before it turns
	dives = { turn = 2, out = 260, over = 14, high = 260, low = 9, cone = nil, tilt = 260 }, -- high and low: studs up (bombs fall slowly: they only hit from low down); tilt: how far from its enemy it starts down
}

-- One tick of flying toward (x, z), as far round as it can turn in dt. Returns where to go.
function Dogfight.fly(b, s, x: number, z: number, dt: number): (number, number)
	local dx, dz = x - b.x, z - b.z
	local d = math.sqrt(dx * dx + dz * dz)
	if not b.hx then
		if d > 0.01 then
			b.hx, b.hz = dx / d, dz / d
		else
			b.hx, b.hz = 0, -1
		end
	end
	local most = RUN[s.flight].turn * dt
	local by = math.clamp(math.atan2(b.hx * dz - b.hz * dx, b.hx * dx + b.hz * dz), -most, most)
	local cos, sin = math.cos(by), math.sin(by)
	b.hx, b.hz = b.hx * cos - b.hz * sin, b.hx * sin + b.hz * cos
	return b.x + b.hx * AHEAD, b.z + b.hz * AHEAD
end

-- The same, round (x, z), its left side to it, r studs off (nil: as wide as suits its kind).
function Dogfight.circle(b, s, x: number, z: number, dt: number, r: number?): (number, number)
	local off = (r or s.speed / RUN[s.flight].turn * WIDE + b.id % 4 * ROOM) / math.cos(LEAD)
	local a = math.atan2(b.z - z, b.x - x) - LEAD
	b.ringX, b.ringZ = x, z
	return Dogfight.fly(b, s, x + math.cos(a) * off, z + math.sin(a) * off, dt)
end

-- One tick of its fight with the enemy at (tx, tz). air: how high that one flies over what's under b, if it's in the air.
-- Returns where to go and how high to fly over what's under it (nil: as high as it always does).
function Dogfight.step(b, s, tx: number, tz: number, dt: number, air: number?): (number, number, number?)
	local r = RUN[s.flight]
	if s.flight == "orbit" then
		return Dogfight.circle(b, s, tx, tz, dt, s.range * STAND)
	elseif not r.out then
		return Dogfight.circle(b, s, tx, tz, dt)
	end
	local dx, dz = tx - b.x, tz - b.z
	local d = math.sqrt(dx * dx + dz * dz)
	if b.past then
		b.past = d < r.out
	elseif d < r.over or b.hx and d < 2 * s.speed / r.turn and b.hx * dx + b.hz * dz < 0.7 * d then -- or too near to turn in on it: out, and round again
		b.past = true
	end
	if b.past and b.hx then -- straight on, up again
		return b.x + b.hx * AHEAD, b.z + b.hz * AHEAD, r.high
	end
	local gx, gz = Dogfight.fly(b, s, tx, tz, dt)
	local high = r.high
	if air and s.flight == "runs" then
		high = math.max(10, air) -- (after a Dive Bomber, right down)
	elseif b.hx * dx + b.hz * dz > 0 then
		high = r.low + (r.high - r.low) * math.clamp((d - r.over) / (r.tilt - r.over), 0, 1)
	end
	return gx, gz, high
end

-- The share of its pace it makes, climbing at `rise` studs a second. landing: how high it still is, coming in to land.
function Dogfight.throttle(rise: number, landing: number?): number
	return (1 - math.clamp(rise * 0.003, -0.3, 0.3)) * (if landing then math.clamp(landing / FLARE, ROLL, 1) else 1)
end

-- Whether its main weapon bears on an enemy (dx, dz) away: ahead of a Fighter's fixed guns, right under a Dive Bomber, on a Gunship's left.
function Dogfight.bears(b, s, dx: number, dz: number): boolean
	local r = RUN[s.flight]
	local d = math.sqrt(dx * dx + dz * dz)
	if s.flight == "orbit" then
		return b.hx ~= nil and b.hz * dx - b.hx * dz > 0.8 * d
	elseif r.cone then
		return b.hx ~= nil and b.hx * dx + b.hz * dz > r.cone * d
	end
	return d < r.over + 2
end

-- Whether its rear gun does: anywhere behind it.
function Dogfight.behind(b, dx: number, dz: number): boolean
	return b.hx ~= nil and b.hx * dx + b.hz * dz < 0
end

do
	local DT = 0.1
	-- Moves b as Bugs.step does, and checks it flew on, turning no more than it can.
	local function go(b, s, speed: number, x: number, z: number)
		local d = math.sqrt((x - b.x) ^ 2 + (z - b.z) ^ 2)
		local nx, nz = (x - b.x) / d, (z - b.z) / d
		assert(d > 30, s.flight .. " never stops")
		assert(not b.wasX or nx * b.wasX + nz * b.wasZ >= math.cos(RUN[s.flight].turn * DT) - 1e-6, s.flight .. " never turns on the spot")
		b.x, b.z, b.wasX, b.wasZ = b.x + nx * speed * DT, b.z + nz * speed * DT, nx, nz
	end
	for flight, speed in { runs = 138, dives = 90 } do -- each reaches its enemy again and again
		for start = 0, 5 do
			local b = { x = 60 * math.cos(start), z = 60 * math.sin(start), id = 1, hx = 1, hz = 0 }
			local s, passes, was, low = { flight = flight, range = 500, speed = speed }, 0, false, math.huge
			for _ = 1, 600 do
				local x, z, high = Dogfight.step(b, s, 0, 0, DT)
				go(b, s, speed, x, z)
				low = math.min(low, high :: number)
				passes += if b.past and not was then 1 else 0
				was = b.past
				assert(math.sqrt(b.x ^ 2 + b.z ^ 2) < 400, flight .. " stays by its enemy")
			end
			assert(passes >= 6, `{flight} comes over its enemy again and again: {passes} times a minute`)
			assert(low < RUN[flight].low + 25, flight .. " goes low: " .. low)
		end
	end
	for flight, speed in { orbit = 66, hauls = 66, runs = 138, dives = 90 } do -- waiting, over a block that marches at 10
		for id = 1, 4 do
			local b, s = { x = 90, z = 20, id = id, hx = 1, hz = 0 }, { flight = flight, range = 480, speed = speed }
			for i = 1, 900 do
				local at = i * DT * 10
				go(b, s, speed, Dogfight.circle(b, s, at, 0, DT))
				local off = math.sqrt((b.x - at) ^ 2 + b.z ^ 2)
				assert(i < 300 or off > 15 and off < 180, `{flight} circles over its block: {off}`)
			end
		end
	end
	local b, s, on = { x = 70, z = 0, id = 1 }, { flight = "orbit", range = 480, speed = 66 }, 0
	for i = 1, 600 do
		local x, z = Dogfight.step(b, s, 0, 0, DT)
		go(b, s, 66, x, z)
		local off = math.sqrt(b.x ^ 2 + b.z ^ 2)
		assert(i < 100 or off > 75 and off < 115, "the Gunship keeps its distance: " .. off)
		on += if off < s.range and Dogfight.bears(b, s, -b.x, -b.z) then 1 else 0
	end
	assert(on > 500, "with its gun on its enemy nearly all the time: " .. on)
	-- A Fighter gets on the tail of a Dive Bomber that flies straight on, at its height.
	local f, prey, hits = { x = 0, z = 60, id = 1, hx = 0, hz = 1 }, 0, 0
	local fs = { flight = "runs", range = 500, speed = 138 }
	for _ = 1, 300 do
		prey += 90 * DT
		local x, z, high = Dogfight.step(f, fs, prey, 0, DT, 24)
		assert(high == 24 or f.past, "at its height")
		go(f, fs, 138, x, z)
		hits += if Dogfight.bears(f, fs, prey - f.x, -f.z) then 1 else 0
	end
	assert(hits > 60, "a Fighter keeps after another dragonfly: " .. hits)
	assert(Dogfight.throttle(-100) > 1.2 and Dogfight.throttle(100) < 0.8 and Dogfight.throttle(0) == 1, "faster down than up")
	assert(Dogfight.throttle(0, 0) == ROLL and Dogfight.throttle(0, 50) == 1, "it slows to land")
end

return Dogfight
