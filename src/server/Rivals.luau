-- PVP in a Revelation (Config.Pvp): AI heroes in the seats players leave on both sides, and heroes of the two sides able to hurt each other.
-- An AI hero makes for a capture point its side can take, or one that's being taken from it, fights the enemy heroes it meets, and strikes at soldiers in
-- its reach as it goes.
-- match.bots = { { n, side, faction, hero, Name, Character, front, goal, goalAt, pos, movedAt, turn, detour, downAt, lastStrike } }; Revelation.luau has the rest of the match.
-- shortcut: they walk straight at the point and feel their way round what stops them (the mega map isn't in Nav), and never fly, give orders or vote.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Armory = require(script.Parent.Armory)
local Bugs = require(script.Parent.Bugs)
local Config = require(ReplicatedStorage.Shared.Config)
local Defense = require(script.Parent.Defense)
local Execute = require(script.Parent.Execute)
local HeroBody = require(script.Parent.HeroBody)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Layout = require(ReplicatedStorage.Shared.MegaLayout)
local MegaMap = require(script.Parent.MegaMap)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Swings = require(ReplicatedStorage.Shared.Swings)

local FACTION = { attack = Config.AllyFaction, defend = "Enemy" }
local SIGHT = 200 -- studs it goes for an enemy hero from
local RESPAWN = 5
local STUCK, DETOUR = 1, 3 -- seconds without getting anywhere before it goes round, and for how long
-- The abilities that work round or ahead of the hero himself, with how near the enemy must be.
local USES = {
	whirl = function(a) return a.radius end, flare = function(a) return a.distance + a.radius end, charge = function(a) return a.distance end,
	smash = function(a) return a.distance end, power = function(_, reach) return reach end, barrage = function(_, reach) return reach end,
}

local Rivals = { match = nil :: any }

-- Who an AI hero may be: anyone but those who stand still to shoot.
local pool = {}
for _, h in Heroes.list do
	local settles = false
	for _, p in h.passives or {} do
		settles = settles or p.settle ~= nil
	end
	if not settles then
		table.insert(pool, h)
	end
end

-- The front to fight on for someone of `front`: that one, or once it's through, the one that's farthest behind.
function Rivals.front(front: number): number
	local live = MegaMap.live()
	return if live[front] > Layout.SECTORS then table.find(live, math.min(unpack(live))) :: number else front
end

local function body(owner): (Humanoid?, BasePart?)
	local char = owner.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum, char:FindFirstChild("HumanoidRootPart")
	end
	return nil, nil
end

-- Everyone in the assault, dead ones left out.
local function everyone(m): { any }
	local out = {}
	local function add(owner, side: string, hero)
		local hum, root = body(owner)
		if hum and root then
			table.insert(out, { owner = owner, side = side, hum = hum, root = root, hero = hero })
		end
	end
	for plr, p in m.players do
		add(plr, p.side, Armory.hero(plr))
	end
	for _, ai in m.bots do
		add(ai, ai.side, ai.hero)
	end
	return out
end

-- Every hero in the assault, for the forts' guns (MegaMap.luau) and for where the armies are soldiers (MegaArmy.luau).
function MegaMap.heroes(): { any }
	local m, out = Rivals.match, {}
	for _, h in if m and m.phase == "assault" then everyone(m) else {} do
		if not h.hum:GetAttribute("Downed") then
			table.insert(out, h)
		end
	end
	return out
end

-- The defenders' heroes are the Enemy, as the other team in Clash is: each stands in Bugs.list as a bug (Bugs.guise), which soldiers and heroes fight like
-- any. AiHeroes.luau keeps the AI heroes' in step (they're in Bugs.foeHeroes), this the players'.
local stands = {} -- defending player -> { bug, Character }
local function stand(m)
	local sync = require(script.Parent.AiHeroes).sync
	for plr, p in m.players do
		local hum, root = body(plr)
		local s = stands[plr]
		if p.side == "defend" and hum and root and not plr:GetAttribute("Riding") and (not s or s.bug == nil) then
			stands[plr] = { bug = Bugs.guise("Enemy", hum, root, Armory.hero(plr), true) }
		end
	end
	for plr, s in stands do
		if m.players[plr] and not plr:GetAttribute("Riding") then
			sync(s)
		else
			if s.bug then
				s.bug.hp = 0
			end
			stands[plr] = nil
		end
	end
