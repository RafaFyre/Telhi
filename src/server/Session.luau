-- Players start in the main menu: no character until they pick a mode. The Tutorial is required once, and that is saved.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

Players.CharacterAutoLoads = false

local RESPAWN_DELAY = 5
local MODES = { QuickMatch = true, Tutorial = true, ProvingGrounds = true, Incursion = true, Revelation = true } -- Onslaught goes through the world map to a city server (Cities.luau)

-- Studio only reaches DataStores with "Enable Studio Access to API Services" on; without it progress lasts one session.
local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "Progress")
if not okStore or game.GameId == 0 then
	store = nil
	warn("Telhi: progress won't be saved. DataStores need the published game: open it with File > Open from Roblox, not the local .rbxlx.")
end

local remote = require(script.Parent.Remote)
local Drill=require(script.Parent.Drill)
local play, pickHero, leave = remote("Play"), remote("PickHero"), remote("LeaveMode")
local hub = remote("Hub")
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Cities = require(script.Parent.Cities)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Bugs = require(script.Parent.Bugs)
local Nav = require(script.Parent.Nav)
local ProvingGrounds = require(script.Parent.ProvingGrounds)
local HeroBody = require(script.Parent.HeroBody)
local Standing = require(script.Parent.Standing)
local Progress = require(script.Parent.Progress)
local Score = require(script.Parent.Score)
local Incursion = require(script.Parent.Incursion)
local Revelation = require(script.Parent.Revelation)
local Zone = require(ReplicatedStorage.Shared.Incursion)
local joinResult = remote("JoinResult")

-- A random spot on the battle map's HeroSpawn pad, spread out like Roblox spawns; in Carnage by the outpost they picked, or our corner one.
local function padCFrame(picked: Vector3?): CFrame
	local base = picked or Bugs.respawn -- (Carnage.luau)
	if base then
		local x, z = Nav.free(base.X + math.random(-14, 14), base.Z + math.random(-8, 8))
		return CFrame.new(x, Surfaces.ground(x, z) + HeroBody.ROOT_Y, z)
	end
	-- WaitForChild: a city server builds its map only once the first arrival says which city it is
	local pad = assert(workspace:WaitForChild("Map"):FindFirstChild("HeroSpawn", true), "the map needs a part named HeroSpawn") :: BasePart
	local x, z = (math.random() - 0.5) * pad.Size.X, (math.random() - 0.5) * pad.Size.Z
	local cf = pad.CFrame * CFrame.new(x, pad.Size.Y / 2 + HeroBody.ROOT_Y, z)
	if workspace.Map:GetAttribute("DistrictId") == "cinderveil" then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = {workspace.Terrain}
		local hit = workspace:Raycast(cf.Position + Vector3.new(0,80,0),Vector3.new(0,-160,0),params)
		if hit then
			local y = math.max(hit.Position.Y, if pad.CanCollide then cf.Y-HeroBody.ROOT_Y else -math.huge)
			return cf + Vector3.new(0,y+HeroBody.ROOT_Y-cf.Y,0)
		end
	end
	return cf
end

local function travel(plr, mode, destination)
	plr:SetAttribute("TravelTo", destination or ReplicatedStorage:GetAttribute("CityName") or "the outskirts")
	plr:SetAttribute("PendingMode", mode)
end

-- Carnage: the flag a fallen player picked on the battle map. They may pick while PickSpawn (the server time they can be back) is set.
local picks = setmetatable({}, { __mode = "k" }) :: any
remote("SpawnPick").OnServerEvent:Connect(function(plr, flag)
	if plr:GetAttribute("PickSpawn") then
		picks[plr] = flag -- checked by Carnage.spawnPoint
	end
end)

-- Every hero spawns through here, never LoadCharacter (that would load the Roblox avatar). Respawns after death, in Carnage at `picked`.
local function spawn(plr: Player, picked: Vector3?)
	plr:SetAttribute("PickSpawn", nil)
	local mode = plr:GetAttribute("Mode")
	local at = if mode == "ProvingGrounds" then ProvingGrounds.spawnCFrame(plr) elseif mode == "Incursion" then Incursion.spawnCFrame()
		elseif mode == "Revelation" then Revelation.spawnCFrame(plr) else padCFrame(picked)
	local char, hum = HeroBody.spawn(plr, require(script.Parent.Armory).hero(plr), at)
	if mode == "Revelation" then
		require(script.Parent.MegaMap).hold(plr)
		Revelation.tag(plr, char)
	end
	hum.Died:Connect(function()
		Score.death(plr)
		local Carnage = require(script.Parent.Carnage)
		local picking = Carnage.running() and mode ~= "ProvingGrounds" and mode ~= "Incursion" and mode ~= "Revelation"
		if picking then
			picks[plr] = nil
			plr:SetAttribute("PickSpawn", workspace:GetServerTimeNow() + RESPAWN_DELAY)
		end
		task.delay(RESPAWN_DELAY, function()
			local point: Vector3? = nil
			while picking and Carnage.running() and plr.Parent and plr:GetAttribute("Mode") and plr.Character == char do
				point = Carnage.spawnPoint(picks[plr])
				if point then
					break
				end
				task.wait(0.1) -- no pick yet, or its flag was lost meanwhile
			end
			-- Skip if they left the mode meanwhile (Leave clears Character) or already respawned.
			if plr.Parent and plr:GetAttribute("Mode") and plr.Character == char then
				if plr:GetAttribute("Mode") == "Incursion" and not Incursion.respawn(plr) then
					return -- the shared lives are spent: out until the next match
				end
				spawn(plr, point)
			end
		end)
	end)
