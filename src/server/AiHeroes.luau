-- AI heroes: in Onslaught (city servers) they fill every hero seat players don't, so a match always fields
-- Config.Onslaught.heroes. Each picks a random hero, gets creeps like a player (Bugs.aiHeroes), and fights: guard a post
-- near the stash, go for the nearest enemy close to it or to the stash, strike in range, fall back to the stash when
-- hurt, and use its ability when it would pay off (Abilities.luau, same rules and cooldowns as players). Heroes with
-- flight fly: brawlers into the fight and out of it, gunners all through it.
-- PVP (Config.Pvp): in Clash and Carnage they fill both teams instead. The other team's (Bugs.foeHeroes) are the same heroes with the same brain, each with a
-- bug that stands for it (ai.bug, Bugs.guise), which our side fights.
-- shortcut: the other team's have no creeps of their own, no auras, and use no ability that makes or commands creeps.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Swings = require(ReplicatedStorage.Shared.Swings)
local Bugs = require(script.Parent.Bugs)
local HeroBody = require(script.Parent.HeroBody)
local Session = require(script.Parent.Session)
local Abilities = require(script.Parent.Abilities)
local Nav = require(script.Parent.Nav)
local Clash = require(script.Parent.Clash)
local Carnage = require(script.Parent.Carnage)
local Defense = require(script.Parent.Defense)
local Execute = require(script.Parent.Execute)

local ALLY = Config.AllyFaction
local FOE = "Enemy"
local OURS_ONLY = { summon = true, flag = true, rush = true, claim = true, will = true, hole = true, trap = true } -- abilities about our creeps
local function listOf(faction: string)
	return if faction == ALLY then Bugs.aiHeroes else Bugs.foeHeroes
end

local AiHeroes = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function spawnCFrame(foe: boolean): CFrame
	local at = if Clash.running() then Clash.base(if foe then 2 else 1) elseif foe then Bugs.foeRespawn else nil
	if not at then
		return Session.padCFrame()
	end
	local x, z = Nav.free(at.X + math.random(-14, 14), at.Z + math.random(-8, 8))
	return CFrame.new(x, Surfaces.ground(x, z) + HeroBody.ROOT_Y, z)
end

local function spawnBody(ai)
	local foe = ai.faction ~= ALLY
	local char, hum = HeroBody.build("AI " .. ai.hero.name, ai.hero, spawnCFrame(foe))
	char:SetAttribute("AiHero", true) -- BugAnim animates it
	if ai.pvp then
		HeroBody.tag(char, ai.Name, if foe then Config.Flags.enemy else Config.Flags.ally)
	end
	if foe then
		char:SetAttribute("Foe", true) -- the battle map leaves it out
		ai.bug = Bugs.guise(ai.faction, hum, char.HumanoidRootPart, ai.hero, true)
	end
	char.HumanoidRootPart:SetNetworkOwner(nil) -- the server walks it
	ai.Character = char
	hum.Died:Connect(function()
		task.delay(Session.RESPAWN_DELAY, function()
			if ai.Character == char and table.find(listOf(ai.faction), ai) then
				char:Destroy()
				spawnBody(ai)
			end
		end)
	end)
end

