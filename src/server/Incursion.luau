-- A Fungal Incursion's match (Shared/Incursion.luau has its tiers and the flight in). Director starts it as a battle of
-- its own type, "Incursion", on ground of its own (FungalGround.luau). Nests stand round the zone and keep the dead coming, each up
-- to its share of the tier's crowd; destroy them all to win. Lose when time runs out, or when the lives everyone shares are
-- spent and nobody is left standing. Heroes fight alone here: no creeps, no General, no shop.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Zone = require(ReplicatedStorage.Shared.Incursion)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Units = require(ReplicatedStorage.Shared.Units)
local Abilities = require(script.Parent.Abilities)
local Bugs = require(script.Parent.Bugs)
local Fx = require(script.Parent.Fx)
local HeroBody = require(script.Parent.HeroBody)
local Nav = require(script.Parent.Nav)
local Turtles = require(script.Parent.Turtles)
local remote = require(script.Parent.Remote)("Incursion")

local Incursion = {}

-- Set by Session.luau: puts a player's hero in the zone.
Incursion.spawn = function(_plr: Player) end

local STEP = 0.5 -- seconds between looks at the match
local GATHER = 2 -- seconds the first ready player waits for others, to share a vehicle
local LEAD = 1 -- seconds of black before a flight begins
local NOTICE = 220 -- studs: how near a hero must be for the dead to come for it
local FILL = 20 -- steps a nest takes to raise its whole share from nothing
local SPORES = Color3.fromRGB(206, 96, 70)
local LANDING = { radius = 34, damage = 200, ap = 6, heft = 40 } -- a legend landing from the bird (Abilities.crash)
local BLAST = Color3.fromRGB(255, 170, 70)

local rng = Random.new()
local match = nil :: any -- the running one
local ready: { [Player]: boolean } = {} -- its client can show a flight
remote.OnServerEvent:Connect(function(plr)
	ready[plr] = true
end)
Players.PlayerRemoving:Connect(function(plr)
	ready[plr] = nil
end)

local function inZone(present: { [Player]: boolean }?): { Player }
	local list = {}
	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("Mode") == "Incursion" then
			table.insert(list, plr)
			if present then present[plr] = true end
		end
	end
	return list
end

local function living(plr: Player): (BasePart?, Humanoid?)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return (char :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?, hum
	end
	return nil, nil
end

------------------------------------------------------------------ the ground

-- Level and clear for `wide` studs round (x, z).
local function open(x: number, z: number, wide: number): boolean
	local y = Surfaces.ground(x, z)
	for r = wide, 5, -10 do
		for a = 0, 7 do
			local px, pz = x + math.cos(a * math.pi / 4) * r, z + math.sin(a * math.pi / 4) * r
			if Nav.blocked(px, pz) or math.abs(Surfaces.ground(px, pz) - y) > 5 then
				return false
			end
		end
	end
	return true
end

local function onGround(x: number, z: number): Vector3
	return Vector3.new(x, Surfaces.ground(x, z), z)
end

-- The open ground nearest (x, z), for people to come down on.
local function clearing(x: number, z: number): Vector3
	for i = 0, 150 do
		local r, a = 12 * math.sqrt(i), i * 2.4
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		if open(px, pz, 45) then
			return onGround(px, pz)
		end
	end
	warn("Telhi: no clear ground for a Fungal Incursion's landing near", x, z)
	return onGround(Nav.free(x, z))
end

-- Stands m's nests where the entry can be walked to. Waits between tries: each search is out of the tick's budget.
local function layNests(m)
	local stats = table.clone(Units.byName["Fungal Nest"])
	stats.hp *= m.row.tough
	local turn = rng:NextNumber(0, 2 * math.pi)
	for i = 1, m.row.nests do
		local at = nil
		for try = 0, 11 do
			local x, z = Zone.nestAt(i, m.row.nests, m.radius, turn + try * 0.13)
			x, z = Nav.free(x, z)
			local reached = Nav.path(m.entry.X, m.entry.Z, x, z) ~= nil
			task.wait(0.1)
			if match ~= m then
				return
			end
			at = onGround(x, z)
			if reached then
				break
			elseif try == 11 then
				warn("Telhi: found no way on foot to a fungal nest at", at)
			end
		end
		local model = ReplicatedStorage.Shared.Models.Bugs["Fungal Nest"]:Clone()
		model:PivotTo(model:GetPivot() + at)
		model.PrimaryPart.CanCollide = true
		local gui = Instance.new("BillboardGui")
		gui.Size, gui.StudsOffsetWorldSpace = UDim2.fromOffset(110, 22), Vector3.new(0, 11, 0)
		gui.AlwaysOnTop, gui.LightInfluence = true, 0
		local label = Instance.new("TextLabel")
		label.Size, label.BackgroundTransparency = UDim2.fromScale(1, 1), 1
		label.Font, label.TextScaled = Enum.Font.BuilderSansExtraBold, true
		label.TextColor3, label.TextStrokeTransparency = SPORES, 0.4
		label.Text = "NEST"
		label.Parent = gui
		gui.Parent = model.PrimaryPart
		model.Parent = m.folder
		table.insert(m.nests, { at = at, bug = Bugs.spawn("Enemy", stats, at), model = model, label = label, zombies = {} })
	end
	m.laid = true
end

------------------------------------------------------------------ getting in

function Incursion.ready(): boolean
	return match ~= nil and match.laid == true
end

function Incursion.spawnCFrame(): CFrame
	local m = assert(match, "nobody spawns in an incursion that isn't running")
	local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 16)
	local x, z = Nav.free(m.entry.X + math.cos(a) * r, m.entry.Z + math.sin(a) * r)
	local at = onGround(x, z) + Vector3.new(0, HeroBody.ROOT_Y, 0)
	local into = if m.kind == "push" then Vector3.zAxis else -Vector3.zAxis -- (a vehicle flies toward -z)
	return CFrame.lookAt(at, at + into)
