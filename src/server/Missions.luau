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
local Sides = require(ReplicatedStorage.Shared.Sides)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Units = require(ReplicatedStorage.Shared.Units)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Nav = require(script.Parent.Nav)
local Armory = require(script.Parent.Armory)
local Structures = require(script.Parent.Structures)

local MS = Config.Missions
local ALLY = Config.AllyFaction
local rng = Random.new()

local WINGS = { "left wing", "center", "right wing" } -- Config.War.camps, left to right
local ITEMS = {
	{ name = "food", color = Color3.fromRGB(200, 150, 60) },
	{ name = "coin", color = Color3.fromRGB(250, 205, 40) },
	{ name = "scrap", color = Color3.fromRGB(140, 145, 155) },
}
local CARGO = ReplicatedStorage.Shared.Models.Cargo -- military crates and fuel drums (tools/build-cargo.py)
local CARGO_KINDS = { "Crate", "Barrel" }
local DEPOTS = { "Pile1_3", "Pile1_5", "Pile1_8", "Stack1", "Pallet1" } -- what stands by a pickup, after its cargo's kind
local HEAD = 4.5 -- studs up a carried crate rides
local TELHI, SWARM = Config.Flags.ally, Config.Flags.enemy

local Missions = {}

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

-- A plot about `d` studs off a random POI, for an outpost.
local function siteNear(host, d: number): Vector3
	local at = host.pois[rng:NextInteger(1, #host.pois)].Position
	local a = rng:NextNumber(0, 2 * math.pi)
	local x, z = Structures.plot("outpost", Vector3.new(at.X + math.cos(a) * d, 0, at.Z + math.sin(a) * d))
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

-- One small crate or drum to carry, its parts welded to the first so that only that one moves: lift(ground) puts its foot there.
local function cargo(host, kind: string)
	local m = CARGO[kind .. "1"]:Clone()
	local core = m:FindFirstChild(if kind == "Crate" then "Core" else "Drum")
	local rest = core.CFrame -- its pivot is the origin
	m.Name = "FoodCrate"
	for _, p in m:GetChildren() do
		p.CanCollide, p.CanQuery = false, false
		if p ~= core then
			local w = Instance.new("WeldConstraint")
			w.Part0, w.Part1, w.Parent = core, p, p
			p.Anchored, p.Massless = false, true
		end
	end
	local function lift(at: Vector3)
		core.CFrame = CFrame.new(at) * rest
	end
	m.Parent = host.folder
	return m, lift
end

-- The rest of the supplies, by the pickup. shortcut: solid to players only; bugs walk through it. Give it a plot (Structures) if that shows.
local function depot(host, kind: string, x: number, z: number): Model
	local m = CARGO[kind .. DEPOTS[rng:NextInteger(1, #DEPOTS)]]:Clone()
	m:PivotTo(CFrame.new(x, Surfaces.ground(x, z), z) * CFrame.Angles(0, rng:NextNumber(0, 2 * math.pi), 0))
	m.Parent = host.folder
	return m
end

local AROUND = 31 -- studs from the site's middle the engineers work at: outside the walls they put up, and their foundation (Blueprints.luau)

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
	local item = ITEMS[1]
	local i=takePoi(host)
	local stash=Bugs.stash
	local site=host.pois[i].Position
	local kind=CARGO_KINDS[rng:NextInteger(1,#CARGO_KINDS)]
	local p,lift=cargo(host,kind)
	lift(Vector3.new(site.X,Surfaces.ground(site.X,site.Z),site.Z))
	local mark=beacon(host,site,item.color)
	local stats=table.clone(Sides.ours.hero)
	stats.priority=true -- attacking generals' nearby units deliberately intercept supply runners
	local f=Vector3.new(site.X-stash.pos.X,0,site.Z-stash.pos.Z).Unit
	local supplies=depot(host,kind,Nav.free(site.X+f.X*10,site.Z+f.Z*10)) -- behind the crate, off the way back
	local at=stash.pos+f*(stash.radius+16)
	local x,z=Nav.free(at.X,at.Z)
	at=Vector3.new(x,0,z)
	local runner=Bugs.spawn(ALLY,stats,at)
	runner.march,runner.hold=site,true
	local guard,picks={},{}
	for k=1,20 do
		local e=Sides.pick(picks,Sides.ours.line,3,rng:NextNumber())
		local b=Bugs.spawn(ALLY,e,ring(at,k,20,7))
		b.hold=true
		guard[k]=b
	end
	local carrier, carrying=false,false
	local returnAt=stash.pos+f*(stash.radius+6)
	local rx,rz=Nav.free(returnAt.X,returnAt.Z)
	returnAt=Vector3.new(rx,0,rz)
	local last=site
	return {
		text=function() return if carrying then "Escort the food convoy back to the fortress (+base health)" else "Food run: escort the hero to the marked food cache" end,
		where=function() return last end,
		step=function()
			if carrier==runner and runner.hp<=0 then carrier,carrying=nil,false end
			if carrier and carrier~=runner then
				local found=false
				for _,h in Bugs.heroes() do if h.owner==carrier then last=h.root.Position; found=true; break end end
				if not found then carrier,carrying=nil,false end
			elseif carrier==runner then last=Bugs.posOf(runner) end
			if not carrier then
				if runner.hp>0 and flatDist2(Bugs.posOf(runner),last)<(MS.stash.pickup+4)^2 then
					carrier,carrying=runner,true
					runner.march=returnAt
				else
					for _,h in Bugs.heroes() do
						if h.mode~="ProvingGrounds" and flatDist2(h.root.Position,last)<MS.stash.pickup^2 then carrier,carrying=h.owner,true; break end
					end
				end
			end
			if runner.hp>0 then runner.march=if carrying then returnAt else last end
			local escortAt=if runner.hp>0 and not carrying then Bugs.posOf(runner) else last
			for k,b in guard do if b.hp>0 then b.march=ring(escortAt,k,#guard,9) end end
			if carrying and (flatDist2(last,returnAt)<(MS.stash.pickup+10)^2 or flatDist2(last,stash.pos)<(stash.radius+MS.stash.pickup)^2) then return "done" end
			if not carrier then
				local enemies,friends=0,0
				for _,b in Bugs.list do
					if b.hp>0 and flatDist2(Bugs.posOf(b),last)<14^2 then
						if b.faction==ALLY then friends+=1 else enemies+=1 end
					end
				end
				if enemies>0 and friends==0 then return "failed" end
			end
			lift(Vector3.new(last.X,Surfaces.ground(last.X,last.Z)+(if carrying then HEAD else 0),last.Z))
			mark.Position=Vector3.new(last.X,Surfaces.ground(last.X,last.Z)+mark.Size.Y/2,last.Z)
			return nil
		end,
		cleanup=function()
			p:Destroy(); supplies:Destroy(); mark:Destroy(); host.used[i]=nil
			runner.hp=0
			for _,b in guard do b.hp=0 end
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
	local mark = beacon(host, site, Sides.ours.engineer.flag)
	local show = Structures.site(site, TELHI, host.folder)
	show(0)
	local stash = (Bugs.stash :: any)
	local crew = {}
	for k = 1, m.engineers do
		local at = ring(stash.pos, k, m.engineers, stash.radius + 14)
		local b = Bugs.spawn(ALLY, Sides.ours.engineer, at, nil, nil, at)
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
			b.rally = ring(site, k, #crew, AROUND)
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
				show(built / m.build)
				if built >= m.build then
					Structures.outpost(site)
					return "done"
				end
			end
			return nil
		end,
		cleanup = function()
			show(nil)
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
	local show = Structures.site(site, SWARM, host.folder)
	show(0)
	local camp = host.camps[rng:NextInteger(1, #host.camps)]
	local crew = {}
	for k = 1, m.engineers do
		local b = Bugs.spawn("Enemy", Sides.theirs.engineer, ring(camp, k, m.engineers, 6))
		b.march, b.hold = ring(site, k, m.engineers, AROUND), true -- march: Swarm bugs otherwise head for the stash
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
				show(built / m.build)
				if built >= m.build then
					Structures.outpost(site, true)
					return "failed"
				end
			end
			return nil
		end,
		cleanup = function()
			show(nil)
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
	local cmd = table.clone(Sides.theirs.general)
	cmd.hp, cmd.speed = Config.War.commanderHp, Config.Field.generalSpeed
	local general = Bugs.spawn("Enemy", cmd, pos)
	-- Its guard: one wing that holds where it formed, and fights what comes.
	local army = Field.army("Enemy", general, f.X, f.Z, { { at = pos + f * 20, goal = pos + f * 20, files = 1 } })
	for _ = 1, m.guards do
		local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 15)
		Field.enlist(army, 1, Bugs.spawn("Enemy", Sides.pick(army, Sides.theirs.line, MS.tier, rng:NextNumber()), pos + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)))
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
	local stats = table.clone(Sides.theirs.hero)
	stats.hp = MS.champion.hp
	local champ = Bugs.spawn("Enemy", stats, camp) -- marches on the stash like any loose Swarm bug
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

-- The attackers' miniboss marches on the stash.
function KINDS.miniboss(host)
	local camp = host.camps[rng:NextInteger(1, #host.camps)]
	local kinds = {}
	for _, unit in Sides.theirs.line do
		if table.find(unit.keywords, "Miniboss") then
			table.insert(kinds, unit)
		end
	end
	local boss = Bugs.spawn("Enemy", Units.altered(kinds[rng:NextInteger(1, #kinds)], { hp = MS.miniboss.hp }), camp)
	local name = boss.stats.name
	arrow(host, boss)
	return {
		text = function()
			return "Slay the miniboss: " .. name
		end,
		where = function()
			return Bugs.posOf(boss)
		end,
		step = function()
			return if boss.hp <= 0 then "done" else nil
		end,
		cleanup = function()
			if boss.hp > 0 then
				boss.retreat = camp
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
