-- Players start in the main menu: no character until they pick a mode. The Tutorial is required once, and that is saved.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

Players.CharacterAutoLoads = false

local RESPAWN_DELAY = 5
local MODES = { QuickMatch = true, Tutorial = true, ProvingGrounds = true } -- Onslaught goes through the world map to a city server (Cities.luau)

-- Studio only reaches DataStores with "Enable Studio Access to API Services" on; without it progress lasts one session.
local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "Progress")
if not okStore or game.GameId == 0 then
	store = nil
	warn("Telhi: progress won't be saved. DataStores need the published game: open it with File > Open from Roblox, not the local .rbxlx.")
end

local remote = require(script.Parent.Remote)
local play, tutorialDone, pickHero, leave = remote("Play"), remote("TutorialDone"), remote("PickHero"), remote("LeaveMode")
local hub = remote("Hub")
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Cities = require(script.Parent.Cities)
local Bugs = require(script.Parent.Bugs)
local ProvingGrounds = require(script.Parent.ProvingGrounds)
local HeroBody = require(script.Parent.HeroBody)
local Standing = require(script.Parent.Standing)
local Progress = require(script.Parent.Progress)

-- A random spot on the battle map's HeroSpawn pad, spread out like Roblox spawns.
local function padCFrame(): CFrame
	-- WaitForChild: a city server builds its map only once the first arrival says which city it is
	local pad = assert(workspace:WaitForChild("Map"):FindFirstChild("HeroSpawn", true), "the map needs a part named HeroSpawn") :: BasePart
	local x, z = (math.random() - 0.5) * pad.Size.X, (math.random() - 0.5) * pad.Size.Z
	return pad.CFrame * CFrame.new(x, pad.Size.Y / 2 + HeroBody.ROOT_Y, z)
end

-- Every hero spawns through here, never LoadCharacter (that would load the Roblox avatar). Respawns after death.
local function spawn(plr: Player)
	local at = if plr:GetAttribute("Mode") == "ProvingGrounds" then ProvingGrounds.spawnCFrame(plr) else padCFrame()
	local char, hum = HeroBody.spawn(plr, require(script.Parent.Armory).hero(plr), at)
	hum.Died:Connect(function()
		task.delay(RESPAWN_DELAY, function()
			-- Skip if they left the mode meanwhile (Leave clears Character) or already respawned.
			if plr.Parent and plr:GetAttribute("Mode") and plr.Character == char then
				spawn(plr)
			end
		end)
	end)
end

local function onPlayer(plr: Player)
	if Cities.isReserved then
		Cities.decide(plr) -- first, before anything yields: clients read ServerKind once TutorialDone arrives
	end
	local done = false
	if store then
		local ok, saved = pcall(store.GetAsync, store, "tutorial_" .. plr.UserId)
		done = ok and saved == true
		if not ok then
			warn("Telhi: couldn't load " .. plr.Name .. "'s progress: " .. tostring(saved))
		else
			print("Telhi: loaded " .. plr.Name .. " (" .. plr.UserId .. "), Tutorial done = " .. tostring(done))
		end
	end
	plr:SetAttribute("Hero", Heroes.default) -- before TutorialDone: the menu reads both once TutorialDone arrives
	Progress.load(plr) -- before Standing.load, which puts a hero that isn't unlocked back to the default
	Standing.load(plr) -- before Cities.arrive: a faction hero carried over needs the Faction attribute
	if Cities.isReserved then
		Cities.arrive(plr)
	end
	plr:SetAttribute("TutorialDone", done)

	-- City servers skip the menu: you picked this battle on the world map.
	if Cities.kind() == "city" then
		plr:SetAttribute("Mode", "Onslaught")
		spawn(plr)
	end
end
Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(plr)
	if plr.Character then
		plr.Character:Destroy() -- we made it, so don't count on Roblox cleaning it up
	end
end)
for _, plr in Players:GetPlayers() do
	task.spawn(onPlayer, plr)
end

