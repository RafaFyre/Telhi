-- Hero abilities (data in Heroes.luau). The client asks; the server checks the cooldown and does the work.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Rules = require(ReplicatedStorage.Shared.Rules)
local PoseSwing = require(ReplicatedStorage.Shared.PoseSwing)
local Bugs = require(script.Parent.Bugs)
local Fx = require(script.Parent.Fx)
local HeroBody = require(script.Parent.HeroBody)
local ProvingGrounds = require(script.Parent.ProvingGrounds)

local ability = Instance.new("RemoteEvent")
ability.Name = "Ability"
ability.Parent = ReplicatedStorage

local lastUse: { [any]: { [number]: number } } = {} -- owner -> ability slot -> when it was last used
local healing: { [any]: { untilT: number, heal: number, radius: number } } = {} -- Charge's heal-on-hit, by owner
-- Planted flags (We Hold Here): where, until when, and their buff.
local flags: { { pos: Vector3, radius: number, untilT: number, damage: number, range: number, model: Model } } = {}
local NORMAL_WALK = 16 -- a Humanoid's default WalkSpeed; HeroBody leaves it there
-- Hunker Down, by owner: on, and since when (bonus from at + delay; off: free again at at + delay). Gone once free.
local hunker: { [any]: { on: boolean, at: number, a: any, char: Model } } = {}
local function hunkerOf(owner, char: Model?)
	local hk = hunker[owner]
	if hk and hk.char ~= char then -- died or swapped hero: the new body starts upright
		hunker[owner], hk = nil, nil
	end
	return hk
end
local still: { [any]: { since: number } } = {} -- Mobile Turret: when each hero last walked

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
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
	for _, a in h.abilities do
		for _, u in a.units or { a.unit } do
			assert(a.kind ~= "summon" or units[u], "summon of a unit not in Config.Enemies: " .. h.id)
		end
	end
end

-- Living allied bugs within r of p (flat), each passed to fn. shortcut: walks every bug; use Bugs.step's grid if it
-- shows up in the profiler.
local function eachCreepNear(p: Vector3, r: number, fn: (any) -> ())
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction == Config.AllyFaction then
			local dx, dz = b.x - p.X, b.z - p.Z
			if dx * dx + dz * dz <= r * r then
				fn(b)
			end
		end
	end
end
local function heal(b, hp: number)
	b.hp = math.min(b.stats.hp, b.hp + hp)
end

-- A hero's walk speed, kept in BaseWalk too: that's what a stagger (Bugs.luau) puts back when it ends.
local function setWalk(hum: Humanoid, v: number)
	hum:SetAttribute("BaseWalk", v)
	if os.clock() >= (hum:GetAttribute("StunUntil") or 0) then
		hum.WalkSpeed = v
	end
end

-- The flag of We Hold Here: a copy of the Ant Captain's CreepFlag, three times its size, standing upright.
local FLAG = (ReplicatedStorage.Shared.Models.Bugs :: Instance):FindFirstChild("CreepFlag", true) :: BasePart
assert(FLAG, "Ant Captain model needs a CreepFlag (We Hold Here plants a copy)")
local function plantFlag(at: Vector3, yaw: number): Model
	local m = Instance.new("Model")
	m.Name = "HoldFlag"
	local pole = FLAG:Clone()
	pole.Parent = m
	m.PrimaryPart = pole
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			if p.Name == "Banner" then
				p.Color = Config.Flags.ally
			end
		end
	end
	m:ScaleTo(3)
	m:PivotTo(CFrame.new(at.X, pole.Size.Y / 2, at.Z) * CFrame.Angles(0, yaw, 0)) -- shortcut: flat world, ground at y = 0
	m.Parent = workspace:FindFirstChild("Fx") or workspace
	return m
end
Abilities.plantFlag = plantFlag -- Strategic View's rally flag (Main)

