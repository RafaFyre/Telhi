-- The fortress, the towers and what players build round them.
-- The map's own: every Model directly in it named Fortress... is what the Telhi defend (Bugs.fort: the attackers go for
-- its walls as they do the stash, and both cost the same HP, Director.luau), and every Model named Tower... gets a
-- turret on top. Models named Perimeter... are walls round it all (World.luau, tools/place-walls.mjs): not the fortress's, so no one bites them,
-- and the General's shooters man them (Tactics.luau). A map with neither plays as before, round its stash.
-- Built: the armory's Base items with a `build` (Armory.luau), each on its own plot round the base. They're solid to
-- everything the map's clumps are (Nav, Surfaces, Routes), so bugs path round them, climb them and shoot from them.
-- They last the match. An outpost shoots with the four machine guns on its corners (man), for whichever side holds it, and each can be knocked out:
-- to heroes' weapons it's a bug that never moves ("Outpost Gun", Units.luau).
-- shortcut: structures can't be destroyed, only the fortress's HP can run out; give each its own HP if Onslaught matches should
-- knock towers down (Surfaces, Nav and Routes can only take all of them away at once).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Blueprints = require(ReplicatedStorage.Shared.Blueprints)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Units = require(ReplicatedStorage.Shared.Units)
local Armory = require(script.Parent.Armory)
local Bugs = require(script.Parent.Bugs)
local Fx = require(script.Parent.Fx)
local Nav = require(script.Parent.Nav)
local Routes = require(script.Parent.Routes)
local World = require(script.Parent.World)

local T = Config.Turret
local ALLY = Config.AllyFaction
local STONE = Color3.fromRGB(125, 122, 118)
local GAP = 6 -- studs of open ground a plot needs round it
local SHIFT, FAR = 24, 120 -- studs a plot may move to find that; where walls are in the way
local DOOR_NEAR = 60 -- studs from a gate of the perimeter walls that anyone opens its blast door
local OUTPOST = ReplicatedStorage.Shared.Models.Outpost -- a Model of each stage (tools/build-military-base.py)
local STAGES = { { from = 0, name = "Worksite" }, { from = 0.25, name = "Frame" }, { from = 0.75, name = "Partial" } } -- share built; stand() puts up the finished one
local OUTPOST_REACH = 22 -- studs from its middle to its corners

