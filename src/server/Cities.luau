-- One server per city. Public servers are the lobby (menu, world map, tutorial, quick match);
-- each city is a reserved server of this same place, reached by a saved access code so everyone who picks it lands together.
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local MemoryStoreService = game:GetService("MemoryStoreService")

local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Standing = require(script.Parent.Standing)

local Cities = {}

-- Server kind, in ReplicatedStorage's "ServerKind" attribute: "lobby" (public), "city" or "campaign" (both reserved).
-- A reserved server learns which it is from the teleport data of its first arrival.
Cities.isReserved = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
if not Cities.isReserved then
	ReplicatedStorage:SetAttribute("ServerKind", "lobby")
end

function Cities.kind(): string?
	return ReplicatedStorage:GetAttribute("ServerKind")
end

function Cities.waitKind(): string
	while not Cities.kind() do
		ReplicatedStorage:GetAttributeChangedSignal("ServerKind"):Wait()
	end
	return Cities.kind() :: string
end

-- Teleport data, trusted only when it came from one of our own servers.
function Cities.joinData(plr: Player): { [string]: any }?
	local join = plr:GetJoinData()
	if join.SourcePlaceId ~= game.PlaceId or typeof(join.TeleportData) ~= "table" then
		return nil
	end
	return join.TeleportData
end

-- Safe to call more than once per player; only the first arrival decides.
function Cities.decide(plr: Player)
	if Cities.kind() then
		return
	end
	local data = Cities.joinData(plr)
	if data and data.drill==plr.UserId then
		ReplicatedStorage:SetAttribute("DrillOwner",plr.UserId)
		ReplicatedStorage:SetAttribute("ServerKind","lobby")
		return
	end
	if data and typeof(data.city) == "string" and WorldMap.byId[data.city] then
		ReplicatedStorage:SetAttribute("CityId", data.city) -- before ServerKind: World.build waits on that, then reads this
	end
	ReplicatedStorage:SetAttribute("ServerKind", if data and data.campaign then "campaign" else "city")
end

local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "CityServers")

local remote = require(script.Parent.Remote)
local join, joinResult = remote("JoinCity"), remote("JoinResult")

local function accessCode(cityId: string): string
	local code = store:GetAsync(cityId)
	if not code then
		local fresh = TeleportService:ReserveServer(game.PlaceId)
		-- Two lobbies may reserve at once; the first saved code wins so the city stays one server.
		code = store:UpdateAsync(cityId, function(old)
			return old or fresh
		end)
	end
	return code
end

local joining: { [Player]: boolean } = {}

-- Lobby-side checks shared by the world map and Quick Match. Replies with JoinResult(ok, text, fallback);
-- fallback = true tells the client to play the lobby's own battle instead (Quick Match in Studio).
local function canTeleport(plr: Player, fallback: boolean): boolean
	if Cities.kind() ~= "lobby" or joining[plr] or not plr:GetAttribute("TutorialDone") then
		return false
	end
	if RunService:IsStudio() then
		local text = if fallback then "Studio can't join cities. Fighting the local battle instead." else "Studio can't join cities. Play the published game from Roblox to try them."
		joinResult:FireClient(plr, false, text, fallback)
		return false
	end
	if not okStore then
		joinResult:FireClient(plr, false, "The world map is offline right now. Try again soon.", fallback)
		return false
	end
	return true
end

local function teleportToCity(plr: Player, cityId: string)
	local city = WorldMap.byId[cityId]
	joining[plr] = true
	plr:SetAttribute("TravelTo", city.name)
	joinResult:FireClient(plr, true, "Travelling to " .. city.name .. "...")
	if not Standing.flush(plr) then
		plr:SetAttribute("TravelTo", nil)
		joining[plr] = nil
		joinResult:FireClient(plr, false, "Couldn't confirm your save. Try again before traveling.")
		return
	end
	local ok, err = pcall(function()
		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = accessCode(cityId)
		options:SetTeleportData({ city = cityId, hero = plr:GetAttribute("Hero") })
		TeleportService:TeleportAsync(game.PlaceId, { plr }, options)
	end)
	joining[plr] = nil
	if not ok then
		plr:SetAttribute("TravelTo", nil)
		warn("Teleport to city failed:", err)
		joinResult:FireClient(plr, false, "Couldn't reach " .. city.name .. ". Try again.")
	end
end

