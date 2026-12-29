-- Revelation's mega map in grey, empty (docs/revelation-plan.md, build order step 4). It hangs over the battlefield
-- and is entered by a Revelation (Revelation.luau) or from the Proving Grounds, whose heroes no battle counts. In chat there (Studio, or the game's creator in a live server):
--   /mega       makes the map and takes you to it
--   /mega hive  the same, but you arrive in the hold of a landed hiveliner
--   /mega 2     front 2 (1 to 3) takes its live sector: the next goes live and the one after is made ready, and the hiveliners move up
-- The map camera (V) has a button there that drops an Elder Shellrazer from the nearest attacking hiveliner.
-- Hiveliners and drops are only times and places here (attributes on Configurations); Hiveliners.client.luau draws them.
--   /mega march [card] [card]  the armies set off, by the attackers' and the defenders' tactic card (their numbers in Council.CARDS; 1 if left out)
--   /mega off   takes everyone back to the arena and removes the map
-- With chat off, on the Server tab: game.ServerScriptService:SetAttribute("Mega", "") or "2" or "off", for everyone in the arena.
-- The armies too are only a card, a time and the orders (March.luau), drawn by HiveArmies.luau.
-- They fight by numbers (Fight.luau), once a second; the clients are told who has fallen and how strong each block is.
-- shortcut: it isn't in Nav or Surfaces, so no live creep can fight here; that comes with step 3 and 5.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TextChatService = game:GetService("TextChatService")

local Layout = require(ReplicatedStorage.Shared.MegaLayout)
local Config = require(ReplicatedStorage.Shared.Config)
local Council = require(ReplicatedStorage.Shared.Council)
local HiveGuns = require(ReplicatedStorage.Shared.HiveGuns)
local March = require(ReplicatedStorage.Shared.March)
local Fight = require(ReplicatedStorage.Shared.Fight)
local Orders = require(ReplicatedStorage.Shared.Orders)
local ProvingGrounds = require(script.Parent.ProvingGrounds)

local Y = 6000 -- its ground, over the battle
local SEED = 7
local SLICE = 0.002 -- seconds of building a frame, so a sector never stalls the server
local HOLD = 2 -- seconds a hero is held still on arriving
local COLORS = { -- a sector's ground
	waiting = Color3.fromRGB(92, 92, 94), ready = Color3.fromRGB(118, 118, 120),
	live = Color3.fromRGB(168, 168, 170), taken = Color3.fromRGB(104, 122, 146),
}

local MegaMap = { Y = Y, SEED = SEED }

local function inArena(plr: Player): boolean -- could be on this map
	local mode = plr:GetAttribute("Mode")
	return (mode == "ProvingGrounds" or mode == "Revelation") and plr.Character ~= nil
end

local map -- { model, layout, live, tiles, built }, by (front - 1) * 4 + sector; nil while there is none
local working = false
local remote = require(script.Parent.Remote)("MegaDrop") -- client: the spot; back: what became of it, to show
local shotsRemote = require(script.Parent.Remote)("HiveShots") -- the hives' shots, as HiveGuns.luau makes them
local SPEED, RUSH = 220, 600 -- studs a second a hiveliner flies, on the move and to a drop
local DROPPED = 6 -- Shellrazers standing at once; the oldest goes when another comes. shortcut: each is a full rig on every client

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name, p.Anchored = name, true
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = Enum.Material.Concrete
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function each(f: (number, number, number) -> ())
	for front = 1, Layout.FRONTS do
		for sector = 1, Layout.SECTORS do
			f(front, sector, (front - 1) * Layout.SECTORS + sector)
		end
	end
end

local function paint()
	each(function(front, sector, i)
		local live = map.live[front]
		local color = COLORS[if sector < live then "taken" elseif sector == live then "live" elseif map.built[i] then "ready" else "waiting"]
		for _, tile in map.tiles[i] do
			tile.Color = color
		end
	end)
end

-- Makes wanted sectors and clears the others, a slice a frame, until all are as they should be.
local function work()
	if working then
		return -- it looks at every sector again before it ends
	end
	working = true
	local m = map
	local from = os.clock()
	local longest = 0
	local function breathe()
		if os.clock() - from > SLICE then
			longest = math.max(longest, os.clock() - from)
			task.wait()
			from = os.clock()
		end
		return map == m
	end
	local function step(): boolean -- one sector; false when there's nothing left to do
		local todo
		each(function(front, sector, i)
			if not todo and Layout.wanted(m.live, front, sector) ~= (m.built[i] ~= nil) then
				todo = { front, sector, i }
			end
		end)
		if not todo then
			return false
		end
		local front, sector, i = unpack(todo)
		local t = os.clock()
		local made = m.built[i]
		if made then
			for _, p in made:GetChildren() do
				p:Destroy()
				if not breathe() then return false end
			end
			made:Destroy()
			m.built[i] = nil
		else
			local folder = Instance.new("Model")
			folder.Name = ("Front %d sector %d"):format(front, sector)
			folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the map camera looks far from the hero
			folder.Parent = m.model
			for _, c in Layout.cover(m.layout, SEED, front, sector) do
				-- sunk a little, so none hangs over a slope
				part(folder, "Cover", c.size + Vector3.new(0, 20, 0), CFrame.new(c.x, Y + c.y + c.size.Y / 2 - 10, c.z) * CFrame.Angles(0, c.turn, 0), Color3.fromRGB(140, 140, 142))
				if not breathe() then return false end
			end
			m.built[i] = folder
		end
		paint()
		print(("Telhi: mega map front %d sector %d %s, %.1f s, %.1f ms the longest at once"):format(front, sector, if made then "cleared" else "ready", os.clock() - t, longest * 1000))
		return true
	end
	local ok, err = pcall(function()
		while map == m and step() do end
	end)
	working = false
	if not ok then
		error(err)
	elseif map and map ~= m then
		work() -- removed and made anew meanwhile
	end
end

local function allowed(plr: Player): boolean
	return RunService:IsStudio() or plr.UserId == game.CreatorId
end
MegaMap.allowed = allowed

local function whereIs(l, t: number?): Vector3 -- t: when, in server time; now if not said
	local c = l.config
	return Layout.flight(c:GetAttribute("From"), c:GetAttribute("To"), ((t or workspace:GetServerTimeNow()) - c:GetAttribute("Start")) / c:GetAttribute("Time"))
end

local function hullOf(l, t: number?): CFrame -- the same with the way it lies
	local c = l.config
	return Layout.hull(c:GetAttribute("Attacks"), c:GetAttribute("From"), c:GetAttribute("To"), ((t or workspace:GetServerTimeNow()) - c:GetAttribute("Start")) / c:GetAttribute("Time")) + Vector3.new(0, Y, 0)
end

-- Sends a hiveliner to `to`; returns when it gets there, in server time.
local function fly(l, to: Vector3, speed: number): number
	local from, now = whereIs(l), workspace:GetServerTimeNow()
	local time = math.max(6, (to - from).Magnitude / speed)
	l.config:SetAttribute("From", from)
	l.config:SetAttribute("To", to)
	l.config:SetAttribute("Start", now)
	l.config:SetAttribute("Time", time)
	return now + time
end

-- Something the armies answer to (March.event), as attributes on a Configuration; clients take them by number.
function MegaMap.event(e: { [string]: any })
	if map and map.march then
		map.events += 1
		local c = Instance.new("Configuration")
		c.Name = tostring(map.events)
		for k, v in e do
			c:SetAttribute(k, v)
		end
		local t = workspace:GetServerTimeNow()
		c:SetAttribute("t", t)
		c.Parent = map.march
		if e.kind == "order" and Orders.byId[e.order].strike then
			map.strikes[e.id] = e
		elseif e.kind == "end" then
			map.strikes[e.id] = nil
		end
		if e.share ~= 0 then -- (a strike sends nobody)
			local own = table.clone(e)
			own.t = t
			own.live = if e.live then { e.live.X, e.live.Y, e.live.Z } else nil
			March.event(map.army, own)
		end
	end
end

-- Every hiveliner to its place with the fronts as they are; one busy with a drop goes there when it's done.
local function moveUp()
	local long = 0
	for i, post in Layout.posts(map.live) do
		local l = map.liners[i]
		if l.post ~= post then
			l.post = post
			if not l.busy then
				local lands = fly(l, post, SPEED) - workspace:GetServerTimeNow()
				if post.Y == Layout.HULL.radius then
					long = math.max(long, lands)
				end
			end
		end
	end
	MegaMap.event({ kind = "push", live = Vector3.new(unpack(map.live)), delay = long })
end

-- Flattens the cover and the small forts where one lands.
local function crush(spot: Vector3)
	local groups = { map.model }
	for _, folder in map.built do
		table.insert(groups, folder)
	end
	for _, group in groups do
		for _, p in group:GetChildren() do
			if (p.Name == "Cover" or p.Name == "Fort light") and ((p.Position - spot) * Vector3.new(1, 0, 1)).Magnitude < Layout.CRUSH + p.Size.X / 2 then
				p:Destroy()
			end
		end
	end
end

local function drop(plr: Player, x: number, z: number)
	local m = map
	local hulls = {}
	for _, l in m.liners do
		table.insert(hulls, l.post) -- where it's going, if it's on its way down
		table.insert(hulls, whereIs(l))
	end
	local no = Layout.noDrop(m.layout, m.live, hulls, x, z)
	if no then
		remote:FireClient(plr, no)
		return
	end
	local best, far = nil, math.huge
	for i = 1, 3 do -- the attackers' in the air
		local l = m.liners[i]
		local p = whereIs(l)
		local d = math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2)
		if not l.busy and d < far then
			best, far = l, d
		end
	end
	if not best then
		remote:FireClient(plr, "All three hiveliners are busy dropping.")
		return
	end
	best.busy = true
	local ground = Vector3.new(x, Y + Layout.height(m.layout, x, z), z)
	-- shortcut: two drops side by side can fly their hiveliners through each other; keep them apart when captains fly them
	local over = Vector3.new(x, best.post.Y, z)
	local start = fly(best, over, RUSH)
	best.config:SetAttribute("Drop", start)
	local c = Instance.new("Configuration")
	c.Name = "Shellrazer"
	c:SetAttribute("Ground", ground)
	c:SetAttribute("Hull", over + Vector3.new(0, Y, 0))
	c:SetAttribute("Start", start)
	c.Parent = m.drops
	table.insert(m.dropped, c)
	if #m.dropped > DROPPED then
		table.remove(m.dropped, 1):Destroy()
	end
	remote:FireClient(plr, ("Shellrazer away in %d seconds."):format(math.ceil(start + Layout.RELEASE - workspace:GetServerTimeNow())))
	task.delay(start + Layout.LAND - workspace:GetServerTimeNow(), function()
		if map == m then
			crush(ground)
		end
	end)
	task.delay(start + Layout.RELEASE + Layout.DROP.open + Layout.DROP.doors - workspace:GetServerTimeNow(), function()
		if map == m then
			best.busy = false
			fly(best, best.post, SPEED)
		end
	end)
