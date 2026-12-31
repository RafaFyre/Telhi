-- Executions: a player beside an enemy Defense.open has staggered finishes it by hand (Executions.luau). Nothing hurts either
-- of them meanwhile, and the kill gives the player health. A downed hero (HeroBody.hurt) is finished the same way, by any hero of the
-- other side, AI ones too.
local Players = game:GetService("Players")
local Bugs = require(script.Parent.Bugs)
local Defense = require(script.Parent.Defense)
local HeroBody = require(script.Parent.HeroBody)
local Armory = require(script.Parent.Armory)
local remote = require(script.Parent.Remote)("Execute")
local impact = require(script.Parent.Remote)("Impact")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Executions = require(game:GetService("ReplicatedStorage").Shared.Executions)
local Units = require(game:GetService("ReplicatedStorage").Shared.Units)
local TweenService = game:GetService("TweenService")

local HEAL, HEAL_TOUGH = 0.1, 0.25 -- of the hero's full health, for a small enemy and a tough one (Defense.TOUGH)
local LAG = 4 -- studs further than the client's reach it may be by the time the word gets here

local Execute = {}

-- `char` starts on `id` (a bug's, or a downed hero's character) with one that suits what it holds: rooted, and safe until it's done.
local function begin(char: Model, hum: Humanoid, hero, id: any)
	local names = Executions.of(hero)
	local name = names[math.random(#names)]
	local ex = Executions.list[name]
	Defense.lower(hum)
	Bugs.stagger(hum, ex.move.back) -- and can't strike, dodge or use abilities
	local shield = Instance.new("ForceField") -- stops TakeDamage
	shield.Visible = false
	shield.Parent = char
	HeroBody.execute(char, name)
	remote:FireAllClients("Begin", id, char, name)
	return ex, name, shield
end

-- `owner`'s hero (a player's or an AI one) finishes the downed enemy `vic`. False if it can't from where it is.
function Execute.hero(owner: any, char: Model, hero, vic: Humanoid): boolean
	local hum, root = char:FindFirstChildOfClass("Humanoid") :: Humanoid, char.PrimaryPart :: BasePart
	local plr = if typeof(owner) == "Instance" then owner else nil
	local at, half = ((vic.Parent :: Model).PrimaryPart :: BasePart).Position, root.Size.Z / 2 + ((vic.Parent :: Model).PrimaryPart :: BasePart).Size.Z / 2
	local d = (at - root.Position) * Vector3.new(1, 0, 1)
	if vic:GetAttribute("Downed") ~= "Open" or vic.Health <= 0 or hum:GetAttribute("Flying") or math.abs(at.Y - root.Position.Y) > 7
		or d.Magnitude > half + Executions.REACH + (if plr then LAG else 0) then
		return false
	end
	local ex, name, shield = begin(char, hum, hero, vic.Parent)
	HeroBody.take(vic, name, root.Position)
	if plr then
		HeroBody.credit(vic, function()
			Defense.mark(plr, { hp = 0, stats = Units.byName["Enemy Hero"] }, 1)
		end, true)
	elseif d.Magnitude > 0.1 then -- a player's client steps up to him itself (client/Execution.luau)
		local stand = Vector3.new(at.X, root.Position.Y, at.Z) - d.Unit * (half + Executions.GAP)
		TweenService:Create(root, TweenInfo.new(0.15), { CFrame = CFrame.lookAt(stand, stand + d) }):Play()
	end
	for i, t in ex.beats do
		task.delay(t, function()
			if plr and root.Parent then
				impact:FireClient(plr, root.Position, if i == #ex.beats then 9 else 5)
			end
			if i == #ex.beats then
				HeroBody.die(vic) -- (even if his killer has left the battle since)
				if root.Parent and hum.Health > 0 then
					hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * HEAL_TOUGH)
				end
			end
		end)
	end
	task.delay(ex.move.back, shield.Destroy, shield)
	return true
end

-- Whether `plr` may strike the hero `vic`: the guise he'd hit (Bugs.targets).
local function foe(plr: Player, vic: Humanoid): boolean
	for _, b in Bugs.targets(plr) do
		if b.guise and b.guise.hum == vic then
			return b.faction ~= Bugs.sideOf(plr)
		end
	end
	return false
end

HeroBody.opened = function(vic)
	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("Mode") and foe(plr, vic) then
			remote:FireClient(plr, "Open", vic.Parent, HeroBody.OPEN)
		end
	end
end

remote.OnServerEvent:Connect(function(plr: Player, id)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local mode = plr:GetAttribute("Mode")
	if not char or not hum or not root or hum.Health <= 0 or not mode or mode == "Tutorial"
		or Bugs.combatPaused or Defense.stunned(plr) or hum:GetAttribute("Flying") or root.CFrame.UpVector.Y < 0.9 then
		return
	end
	if typeof(id) == "Instance" then
		local vic = id:FindFirstChildOfClass("Humanoid")
		if vic and vic:GetAttribute("Downed") == "Open" and foe(plr, vic) then
			Execute.hero(plr, char, Armory.hero(plr), vic)
		end
		return
	elseif typeof(id) ~= "number" then
		return
	end
	local b, now = Bugs.byId[id], os.clock()
	if not b or not b.live or b.hp <= 0 or b.air or b.faction == Bugs.sideOf(plr) or now >= (b.open or 0) then
		return
	end
	local d = Bugs.posOf(b) - root.Position
	if math.abs(d.Y) > 7 or Vector2.new(d.X, d.Z).Magnitude > root.Size.Z / 2 + b.radius + Executions.REACH + LAG then
		return
	end
	local ex, _, shield = begin(char, hum, Armory.hero(plr), id)
	b.open, b.spared, b.stun = nil, now + ex.move.time, now + ex.move.time
	for i, at in ex.beats do
		task.delay(at, function()
			if not root.Parent then
				return
			end
			impact:FireClient(plr, root.Position, if i == #ex.beats then 9 else 5)
			if i < #ex.beats then
				return
			end
			b.spared, b.stun = nil, nil
			if hum.Health <= 0 then
				return
			end
			if b.hp > 0 and b.live then
				Bugs.knock(b, root.Position, ex.throw or 0)
				Defense.mark(plr, b, Bugs.hit(b, b.hp + 1, math.huge, root.Position, nil, Armory.hero(plr).gore or ex.gore, true))
			end
			hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * (if b.stats.hp >= Defense.TOUGH then HEAL_TOUGH else HEAL))
		end)
	end
	task.delay(ex.move.back, function()
		shield:Destroy()
		if not root.Parent then -- the hero left mid-blow: the enemy gets up
			b.spared, b.stun = nil, nil
		end
	end)
end)

return Execute
