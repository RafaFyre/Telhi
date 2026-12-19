-- The fortress, the towers and what players build round them.
-- The map's own: every Model directly in it named Fortress... is what the Telhi defend (Bugs.fort: the attackers go for
-- its walls as they do the stash, and both cost the same HP, Director.luau), and every Model named Tower... gets a
-- turret on top. A map with neither plays as before, round its stash.
-- Built: the armory's Base items with a `build` (Armory.luau), each on its own plot round the base. They're solid to
-- everything the map's clumps are (Nav, Surfaces, Routes), so bugs path round them, climb them and shoot from them.
-- They last the match.
-- shortcut: structures can't be destroyed, only the fortress's HP can run out; give each its own HP if Onslaught matches should
-- knock towers down (Surfaces, Nav and Routes can only take all of them away at once).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Blueprints = require(ReplicatedStorage.Shared.Blueprints)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Armory = require(script.Parent.Armory)
local Bugs = require(script.Parent.Bugs)
local Nav = require(script.Parent.Nav)
local Routes = require(script.Parent.Routes)

local T = Config.Turret
local ALLY = Config.AllyFaction
local STONE = Color3.fromRGB(125, 122, 118)
local GAP = 6 -- studs of open ground a plot needs round it
local SHIFT = 24 -- studs a plot may move to find that

