-- The hub turtle's trip over the Onslaught world map, in map studs from the map's centre: it crawls at
-- Config.Hub.mapSpeed to beside the last place picked. A trip is { place, x, y, t }: where it's headed, and where and
-- when (server time) it set off; where it is now follows from those, so it walks on while you battle or are away.
-- Saved with the save slot (server/Standing.luau), which shows it to your client as the Trip attribute.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(script.Parent.Config)
local WorldMap = require(script.Parent.WorldMap)

local Travel = {}

local START = "glasshollow"
local NEXT_TO = 18 -- map studs short of a POI's centre: beside it, outside a hive city's scatter of homes

local pois = ReplicatedStorage.Shared.Models.Maps.WorldMap.Pois
local centres: { [string]: Vector2 } = {} -- measured once each: Travel.now runs every frame

-- A POI's centre on the map's ground plane (the WorldMap model is built around the origin).
function Travel.poi(id: string): Vector2
	if not centres[id] then
		local cf = (pois:FindFirstChild(id) :: Model):GetBoundingBox()
		centres[id] = Vector2.new(cf.X, cf.Z)
	end
	return centres[id]
end

-- The spot beside a POI, on the side `dir` (unit) points to.
function Travel.beside(id: string, dir: Vector2): Vector2
	return Travel.poi(id) + dir * NEXT_TO
end

-- A trip that hasn't set off: beside START.
function Travel.new()
	local pos = Travel.beside(START, Vector2.xAxis)
	return { place = START, x = pos.X, y = pos.Y, t = 0 }
end

-- A saved trip, or a new one if anything about it is missing or wrong.
function Travel.clean(saved: any)
	if typeof(saved) ~= "table" or typeof(saved.place) ~= "string" or not WorldMap.byId[saved.place] then
		return Travel.new()
	end
	for _, k in { "x", "y", "t" } do
		if typeof(saved[k]) ~= "number" or math.abs(saved[k]) >= 1e12 or saved[k] ~= saved[k] then
			return Travel.new()
		end
	end
	return { place = saved.place, x = saved.x, y = saved.y, t = math.min(saved.t, workspace:GetServerTimeNow()) }
end

-- Where it is, the way it faces (unit), and the seconds until it's there (0: it has arrived). at: server time, now if
-- left out. It stops beside the place, on the side it comes from.
function Travel.now(trip, at: number?): (Vector2, Vector2, number)
	local from, poi = Vector2.new(trip.x, trip.y), Travel.poi(trip.place)
	local off = from - poi
	local target = if off.Magnitude > NEXT_TO then poi + off.Unit * NEXT_TO else from
	local to = target - from
	local heading = if to.Magnitude > 0.01 then to.Unit else Vector2.xAxis
	local gone = Config.Hub.mapSpeed * math.max(0, (at or workspace:GetServerTimeNow()) - trip.t)
	if gone >= to.Magnitude then
		return target, heading, 0
	end
	return from + heading * gone, heading, (to.Magnitude - gone) / Config.Hub.mapSpeed
end

-- The trip from where this one is now to another POI. The same one if it's headed there already.
function Travel.goTo(trip, id: string)
	if id == trip.place then
		return trip
	end
	local pos = Travel.now(trip)
	return { place = id, x = pos.X, y = pos.Y, t = workspace:GetServerTimeNow() }
end

-- The POI it's beside, nil on the road.
function Travel.at(trip): string?
	local _, _, left = Travel.now(trip)
	return if left <= 0 then trip.place else nil
end

function Travel.selfTest()
	local home = Travel.new()
	assert(Travel.at(home) == START and Travel.goTo(home, START) == home, "starts there, and stays")
	local trip = { place = "kesh", x = home.x, y = home.y, t = 1000 }
	local pos, _, left = Travel.now(trip, 1000)
	assert(left > 0 and (pos - Vector2.new(home.x, home.y)).Magnitude < 1e-3, "sets off from where it was")
	local _, _, half = Travel.now(trip, 1000 + left / 2)
	assert(math.abs(half - left / 2) < 1e-2, "walks at a steady pace")
	local there, _, none = Travel.now(trip, 1001 + left)
	assert(none == 0 and math.abs((there - Travel.poi("kesh")).Magnitude - NEXT_TO) < 1e-2, "arrives beside it")
	assert(Travel.clean({ place = "nowhere", x = 0, y = 0, t = 0 }).place == START, "junk starts over")
	assert(Travel.clean({ place = "kesh", x = 5, y = 6, t = 7 }).x == 5, "a good one is kept")
end

return Travel
