-- Faction standing and Onslaught saves (rules in Factions.luau). Each player has Factions.SAVES save slots, each with
-- its own standing with every faction, its own membership, its own warband (Shared/Warband.luau) and its own
-- place on the world map (Shared/Travel.luau); loading another save swaps them all. Saved in the "Factions" DataStore. Clients read the attributes Save (slot number), Faction (id
-- or nil), Standing_<id>, Warband and Trip (both JSON).
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Factions = require(ReplicatedStorage.Shared.Factions)
local WorldMap = require(ReplicatedStorage.Shared.OnslaughtAtlas)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Warband = require(ReplicatedStorage.Shared.Warband)
local Progress = require(script.Parent.Progress)
local Score = require(script.Parent.Score)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Travel = require(ReplicatedStorage.Shared.Travel)

local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "Factions")
if not okStore or game.GameId == 0 then
	store = nil -- Session.luau already warns that progress won't save
end

local Standing = {}

-- Never write a profile after a failed load. Each change advances its revision.
local shuttingDown = false
local profiles: { [Player]: any } = {}

local function current(plr: Player)
	local p = profiles[plr]
	return p and p.slots[p.slot]
end

local function sync(plr: Player)
	local p, slot = profiles[plr], current(plr)
	plr:SetAttribute("Save", p.slot)
	plr:SetAttribute("Faction", slot.faction)
	plr:SetAttribute("Warband", HttpService:JSONEncode(slot.warband))
	plr:SetAttribute("Trip", HttpService:JSONEncode(slot.trip))
	for _, f in Factions.list do
		plr:SetAttribute("Standing_" .. f.id, slot.standing[f.id])
	end
	local hero = Heroes.byId[plr:GetAttribute("Hero")]
	if hero and not Heroes.unlocked(hero, plr) then
		plr:SetAttribute("Hero", Heroes.default) -- left the faction whose hero this was
	end
end

local SAVE_AFTER = 2

local function writePending(plr: Player, p)
	if p.saving or p.saved == p.revision then
		return
	end
	p.saving = true
	p.timer = nil -- invalidate any earlier delayed callback
	while p.saved ~= p.revision do
		local revision = p.revision
		local ok, err = pcall(store.SetAsync, store, require(script.Parent.SaveKey)("f_", plr.UserId), { slot = p.slot, slots = p.slots })
		if not ok then
			warn("Telhi: couldn't save " .. plr.Name .. "'s factions: " .. tostring(err))
			break
		end
		p.saved = revision -- changes made while SetAsync yielded still need a write
	end
	p.saving = false
end

local function schedule(plr: Player, p, seconds: number)
	if p.timer or p.saving then
		return
	end
	local token = {}
	p.timer = token
	task.delay(seconds, function()
		if profiles[plr] == p and p.timer == token then
			writePending(plr, p)
		end
	end)
end

local function save(plr: Player, delayed: boolean?)
	local p = profiles[plr]
	if not store or not p or not p.loaded then
		return
	end
	p.revision += 1
	if delayed then
		schedule(plr, p, SAVE_AFTER)
	else
		writePending(plr, p)
	end
end

-- A saved slot, checked field by field; anything missing or wrong starts fresh.
local function clean(saved): any
	local slot: any = Factions.newSlot()
	slot.warband = Warband.clean(typeof(saved) == "table" and saved.warband)
	slot.trip = Travel.clean(typeof(saved) == "table" and saved.trip)
	if typeof(saved) == "table" and typeof(saved.standing) == "table" then
		for _, f in Factions.list do
			local n = saved.standing[f.id]
			if typeof(n) == "number" and n == n then
				slot.standing[f.id] = math.clamp(n, Factions.MIN, Factions.MAX)
			end
		end
		if typeof(saved.faction) == "string" and Factions.byId[saved.faction] then
			slot.faction = saved.faction
		end
	end
	return slot
end

-- Yields. False if the save couldn't be read. Call before anything checks Heroes.unlocked for this player (Session does, before Cities.arrive).
function Standing.load(plr: Player): boolean
	local saved, ok = nil, true
	if store then
		ok, saved = require(script.Parent.LoadSave)(store, "f_", plr.UserId)
		if not ok then
			warn("Telhi: couldn't load " .. plr.Name .. "'s factions: " .. tostring(saved))
		end
	end
	local p = { slot = 1, slots = {}, loaded = ok, revision = 0, saved = 0 }
	for i = 1, Factions.SAVES do
		p.slots[i] = clean(typeof(saved) == "table" and typeof(saved.slots) == "table" and saved.slots[i])
	end
	if typeof(saved) == "table" and typeof(saved.slot) == "number" and p.slots[saved.slot] then
		p.slot = saved.slot
	end
	if plr.Parent and not shuttingDown then
		profiles[plr] = p
		sync(plr)
	end
	return ok
