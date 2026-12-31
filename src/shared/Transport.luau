-- Ability 6's dragonfly: where it is at any time, the same on the server and on every client, by the attributes of its model in workspace.Transports
-- (server/Transport.luau): From, To, Start, Time.
local Transport = {}

Transport.COOLDOWN = 90 -- seconds from the call
Transport.SPEED = 600 -- studs a second, on average
Transport.SCALE = 2 -- times a dragonfly of the armies: a hero sits on it
Transport.SEAT = Vector3.new(0, 5.1, 1) -- his root's place over its Body, on the saddle behind the pilot
local CRUISE = 1200 -- studs over the higher end that it flies, over any fort
local CLIMB = 0.22 -- of the way that it's climbing, and again coming down

function Transport.time(from: Vector3, to: Vector3): number
	return math.max(5, ((to - from) * Vector3.new(1, 0, 1)).Magnitude / Transport.SPEED, math.abs(to.Y - from.Y) / 400)
end

local function smooth(k: number): number
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Its place k (0 to 1) of the way. A short hop stays low; one that starts high up only comes down.
function Transport.path(from: Vector3, to: Vector3, k: number): Vector3
	local flat = ((to - from) * Vector3.new(1, 0, 1)).Magnitude
	local top = math.max(from.Y, to.Y, math.min(from.Y, to.Y) + math.min(CRUISE, flat * 0.4))
	local at = from + (to - from) * smooth(k)
	return Vector3.new(at.X, from.Y + (top - from.Y) * smooth(k / CLIMB) + (to.Y - top) * smooth((k - 1 + CLIMB) / CLIMB), at.Z)
end

-- The frame of its Body now, level, facing where it goes.
function Transport.at(m: Instance, now: number): CFrame
	local from, to = m:GetAttribute("From"), m:GetAttribute("To")
	local p = Transport.path(from, to, (now - m:GetAttribute("Start")) / m:GetAttribute("Time"))
	local way = (to - from) * Vector3.new(1, 0, 1)
	return if way.Magnitude > 1 then CFrame.lookAt(p, p + way) else CFrame.new(p)
end

return Transport