end

remote.OnServerEvent:Connect(function(plr, spot)
	if map and allowed(plr) and inArena(plr) and typeof(spot) == "Vector3" and spot == spot then
		drop(plr, spot.X, spot.Z)
	end
end)

local DOOR = 60 -- studs from a gate of a medium fort's walls that a hero opens it, as in Structures.luau

-- The medium forts: the Onslaught's fortress (assets/models/fortress) in the middle of its perimeter walls (Models/Walls), its front to
-- the attackers. The walls are the version Config.Perimeter names, or one and the other by turns. About 2,200 parts each, so a piece a frame.
-- shortcut: scenery, as the rest here: its guns don't shoot and nothing in it can be knocked down (Structures.luau does that on battle maps).
local function mediumForts(m)
	local fortress = game:GetService("ServerStorage"):FindFirstChild("Fortress")
	local versions = ReplicatedStorage.Shared.Models.Walls["GlassView outskirts"]:GetChildren()
	table.sort(versions, function(a, b) return a.Name < b.Name end)
	local n = 0
	for _, f in m.layout.forts do
		if f.kind == "medium" then
			n += 1
			local at = CFrame.new(f.x, Y, f.z) * CFrame.Angles(0, math.pi, 0)
			local walls = versions[1 + n % #versions]
			for _, v in versions do
				if v.Name == Config.Perimeter then
					walls = v
				end
			end
			if not fortress then
				warn("Telhi: no Fortress in ServerStorage: restart rojo serve, default.project.json has it now")
			end
			for _, piece in { walls, fortress } do
				task.wait()
				if map ~= m then
					return
				end
				local copy = piece:Clone()
				local middle = CFrame.identity
				if piece == walls then
					local cf = piece:GetBoundingBox()
					middle = CFrame.new(-cf.X, 0, -cf.Z) -- saved where they stand on GlassView
				end
				copy:PivotTo(at * middle * piece:GetPivot())
				copy.Name = "Fort medium"
				for _, p in copy:GetDescendants() do
					if p:IsA("BasePart") then
						p.Anchored = true
						if p.Name == "Banner" then
							p.Color = Config.Flags.enemy -- the defenders', as on their hiveliners
						end
					end
				end
				copy.Parent = m.model
				if piece == walls then
					for _, g in copy:GetChildren() do
						if g.Name:match("gate") then
							table.insert(m.gates, { model = g, at = g:GetBoundingBox().Position })
						end
					end
				end
			end
		end
	end
end

local function make()
	local layout = Layout.new(SEED)
	local model = Instance.new("Model")
	model.Name = "MegaMap"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model:SetAttribute("Ground", Y) -- MapCamera.client.luau reads these
	model:SetAttribute("Seed", SEED)
	model:SetAttribute("BattleWidth", Layout.WIDTH)
	model:SetAttribute("BattleDepth", Layout.DEPTH)
	map = { model = model, layout = layout, live = { 1, 1, 1 }, tiles = {}, built = {}, gates = {} }
	each(function(front, sector, i)
		local x, z = Layout.middle(front, sector)
		local w, d = Layout.FRONT / 10, Layout.SECTOR / 8 -- a part is at most 2048
		map.tiles[i] = {}
		for ix = -4.5, 4.5 do
			for iz = -3.5, 3.5 do
				table.insert(map.tiles[i], part(model, "Ground", Vector3.new(w, 20, d), CFrame.new(x + ix * w, Y - 10, z + iz * d), COLORS.waiting))
			end
		end
	end)
	for _, h in layout.hills do
		part(model, "Hill", Vector3.one * 2 * Layout.HILL_R, CFrame.new(h.x, Y + h.h - Layout.HILL_R, h.z), Color3.fromRGB(128, 128, 126)).Shape = Enum.PartType.Ball
	end
	for _, f in layout.forts do
		local size = Layout.FORTS[f.kind]
		if f.kind == "medium" then
			continue -- mediumForts builds it
		end
		part(model, "Fort " .. f.kind, size, CFrame.new(f.x, Y + size.Y / 2, f.z), Color3.fromRGB(206, 206, 204))
	end
	paint()
	map.liners, map.dropped, map.drops = {}, {}, Instance.new("Folder")
	map.drops.Name = "Drops"
	map.drops.Parent = model
	local fleet = Instance.new("Folder")
	fleet.Name = "Fleet"
	for i, post in Layout.posts(map.live) do
		local c = Instance.new("Configuration")
		c.Name = "Hiveliner " .. i
		c:SetAttribute("Attacks", i <= 5)
		c:SetAttribute("From", post)
		c:SetAttribute("To", post)
		c:SetAttribute("Start", 0)
		c:SetAttribute("Time", 1)
		c.Parent = fleet
		map.liners[i] = { config = c, post = post, busy = false }
	end
	fleet.Parent = model
	local hulls = {}
	for i, l in map.liners do
		hulls[i] = { attacks = i <= 5, cf = function(t: number): CFrame
			return hullOf(l, t)
		end }
	end
	map.guns = HiveGuns.new(hulls, math.random :: any, function(x: number, z: number): number?
		return if math.abs(x) < Layout.WIDTH / 2 and math.abs(z) < Layout.DEPTH / 2 then Y + Layout.height(layout, x, z) else nil
	end, workspace:GetServerTimeNow())
	model.Parent = workspace
	task.spawn(mediumForts, map)
end

-- The hives fight for as long as someone in the arena could watch.
task.spawn(function()
	while true do
		task.wait(0.2)
		if map then
			local shots = map.guns(workspace:GetServerTimeNow())
			if #shots > 0 then
				for _, plr in Players:GetPlayers() do
					if inArena(plr) then
						shotsRemote:FireClient(plr, shots)
					end
				end
			end
			for _, g in map.gates do
				local open = false
				for _, plr in Players:GetPlayers() do
					open = open or inArena(plr) and (plr.Character:GetPivot().Position - g.at).Magnitude < DOOR
				end
				g.model:SetAttribute("Open", open)
			end
		end
	end
end)

local function ensure()
	if not map then
		local t = os.clock()
		make()
		print(("Telhi: mega map %d x %d studs, %.0f ms"):format(Layout.WIDTH, Layout.DEPTH, (os.clock() - t) * 1000))
	end
end

-- Holds a hero still on arriving, until the ground has reached the player, who'd fall through it.
function MegaMap.hold(plr: Player)
	local root = (plr.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	task.delay(HOLD, function()
		if root:IsDescendantOf(workspace) then
			root.Anchored = false
			root:SetNetworkOwner(plr)
		end
	end)
end

-- The armies set off. attack, defend: thousands of soldiers to each front (a tactic card's split).
function MegaMap.march(attack: { number }, defend: { number })
	MegaMap.recall()
	local c = Instance.new("Configuration")
	c.Name = "March"
	c:SetAttribute("attack", Vector3.new(unpack(attack)))
	c:SetAttribute("defend", Vector3.new(unpack(defend)))
	c:SetAttribute("live", Vector3.new(unpack(map.live)))
	c:SetAttribute("start", workspace:GetServerTimeNow() + 2)
	map.march, map.events, map.strikes = c, 0, {}
	map.army = March.new(map.layout, map.live, { attack = attack, defend = defend }, c:GetAttribute("start")) -- the server's own
	Fight.muster(map.army, math.random)
	c.Parent = map.model
end
task.spawn(function()
	local last = workspace:GetServerTimeNow()
	while true do
		task.wait(1)
		local now = workspace:GetServerTimeNow()
		local dt = math.min(now - last, 3)
		last = now
		if map and map.army then
			local dead, seen = Fight.step(map.army, now, dt, map.strikes)
			if #dead + #seen > 0 then
				MegaMap.event({ kind = "fight", dead = table.concat(dead, ","), seen = table.concat(seen, ",") })
			end
			for _, front in Fight.quiet(map.army, now) do
				MegaMap.event({ kind = "push", live = Vector3.new(unpack(map.live)), delay = 0, front = front })
			end
			local left = Fight.left(map.army)
			for side, n in left do
				map.march:SetAttribute(side .. "Left", Vector3.new(unpack(n)))
			end
			map.march:SetAttribute("men", Fight.write(map.army))
		end
	end
end)
function MegaMap.recall()
	if map and map.march then
		map.march:Destroy()
		map.march, map.army = nil, nil
	end
end

-- How many blocks stand where each order sent them (by its id), and by front, the blocks that stand in their line: { side, x }.
function MegaMap.troops(): ({ [number]: number }, { { any } })
	local arrived, standing, now = {}, {}, workspace:GetServerTimeNow()
	for front = 1, Layout.FRONTS do
		standing[front] = {}
	end
	for _, b in if map.army then map.army.blocks else {} do
		if not b.beast and not b.dead then
			local x, _, still = March.place(b, now)
			if still and b.order then
				arrived[b.order] = (arrived[b.order] or 0) + 1
			elseif still then
				table.insert(standing[b.front], { side = b.side, x = x })
			end
		end
	end
	return arrived, standing
end

-- Is a hero standing in one of his side's landed hiveliners?
function MegaMap.aboard(side: string, p: Vector3): boolean
	for i = if side == "attack" then 4 else 9, if side == "attack" then 5 else 10 do
		local q = hullOf(map.liners[i]):PointToObjectSpace(p)
		if math.abs(q.Z) < Layout.HULL.length / 2 and q.X * q.X + q.Y * q.Y < Layout.HULL.radius ^ 2 then
			return true
		end
	end
	return false
end

-- A front takes its live sector. False if it can't yet: it's ahead of the others, or its next sector is still being made ready.
function MegaMap.canTake(front: number): boolean
	local next = map.live[front] + 1
	return Layout.mayTake(map.live, front) and (next > Layout.SECTORS or map.built[(front - 1) * Layout.SECTORS + next] ~= nil)
end
function MegaMap.take(front: number)
	map.live[front] += 1
	paint()
	moveUp()
	task.spawn(work)
end
function MegaMap.layout()
	return map.layout
end
function MegaMap.folder(name: string): Folder -- in the map, made when first asked for
	local f = map.model:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = map.model
	end
	return f
end

local function run(who: { Player }, what: string)
	if what == "off" then
		if MegaMap.held then
			warn("Telhi: a Revelation is being fought on the mega map")
		elseif map then
			local model = map.model
			map = nil
			for _, plr in Players:GetPlayers() do
				if inArena(plr) and plr.Character:GetPivot().Y > Y - 500 then
					plr.Character:PivotTo(ProvingGrounds.spawnCFrame(plr))
				end
			end
			model:Destroy()
		end
		return
	end
	if what:match("^march") then
		local a, b = what:match("(%d+)%D*(%d*)")
		local ours, theirs = Council.CARDS[tonumber(a) or 1], Council.CARDS[tonumber(b) or 1]
		if not map or MegaMap.held or not (ours and theirs) then
			warn("Telhi: /mega first, then /mega march [card 1 to 12] [card 1 to 12]; not in a Revelation")
		else
			MegaMap.march(ours.split, theirs.split)
		end
		return
	end
	local front = tonumber(what)
	if front then
		if not map or not map.live[front] then
			warn("Telhi: /mega first, then /mega 1, 2 or 3 to push a front")
		elseif not Layout.mayTake(map.live, front) then
			warn(("Telhi: front %d can't take a sector now: it's done or a sector ahead of the others (live: %s)"):format(front, table.concat(map.live, ", ")))
		elseif map.live[front] < Layout.SECTORS and not map.built[(front - 1) * Layout.SECTORS + map.live[front] + 1] then
			warn("Telhi: front", front, "is still being made ready")
		else
			MegaMap.take(front)
		end
		return
	end
	if #who == 0 then
		warn("Telhi: the mega map is entered from the Proving Grounds: go there, then /mega")
		return
	end
	ensure()
	local x, z = 0, Layout.DEPTH / 2 - 200 -- the attackers' edge, looking at the capital
	for i, plr in who do
		local at = Vector3.new(x + (i - 1) * 8, Y + Layout.height(map.layout, x, z) + 8, z)
		plr.Character:PivotTo(if what == "hive" then MegaMap.spawnCFrame("attack", 1, true) else CFrame.lookAt(at, at - Vector3.zAxis))
		MegaMap.hold(plr)
	end
	work()
end

-- For Revelation.luau: the map up for a match, and down again after it.
function MegaMap.open()
	ensure()
	MegaMap.held = true
	work()
end
function MegaMap.close()
	MegaMap.held = false
	run({}, "off")
end
function MegaMap.live(): { number }
	return map.live
end

local NEAR = 450 -- studs from the capture points a hero joins the fight, on his side of them
-- Where a hero joins an assault: short of the capture points of the front's live sector, or in the hold of a landed hiveliner, facing an open end.
function MegaMap.spawnCFrame(side: string, front: number, aboard: boolean): CFrame
	local toward = if side == "attack" then -1 else 1 -- along z, to the enemy
	local at
	if aboard then
		local liners = if side == "attack" then { 4, 5 } else { 9, 10 }
		local hull = hullOf(map.liners[liners[math.random(2)]])
		local out = if math.random(2) == 1 then 1 else -1
		local spot = Vector3.new(math.random(-40, 40), 38 - Layout.HULL.radius, out * 675) -- past its floor doors, on its floor
		return CFrame.lookAt(hull * spot, hull * (spot + Vector3.new(0, 0, out)))
	else
		local middle = Layout.points(map.layout, front, math.min(map.live[front], Layout.SECTORS))[2]
		local x, z = middle.X + math.random(-100, 100), middle.Z - toward * NEAR
		local rays = RaycastParams.new()
		rays.FilterType = Enum.RaycastFilterType.Include
		rays.FilterDescendantsInstances = { map.model }
		local hit = workspace:Raycast(Vector3.new(x, Y + 1000, z), Vector3.new(0, -1100, 0), rays) -- on top of any cover there
		at = Vector3.new(x, (if hit then hit.Position.Y else Y) + 8, z)
	end
	return CFrame.lookAt(at, at + Vector3.new(0, 0, toward))
end

local cmd = Instance.new("TextChatCommand")
cmd.Name = "MegaCommand"
cmd.PrimaryAlias = "/mega"
cmd.Parent = TextChatService
cmd.Triggered:Connect(function(source: TextSource, text: string)
	local plr = Players:GetPlayerByUserId(source.UserId)
	if plr and allowed(plr) then
		run(if inArena(plr) then { plr } else {}, text:match("^%S+%s+(.-)%s*$") or "")
	end
end)

ServerScriptService:GetAttributeChangedSignal("Mega"):Connect(function()
	local what = ServerScriptService:GetAttribute("Mega")
	if what ~= nil then
		ServerScriptService:SetAttribute("Mega", nil)
		local who = {}
		for _, plr in Players:GetPlayers() do
			if inArena(plr) then
				table.insert(who, plr)
			end
		end
		run(who, tostring(what))
	end
end)

return MegaMap
