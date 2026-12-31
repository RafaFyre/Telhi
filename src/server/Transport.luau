-- Ability 6 in a Revelation (docs/revelation-plan.md section 4): a hero calls a dragonfly in from his side's nearest hive. It lands by him, waits, takes him
-- and his creeps aboard, and flies them back to the landed hive, or where he right-clicks on the map instead, once. Anybody who can shoot it can shoot
-- it down, and he dies with it.
-- shortcut: an AI pilot flies every one; players in the lander's role come with the hives' bays (section 4).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Bugs = require(script.Parent.Bugs)
local Config = require(Shared.Config)
local HeroBody = require(script.Parent.HeroBody)
local Heroes = require(Shared.Heroes)
local MegaMap = require(script.Parent.MegaMap)
local Rivals = require(script.Parent.Rivals)
local Path = require(Shared.Transport)

local remote = require(script.Parent.Remote)("Transport") -- client: "call", or where to land; back: what to tell him
local HOVER = Path.SCALE * 3 + 1 -- its Body over the ground it stands on
local BOARD = 45 -- studs from it that he gets on
local PATIENCE = 20 -- seconds it waits for him
local LEAVE = 10 -- seconds after it has set him down that it's out of sight
local LOW = 450 -- studs up from which soldiers don't mind it
local CREEPS = 400 -- of his creeps, those this near him come along

local Transport = {}
-- His creeps within r of `from` are round him at `to` (Main.server.luau).
Transport.bring = nil :: ((Player, Vector3, Vector3, number) -> ())?

local folder = Instance.new("Folder")
folder.Name = "Transports"
folder.Parent = workspace

local ships = {} -- by player: { model, hum, root, side, phase = "coming" | "waiting" | "carrying" | "leaving", since, picked, from, ai, low }

-- What it takes to bring it down: a hero's row, for everything that hits heroes. shortcut: first guesses, about four Dropships' worth.
local BODY = table.clone(Heroes.list[1])
BODY.name, BODY.id, BODY.hp, BODY.lightArmor, BODY.heavyArmor, BODY.toughness, BODY.mass = "Transport", "transport", 1500, 3, 1, 1, 40
BODY.abilities, BODY.passives, BODY.keywords = {}, {}, { "Insect", "Huge", "Flyer" }
BODY.leap, BODY.flight, BODY.army, BODY.gun = nil, nil, nil, nil

local function bodyOf(plr: Player): (Humanoid?, BasePart?)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if hum and not HeroBody.out(hum) then hum else nil, char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function fly(s, phase: string, from: Vector3, to: Vector3)
	s.phase, s.since = phase, workspace:GetServerTimeNow()
	local m = s.model
	m:SetAttribute("From", from)
	m:SetAttribute("To", to)
	m:SetAttribute("Start", s.since)
	m:SetAttribute("Time", Path.time(from, to))
	m:SetAttribute("Phase", phase) -- last: clients read the rest when it changes
end

-- Soldiers and heroes of the other side go for it while it's low, as for any hero of its side.
local function show(s, low: boolean)
	if low == s.low then
		return
	end
	s.low = low
	local list = if s.side == "attack" then Bugs.aiHeroes else Bugs.foeHeroes
	if low then
		if s.side == "defend" then
			s.ai.bug = Bugs.guise("Enemy", s.hum, s.root, BODY, true)
		end
		table.insert(list, s.ai)
	else
		table.remove(list, table.find(list, s.ai))
		if s.ai.bug then
			s.ai.bug.hp, s.ai.bug = 0, nil
		end
	end
end

local function free(plr: Player, s)
	plr:SetAttribute("Riding", nil)
	local char = plr.Character
	local shield = char and char:FindFirstChild("TransportShield")
	if shield then
		shield:Destroy()
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:SetAttribute("Arriving", nil)
	end
end

local function remove(plr: Player, s)
	show(s, false)
	ships[plr] = nil
	if s.phase == "carrying" then
		free(plr, s)
	end
	s.model:Destroy()
end

local function make(plr: Player, side: string, from: Vector3, to: Vector3)
	local model = Instance.new("Model")
	model.Name = "Transport"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(6, 6, 14) * (Path.SCALE / 2)
	root.Transparency = 1
	root.Anchored, root.CanCollide, root.CanTouch, root.CanQuery = true, false, false, false -- (clients draw the dragonfly: client/Transport.client.luau)
	root.CFrame = CFrame.new(from)
	root.Parent = model
	model.PrimaryPart = root
	local hum = Instance.new("Humanoid")
	hum.MaxHealth, hum.Health = BODY.hp, BODY.hp
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.EvaluateStateMachine = false
	hum:SetAttribute("Arriving", true) -- it doesn't fall (HeroBody.falls)
	hum.Parent = model
	model:SetAttribute("Side", side)
	model:SetAttribute("Owner", plr.UserId)
	local s = { model = model, hum = hum, root = root, side = side, picked = false, low = false }
	s.ai = { side = side, faction = if side == "attack" then Config.AllyFaction else "Enemy", hero = BODY, Name = "Transport", Character = model }
	fly(s, "coming", from, to)
	model.Parent = folder
	return s
end