end
Incursion.spawn, Revelation.spawn = spawn, spawn

-- A Fungal Incursion of a tier and kind ("push" or "drop"): a server everyone who picks it shares, or in Studio, which
-- can't teleport, this one.
local function joinIncursion(plr: Player, tier: any, kind: any)
	if not Zone.valid(tier, kind) then
		return
	end
	if Zone.needsLegend(tier, kind) and not Heroes.byId[plr:GetAttribute("Hero")].legendary then
		joinResult:FireClient(plr, false, "Only a legendary hero can leap off the bird. Equip one, or push in on foot.")
	elseif not game:GetService("RunService"):IsStudio() then
		Cities.joinIncursion(plr, tier, kind)
	elseif ReplicatedStorage:GetAttribute("BattleType") then
		joinResult:FireClient(plr, false, "Another battle is under way on this server.")
	else
		ReplicatedStorage:SetAttribute("IncursionTier", tier)
		ReplicatedStorage:SetAttribute("IncursionKind", kind)
		travel(plr, "Incursion", "the fungal zone")
	end
end

-- A save that wouldn't load: nothing earned would be kept and no city would take them, so they have to join again.
-- Studio plays on without saves. True if they were sent away.
local function turnAway(plr: Player): boolean
	if game:GetService("RunService"):IsStudio() then
		return false
	end
	plr:Kick("Your save couldn't be loaded, so nothing was changed. Please join again in a minute.")
	return true
end

local function onPlayer(plr: Player)
	if Cities.isReserved then
		Cities.decide(plr) -- first, before anything yields: clients read ServerKind once TutorialDone arrives
	end
	local owner=ReplicatedStorage:GetAttribute("DrillOwner")
	if owner and owner~=plr.UserId then plr:Kick("Private training session") return end
	local starter=nil
	local done = game:GetService("RunService"):IsStudio() -- Studio tests never need the tutorial; players in the published game still do it once
	if store then
		local ok, saved = require(script.Parent.LoadSave)(store, "tutorial_", plr.UserId)
		done = done or ok and (saved == true or (typeof(saved)=="string" and table.find(Heroes.starters,saved)~=nil))
		if ok and typeof(saved)=="string" and table.find(Heroes.starters,saved) then starter=saved end
		if not ok then
			warn("Telhi: couldn't load " .. plr.Name .. "'s progress: " .. tostring(saved))
			if turnAway(plr) then return end
		else
			print("Telhi: loaded " .. plr.Name .. " (" .. plr.UserId .. "), Tutorial done = " .. tostring(done))
		end
	end
	plr:SetAttribute("Pvp", true) -- match searching, until they switch it off (below); not saved
	plr:SetAttribute("Hero", Heroes.default) -- before TutorialDone: the menu reads both once TutorialDone arrives
	-- Progress before Standing, which puts a hero that isn't unlocked back to the default; both before Cities.arrive: a
	-- faction hero carried over needs the Faction attribute
	if not (Progress.load(plr) and Standing.load(plr)) and turnAway(plr) then return end
	if starter then plr:SetAttribute("Hero",starter) end
	if Cities.isReserved then
		Cities.arrive(plr)
	end
	if owner then Drill.start(plr) end
	plr:SetAttribute("TutorialDone", done)

	-- City servers skip the menu: you picked this battle on the world map.
	if Cities.kind() == "city" then
		travel(plr, "Onslaught")
	elseif Cities.kind() == "incursion" then
		travel(plr, "Incursion", "the fungal zone")
	end
end
remote("Pvp").OnServerEvent:Connect(function(plr, on)
	plr:SetAttribute("Pvp", on == true)
end)
Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(plr)
	if plr.Character then
		plr.Character:Destroy() -- we made it, so don't count on Roblox cleaning it up
	end
end)
for _, plr in Players:GetPlayers() do
	task.spawn(onPlayer, plr)
end