join.OnServerEvent:Connect(function(plr, cityId)
	local poi = typeof(cityId) == "string" and WorldMap.byId[cityId]
	if plr:GetAttribute("Tour") then
		if cityId~="glasshollow" or plr:GetAttribute("TourRooms")~=31 then
			joinResult:FireClient(plr,false,"Finish the Shellrazer tour first.")
			return
		end
		require(script.Parent.Session).graduate(plr)
	end
	if poi and RunService:IsStudio() and Cities.kind()=="lobby" and plr:GetAttribute("TutorialDone") then
		ReplicatedStorage:SetAttribute("CityId",cityId)
		ReplicatedStorage:SetAttribute("CityName",poi.name)
		joinResult:FireClient(plr,false,"Studio: playing "..poi.name.." locally.",true)
	elseif poi and canTeleport(plr, false) then
		teleportToCity(plr, cityId)
	end
end)

-- Quick Match: the busiest city with a free slot, so battles fill up and start fast; if no city is running, a random one.
-- loads: { [cityId] = players }. roll in [0, 1). canEnter (optional): skip POIs it says no to (faction homes).
function Cities.pickQuickMatch(loads: { [string]: number }, maxPlayers: number, roll: number, canEnter: ((any) -> boolean)?): string?
	local best, bestN = nil, 0
	for _, poi in WorldMap.list do
		local n = loads[poi.id] or 0
		if n > bestN and n < maxPlayers and (not canEnter or canEnter(poi)) then
			best, bestN = poi.id, n
		end
	end
	if best then
		return best
	end
	local open = {}
	for _, poi in WorldMap.list do
		if (loads[poi.id] or 0) < maxPlayers and (not canEnter or canEnter(poi)) then
			table.insert(open, poi.id)
		end
	end
	return open[math.floor(roll * #open) + 1]
end
do
	local a, b = WorldMap.list[1].id, WorldMap.list[2].id
	assert(Cities.pickQuickMatch({ [a] = 3, [b] = 10 }, 25, 0) == b, "busiest open city wins")
	assert(Cities.pickQuickMatch({ [a] = 3, [b] = 25 }, 25, 0) == a, "full cities are skipped")
	assert(Cities.pickQuickMatch({}, 25, 0) == a, "nobody playing: pick from all")
	local full = {}
	for _, poi in WorldMap.list do
		full[poi.id] = 25
	end
	assert(Cities.pickQuickMatch(full, 25, 0) == nil, "everything full: nothing")
	assert(Cities.pickQuickMatch({ [a] = 3, [b] = 10 }, 25, 0, function(poi) return poi.id ~= b end) == a, "skips POIs you can't enter")
end

-- City servers report their player count every few seconds; entries expire, so dead servers drop out.
local REPORT_EVERY, REPORT_TTL = 15, 45
local okLoad, loadMap = pcall(MemoryStoreService.GetSortedMap, MemoryStoreService, "CityLoad")

local quickMatch = remote("QuickMatch")
quickMatch.OnServerEvent:Connect(function(plr)
	if not canTeleport(plr, true) then
		return
	end
	local loads = {}
	if okLoad then
		local ok, items = pcall(loadMap.GetRangeAsync, loadMap, Enum.SortDirection.Ascending, 100)
		if ok then
			for _, item in items do
				if typeof(item.value) == "number" then
					loads[item.key] = item.value
				end
			end
		end
	end
	local cityId = Cities.pickQuickMatch(loads, Players.MaxPlayers, math.random(), function(poi)
		return Standing.canEnter(plr, poi)
	end)
	if cityId then
		teleportToCity(plr, cityId)
	else
		joinResult:FireClient(plr, false, "Every battle is full. Fighting on the outskirts instead.", true)
	end
end)

TeleportService.TeleportInitFailed:Connect(function(plr, _, message)
	plr:SetAttribute("TravelTo", nil)
	joining[plr] = nil
	joinResult:FireClient(plr, false, "Teleport failed: " .. message)
end)

-- In a reserved server: name a city server after its city, and carry the player's hero over.
-- City teleports send `hero`; campaign teleports send `heroes`, keyed by UserId as a string.
function Cities.arrive(plr: Player)
	local data = Cities.joinData(plr)
	if not data then
		return
	end
	local city = typeof(data.city) == "string" and WorldMap.byId[data.city]
	if city and not ReplicatedStorage:GetAttribute("CityName") then
		ReplicatedStorage:SetAttribute("CityName", city.name)
		if okLoad then
			task.spawn(function()
				while true do
					pcall(loadMap.SetAsync, loadMap, data.city, #Players:GetPlayers(), REPORT_TTL)
					task.wait(REPORT_EVERY)
				end
			end)
		end
	end
	local id = data.hero
	if typeof(data.heroes) == "table" then
		id = data.heroes[tostring(plr.UserId)]
	end
	local hero = typeof(id) == "string" and Heroes.byId[id]
	if hero and Heroes.unlocked(hero, plr) then
		plr:SetAttribute("Hero", id)
	end
end

return Cities