local function call(plr: Player): string?
	local m = Rivals.match
	local p = m and m.players[plr]
	local now = workspace:GetServerTimeNow()
	local hum, root = bodyOf(plr)
	if not p or m.phase ~= "assault" or not hum or not root then
		return nil
	elseif ships[plr] then
		return "Your transport is already on its way."
	elseif now < (plr:GetAttribute("TransportReady") or 0) then
		return "No transport free yet."
	elseif MegaMap.aboard(p.side, root.Position) then
		return "Walk down the ramp first: it can't land in here."
	end
	plr:SetAttribute("TransportReady", now + Path.COOLDOWN)
	local at = root.Position
	ships[plr] = make(plr, p.side, MegaMap.hive(p.side, at), MegaMap.top(at.X, at.Z) + Vector3.new(0, HOVER, 0))
	return nil
end

-- Where the passenger wants to land instead, once. Returns what's wrong with it, if anything.
local function redirect(plr: Player, x: number, z: number): string?
	local s = ships[plr]
	if not s or s.phase ~= "carrying" then
		return nil
	elseif s.picked then
		return "The pilot takes one new landing spot a flight."
	end
	local no = MegaMap.noLanding(s.side, x, z)
	if no then
		return no
	end
	s.picked = true
	fly(s, "carrying", Path.at(s.model, workspace:GetServerTimeNow()).Position, MegaMap.top(x, z) + Vector3.new(0, HOVER, 0))
	s.model:SetAttribute("Picked", true)
	return nil
end

remote.OnServerEvent:Connect(function(plr, what)
	local said: string? = nil
	if what == "call" then
		said = call(plr)
	elseif typeof(what) == "Vector3" and what == what and what.Magnitude < 1e6 then
		said = redirect(plr, what.X, what.Z)
	end
	if said then
		remote:FireClient(plr, said)
	end
end)

local function step(plr: Player, s, now: number)
	local m = Rivals.match
	local p = m and m.players[plr]
	local hum, root = bodyOf(plr)
	if not p or p.side ~= s.side or m.phase ~= "assault" then
		remove(plr, s)
		return
	end
	local cf = Path.at(s.model, now)
	s.root.CFrame = cf
	if HeroBody.out(s.hum) then -- shot down
		s.model:SetAttribute("Phase", "falling")
		local carrying = s.phase == "carrying"
		task.delay(0.1, remove, plr, s)
		s.phase = "falling"
		if carrying then
			free(plr, s)
			if hum then
				HeroBody.die(hum)
			end
		end
		return
	end
	local there = now >= s.since + s.model:GetAttribute("Time")
	show(s, cf.Y - MegaMap.Y < LOW)
	if s.phase == "coming" and there then
		s.phase, s.since = "waiting", now
		s.model:SetAttribute("Phase", "waiting")
	elseif s.phase == "waiting" then
		if hum and root and (root.Position - cf.Position).Magnitude < BOARD then
			s.from = root.Position
			plr:SetAttribute("Riding", true)
			hum:SetAttribute("Arriving", true) -- no fall damage
			hum:SetAttribute("Flying", nil)
			local shield = Instance.new("ForceField") -- the dragonfly takes what's meant for him
			shield.Name, shield.Visible = "TransportShield", false
			shield.Parent = plr.Character
			local home = MegaMap.spawnCFrame(p.side, Rivals.front(p.front), false, true).Position
			fly(s, "carrying", cf.Position, MegaMap.top(home.X, home.Z) + Vector3.new(0, HOVER, 0))
		elseif now > s.since + PATIENCE then
			remote:FireClient(plr, "Your transport couldn't wait any longer.")
			fly(s, "leaving", cf.Position, MegaMap.hive(s.side, cf.Position))
		end
	elseif s.phase == "carrying" then
		if not hum or not root then -- he left, or died some other way
			free(plr, s)
			fly(s, "leaving", cf.Position, MegaMap.hive(s.side, cf.Position))
		elseif there then
			local at = MegaMap.top(cf.X, cf.Z) + Vector3.new(0, HeroBody.ROOT_Y, 0) + cf.RightVector * 9
			at = Vector3.new(at.X, MegaMap.top(at.X, at.Z).Y + HeroBody.ROOT_Y + 0.5, at.Z)
			s.model:SetAttribute("Landed", at)
			free(plr, s)
			if (root.Position - at).Magnitude > 60 then -- his own client puts him there, or should have
				root.CFrame = CFrame.new(at)
			end
			if Transport.bring then
				task.spawn(Transport.bring, plr, s.from, at, CREEPS)
			end
			fly(s, "leaving", cf.Position, MegaMap.hive(s.side, cf.Position))
		end
	elseif s.phase == "leaving" and now > s.since + LEAVE then
		remove(plr, s)
	end
end
RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	for plr, s in table.clone(ships) do
		if s.phase ~= "falling" then
			step(plr, s, now)
		end
	end
end)
Players.PlayerRemoving:Connect(function(plr)
	if ships[plr] then
		remove(plr, ships[plr])
	end
end)

-- The forts' guns see it however high it flies, and not who's aboard.
local heroes = MegaMap.heroes
function MegaMap.heroes(): { any }
	local out = {}
	for _, h in heroes() do
		if not (typeof(h.owner) == "Instance" and h.owner:GetAttribute("Riding")) then
			table.insert(out, h)
		end
	end
	for _, s in ships do
		if s.phase ~= "falling" then
			table.insert(out, { owner = s.ai, side = s.side, hum = s.hum, root = s.root, hero = BODY })
		end
	end
	return out
end

return Transport