local Structures = {}
Structures.creeps = 0 -- added to the General's share of each war turtle's troops (barracks; Main's takers)

local map: Instance
local folder = Instance.new("Folder")
folder.Name = "Structures"
folder.Parent = workspace
local turrets = {} -- { at (its muzzle, world), head, built }
local built = "" -- the Built list (Blueprints.apply)
local keep, routed = 0, 0 -- the map's own surfaces; those Routes has portals for

local function part(name: string, cf: CFrame, size: Vector3, color: Color3, solid: boolean, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Name, p.CFrame, p.Size, p.Color = name, cf, size, color
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, solid, solid, false
	p.Material = if solid then Enum.Material.Slate else Enum.Material.Metal
	p.Parent = parent
	return p
end

-- A turret on the highest roof at (x, z), which is then no place for a shooter block (Tactics.luau).
local function turret(x: number, z: number, isBuilt: boolean)
	local roof, _, _, y = Surfaces.below(x, 2000, z)
	if not roof then
		warn("Telhi: no roof for a turret at", x, z)
		return
	end
	roof.turret = true
	local m = Instance.new("Model")
	m.Name = "Turret"
	local metal, at = Color3.fromRGB(70, 74, 80), Vector3.new(x, y + 2.5, z)
	part("Mount", CFrame.new(x, y + 0.75, z), Vector3.new(3, 1.5, 3), metal, false, m)
	local head = Instance.new("Model")
	head.Name = "Head"
	head.PrimaryPart = part("Body", CFrame.new(at), Vector3.new(2.5, 2, 3), Config.Flags.ally, false, head)
	for _, side in { -0.6, 0.6 } do
		part("Barrel", CFrame.new(at + Vector3.new(side, 0, -3.5)), Vector3.new(0.5, 0.5, 4), metal, false, head)
	end
	head.Parent = m
	m.Parent = folder
	table.insert(turrets, { at = at, head = head, built = isBuilt })
end

-- Every turret with an enemy in range and a clear line fires at the nearest. A block counts as one point, its shots
-- going at any of its living members (numbers too, so turrets fight where no hero is).
local TRIES = 5 -- nearest enemies whose line is checked, per turret
local function fire()
	local foes = {}
	for _, k in Bugs.blocks do
		if k.faction ~= ALLY and #k.members > 0 then
			table.insert(foes, { x = k.cx, z = k.cz, block = k })
		end
	end
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction ~= ALLY and not b.block and not b.stats.static then
			table.insert(foes, { x = b.x, z = b.z, bug = b })
		end
	end
	for _, t in turrets do
		local near = {}
		for _, f in foes do
			local d2 = (f.x - t.at.X) ^ 2 + (f.z - t.at.Z) ^ 2
			if d2 < T.range * T.range then
				table.insert(near, { d2 = d2, foe = f })
			end
		end
		table.sort(near, function(a, b)
			return a.d2 < b.d2
		end)
		for i = 1, math.min(TRIES, #near) do
			local f = near[i].foe
			local target = f.bug or f.block.members[math.random(#f.block.members)]
			local aim = Bugs.posOf(target)
			if target.hp > 0 and Surfaces.clear(t.at, aim) then
				t.head:PivotTo(CFrame.lookAt(t.at, aim))
				Bugs.shoot(T, ALLY, t.at, aim, target, true)
				break
			end
		end
	end
end

-- Where a structure of `kind` goes: the open ground nearest `at`, within SHIFT.
local function plot(kind: string, at: Vector3): (number, number)
	local hx, hz = 0, 0
	for _, p in Blueprints.kinds[kind] do
		hx, hz = math.max(hx, p[2].X / 2 + GAP), math.max(hz, p[2].Z / 2 + GAP)
	end
	local function open(x: number, z: number): boolean
		for dx = -hx, hx, 3 do
			for dz = -hz, hz, 3 do
				if Nav.blocked(x + dx, z + dz) then
					return false
				end
			end
		end
		return true
	end
	local best, bx, bz = math.huge, at.X, at.Z
	for dx = -SHIFT, SHIFT, 4 do
		for dz = -SHIFT, SHIFT, 4 do
			local d = dx * dx + dz * dz
			if d < best and open(at.X + dx, at.Z + dz) then
				best, bx, bz = d, at.X + dx, at.Z + dz
			end
		end
	end
	if best == math.huge then
		warn("Telhi: no open ground for a", kind, "near", at) -- it stands there anyway: the player paid for it
	end
	return math.round(bx), math.round(bz)
end

-- The stash's field and the new structures' portals, over the next frames.
local function reroute()
	task.spawn(function()
		if Nav.refield() and #Surfaces.list > routed then
			Routes.build(routed + 1)
			routed = #Surfaces.list
		end
	end)
end

local function build(item)
	local kind = item.build
	local x, z = plot(kind, Bugs.home.pos + item.at)
	local y = math.round(Surfaces.frame(0, x, z, 0).Y)
	local boxes = Blueprints.boxes(kind, x, y, z)
	local m = Instance.new("Model")
	m.Name = item.name
	for _, b in boxes do
		local p = part("Part", b.cf, b.size, STONE, true, m)
		if kind == "outpost" then
			CollectionService:AddTag(p, "Outpost") -- the armory opens near it during a wave (Armory.canShop)
		end
	end
	m.Parent = folder
	Nav.add(boxes)
	built ..= ("%s:%d:%d:%d;"):format(kind, x, y, z)
	map:SetAttribute("Built", built)
	Blueprints.apply(built)
	for _, h in Bugs.heroes() do -- no one is left standing inside it (bugs walk out by themselves, Bugs.step)
		local p = h.root.Position
		if Nav.blocked(p.X, p.Z) and Surfaces.solidAt(p) then
			local fx, fz = Nav.free(p.X, p.Z)
			h.root.Parent:PivotTo(h.root.CFrame + Vector3.new(fx - p.X, 0, fz - p.Z))
		end
	end
	if kind == "tower" then
		turret(x, z, true)
	end
	Structures.creeps += item.creeps or 0
	reroute()
end

-- A new match: everything built comes down.
local function clear()
	if built == "" then
		return
	end
	for _, b in Bugs.list do
		if b.s > keep then
			Climb.off(b)
		end
	end
	for _, k in Bugs.blocks do
		k.route = nil
		if k.s > keep then
			k.s, k.u, k.v = 0, nil, nil
		end
		if k.ts and k.ts > keep then
			k.ts = nil
		end
	end
	Routes.trim(keep)
	routed = keep
	Nav.trim()
	built = ""
	map:SetAttribute("Built", built)
	Blueprints.apply(built)
	for i = #turrets, 1, -1 do
		if turrets[i].built then
			turrets[i].head.Parent:Destroy()
			table.remove(turrets, i)
		end
	end
	for _, m in folder:GetChildren() do
		if m.Name ~= "Turret" then
			m:Destroy()
		end
	end
	Structures.creeps = 0
	reroute()
end

-- After World.build and Bugs.stash.
function Structures.init(battleMap: Instance)
	map = battleMap
	keep, routed = #Surfaces.list, #Surfaces.list
	local boxes = {}
	for _, m in map:GetChildren() do
		if m:IsA("Model") and m.Name:match("^Fortress") then
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p.CanCollide then
					table.insert(boxes, { cf = p.CFrame, size = p.Size })
				end
			end
		elseif m:IsA("Model") and m.Name:match("^Tower") then
			local at = m:GetBoundingBox().Position
			turret(at.X, at.Z, false)
		end
	end
	local stash = Bugs.stash :: any
	Bugs.home = stash
	if #boxes > 0 then
		Bugs.setFort(boxes)
		-- The base: a circle round the fortress and the stash both. Guards stand round it, not inside the walls.
		local f, r = Bugs.fort, stash.radius
		local x0, x1 = math.min(f.x0, stash.pos.X - r), math.max(f.x1, stash.pos.X + r)
		local z0, z1 = math.min(f.z0, stash.pos.Z - r), math.max(f.z1, stash.pos.Z + r)
		Bugs.home = { pos = Vector3.new((x0 + x1) / 2, 0, (z0 + z1) / 2), radius = math.sqrt((x1 - x0) ^ 2 + (z1 - z0) ^ 2) / 2 }
	end
	print(("Telhi: %d turrets, %s"):format(#turrets, if Bugs.fort then "defending the fortress" else "no fortress: defending the stash"))
	Armory.onBuild, Armory.onReset = build, clear
	task.spawn(function()
		while true do
			task.wait(T.cooldown)
			fire()
		end
	end)
end

return Structures