end

-- The save slot plr is playing, nil until it's loaded. After changing it, commit.
Standing.slot = current

function Standing.commit(plr: Player)
	sync(plr)
	save(plr)
end

-- The same for changes that come in bursts (equipping creeps, picks on the world map): shown at once, saved together SAVE_AFTER seconds later.
function Standing.commitSoon(plr: Player)
	sync(plr)
	save(plr, true)
end

-- Wait for an existing writer before deciding whether another attempt is needed.
function Standing.flush(plr: Player): boolean
	local p = profiles[plr]
	if not p or not p.loaded or not store then
		return false
	end
	while p.saving do
		task.wait()
	end
	writePending(plr, p)
	return p.saved == p.revision
end

-- Retry failed writes even if no more changes arrive.
task.spawn(function()
	while true do
		task.wait(30)
		for plr, p in profiles do
			if p.saved ~= p.revision and not p.timer and not p.saving then
				task.spawn(writePending, plr, p)
			end
		end
	end
end)

-- A mission of this kind (Config.Missions) done on this server: it counts toward hiring, and pays Coin and Prestige, for everyone in the battle.
local BATTLE = { Onslaught = true, QuickMatch = true }
function Standing.mission(kind: string, coin: number)
	for _, plr in Players:GetPlayers() do
		if BATTLE[plr:GetAttribute("Mode")] then
			Progress.earn(plr, coin, Progression.BXP_MISSION)
			Score.objective(plr)
		end
		local slot = current(plr)
		if slot and BATTLE[plr:GetAttribute("Mode")] then
			slot.warband.missions[kind] = (slot.warband.missions[kind] or 0) + 1
			task.spawn(Standing.commit, plr)
		end
	end
end

-- All factions may fight at every Location but the Ruin's, cut off past the mountains.
function Standing.canEnter(_plr: Player, location): boolean
	return not location.ruin
end

-- A battle won on this server: it pays Prestige, and `coin` if given (Progress), and everyone fighting it aids the faction whose land this city is on, if any.
function Standing.win(coin: number?)
	Progress.win(coin)
	local location = WorldMap.byId[ReplicatedStorage:GetAttribute("CityId") or ""]
	if not location or not location.faction then
		return
	end
	for _, plr in Players:GetPlayers() do
		local slot = current(plr)
		if slot and plr:GetAttribute("Mode") then
			Factions.aid(slot, location.faction, Factions.AID)
			sync(plr)
			task.spawn(save, plr)
		end
	end
end

-- FactionCmd: ("join", factionId), ("leave") or ("load", saveNumber). Lobby only, outside a battle.
local cmd = require(script.Parent.Remote)("FactionCmd")
cmd.OnServerEvent:Connect(function(plr, action, arg)
	local p, slot = profiles[plr], current(plr)
	if not slot or ReplicatedStorage:GetAttribute("ServerKind") ~= "lobby" or plr:GetAttribute("Mode") then
		return
	end
	if action == "join" and typeof(arg) == "string" and Factions.canJoin(slot, arg) then
		slot.faction = arg
	elseif action == "leave" and slot.faction then
		slot.faction = nil
	elseif action == "load" and typeof(arg) == "number" and p.slots[arg] and arg ~= p.slot then
		p.slot = arg
	else
		return
	end
	sync(plr)
	save(plr)
end)

local function finish(plr: Player)
	local p = profiles[plr]
	if not p or p.closing then
		return
	end
	p.closing = true
	if p.saved ~= p.revision and not Standing.flush(plr) then
		task.wait(1)
		Standing.flush(plr)
	end
	profiles[plr] = nil
end

Players.PlayerRemoving:Connect(finish)
game:BindToClose(function()
	shuttingDown = true
	for plr in profiles do
		task.spawn(finish, plr)
	end
	while next(profiles) do
		task.wait()
	end
end)

-- "/standing ant 60" sets your standing with a faction (Studio, or the game's creator live, like /req): city servers,
-- where battles aid factions, can't be reached from Studio.
local chat = Instance.new("TextChatCommand")
chat.Name = "StandingCommand"
chat.PrimaryAlias = "/standing"
chat.Parent = game:GetService("TextChatService")
chat.Triggered:Connect(function(source: TextSource, text: string)
	local plr = Players:GetPlayerByUserId(source.UserId)
	local slot = plr and current(plr)
	if not slot or not (RunService:IsStudio() or plr.UserId == game.CreatorId) then
		return
	end
	local id, n = text:match("^%S+%s+(%a+)%s+(%-?%d+)")
	if id and Factions.byId[id] then
		slot.standing[id] = math.clamp(tonumber(n) :: number, Factions.MIN, Factions.MAX)
		if slot.faction == id and slot.standing[id] < 0 then
			slot.faction = nil
		end
		sync(plr)
		save(plr)
	end
end)

return Standing
