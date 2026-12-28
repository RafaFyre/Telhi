-- Campaigns: a party conquers its own copy of the world map against the Swarm (rules in CampaignRules.luau).
-- Lobby: players form a party; the leader starts, and the whole party moves to a fresh reserved "campaign" server.
-- Campaign server: the commander picks battles on the map; each one runs a finite wave battle, then the map updates and saves.
-- In Studio, where teleports don't work, the campaign runs inside the lobby server instead so it can be tested.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local CampaignRules = require(ReplicatedStorage.Shared.CampaignRules)
local Cities = require(script.Parent.Cities)
local Session = require(script.Parent.Session)
local Director = require(script.Parent.Director)

local Campaign = {}

local MAX_PARTY = 6
local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "Campaigns")
if not okStore then
	store = nil
end

local remote = require(script.Parent.Remote)
local partyCmd, partyList, partyResult = remote("Party"), remote("PartyList"), remote("PartyResult")
local campaignCmd = remote("CampaignCmd")
local stateValue = Instance.new("StringValue")
stateValue.Name = "CampaignState"
stateValue.Parent = ReplicatedStorage

local statusValue: StringValue
function Campaign.init(status: StringValue)
	statusValue = status
end

------------------------------------------------------------------ campaign server side

local rng = Random.new()
local active = nil -- { saveId, state, players: { Player }, battle: string?, result: string?, unsaved: true if its save couldn't be read }

local function commander(): Player?
	if not active then
		return nil
	end
	for _, p in active.players do
		if p.UserId == active.saveId then
			return p
		end
	end
	return active.players[1]
end

local function publish()
	if not active then
		stateValue.Value = ""
		return
	end
	local c = commander()
	stateValue.Value = HttpService:JSONEncode({
		owner = active.state.owner,
		threatened = active.state.threatened,
		turn = active.state.turn,
		phase = active.state.phase,
		battle = active.battle,
		result = active.result,
		commander = c and c.DisplayName or "",
		commanderId = c and c.UserId or 0,
	})
end

-- Yields. Its state, and whether the save was there to read: if not, it must never be written over.
local function load(saveId: number, fresh: boolean): (any, boolean)
	local ok, saved = true, nil
	if store and not fresh then
		ok, saved = require(script.Parent.LoadSave)(store, "c_", saveId)
		if not ok then
			warn("Telhi: couldn't load campaign " .. saveId .. ": " .. tostring(saved))
		elseif typeof(saved) == "table" and saved.phase == "map" and typeof(saved.owner) == "table" then
			-- Drop Locations the map no longer has, and add new ones as Swarm-held.
			local owner = {}
			for _, p in WorldMap.list do
				owner[p.id] = if saved.owner[p.id] == "player" then "player" else "swarm"
			end
			saved.owner = owner
			if saved.threatened and owner[saved.threatened] ~= "player" then
				saved.threatened = nil
			end
			return saved, true
		end
	end
	return CampaignRules.new(WorldMap.list, CampaignRules.START), ok
end

local function save()
	if store and active and not active.unsaved then
		local ok, err = pcall(store.SetAsync, store, require(script.Parent.SaveKey)("c_", active.saveId), active.state)
		if not ok then
			warn("Telhi: couldn't save the campaign, trying again after the next battle: " .. tostring(err))
		end
	end
end

local function addPlayer(p: Player)
	if active and not table.find(active.players, p) then
		table.insert(active.players, p)
		p:SetAttribute("Campaign", true)
		if active.battle then -- arrived mid-battle: straight in
			Session.travel(p, "Campaign", WorldMap.byId[active.battle].name)
		end
		publish()
	end
end

local function begin(saveId: number, fresh: boolean)
	local state, ok = load(saveId, fresh)
	active = {
		saveId = saveId, state = state, players = {}, battle = nil, unsaved = not ok,
		result = if ok then nil else "Your campaign couldn't be loaded. It's safe, but this one won't be saved.",
	}
end

local function endBattle(id: string, won: boolean)
	if not active then
		return
	end
	local location = WorldMap.byId[id]
	CampaignRules.resolve(WorldMap.list, active.state, id, won, rng:NextNumber())
	active.battle = nil
	active.result = if won then "You took " .. location.name .. "." else "The enemy held " .. location.name .. "."
	for _, p in active.players do
		Session.endMode(p)
	end
	save()
	publish()
	statusValue.Value = ""
	-- The lobby watches Mode and restarts only for remaining players.
end

local function startBattle(id: string)
	local location = WorldMap.byId[id]
	active.battle = id
	active.state.phase = "battle"
	active.result = nil
	publish()
	for _, p in active.players do
		Session.travel(p, "Campaign", location.name)
	end
	Director.start({
		label = location.name,
		cityId = id,
		battleType = if location.battles then location.battles[1] else "Onslaught",
		targetWaves = if location.battles and location.battles[1]=="Clash" then nil else CampaignRules.targetWaves(location, active.state.turn),
		onEnd = function(won)
			endBattle(id, won)
		end,
	})
end

local function removePlayer(p: Player)
	if not active then
		return
	end
	local i = table.find(active.players, p)
	if not i then
		return
	end
	table.remove(active.players, i)
	p:SetAttribute("Campaign", nil)
	if #active.players == 0 then
		local wasBattle = active.battle ~= nil
		active = nil
		publish()
		if wasBattle and Cities.kind() == "lobby" then
			Director.stop()
			require(script.Parent.Bugs).clear(true)
			require(script.Parent.Turtles).cancel()
		end
	else
		publish()
	end
end

campaignCmd.OnServerEvent:Connect(function(plr, action, arg)
	if not active or not table.find(active.players, plr) then
		return
	end
	if action == "attack" then
		if plr == commander() and typeof(arg) == "string" and CampaignRules.canAttack(WorldMap.list, active.state, arg) then
			startBattle(arg)
		end
	elseif action == "new" then
		local phase = active.state.phase
		if plr == commander() and (phase == "won" or phase == "lost") then
			active.state = CampaignRules.new(WorldMap.list, CampaignRules.START)
			active.result = nil
			save()
			publish()
		end
	elseif action == "quit" then
		if Cities.kind() == "lobby" then
			Session.endMode(plr)
			removePlayer(plr)
		else
			pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { plr }) -- back to a public lobby
		end
	end
end)

