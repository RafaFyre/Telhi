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
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Cities = require(script.Parent.Cities)
local Bugs = require(script.Parent.Bugs)
local ProvingGrounds = require(script.Parent.ProvingGrounds)
local HeroBody = require(script.Parent.HeroBody)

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

-- Picking happens in the menu; the hero applies on the next spawn.
pickHero.OnServerEvent:Connect(function(plr, id)
	local hero = typeof(id) == "string" and Heroes.byId[id]
	if hero and Heroes.unlocked(hero) then
		plr:SetAttribute("Hero", id)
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