-- Every half second: planted flags buff the creeps around them (Bugs.step reads dmgMul and rangeMul) and expire;
-- heroes with a regen passive (the Ant Captain's Morale Boost) heal the creeps around them.
local TICK = 0.5
task.spawn(function()
	while true do
		task.wait(TICK)
		local now = os.clock()
		for i = #flags, 1, -1 do
			if now >= flags[i].untilT then
				flags[i].model:Destroy()
				table.remove(flags, i)
			end
		end
		for _, b in Bugs.list do
			b.dmgMul, b.rangeMul = nil, nil
		end
		for _, f in flags do
			eachCreepNear(f.pos, f.radius, function(b)
				b.dmgMul, b.rangeMul = 1 + f.damage, 1 + f.range
			end)
		end
		for _, h in Bugs.heroes() do
			if typeof(h.owner) == "Instance" then
				h.owner:SetAttribute("Settled", nil) -- set again below for a Mobile Turret; a swapped-to hero has none
			end
			for _, p in h.hero.passives or {} do
				if p.settle and still[h.owner] and typeof(h.owner) == "Instance" then -- Hero.client skips the shot sound while unsettled
					h.owner:SetAttribute("Settled", now - still[h.owner].since >= p.settle)
				end
				if p.regen then
					eachCreepNear(h.root.Position, p.radius, function(b)
						heal(b, p.regen * TICK)
					end)
				end
			end
		end
	end
end)

-- Mobile Turret, every frame: a hero counts as moving only while it walks (its Humanoid's MoveDirection: the
-- player's input, an AI's MoveTo), so creeps and heroes shoving it around don't reset the wait.
game:GetService("RunService").Heartbeat:Connect(function()
	local now = os.clock()
	for _, h in Bugs.heroes() do
		for _, p in h.hero.passives or {} do
			if p.settle and (not still[h.owner] or (h.hum and h.hum.MoveDirection.Magnitude > 0.05)) then
				local s = still[h.owner] or {}
				s.since, still[h.owner] = now, s
			end
		end
	end
end)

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
		st.ammo, st.load = g.clip, nil -- a spent special clip gives way to the gun's own
	end
	st.ammo = math.min(st.ammo, g.clip) -- a hero swapped for one with a smaller clip (Proving Grounds)
	return st
end

-- A player's ammo for their HUD (Hero.client), as text.
local function showAmmo(owner, g, st)
	if typeof(owner) == "Instance" then
		local tag = if st.load then st.load.tag .. " " else ""
		owner:SetAttribute("Ammo", if st.barrage > 0 then `BARRAGE {st.barrage}` elseif st.ammo > 0 then `{tag}{st.ammo}/{g.clip}` else "RELOADING")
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
	for _, p in hero.passives or {} do
		local s = still[owner]
		if p.settle and not (s and os.clock() - s.since >= p.settle) then
			return false -- Mobile Turret: still setting up
		end
	end
	local hk = hunkerOf(owner, root.Parent :: Model)
	local braced = hk and hk.on and os.clock() >= hk.at + hk.a.delay
	if st.load or braced then
		g = table.clone(g)
		for _, k in { "ap", "splash", "shell", "blast" } do
			g[k] = if st.load and st.load[k] then st.load[k] else g[k]
		end
		if braced then
			g.shellSpeed *= 1 + hk.a.speed
			g.range *= 1 + hk.a.range
		end
	end
	-- The muzzle: the front face of the forward-most part named gun.muzzle (the barrel's tip, not its length).
	local from, ahead = root.Position + Vector3.new(0, 1, 0), -math.huge
	for _, p in if g.muzzle then (root.Parent :: Model):GetDescendants() else {} do
		if p.Name == g.muzzle and p:IsA("BasePart") then
			local tip = p.Position + root.CFrame.LookVector * p.Size.Z / 2
			local along = (tip - root.Position):Dot(root.CFrame.LookVector)
			if along > ahead then
				from, ahead = tip, along
			end
		end
	end
	Bugs.awaken(aim.X, aim.Z, 12) -- block members kept as numbers where it's aimed become bugs it can hit
	local d = flat(aim - from)
	if d.Magnitude < 0.5 then
		d = flat(root.CFrame.LookVector) -- pointing at your own feet: shoot ahead
	end
	d = d.Unit * math.min(d.Magnitude, g.range)
	local spot = Vector3.new(from.X + d.X, 0, from.Z + d.Z)
	if g.blast then
		-- Explodes on impact: at the first enemy in its path, else where it meets the ground (the aimed spot).
		-- shortcut: walks every bug a shot; use a grid if it shows in the profiler.
		local dir, len, first = d.Unit, d.Magnitude, math.huge
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction then
				local off = Vector3.new(b.x - from.X, 0, b.z - from.Z)
				local along = off:Dot(dir)
				if along > 0 and along < math.min(len, first) and (off - dir * along).Magnitude <= b.radius + 0.5 then
					first = along
				end
			end
		end
		if first < math.huge then
			spot = Vector3.new(from.X + dir.X * first, 0, from.Z + dir.Z * first)
		end
	end
	local target = nil
	if not g.splash then
		-- shortcut: walks every bug a shot; use a grid if gunners get common.
		local best = SNAP * SNAP
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction then
				local dx, dz = b.x - spot.X, b.z - spot.Z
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
	local at = if target then Bugs.posOf(target) elseif g.lob then spot else spot + Vector3.new(0, 1.5, 0)
	Bugs.shoot(g, Config.AllyFaction, from, at, target, target ~= nil)
	showAmmo(owner, g, st)
	return true
end

-- An enemy struck by `owner`'s basic attack, `hits` of them (Main's heroStrike): under Charge, each heals the
-- creeps around the hero.
function Abilities.landed(owner: any, root: BasePart, hits: number)
	local h = healing[owner]
	if h and hits > 0 and os.clock() < h.untilT then
		eachCreepNear(root.Position, h.radius, function(b)
			heal(b, h.heal * hits)
		end)
	end
end

-- Uses `hero`'s ability in slot `index` (default 1) from `char` if it's off cooldown; returns whether it fired.
-- `owner` (a Player or an AI hero) keys the cooldown; plr (optional) sees damage numbers in Proving Grounds.
function Abilities.use(owner: any, char: Model?, hero, plr: Player?, index: number?): boolean
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (hum and root and hum.Health > 0) then
		return false
	end
	local slot = index or 1
	local a = hero.abilities[slot]
	if not a then
		return false
	end
	local now = os.clock()
	local cooldowns = lastUse[owner] or {}
	lastUse[owner] = cooldowns
	if now - (cooldowns[slot] or -math.huge) < a.cooldown or (a.kind == "roll" and hunkerOf(owner, char)) then
		return false
	end
	cooldowns[slot] = now
	local root0 = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root0 then
		-- Block members kept as numbers within its reach become bugs it can hit (Smash reaches 100 studs).
		Bugs.awaken(root0.Position.X, root0.Position.Z, math.max(a.distance or 0, a.radius or 0, a.range or 0, 30))
	end
	if a.kind == "smash" and hero.slam then
		HeroBody.slam(char :: Model)
	else
		HeroBody.swing(char :: Model)
	end

	local look = flat(root.CFrame.LookVector).Unit
	local color = hero.color:Lerp(Color3.new(1, 1, 1), 0.5)
	local showHits = plr and plr:GetAttribute("Mode") == "ProvingGrounds"
	local function hitAll(test: (Vector3) -> boolean, from: Vector3)
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction and test(Bugs.posOf(b)) then
				local dealt = Bugs.hit(b, a.damage, a.ap, from, a.heft)
				if showHits then
					ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(b), dealt)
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
			return PoseSwing.flatDistance(p, from, to) <= 4
		end, from)
	elseif a.kind == "whirl" then
		local center = root.Position
		Fx.ring(center, a.radius, color)
		hitAll(function(p)
			return flat(p - center).Magnitude <= a.radius
		end, center)
	elseif a.kind == "summon" then
		-- They join as your creeps in your free slots (rows behind you), and leave when their time is up.
		-- With `units`, they take turns (half and half for two). Ones that stay fill only the slots you have left:
		-- up to what you command, or a platoons passive's worth of platoons.
		local used = Bugs.usedSlots(owner)
		local count = a.count
		if not a.life then
			local cap = hero.command
			for _, p in hero.passives or {} do
				cap = if p.platoons then math.max(cap, p.platoons * Config.Platoon.size) else cap
			end
			local have = 0
			for _ in used do
				have += 1
			end
			count = math.min(count, cap - have)
		end
		local list = a.units or { a.unit }
		local n, spawned = 1, {}
		for i = 1, count do
			while used[n] do
				n += 1
			end
			used[n] = true
			local r, ang = math.random() * 5, math.random() * 2 * math.pi
			local at = root.Position + look * 4 + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
			table.insert(spawned, Bugs.spawn(Config.AllyFaction, units[list[(i - 1) % #list + 1]], at, owner, n))
		end
		Fx.ring(root.Position + look * 4, 6, color)
		if a.life then
			task.delay(a.life, function()
				for _, b in spawned do
					b.hp = 0 -- dismissed: leaves without a puff
				end
			end)
		end
	elseif a.kind == "flag" then
		local at = root.Position
		local _, yaw = root.CFrame:ToOrientation()
		table.insert(flags, { pos = at, radius = a.radius, untilT = now + a.life, damage = a.damage, range = a.range, model = plantFlag(at, yaw) })
		Fx.ring(at, a.radius, color)
	elseif a.kind == "rush" then
		-- One timeline for the hero and every creep caught in it; a newer Charge takes over the hero's.
		local r = { fast = now + a.fast, slow = now + a.fast + a.slow, boost = a.boost, drag = a.drag }
		eachCreepNear(root.Position, a.radius, function(b)
			b.rush = r
		end)
		local h = hum :: Humanoid
		h:SetAttribute("Rush", r.slow)
		setWalk(h, NORMAL_WALK * Rules.rush(r, now))
		for _, at in { r.fast, r.slow } do
			task.delay(at - now, function()
				if h:GetAttribute("Rush") == r.slow then
					setWalk(h, NORMAL_WALK * Rules.rush(r, os.clock() + 0.01))
				end
			end)
		end
		healing[owner] = { untilT = now + a.healFor, heal = a.heal, radius = a.radius }
		Fx.ring(root.Position, a.radius, color)
	elseif a.kind == "smash" then
		-- The shockwave leaves when the hammer lands (hero.slam's mid) and rolls out ahead, hitting each enemy in its
		-- path as it passes, throwing it back (heft, away from the hero).
		task.delay(if hero.slam then hero.slam.mid else 0, function()
			if not root.Parent then
				return
			end
			local from = root.Position
			local dir = flat(root.CFrame.LookVector).Unit
			Fx.streak(from - Vector3.new(0, 2.5, 0), from + dir * a.distance - Vector3.new(0, 2.5, 0), color)
			Fx.ring(from + dir * 3, 5, color)
			for _, b in Bugs.list do
				if b.hp > 0 and b.faction ~= Config.AllyFaction then
					local d = flat(Bugs.posOf(b) - from)
					local along = d:Dot(dir)
					if along >= 0 and along <= a.distance and (d - dir * along).Magnitude <= a.width / 2 + b.radius then
						task.delay(along / a.speed, function()
							if b.hp > 0 then
								local dealt = Bugs.hit(b, a.damage, a.ap, from, a.heft)
								if showHits then
									ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(b), dealt)
								end
							end
						end)
					end
				end
			end
		end)
	elseif a.kind == "barrage" then
		local g = hero.gun
		local st = gunOf(owner, g)
		st.barrage = a.shots
		showAmmo(owner, g, st)
		Fx.ring(root.Position, 4, color)
	elseif a.kind == "clip" then
		local g = hero.gun
		local st = gunOf(owner, g)
		st.ammo, st.load, st.reloadAt = g.clip, a, 0 -- whatever was loaded is dumped, not kept
		showAmmo(owner, g, st)
		Fx.ring(root.Position, 4, color)
	elseif a.kind == "roll" then
		local h = hum :: Humanoid
		setWalk(h, NORMAL_WALK * (1 + a.boost))
		task.delay(a.fast, function()
			if not hunker[owner] then -- hunkering mid-roll already stopped it
				setWalk(h, NORMAL_WALK)
			end
		end)
		Fx.ring(root.Position, 4, color)
	elseif a.kind == "hunker" then
		local h = hum :: Humanoid
		local hk = hunkerOf(owner, char)
		local SP = game:GetService("StarterPlayer")
		if hk and hk.on then
			local off = { on = false, at = now, a = a, char = char :: Model }
			hunker[owner] = off
			task.delay(a.delay, function()
				if hunker[owner] == off then
					hunker[owner] = nil
					setWalk(h, NORMAL_WALK)
					h.JumpPower, h.JumpHeight = SP.CharacterJumpPower, SP.CharacterJumpHeight
				end
			end)
		else
			hunker[owner] = { on = true, at = now, a = a, char = char :: Model }
			setWalk(h, 0)
			h.JumpPower, h.JumpHeight = 0, 0
		end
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
	lastUse[owner], guns[owner], healing[owner], hunker[owner], still[owner] = nil, nil, nil, nil, nil
end

ability.OnServerEvent:Connect(function(plr, index)
	if plr:GetAttribute("Mode") then
		local i = if typeof(index) == "number" and index == index then math.floor(index) else 1 -- index == index: not NaN
		Abilities.use(plr, plr.Character, require(script.Parent.Armory).hero(plr), plr, i)
	end
end)

Players.PlayerRemoving:Connect(Abilities.forget)

return Abilities
