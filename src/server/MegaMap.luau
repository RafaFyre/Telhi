-- Revelation's mega map in grey, empty (docs/revelation-plan.md, build order step 4). It hangs over the battlefield
-- and is entered by a Revelation (Revelation.luau) or from the Proving Grounds, whose heroes no battle counts. In chat there (Studio, or the game's creator in a live server):
--   /mega       makes the map and takes you to it
--   /mega hive  the same, but you arrive in the hold of a landed hiveliner
--   /mega fort  the same, but before a gate of the first Large fort
--   /mega huge  the same, before the great door of the Huge fort
--   /mega 2     front 2 (1 to 3) takes its live sector: the next goes live and the one after is made ready, and the hiveliners move up
--   /mega fire  the Medium, Large and Huge forts shell the empty ground round them for a minute, to see their guns; else they fire at what the other side has in
--               reach: troops, beasts, heroes of a Revelation, hiveliners, and forts it holds. A fort whose sector fell shoots for the attackers
-- The map camera (V) has a button there that drops an Elder Shellrazer from the nearest attacking hiveliner.
-- Hiveliners and drops are only times and places here (attributes on Configurations); Hiveliners.client.luau draws them.
--   /mega off   takes everyone back to the arena and removes the map
-- With chat off, on the Server tab: game.ServerScriptService:SetAttribute("Mega", "") or "2" or "off", for everyone in the arena.
-- The armies are the game's own soldiers (MegaArmy.luau), only there in a Revelation's assault; the clients are told how many are left, and the orders.
-- In an assault it's the ground the battle code stands on (MegaArmy.luau): Surfaces.sky, and Nav.wide with its cover, forts and landed hives.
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
local Orders = require(ReplicatedStorage.Shared.Orders)
local FortGuns = require(ReplicatedStorage.Shared.FortGuns)
local Rules = require(ReplicatedStorage.Shared.Rules)
local HeroBody = require(script.Parent.HeroBody)
local MegaArmy = require(script.Parent.MegaArmy)
local Nav = require(script.Parent.Nav)
local ProvingGrounds = require(script.Parent.ProvingGrounds)
require(script.Parent.Lifts)

local Y = 6000 -- its ground, over the battle
local SEED = 7
local SLICE = 0.002 -- seconds of building a frame, so a sector never stalls the server
local HOLD = 2 -- seconds a hero is held still on arriving
local COLORS = { -- a sector's ground
	waiting = Color3.fromRGB(92, 92, 94), ready = Color3.fromRGB(118, 118, 120),
	live = Color3.fromRGB(168, 168, 170), taken = Color3.fromRGB(104, 122, 146),
}

local MegaMap = { Y = Y, SEED = SEED }
function MegaMap.heroes(): { any } -- { side, hum, root, hero }: those a fort may shoot at. Rivals.luau fills it in
	return {}
end

local function inArena(plr: Player): boolean -- could be on this map
	local mode = plr:GetAttribute("Mode")
	return (mode == "ProvingGrounds" or mode == "Revelation") and plr.Character ~= nil
end

local map -- { model, layout, live, tiles, built }, by (front - 1) * 4 + sector; nil while there is none
local working = false
local remote = require(script.Parent.Remote)("MegaDrop") -- client: the spot; back: what became of it, to show
local shotsRemote = require(script.Parent.Remote)("HiveShots") -- the hives' shots, as HiveGuns.luau makes them
local fortRemote = require(script.Parent.Remote)("FortShots") -- the forts': whose, and its shots as FortGuns.luau makes them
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
			m.built[i], m.solid[i] = nil, nil
			MegaArmy.build(i, nil)
		else
			local folder = Instance.new("Model")
			folder.Name = ("Front %d sector %d"):format(front, sector)
			folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the map camera looks far from the hero
			folder.Parent = m.model
			local solid = {}
			for _, c in Layout.cover(m.layout, SEED, front, sector) do
				table.insert(solid, { cf = CFrame.new(c.x, 0, c.z) * CFrame.Angles(0, c.turn, 0), size = c.size })
				-- sunk a little, so none hangs over a slope
				part(folder, "Cover", c.size + Vector3.new(0, 20, 0), CFrame.new(c.x, Y + c.y + c.size.Y / 2 - 10, c.z) * CFrame.Angles(0, c.turn, 0), Color3.fromRGB(140, 140, 142))
				if not breathe() then return false end
			end
			m.built[i], m.solid[i] = folder, solid -- (solid: for those who walk round it, MegaArmy.build)
			MegaArmy.build(i, solid)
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

-- Something the armies answer to (March.event), as attributes on a Configuration; clients take the orders by number.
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
		e.t = t
		if e.kind == "order" and Orders.byId[e.order].strike then
			map.strikes[e.id] = e
		elseif e.kind == "end" then
			map.strikes[e.id] = nil
		end
		if e.share ~= 0 then -- (a strike sends nobody)
			local own = table.clone(e)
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

-- The hives that lie on the ground now.
local function landed(): { Vector3 }
	local out = {}
	for _, l in map.liners do
		local p = whereIs(l)
		if p.Y <= Layout.HULL.radius and p == l.config:GetAttribute("To") then
			table.insert(out, p)
		end
	end
	return out
end

-- Gives the armies the insides of the medium forts that stand: their creeps go in and out by the gates.
local function rooms()
	for _, f in map.forts do
		for _, b in f.solid and map.army and map.stood or {} do
			if math.abs(b.x - f.at.X) < 1 and math.abs(b.z - f.at.Z) < 1 then
				Nav.room(b, f.solid)
			end
		end
	end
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
	for i, solid in map.solid do
		local left = {}
		for _, b in solid do
			if ((b.cf.Position - spot) * Vector3.new(1, 0, 1)).Magnitude >= Layout.CRUSH + b.size.X / 2 then
				table.insert(left, b)
			end
		end
		if #left < #solid then
			map.solid[i] = left
			local stood = MegaArmy.build(i, left)
			if i == "forts" then
				map.stood = stood
				rooms()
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

-- Makes the parts of a Head (tools/build-fortress.py) gun i's, by where it stands. False if there's no gun there in the list.
local function mount(head: Instance, at: CFrame, mounts: { any }, guns: Instance): boolean
	local aim = head:FindFirstChild("Aim") :: BasePart
	for i, g in mounts do
		if (at * g.at - aim.Position).Magnitude < 1 then
			for _, p in head:GetChildren() do
				p.Name = (if p == aim or p.Name:match(" dome$") then "House" else "Guns") .. i
				p.Parent = guns
			end
			return true
		end
	end
	return false
end

-- The medium forts: the Onslaught's fortress (assets/models/fortress) in the middle of its perimeter walls (Models/Walls), its front to
-- the attackers. The walls are the version Config.Perimeter names, or one and the other by turns. About 2,200 parts each, so a piece a frame.
-- Their guns fire as the bigger ones' do (FortGuns.luau), once the fort stands.
-- shortcut: nothing in it can be knocked down (Structures.luau does that on battle maps).
local function mediumForts(m)
	local fortress = game:GetService("ServerStorage"):FindFirstChild("Fortress")
	local versions = ReplicatedStorage.Shared.Models.Walls["GlassView outskirts"]:GetChildren()
	table.sort(versions, function(a, b) return a.Name < b.Name end)
	local n = 0
	for nth, f in m.forts do
		if f.kind == "medium" then
			n += 1
			local at = f.at
			local walls = versions[1 + n % #versions]
			for _, v in versions do
				if v.Name == Config.Perimeter then
					walls = v
				end
			end
			if not fortress then
				warn("Telhi: no Fortress in ServerStorage: restart rojo serve, default.project.json has it now")
			end
			local guns, count, solid = Instance.new("Folder"), 0, {}
			guns.Name = "Guns"
			local mounts = FortGuns.FORTS[walls.Name].MOUNTS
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
							p.Color = if f.side == "attack" then Config.Flags.ally else Config.Flags.enemy -- as on their hiveliners
							table.insert(f.banners, p)
						end
					elseif fortress and p.Name == "Head" and mount(p, at, mounts, guns) then
						count += 1
					end
				end
				if piece == fortress then
					guns.Parent = copy
					copy.Name = "Fort medium " .. nth -- FortGuns.client.luau finds it by that
					copy:SetAttribute("At", at)
					copy:SetAttribute("Kind", walls.Name)
				end
				copy.Parent = m.model
				local own = Nav.boxesOf(copy:GetDescendants(), Y)
				table.move(own, 1, #own, #solid + 1, solid)
				if piece == fortress then
					f.solid = solid
					rooms()
					if count == #mounts then
						f.name, f.guns = copy.Name, walls.Name
						f.battery = FortGuns.new(walls.Name, at, math.random :: any, workspace:GetServerTimeNow())
					else
						warn(`Telhi: {count} of a medium fort's {#mounts} guns are where MediumGuns.luau has them, so they're silent: run tools/medium-guns.mjs`)
					end
				end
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

-- The Large forts and the Huge one (tools/export-large-fort.py): what's seen from outside always stands. What's solid, the rooms and what is in them, about 3,000
-- pieces (6,800 of the Huge one), only while a hero is near. Its front to the attackers, as the medium ones'. Until its meshes are uploaded there's no such model: a box, then.
-- Their guns fire (FortGuns.luau). shortcut: no wall of theirs can be knocked down.
local ROOMS, LEAVE = 1500, 2000 -- studs from its middle a hero has them come, and past which they go
local function largeFort(f): boolean
	local template = script.Parent:FindFirstChild(if f.kind == "huge" then "HugeFort" else "LargeFort")
	if not template then
		return false
	end
	local at = CFrame.new(f.x, Y, f.z) * CFrame.Angles(0, math.pi, 0)
	local copy = template.Outside:Clone()
	copy.Name = `Fort {f.kind} {#map.forts + 1}` -- FortGuns.client.luau finds it by that
	copy:PivotTo(at * template.Outside:GetPivot())
	local banners = {}
	for _, p in copy:GetDescendants() do
		if p.Name == "Banner" and p:IsA("BasePart") then
			p.Color = Config.Flags.enemy
			table.insert(banners, p)
		end
	end
	copy:SetAttribute("At", at)
	copy:SetAttribute("Kind", f.kind)
	copy.Parent = map.model
	table.insert(map.forts, { name = copy.Name, kind = f.kind, guns = f.kind, front = f.front, sector = f.sector, side = "defend", at = at, banners = banners, shells = {}, foes = {},
		battery = if copy:FindFirstChild("Guns") then FortGuns.new(f.kind, at, math.random :: any, workspace:GetServerTimeNow()) else nil })
	table.insert(map.large, { kind = f.kind, inside = template.Inside, at = at, model = copy, rooms = {}, near = false, busy = false })
	return true
end

-- Brings a Large fort's rooms, or takes them away, a piece of them a frame.
local function furnish(m, l)
	if l.busy then
		return -- it looks again before it ends
	end
	l.busy = true
	local inside = l.inside
	local count = #inside:GetChildren()
	local function step(): boolean
		for k = 1, count do -- the floors are in the first
			if (l.rooms[k] ~= nil) ~= l.near then
				if l.near then
					local piece = inside[tostring(k)]
					local copy = piece:Clone()
					copy:PivotTo(l.at * piece:GetPivot())
					copy.Parent = l.model
					l.rooms[k] = copy
				else
					l.rooms[k]:Destroy()
					l.rooms[k] = nil
				end
				return true
			end
		end
		return false
	end
	while map == m and step() do
		task.wait()
	end
	l.busy = false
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
	map = { model = model, layout = layout, live = { 1, 1, 1 }, tiles = {}, built = {}, solid = { forts = {} }, gates = {}, large = {},
		forts = {}, looked = 0, turn = 0, drill = 0, hull = {} } -- forts: with guns, or to shoot at once captured; hull: what's left of a dropped Shellrazer that was hit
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
		table.insert(map.solid.forts, { cf = CFrame.new(f.x, 0, f.z), size = size, fort = f.kind ~= "light" })
		if f.kind == "medium" then
			table.insert(map.forts, { kind = f.kind, front = f.front, sector = f.sector, side = "defend", shells = {}, foes = {}, banners = {},
				at = CFrame.new(f.x, Y, f.z) * CFrame.Angles(0, math.pi, 0) }) -- mediumForts gives it its guns
		end
		if f.kind == "medium" or (f.kind == "large" or f.kind == "huge") and largeFort(f) then
			continue -- mediumForts builds the medium ones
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

-- What the forts' guns could shoot at of each side, by FortGuns.FOES' kinds, as FortGuns.new takes them; and `hive` or `fort` if it is one.
local function targets(m, now: number, heroes)
	local out, army = {}, m.army -- the fighting can end while a fort still has this list
	for _, side in { "attack", "defend" } do
		out[side] = { troop = {}, beast = {}, hero = {}, hive = {}, fort = {}, air = if army then MegaArmy.fliers(side) else {} }
	end
	local function ground(x: number, z: number): Vector3
		return Vector3.new(x, Y + March.ground(army, x, z), z)
	end
	for _, b in if army then army.blocks else {} do -- the creeps and the war beasts
		if not b.dead and b.x and not (b.hides and b.there) then
			local dx = if b.beast then 0 else (math.random() - 0.5) * March.WIDE * 0.9 -- somewhere along its ranks
			table.insert(out[b.side][if b.beast then "beast" else "troop"], { p = ground(b.x + dx, b.z), key = b, at = function(): Vector3?
				return if b.dead then nil else ground(b.x + dx, b.z)
			end })
		end
	end
	for _, c in m.dropped do -- the Shellrazers from the hives, once they're down
		if now > c:GetAttribute("Start") + Layout.LAND then
			table.insert(out.attack.beast, { p = c:GetAttribute("Ground"), key = c, at = function() end })
		end
	end
	for _, h in heroes do
		local p = h.root.Position
		if not MegaMap.aboard(h.side, p) then -- (his hull shields him)
			table.insert(out[h.side].hero, { p = p, key = h.hum, at = function() end }) -- no lead on him: he can run from it
		end
	end
	for i, l in m.liners do
		table.insert(out[if i <= 5 then "attack" else "defend"].hive, { p = hullOf(l, now).Position, key = l, hive = true, at = function(t: number, from: Vector3)
			local hull = hullOf(l, t)
			local v = hull:PointToObjectSpace(from) -- on the side that faces the gun
			local a = math.atan2(v.Y, v.X) + (math.random() - 0.5) * 1.2
			local r = Layout.HULL.radius
			return hull * Vector3.new(math.cos(a) * r, math.sin(a) * r, (math.random() - 0.5) * Layout.HULL.length * 0.8)
		end })
	end
	for _, f in m.forts do
		local mounts = f.battery and FortGuns.FORTS[f.guns].MOUNTS
		table.insert(out[f.side].fort, { p = f.at.Position + Vector3.new(0, 60, 0), key = f, fort = f, at = function()
			return mounts and f.at * mounts[math.random(#mounts)].at -- one of its guns, to silence it
		end })
	end
	return out
end

local SPLASH = 350 -- studs round where a shell lands that a dropped Shellrazer feels it
-- A fort's shell lands: s as FortGuns.new made it, foe whom it was at, side whose it hurts.
local function land(m, f, s, foe, side: string, now: number, heroes)
	if foe.hive then
		return -- shortcut: no hull takes damage yet, from the hives' own guns either; that comes with sinking
	end
	local spot = s[2]
	local kind = FortGuns.KINDS[FortGuns.FORTS[f.guns].MOUNTS[s[1]].kind]
	if foe.air then
		MegaArmy.flak(side, spot, kind.size * FortGuns.HIT * 2, kind.hurt, kind.ap, kind.men, foe.swarm)
	elseif m.army then
		MegaArmy.blast(side, spot, kind.size * FortGuns.HIT, kind.hurt, kind.ap, kind.men * 3)
	end
	if side == "attack" and not foe.air then
		for i = #m.dropped, 1, -1 do
			local c = m.dropped[i]
			if now > c:GetAttribute("Start") + Layout.LAND and ((c:GetAttribute("Ground") - spot) * Vector3.new(1, 0, 1)).Magnitude < SPLASH then
				m.hull[c] = (m.hull[c] or MegaArmy.BEAST) - kind.men * 10
				if m.hull[c] <= 0 then
					c:SetAttribute("Fallen", true)
					table.remove(m.dropped, i)
					task.defer(c.Destroy, c)
				end
			end
		end
	end
	local reach = kind.size * FortGuns.HIT
	for _, h in heroes do
		local v = h.root.Position - spot
		if h.side == side and v.Magnitude < reach and not MegaMap.aboard(side, h.root.Position) then
			local rays = RaycastParams.new()
			rays.FilterType = Enum.RaycastFilterType.Include
			rays.FilterDescendantsInstances = { m.model }
			local up = Vector3.new(0, 4, 0)
			if not workspace:Raycast(spot + up, v, rays) then -- a wall between them takes it
				HeroBody.hurt(h.hum, Rules.damage(kind.hurt * (1 - 0.5 * v.Magnitude / reach), kind.ap, h.hero.lightArmor, h.hero.heavyArmor) * h.hero.toughness)
			end
		end
	end
	local other = foe.fort
	if other and other.battery then -- the gun it was aimed at falls silent
		local best, near = nil, 60
		for i, g in FortGuns.FORTS[other.guns].MOUNTS do
			local d = (other.at * g.at - spot).Magnitude
			if d < near then
				best, near = i, d
			end
		end
		if best then
			other.battery.out[best] = now + FortGuns.OUT
		end
	end
end

-- The forts' guns: the shells that land, and new shots at whatever the other side has in reach. A fort is the defenders' till its
-- sector falls, then the attackers'. Returns the shots of each fort that has any: { model's name, shots }.
local function fortFire(m, now: number): { any }
	local look = now - m.looked > 1
	if look then
		m.looked = now
		for _, f in m.forts do
			local side = if m.live[f.front] > f.sector then "attack" else "defend"
			if side ~= f.side then
				f.side = side
				for _, p in f.banners do
					p.Color = if side == "attack" then Config.Flags.ally else Config.Flags.enemy
				end
			end
		end
	end
	local heroes = MegaMap.heroes()
	if look then
		m.all = targets(m, now, heroes)
	end
	m.turn = m.turn % 5 + 1
	local volleys = {}
	for nth, f in m.forts do
		if not f.battery then
			continue
		end
		for i = #f.shells, 1, -1 do
			local e = f.shells[i]
			if now >= e.s[4] then
				table.remove(f.shells, i)
				land(m, f, e.s, e.foe, e.side, now, heroes)
			end
		end
		if m.all and nth % 5 + 1 == m.turn then -- a fifth of the forts look at a time, each once a second
			f.foes = {}
			local wide = Layout.FORTS[f.kind].X / 2 + 20
			for name, list in m.all[if f.side == "attack" then "defend" else "attack"] do
				local own, range = {}, (if FortGuns.FOES[name].far then FortGuns.LONG else FortGuns.KINDS.Heavy.range) + 500
				for _, foe in list do
					local v = foe.p - f.at.Position
					if v.Magnitude < range and math.max(math.abs(v.X), math.abs(v.Z)) > wide then -- not who's in it, or on its roofs
						table.insert(own, foe)
					end
				end
				f.foes[name] = own
			end
			if now < m.drill then
				for _ = 1, 60 do
					local a, d = math.random() * 2 * math.pi, 1300 + math.random() * 2500
					local x, z = f.at.X + math.sin(a) * d, f.at.Z + math.cos(a) * d
					table.insert(f.foes.troop, { p = Vector3.new(x, Y + Layout.height(m.layout, x, z), z), at = function() end })
				end
			end
		end
		local shots, whom = f.battery.step(now, f.foes)
		for i, s in shots do
			table.insert(f.shells, { s = s, foe = whom[i], side = if f.side == "attack" then "defend" else "attack" })
		end
		if #shots > 0 then
			table.insert(volleys, { f.name, shots })
		end
	end
	return volleys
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
			for _, volley in fortFire(map, workspace:GetServerTimeNow()) do
				for _, plr in Players:GetPlayers() do
					if inArena(plr) then
						fortRemote:FireClient(plr, volley[1], volley[2])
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
			for _, l in map.large do
				local far = math.huge
				for _, plr in Players:GetPlayers() do
					if inArena(plr) then
						far = math.min(far, (plr.Character:GetPivot().Position - l.at.Position).Magnitude)
					end
				end
				local near = far < (if l.near then LEAVE else ROOMS)
				if near ~= l.near then
					l.near = near
					task.spawn(furnish, map, l)
				end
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

-- The armies take the field. attack, defend: thousands of soldiers to each front (a tactic card's split). pvp: whether heroes can hurt each other.
function MegaMap.march(attack: { number }, defend: { number }, pvp: boolean)
	MegaMap.recall()
	local c = Instance.new("Configuration")
	c.Name = "March"
	map.march, map.events, map.strikes = c, 0, {}
	map.army = March.new(map.layout, map.live, { attack = attack, defend = defend })
	MegaArmy.open(map.army, Y, SEED, not pvp, landed())
	map.stood = nil
	for key, solid in map.solid do
		local stood = MegaArmy.build(key, solid)
		map.stood = if key == "forts" then stood else map.stood
	end
	rooms()
	c.Parent = map.model
end
task.spawn(function()
	while true do
		task.wait(1)
		if map and map.army then
			MegaArmy.land(landed())
			for _, id in MegaArmy.step(map.army, workspace:GetServerTimeNow(), map.strikes) do
				MegaMap.event({ kind = "ready", id = id })
			end
			for side, n in March.left(map.army) do
				map.march:SetAttribute(side .. "Left", Vector3.new(unpack(n)))
			end
		end
	end
end)
function MegaMap.recall()
	MegaArmy.close()
	if map and map.march then
		map.march:Destroy()
		map.march, map.army = nil, nil
	end
end

-- How many thousands stand where each order sent them (by its id), and by front, the divisions in their line: { side, x, men (thousands) }.
function MegaMap.troops(): ({ [number]: number }, { { any } })
	local arrived, standing = {}, {}
	for front = 1, Layout.FRONTS do
		standing[front] = {}
	end
	for _, b in if map.army then map.army.blocks else {} do
		if b.army and not b.dead then
			if b.order and b.there then
				arrived[b.order] = (arrived[b.order] or 0) + b.men / 1000
			elseif not b.order and (b.there or b.fights) then
				table.insert(standing[b.front], { side = b.side, x = b.x, men = b.men / 1000 })
			end
		end
	end
	return arrived, standing
end

-- The ground by the ramp of a side's landed hiveliner, at the end toward a front; nil while none is down there.
function MegaMap.foot(side: string, front: number): Vector3?
	local pick = if front == 2 then math.random(2) else math.min(front, 2) -- the middle front has one on either hand
	local post = map.liners[(if side == "attack" then 3 else 8) + pick].post
	if post.Y ~= Layout.HULL.radius then
		return nil
	end
	local x = post.X + (if front == pick then -1 else 1) * (Layout.HULL.length / 2 + Layout.RAMP + 100)
	return Vector3.new(x, Y + Layout.height(map.layout, x, post.Z), post.Z)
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

require(script.Parent.AirFight).aboard = function(side: string, p: Vector3): boolean
	return map ~= nil and MegaMap.aboard(side, p)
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
	if what == "fire" then
		if map then
			map.drill = workspace:GetServerTimeNow() + 60
		else
			warn("Telhi: /mega first")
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
		local fort = nil
		for _, l in map.large do
			if what == "fort" and l.kind == "large" or what == "huge" and l.kind == "huge" then
				fort = fort or l
			end
		end
		plr.Character:PivotTo(if what == "hive" then MegaMap.spawnCFrame("attack", 1, true)
			elseif fort then fort.at * (if what == "huge" then CFrame.new((i - 1) * 8, 8, -640) else CFrame.new(79 + (i - 1) * 8, 8, -330)) * CFrame.Angles(0, math.pi, 0)
			else CFrame.lookAt(at, at - Vector3.zAxis))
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
-- The top of whatever stands on the ground at x, z.
function MegaMap.top(x: number, z: number): Vector3
	local rays = RaycastParams.new()
	rays.FilterType = Enum.RaycastFilterType.Include
	rays.FilterDescendantsInstances = { map.model }
	local hit = workspace:Raycast(Vector3.new(x, Y + 1000, z), Vector3.new(0, -1100, 0), rays)
	return if hit then hit.Position else Vector3.new(x, Y + Layout.height(map.layout, x, z), z)
end

-- The middle of a side's hive nearest to p.
function MegaMap.hive(side: string, p: Vector3): Vector3
	local best, near = nil, math.huge
	for i = if side == "attack" then 1 else 6, if side == "attack" then 5 else 10 do
		local at = hullOf(map.liners[i]).Position
		local d = ((at - p) * Vector3.new(1, 0, 1)).Magnitude
		if d < near then
			best, near = at, d
		end
	end
	return best
end

-- Why a side's transport can't land at x, z (nil: it can).
function MegaMap.noLanding(side: string, x: number, z: number): string?
	local hulls = {}
	for _, l in map.liners do
		table.insert(hulls, l.post)
	end
	local front = math.clamp(math.floor((x + Layout.WIDTH / 2) / Layout.FRONT) + 1, 1, Layout.FRONTS)
	local sector = math.floor((Layout.DEPTH / 2 - z) / Layout.SECTOR) + 1
	if side == "defend" and sector < map.live[front] - 1 then
		return "That sector is lost, and nothing is left standing there."
	end
	return Layout.noDrop(map.layout, if side == "attack" then map.live else { 9, 9, 9 }, hulls, x, z)
end

-- landed: at the foot of his side's landed hive, by the ramp toward his front; near the points if none is down.
function MegaMap.spawnCFrame(side: string, front: number, aboard: boolean, landed: boolean?): CFrame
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
		local foot = if landed then MegaMap.foot(side, front) else nil
		if foot then
			x, z = foot.X + math.random(-60, 60), foot.Z + math.random(-200, 200)
		end
		at = MegaMap.top(x, z) + Vector3.new(0, 8, 0)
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