end
RunService.Heartbeat:Connect(function()
	local m = Rivals.match
	if m and m.phase == "assault" and Surfaces.aloft then
		stand(m)
	end
end)

local function listOf(ai): { any }
	return if ai.side == "attack" then Bugs.aiHeroes else Bugs.foeHeroes
end
local function leave(ai)
	table.remove(listOf(ai), table.find(listOf(ai), ai))
	if ai.bug then
		ai.bug.hp, ai.bug = 0, nil
	end
	Bugs.removeOwner(ai)
	if ai.Character then
		ai.Character:Destroy()
	end
	require(script.Parent.Abilities).forget(ai)
end

local function spawn(ai)
	if ai.Character then
		ai.Character:Destroy()
	end
	local live, open = MegaMap.live(), {}
	for front = 1, Layout.FRONTS do
		if Layout.mayTake(live, front) then
			table.insert(open, front)
		end
	end
	ai.front = if #open > 0 then open[ai.n % #open + 1] else Rivals.front(1)
	local char = HeroBody.build(ai.Name, ai.hero, MegaMap.spawnCFrame(ai.side, ai.front, false))
	char:SetAttribute("AiHero", true) -- BugAnim animates it
	HeroBody.tag(char, ai.Name, if ai.side == "attack" then Config.Flags.ally else Config.Flags.enemy)
	char.PrimaryPart:SetNetworkOwner(nil)
	if ai.bug then
		ai.bug.hp = 0
	end
	ai.bug = if ai.side == "defend" then Bugs.guise(ai.faction, char:FindFirstChildOfClass("Humanoid") :: Humanoid, char.PrimaryPart, ai.hero, true) else nil
	ai.Character, ai.downAt, ai.goal, ai.pos, ai.movedAt, ai.detour = char, nil, nil, nil, 0, 0
end

