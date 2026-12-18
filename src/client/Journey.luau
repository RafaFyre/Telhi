-- Where the hub's turtle is on the Onslaught world map: map studs from the map's centre (the WorldMap model is built
-- around the origin). It starts beside Glasshollow and crawls, at Config.Hub.mapSpeed, toward the last place picked
-- on the map, even while the map is closed. The world map draws it as a marker (WorldMapView.luau); the hub lays its
-- background around it (Background.luau).
-- shortcut: client only and not saved, so a rejoin starts at Glasshollow again; move it to the server when where you
-- are starts to matter (e.g. only joining battles you've reached).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Journey = {}

local pois = ReplicatedStorage.Shared.Models.Maps.WorldMap.Pois

-- A POI's centre on the map's ground plane.
function Journey.poi(id: string): Vector2
	local cf = (pois:FindFirstChild(id) :: Model):GetBoundingBox()
	return Vector2.new(cf.X, cf.Z)
end

local NEXT_TO = 18 -- map studs short of a POI's centre: beside it, outside a hive city's scatter of homes
Journey.place = "glasshollow" -- the last place picked

-- The spot beside a POI, on the side `dir` (unit) points to.
function Journey.beside(id: string, dir: Vector2): Vector2
	return Journey.poi(id) + dir * NEXT_TO
end

local pos = Journey.beside(Journey.place, Vector2.xAxis)
local target = pos
local heading = Vector2.new(1, 0)
local last = os.clock()

-- The turtle's position now, and the way it faces (unit, kept after it arrives).
function Journey.now(): (Vector2, Vector2)
	local t = os.clock()
	local step = Config.Hub.mapSpeed * (t - last)
	last = t
	local to = target - pos
	if to.Magnitude <= step then
		pos = target
	else
		heading = to.Unit
		pos += heading * step
	end
	return pos, heading
end

-- Head for a POI, stopping beside it on the side the turtle comes from.
function Journey.goTo(id: string)
	Journey.place = id
	Journey.now()
	local at = Journey.poi(id)
	local from = pos - at
	target = if from.Magnitude > NEXT_TO then at + from.Unit * NEXT_TO else pos
end

return Journey
