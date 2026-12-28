-- Where the hub's turtle is on the Onslaught world map (Travel.luau). It crawls toward the last place picked on the map,
-- even while the map is closed. The world map draws it as a marker (AtlasView.luau); the hub lays its background
-- around it (Background.luau). The server keeps the trip in your save slot and shares it as your Trip attribute.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Travel = require(ReplicatedStorage.Shared.Travel)

local Journey = {}

Journey.location = Travel.location
Journey.beside = Travel.beside

local player = Players.LocalPlayer
local trip
local arrived, facing

local function read()
	arrived = nil
	local saved = player:GetAttribute("Trip") -- nil until your save has loaded
	trip = if saved then HttpService:JSONDecode(saved) else Travel.new()
	Journey.place = trip.place -- the last place picked
end
read()
player:GetAttributeChangedSignal("Trip"):Connect(read)

-- The turtle's position now, and the way it faces.
function Journey.now(): (Vector2, Vector2)
	if arrived then return arrived, facing end
	local pos, heading, remaining = Travel.now(trip)
	if remaining == 0 then arrived, facing = pos, heading end
	return pos, heading
end

function Journey.goTo(id: string)
	arrived = nil
	trip = Travel.goTo(trip, id) -- at once; the server's own follows
	Journey.place = id
	;(ReplicatedStorage:WaitForChild("Travel") :: RemoteEvent):FireServer(id)
end

return Journey
