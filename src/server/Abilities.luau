-- Hero abilities (data in Heroes.luau). The client asks; the server checks the cooldown and does the work.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Mace = require(ReplicatedStorage.Shared.Mace)
local Moves = require(ReplicatedStorage.Shared.Moves)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Sides = require(ReplicatedStorage.Shared.Sides)
local WarFlag = require(ReplicatedStorage.Shared.WarFlag)
local Keywords = require(ReplicatedStorage.Shared.Keywords)
local RunService = game:GetService("RunService")
local PoseSwing = require(ReplicatedStorage.Shared.PoseSwing)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Web = require(ReplicatedStorage.Shared.Web)
local SpiderLord = require(ReplicatedStorage.Shared.SpiderLord)
local Bugs = require(script.Parent.Bugs)
local Defense = require(script.Parent.Defense)
local Fx = require(script.Parent.Fx)
local HeroBody = require(script.Parent.HeroBody)
local ProvingGrounds = require(script.Parent.ProvingGrounds)

local ability = Instance.new("RemoteEvent")
ability.Name = "Ability"
ability.Parent = ReplicatedStorage

local lastUse: { [any]: { [any]: number } } = {} -- owner -> ability slot -> when it was last used
local healing: { [any]: { untilT: number, heal: number, radius: number } } = {} -- Charge's heal-on-hit, by owner
-- Planted flags (We Hold Here): where, until when, and their buff.
local flags: { { pos: Vector3, radius: number, untilT: number, damage: number, range: number, model: Model } } = {}
-- The hero's own walking speed (Heroes.SPEED; HeroBody sets it), or its sprint.
local SPRINT = 1.6 -- times its walk
local function normalWalk(hum: Humanoid): number
	return (hum:GetAttribute("Walk") :: number) * (if hum:GetAttribute("Sprinting") then SPRINT else 1)
end
local FIRE = Color3.fromRGB(255, 120, 30) -- burning bugs' puffs, fire walls
local WRATH = Color3.fromRGB(220, 10, 20) -- Kingswrath's lightning (and black)
local MAX_BURN_PUFFS = 40 -- a tick: a wall through a whole block would send hundreds of fire puffs to each player
local ESCORT_GLIDE = 8 -- studs a second a flying hero's escorts come down once he lands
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
local function onGround(v: Vector3): Vector3
	return if v.Y >= Bugs.HIGH then v else Vector3.new(v.X, Surfaces.ground(v.X, v.Z), v.Z) -- (the mega map's isn't in Surfaces)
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
			assert((a.kind ~= "summon" and a.kind ~= "hole") or units[u], "summon of a unit not in Config.Enemies: " .. h.id)
		end
	end
	for _, p in h.passives or {} do
		assert(not p.escort or units[p.escort], "escort not in Config.Enemies: " .. h.id)
	end
end

-- Fire walls (Burning Wall), ant holes (Ant Hole) and when each hero's next escort comes (escort passives).
local walls: { { owner: any, cf: CFrame, half: number, untilT: number, a: any, part: BasePart } } = {}
local holes: { { owner: any, hero: any, pos: Vector3, ahead: Vector3, untilT: number, nextAt: number, a: any, part: BasePart } } = {}
local traps: { { owner: any, pos: Vector3, untilT: number, a: any, model: Model } } = {} -- Webspinner's, oldest first
local spent: { [any]: { number } } = {} -- owner -> when each web still recharging went (Webshooters)
local OWN_MOVE = { web = true, grapple = true, trap = true, kit = true } -- kinds that swing nothing
local escortAt: { [any]: { [any]: number } } = {} -- owner -> passive -> when

-- Sets a bug burning (Fierce Wings, Burning Wall): `dps` damage a second through any armor, for `dur` seconds.
local function setBurn(b, dps: number, dur: number, owner: any) -- owner: whose fire it is
	b.burnBy = owner
	b.burnUntil = math.max(b.burnUntil or 0, os.clock() + dur)
	b.burnDps = math.max(b.burnDps or 0, dps)
end

-- Up to `count` of the unit named `unit` join `owner` as creeps at `at`, in its free slots and, with cap, only up to
-- that many creeps in all. close: they stay round the hero, live, even past its guard (Wing.creep). Returns them.
local Wing = require(script.Parent.Wing)
local function spawnCreeps(owner, unit: string, count: number, at: Vector3, cap: number?, close: boolean?): { any }
	local used = Bugs.usedSlots(owner)
	if cap then
		local have = Wing.count(owner)
		for _ in used do
			have += 1
		end
		count = math.min(count, cap - have)
	end
	local n, spawned = 1, {}
	for _ = 1, count do
		while used[n] do
			n += 1
		end
		used[n] = true
		local r, ang = math.random() * 5, math.random() * 2 * math.pi
		local spot = at + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
		local b = if close then Bugs.spawn(Bugs.sideOf(owner), units[unit], spot, owner, n) else Wing.creep(owner, units[unit], spot, n)
		if b.owner ~= owner then
			Wing.muster(b.owner, b, at, 0, -1)
		end
		table.insert(spawned, b)
	end
	return spawned
end

-- For a hero with a royal army (hero.army, the Ant King): up to `count` of `unit` join his army at `at`, the
-- General's to run until he orders them (General.luau), never past hero.army in all.
-- For a hero with a royal army (hero.army, the Ant King): up to `count` of `unit` join his wing at `at`, mustering
-- in a block `ahead` (a flat unit vector) of `front` (`at` by default; Wing.luau), scattered `spread` studs (3 by
-- default). Returns them.
local function spawnArmy(owner, hero, unit: string, count: number, at: Vector3, ahead: Vector3, spread: number?, front: Vector3?): { any }
	if Bugs.sideOf(owner) ~= Config.AllyFaction then -- shortcut: Wing.luau's armies are our side's only: a defender's come as creeps
		return spawnCreeps(owner, unit, count, at, nil, true)
	end
	local muster, group = (front or at) + ahead * 10, {}
	for _ = 1, count do
		local r, ang = math.random() * (spread or 3), math.random() * 2 * math.pi
		local b = Wing.raise(owner, hero, units[unit], at + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r), muster, ahead.X, ahead.Z)
		if not b then
			break
		end
		table.insert(group, b)
	end
	return group
end