play.OnServerEvent:Connect(function(plr, mode, tier, kind)
	if typeof(mode) ~= "string" or not MODES[mode] or plr:GetAttribute("PendingMode") or plr:GetAttribute("Mode") or plr:GetAttribute("Campaign") or plr:GetAttribute("Revelation") then
		return
	end
	if plr.Character and not (mode == "QuickMatch" and plr:GetAttribute("InHub")) then
		return
	end
	if mode ~= "Tutorial" and not plr:GetAttribute("TutorialDone") then
		return
	end
	local busy = require(script.Parent.MegaArmy).busy(mode == "Revelation")
	if busy then
		joinResult:FireClient(plr, false, busy)
		return
	end
	if mode=="Tutorial" then Drill.start(plr) return end
	if mode == "QuickMatch" then
		travel(plr, mode)
		return
	elseif mode == "Incursion" then
		joinIncursion(plr, tier, kind)
		return
	elseif mode == "Revelation" then
		Revelation.join(plr)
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
		if not (plr:GetAttribute("TutorialDone") or plr:GetAttribute("Tour")) then return end
		if Cities.kind() ~= "lobby" or plr:GetAttribute("Mode") or plr:GetAttribute("Campaign") or plr.Character then
			return
		end
		plr:SetAttribute("InHub", true)
		-- shortcut: the server has no hub floor, so the hero drops until its client (which owns it and has the floor)
		-- takes over; it arrives 2 studs up for that. Build the floors on the server too if heroes sink in.
		local at = CFrame.new(Config.Hub.spawn + Vector3.new(0, HeroBody.ROOT_Y + 2, 0))
		HeroBody.spawn(plr, require(script.Parent.Armory).hero(plr), at)
	elseif on == false and plr:GetAttribute("InHub") and not plr:GetAttribute("Revelation") then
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
	if plr:GetAttribute("DrillStage") or not (plr:GetAttribute("TutorialDone") or plr:GetAttribute("InHub")) then return end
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
Session.travel = travel
function Session.arrive(plr)
	local mode = plr:GetAttribute("PendingMode")
	if not mode then return end
	plr:SetAttribute("PendingMode", nil)
	plr:SetAttribute("InHub", nil)
	if plr.Character then
		plr.Character:Destroy()
		plr.Character = nil
	end
	plr:SetAttribute("Mode", mode)
	spawn(plr)
	plr:SetAttribute("TravelTo", nil)
end
Session.spawn = spawn
Session.padCFrame = padCFrame
Session.RESPAWN_DELAY = RESPAWN_DELAY

-- Takes a player out of whatever mode they are in: no character, no creeps. Campaigns use this between battles.
function Session.endMode(plr: Player)
	Drill.stop(plr)
	plr:SetAttribute("Secondary",nil)
	plr:SetAttribute("Kit",nil)
	plr:SetAttribute("PendingMode", nil)
	plr:SetAttribute("TravelTo", nil)
	plr:SetAttribute("Mode", nil)
	plr:SetAttribute("TrialHero", nil)
	require(script.Parent.Wing).release(plr, require(script.Parent.MegaArmy).rejoin)
	Bugs.removeOwner(plr)
	if plr.Character then
		plr.Character:Destroy()
		plr.Character = nil
	end
	if plr:GetAttribute("Revelation") then
		plr:SetAttribute("InHub", nil) -- from its war room
		plr:SetAttribute("Revelation", nil) -- after Mode: the menu comes back on this one (Menu.client.luau)
		Revelation.left(plr)
	end
end
Revelation.endMode = Session.endMode

-- Back to the main menu from a lobby mode. City servers have no menu, so leaving there isn't offered.
leave.OnServerEvent:Connect(function(plr)
	if Cities.kind() == "lobby" and (plr:GetAttribute("Mode") or plr:GetAttribute("Revelation")) and not plr:GetAttribute("Campaign") then
		Session.endMode(plr)
	end
end)

remote("TourRoom").OnServerEvent:Connect(function(p,i)
	if not p:GetAttribute("Tour") or not p:GetAttribute("InHub") or typeof(i)~="number" or not (i>=1 and i<=5 and i%1==0) then return end
	local mask=p:GetAttribute("TourRooms") or 0
	if i==1 and mask<30 then return end
	p:SetAttribute("TourRooms",bit32.bor(mask,2^(i-1)))
end)

function Session.graduate(p)
	p:SetAttribute("Tour",nil)
	p:SetAttribute("TutorialDone",true)
	if store then
		local id=p:GetAttribute("Hero")
		local ok,err=pcall(store.SetAsync,store,require(script.Parent.SaveKey)("tutorial_", p.UserId),if table.find(Heroes.starters,id) then id else true)
		if not ok then warn("Tutorial save failed",err) end
	end
end
return Session