local Structures = {}
Structures.creeps = 0 -- added to the General's share of each war turtle's troops (barracks; Main's takers)

local map: Instance
local folder = Instance.new("Folder")
folder.Name = "Structures"
folder.Parent = workspace
local turrets = {} -- { at (what it turns about, world), head, built, and a fortress gun's fort, front, arc, muzzles; an outpost gun's outpost (its model), faction, mount, bug (nil: knocked out) }
local objectives = {}
local fortressParts = {}
local clash = false
local bare = false -- Carnage: the map has no fort, nor the turrets round it (World.setClashWidth)
local fort, home, walls
local MG = {damage=26,ap=2,range=155,cooldown=.15,shell=1,shellSpeed=340,flash=1.5}
local ART = {damage=100,ap=4,range=math.huge,cooldown=5,shell=6,shellSpeed=650,splash=15,lob=true,flash=5}
local NEST = {damage=10,ap=2,range=155,cooldown=.15,shell=1,shellSpeed=340,flash=1.5} -- an outpost's: weaker than MG, as heroes face it too
local function objective(kind, model, at, hp, built)
	local t={kind=kind,model=model,at=at,hp=hp,max=hp,built=built}
	model:SetAttribute("Objective",kind); model:SetAttribute("MaxHealth",hp); model:SetAttribute("Health",hp)
	table.insert(objectives,t)
	return t
end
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
local function turret(x: number, z: number, isBuilt: boolean, artillery: boolean?)
	local roof, _, _, y = Surfaces.below(x, 2000, z)
	if roof then roof.turret = true else y=Surfaces.ground(x,z) end
	local m = Instance.new("Model")
	m.Name = "Turret"
	m:SetAttribute("Type", if artillery then "Artillery Battery" else "Machine Gun")
	local metal, at = Color3.fromRGB(70, 74, 80), Vector3.new(x, y + 2.5, z)
	part("Mount", CFrame.new(x, y + 0.75, z), Vector3.new(3, 1.5, 3), metal, false, m)
	local head = Instance.new("Model")
	head.Name = "Head"
	head.PrimaryPart = part("Body", CFrame.new(at), Vector3.new(2.5, 2, 3), Config.Flags.ally, false, head)
	for _, side in if artillery then {0} else {-0.6,0.6} do
		part("Barrel", CFrame.new(at + Vector3.new(side, 0, -3.5)), if artillery then Vector3.new(1.4,1.4,7) else Vector3.new(.5,.5,4), metal, false, head)
	end
	head.Parent = m
	m.Parent = folder
	local t=objective("turret",m,at,if artillery then 700 else 450,isBuilt)
	t.head,t.stats,t.ready=head,if artillery then ART else MG,0
	t.muzzles,t.shots=if artillery then {Vector3.new(0,0,-7)} else {Vector3.new(-0.6,0,-5.5),Vector3.new(0.6,0,-5.5)},0
	table.insert(turrets,t)
end

-- Where a Head's barrels end, from its Aim.
local function muzzlesOf(head: Model, pivot: BasePart): { Vector3 }
	local muzzles = {}
	for _, p in head:GetChildren() do
		if p.Name:match(" muzzle$") then
			table.insert(muzzles, pivot.CFrame:PointToObjectSpace(p.Position))
		end
	end
	return muzzles
end

-- A watchtower's own dome (tools/build-fortress.py) for both the guns the old towers carry, with the HP of the two.
local function mounted(dome: Model)
	local head = dome:FindFirstChild("Head") :: Model
	head.PrimaryPart = head:FindFirstChild("Aim") :: BasePart
	local at = (head.PrimaryPart :: BasePart).Position
	local roof = Surfaces.below(at.X, 2000, at.Z)
	if roof then roof.turret = true end
	dome:SetAttribute("Type", "Watchtower")
	local t = objective("turret", dome, at, 450 + 700, false)
	t.head, t.stats, t.ready, t.muzzles, t.shots = head, MG, 0, muzzlesOf(head, head.PrimaryPart :: BasePart), 0
	table.insert(turrets, t)
	table.insert(turrets, setmetatable({ stats = ART, ready = 0, mate = true }, { __index = t }) :: any) -- the machine gun turns the dome
end

-- The fortress's own guns (tools/build-fortress.py): every Head with an Aim in it. One on a Breakable shoots till that
-- falls; the rest can't be knocked down, as what they stand on can't.
local CARRIES = { Casemate = { ART }, ["Watchtower turret"] = { MG, ART } } -- by the Head's model; any other: Config.Turret
local ARC = { Casemate = math.cos(math.rad(80)), Sponson = math.cos(math.rad(60)) } -- how far to a side they turn; others all round
local function arm(fortress: Model, walls: { [Instance]: any })
	for _, head in fortress:GetDescendants() do
		local pivot = head.Name == "Head" and head:FindFirstChild("Aim")
		if not pivot then continue end
		head.PrimaryPart = pivot
		local mount = head.Parent
		local muzzles = muzzlesOf(head, pivot)
		for i, stats in CARRIES[mount.Name] or { T } do
			table.insert(turrets, setmetatable({
				fort = true, at = pivot.Position, front = pivot.CFrame.LookVector, arc = ARC[mount.Name], muzzles = muzzles, shots = 0,
				head = head, stats = stats, mate = i > 1, ready = os.clock() + math.random() * stats.cooldown, -- not all at once
			}, { __index = walls[mount.Parent] or { hp = 1 } }) :: any)
		end
	end
end

-- An outpost's gun as something to hit, up on its pillar.
local function expose(t, hp: number)
	local b = Bugs.spawn(t.faction, Units.byName["Outpost Gun"], t.at)
	b.hp, b.radius, b.size, b.color = hp, 3, Vector3.new(4, 3, 4), Color3.fromRGB(52, 55, 61)
	b.raised = t.at.Y - Bugs.posOf(b).Y
	b.y += b.raised
	t.bug, t.left, t.hp = b, hp, 1
end

-- Puts every gun of outpost m in working order, in `faction`'s hands.
local function crew(m: Model, faction: string)
	for _, t in turrets do
		if t.outpost == m then
			if t.bug then
				t.bug.hp = 0
			end
			t.faction, t.head.Parent, t.mark = faction, t.mount, nil
			expose(t, Units.byName["Outpost Gun"].hp)
		end
	end
end

-- Arms a finished outpost: the Turrets of tools/build-military-base.py.
local function man(m: Model, faction: string)
	for _, mount in m:GetChildren() do
		if mount.Name ~= "Turret" then continue end
		local head = mount:FindFirstChild("Head") :: Model
		local at = (head:FindFirstChild("Body") :: BasePart).Position
		head.WorldPivot = CFrame.lookAt(at, at + (head:FindFirstChild("Barrel") :: BasePart).CFrame.XVector) -- a cylinder's length is its X
		local muzzles = {}
		for _, p in head:GetChildren() do
			if p.Name == "Muzzle" then
				table.insert(muzzles, head.WorldPivot:PointToObjectSpace(p.CFrame * Vector3.new(p.Size.X / 2, 0, 0)))
			end
		end
		local roof = Surfaces.below(at.X, 2000, at.Z)
		if roof then roof.turret = true end
		table.insert(turrets, { outpost = m, mount = mount, head = head, at = at, built = true, stats = NEST, ready = 0, muzzles = muzzles, shots = 0 })
	end
	crew(m, faction)
end

-- Takes outpost m's guns off the field, or with none every outpost's.
local function disarm(m: Model?)
	for i = #turrets, 1, -1 do
		local t = turrets[i]
		if t.outpost and (not m or t.outpost == m) then
			if t.bug then
				t.bug.hp = 0
			end
			table.remove(turrets, i)
		end
	end
end

-- What the blocks `want` picks do a second to something within `radius` studs of them.
local function battering(at: Vector3, radius: number, want: (any) -> boolean): number
	local hits=0
	for _,k in Bugs.blocks do
		if not k.gone and not k.retreat and (k.cx-at.X)^2+(k.cz-at.Z)^2<radius^2 and want(k) then
			local lead=k.members[1]
			if lead then hits+=math.min(#k.members,Config.Field.files)*lead.stats.damage/math.max(if lead.stats.ranged then .5 else 1,lead.stats.attackCooldown) end
		end
	end
	return hits*.15
end

-- Outposts' guns: those shot down are wrecked, and enemy blocks close by wear the rest down.
local SIEGE = 28 -- studs
local siegeAt = 0
local function tend()
	if clash or Bugs.combatPaused then return end
	local now = os.clock()
	local siege = now >= siegeAt
	if siege then siegeAt = now + 1 end
	for _, t in turrets do
		local b = t.bug
		if not b then continue end
		if b.hp > 0 then
			t.left = b.hp
			local hurt = if siege then battering(t.at, SIEGE, function(k) return k.faction ~= t.faction end) else 0
			if hurt > 0 then Bugs.hit(b, hurt, 99) end
		elseif b.killed then
			t.bug, t.hp, t.head.Parent = nil, 0, nil
			Fx.explode(t.at, 7, Color3.fromRGB(255, 150, 60))
		else -- cleared off the field with the stragglers of a wave (Director.luau): it's part of the outpost
			expose(t, t.left)
		end
	end
end

-- Every turret with an enemy in range and a clear line fires at the nearest. A block counts as one point, its shots
-- going at any of its living members (numbers too, so turrets fight where no hero is).
local TRIES = 5 -- nearest enemies whose line is checked, per turret
-- An outpost's gun stays on what it found for LOOK seconds, and looks no more often than that: it fires many times a second.
local LOOK = 0.5
local LOOKERS = 14 -- outposts' guns that look in one tick, so they don't all do it at once (too few, and the last in the list never get to)
local function holds(f): boolean
	if f.hero then return f.hero.root.Parent ~= nil and f.hero.hum.Health > 0 and not f.hero.hum:GetAttribute("Downed") end
	if f.block then return not f.block.gone and #f.block.members > 0 end
	return f.bug.hp > 0
end
local function fire()
	if clash or Bugs.combatPaused then return end
	local now=os.clock()
	local due = {}
	for _, t in turrets do
		if t.hp>0 and now>=t.ready and (t.built or not bare) then table.insert(due, t) end
	end
	if #due == 0 then return end
	local against = {}
	local function foesOf(side: string)
		if against[side] then return against[side] end
		local foes = {}
		against[side] = foes
		for _, k in Bugs.blocks do
			if k.faction ~= side and #k.members > 0 then
				table.insert(foes, { x = k.cx, z = k.cz, block = k })
			end
		end
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= side and not b.block and not b.stats.static then
				table.insert(foes, { x = b.x, z = b.z, bug = b })
			end
		end
		for _,reg in Bugs.regiments do
			if reg.faction~=side and reg.count>0 and not reg.gone then table.insert(foes,{x=(reg.x1+reg.x2)/2,z=(reg.z1+reg.z2)/2,regiment=reg}) end
		end
		if side ~= ALLY then -- (their heroes are bugs, ours aren't)
			for _, h in Bugs.heroes() do
				if h.mode ~= "ProvingGrounds" and h.mode ~= "Tutorial" and not h.hum:GetAttribute("Downed") then
					table.insert(foes, { x = h.root.Position.X, z = h.root.Position.Z, hero = h })
				end
			end
		end
		return foes
	end
	local lookers = 0
	for _, t in due do
		local stats, side = t.stats, t.faction or ALLY
		local held = t.mark and now < t.look and holds(t.mark)
		if t.outpost and not held then
			if lookers == LOOKERS then continue end -- next tick
			lookers += 1
			t.mark = nil
		end
		t.ready=now+(if t.outpost and not held then LOOK else math.min(stats.cooldown,.5)) -- when it looks again, if it finds nothing to shoot
		local near = if held then { { d2 = 0, foe = t.mark } } else {}
		for _, f in if held then {} else foesOf(side) do
			local d2 = (f.x - t.at.X) ^ 2 + (f.z - t.at.Z) ^ 2
			if d2 < stats.range * stats.range and (stats.lob or not f.regiment)
				and (not t.arc or (f.x - t.at.X) * t.front.X + (f.z - t.at.Z) * t.front.Z >= t.arc * math.sqrt(d2)) then
				local priority=if stats.lob and (f.regiment or (f.block and f.block.fighting)) then .3 else 1
				d2 *= priority
				-- (only the nearest few are kept, in order: sorting every foe for every turret cost the most when a wave landed)
				if #near < TRIES or d2 < near[TRIES].d2 then
					local i = #near + 1
					while i > 1 and d2 < near[i - 1].d2 do
						i -= 1
					end
					table.insert(near, i, { d2 = d2, foe = f })
					near[TRIES + 1] = nil
				end
			end
		end
		for i = 1, #near do
			local f = near[i].foe
			local list = (f.block or f.regiment) and (f.block or f.regiment).members
			local target = f.bug or f.hero or (list and #list>0 and list[math.random(#list)])
			if not target then continue end
			local aim = if f.hero then f.hero.root.Position else Bugs.aimOf(target)
			local way = aim - t.at
			if held and way.Magnitude > stats.range + 20 then t.mark = nil; break end -- gone from here
			local turn = CFrame.lookAt(t.at, if stats.lob then aim + Vector3.new(0, 1.6 * way.Magnitude, 0) else aim) -- a lobbed shell leaves this steeply (Fx.lob, FxView)
			local from = t.at
			if t.muzzles then
				local tip = (if t.mate then t.head:GetPivot() else turn) * t.muzzles[t.shots % #t.muzzles + 1]
				t.shots += 1 -- its barrels take turns, also when a wall is in the way of one
				if (tip - from).Magnitude < way.Magnitude then from = tip end -- not from beyond a flyer right at the dome
			end
			if (f.hero or target.hp > 0) and (stats.lob or held or Surfaces.clear(t.at, aim) and (from == t.at or Surfaces.clear(from, aim) and not Surfaces.projectileCover(t.at, from))) then
				-- (an outpost's gun is turned by each client as it draws the shot, FxView: turned here, all its parts go out to every player)
				if not t.mate and not t.outpost then t.head:PivotTo(turn) end
				if t.outpost and not held then t.mark, t.look = f, now + LOOK end
				if stats.lob and (f.block or f.regiment) then
					local body=f.block or f.regiment
					local travel=(aim-t.at).Magnitude/stats.shellSpeed
					aim+=Vector3.new(body.vx or 0,0,body.vz or 0)*travel
				end
				if not stats.lob then -- (all but the artillery are machine guns)
					t.round = if not t.fired or now - t.fired > .5 then 0 else t.round + 1 -- the first after a pause is one that's seen
					t.fired = now
				end
				Bugs.shoot(stats, side, from, aim, target, f.hero == nil, if t.outpost then t.head else nil, if stats.lob then nil else t.round)
				t.ready=now+stats.cooldown
				break
			end
		end
	end
end

-- Where a structure of `kind` goes: the open ground nearest `at`, within SHIFT, else FAR.
local function plot(kind: string, at: Vector3): (number, number)
	local hx, hz = 0, 0
	for _, p in Blueprints.kinds[kind] do
		hx, hz = math.max(hx, math.abs(p[1].X) + p[2].X / 2 + GAP), math.max(hz, math.abs(p[1].Z) + p[2].Z / 2 + GAP)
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
	for _, shift in { SHIFT, FAR } do
		for dx = -shift, shift, 4 do
			for dz = -shift, shift, 4 do
				local d = dx * dx + dz * dz
				if d < best and open(at.X + dx, at.Z + dz) then
					best, bx, bz = d, at.X + dx, at.Z + dz
				end
			end
		end
		if best < math.huge then
			break
		end
	end
	if best == math.huge then
		warn("Telhi: no open ground for a", kind, "near", at) -- it stands there anyway: the player paid for it
	end
	return math.round(bx), math.round(bz)
end
Structures.plot = plot

-- depth: its foundation's (Blueprints.footing).
local function outpostModel(stage: string, at: Vector3, color: Color3, parent: Instance, depth: number): Model
	local m = OUTPOST[stage]:Clone()
	for _, p in m:GetDescendants() do
		if p.Name == "Banner" then
			p.Color = color
		end
	end
	local flag = m:FindFirstChild("Flag", true)
	if flag and flag:FindFirstChild("Banner") then -- (half built, it's a bare pole)
		flag:SetAttribute("Waves", 2.5)
		flag:AddTag("WarFlag") -- Wind.client flaps it
	end
	m.WorldPivot = CFrame.identity -- it's modelled standing on the origin
	m:PivotTo(CFrame.new(at))
	if depth > 0 then
		local b = Blueprints.foundation(at.X, at.Y, at.Z, depth)
		part("Foundation", b.cf, b.size, Color3.fromRGB(146, 141, 128), stage == "Outpost", m).Material = Enum.Material.Concrete
	end
	m.Parent = parent
	return m
end

-- An outpost being built at a plot: show(progress), 0 to 1, stands the stage that's due; show(nil) takes it down.
-- The stages are only looks: nothing stops at them.
function Structures.site(at: Vector3, color: Color3, parent: Instance): (number?) -> ()
	local y, depth = Blueprints.footing(at.X, at.Z)
	local ground = Vector3.new(at.X, y, at.Z)
	local shown, m = nil, nil
	return function(progress)
		local due = nil
		for _, s in STAGES do
			if progress and progress >= s.from then
				due = s.name
			end
		end
		if due ~= shown then
			if m then
				m:Destroy()
			end
			shown, m = due, if due then outpostModel(due, ground, color, parent, depth) else nil
		end
	end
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

-- Stands a structure at a plot, solid to everything. Returns it and its entry in the Built list.
local function stand(kind: string, name: string, x: number, z: number, color: Color3): (Model, string)
	local y, depth = math.round(Surfaces.frame(0, x, z, 0).Y), 0
	if kind == "outpost" then
		y, depth = Blueprints.footing(x, z)
	end
	local boxes = Blueprints.boxes(kind, x, y, z, depth)
	local m
	if kind == "outpost" then
		m = outpostModel("Outpost", Vector3.new(x, y, z), color, folder, depth)
	else
		m = Instance.new("Model")
		for _, b in boxes do
			part("Part", b.cf, b.size, STONE, true, m)
		end
		m.Parent = folder
	end
	m.Name = name
	Nav.add(boxes)
	local entry = ("%s:%d:%d:%d:%d;"):format(kind, x, y, z, depth)
	built ..= entry
	map:SetAttribute("Built", built)
	Blueprints.apply(built)
	for _, h in Bugs.heroes() do -- no one is left standing inside it (bugs walk out by themselves, Bugs.step)
		local p = h.root.Position
		if (p.X - x) ^ 2 + (p.Z - z) ^ 2 < 40 ^ 2 and Nav.blocked(p.X, p.Z) and Surfaces.solidAt(p) then -- (not one in the fortress's rooms, solid to bugs)
			local fx, fz = Nav.free(p.X, p.Z)
			h.root.Parent:PivotTo(h.root.CFrame + Vector3.new(fx - p.X, 0, fz - p.Z))
		end
	end
	reroute()
	return m, entry
end

-- An outpost of ours: the armory opens near it, and the attackers go for it.
local function ourOutpost(name: string, x: number, z: number)
	local m, entry = stand("outpost", name, x, z, Config.Flags.ally)
	CollectionService:AddTag(m:FindFirstChild("Core", true) :: Instance, "Outpost") -- Armory.canShop
	local t = objective("outpost", m, Vector3.new(x, 0, z), 800, true)
	t.blueprint, t.reach = entry, OUTPOST_REACH
	man(m, ALLY)
end

local function build(item)
	local kind = item.build
	local x, z = plot(kind, Bugs.home.pos + item.at)
	if kind == "outpost" then
		ourOutpost(item.name, x, z)
	else
		local m, entry = stand(kind, item.name, x, z, STONE)
		if kind == "wall" then
			objective(kind, m, Vector3.new(x, 0, z), 1200, true).blueprint = entry
		elseif kind == "tower" then
			turret(x, z, true)
		end
	end
	Structures.creeps += item.creeps or 0
end

-- A new match: everything built comes down.
local function clear()
	local restored=false
	disarm()
	for i=#objectives,1,-1 do
		local t=objectives[i]
		if t.built then
			t.model:Destroy(); table.remove(objectives,i)
		else
			t.hp=t.max; t.model:SetAttribute("Health",t.hp)
			for p,state in t.hidden or {} do if p.Parent then p.Transparency,p.CanCollide,p.CanQuery=table.unpack(state) end end
			if t.hidden and t.kind=="wall" then restored=true end
			t.hidden=nil
		end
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
			if turrets[i].head.Parent then turrets[i].head.Parent:Destroy() end
			table.remove(turrets, i)
		end
	end
	for _, m in folder:GetChildren() do
		if m.Name ~= "Turret" then
			m:Destroy()
		end
	end
	Structures.creeps = 0
	if restored then World.refresh(map,map:FindFirstChild("FoodStash")); keep,routed=#Surfaces.list,#Surfaces.list end
	reroute()
end

-- The perimeter walls' gates. Everyone walks through them (Nav has one grid for both sides), so a door opens for anyone who
-- comes near, of either side, and shuts behind the last: only looks, moved by BlastDoor.client.luau.
local function doors(gates: { Model })
	local at = {}
	for i, g in gates do
		at[i] = g:GetBoundingBox().Position
	end
	while true do
		task.wait(0.5)
		if clash then
			continue
		end
		local open = {}
		local function near(x: number, z: number)
			for i, p in at do
				if not open[i] and (x - p.X) ^ 2 + (z - p.Z) ^ 2 < DOOR_NEAR * DOOR_NEAR then
					open[i] = true
				end
			end
		end
		for _, k in Bugs.blocks do
			if #k.members > 0 then
				near(k.cx, k.cz)
			end
		end
		for _, b in Bugs.list do
			if b.hp > 0 and not b.block then
				near(b.x, b.z)
			end
		end
		for _, h in Bugs.heroes() do
			near(h.root.Position.X, h.root.Position.Z)
		end
		for i, g in gates do
			g:SetAttribute("Open", open[i] == true)
		end
	end
end

-- After World.build and Bugs.stash.
function Structures.init(battleMap: Instance)
	map = battleMap
	keep, routed = #Surfaces.list, #Surfaces.list
	local boxes = {}
	local towers, gates = {}, {}
	for _, m in map:GetChildren() do
		if m:IsA("Model") and m.Name:match("^Perimeter") then
			local cf, size = m:GetBoundingBox()
			local r, l = cf.RightVector, cf.LookVector
			local ex, ez = (math.abs(r.X) * size.X + math.abs(l.X) * size.Z) / 2, (math.abs(r.Z) * size.X + math.abs(l.Z) * size.Z) / 2
			local w = walls or { x0 = math.huge, x1 = -math.huge, z0 = math.huge, z1 = -math.huge }
			w.x0, w.x1 = math.min(w.x0, cf.X - ex), math.max(w.x1, cf.X + ex)
			w.z0, w.z1 = math.min(w.z0, cf.Z - ez), math.max(w.z1, cf.Z + ez)
			walls = w
			if m.Name:match("gate") then
				table.insert(gates, m)
			end
		end
		if m:IsA("Model") and m.Name:match("^Fortress") then
			-- A fortress with Models named Breakable... loses only those, each whole; one without, any of its big walls.
			local whole, walls = false, {}
			for _, g in m:GetChildren() do
				if g:IsA("Model") and g.Name:match("^Breakable") then
					whole = true
					walls[g] = objective("wall", g, (g:GetBoundingBox()).Position, 1200, false)
				end
			end
			arm(m, walls)
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and Surfaces.solid(p) then
					table.insert(boxes, { cf = p.CFrame, size = p.Size })
					table.insert(fortressParts,p)
					-- Wall faces are real assault objectives; limit to substantial solid sections.
					if not whole and p.Size.Y>=5 and math.max(p.Size.X,p.Size.Z)>=12 then
						objective("wall",p,p.Position,1200,false)
					end
				end
			end
		elseif m:IsA("Model") and m.Name:match("^Tower") then
			table.insert(towers, { at = (m:GetBoundingBox()).Position, dome = m:FindFirstChild("Watchtower turret") })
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
	fort,home=Bugs.fort,Bugs.home
	Bugs.walls = walls
	if walls then
		home.reach = math.max(home.radius, home.pos.Z - walls.z0) -- how far the base goes toward the enemy
		task.spawn(doors, gates)
	end
	for i=1,4 do
		local angle=(i-.5)*math.pi/2
		if towers[i] and towers[i].dome then mounted(towers[i].dome); continue end
		local at=if towers[i] then towers[i].at else (home.pos+Vector3.new(math.cos(angle),0,math.sin(angle))*(home.radius+18))
		turret(at.X-3,at.Z,false,false)
		turret(at.X+3,at.Z,false,true)
	end
	print(("Telhi: %d turrets, %s"):format(#turrets, if Bugs.fort then "defending the fortress" else "no fortress: defending the stash"))
	Armory.onBuild, Armory.onReset = build, clear
	task.spawn(function()
		while true do
			task.wait(MG.cooldown)
			tend()
			fire()
		end
	end)
end

local function updateFort()
	local boxes={}
	for _,p in fortressParts do if p.Parent and Surfaces.solid(p) then table.insert(boxes,{cf=p.CFrame,size=p.Size}) end end
	Bugs.fort=nil
	if #boxes>0 and not clash and not bare then Bugs.setFort(boxes) end
end
-- No shooters on the roofs under turrets (Tactics.luau).
local function reserve()
	for _,t in turrets do
		if t.fort then continue end -- shooters still man the roofs round these
		local roof=Surfaces.below(t.at.X,2000,t.at.Z)
		if roof then roof.turret=true end
	end
end
function Structures.setClash(enabled, noFort: boolean?)
	clash,bare=enabled,noFort==true
	folder.Parent=if enabled then nil else workspace
	Bugs.home=if bare then Bugs.stash else home or Bugs.stash
	Bugs.walls=if enabled or bare then nil else walls
	keep,routed=#Surfaces.list,#Surfaces.list
	for _,t in turrets do
		if not t.built and t.model and t.model.Name=="Turret" then t.model.Parent=if bare then nil else folder end -- (a watchtower's dome goes with its tower)
	end
	reserve()
	updateFort()
end
-- A finished outpost on the open ground nearest `at`: ours, or the enemy's, which no one can take down but its guns.
function Structures.outpost(at: Vector3, enemy: boolean?)
	local x, z = plot("outpost", at)
	if enemy then
		man(stand("outpost", "EnemyOutpost", x, z, Config.Flags.enemy), "Enemy")
	else
		ourOutpost("Outpost", x, z)
	end
end
-- A capture point's outpost (Carnage.luau), on a plot: it goes up when the point is first taken, and from then on only changes hands, its guns repaired.
function Structures.claim(name: string, at: Vector3, ours: boolean)
	local color = if ours then Config.Flags.ally else Config.Flags.enemy
	local side = if ours then ALLY else "Enemy"
	local m = folder:FindFirstChild(name)
	if m then
		crew(m, side)
	else
		m = stand("outpost", name, at.X, at.Z, color)
		man(m, side)
	end
	for _, p in m:GetDescendants() do
		if p.Name == "Banner" then
			p.Color = color
		end
	end
end
function Structures.targets(kind)
	local out={}
	for _,t in objectives do if t.hp>0 and (not kind or t.kind==kind) then table.insert(out,t) end end
	return out
end
local function destroy(t)
	disarm(t.model)
	t.hidden={}
	local parts=if t.model:IsA("BasePart") then {t.model} else t.model:GetDescendants()
	for _,p in parts do if p:IsA("BasePart") then
		t.hidden[p]={p.Transparency,p.CanCollide,p.CanQuery}
		p.Transparency,p.CanCollide,p.CanQuery=1,false,false
	elseif p:IsA("Light") then p.Enabled=false end end
	if t.kind=="outpost" then
		for _,p in parts do if CollectionService:HasTag(p,"Outpost") then CollectionService:RemoveTag(p,"Outpost") end end
	end
	if t.kind=="wall" or t.blueprint then
		updateFort()
		-- Drop surface-bound units onto ground before renumbering surfaces.
		for _,b in Bugs.list do if b.s~=0 then Climb.off(b) end; b.route=nil end
		for _,k in Bugs.blocks do k.s,k.u,k.v,k.ts,k.route=0,nil,nil,nil,nil end
		if t.blueprint then
			local start,finish=built:find(t.blueprint,1,true)
			if start then built=built:sub(1,start-1)..built:sub(finish+1) end
			map:SetAttribute("Built",built)
		end
		World.refresh(map,map:FindFirstChild("FoodStash"))
		keep,routed=#Surfaces.list,#Surfaces.list
		Blueprints.reset(); Blueprints.apply(built)
		reserve()
		for _,m in folder:GetChildren() do
			if m:IsA("Model") and m.Name~="Turret" then
				local boxes={}
				for _,p in m:GetDescendants() do if p:IsA("BasePart") and p.CanCollide then table.insert(boxes,{cf=p.CFrame,size=p.Size}) end end
				Nav.add(boxes)
			end
		end
		reroute()
	end
end
function Structures.assault(army, target, dt)
	if not target or target.hp<=0 then return end
	local radius=if target.kind=="outpost" then 28 else 40
	radius+=if target.model:IsA("BasePart") then math.max(target.model.Size.X,target.model.Size.Z)/2 else target.reach or 0
	local hits=battering(target.at,radius,function(k) return k.army==army end)
	if hits>0 then
		target.hp=math.max(0,target.hp-hits*dt)
		target.model:SetAttribute("Health",math.ceil(target.hp))
		if target.hp==0 then destroy(target) end
	end
end
return Structures
