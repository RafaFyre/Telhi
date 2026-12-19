-- Missions (Config.Missions): objectives the Telhi play for, in Clash and the Onslaught match. Missions.start(id, host) sets one
-- up and returns { text(), where() (what enemy heroes defend), step(dt) -> "done" | "failed" | nil, cleanup() }; the
-- mode decides when to start them, how long they last and what they pay.
-- host (the mode's table): { folder (where its parts go), camps: { Vector3 }, pois: { BasePart }, used: { [number]:
-- true } (POIs a mission holds), arrows: { } (Missions.tick keeps them over their bugs), heroes: { { bug } }? (the
-- Swarm's enemy heroes), champions: { bug } (living champions, set here) }.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Nav = require(script.Parent.Nav)
local Armory = require(script.Parent.Armory)

local MS = Config.Missions
local ALLY = Config.AllyFaction
local rng = Random.new()

local UNIT = {}
for _, e in Config.Enemies do
	UNIT[e.name] = e
end
local ENGINEER, HERO = assert(UNIT["Engineer Flea"]), assert(UNIT["Enemy Hero"])
local CHAMPION = table.clone(HERO)
CHAMPION.hp = MS.champion.hp
local WINGS = { "left wing", "center", "right wing" } -- Config.War.camps, left to right
local ITEMS = {
	{ name = "food", color = Color3.fromRGB(200, 150, 60) },
	{ name = "coin", color = Color3.fromRGB(250, 205, 40) },
	{ name = "scrap", color = Color3.fromRGB(140, 145, 155) },
}
local TELHI, SWARM = Config.Flags.ally, Config.Flags.enemy

local Missions = {}
Missions.HERO = HERO

local function flatDist2(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return dx * dx + dz * dz
end
Missions.flatDist2 = flatDist2

local function part(host, name: string, pos: Vector3, size: Vector3, color: Color3): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.Color, p.Material = size, color, Enum.Material.Neon
	p.Position = Vector3.new(pos.X, math.max(pos.Y, Surfaces.ground(pos.X, pos.Z)) + size.Y / 2, pos.Z)
	p.Parent = host.folder
	return p
end

-- A thin light pillar over a mission's site, seen from across the map.
local function beacon(host, pos: Vector3, color: Color3): BasePart
	local p = part(host, "MissionMarker", Vector3.new(pos.X, 0, pos.Z), Vector3.new(1.5, 80, 1.5), color)
	p.Transparency = 0.4
	return p
end

-- A red arrow over a bug, for MS.arrow seconds, fading out over the last 2.
local function arrow(host, bug)
	local p = part(host, "TargetArrow", Bugs.posOf(bug), Vector3.one, SWARM)
	p.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(56, 56)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = "▼"
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(235, 30, 30)
	t.TextStrokeTransparency = 0
	t.Parent = gui
	gui.Parent = p
	task.delay(MS.arrow - 2, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(2), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
	table.insert(host.arrows, { part = p, bug = bug, ends = os.clock() + MS.arrow })
end

-- A POI no other mission holds (any, if all are taken), held until release.
local function takePoi(host): number
	local free = {}
	for i in host.pois do
		if not host.used[i] then
			table.insert(free, i)
		end
	end
	local i = if #free > 0 then free[rng:NextInteger(1, #free)] else rng:NextInteger(1, #host.pois)
	host.used[i] = true
	return i
end

-- An open spot about `d` studs off a random POI, for an outpost.
local function siteNear(host, d: number): Vector3
	local at = host.pois[rng:NextInteger(1, #host.pois)].Position
	local a = rng:NextNumber(0, 2 * math.pi)
	local x, z = Nav.free(at.X + math.cos(a) * d, at.Z + math.sin(a) * d)
	return Vector3.new(x, 0, z)
end

local function ring(center: Vector3, k: number, n: number, r: number): Vector3
	local a = k / n * 2 * math.pi
	return center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end
Missions.ring = ring

local function living(list)
	local out = {}
	for _, b in list do
		if b.hp > 0 then
			table.insert(out, b)
		end
	end
	return out
end

-- Every living engineer at the site, and no one of `foes` within r: building.
local function canBuild(crew, site: Vector3, r: number, foes: { Vector3 }): boolean
	for _, b in crew do
		if flatDist2(Bugs.posOf(b), site) > r * r then
			return false
		end
	end
	for _, p in foes do
		if flatDist2(p, site) < r * r then
			return false
		end
	end
	return true
end

-- Where the Telhi heroes stand (players' and AI, not in the Proving Grounds).
function Missions.heroSpots(): { Vector3 }
	local out = {}
	for _, h in Bugs.heroes() do
		if h.mode ~= "ProvingGrounds" then
			table.insert(out, h.root.Position)
		end
	end
	return out
end

-- Where every living enemy hero stands, champions too.
local function enemyHeroSpots(host): { Vector3 }
	local out = {}
	for _, s in host.heroes or {} do
		if s.bug and s.bug.hp > 0 then
			table.insert(out, Bugs.posOf(s.bug))
		end
	end
	for _, c in host.champions do
		if c.hp > 0 then
			table.insert(out, Bugs.posOf(c))
		end
	end
	return out
end

local function outpostPart(host, site: Vector3, color: Color3)
	part(host, "Outpost", site, Vector3.new(14, 8, 14), color).Material = Enum.Material.WoodPlanks
end

local KINDS = {}

-- The cache lies on the ground until a hero walks over it, then rides over their head (welded) to the stash.
local function drop(cache, at: Vector3)
	local weld = cache.part:FindFirstChild("Carry")
	if weld then
		weld:Destroy()
	end
	cache.part.Anchored = true
	cache.part.CFrame = CFrame.new(at.X, Surfaces.ground(at.X, at.Z) + 1.5, at.Z)
	cache.carrier = nil
end

function KINDS.stash(host)
	local item = ITEMS[rng:NextInteger(1, #ITEMS)]
	local i = takePoi(host)
	local p = Instance.new("Part")
	p.Name = item.name .. "Stash"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(3, 3, 3)
	p.Color, p.Material = item.color, Enum.Material.Neon
	p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
	p.Parent = host.folder
	local cache = { part = p, carrier = nil, at = host.pois[i].Position }
	drop(cache, cache.at)
	local mark = beacon(host, p.Position, item.color)
	local pickup2 = MS.stash.pickup ^ 2
	return {
		text = function()
			return if cache.carrier then `Bring the {item.name} to the stash` else `Retrieve the {item.name} stash at the marked point`
		end,
		where = function()
			return p.Position
		end,
		step = function()
			mark.Position = Vector3.new(p.Position.X, Surfaces.ground(p.Position.X, p.Position.Z) + mark.Size.Y / 2, p.Position.Z)
			local heroes = Bugs.heroes() -- living heroes only
			if cache.carrier then
				for _, h in heroes do
					if h.owner == cache.carrier then
						cache.at = h.root.Position
						local stash = Bugs.stash :: any
						if flatDist2(h.root.Position, stash.pos) >= (stash.radius + MS.stash.pickup) ^ 2 then
							return nil
						end
						if item.name == "coin" then
							for _, plr in Players:GetPlayers() do
								if plr:GetAttribute("Mode") then
									Armory.give(plr, MS.stash.coin)
								end
							end
						end
						return "done"
					end
				end
				drop(cache, cache.at) -- the carrier fell (or left): it drops where they were last seen
			end
			for _, h in heroes do
				if h.mode ~= "ProvingGrounds" and flatDist2(h.root.Position, p.Position) < pickup2 then
					cache.carrier, cache.at = h.owner, h.root.Position
					p.Anchored = false
					p.CFrame = h.root.CFrame * CFrame.new(0, 5, 0)
					local weld = Instance.new("WeldConstraint")
					weld.Name = "Carry"
					weld.Part0, weld.Part1 = h.root, p
					weld.Parent = p
					break
				end
			end
			return nil
		end,
		cleanup = function()
			p:Destroy()
			mark:Destroy()
			host.used[i] = nil
		end,
	}
end

function KINDS.hold(host)
	local m = MS.hold
	local i = takePoi(host)
	local at = host.pois[i].Position
	local mark = beacon(host, at, TELHI)
	local held = 0
	return {
		text = function()
			return string.format("Hold the marked point (%d / %ds)", math.floor(held), m.time)
		end,
		where = function()
			return at
		end,
		-- A hero at the point and no Swarm bug there: the clock runs.
		step = function(dt)
			local r2 = m.radius * m.radius
			local hero = false
			for _, p in Missions.heroSpots() do
				hero = hero or flatDist2(p, at) < r2
			end
			if not hero then
				return nil
			end
			for _, b in Bugs.list do
				if b.faction == "Enemy" and b.hp > 0 and flatDist2(Vector3.new(b.x, 0, b.z), at) < r2 then
					return nil
				end
			end
			held += dt
			return if held >= m.time then "done" else nil
		end,
		cleanup = function()
			mark:Destroy()
			host.used[i] = nil
		end,
	}
end

function KINDS.outpost(host)
	local m = MS.outpost
	local site = siteNear(host, m.near)
	local mark = beacon(host, site, ENGINEER.flag)
	local stash = (Bugs.stash :: any)
	local crew = {}
	for k = 1, m.engineers do
		local at = ring(stash.pos, k, m.engineers, stash.radius + 14)
		local b = Bugs.spawn(ALLY, ENGINEER, at, nil, nil, at)
		b.exact, b.hold = true, true -- walk where sent, fight only what reaches them
		crew[k] = b
	end
	local sent, built = false, 0
	-- The first player at base to right-click the General's dais sends them off (every crew waiting, if several).
	local dais = workspace:FindFirstChild("GeneralPlatform")
	local detector = Instance.new("ClickDetector")
	detector.MaxActivationDistance = 40
	detector.Parent = dais
	local function send()
		sent = true
		detector:Destroy()
		for k, b in crew do
			b.rally = ring(site, k, #crew, 4)
		end
	end
	if dais then
		detector.RightMouseClick:Connect(function(plr)
			if not sent and plr:GetAttribute("Mode") then
				send()
			end
		end)
	else
		send() -- no General yet to ask: they set off at once
	end
	return {
		text = function()
			if not sent then
				return "Outpost: right-click the General at base to send the engineers"
			end
			return if built > 0
				then string.format("Outpost: building (%d / %ds)", math.floor(built), m.build)
				else "Outpost: escort the engineers to the marked site"
		end,
		where = function()
			return site -- the enemy heroes wait for the engineers there
		end,
		step = function(dt)
			local alive = living(crew)
			if #alive == 0 then
				return "failed"
			end
			if sent and canBuild(alive, site, m.radius, enemyHeroSpots(host)) then
				built += dt
				if built >= m.build then
					outpostPart(host, site, TELHI)
					return "done"
				end
			end
			return nil
		end,
		cleanup = function()
			mark:Destroy()
			detector:Destroy()
			for _, b in crew do
				b.hp = 0 -- done or not, the crew leaves the field
			end
		end,
	}
end

function KINDS.sabotage(host)
	local m = MS.sabotage
	local site = siteNear(host, m.near)
	local mark = beacon(host, site, SWARM)
	local camp = host.camps[rng:NextInteger(1, #host.camps)]
	local crew = {}
	for k = 1, m.engineers do
		local b = Bugs.spawn("Enemy", ENGINEER, ring(camp, k, m.engineers, 6))
		b.march, b.hold = ring(site, k, m.engineers, 4), true -- march: Swarm bugs otherwise head for the stash
		crew[k] = b
	end
	local built = 0
	return {
		text = function()
			return if built > 0
				then string.format("Sabotage: the enemy is building an outpost! Kill the engineers (%d / %ds)", math.floor(built), m.build)
				else "Sabotage: kill the enemy engineer platoon before it builds an outpost"
		end,
		where = function()
			local lead = living(crew)[1]
			return if lead then Bugs.posOf(lead) else site -- escorting the engineers
		end,
		step = function(dt)
			local alive = living(crew)
			if #alive == 0 then
				return "done"
			end
			if canBuild(alive, site, m.radius, Missions.heroSpots()) then
				built += dt
				if built >= m.build then
					outpostPart(host, site, SWARM)
					return "failed"
				end
			end
			return nil
		end,
		cleanup = function()
			mark:Destroy()
			for _, b in crew do
				b.hp = 0
			end
		end,
	}
end

function KINDS.assassinate(host)
	local m = MS.assassinate
	local w = rng:NextInteger(1, #host.camps)
	local camp = host.camps[w]
	local stash = (Bugs.stash :: any).pos
	local f = Vector3.new(stash.X - camp.X, 0, stash.Z - camp.Z).Unit
	local pos = camp + f * m.out
	local cmd = table.clone(Config.General)
	cmd.hp, cmd.speed = Config.War.commanderHp, Config.Field.generalSpeed
	local general = Bugs.spawn("Enemy", cmd, pos)
	-- Its guard: one wing that holds where it formed, and fights what comes.
	local army = Field.army("Enemy", general, f.X, f.Z, { { at = pos + f * 20, goal = pos + f * 20, files = 1 } })
	for _ = 1, m.guards do
		local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 15)
		Field.enlist(army, 1, Bugs.spawn("Enemy", Rules.pick(Sides.theirs.line, MS.tier, rng:NextNumber()), pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)))
	end
	arrow(host, general)
	local aura2 = m.aura * m.aura
	return {
		text = function()
			return `Assassinate the enemy {WINGS[w] or "wing"} general`
		end,
		where = function()
			return Bugs.posOf(general)
		end,
		step = function(dt)
			if general.hp <= 0 then
				return "done"
			end
			-- Morale: Swarm bugs near the general heal.
			local at = Bugs.posOf(general)
			for _, b in Bugs.list do
				if b.faction == "Enemy" and b.hp > 0 and b.hp < b.stats.hp and flatDist2(Vector3.new(b.x, 0, b.z), at) < aura2 then
					b.hp = math.min(b.stats.hp, b.hp + m.regen * dt)
				end
			end
			return nil
		end,
		cleanup = function()
			if general.hp > 0 then
				general.hp = 0 -- out of time: it leaves the field
			end
			Field.rout(army)
		end,
	}
end

function KINDS.champion(host)
	local camp = host.camps[rng:NextInteger(1, #host.camps)]
	local champ = Bugs.spawn("Enemy", CHAMPION, camp) -- marches on the stash like any loose Swarm bug
	table.insert(host.champions, champ)
	arrow(host, champ)
	return {
		text = function()
			return "Slay the enemy champion"
		end,
		where = function()
			return Bugs.posOf(champ)
		end,
		step = function()
			return if champ.hp <= 0 then "done" else nil
		end,
		cleanup = function()
			if champ.hp > 0 then
				champ.retreat = camp -- still an enemy hero to outpost engineers while it's on the field
			end
		end,
	}
end

Missions.KINDS = KINDS

-- Asserts a mode's kinds table only names missions that exist.
function Missions.check(kinds, where: string)
	for id in kinds do
		assert(KINDS[id], where .. " names a mission Missions.luau doesn't have: " .. id)
	end
end

function Missions.start(id: string, host)
	return KINDS[id](host)
end

-- Keeps the arrows over their bugs; drops expired ones and fallen champions. Every simulation tick.
function Missions.tick(host)
	local now = os.clock()
	for i = #host.arrows, 1, -1 do
		local a = host.arrows[i]
		if now >= a.ends or a.bug.hp <= 0 or not a.part.Parent then
			a.part:Destroy()
			table.remove(host.arrows, i)
		else
			a.part.Position = Bugs.posOf(a.bug)
		end
	end
	for i = #host.champions, 1, -1 do
		if host.champions[i].hp <= 0 then
			table.remove(host.champions, i)
		end
	end
end

return Missions