-- Arrivals in a campaign server. The first loads the campaign; whoever comes meanwhile waits for it.
local loading = false
local function onArrive(plr: Player)
	if not Cities.isReserved then
		return
	end
	Cities.decide(plr)
	if Cities.kind() ~= "campaign" then
		return
	end
	while not active do
		if loading then
			task.wait()
		else
			loading = true
			local data = Cities.joinData(plr) or {}
			local saveId = if typeof(data.leader) == "number" then data.leader else plr.UserId
			begin(saveId, data.fresh == true)
			loading = false
		end
	end
	if plr.Parent then -- still here after the wait
		addPlayer(plr)
	end
end
Players.PlayerAdded:Connect(onArrive)

------------------------------------------------------------------ lobby side: parties

local parties: { [Player]: { Player } } = {} -- leader -> members, leader first

local function partyOf(plr: Player): (Player?, { Player }?)
	for leader, members in parties do
		if table.find(members, plr) then
			return leader, members
		end
	end
	return nil, nil
end

local function broadcastParties()
	local list = {}
	for leader, members in parties do
		local m = {}
		for _, p in members do
			table.insert(m, { id = p.UserId, name = p.DisplayName })
		end
		table.insert(list, { leaderId = leader.UserId, leader = leader.DisplayName, members = m })
	end
	partyList:FireAllClients(list)
end

local function leaveParty(plr: Player)
	local leader, members = partyOf(plr)
	if not leader then
		return
	end
	if leader == plr then
		parties[plr] = nil -- the leader leaving disbands the party
	else
		table.remove(members :: { Player }, table.find(members :: { Player }, plr) :: number)
	end
	broadcastParties()
end

local function startCampaign(leader: Player, members: { Player }, fresh: boolean)
	if RunService:IsStudio() then
		if active then
			partyResult:FireClient(leader, "A campaign is already running on this test server.")
			return
		end
		parties[leader] = nil
		broadcastParties()
		begin(leader.UserId, fresh)
		for _, p in members do
			addPlayer(p)
		end
		return
	end

	local heroes = {}
	for _, p in members do
		heroes[tostring(p.UserId)] = p:GetAttribute("Hero")
	end
	for _, p in members do
		partyResult:FireClient(p, "Marching to the campaign...")
	end
	local ok, err = pcall(function()
		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = TeleportService:ReserveServer(game.PlaceId)
		options:SetTeleportData({ campaign = true, leader = leader.UserId, fresh = fresh, heroes = heroes })
		TeleportService:TeleportAsync(game.PlaceId, members, options)
	end)
	if ok then
		parties[leader] = nil
		broadcastParties()
	else
		warn("Campaign teleport failed:", err)
		for _, p in members do
			partyResult:FireClient(p, "Couldn't start the campaign. Try again.")
		end
	end
end

partyCmd.OnServerEvent:Connect(function(plr, action, arg)
	if Cities.kind() ~= "lobby" or not plr:GetAttribute("TutorialDone") or plr:GetAttribute("Campaign") then
		return
	end
	if action == "list" then
		broadcastParties()
	elseif action == "create" then
		if not partyOf(plr) then
			parties[plr] = { plr }
			broadcastParties()
		end
	elseif action == "join" then
		if partyOf(plr) or typeof(arg) ~= "number" then
			return
		end
		for leader, members in parties do
			if leader.UserId == arg and #members < MAX_PARTY then
				table.insert(members, plr)
				broadcastParties()
				return
			end
		end
	elseif action == "leave" then
		leaveParty(plr)
	elseif action == "start" then
		local members = parties[plr]
		if members then
			startCampaign(plr, table.clone(members), arg == true)
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	leaveParty(plr)
	removePlayer(plr)
end)

return Campaign
