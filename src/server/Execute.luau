-- Executions: a player beside an enemy Defense.open has staggered finishes it by hand (Executions.luau). Nothing hurts either
-- of them meanwhile, and the kill gives the player health.
local Bugs = require(script.Parent.Bugs)
local Defense = require(script.Parent.Defense)
local HeroBody = require(script.Parent.HeroBody)
local Armory = require(script.Parent.Armory)
local remote = require(script.Parent.Remote)("Execute")
local impact = require(script.Parent.Remote)("Impact")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Executions = require(game:GetService("ReplicatedStorage").Shared.Executions)

local HEAL, HEAL_TOUGH = 0.1, 0.25 -- of the hero's full health, for a small enemy and a tough one (Defense.TOUGH)
local LAG = 4 -- studs further than the client's reach it may be by the time the word gets here

remote.OnServerEvent:Connect(function(plr: Player, id)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local mode = plr:GetAttribute("Mode")
	if not char or not hum or not root or hum.Health <= 0 or not mode or mode == "Tutorial" or typeof(id) ~= "number"
		or Bugs.combatPaused or Defense.stunned(plr) or hum:GetAttribute("Flying") or root.CFrame.UpVector.Y < 0.9 then
		return
	end
	local b, now = Bugs.byId[id], os.clock()
	if not b or not b.live or b.hp <= 0 or b.air or b.faction == Config.AllyFaction or now >= (b.open or 0) then
		return
	end
	local d = Bugs.posOf(b) - root.Position
	if math.abs(d.Y) > 7 or Vector2.new(d.X, d.Z).Magnitude > root.Size.Z / 2 + b.radius + Executions.REACH + LAG then
		return
	end
	local names = Executions.of(Armory.hero(plr))
	local name = names[math.random(#names)]
	local ex = Executions.list[name]
	b.open, b.spared, b.stun = nil, now + ex.move.time, now + ex.move.time
	Defense.lower(hum)
	Bugs.stagger(hum, ex.move.back) -- rooted, and can't strike, dodge or use abilities
	local shield = Instance.new("ForceField") -- stops TakeDamage
	shield.Visible = false
	shield.Parent = char
	HeroBody.execute(char, name)
	remote:FireAllClients("Begin", id, char, name)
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
				Defense.mark(plr, b, Bugs.hit(b, b.hp + 1, math.huge))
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

return nil