-- One more AI hero, or one fewer, a side a step: as many as its players leave seats.
local function seat(m, side: string)
	local want, have = Config.Pvp.revelation, nil
	for _, p in m.players do
		want -= if p.side == side then 1 else 0
	end
	for i, ai in m.bots do
		if ai.side == side then
			want -= 1
			have = i
		end
	end
	if want > 0 then
		m.botCount = (m.botCount or 0) + 1
		local hero = pool[math.random(#pool)]
		local ai = { n = m.botCount // 2, side = side, faction = FACTION[side], hero = hero, Name = "AI " .. hero.name, turn = if m.botCount % 4 < 2 then 1 else -1, lastStrike = 0 }
		table.insert(m.bots, ai)
		table.insert(listOf(ai), ai)
		spawn(ai)
	elseif want < 0 and have then
		leave(table.remove(m.bots, have))
	end
end

-- The point for it: one to take or to save, each AI hero its own of them, else one to stand by.
local function point(ai): Vector3?
	local work, all = {}, {}
	for _, c in MegaMap.folder("Points"):GetChildren() do
		if c:GetAttribute("Front") == ai.front then
			table.insert(all, c)
			if c:GetAttribute("Open") and (c:GetAttribute("Owner") ~= ai.side or (c:GetAttribute("Take") or 0) > 0) then
				table.insert(work, c)
			end
		end
	end
	local list = if #work > 0 then work else all
	table.sort(list, function(a, b) return a.Name < b.Name end)
	local c = list[ai.n % math.max(1, #list) + 1]
	local a = ai.n * 2.4 -- spread round the flag
	return c and c:GetAttribute("At") + Vector3.new(math.cos(a), 0, math.sin(a)) * 25
end

local function walk(ai, hum: Humanoid, root: BasePart, goal: Vector3, now: number)
	local d = (goal - root.Position) * Vector3.new(1, 0, 1)
	if d.Magnitude < 6 then
		ai.goal, ai.pos = nil, nil
		hum:MoveTo(root.Position)
		return
	end
	if not ai.pos or (root.Position - ai.pos).Magnitude > 3 then
		ai.pos, ai.movedAt = root.Position, now
	elseif now - ai.movedAt > STUCK then
		if now < ai.detour then
			ai.turn = -ai.turn -- that way is shut too
		end
		ai.detour, ai.movedAt, ai.goal = now + DETOUR, now, nil
		hum.Jump = true
	end
	if now < ai.detour then
		goal = root.Position + Vector3.new(-d.Z, 0, d.X).Unit * ai.turn * 40 + d.Unit * 10
	end
	if not ai.goal or (ai.goal - goal).Magnitude > 4 or now - ai.goalAt > 4 then -- (Humanoid:MoveTo gives up after 8 s)
		ai.goal, ai.goalAt = goal, now
		hum:MoveTo(goal)
	end
end

-- Four times a second through an assault (Revelation.luau).
function Rivals.step(m)
	if not m.pvp then
		return
	end
	local Abilities = require(script.Parent.Abilities) -- (not at the top: it asks for more than a Revelation has loaded)
	seat(m, "attack")
	seat(m, "defend")
	local now, all, field = os.clock(), everyone(m), {}
	for _, ai in m.bots do
		local hum, root = body(ai)
		if not (hum and root) then
			ai.downAt = ai.downAt or now
			if now - ai.downAt >= RESPAWN then
				spawn(ai)
			end
			continue
		end
		if now < (hum:GetAttribute("StunUntil") or 0) then
			continue
		end
		local foe, dist = nil, SIGHT
		for _, h in all do
			local d = (h.root.Position - root.Position).Magnitude
			local down = h.hum:GetAttribute("Downed")
			if h.side ~= ai.side and d < dist and h.hum.Health > 0 and (not down or down == "Open") then
				foe, dist = h, d
			end
		end
		local gun = ai.hero.gun
		local reach = if gun then gun.range * 0.7 else Swings.reach(ai.hero, root) * 0.9
		if not foe then
			local at = point(ai)
			if at then
				walk(ai, hum, root, at, now)
			end
			if now - ai.lastStrike >= (if gun then gun.rate else Config.Hero.cooldown) and (gun or not Defense.disarmed(hum)) then
				local list = field[ai.side] or Bugs.targets(ai)
				field[ai.side] = list
				local prey, near = nil, reach
				for _, b in list do
					if b.hp > 0 and b.faction ~= ai.faction and not b.guise and not b.stats.static then
						local d = (Bugs.posOf(b) - root.Position).Magnitude - b.radius
						if d < near then
							prey, near = b, d
						end
					end
				end
				if prey then
					local p = Bugs.aimOf(prey)
					local d = (p - root.Position) * Vector3.new(1, 0, 1)
					if d.Magnitude > 0.1 then
						root.CFrame = CFrame.lookAt(root.Position, root.Position + d)
					end
					ai.lastStrike = now
					task.spawn(Abilities.strike, ai, root, ai.hero, p)
				end
			end
			continue
		end
		local at = foe.root.Position
		if foe.hum:GetAttribute("Downed") then -- finish him
			if not Execute.hero(ai, ai.Character, ai.hero, foe.hum) then
				walk(ai, hum, root, at, now)
			end
			continue
		end
		if dist > reach then
			walk(ai, hum, root, at, now)
		else
			ai.goal, ai.pos = nil, nil
			hum:MoveTo(root.Position)
		end
		local near = dist <= reach
		if near and (at - root.Position).Magnitude > 0.1 then
			root.CFrame = CFrame.lookAt(root.Position, Vector3.new(at.X, root.Position.Y, at.Z))
		end
		local disarmed = Defense.disarmed(hum) -- just parried
		for i, a in ai.hero.abilities do
			local within = USES[a.kind]
			if within and not (disarmed and Heroes.melee(ai.hero, a)) and dist <= within(a, reach) and now >= ((ai.waits or {})[i] or 0) then
				ai.waits = ai.waits or {}
				ai.waits[i] = now + a.cooldown
				Abilities.use(ai, ai.Character, ai.hero, nil, i, at)
				break
			end
		end
		if near and (gun or not disarmed) and now - ai.lastStrike >= (if gun then gun.rate else Config.Hero.cooldown) then
			ai.lastStrike = now
			task.spawn(Abilities.strike, ai, root, ai.hero, at)
		end
	end
end

-- The AI heroes at the capture points count as any (Capture.luau): adds them to `heroes`.
function Rivals.stand(m, heroes: { any })
	for _, ai in m.bots do
		local _, root = body(ai)
		if root then
			table.insert(heroes, { side = ai.side, at = root.Position, owner = ai })
		end
	end
end

-- Off the field, till the next assault.
function Rivals.clear(m)
	for _, ai in m.bots do
		leave(ai)
	end
	table.clear(m.bots)
	for _, s in stands do
		if s.bug then
			s.bug.hp = 0
		end
	end
	table.clear(stands)
end

return Rivals