end

-- A hero that fell may come back: takes one of the lives. False when there are none (step brings them back if more come).
function Incursion.respawn(plr: Player): boolean
	if not match or match.over then
		return false
	elseif match.lives <= 0 then
		match.out[plr] = true
		return false
	end
	match.lives -= 1
	return true
end

-- Sends everyone in `list` in: a push just begins; a drop is a flight they share, SEATS to a vehicle, side by side.
local function deploy(m, list: { Player })
	for _, plr in list do
		m.sent[plr] = true
		m.lives += m.row.lives
	end
	m.ends = m.ends or workspace:GetServerTimeNow() + Zone.TIME
	if m.kind == "push" then
		return
	end
	local by, lanes = m.row.by, {}
	for n, plr in list do
		local lane, i = (n - 1) // Zone.SEATS + 1, (n - 1) % Zone.SEATS + 1
		if not lanes[lane] then
			-- 0, 60, -60, 120, ... studs to the side
			local x, z = m.entry.X + (if lane % 2 == 0 then 1 else -1) * (lane // 2) * 60, m.entry.Z
			lanes[lane] = { spot = onGround(x, z), riders = {} }
		end
		local spot = lanes[lane].spot
		local down = spot + Zone.landing(by, i)
		local land = onGround(Nav.free(down.X, down.Z))
		table.insert(lanes[lane].riders, { id = plr.UserId, land = land })

		local _, hum = living(plr)
		local char = plr.Character
		local shield = Instance.new("ForceField") -- nothing hurts you while you can't act
		shield.Visible = false
		shield.Parent = char
		if hum then
			hum:SetAttribute("Arriving", true) -- no fall damage (HeroBody.falls)
		end
		task.delay(LEAD + Zone.landAt(by, i) + 0.1, function()
			local root, alive = living(plr)
			if by == "bird" and match == m and root and alive and plr.Character == char then
				alive:SetAttribute("Diving", "sharp") -- what Abilities.crash asks for
				Abilities.crash(alive, root, LANDING, land)
				Fx.explode(land, LANDING.radius, BLAST)
			end
			task.wait(1.5)
			shield:Destroy()
			if hum then
				hum:SetAttribute("Arriving", nil)
			end
		end)
	end
	remote:FireAllClients(workspace:GetServerTimeNow() + LEAD, by, lanes) -- everyone sees them come
end

------------------------------------------------------------------ the match

local function raise(m, nest, share: number)
	local n = 0
	for i = #nest.zombies, 1, -1 do
		if nest.zombies[i].hp <= 0 then
			nest.zombies[i] = nest.zombies[#nest.zombies]
			nest.zombies[#nest.zombies] = nil
		else
			n += 1
		end
	end
	for _ = 1, math.min(math.ceil(share / FILL), share - n) do
		local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(8, 16)
		local x, z = Nav.free(nest.at.X + math.cos(a) * r, nest.at.Z + math.sin(a) * r)
		local b = Bugs.spawn("Enemy", Rules.pick(m.pool, m.tier, rng:NextNumber()), Vector3.new(x, 0, z))
		b.home = Vector3.new(x, 0, z)
		table.insert(nest.zombies, b)
		table.insert(m.dead, b)
	end
end

-- Each of the dead goes for the nearest hero in sight of it, or back to where it rose.
local function hunt(m, heroes: { Vector3 })
	for i = #m.dead, 1, -1 do
		local b = m.dead[i]
		if b.hp <= 0 then
			m.dead[i] = m.dead[#m.dead]
			m.dead[#m.dead] = nil
			continue
		end
		local best, d2 = b.home, NOTICE * NOTICE
		for _, p in heroes do
			local d = (p.X - b.x) ^ 2 + (p.Z - b.z) ^ 2
			if d < d2 then
				best, d2 = p, d
			end
		end
		b.march = best
	end
end

local function syncMap(m)
	local list = {}
	for _, nest in m.nests do
		if not nest.gone then
			table.insert(list, { text = "Destroy the nest", x = math.round(nest.at.X), z = math.round(nest.at.Z), ends = math.round(m.ends or workspace:GetServerTimeNow() + Zone.TIME) })
		end
	end
	ReplicatedStorage:SetAttribute("Missions", HttpService:JSONEncode(list))
end

local function step(m)
	m.present = m.present or {}
	table.clear(m.present)
	local players = inZone(m.present)
	for plr in m.sent do
		if not m.present[plr] then
			m.sent[plr] = nil -- left: it comes in again if they're back
		end
	end
	for plr in m.out do
		if not m.sent[plr] then
			m.out[plr] = nil
		elseif m.lives > 0 then -- someone new brought some
			m.out[plr] = nil
			m.lives -= 1
			Incursion.spawn(plr)
		end
	end
	local waiting, heroes = {}, {}
	local alive = false
	for _, plr in players do
		local root = living(plr)
		if not m.sent[plr] then
			if root and ready[plr] then
				table.insert(waiting, plr)
			end
		elseif root then
			alive = true
			if not (plr.Character :: Model):FindFirstChildOfClass("ForceField") then
				table.insert(heroes, root.Position)
			end
		end
	end
	if #waiting > 0 then
		m.gather = m.gather or os.clock() + GATHER
		if os.clock() >= m.gather then
			m.gather = nil
			deploy(m, waiting)
		end
	end
	if not m.ends then
		return
	end

	local left, changed = 0, false
	local quota = math.ceil(Zone.alive(m.tier, #players) / math.max(1, #m.nests))
	for _, nest in m.nests do
		if nest.gone then
			continue
		elseif nest.bug.hp <= 0 then
			nest.gone = true
			nest.model:Destroy()
			Fx.explode(nest.at + Vector3.new(0, 3, 0), 18, SPORES)
			changed = true
			continue
		end
		left += 1
		local percent = math.ceil(nest.bug.hp / nest.bug.stats.hp * 100)
		if nest.percent ~= percent then
			nest.percent = percent
			nest.label.Text = `NEST {percent}%`
		end
		raise(m, nest, quota)
	end
	if changed then syncMap(m) end
	hunt(m, heroes)

	-- Deployment can add previously waiting players during this step.
	if not alive and #waiting > 0 then
		for _, plr in waiting do
			if m.sent[plr] and living(plr) then alive = true break end
		end
	end
	local result = nil
	if left == 0 then
		result = "won"
	elseif workspace:GetServerTimeNow() >= m.ends then
		result = "time"
	elseif not alive and next(m.sent) and m.lives <= 0 then
		result = "fallen"
	end
	if result then
		m.over = true
		m.onEnd(result)
	end
end

function Incursion.status(): string
	local m = match
	if not m.ends then
		return `Fungal Incursion  |  Tier {m.tier}  |  Getting ready`
	end
	local left = 0
	for _, nest in m.nests do
		left += if nest.gone then 0 else 1
	end
	local t = math.max(0, math.ceil(m.ends - workspace:GetServerTimeNow()))
	return string.format("Fungal Incursion  |  Tier %d  |  Nests left %d / %d  |  Lives %d  |  %d:%02d", m.tier, left, #m.nests, m.lives, t // 60, t % 60)
end

function Incursion.running(): boolean
	return match ~= nil and not match.over
end

-- onEnd(result): "won", "time" (it ran out) or "fallen" (no lives left).
function Incursion.start(tier: number, kind: string, onEnd: (string) -> ())
	local half = math.abs(Turtles.edge(-1))
	local m = {
		tier = tier, kind = kind, row = Zone.TIERS[tier], onEnd = onEnd, lives = 0,
		radius = math.min(Zone.RADIUS, half * 0.6),
		nests = {}, dead = {}, sent = {}, out = {}, pool = {}, folder = Instance.new("Folder"),
	} :: any
	m.entry = if kind == "push" then clearing(0, -math.min(m.radius + 170, half - 70)) else clearing(0, 0)
	for _, z in Zone.ZOMBIES do
		local s = table.clone(Units.byName[z[1]])
		s.minWave, s.weight, s.rise = z[2], z[3], z[4]
		s.hp *= m.row.tough
		s.damage *= m.row.tough
		table.insert(m.pool, s)
	end
	m.folder.Name = "Incursion"
	m.folder.Parent = workspace
	match = m
	task.spawn(function()
		layNests(m)
		if match ~= m then
			return
		end
		syncMap(m)
		for _, plr in inZone() do -- here since the last match: back to the entry, whole
			Incursion.spawn(plr)
		end
		while match == m and not m.over do
			step(m)
			task.wait(STEP)
		end
	end)
end

function Incursion.stop()
	if match then
		match.folder:Destroy()
		match = nil
	end
end

return Incursion