play.OnServerEvent:Connect(function(plr, mode)
	if typeof(mode) ~= "string" or not MODES[mode] or plr.Character or plr:GetAttribute("Campaign") then
		return
	end
	if mode ~= "Tutorial" and not plr:GetAttribute("TutorialDone") then
		return
	end
	plr:SetAttribute("Mode", mode)
	spawn(plr)
end)

-- The hub (client/Hub.luau) is walked by your hero. Its rooms are built only on your client, far from everything,
-- so the hero gets no Mode (no battle controls or HUD) and InHub keeps the battle code off it (Bugs.heroes).
-- Hub(true) puts the hero on the lobby floor; Hub(false) takes it away again.
hub.OnServerEvent:Connect(function(plr, on)
	if on == true then
		if Cities.kind() ~= "lobby" or plr:GetAttribute("Mode") or plr:GetAttribute("Campaign") or plr.Character then
			return
		end
		plr:SetAttribute("InHub", true)
		-- shortcut: the server has no hub floor, so the hero drops until its client (which owns it and has the floor)
		-- takes over; it arrives 2 studs up for that. Build the floors on the server too if heroes sink in.
		local at = CFrame.new(Config.Hub.spawn + Vector3.new(0, HeroBody.ROOT_Y + 2, 0))
		HeroBody.spawn(plr, require(script.Parent.Armory).hero(plr), at)
	elseif on == false and plr:GetAttribute("InHub") then
		plr:SetAttribute("InHub", nil)
		if plr.Character then
			plr.Character:Destroy()
			plr.Character = nil
		end
	end
end)

-- Picking a hero equips it, or takes it off if others are equipped too; with every slot full it replaces the last.
-- Picking happens in the menu or the hub's bunks; the hero applies on the next spawn, or at once in the hub.
pickHero.OnServerEvent:Connect(function(plr, id)
	local hero = typeof(id) == "string" and Heroes.byId[id]
	if hero and Heroes.unlocked(hero, plr) then
		local list = Heroes.loadout(plr)
		local at = table.find(list, id)
		if at and #list > 1 then
			table.remove(list, at)
		elseif not at then
			if #list >= Config.HeroSlots then
				table.remove(list)
			end
			table.insert(list, id)
		end
		plr:SetAttribute("HeroLoadout", table.concat(list, ","))
		plr:SetAttribute("Hero", list[1])
		if plr:GetAttribute("InHub") and plr.Character then
			HeroBody.dress(plr.Character, require(script.Parent.Armory).hero(plr))
		end
	end
end)

local Session = {}
Session.spawn = spawn
Session.padCFrame = padCFrame
Session.RESPAWN_DELAY = RESPAWN_DELAY

-- Takes a player out of whatever mode they are in: no character, no creeps. Campaigns use this between battles.
function Session.endMode(plr: Player)
	plr:SetAttribute("Mode", nil)
	plr:SetAttribute("TrialHero", nil)
	Bugs.removeOwner(plr)
	if plr.Character then
		plr.Character:Destroy()
		plr.Character = nil
	end
end

-- Back to the main menu from a lobby mode. City servers have no menu, so leaving there isn't offered.
leave.OnServerEvent:Connect(function(plr)
	if Cities.kind() == "lobby" and plr:GetAttribute("Mode") and not plr:GetAttribute("Campaign") then
		Session.endMode(plr)
	end
end)

tutorialDone.OnServerEvent:Connect(function(plr)
	if plr:GetAttribute("Mode") ~= "Tutorial" or plr:GetAttribute("TutorialDone") then
		return
	end
	plr:SetAttribute("TutorialDone", true)
	if store then
		local ok, err = pcall(store.SetAsync, store, "tutorial_" .. plr.UserId, true)
		if not ok then
			warn("Telhi: couldn't save " .. plr.Name .. "'s Tutorial: " .. tostring(err))
		else
			print("Telhi: saved " .. plr.Name .. " (" .. plr.UserId .. ") Tutorial done")
		end
	end
end)

return Session
