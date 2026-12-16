-- Hero abilities (data in Heroes.luau). The client asks; the server checks the cooldown and does the work.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Bugs = require(script.Parent.Bugs)
local Fx = require(script.Parent.Fx)
local HeroBody = require(script.Parent.HeroBody)
local ProvingGrounds = require(script.Parent.ProvingGrounds)

local ability = Instance.new("RemoteEvent")
ability.Name = "Ability"
ability.Parent = ReplicatedStorage

local lastUse: { [any]: number } = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Flat distance from point p to the segment a-b.
local function segmentDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab, ap = flat(b - a), flat(p - a)
	local len2 = ab:Dot(ab)
	local t = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

local Abilities = {}

-- Uses `hero`'s ability from `char` if it's off cooldown; returns whether it fired. `owner` (a Player or an AI hero)
-- keys the cooldown; plr (optional) sees damage numbers in Proving Grounds.
function Abilities.use(owner: any, char: Model?, hero, plr: Player?): boolean
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (hum and root and hum.Health > 0) then
		return false
	end
	local a = hero.ability
	local now = os.clock()
	if now - (lastUse[owner] or -math.huge) < a.cooldown then
		return false
	end
	lastUse[owner] = now
	HeroBody.swing(char :: Model)

	local look = flat(root.CFrame.LookVector).Unit
	local color = hero.color:Lerp(Color3.new(1, 1, 1), 0.5)
	local showHits = plr and plr:GetAttribute("Mode") == "ProvingGrounds"
	local function hitAll(test: (Vector3) -> boolean, from: Vector3, knockback: number)
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction and test(b.part.Position) then
				local dealt = Bugs.hit(b, a.damage, a.ap, from, knockback)
				if showHits then
					ProvingGrounds.hitFx:FireClient(plr :: Player, b.part.Position, dealt)
				end
			end
		end
	end

	if a.kind == "charge" then
		-- Stop short of walls and ruins.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char, workspace:FindFirstChild("Bugs"), workspace:FindFirstChild("Fx") }
		local wall = workspace:Raycast(root.Position, look * a.distance, params)
		local dist = if wall then math.max(0, wall.Distance - 2) else a.distance
		local from = root.Position
		local to = from + look * dist
		char:PivotTo(char:GetPivot() + look * dist)
		Fx.streak(from - Vector3.new(0, 2.5, 0), to - Vector3.new(0, 2.5, 0), color)
		hitAll(function(p)
			return segmentDist(p, from, to) <= 4
		end, from, 4)
	elseif a.kind == "whirl" then
		local center = root.Position
		Fx.ring(center, a.radius, color)
		hitAll(function(p)
			return flat(p - center).Magnitude <= a.radius
		end, center, 3)
	elseif a.kind == "flare" then
		local center = root.Position + look * a.distance
		Fx.ring(center, a.radius, color)
		hitAll(function(p)
			return flat(p - center).Magnitude <= a.radius
		end, center, 2)
	end
	return true
end

-- Forgets an owner's cooldown (players leaving, AI heroes removed).
function Abilities.forget(owner: any)
	lastUse[owner] = nil
end

ability.OnServerEvent:Connect(function(plr)
	if plr:GetAttribute("Mode") then
		Abilities.use(plr, plr.Character, Heroes.active(plr), plr)
	end
end)

Players.PlayerRemoving:Connect(Abilities.forget)

return Abilities