local function add(faction: string, pvp: boolean)
	local a = math.random() * 2 * math.pi
	local ai = {
		faction = faction,
		pvp = pvp,
		hero = Heroes.list[math.random(#Heroes.list)],
		post = Vector3.new(math.cos(a), 0, math.sin(a)), -- which side of the base it guards
		lastStrike = 0,
		goal = nil :: Vector3?, -- last MoveTo sent, and when
		goalAt = 0,
		way = {}, -- its place in Nav's queue (moveTo)
		Character = nil :: Model?,
	}
	ai.Name = "AI " .. ai.hero.name
	table.insert(listOf(faction), ai)
	spawnBody(ai)
end

-- Every frame: the bug of one of the other team's goes where its hero does, and each takes what the other has lost.
local function sync(ai)
	local b = ai.bug
	if not b then
		return
	end
	local hum = b.guise.hum
	if b.hp < b.seen then
		hum.Health -= b.seen - b.hp -- not a blow or fire, which its hero takes at once (Bugs.hurt, Abilities): the field being cleared
	end
	if hum.Health <= 0 or not b.guise.root.Parent then
		b.hp, ai.bug = 0, nil
		return
	end
	b.hp = hum.Health
	b.seen = b.hp
	Bugs.embody(b)
end
AiHeroes.sync = sync
RunService.Heartbeat:Connect(function()
	for _, ai in Bugs.foeHeroes do
		sync(ai)
	end
end)

local function remove(ai)
	local list = listOf(ai.faction)
	table.remove(list, table.find(list, ai))
	if ai.bug then
		ai.bug.hp = 0
	end
	Bugs.removeOwner(ai)
	Abilities.forget(ai)
	if ai.Character then
		ai.Character:Destroy()
		ai.Character = nil
	end
end

-- Cheap for big matches: each tick, one pass over the bugs builds a grid of enemies and finds the one nearest the
-- stash; every AI hero then reads only the grid cells around itself. MoveTo is re-sent only when the goal moves.
local CELL = 30 -- grid cell size; a hero reads the 5x5 cells around it, which covers SIGHT
local SIGHT = 60 -- an AI hero goes for enemies this close to it...
local GUARD = 160 -- ...else for the enemy nearest the stash, if this close to it
local DISTS = {} -- think's scratch list, reused: heroes think one at a time

local function key(cx: number, cz: number): number
	return cx * 100003 + cz
end

-- Each cell is flat triples { b, x, z, b, x, z, ... }: posOf (a Surfaces frame for a bug on a wall) runs once per bug
-- per tick here, not once per bug per AI hero.
local function scanEnemies(stash: Vector3, faction: string, targets: { any })
	local grid = {}
	local threat, threatD2 = nil, GUARD * GUARD
	for _, b in targets do
		local down = b.guise and b.guise.hum:GetAttribute("Downed")
		if b.hp > 0 and b.faction ~= faction and not b.stats.static and (not down or down == "Open") then
			local x, z = b.x, b.z -- what posOf gives a live bug on the ground, without the Vector3
			if not (b.live and b.s == 0) then
				local p = Bugs.posOf(b)
				x, z = p.X, p.Z
			end
			local k = key(x // CELL, z // CELL)
			local cell = grid[k]
			if not cell then
				cell = {}
				grid[k] = cell
			end
			local n = #cell
			cell[n + 1], cell[n + 2], cell[n + 3] = b, x, z
			local dx, dz = x - stash.X, z - stash.Z
			local d2 = dx * dx + dz * dz
			if d2 < threatD2 then
				threat, threatD2 = b, d2
			end
		end
	end
	return grid, threat
end

-- Flight for a hero with a flight passive: what HeroFlight.client does for players, flown here by an AlignPosition.
-- Brawlers (no gun) fly in on a target, land and fight, and fly out when hurt; gunners stay up, at firing range from
-- the nearest enemy, and land only when flight.time is up, then take off again.
-- shortcut: gunners hover too high for Fierce Wings to burn anyone; have Dalgo swoop low if that passive should count.
local FLY_FROM = 40 -- studs: a brawler flies to anything further than this, and walks the rest
local FLEE_FROM = 15 -- the same when it's hurt and getting out
local HOVER = 30 -- studs over the ground: with a gun's reach across, out of every shooter's range
local OVER = 8 -- studs kept above a roof flown over
local DIVE = 160 -- studs a second straight down, Violent Landing (as HeroFlight.client)
local LAND = HeroBody.ROOT_Y + 0.6 -- a floor this close under the root lands it
local STANDOFF = 0.7 -- of its gun's range a gunner keeps from its target
local AIRBORNE = { bomb = true, wall = true, barrage = true, clip = true } -- abilities that work from the air

-- ai.fly: { hum, root, start, ap (AlignPosition), ao (AlignOrientation), att, rays, landing }
local function endFlight(ai)
	local f = ai.fly
	if not f then
		return
	end
	ai.fly, ai.goal = nil, nil -- on foot again: it needs a fresh MoveTo
	f.ap:Destroy()
	f.ao:Destroy()
	f.att:Destroy()
	if f.hum.Parent then
		f.hum.PlatformStand = false
		f.hum:SetAttribute("Flying", nil)
	end
end

local function takeOff(ai, hum: Humanoid, root: BasePart)
	local att = Instance.new("Attachment")
	att.Name = "FlightAttachment"
	att.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.MaxForce = math.huge
	ap.MaxVelocity = ai.hero.flight.speed
	ap.Responsiveness = 200
	ap.Position = root.Position
	ap.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.RigidityEnabled = true
	ao.CFrame = root.CFrame.Rotation
	ao.Parent = root
	local rays = RaycastParams.new()
	rays.FilterType = Enum.RaycastFilterType.Exclude
	rays.FilterDescendantsInstances = { root.Parent, workspace:FindFirstChild("Fx") }
	hum.PlatformStand = true
	hum:SetAttribute("Flying", true)
	ai.fly = { hum = hum, root = root, start = os.clock(), ap = ap, ao = ao, att = att, rays = rays, landing = false }
end

-- Comes down on the open ground nearest below it and ends the flight there; with Violent Landing it dives and blasts.
-- Every frame, not every think, so it touches down (and blasts) when it hits.
local function land(ai)
	local f = ai.fly
	if f.landing then
		return
	end
	f.landing = true
	local crash = ai.hero.flight.crash
	if crash then
		Abilities.dive(f.hum, f.root, crash)
		f.ap.MaxVelocity = DIVE
	end
	local root, from, began = f.root, f.root.Position, os.clock()
	local x, z = Nav.free(from.X, from.Z)
	task.spawn(function()
		while ai.fly == f and root.Parent and f.hum.Health > 0 do
			local p = root.Position
			-- (a wall between it and the open ground: it comes down where it is)
			if flat(p - Vector3.new(x, 0, z)).Magnitude < 2 or os.clock() - began > 3 then
				local floor = workspace:Raycast(p, Vector3.new(0, -500, 0), f.rays)
				local foot = floor and (Surfaces.pileOn(p, floor.Position) or floor.Position)
				if not foot or p.Y - foot.Y <= LAND then
					endFlight(ai)
					if crash then
						Abilities.crash(f.hum, root, crash, nil, ai)
					end
					return
				end
				f.ap.Position = foot + Vector3.new(0, HeroBody.ROOT_Y, 0)
			else
				f.ap.Position = Vector3.new(x, from.Y, z)
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

-- One think's flying toward over `goal`, climbing over whatever is in the way. There, it lands, or with `stay` hovers.
local function flyTo(ai, goal: Vector3, stay: boolean?)
	local f = ai.fly
	if f.landing then
		return
	end
	local p = f.root.Position
	local d = flat(goal - p)
	if os.clock() - f.start >= ai.hero.flight.time or (not stay and d.Magnitude < 3) then
		land(ai)
		return
	end
	if d.Magnitude > 1 then
		f.ao.CFrame = CFrame.lookAt(Vector3.zero, d)
		local ahead = d.Unit * math.min(d.Magnitude, ai.hero.flight.speed * 0.5 + 5)
		if workspace:Raycast(p, ahead, f.rays) then
			f.ap.Position = p + Vector3.new(0, ai.hero.flight.speed, 0)
			return
		end
	end
	local y = Surfaces.frame(0, goal.X, goal.Z, 0).Y + HOVER
	local under = workspace:Raycast(p, Vector3.new(0, -500, 0), f.rays)
	if under then
		y = math.max(y, under.Position.Y + OVER)
	end
	f.ap.Position = Vector3.new(goal.X, y, goal.Z)
end

-- Where a gunner at `pos` hovers to keep `r` studs from `target`; right over it, it backs off toward `side`.
local function standoff(pos: Vector3, target: Vector3, r: number, side: Vector3): Vector3
	local away = flat(pos - target)
	return flat(target) + (if away.Magnitude > 0.1 then away.Unit else side) * r
end
assert((standoff(Vector3.new(5, 30, 0), Vector3.zero, 31, Vector3.zAxis) - Vector3.new(31, 0, 0)).Magnitude < 0.01, "a gunner backs off from a close enemy")
assert((standoff(Vector3.zero, Vector3.zero, 31, Vector3.zAxis) - Vector3.new(0, 0, 31)).Magnitude < 0.01, "a gunner right over its target backs off to its side")

-- Re-sent anyway every few seconds: Humanoid:MoveTo gives up after 8.
-- Round clumps by the same grid generals path over (Nav, docs/mobility-plan.md section 9), not Roblox's
-- PathfindingService: when the straight way is blocked it walks to the next corner of a Nav path to the goal.
-- shortcut: AI heroes walk round clumps, never climb them (players' climbing heroes do, HeroClimb).
-- A hero with flight flies to a goal further than flyFrom (FLY_FROM by default); stay: it hovers there.
local REPATH = 12 -- studs its goal may move before its way is searched again (or an eighth of the way there, if that's more)
local function moveTo(ai, hum: Humanoid, goal: Vector3, flyFrom: number?, stay: boolean?)
	local root = hum.RootPart
	if root and ai.hero.flight and (ai.fly or flat(goal - root.Position).Magnitude > (flyFrom or FLY_FROM)) then
		if not ai.fly then
			takeOff(ai, hum, root)
		end
		flyTo(ai, goal, stay)
		return
	end
	if root and not Nav.clear(root.Position.X, root.Position.Z, goal.X, goal.Z) then
		local pos = root.Position
		-- Nav's queue searches for the way a slice a frame: across Carnage's map one took 80 ms. Until it's found, the last one does.
		local way = ai.way
		if way.asked and not way.waiting then
			ai.path, ai.pathI, way.asked = way.pts, 1, false
		end
		if not way.asked and (not ai.pathTo or flat(goal - ai.pathTo).Magnitude > math.max(REPATH, flat(goal - pos).Magnitude / 8) or os.clock() - ai.pathAt > 2) then
			-- (to the open ground by it: a goal on a wall is in the wall's cells)
			Nav.request(way, pos.X, pos.Z, Nav.free(goal.X, goal.Z))
			way.asked, ai.pathTo, ai.pathAt = true, goal, os.clock()
		end
		local p = ai.path
		while p and ai.pathI * 2 < #p and (p[ai.pathI * 2 - 1] - pos.X) ^ 2 + (p[ai.pathI * 2] - pos.Z) ^ 2 < 9 do
			ai.pathI += 1 -- reached this corner: on to the next
		end
		if p and ai.pathI * 2 <= #p then
			goal = Vector3.new(p[ai.pathI * 2 - 1], goal.Y, p[ai.pathI * 2])
		end
	end
	local now = os.clock()
	if not ai.goal or (ai.goal - goal).Magnitude > 2 or now - ai.goalAt > 4 then
		ai.goal, ai.goalAt = goal, now
		hum:MoveTo(goal)
	end
end

-- Where a side's heroes hold: Carnage gives each its own; in Clash both make for the middle.
local function frontOf(faction: string): Vector3?
	return if faction ~= ALLY and Bugs.foeFront then Bugs.foeFront else Bugs.front
end

local function think(ai, strike: (any, BasePart, any, Vector3?) -> (), grid, threat)
	local char = ai.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (hum and root) or HeroBody.out(hum) then
		endFlight(ai) -- shot down: the body falls
		ai.goal = nil -- a respawned body needs its first MoveTo
		return
	end
	if ai.bug and os.clock() < math.max(ai.bug.stun or 0, hum:GetAttribute("StunUntil") or 0) then
		moveTo(ai, hum, root.Position) -- staggered
		return
	end
	if (char :: Model):FindFirstChildOfClass("ForceField") then
		return -- executing someone
	end
	local base, front = Bugs.home :: any, frontOf(ai.faction)
	local home = if front then front + ai.post * 22 -- Carnage: hold the front instead
		else base.pos + ai.post * (base.radius + 16)
	local gun = ai.hero.gun
	local airGun = gun ~= nil and ai.hero.flight ~= nil -- a flying gunner is safe up there: it fights on, hurt or not
	if hum.Health < hum.MaxHealth * 0.3 and not airGun then
		moveTo(ai, hum, home, FLEE_FROM) -- fall back and let the creeps and the General cover
		for i, a in ai.hero.abilities do
			if a.kind == "roll" then
				Abilities.use(ai, char, ai.hero, nil, i) -- Reposition: get out faster
			end
		end
		return
	end
	local pos = flat(root.Position)
	local dists = DISTS -- every enemy in the cells around me, for "how many would this hit"
	table.clear(dists)
	local best, bestDist = nil, SIGHT -- nearest enemy to me
	local px, pz = pos.X, pos.Z
	local cx, cz = px // CELL, pz // CELL
	for dx = -2, 2 do
		for dz = -2, 2 do
			local cell = grid[key(cx + dx, cz + dz)]
			if cell then
				for j = 1, #cell, 3 do
					local ex, ez = cell[j + 1] - px, cell[j + 2] - pz
					local d = math.sqrt(ex * ex + ez * ez)
					if d < bestDist then
						best, bestDist = cell[j], d
					end
					dists[#dists + 1] = d
				end
			end
		end
	end
	best = best or threat
	if not best then
		moveTo(ai, hum, home)
		return
	end
	local target = Bugs.posOf(best)
	if best.guise and best.guise.hum:GetAttribute("Downed") then -- finish him
		if ai.fly or not Execute.hero(ai, char, ai.hero, best.guise.hum) then
			moveTo(ai, hum, target)
		end
		return
	end
	local dist = (flat(target) - pos).Magnitude
	local function face()
		local cf = CFrame.lookAt(root.Position, Vector3.new(target.X, root.Position.Y, target.Z))
		if ai.fly then
			ai.fly.ao.CFrame = cf.Rotation
		else
			root.CFrame = cf
		end
	end
	local now = os.clock()
	local function around(r: number): number
		local n = 0
		for _, d in dists do
			n += if d <= r then 1 else 0
		end
		return n
	end
	-- Each ability when it would pay off; Abilities.use keeps every slot's cooldown, so a slot still cooling is a no-op.
	-- shortcut: AI never uses hunker (a toggle it would have to undo), grapple (it has nowhere to be but at its enemy) or kit.
	ai.waits = ai.waits or {} -- per slot: don't try before this (its cooldown, or a short retry after a dud)
	local disarmed = Defense.disarmed(hum) -- just parried
	for i, a in ai.hero.abilities do
		local k = a.kind
		local worth = now >= (ai.waits[i] or 0) and not (disarmed and Heroes.melee(ai.hero, a)) and (not ai.fly or AIRBORNE[k]) and (ai.faction == ALLY or not OURS_ONLY[k]) and ((k == "whirl" and around(a.radius) >= 3)
			or (k == "descent" and around(a.radius) >= 3)
			or (k == "will" and around(a.radius) >= 8) -- stuns our own creeps too: only for a big crowd
			or (k == "claim" and #dists >= 10)
			or (k == "flare" and math.abs(dist - a.distance) <= a.radius)
			or (k == "charge" and dist > 8 and dist <= a.distance)
			or (k == "wrath" and around(a.levels[1].radius) >= 8) -- shortcut: never charges it; hold for a bigger blow if it should
			or ((k == "bomb" or k == "wall" or k == "hole") and dist <= a.range)
			or (k == "web" and dist <= a.range and now >= (best.stun or 0))
			or (k == "bite" and dist <= a.reach)
			or (k == "trap" and dist <= a.range)
			or (k == "smash" and dist <= a.distance)
			or (k == "power" and dist <= (if gun then gun.range else Swings.reach(ai.hero, root)))
			or (k == "grab" and dist <= a.reach)
			or (k == "counter" and dist <= 6)
			or ((k == "summon" or k == "flag" or k == "rush") and dist <= 40)
			or (k == "barrage" and gun and dist <= gun.range)
			-- one load per clip's cooldown: firing the other clip right after would dump this one
			or (k == "clip" and gun and dist <= gun.range and now >= (ai.clipAt or 0)))
		if worth then
			face()
			-- a dud (every hole built, no one to grab) still swings: retry in a few seconds, not every tick
			ai.waits[i] = now + 3
			if Abilities.use(ai, char, ai.hero, nil, i, target) then
				ai.waits[i] = now + a.cooldown
				if k == "clip" then
					ai.clipAt = now + a.cooldown
				end
				break -- one ability a tick
			end
		end
	end
	local leap = ai.hero.leap
	if leap and dist > 8 and dist <= leap.range and now >= (ai.waits.leap or 0) then
		face()
		ai.waits.leap = now + leap.cooldown
		Abilities.use(ai, char, ai.hero, nil, "leap", target)
	end
	local near = dist <= (if gun then gun.range else Swings.reach(ai.hero, root)) * (if airGun then 1 elseif gun then 0.7 else 0.9)
	if airGun then
		moveTo(ai, hum, standoff(pos, target, gun.range * STANDOFF, ai.post), -1, true)
	elseif near then
		moveTo(ai, hum, root.Position) -- stand and fight (or land, to)
	else
		moveTo(ai, hum, target)
	end
	if near and (airGun or not ai.fly) then
		face()
		if (gun or not disarmed) and now - ai.lastStrike >= (if gun then gun.rate else Config.Hero.cooldown) then
			ai.lastStrike = now
			if best.guise and not gun then
				Defense.warn(best.guise.hum, now + Swings.list[ai.hero.weapon].hit) -- a player can dodge it
			end
			strike(ai, root, ai.hero, Bugs.aimOf(best))
			if gun and gun.rate <= 0.15 then -- faster than this brain thinks (every 0.3 s): a second shot between
				task.delay(0.15, function()
					if root.Parent and not HeroBody.out(hum) and best.hp > 0 and not Bugs.combatPaused then
						strike(ai, root, ai.hero, Bugs.aimOf(best))
					end
				end)
			end
		end
	end
end

-- How many AI heroes each side wants now, and whether it's PVP.
local function seats(): (number, number, boolean)
	local players = #Players:GetPlayers()
	if ReplicatedStorage:GetAttribute("Pvp") and table.find(Config.Pvp.battles, ReplicatedStorage:GetAttribute("BattleType")) then
		if not (Clash.ready() or Carnage.running()) then
			return 0, 0, true -- the field isn't laid out yet
		end
		return math.max(0, Config.Pvp.team - players), Config.Pvp.team, true
	end
	return if Bugs.openBattle then 0 else math.max(0, Config.Onslaught.heroes - players), 0, false
end

-- Keeps the seat count right as players come and go, and runs every AI hero's brain. strike(owner, root, hero, aim)
-- is the hero basic attack (Main.server.luau).
function AiHeroes.run(strike: (any, BasePart, any, Vector3?) -> (), running: () -> boolean)
	task.spawn(function()
		while true do
			task.wait(0.3)
			if running() and not Surfaces.aloft and not Bugs.combatPaused and #Bugs.aiHeroes + #Bugs.foeHeroes > 0 and Bugs.home then
				local p0 = os.clock() -- PROF
				for _, faction in { ALLY, FOE } do
					local list = listOf(faction)
					if #list == 0 then
						continue
					end
					local grid, threat = scanEnemies(frontOf(faction) or Bugs.home.pos, faction, Bugs.targets(list[1]))
					for _, ai in table.clone(list) do
						think(ai, strike, grid, threat)
					end
				end
				if _G.profAdd then _G.profAdd("AiHeroes.think", os.clock() - p0) end -- PROF
			end
		end
	end)
	while true do
		local ours, theirs, pvp = 0, 0, false
		if running() then
			ours, theirs, pvp = seats()
		end
		local short = false
		for faction, want in { [ALLY] = ours, [FOE] = theirs } do
			local list = listOf(faction)
			for i = #list, 1, -1 do
				if not list[i].side and (i > want or list[i].pvp ~= pvp) then -- (a Revelation's have a side: Rivals.luau)
					remove(list[i])
				end
			end
			if not short and #list < want then
				short = true
				add(faction, pvp) -- one body at a time: building eleven in one frame froze the battle's start
			end
		end
		task.wait(if short then 0.25 else 2)
	end
end

return AiHeroes