-- Freshly spawned creeps climb up out of the ground where they stand (a royal army's, Main; Major Escorts).
local DIRT = Color3.fromRGB(100, 70, 45)
local DEEP, DIG = 5, 1 -- studs down they start, and seconds they take to climb out
function Abilities.digUp(group: { any })
	local t0 = os.clock()
	for _, b in group do
		b.hover, b.stun = -DEEP, t0 + DIG
		Fx.puff(Bugs.posOf(b), DIRT)
	end
	task.spawn(function()
		while os.clock() - t0 < DIG do
			task.wait(0.1)
			for _, b in group do
				b.hover = math.min(0, -DEEP * (1 - (os.clock() - t0) / DIG))
			end
		end
		for _, b in group do
			b.hover = nil
			if b.live then
				Fx.puff(Bugs.posOf(b), DIRT)
			end
		end
	end)
end

-- The most creeps a hero may have: what it commands, or a platoons passive's worth of platoons.
local function capOf(hero): number
	local cap = hero.command
	for _, p in hero.passives or {} do
		cap = if p.platoons then math.max(cap, p.platoons * Config.Platoon.size) else cap
	end
	return cap
end

-- Living allied bugs within r of p (flat), each passed to fn. shortcut: walks every bug; use Bugs.step's grid if it
-- shows up in the profiler.
local function eachCreepNear(owner: any, p: Vector3, r: number, fn: (any) -> ())
	local side = Bugs.sideOf(owner)
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction == side and not b.guise then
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

-- Moves a hero's root to `to` over `time` seconds, `arc` studs high at the middle (leaps, dives, dashes): anchored
-- meanwhile, so neither physics nor its player's client fights it, then handed back (unless `hold`: release it). Yields.
local function release(root: BasePart)
	root.Anchored = false
	local plr = root.Parent and Players:GetPlayerFromCharacter(root.Parent)
	if plr then
		pcall(root.SetNetworkOwner, root, plr) -- anchoring took it back to the server
	end
end
local function travel(root: BasePart, to: Vector3, time: number, arc: number, hold: boolean?)
	local from, turn, t0 = root.Position, root.CFrame.Rotation, os.clock()
	root.Anchored = true
	while root.Parent do
		local k = math.min(1, (os.clock() - t0) / math.max(time, 0.01))
		root.CFrame = CFrame.new(from:Lerp(to, k) + Vector3.new(0, arc * 4 * k * (1 - k), 0)) * turn
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	if not hold then
		release(root)
	end
end

-- The flag of We Hold Here and of a rally point: the defending faction's banner bearer's (the ants', without their emblem, for one with none), at his size, standing on `at`:
-- upright, or straight out of a surface too steep for that (normal).
local function plantFlag(at: Vector3, yaw: number, normal: Vector3?): Model
	local m = WarFlag.build(Sides.ours.id, Config.Flags.ally)
	m.Name = "HoldFlag"
	m:AddTag("WarFlag") -- Wind.client flaps it
	local pole = m.PrimaryPart :: BasePart
	-- a cylinder's length is its X: stood on end
	local n = normal or Vector3.yAxis
	local across = Vector3.yAxis:Cross(n)
	local tilt = if n.Y > 0.7 then CFrame.identity
		else CFrame.fromAxisAngle(if across.Magnitude > 1e-3 then across.Unit else Vector3.xAxis, math.acos(math.clamp(n.Y, -1, 1)))
	m:PivotTo(CFrame.new(at) * tilt * CFrame.Angles(0, yaw, 0) * CFrame.new(0, pole.Size.X / 2, 0) * CFrame.Angles(0, 0, math.pi / 2))
	m.Parent = workspace:FindFirstChild("Fx") or workspace
	return m
end
Abilities.plantFlag = plantFlag -- Strategic View's rally flag (Main)

local WEB_SNAP = 4 -- studs: a web goes for the enemy nearest where you point, within this
local function webbable(b, side: string): boolean -- not a dummy or a turtle, as the unit's (Bugs.step)
	return b.hp > 0 and b.live and b.faction ~= side and not b.stats.static and not b.stats.girth
end

-- Every enemy within `radius` of `at` is stuck. Returns how many.
local function stick(at: Vector3, radius: number, owner: any): number
	Bugs.awaken(at.X, at.Z, radius)
	local n, side = 0, Bugs.sideOf(owner)
	for _, b in Bugs.targets(owner) do
		if webbable(b, side) and (Bugs.aimOf(b) - at).Magnitude - b.radius <= radius then
			if not b.guise then
				b.stun = math.max(b.stun or 0, os.clock() + Web.STUN)
			elseif Bugs.stick(b.guise.hum, os.clock()) then -- a hero: not over and over
				Bugs.stagger(b.guise.hum, Web.STUN)
			end
			n += 1
		end
	end
	return n
end

-- Every half second: planted flags buff the creeps around them (Bugs.step reads dmgMul and rangeMul) and expire;
-- heroes with a regen passive (the Ant Captain's Morale Boost) heal the creeps around them.
local TICK = 0.5
task.spawn(function()
	while true do
		task.wait(TICK)
		local now = os.clock()
		local p0 = now -- PROF
		for i = #flags, 1, -1 do
			if now >= flags[i].untilT then
				flags[i].model:Destroy()
				table.remove(flags, i)
			end
		end
		local puffs = 0
		local escorts = {} -- owner -> its living escorts, gathered here so the escort passives below need no pass of their own
		for _, b in Bugs.list do
			b.dmgMul, b.rangeMul, b.speedMul = nil, nil, nil
			if b.escort and b.hp > 0 then
				b.rally, b.exact, b.hold, b.patrol, b.attackT = nil, false, nil, nil, nil -- escorts stay with their hero
				local list = escorts[b.owner] or {}
				escorts[b.owner] = list
				list[#list + 1] = b
			end
			if b.burnUntil and b.hp > 0 then
				if now < b.burnUntil then
					if b.guise then
						HeroBody.hurt(b.guise.hum, b.burnDps * TICK)
						b.hp = b.guise.hum.Health
						b.seen = b.hp
					else
						b.hp -= b.burnDps * TICK -- not Bugs.hit: a hit deals at least 1, which would double a 1/s burn
					end
					b.killed = b.hp <= 0 or nil
					Bugs.credit(b.burnBy, b, b.burnDps * TICK)
					puffs += 1
					if puffs <= MAX_BURN_PUFFS then
						Fx.puff(Bugs.posOf(b) + Vector3.new(0, 1, 0), FIRE)
					end
				else
					b.burnUntil, b.burnDps = nil, nil
				end
			end
		end
		for _, f in flags do
			eachCreepNear(f.owner, f.pos, f.radius, function(b)
				b.dmgMul, b.rangeMul = 1 + f.damage, 1 + f.range
			end)
		end
		for i = #walls, 1, -1 do
			local w = walls[i]
			if now >= w.untilT then
				w.part:Destroy()
				table.remove(walls, i)
			else
				local c = w.cf.Position
				Bugs.awaken(c.X, c.Z, w.half + 3)
				local side = Bugs.sideOf(w.owner)
				for _, b in Bugs.targets(w.owner) do
					if b.hp > 0 and b.faction ~= side then
						local l = w.cf:PointToObjectSpace(Bugs.posOf(b))
						if math.abs(l.X) <= w.half + b.radius and math.abs(l.Z) <= 1.5 + b.radius then
							Bugs.credit(w.owner, b, Bugs.hit(b, w.a.damage * TICK, math.huge))
							setBurn(b, w.a.burn, w.a.burnFor, w.owner)
						end
					end
				end
			end
		end
		for i = #traps, 1, -1 do -- a web trap goes off under the first enemy on it, and holds them as long as its net lasts
			local k = traps[i]
			if now >= k.untilT then
				k.model:Destroy()
				table.remove(traps, i)
			else
				Bugs.awaken(k.pos.X, k.pos.Z, k.a.trigger)
				local side = Bugs.sideOf(k.owner)
				for _, b in Bugs.targets(k.owner) do
					if webbable(b, side) and (Bugs.posOf(b) - k.pos).Magnitude - b.radius <= k.a.trigger then
						stick(k.pos + Vector3.yAxis, k.a.radius, k.owner)
						Fx.ring(k.pos, k.a.radius, Color3.new(1, 1, 1))
						Fx.sound(k.pos, "web")
						table.remove(traps, i)
						task.delay(Web.STUN, k.model.Destroy, k.model)
						break
					end
				end
			end
		end
		for i = #holes, 1, -1 do
			local k = holes[i]
			if now >= k.untilT then
				k.part:Destroy()
				table.remove(holes, i)
			elseif now >= k.nextAt then
				k.nextAt = now + k.a.every
				if k.hero.army then
					spawnArmy(k.owner, k.hero, k.a.unit, k.a.per, k.pos, k.ahead) -- they form up in front of the hole
				else
					spawnCreeps(k.owner, k.a.unit, k.a.per, k.pos, capOf(k.hero))
				end
			end
		end
		for _, h in Bugs.heroes() do
			local flying = h.hum:GetAttribute("Flying")
			for _, p in h.hero.passives or {} do
				if p.burn and flying then -- Fierce Wings: whatever he flies through catches fire
					local at = h.root.Position
					for _, b in Bugs.list do
						if b.hp > 0 and b.faction ~= Config.AllyFaction then
							local bp = Bugs.posOf(b) + Vector3.new(0, if b.air then b.air.h else 0, 0)
							if (bp - at).Magnitude <= p.radius + b.radius + HeroBody.ROOT_Y then
								setBurn(b, p.burn, p.burnFor, h.owner)
							end
						end
					end
				end
				if p.escort then
					-- The first comes at once; after that, a missing one comes `every` seconds after the gap opened.
					local due = escortAt[h.owner]
					local first = due == nil
					due = due or {}
					escortAt[h.owner] = due
					-- A flying hero's escorts fly with him: at his height, at his speed (b.hover, Bugs.luau); once he lands
					-- they glide down.
					local lift = if h.hero.flight and flying then math.clamp(h.root.Position.Y - HeroBody.ROOT_Y - Surfaces.ground(h.root.Position.X, h.root.Position.Z), 0, 60) else 0
					local have = 0
					for _, b in escorts[h.owner] or {} do
						if b.stats.name == p.escort then
							have += 1
							if h.hero.flight then
								if b.stats.traits.fly then
									b.aloft = lift -- on its own wings (Bugs.step), up to his height
								else
									b.hover = if lift > 0 then lift else math.max(0, (b.hover or 0) - ESCORT_GLIDE * TICK)
									b.hover = if b.hover > 0 then b.hover else nil
								end
								b.speedMul = if flying then h.hero.flight.speed / Config.Creep.speed else b.speedMul
							end
						end
					end
					if have >= p.max then
						due[p] = nil
					elseif not due[p] then
						due[p] = if first then now else now + p.every
					end
					if due[p] and now >= due[p] then
						due[p] = nil -- the next missing one waits its own `every`
						local off = if p.burrow then h.root.CFrame.RightVector * (if math.random() < 0.5 then 8 else -8) else h.root.CFrame.LookVector * -4
						local came = spawnCreeps(h.owner, p.escort, 1, h.root.Position + off, capOf(h.hero), true)
						for _, b in came do
							b.escort = true
						end
						if p.burrow then
							Abilities.digUp(came)
						end
					end
				end
				if p.presence then -- Royal Presence: ants around him fight, march and mend better
					eachCreepNear(h.owner, h.root.Position, p.radius, function(b)
						if Keywords.has(b.stats, "Ant") then
							b.dmgMul = (b.dmgMul or 1) * (1 + p.presence)
							b.speedMul = 1 + p.presence
							b.hp = math.max(b.hp, math.min(b.stats.hp * (1 + p.presence), b.hp + p.mend * TICK))
						end
					end)
				end
			end
		end
		for _, h in Bugs.heroes() do
			local settled = nil -- a Mobile Turret's; a swapped-to hero has none
			for _, p in h.hero.passives or {} do
				if p.settle and still[h.owner] then
					settled = now - still[h.owner].since >= p.settle
				end
				if p.regen then
					eachCreepNear(h.owner, h.root.Position, p.radius, function(b)
						heal(b, p.regen * TICK)
					end)
				end
			end
			if typeof(h.owner) == "Instance" then
				h.owner:SetAttribute("Settled", settled) -- Hero.client skips the shot sound while unsettled
			end
		end
		if _G.profAdd then _G.profAdd("Abilities.passiveTick", os.clock() - p0) end -- PROF
	end
end)

-- Mobile Turret, every frame: a hero counts as moving only while it walks (its Humanoid's MoveDirection: the
-- player's input, an AI's MoveTo), so creeps and heroes shoving it around don't reset the wait.
local function settles(hero): boolean
	if not hero.passives then return false end
	for _, p in hero.passives do
		if p.settle then
			return true
		end
	end
	return false
end
local function checkMovement(owner,hum,now)
	local state=still[owner]
	if not state then
		still[owner]={since=now}
	elseif hum.MoveDirection.Magnitude>0.05 then
		state.since=now
	end
end
RunService.Heartbeat:Connect(function()
	Bugs.visitHumanoids(settles,checkMovement,os.clock())
end)

-- Ranged heroes' guns (Heroes.luau, hero.gun): owner -> { ammo, reloadAt, barrage }. A clip of gun.clip shots, then
-- gun.reload seconds to refill; a barrage's shots skip the clip.
local guns = {}
local SNAP = 1 -- studs: a direct shot goes for the enemy you pointed at, if it's no further than this from its body (it moves on while your click travels)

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
	local d = if g.lob then flat(aim - from) else aim - from
	if d.Magnitude < 0.5 then
		d = flat(root.CFrame.LookVector) -- pointing at your own feet: shoot ahead
	end
	-- Straight at the aimed point, up or down too. What's in the way stops it (Flight), blasts included.
	local at = from + d.Unit * math.min(d.Magnitude, g.range)
	if g.lob then
		at = onGround(at)
	end
	Bugs.awaken(at.X, at.Z, 12) -- block members kept as numbers where it's aimed become bugs it can hit
	local target, side = nil, Bugs.sideOf(owner)
	if not g.splash then
		-- shortcut: walks every bug a shot; use a grid if gunners get common.
		local best = SNAP
		for _, b in if side == Config.AllyFaction or typeof(owner) == "Instance" then Bugs.targets(owner) else {} do -- (the other side's AI heroes' fly at the spot: Flight finds whoever is in the way)
			if b.hp > 0 and b.faction ~= side then
				local gap = (Bugs.aimOf(b) - at).Magnitude - b.radius
				if gap < best then
					target, best = b, gap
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
	HeroBody.swing(root.Parent :: Model, math.asin(math.clamp(d.Unit.Y, -1, 1)))
	if target then
		at = Bugs.aimOf(target)
	end
	local shot=g
	if typeof(owner)=="Instance" and owner:IsA("Player") then
		shot=table.clone(g)
		shot.shooter=owner
	end
	-- A shotgun's pellets: ordinary shots side by side, evenly across its spread, each a little off its place.
	local pellets = g.pellets or 1
	for i = 1, pellets do
		local off = if pellets == 1 then 0 else (i - 0.5 + (math.random() - 0.5) * 0.6) / pellets - 0.5
		Bugs.shoot(shot, side, from, from + CFrame.Angles(0, math.rad((g.spread or 0) * off), 0) * (at - from), target, target ~= nil, root.Parent)
	end
	showAmmo(owner, g, st)
	return true
end

-- A hero's basic attack, for abilities that make one: Main.server puts its heroStrike here.
Abilities.strike = nil :: any

-- An enemy struck by `owner`'s basic attack, `hits` of them (Main's heroStrike): under Charge, each heals the
-- creeps around the hero.
function Abilities.landed(owner: any, root: BasePart, hits: number)
	local h = healing[owner]
	if h and hits > 0 and os.clock() < h.untilT then
		eachCreepNear(owner, root.Position, h.radius, function(b)
			heal(b, h.heal * hits)
		end)
	end
end

-- What a hero says aloud: a bubble over it for a few seconds.
local quip = Instance.new("RemoteEvent")
quip.Name = "HeroQuip"
quip.Parent = ReplicatedStorage
local function say(root: BasePart, text: string)
	for _, player in Players:GetPlayers() do
		local char = player.Character
		local viewer = char and char:FindFirstChild("HumanoidRootPart")
		if viewer and viewer:IsA("BasePart") and char:FindFirstChild("HeroBody")
			and (viewer.Position - root.Position).Magnitude <= 200 then
			quip:FireClient(player, root, text)
		end
	end
end
local impact = ReplicatedStorage:WaitForChild("Impact") :: RemoteEvent -- Bugs.luau's screen shake

-- Uses `hero`'s ability in slot `index` (default 1) from `char` if it's off cooldown; returns whether it fired.
-- `owner` (a Player or an AI hero) keys the cooldown; plr (optional) sees damage numbers in Proving Grounds.
-- index "leap": its leap passive. aim (optional): where the player points, for abilities that take a spot; else straight
-- ahead. level (optional): how far a charged ability (a.levels) was charged.
-- shortcut: trusts the client on how long it held the key; time it here if players start cheating.
function Abilities.use(owner: any, char: Model?, hero, plr: Player?, index: (number | string)?, aim: Vector3?, level: number?): boolean
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (hum and root and not HeroBody.out(hum)) then
		return false
	end
	local slot = index or 1
	local a = if slot == "leap" then hero.leap else hero.abilities[slot]
	if not a or (a.levels and hum:GetAttribute("Flying")) or (Heroes.GUN_ONLY[a.kind] and not hero.gun) then -- (no Kingswrath in mid leap)
		return false
	end
	local melee = Heroes.melee(hero, a)
	if melee and Defense.disarmed(hum) then
		return false
	end
	local side = Bugs.sideOf(owner)
	local charged = a.levels and a.levels[math.clamp(level or 1, 1, #a.levels)]
	local now = os.clock()
	local cooldowns = lastUse[owner] or {}
	lastUse[owner] = cooldowns
	local out = spent[owner] or {} -- when each web still recharging went, oldest first
	spent[owner] = out
	while a.recharge and out[1] and now >= out[1] + a.recharge - 0.25 do -- (a little early: the player's own count is what they see)
		table.remove(out, 1)
	end
	if a.recharge and #out >= a.shots then
		return false
	end
	if now - (cooldowns[slot] or -math.huge) < a.cooldown or (a.kind == "roll" and hunkerOf(owner, char)) then
		return false
	end
	if a.recharge then -- (a barrage has shots too, but no recharge)
		table.insert(out, now)
	end
	local was = cooldowns[slot] -- put back by an ability with nothing to act on (no one to grab, every hole built)
	cooldowns[slot] = if charged then now + charged.cooldown - a.cooldown else now -- checked against a.cooldown above
	local root0 = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root0 then
		-- Block members kept as numbers within its reach become bugs it can hit (Smash reaches 100 studs).
		Bugs.awaken(root0.Position.X, root0.Position.Z, math.max(a.distance or 0, a.radius or 0, if a.kind == "leap" then 0 else a.range or 0, 30)) -- (a leap wakes them where it lands)
	end
	if a.kind == "bite" or OWN_MOVE[a.kind] then
		-- (its own move, below: once there's someone to bite, or as its web goes)
	elseif a.move then
		HeroBody.move(char :: Model, a.move)
	elseif a.kind == "wrath" or (a.kind == "smash" and hero.slam) then
		HeroBody.slam(char :: Model)
	elseif a.kind ~= "power" then -- (its blow or shot swings by itself)
		HeroBody.swing(char :: Model)
	end

	local look = flat(root.CFrame.LookVector).Unit
	local color = hero.color:Lerp(Color3.new(1, 1, 1), 0.5)
	-- A hero with `bolts` (Kaido) draws dashes and strikes as forking lightning in his full colour, not flat streaks.
	-- style: Fx.bolt's, "sharp" (his grab and Slam) or "dash" (his charge); none is a forking crackle.
	local function streak(from: Vector3, to: Vector3, style: string?)
		if hero.bolts then
			Fx.bolt(from, to, hero.color, style)
		else
			Fx.streak(from, to, color)
		end
	end
	local showHits = plr and plr:GetAttribute("Mode") == "ProvingGrounds"
	local function strike(b, damage: number, from: Vector3?, heft: number?): number
		local dealt, parried = Defense.mark(plr, b, Bugs.hit(b, damage, a.ap, from, heft, if heft then hero.gore else nil))
		Defense.blow(root, dealt, melee and parried)
		if showHits then
			ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(b), dealt)
		end
		return dealt
	end
	local function hitAll(test: (Vector3) -> boolean, from: Vector3, reach: number) -- reach: from `from`, as far as test goes
		for _, b in Bugs.targets(owner) do
			if b.hp > 0 and b.faction ~= side and test(Bugs.posOf(b)) then
				strike(b, a.damage, from, a.heft)
			end
		end
	end
	local function around(center: Vector3, r: number)
		hitAll(function(p)
			return flat(p - center).Magnitude <= r
		end, center, r)
	end
	-- The nearest enemy within `reach` ahead, to grab.
	local function ahead(reach: number): any
		local t, best = nil, reach
		for _, b in Bugs.targets(owner) do
			if b.hp > 0 and b.live and not b.stats.static and b.faction ~= side then
				local d = flat(Bugs.posOf(b) - root.Position)
				if d.Magnitude <= best and (d.Magnitude < 2 or d.Unit:Dot(look) > 0.3) then
					t, best = b, d.Magnitude
				end
			end
		end
		return t
	end
	local function nextWrist(): string -- his hands take turns, so the next is always the one longest charging
		cooldowns.wrist = (cooldowns.wrist or 0) % #Bugs.WRISTS + 1
		return Bugs.WRISTS[cooldowns.wrist]
	end
	-- Where a spot ability goes: where the player points, out to a.range; ahead for AI. On the ground.
	local function spot(): Vector3
		local p = if aim then aim else root.Position + look * math.min(a.range, 20)
		local d = flat(p - root.Position)
		d = if d.Magnitude > a.range then d.Unit * a.range else d
		return onGround(root.Position + d)
	end
	local ground = RaycastParams.new()
	ground.FilterType = Enum.RaycastFilterType.Exclude
	ground.FilterDescendantsInstances = { char, workspace:FindFirstChild("Bugs"), workspace:FindFirstChild("Fx") }

	if a.kind == "charge" then
		-- Stop short of walls and ruins.
		local wall = workspace:Raycast(root.Position, look * a.distance, ground)
		local from = root.Position
		local pile = Surfaces.pileOn(from, from + look * (if wall then wall.Distance else a.distance))
		local dist = if pile then math.max(0, (pile - from).Magnitude - 2) elseif wall then math.max(0, wall.Distance - 2) else a.distance
		local to = from + look * dist
		if hero.bolts then
			streak(from, to, "dash") -- at body height: he rides the beam
		else
			streak(from - Vector3.new(0, 2.5, 0), to - Vector3.new(0, 2.5, 0))
		end
		if a.speed then
			-- Rumblebee Special, Royal Lariat: he travels there, striking each enemy as he passes it; with push, throwing
			-- it on along the dash rather than out from where it began.
			task.spawn(travel, root, to, dist / a.speed, 0)
			for _, b in Bugs.targets(owner) do
				local p = Bugs.posOf(b)
				if b.hp > 0 and b.faction ~= side and PoseSwing.flatDistance(p, from, to) <= 4 + b.radius then
					task.delay(math.max(0, (p - from):Dot(look)) / a.speed, function()
						if b.hp > 0 then
							strike(b, a.damage, if a.push then Bugs.posOf(b) - look * 2 else from, a.heft)
						end
					end)
				end
			end
		else
			char:PivotTo(char:GetPivot() + look * dist)
			hitAll(function(p)
				return PoseSwing.flatDistance(p, from, to) <= 4
			end, from, dist + 5)
		end
	elseif a.kind == "whirl" then
		local center = root.Position
		Fx.ring(center, a.radius, color)
		hitAll(function(p)
			return flat(p - center).Magnitude <= a.radius
		end, center, a.radius)
	elseif a.kind == "summon" and a.burrow then
		-- Comrades (the Ant King): up out of the ground to his left and right by turns, ten at a time so a hundred don't
		-- spawn in one frame, forming up as one block in front of him.
		local at, side = root.Position, root.CFrame.RightVector * 14
		task.spawn(function()
			for i = 1, math.ceil(a.count / 10) do
				Abilities.digUp(spawnArmy(owner, hero, a.unit, 10, at + side * (if i % 2 == 0 then 1 else -1), look, 10, at))
				task.wait(0.3)
			end
		end)
		Fx.ring(at, 6, color)
	elseif a.kind == "summon" then
		-- They join as your creeps in your free slots (rows behind you), and leave when their time is up.
		-- With `units`, they take turns (half and half for two). Ones that stay fill only the slots you have left:
		-- up to what you command, or a platoons passive's worth of platoons.
		local used = Bugs.usedSlots(owner)
		local count = a.count
		if not a.life then
			local cap = capOf(hero)
			local have = Wing.count(owner)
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
			local stats = units[list[(i - 1) % #list + 1]]
			local b = if a.life then Bugs.spawn(Bugs.sideOf(owner), stats, at, owner, n) else Wing.creep(owner, stats, at, n)
			if b.owner ~= owner then
				Wing.muster(b.owner, b, root.Position + look * 4, look.X, look.Z)
			end
			table.insert(spawned, b)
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
		-- On what it stands on (a wall, a roof), down its own down; over nothing, the ground.
		local below = RaycastParams.new()
		below.FilterType = Enum.RaycastFilterType.Include
		below.FilterDescendantsInstances = { workspace:FindFirstChild("Map") or workspace.Terrain, workspace.Terrain }
		below.RespectCanCollide = true
		local foot = workspace:Raycast(at, -root.CFrame.UpVector * 50, below)
		local spot, up = if foot then foot.Position else onGround(at), foot and foot.Normal
		local pile, slope = Surfaces.pileOn(at, spot)
		table.insert(flags, { owner = owner, pos = at, radius = a.radius, untilT = now + a.life, damage = a.damage, range = a.range, model = plantFlag(pile or spot, yaw, slope or up) })
		Fx.ring(at, a.radius, color)
	elseif a.kind == "rush" then
		-- One timeline for the hero and every creep caught in it; a newer Charge takes over the hero's.
		local r = { fast = now + a.fast, slow = now + a.fast + a.slow, boost = a.boost, drag = a.drag }
		eachCreepNear(owner, root.Position, a.radius, function(b)
			b.rush = r
		end)
		local h = hum :: Humanoid
		h:SetAttribute("Rush", r.slow)
		setWalk(h, normalWalk(h) * Rules.rush(r, now))
		for _, at in { r.fast, r.slow } do
			task.delay(at - now, function()
				if h:GetAttribute("Rush") == r.slow then
					setWalk(h, normalWalk(h) * Rules.rush(r, os.clock() + 0.01))
				end
			end)
		end
		healing[owner] = { untilT = now + a.healFor, heal = a.heal, radius = a.radius }
		Fx.ring(root.Position, a.radius, color)
	elseif a.kind == "smash" then
		-- The shockwave leaves when the hammer lands (hero.slam's mid) and rolls out ahead, hitting each enemy in its
		-- path as it passes, throwing it back (heft, away from the hero).
		task.delay(if hero.slam then hero.slam.mid elseif hero.mace then Mace.HIT elseif a.torrent then Config.AttackWindup else 0, function()
			if not root.Parent then
				return
			end
			local from = root.Position
			local dir = flat(root.CFrame.LookVector).Unit
			if a.torrent then
				-- The Ant King's: a wave that takes whoever it meets on its way, once each, so what walks into it is hit too.
				-- A wedge, as it's drawn: a point at him, a.width across at its far end, where it stands a.torrent
				-- seconds while its tail closes up.
				Fx.sound(from, "quake")
				Fx.torrent(from, from + dir * a.distance, a.width, a.torrent, a.speed)
				local t0, hit, steps, run, landed = os.clock(), {}, 0, a.distance / a.speed, false
				repeat
					local age = os.clock() - t0
					local front = math.min(a.distance, age * a.speed)
					local tail = a.distance * math.min(0.7, math.max(0, (age - run) / a.torrent) ^ 2) -- 0.7: the part that stands (FxView's WIDEST)
					local at = from + dir * front
					Bugs.awaken(at.X, at.Z, a.width / 2 + 5)
					if age >= run and not landed then
						landed = true
						impact:FireAllClients(at, 12) -- the jolt as it stops dead
					elseif age < run and steps % 3 == 0 then
						impact:FireAllClients(at, 5)
					end
					steps += 1
					for _, b in Bugs.targets(owner) do
						if b.hp > 0 and b.faction ~= side and not hit[b] then
							local d = flat(Bugs.posOf(b) - from)
							local along = d:Dot(dir)
							if along >= tail and along <= front + b.radius and (d - dir * along).Magnitude <= math.max(4, a.width / 2 * along / a.distance) + b.radius then
								hit[b] = true
								strike(b, a.damage, from, a.heft)
							end
						end
					end
					task.wait(0.1)
				until os.clock() - t0 >= run + a.torrent
				return
			end
			Fx.sound(from, "slam")
			if a.bursts then
				-- Kaido's Slam: a chain of electric blasts rolling out with the wave, one every `bursts` studs, each a
				-- crackle of short bolts and a flash.
				for along = 3, a.distance, a.bursts do
					task.delay(along / a.speed, function()
						local at = from + dir * along - Vector3.new(0, 2.5, 0)
						Fx.ring(at, a.width * 0.6, color)
						Fx.puff(at + Vector3.new(0, 1.5, 0), Color3.fromRGB(230, 245, 255))
						for _ = 1, 3 do
							local off = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5) * a.width
							streak(at, at + off, "sharp")
						end
					end)
				end
			else
				Fx.streak(from - Vector3.new(0, 2.5, 0), from + dir * a.distance - Vector3.new(0, 2.5, 0), color)
				Fx.ring(from + dir * 3, 5, color)
			end
			for _, b in Bugs.targets(owner) do
				if b.hp > 0 and b.faction ~= side then
					local d = flat(Bugs.posOf(b) - from)
					local along = d:Dot(dir)
					if along >= 0 and along <= a.distance and (d - dir * along).Magnitude <= a.width / 2 + b.radius then
						task.delay(along / a.speed, function()
							if b.hp > 0 then
								local dealt = Defense.blow(root, Defense.mark(plr, b, Bugs.hit(b, a.damage, a.ap, from, a.heft, hero.gore)))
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
		setWalk(h, normalWalk(h) * (1 + a.boost))
		task.delay(a.fast, function()
			if not hunker[owner] then -- hunkering mid-roll already stopped it
				setWalk(h, normalWalk(h))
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
					setWalk(h, normalWalk(h))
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
		if a.blast then -- Jab: an explosion where the punch lands
			Fx.crater(center - Vector3.new(0, HeroBody.ROOT_Y, 0), a.radius * 0.5)
			Fx.puff(center, FIRE)
			Fx.sound(center, "slam")
		end
		around(center, a.radius)
	elseif a.kind == "descent" then
		task.spawn(function()
			travel(root, root.Position + Vector3.new(0, a.height, 0), 0.4, 0)
			local down = workspace:Raycast(root.Position, Vector3.new(0, -500, 0), ground)
			local floor = if down then down.Position else Vector3.new(root.Position.X, 0, root.Position.Z)
			floor = Surfaces.pileOn(root.Position, floor) or floor
			travel(root, floor + Vector3.new(0, HeroBody.ROOT_Y, 0), 0.25, 0)
			Fx.ring(floor, a.radius, FIRE)
			Fx.sound(floor, "slam")
			Fx.crater(floor, a.radius * 0.5)
			around(floor, a.radius)
			HeroBody.hurt(hum, a.self) -- through armor: his own fire
		end)
	elseif a.kind == "bomb" then
		local at = spot()
		Bugs.awaken(at.X, at.Z, (a.shot.splash or 0) + 5)
		Bugs.shoot(Bugs.owned(a.shot, owner), side, root.Position + Vector3.new(0, 5, 0), at, nil, false) -- a fireball overhead, thrown
	elseif a.kind == "wall" then
		local at = spot()
		local cf = CFrame.lookAt(at + Vector3.new(0, 2, 0), at + Vector3.new(0, 2, 0) + look) -- its length across your aim (X)
		local p = Instance.new("Part")
		p.Name = "FireWall"
		p.Size = Vector3.new(a.length, 4, 1.5)
		p.CFrame = cf
		p.Color, p.Material, p.Transparency = FIRE, Enum.Material.Neon, 0.35
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = workspace:FindFirstChild("Fx") or workspace
		table.insert(walls, { owner = owner, cf = cf, half = a.length / 2, untilT = now + a.life, a = a, part = p })
	elseif a.kind == "counter" then
		Bugs.counters[hum] = { untilT = now + a.window, mul = a.mul }
		Fx.ring(root.Position, 4, color)
	elseif a.kind == "will" then
		-- Royal Will: every bug around, either side, stands stunned unless it's a bee or royal.
		for _, b in Bugs.list do
			if b.hp > 0 and not b.stats.static and flat(Bugs.posOf(b) - root.Position).Magnitude <= a.radius
				and not Keywords.has(b.stats, "Bee") and not Keywords.has(b.stats, "Royalty") then
				b.stun = math.max(b.stun or 0, now + (if b.faction == Bugs.sideOf(owner) then a.ally else a.enemy))
			end
		end
		Fx.ring(root.Position, a.radius, color)
		Fx.ring(root.Position, a.radius * 0.5, color)
	elseif a.kind == "web" then
		local from = root.Position + Vector3.yAxis
		local d = (aim or root.Position + look * a.range) - from
		local at = from + (if d.Magnitude > a.range then d.Unit * a.range else d)
		local target, best = nil, WEB_SNAP
		for _, b in Bugs.targets(owner) do
			if webbable(b, side) then
				local gap = (Bugs.aimOf(b) - at).Magnitude - b.radius
				if gap < best then
					target, best = b, gap
				end
			end
		end
		at = if target then Bugs.aimOf(target) else at
		Fx.web(from, at, char :: Model, nextWrist(), if target then target.id else 0)
		task.delay(Moves.WEB + (at - from).Magnitude / Web.SPEED, function()
			if HeroBody.out(hum) or not root.Parent or Bugs.combatPaused then
				return
			end
			at = if target and target.hp > 0 and target.live then Bugs.aimOf(target) else at
			if Surfaces.clear(from, at) then -- (no wall in the way)
				stick(at, a.radius, owner)
			end
		end)
	elseif a.kind == "bite" then
		local t = ahead(a.reach)
		if not t or t.stats.girth then
			cooldowns[slot] = was
			return false
		end
		HeroBody.move(char :: Model, a.move)
		t.stun = math.max(t.stun or 0, now + 1)
		local pull = root.Position + look * (root.Size.Z / 2 + t.radius + 1) - Bugs.posOf(t) -- into his arms
		pull = flat(pull)
		if pull.Magnitude > 0.5 then
			Bugs.knock(t, Bugs.posOf(t) - pull, pull.Magnitude, 0.3)
		end
		task.delay(Moves.BITE, function()
			if HeroBody.out(hum) or not root.Parent or t.hp <= 0 or not t.live then
				return
			end
			local had = t.hp
			local dealt = math.min(had, strike(t, a.damage)) -- (no more than it had left)
			hum.Health = math.min(hum.MaxHealth, hum.Health + dealt * a.heal)
			Fx.blood(Bugs.aimOf(t))
		end)
	elseif a.kind == "grapple" then
		local from = root.Position + Vector3.yAxis
		local d = (aim or root.Position + look * a.range) - from
		local hit = d.Magnitude > 1 and workspace:Raycast(from, d.Unit * a.range, ground)
		if not hit then
			cooldowns[slot] = was
			return false -- nothing there to hold it
		end
		local n = hit.Normal
		local to = hit.Position + (if n.Y > 0.5 then Vector3.yAxis * HeroBody.ROOT_Y else n * (root.Size.Z / 2 + 0.5)) -- on it, or up against it: a step on climbs it (HeroClimb)
		local time = (to - root.Position).Magnitude / a.speed
		Fx.web(from, hit.Position, char :: Model, Bugs.WRISTS[1], 0, time)
		task.delay(Moves.WEB + hit.Distance / Web.SPEED, function()
			if HeroBody.out(hum) or not root.Parent or root.Anchored then
				return -- killed, or in a leap, before it held
			end
			hum:SetAttribute("Flying", true) -- no fall damage on the way (HeroBody.falls)
			travel(root, to, time, 0)
			hum:SetAttribute("Flying", nil)
		end)
	elseif a.kind == "trap" then
		local at = spot()
		Fx.web(root.Position + Vector3.yAxis, at, char :: Model, Bugs.WRISTS[2], 0)
		task.delay(Moves.WEB + (at - root.Position).Magnitude / Web.SPEED, function()
			if HeroBody.out(hum) or not root.Parent then
				return
			end
			local mine = {}
			for i, k in traps do
				if k.owner == owner then
					table.insert(mine, i)
				end
			end
			if #mine >= a.max then
				table.remove(traps, mine[1]).model:Destroy()
			end
			local model = Web.trap(at, a.trigger)
			model.Parent = workspace:FindFirstChild("Fx") or workspace
			table.insert(traps, { owner = owner, pos = at, untilT = os.clock() + a.life, a = a, model = model })
		end)
	elseif a.kind == "kit" then
		if typeof(owner) ~= "Instance" then
			cooldowns[slot] = was
			return false -- (a player's only: the set he has is an attribute of theirs)
		end
		local order = SpiderLord.order
		local new = order[table.find(order, hero.kit) % #order + 1]
		Fx.peons(root.Position, char :: Model, hero.kit, new)
		task.delay(SpiderLord.SWAP, function()
			if owner.Character ~= char or HeroBody.out(hum) or Heroes.active(owner).id ~= hero.id then
				return
			end
			owner:SetAttribute("Kit", new)
			owner:SetAttribute("Secondary", nil)
			owner:SetAttribute("Ammo", nil)
			guns[owner] = nil -- they come loaded
			HeroBody.hold(char :: Model, require(script.Parent.Armory).hero(owner))
		end)
	elseif a.kind == "grab" then
		-- Flying Thunder God: the nearest enemy within reach ahead goes up, takes `hits` dashes in the air (the last
		-- slamming it down), then he crashes onto it.
		local t = ahead(a.reach)
		if not t then
			cooldowns[slot] = was
			return false
		end
		task.spawn(function()
			Bugs.lift(t, 45)
			local last = Bugs.posOf(t)
			for i = 1, a.hits do
				task.wait(0.22)
				if t.hp <= 0 or not t.live or not root.Parent then
					break
				end
				local p = Bugs.posOf(t) + Vector3.new(0, if t.air then t.air.h else 0, 0)
				last = Bugs.posOf(t)
				local to = p + Vector3.new(math.cos(i * 2.4) * 3, 0.5, math.sin(i * 2.4) * 3)
				streak(root.Position, to, "sharp")
				root.Anchored = true -- hangs there with it; travel below lets go
				root.CFrame = CFrame.lookAt(to, p)
				if i < a.hits then
					strike(t, a.damage, nil, nil) -- no heft: the throw would undo the lift
					Bugs.lift(t, 18)
				else
					strike(t, a.slam, nil, nil)
					Bugs.lift(t, -100)
				end
			end
			task.wait(0.3)
			local at = if t.live then Bugs.posOf(t) else last
			streak(root.Position, at, "sharp")
			travel(root, at + Vector3.new(0, HeroBody.ROOT_Y, 0), 0.2, 0)
			Fx.ring(at, a.radius, color)
			Fx.crater(at, a.radius * 0.5)
			Fx.sound(at, "slam")
			for _, b in Bugs.targets(owner) do
				if b.hp > 0 and b.faction ~= side and flat(Bugs.posOf(b) - at).Magnitude <= a.radius then
					strike(b, a.finish, at, a.heft)
				end
			end
		end)
	elseif a.kind == "power" then
		-- Overpower: the weapon it has out, once, stronger. The same blow or shot as a click's.
		local with = table.clone(hero)
		with.damage *= a.mul
		with.ap += a.ap
		if hero.gun then
			with.gun = table.clone(hero.gun)
			with.gun.damage, with.gun.ap, with.gun.shell = with.damage, with.ap, hero.gun.shell * 1.5
			gunOf(owner, with.gun).barrage += 1 -- not a round of the clip, and it doesn't wait on a reload
			Abilities.shoot(owner, root, with, aim or root.Position + look * hero.gun.range)
		else
			with.heft *= 2
			with.reach = (hero.reach or 1) * 1.3
			task.spawn(Abilities.strike, owner, root, with, nil, plr)
		end
		Fx.ring(root.Position, 4, color)
	elseif a.kind == "hole" then
		local mine = 0
		for _, k in holes do
			mine += if k.owner == owner then 1 else 0
		end
		if mine >= a.max then
			cooldowns[slot] = was
			return false
		end
		local at = spot()
		task.delay(Moves.TAPPED, function() -- as his staff taps the ground the second time
			if HeroBody.out(hum) or not root.Parent then
				return -- killed, or gone, before it did
			end
			local p = Instance.new("Part")
			p.Name = "AntHole"
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(1.5, 8, 8)
			p.CFrame = CFrame.new(at + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2) -- standing up
			p.Color, p.Material = Color3.fromRGB(100, 70, 45), Enum.Material.Ground
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			p.Parent = workspace:FindFirstChild("Fx") or workspace
			local opened = os.clock()
			table.insert(holes, { owner = owner, hero = hero, pos = at, ahead = look, untilT = opened + a.life, nextAt = opened, a = a, part = p })
			Fx.ring(at, 5, color)
		end)
	elseif a.kind == "leap" then
		-- He crouches, then he and his escorts jump at the spot; a shockwave wherever each lands.
		local at = spot()
		local here = Vector3.new(root.Position.X, 0, root.Position.Z)
		for k = 10, 0, -1 do -- past the map's edge: back toward him until there's ground
			local p = here:Lerp(at, k / 10)
			local down = workspace:Raycast(Vector3.new(p.X, 300, p.Z), Vector3.new(0, -400, 0), ground)
			if down then
				at = Surfaces.pileOn(Vector3.new(p.X, 300, p.Z), down.Position) or down.Position -- onto a roof, not into the building under it
				break
			end
		end
		task.spawn(function()
			hum:SetAttribute("Flying", true) -- no fall damage (HeroBody.falls)
			root.Anchored = true
			task.wait(a.crouch)
			if HeroBody.out(hum) or not root.Parent then -- killed as he crouched
				hum:SetAttribute("Flying", nil)
				release(root)
				return
			end
			for _, b in Bugs.list do
				if b.owner == owner and b.escort and b.hp > 0 and b.live then
					local d = flat(at - Bugs.posOf(b))
					local side = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 10 -- they land around him
					local go = d + side
					if go.Magnitude > 1 then
						Bugs.knock(b, Bugs.posOf(b) - go.Unit, go.Magnitude, a.time)
						task.delay(a.time, function()
							if b.hp > 0 then
								local land = Bugs.posOf(b)
								Bugs.awaken(land.X, land.Z, a.radius)
								Fx.ring(land, a.radius * 0.5, color)
								around(land, a.radius * 0.5)
							end
						end)
					end
				end
			end
			travel(root, at + Vector3.new(0, HeroBody.ROOT_Y, 0), a.time, a.height, true)
			Bugs.awaken(at.X, at.Z, a.radius)
			Fx.ring(at, a.radius, color)
			Fx.crater(at, a.radius * 0.4)
			Fx.sound(at, "slam")
			around(at, a.radius)
			task.wait(a.land)
			hum:SetAttribute("Flying", nil)
			release(root)
		end)
	elseif a.kind == "wrath" then
		-- Kingswrath: he roars, lifts his weapon and brings it down; everything round him is struck and thrown, in red and
		-- black lightning, and he pays for it.
		say(root, charged.lines[math.random(#charged.lines)])
		task.delay(Config.OverheadWindup, function()
			if not root.Parent or HeroBody.out(hum) then
				return
			end
			local r = charged.radius
			local at = root.Position - Vector3.new(0, HeroBody.ROOT_Y, 0)
			Bugs.awaken(at.X, at.Z, r)
			Fx.crater(at, r * 0.3)
			Fx.sound(at, "quake")
			Fx.ring(at, r, WRATH)
			Fx.ring(at, r * 0.6, Color3.new())
			impact:FireAllClients(at, r / 5)
			local n = 8 + r // 25 * 2
			for i = 1, n do -- lightning thrown out all round
				local ang = (i + math.random() * 0.6) / n * 2 * math.pi
				local tip = at + Vector3.new(math.cos(ang) * r, 1 + math.random() * r * 0.15, math.sin(ang) * r)
				Fx.bolt(at + Vector3.new(0, 1, 0), tip, WRATH, if i % 2 == 0 then "dark" else nil)
			end
			for _, b in Bugs.targets(owner) do
				if b.hp > 0 and b.faction ~= side and flat(Bugs.posOf(b) - at).Magnitude <= r + b.radius then
					strike(b, charged.damage, at, if b.stats.hero then charged.heroHeft else charged.heft)
				end
			end
			local keywords = table.clone(hero.keywords)
			if charged.vulnerable then
				table.insert(keywords, "Vulnerable")
			end
			Bugs.tired[hum] = { untilT = os.clock() + charged.tired, light = charged.light, heavy = charged.heavy, keywords = keywords }
			setWalk(hum, normalWalk(hum) * (1 - charged.slow))
			task.delay(charged.slowFor, function()
				setWalk(hum, normalWalk(hum))
			end)
		end)
	elseif a.kind == "claim" then
		-- Royal Claim: enemy blocks of ants alone (none of them loyal: Traits) within radius turn to his side.
		local function claimable(b)
			return Keywords.has(b.stats, "Ant") and not b.stats.traits.loyal
		end
		local p, side = root.Position, Bugs.sideOf(owner)
		for _, k in Bugs.blocks do
			if k.faction ~= side and (k.cx - p.X) ^ 2 + (k.cz - p.Z) ^ 2 <= a.radius * a.radius and #k.members > 0 then
				local all = true
				for _, m in k.members do
					all = all and claimable(m)
				end
				if all then
					if Bugs.spatial then
						Bugs.spatial.transfer(k,side)
					else
						k.faction = side
					end
					for _, m in k.members do
						m.faction = side
					end
					k.dirty = true
					if hero.army and side == Config.AllyFaction then
						Wing.adopt(owner, k) -- into his wing
					end
				end
			end
		end
		for _, b in Bugs.list do -- and loose enemy ants
			if b.hp > 0 and not b.block and b.faction ~= side and claimable(b) and flat(Bugs.posOf(b) - p).Magnitude <= a.radius then
				b.faction = side
			end
		end
		Fx.ring(p, a.radius, color)
	end
	Fx.sound(root.Position, a.kind)
	return true
end

-- Forgets an owner's cooldown (players leaving, AI heroes removed).
function Abilities.forget(owner: any)
	spent[owner] = nil
	for i = #traps, 1, -1 do
		if traps[i].owner == owner then
			table.remove(traps, i).model:Destroy()
		end
	end
	lastUse[owner], guns[owner], healing[owner], hunker[owner], still[owner], escortAt[owner] = nil, nil, nil, nil, nil, nil
end

-- Violent Landing (flight.crash, Kaido): his client says when he starts diving ("dive": he speaks) and when he hits
-- ("crash": the blast); for an AI hero AiHeroes calls both. The Humanoid's Diving attribute allows one blast a dive.
-- c: flight.crash.
local DIVE_LIGHTNING = Color3.fromRGB(180, 225, 255)
function Abilities.dive(hum: Humanoid, root: BasePart, c)
	if hum:GetAttribute("Flying") then
		hum:SetAttribute("Diving", "sharp")
		say(root, c.line)
	end
end
-- owner (optional): the AI hero it is.
function Abilities.crash(hum: Humanoid, root: BasePart, c, spot: Vector3?, owner: any?)
	owner = owner or Players:GetPlayerFromCharacter(root.Parent)
	if not hum:GetAttribute("Diving") then
		return
	end
	hum:SetAttribute("Diving", nil)
	local at = spot or root.Position - Vector3.new(0, HeroBody.ROOT_Y, 0) -- spot: where he lands, if the server knows better than a root still falling here
	Bugs.awaken(at.X, at.Z, c.radius)
	Fx.ring(at, c.radius, DIVE_LIGHTNING)
	for i = 1, 6 do -- a crown of bolts thrown out from where he hits
		local a = i * math.pi / 3 + math.random()
		Fx.bolt(at + Vector3.new(0, 1, 0), at + Vector3.new(math.cos(a) * c.radius, math.random() * 4, math.sin(a) * c.radius), DIVE_LIGHTNING)
	end
	Fx.ring(at, c.radius * 0.5, FIRE)
	Fx.puff(at + Vector3.new(0, 2, 0), FIRE)
	Fx.crater(at, c.radius * 0.6)
	Fx.sound(at, "quake")
	impact:FireAllClients(at, 10) -- shakes screens like a heavy shell
	local side = Bugs.sideOf(owner)
	for _, b in Bugs.targets(owner) do
		if b.hp > 0 and b.faction ~= side and flat(Bugs.posOf(b) - at).Magnitude <= c.radius then
			Defense.mark(Players:GetPlayerFromCharacter(root.Parent), b, Bugs.hit(b, c.damage, c.ap, at, c.heft))
		end
	end
end
ReplicatedStorage:WaitForChild("HeroFlight").OnServerEvent:Connect(function(plr, on, how)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local c = Heroes.active(plr).flight and Heroes.active(plr).flight.crash
	if not (c and hum and root and not HeroBody.out(hum)) then
		return
	end
	if on == true and how == "dive" then
		Abilities.dive(hum, root, c)
	elseif on == false and how == "crash" then
		Abilities.crash(hum, root, c)
	end
end)

local controls=require(script.Parent.Remote)("StarterControl")
local swaps={}
Players.PlayerRemoving:Connect(function(p) swaps[p]=nil end)
controls.OnServerEvent:Connect(function(p,action,on)
	local char=p.Character
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	if not hum or not p:GetAttribute("Mode") then return end
	local phase=p:GetAttribute("DrillStage")
	local hero=Heroes.active(p)
	if action=="sprint" then
		if (hum:GetAttribute("Sprinting")==true)~=(on==true) then
			local was=normalWalk(hum)
			hum:SetAttribute("Sprinting",on==true)
			setWalk(hum,hum:GetAttribute("BaseWalk")*normalWalk(hum)/was) -- on top of whatever is speeding or slowing it
		end
		return
	end
	if phase and phase~="duel" then return end
	if not Heroes.canSwitch(hero) then return end
	if action=="switch" and os.clock()>(swaps[p] or 0) then
		swaps[p]=os.clock()+.35
		p:SetAttribute("Secondary",not p:GetAttribute("Secondary"))
		HeroBody.hold(char,require(script.Parent.Armory).hero(p))
	elseif action=="reload" and hero.gun then
		local g=require(script.Parent.Armory).hero(p).gun -- with its upgrades
		local st=gunOf(p,g)
		if st.ammo>0 and st.ammo<g.clip then
			st.ammo,st.reloadAt=0,os.clock()+g.reload
			showAmmo(p,g,st)
			task.delay(g.reload,function()
				if guns[p]==st then showAmmo(p,g,gunOf(p,g)) end
			end)
		end
	end
end)

ability.OnServerEvent:Connect(function(plr, index, aim, level)
	if Defense.stunned(plr) then return end
	local phase=plr:GetAttribute("DrillStage")
	if phase and (phase~="duel" or plr:GetAttribute("DrillHits")~=3) then return end
	if plr:GetAttribute("Mode") then
		local i = if index == "leap" then index elseif typeof(index) == "number" and index == index then math.floor(index) else 1 -- index == index: not NaN
		-- aim == aim and a finite distance: NaN and infinity fail (spot() clamps it to the ability's range)
		local ok = typeof(aim) == "Vector3" and aim == aim and (aim - Vector3.zero).Magnitude < 1e6
		local used=Abilities.use(plr, plr.Character, require(script.Parent.Armory).hero(plr), plr, i, if ok then aim else nil, if typeof(level) == "number" and level == level then math.floor(level) else nil)
		if used and phase and typeof(i)=="number" and i>=1 and i<=5 then
			plr:SetAttribute("DrillSkills",bit32.bor(plr:GetAttribute("DrillSkills"),2^(i-1)))
		end
	end
end)

Players.PlayerRemoving:Connect(Abilities.forget)

return Abilities
