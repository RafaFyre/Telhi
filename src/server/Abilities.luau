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

-- Summoned units, by name, moving at creep speed so they keep up with their hero (as Main's creeps do).
local units = {}
for _, e in Config.Enemies do
	local u = table.clone(e)
	u.speed, u.leash = Config.Creep.speed, Config.Creep.leash
	units[e.name] = u
end
for _, h in Heroes.list do
	assert(h.ability.kind ~= "summon" or units[h.ability.unit], "summon of a unit not in Config.Enemies: " .. h.id)
end

-- Ranged heroes' guns (Heroes.luau, hero.gun): owner -> { ammo, reloadAt, barrage }. A clip of gun.clip shots, then
-- gun.reload seconds to refill; a barrage's shots skip the clip.
local guns = {}
local SNAP = 4 -- studs: a direct shot goes for the enemy nearest where you pointed, if one is this close

local function gunOf(owner, g)
	local st = guns[owner]
	if not st then
		st = { ammo = g.clip, reloadAt = 0, barrage = 0 }
		guns[owner] = st
	end
	if st.ammo == 0 and os.clock() >= st.reloadAt then
		st.ammo = g.clip
	end
	st.ammo = math.min(st.ammo, g.clip) -- a hero swapped for one with a smaller clip (Proving Grounds)
	return st
end

-- A player's ammo for their HUD (Hero.client), as text.
local function showAmmo(owner, g, st)
	if typeof(owner) == "Instance" then
		owner:SetAttribute("Ammo", if st.barrage > 0 then `BARRAGE {st.barrage}` elseif st.ammo > 0 then `{st.ammo}/{g.clip}` else "RELOADING")
	end
end

-- A ranged hero's basic attack, at `aim` (where its player points), out to gun.range. Returns whether it fired:
-- not while reloading. The caller keeps to gun.rate.
function Abilities.shoot(owner: any, root: BasePart, hero, aim: Vector3): boolean
	local g = hero.gun
	local st = gunOf(owner, g)
	if st.barrage == 0 and st.ammo == 0 then
		return false
	end
	local from = root.Position + Vector3.new(0, 1, 0)
	local d = flat(aim - from)
	if d.Magnitude < 0.5 then
		d = flat(root.CFrame.LookVector) -- pointing at your own feet: shoot ahead
	end
	d = d.Unit * math.min(d.Magnitude, g.range)
	local spot = Vector3.new(from.X + d.X, 0, from.Z + d.Z)
	local target = nil
	if not g.splash then
		-- shortcut: walks every bug a shot; use a grid if gunners get common.
		local best = SNAP * SNAP
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction then
				local p = b.part.Position
				local dx, dz = p.X - spot.X, p.Z - spot.Z
				if dx * dx + dz * dz < best then
					target, best = b, dx * dx + dz * dz
				end
			end
		end
	end
	if st.barrage > 0 then
		st.barrage -= 1
	else
		st.ammo -= 1
		if st.ammo == 0 then
			st.reloadAt = os.clock() + g.reload
			task.delay(g.reload, function()
				showAmmo(owner, g, gunOf(owner, g))
			end)
		end
	end
	HeroBody.swing(root.Parent :: Model)
	local at = if target then target.part.Position elseif g.lob then spot else spot + Vector3.new(0, 1.5, 0)
	Bugs.shoot(g, Config.AllyFaction, from, at, target, target ~= nil)
	showAmmo(owner, g, st)
	return true
end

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
	local function hitAll(test: (Vector3) -> boolean, from: Vector3)
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction and test(b.part.Position) then
				local dealt = Bugs.hit(b, a.damage, a.ap, from, a.heft)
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
		end, from)
	elseif a.kind == "whirl" then
		local center = root.Position
		Fx.ring(center, a.radius, color)
		hitAll(function(p)
			return flat(p - center).Magnitude <= a.radius
		end, center)
	elseif a.kind == "summon" then
		-- They join as your creeps in your free slots (rows behind you), and leave when their time is up.
		local used = Bugs.usedSlots(owner)
		local slot, spawned = 1, {}
		for _ = 1, a.count do
			while used[slot] do
				slot += 1
			end
			used[slot] = true
			local r, ang = math.random() * 5, math.random() * 2 * math.pi
			local at = root.Position + look * 4 + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
			table.insert(spawned, Bugs.spawn(Config.AllyFaction, units[a.unit], at, owner, slot))
		end
		Fx.ring(root.Position + look * 4, 6, color)
		task.delay(a.life, function()
			for _, b in spawned do
				b.hp = 0 -- dismissed: leaves without a puff
			end
		end)
	elseif a.kind == "barrage" then
		local g = hero.gun
		local st = gunOf(owner, g)
		st.barrage = a.shots
		showAmmo(owner, g, st)
		Fx.ring(root.Position, 4, color)
	elseif a.kind == "flare" then
		local center = root.Position + look * a.distance
		Fx.ring(center, a.radius, color)
		hitAll(function(p)
			return flat(p - center).Magnitude <= a.radius
		end, center)
	end
	return true
end

-- Forgets an owner's cooldown (players leaving, AI heroes removed).
function Abilities.forget(owner: any)
	lastUse[owner], guns[owner] = nil, nil
end

ability.OnServerEvent:Connect(function(plr)
	if plr:GetAttribute("Mode") then
		Abilities.use(plr, plr.Character, Heroes.active(plr), plr)
	end
end)

Players.PlayerRemoving:Connect(Abilities.forget)

return Abilities
