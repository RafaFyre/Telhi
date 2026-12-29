-- How the dragonflies fly in a fight, by a unit's `flight` (Units.luau). Bugs.step asks for it once a tick for each live one with an enemy.
--   hover  the Gunship: stands off, holding still and strafing round its enemy by turns, its left side (its gun) to it (the client turns it so: BugView)
--   runs   the Fighter: in at its enemy, guns ahead, over it, on, and round again
--   dives  the Dive Bomber: the same from high up, down to drop its bombs right over it
-- b.hx, b.hz: the way it's heading, for the two that can only fly forward.
local Dogfight = {}

local HOLD, STRAFE = 3, 5 -- seconds of each, by turns
local STAND = 0.55 -- of its range: how far off a Gunship keeps
local SWING = 0.6 -- radians round its enemy it aims to go at a time
local RUN = {
	runs = { turn = 2.4, out = 50, over = 9, high = 12, low = 12, cone = 0.94, tilt = 0 }, -- radians a second; how far past its enemy it goes before it turns
	dives = { turn = 2, out = 42, over = 7, high = 26, low = 9, cone = nil, tilt = 34 }, -- high and low: studs up; tilt: how far from its enemy it starts down
}

-- One tick of its flight at the enemy at (tx, tz). Returns where to go and how high to fly over what's under it (nil: as high as it always does).
function Dogfight.step(b, s, tx: number, tz: number, now: number, dt: number): (number, number, number?)
	local dx, dz = tx - b.x, tz - b.z
	local d = math.max(0.01, math.sqrt(dx * dx + dz * dz))
	if s.flight == "hover" then
		local off = s.range * STAND
		local t = now + b.id * 1.7
		local lap = t // (HOLD + STRAFE)
		if d > s.range * 0.9 or d < off * 0.4 then -- too far, or it's come under him
			return tx - dx / d * off, tz - dz / d * off
		elseif t % (HOLD + STRAFE) < HOLD then
			return b.x, b.z
		end
		local a = math.atan2(-dz, -dx) + (if lap % 2 == 0 then SWING else -SWING)
		return tx + math.cos(a) * off, tz + math.sin(a) * off
	end
	local r = RUN[s.flight]
	if not b.hx then
		b.hx, b.hz = dx / d, dz / d
	end
	if b.past then
		b.past = d < r.out
	elseif d < r.over then
		b.past = true
	end
	if not b.past then -- round toward it, no faster than it can turn
		local by = math.atan2(b.hx * dz - b.hz * dx, b.hx * dx + b.hz * dz)
		by = math.clamp(by, -r.turn * dt, r.turn * dt)
		local cos, sin = math.cos(by), math.sin(by)
		b.hx, b.hz = b.hx * cos - b.hz * sin, b.hx * sin + b.hz * cos
	end
	local high = r.high
	if r.tilt > 0 and not b.past and b.hx * dx + b.hz * dz > 0 then
		high = r.low + (r.high - r.low) * math.clamp((d - r.over) / (r.tilt - r.over), 0, 1)
	end
	return b.x + b.hx * 40, b.z + b.hz * 40, high
end

-- Whether its main weapon bears on an enemy (dx, dz) away: ahead of a Fighter's fixed guns, right under a Dive Bomber.
function Dogfight.bears(b, s, dx: number, dz: number): boolean
	local r = RUN[s.flight]
	if not r then
		return true
	end
	local d = math.sqrt(dx * dx + dz * dz)
	if r.cone then
		return b.hx ~= nil and b.hx * dx + b.hz * dz > r.cone * d
	end
	return d < r.over + 2
end

-- Whether its rear gun does: anywhere behind it.
function Dogfight.behind(b, dx: number, dz: number): boolean
	return b.hx ~= nil and b.hx * dx + b.hz * dz < 0
end

do -- each reaches its enemy again and again, and the Gunship keeps its distance
	for _, flight in { "runs", "dives" } do
		for start = 0, 5 do
			local b = { x = 60 * math.cos(start), z = 60 * math.sin(start), id = 1, hx = 1, hz = 0 }
			local s, passes, was = { flight = flight, range = 50 }, 0, false
			local speed, low = if flight == "runs" then 46 else 30, math.huge
			for i = 1, 600 do
				local x, z, high = Dogfight.step(b, s, 0, 0, i / 10, 0.1)
				local d = math.sqrt((x - b.x) ^ 2 + (z - b.z) ^ 2)
				b.x, b.z = b.x + (x - b.x) / d * speed / 10, b.z + (z - b.z) / d * speed / 10
				low = math.min(low, high or 0)
				passes += if b.past and not was then 1 else 0
				was = b.past
				assert(math.sqrt(b.x ^ 2 + b.z ^ 2) < 110, flight .. " stays by its enemy")
			end
			assert(passes >= 8, `{flight} comes over its enemy again and again: {passes} times a minute`)
			assert(flight == "runs" or low < 12, "a dive goes low: " .. low)
		end
	end
	local b, s, still, near, far = { x = 70, z = 0, id = 1 }, { flight = "hover", range = 48 }, 0, math.huge, 0
	for i = 1, 600 do
		local x, z = Dogfight.step(b, s, 0, 0, i / 10, 0.1)
		local d = math.sqrt((x - b.x) ^ 2 + (z - b.z) ^ 2)
		if d < 1 then
			still += 1
		else
			b.x, b.z = b.x + (x - b.x) * math.min(1, 2.2 / d), b.z + (z - b.z) * math.min(1, 2.2 / d)
		end
		if i > 60 then
			local off = math.sqrt(b.x ^ 2 + b.z ^ 2)
			near, far = math.min(near, off), math.max(far, off)
		end
	end
	assert(still > 100 and still < 400, "it holds still, and strafes, by turns: " .. still)
	assert(near > 15 and far < 48, `it keeps its distance: {near} to {far}`)
end

return Dogfight
