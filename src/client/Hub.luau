-- The hub: Onslaught's five open-air rooms stacked on a giant turtle walking down a road. You walk it as your hero
-- (the server spawns it on the lobby floor, Session.luau's Hub remote): climb the stairs on the turtle's head side
-- and use things in the rooms (prompts) to open the world map, hero select, factions and lore. The turtle stays
-- put and the road and scenery scroll past (cheap). Built locally, far from the battle map and the world map, on
-- open and destroyed on close. Config.Hub.enabled = false skips it (Menu.client.luau opens the world map instead).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Ui = require(script.Parent.Ui)
local Journey = require(script.Parent.Journey)
local WorldMapView = require(script.Parent.WorldMapView)
local HeroSelect = require(script.Parent.HeroSelect)
local FactionPanel = require(script.Parent.FactionPanel)
local LoreBook = require(script.Parent.LoreBook)

local O = Config.Hub.origin
local DECK = 19 -- top of the shell, where the tower stands
local FLOOR = 12 -- height of one room
local SPAN = 300 -- scenery wraps from -SPAN to +SPAN along x
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local S = 2 -- the turtle and tower are built at this size, around O; the hero stays hero-sized

-- The two far bands come from the world map, laid out around where the turtle is on it (Journey.luau), turned so
-- its heading is +x: the map's terrain (hills, rubble, water) is the mid ground, its POIs the landmarks behind.
-- A thing d map studs away sits NEAR + its own radius + d * SPREAD studs out, so nothing lands on the road.
local NEAR = 220 -- past the trees
local SPREAD = 3 -- hub studs per map stud of distance
local MID, FAR = 4, 24 -- how much bigger than on the map the terrain and the POIs are drawn
local LANDMARK_OUT = 10 -- the landmarks (POIs) sit this many times further out than that, well behind the mid ground
local LANDMARK_SPREAD = 0.5 -- and closer together: their share of the distance that grows with map distance is cut to this
-- The forest and mountain rings are built at their old size and distance, then scaled up this much about the
-- turtle, so they stay behind the landmarks. Parts are capped at 2048 studs, so big blobs grow by their mesh.
local FAR_OUT = 10
-- Fog: the further band is washed further toward HAZE, and rings of low fog banks lie between the bands.
local HAZE = Color3.fromRGB(215, 200, 180) -- near the battle map's Atmosphere colour (World.luau)
local MID_HAZE, FAR_HAZE = 0.3, 0.55
local FOG_RINGS = { 200, 650, 1700, 12000, 23500 } -- studs out: past the trees, past most of the mid ground, before the landmarks, before the forest, before the mountains
-- The horizon band: world trees and mountains in a ring this far out, too far to move as you travel. It turns with
-- the turtle so they keep their places in the world; they aren't on the map.
local HORIZON = 2600 -- times FAR_OUT
local HORIZON_HAZE = 0.75
-- Between the landmarks and the mountains: a ring of rolling hills under forest, like the mountains turning with
-- the turtle. FOG_RINGS has a bank either side of it.
local FOREST = 2000 -- times FAR_OUT
local FOREST_HAZE = 0.6
-- The sky wall: a half see-through ring the colour of the sky between the forest and the horizon band, so the
-- mountains look extremely far away. The horizon band is pushed out (and grown to match, so it looks the same size)
-- until all of it is behind. Each row: its top (height / distance, so 1 is 45 degrees up), the sky's colour there
-- (averaged from Roblox's default sky; the place has no Sky of its own) and its transparency, fading out at the top.
-- shortcut: the colours are fixed; take them again if the hub gets another sky.
local WALL = 2620 -- times FAR_OUT: past the forest's furthest hill
local WALL_SIDES = 24
local WALL_GLOW = 0.58 -- Neon shines brighter than its colour: darkened by this it matches the sky (measured in Studio)
local WALL_ROWS = {
	{ top = 0.05, color = Color3.fromRGB(155, 203, 222), clear = 0.5 },
	{ top = 0.12, color = Color3.fromRGB(146, 199, 218), clear = 0.5 },
	{ top = 0.2, color = Color3.fromRGB(135, 198, 225), clear = 0.5 },
	{ top = 0.3, color = Color3.fromRGB(125, 194, 227), clear = 0.5 },
	{ top = 0.4, color = Color3.fromRGB(114, 189, 229), clear = 0.5 },
	{ top = 0.55, color = Color3.fromRGB(107, 181, 225), clear = 0.5 },
	{ top = 0.7, color = Color3.fromRGB(102, 173, 220), clear = 0.5 },
	{ top = 0.85, color = Color3.fromRGB(101, 166, 214), clear = 0.5 },
	{ top = 1, color = Color3.fromRGB(102, 163, 209), clear = 0.5 },
	{ top = 1.1, color = Color3.fromRGB(102, 163, 209), clear = 0.67 },
	{ top = 1.2, color = Color3.fromRGB(102, 163, 209), clear = 0.83 },
}

local WOOD = Color3.fromRGB(120, 80, 45)
local DARKWOOD = Color3.fromRGB(80, 52, 30)
local SHELL = Color3.fromRGB(95, 120, 60)
local SKIN = Color3.fromRGB(130, 170, 80)

-- Bottom to top. Each room: its name and a line about it, on a sign in the room. Its prompts are set up in open().
local ROOMS = {
	{ id = "Lobby", name = "MAP TABLE", blurb = "Spread out the Onslaught map and pick the next battle." },
	{ id = "Creeps", name = "CREEP ROOM", blurb = "Your warband: the creeps that march out to you in battle.\nCustomizing it is coming soon." },
	{ id = "Armory", name = "ARMORY", blurb = "Permanent upgrades, kept between matches. Coming soon.\n(Per-match upgrades: press B in battle.)" },
	{ id = "Mail", name = "MAILROOM", blurb = "Letters from the factions: your standing, who you fight for.\nMissions and jobs are coming soon." },
	{ id = "Bunks", name = "BUNKS", blurb = "Your heroes rest here. Pick the one you take to the match." },
}

local Hub = {}

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

-- An ellipsoid: a sphere mesh stretched to the part's size.
local function blob(parent: Instance, size: Vector3, cf: CFrame, color: Color3, shape: Enum.MeshType?): Part
	local grow = math.ceil(math.max(size.X, size.Y, size.Z) / 2048) -- past a part's limit the mesh makes up the rest
	local p = part(parent, size / grow, cf, color)
	local m = Instance.new("SpecialMesh")
	m.MeshType = shape or Enum.MeshType.Sphere
	m.Scale = Vector3.one * grow
	m.Parent = p
	return p
end

-- The turtle, facing +x. Returns its legs (with their hip CFrames) and head for the walk cycle.
local function buildTurtle(model: Model): ({ { p: Part, hip: CFrame, phase: number } }, Part)
	blob(model, Vector3.new(34, 16, 28), CFrame.new(O + Vector3.new(0, 12, 0)), SHELL)
	part(model, Vector3.new(36, 2, 30), CFrame.new(O + Vector3.new(0, 8, 0)), SHELL:Lerp(Color3.new(0, 0, 0), 0.3))
	for i = -1, 1 do -- plates on the shell
		blob(model, Vector3.new(9, 3, 9), CFrame.new(O + Vector3.new(i * 10, 18, 0)), SHELL:Lerp(Color3.new(1, 1, 0.6), 0.15))
	end
	part(model, Vector3.new(3, 2, 2), CFrame.new(O + Vector3.new(-19, 8, 0)), SKIN) -- tail
	local head = blob(model, Vector3.new(10, 8, 8), CFrame.new(O + Vector3.new(22, 10, 0)), SKIN)
	local legs = {}
	for _, at in { { 10, 9, 0 }, { 10, -9, math.pi }, { -10, 9, math.pi }, { -10, -9, 0 } } do
		local hip = CFrame.new(O + Vector3.new(at[1], 9, at[2]))
		local leg = part(model, Vector3.new(6, 9, 6), hip * CFrame.new(0, -4.5, 0), SKIN)
		table.insert(legs, { p = leg, hip = hip, phase = at[3] })
	end
	return legs, head
end

-- Five open-air floors stacked on the shell, wood posts between them, a prop per room, and switchback stairs up the
-- +x side. All of it is solid, for walking. Returns each floor's centre.
local function buildTower(parent: Model): { Vector3 }
	local model = Instance.new("Model")
	model.Name = "Tower"
	model.Parent = parent
	local centres = {}
	for i, room in ROOMS do
		local c = O + Vector3.new(0, DECK + (i - 1) * FLOOR, 0)
		centres[i] = c
		part(model, Vector3.new(24, 1, 20), CFrame.new(c), WOOD)
		for _, x in { -11, 11 } do
			for _, z in { -9, 9 } do
				part(model, Vector3.new(1, FLOOR, 1), CFrame.new(c + Vector3.new(x, FLOOR / 2, z)), DARKWOOD)
			end
		end
		part(model, Vector3.new(16, 1.5, 0.4), CFrame.new(c + Vector3.new(-4, 1.5, -9.8)), DARKWOOD) -- back rail, open at the stairs
		local f = CFrame.new(c + Vector3.new(0, 0.5, 0))
		if room.id == "Lobby" then -- the map table
			part(model, Vector3.new(12, 0.6, 8), f * CFrame.new(0, 3, 0), DARKWOOD)
			part(model, Vector3.new(11, 0.2, 7), f * CFrame.new(0, 3.4, 0), Color3.fromRGB(200, 185, 140))
			for _, xz in { { -3, -1 }, { 1, 2 }, { 3, -2 } } do
				part(model, Vector3.new(1, 1, 1), f * CFrame.new(xz[1], 3.9, xz[2]), Color3.fromRGB(190, 40, 40))
			end
			for _, x in { -5, 5 } do
				part(model, Vector3.new(0.6, 3, 0.6), f * CFrame.new(x, 1.5, 0), DARKWOOD)
			end
		elseif room.id == "Creeps" then -- cages and a banner
			for x = -7, 7, 7 do
				part(model, Vector3.new(4, 4, 4), f * CFrame.new(x, 2, -4), Color3.fromRGB(70, 70, 75)).Transparency = 0.5
				blob(model, Vector3.new(2.5, 1.5, 3), f * CFrame.new(x, 1, -4), Color3.fromRGB(150, 60, 40))
			end
			part(model, Vector3.new(6, 7, 0.2), f * CFrame.new(0, 6, -9.4), Color3.fromRGB(40, 90, 220))
		elseif room.id == "Armory" then -- weapon rack and an anvil
			part(model, Vector3.new(10, 0.5, 1), f * CFrame.new(-4, 6, -8), DARKWOOD)
			for x = -8, 0, 2 do
				part(model, Vector3.new(0.4, 6, 0.4), f * CFrame.new(x, 3, -8), Color3.fromRGB(170, 175, 180))
			end
			part(model, Vector3.new(4, 2, 2), f * CFrame.new(5, 1, 0), Color3.fromRGB(60, 60, 65))
		elseif room.id == "Mail" then -- pigeonholes, a desk and parcels
			for x = -3, 3 do
				for y = 0, 2 do
					part(model, Vector3.new(1.8, 1.8, 1.5), f * CFrame.new(x * 2 - 3, 2 + y * 2, -8.5), WOOD:Lerp(Color3.new(1, 1, 1), (x + y) % 2 * 0.2))
				end
			end
			part(model, Vector3.new(6, 3, 3), f * CFrame.new(6, 1.5, 1), DARKWOOD)
			part(model, Vector3.new(2, 1.5, 2), f * CFrame.new(-7, 0.75, 3), Color3.fromRGB(200, 170, 110))
		elseif room.id == "Bunks" then -- two bunk beds and a roof
			for _, x in { -6, 6 } do
				for _, y in { 1, 5 } do
					part(model, Vector3.new(8, 1, 4), f * CFrame.new(x, y, -6), Color3.fromRGB(170, 50, 50))
				end
				part(model, Vector3.new(0.6, 7, 0.6), f * CFrame.new(x - 4, 3.5, -6), DARKWOOD)
				part(model, Vector3.new(0.6, 7, 0.6), f * CFrame.new(x + 4, 3.5, -6), DARKWOOD)
			end
			part(model, Vector3.new(28, 1, 24), CFrame.new(c + Vector3.new(0, FLOOR, 0)) * CFrame.Angles(0, 0, math.rad(4)), Color3.fromRGB(150, 60, 40))
		end
	end

	-- Stairs: a landing beside each floor, in front (+z) on odd floors and behind on even ones, wrapping the corner
	-- post so you step straight onto the floor; ramps between them in two lanes (odd floors' ramps nearer the
	-- tower) so a switchback never runs into the one above it. 12 up over 20 along: about 31 degrees.
	local function top(i: number): number
		return centres[i].Y + 0.5
	end
	for i in ROOMS do
		local side = if i % 2 == 1 then 1 else -1
		part(model, Vector3.new(12, 1, 3), CFrame.new(O.X + 12, top(i) - 0.5, O.Z + side * 11.5), WOOD)
		if i < #ROOMS then
			local lane = O.X + (if i % 2 == 1 then 13.5 else 16.5)
			local a = Vector3.new(lane, top(i), O.Z + side * 10)
			local b = Vector3.new(lane, top(i + 1), O.Z - side * 10)
			part(model, Vector3.new(3, 1, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.5, 0), DARKWOOD)
		end
	end

	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = true
		end
	end
	return centres
end

-- Ground and road stand still; trees, rocks and road dashes scroll toward -x and wrap. Returns the step function.
local function buildWorld(model: Model): (number) -> ()
	-- One ground out past the mountains: a part is at most 2048 across, so its mesh stretches it.
	local ground = part(model, Vector3.new(2048, 1, 2048), CFrame.new(O + Vector3.new(0, -0.5, 0)), Color3.fromRGB(110, 150, 70))
	ground.CastShadow = false
	local stretch = Instance.new("SpecialMesh")
	stretch.MeshType = Enum.MeshType.Brick
	stretch.Scale = Vector3.new(2 * HORIZON * FAR_OUT / 2048 + 4, 1, 2 * HORIZON * FAR_OUT / 2048 + 4)
	stretch.Parent = ground
	part(model, Vector3.new(2 * SPAN, 1, 60), CFrame.new(O + Vector3.new(0, -0.4, 0)), Color3.fromRGB(170, 130, 85)).CastShadow = false
	local props = {}
	local rng = Random.new(7)
	local function prop(x: number, z: number, kind: string)
		local base = CFrame.new(O + Vector3.new(0, 0, z))
		local made: { Part }
		if kind == "tree" then
			local h = rng:NextNumber(10, 22)
			made = {
				part(model, Vector3.new(2, h, 2), base * CFrame.new(0, h / 2, 0), DARKWOOD),
				blob(model, Vector3.new(1, 0.8, 1) * rng:NextNumber(10, 16), base * CFrame.new(0, h, 0), Color3.fromRGB(60, 120, 50):Lerp(Color3.fromRGB(150, 160, 60), rng:NextNumber())),
			}
		elseif kind == "rock" then
			local s = rng:NextNumber(2, 6)
			made = { blob(model, Vector3.new(1.4, 0.8, 1) * s, base * CFrame.new(0, s * 0.3, 0), Color3.fromRGB(130, 125, 120)) }
		else -- a dash in the road's wheel ruts
			made = { part(model, Vector3.new(6, 0.2, 1), base * CFrame.new(0, 0.15, 0), Color3.fromRGB(140, 100, 60)) }
			made[1].CastShadow = false
		end
		local offsets = {}
		for i, p in made do
			offsets[i] = base:ToObjectSpace(p.CFrame)
		end
		table.insert(props, { parts = made, offsets = offsets, x = x, base = base })
	end
	for x = -SPAN, SPAN, 18 do
		prop(x, -12, "dash")
		prop(x + 9, 12, "dash")
	end
	for _ = 1, 40 do
		prop(rng:NextNumber(-SPAN, SPAN), -rng:NextNumber(45, 180), "tree")
	end
	for _ = 1, 25 do
		prop(rng:NextNumber(-SPAN, SPAN), if rng:NextNumber() < 0.5 then -rng:NextNumber(40, 140) else rng:NextNumber(35, 60), "rock") -- the near side stays clear of the camera
	end

	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	return function(dt: number)
		table.clear(parts)
		table.clear(cframes)
		for _, pr in props do
			pr.x -= Config.Hub.speed * dt
			if pr.x < -SPAN then
				pr.x += 2 * SPAN
			end
			local base = pr.base * CFrame.new(pr.x, 0, 0)
			for i, p in pr.parts do
				table.insert(parts, p)
				table.insert(cframes, base * pr.offsets[i])
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- The mid ground and landmarks (see NEAR above): copies of the world map's parts, scaled up. Returns the function
-- that lays them out around the turtle's map position (at most BAND_RATE times a second, and only when the turtle
-- has moved: the hive cities are thousands of parts) and flies the hive cities' ships (every frame).
local BAND_RATE = 4
local function buildBands(model: Model): () -> ()
	local template = WorldMapView.template() -- its cities coated into hives
	local groups = {}
	local function add(from: { BasePart }, scale: number, haze: number)
		local box = Instance.new("Model")
		for _, src in from do
			src:Clone().Parent = box
		end
		local cf, size = box:GetBoundingBox()
		local foot = CFrame.new(cf.X, 0, cf.Z) -- on the map's ground (its top is y = 0)
		local g: any = { parts = {}, offsets = {}, centre = Vector2.new(cf.X, cf.Z), radius = math.max(size.X, size.Z) / 2 * scale, foot = foot, base = CFrame.identity }
		for _, p in box:GetChildren() do
			local b = p :: BasePart
			local off = foot:ToObjectSpace(b.CFrame)
			b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch, b.CastShadow = true, false, false, false, false
			b.Size *= scale
			b.Color = b.Color:Lerp(HAZE, haze)
			b.Parent = model
			table.insert(g.parts, b)
			table.insert(g.offsets, off.Rotation + off.Position * scale)
		end
		box:Destroy()
		table.insert(groups, g)
		return g
	end
	for _, p in template.Terrain:GetChildren() do
		if p:IsA("BasePart") and p.Name ~= "Ground" then
			add({ p }, MID, MID_HAZE)
		end
	end
	for _, poi in template.Pois:GetChildren() do
		local ps = {}
		for _, d in poi:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(ps, d)
			end
		end
		local g = add(ps, FAR, FAR_HAZE)
		g.out, g.spread = LANDMARK_OUT, LANDMARK_SPREAD
		local hive = poi:FindFirstChild("Hive") :: Model?
		if hive then -- its ships, flown by WorldMapView.ship like the map's
			local off = g.foot:ToObjectSpace(hive:GetPivot())
			g.fleet = { off = off, radius = hive:GetAttribute("Radius"), height = hive:GetAttribute("Height"), parts = {} }
			for i = 1, WorldMapView.SHIPS do
				g.fleet.parts[i] = part(model, WorldMapView.SHIP_SIZE * FAR, CFrame.new(O), Color3.fromRGB(90, 70, 55):Lerp(HAZE, FAR_HAZE))
				g.fleet.parts[i].CastShadow = false
			end
		end
	end

	-- Fog banks: flattened, see-through blobs, long side along the ring, overlapping so the ring has no gaps.
	local rng = Random.new(11)
	for _, radius in FOG_RINGS do
		local long = radius * 0.35
		local count = math.ceil(2 * math.pi * radius / (long * 0.6))
		for i = 1, count do
			local h = long * rng:NextNumber(0.15, 0.3)
			local cf = CFrame.new(O) * CFrame.Angles(0, (i + rng:NextNumber()) / count * 2 * math.pi, 0) * CFrame.new(radius, h * 0.2, 0)
			local bank = blob(model, Vector3.new(long * 0.4, h, long * rng:NextNumber(0.9, 1.2)), cf, HAZE)
			bank.Transparency = 0.5
			bank.CastShadow = false
		end
	end

	-- The horizon: jagged mountain ranges (wedges) and a few world trees, round the ring.
	local horizon = Instance.new("Model")
	horizon.Name = "Horizon"
	horizon.Parent = model
	local ROCK, BARK, LEAF = Color3.fromRGB(105, 110, 125), Color3.fromRGB(85, 60, 40), Color3.fromRGB(55, 105, 55)
	local SLOTS, TREES = 14, { [3] = true, [8] = true, [12] = true }
	for i = 1, SLOTS do
		local at = CFrame.new(O) * CFrame.Angles(0, (i + rng:NextNumber(-0.3, 0.3)) / SLOTS * 2 * math.pi, 0) * CFrame.new(HORIZON + rng:NextNumber(-200, 200), 0, 0)
		if TREES[i] then
			local h = rng:NextNumber(1400, 1900)
			blob(horizon, Vector3.new(140, h * 2, 140), at, BARK:Lerp(HAZE, HORIZON_HAZE)) -- the trunk, buried to its middle
			blob(horizon, Vector3.new(1300, 550, 1300), at * CFrame.new(0, h, 0), LEAF:Lerp(HAZE, HORIZON_HAZE))
			blob(horizon, Vector3.new(800, 400, 800), at * CFrame.new(0, h + 250, 0), LEAF:Lerp(HAZE, HORIZON_HAZE))
		else
			-- A range: a cluster of sharp peaks and one long slope running off to a side. Each peak is two wedges
			-- back to back with the ridge pointing at the turtle (local x), so from the deck it shows as a triangle.
			local w, h = rng:NextNumber(700, 1300), rng:NextNumber(650, 1000)
			local lit, shade = ROCK:Lerp(Color3.new(1, 1, 1), 0.12):Lerp(HAZE, HORIZON_HAZE), ROCK:Lerp(Color3.new(0, 0, 0), 0.12):Lerp(HAZE, HORIZON_HAZE)
			local side = rng:NextNumber() < 0.5 and 0 or math.pi
			local slope = at * CFrame.Angles(0, side, 0) -- its high end in the cluster, falling away along the ring
			local sh = h * rng:NextNumber(0.6, 0.85)
			blob(horizon, Vector3.new(w, sh, w * 2.5), slope * CFrame.new(0, sh / 2 - 20, -w * 1.25), lit:Lerp(shade, 0.5), Enum.MeshType.Wedge)
			for k = 1, rng:NextInteger(4, 6) do
				local ph = k == 1 and h or h * rng:NextNumber(0.4, 0.85)
				local b = ph * rng:NextNumber(0.6, 0.95) -- half the base: steep, like the sketch's peaks
				local peak = at * CFrame.new(rng:NextNumber(-0.3, 0.3) * w, ph / 2 - 20, rng:NextNumber(-0.6, 0.6) * w) * CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0)
				blob(horizon, Vector3.new(b * 1.5, ph, b), peak * CFrame.new(0, 0, -b / 2), shade, Enum.MeshType.Wedge)
				blob(horizon, Vector3.new(b * 1.5, ph, b), peak * CFrame.new(0, 0, b / 2) * CFrame.Angles(0, math.pi, 0), lit, Enum.MeshType.Wedge)
			end
		end
	end
	-- How far out the horizon must go to clear the sky wall: from its nearest part (its box's nearest point to the turtle).
	local behind, nearest = {}, math.huge
	for _, p in horizon:GetChildren() do
		local b = p :: BasePart
		behind[b] = true
		local half = b.Size * (b:FindFirstChildOfClass("SpecialMesh") :: SpecialMesh).Scale / 2
		local to = b.CFrame:PointToObjectSpace(Vector3.new(O.X, b.Position.Y, O.Z))
		nearest = math.min(nearest, (to - to:Max(-half):Min(half)).Magnitude)
	end
	local push = math.max(1, WALL * 1.02 / nearest) -- 1.02: the wall's corners stick out 1%
	-- The forest ring: hills half buried, each wooded with clumps of canopy sitting on its curve.
	for i = 1, 18 do
		local at = CFrame.new(O) * CFrame.Angles(0, (i + rng:NextNumber(-0.35, 0.35)) / 18 * 2 * math.pi, 0) * CFrame.new(FOREST + rng:NextNumber(-150, 150), 0, 0)
		local a, h, c = rng:NextNumber(250, 450), rng:NextNumber(120, 260), rng:NextNumber(300, 500) -- half-sizes: radial, height, along the ring
		blob(horizon, Vector3.new(a, h, c) * 2, at, Color3.fromRGB(95, 130, 60):Lerp(HAZE, FOREST_HAZE))
		for _ = 1, rng:NextInteger(8, 16) do
			local x, z = rng:NextNumber(-0.8, 0.8), rng:NextNumber(-0.8, 0.8)
			local up = 1 - x * x - z * z
			if up > 0.05 then
				local s = rng:NextNumber(50, 110)
				local leaf = Color3.fromRGB(40, 85, 40):Lerp(Color3.fromRGB(80, 110, 45), rng:NextNumber())
				blob(horizon, Vector3.new(s, s * 0.7, s), at * CFrame.new(x * a, h * math.sqrt(up), z * c), leaf:Lerp(HAZE, FOREST_HAZE))
			end
		end
	end
	for _, p in horizon:GetChildren() do -- out to FAR_OUT times the distance, FAR_OUT times the size
		local out = if behind[p] then FAR_OUT * push else FAR_OUT
		local b = p :: BasePart
		local mesh = b:FindFirstChildOfClass("SpecialMesh") :: SpecialMesh
		local size = b.Size * mesh.Scale * out
		local cf = b.CFrame
		b:Destroy()
		blob(horizon, size, cf.Rotation + O + (cf.Position - O) * out, b.Color, mesh.MeshType).CastShadow = false
	end
	local wallR, bottom = WALL * FAR_OUT, 0
	for _, row in WALL_ROWS do
		local size = Vector3.new(10, (row.top - bottom) * wallR, 2 * wallR * math.tan(math.pi / WALL_SIDES))
		for i = 1, WALL_SIDES do
			local cf = CFrame.new(O) * CFrame.Angles(0, i / WALL_SIDES * 2 * math.pi, 0) * CFrame.new(wallR, bottom * wallR + size.Y / 2, 0)
			local pane = blob(model, size, cf, Color3.new():Lerp(row.color, WALL_GLOW), Enum.MeshType.Brick)
			pane.Material = Enum.Material.Neon -- unlit, like the sky
			pane.Transparency = row.clear
			pane.CastShadow = false
		end
		bottom = row.top
	end
	horizon.WorldPivot = CFrame.new(O) -- PivotTo below turns the ring about the turtle
	for _, p in horizon:GetChildren() do
		(p :: BasePart).CastShadow = false
	end

	local lastPos, lastHeading
	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	local shipParts: { BasePart } = {}
	local shipCFrames: { CFrame } = {}
	local untilNext = 0
	local function layOut()
		local pos, heading = Journey.now()
		if pos == lastPos and heading == lastHeading then
			return
		end
		local turned = not lastHeading or (heading - lastHeading).Magnitude > 1e-3 -- rounding wobbles it on a straight trip
		lastPos, lastHeading = pos, heading
		local yaw = CFrame.Angles(0, math.atan2(heading.Y, heading.X), 0) -- turns the heading onto +x
		table.clear(parts)
		table.clear(cframes)
		for _, g in groups do
			local rel = g.centre - pos
			local flat = yaw * Vector3.new(rel.X, 0, rel.Y)
			local out = if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
			local base = CFrame.new(O + out * (NEAR + g.radius + flat.Magnitude * SPREAD * (g.spread or 1)) * (g.out or 1)) * yaw
			g.base = base
			for i, p in g.parts do
				table.insert(parts, p)
				table.insert(cframes, base * g.offsets[i])
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		if turned then -- moving parts makes the renderer rebuild them
			horizon:PivotTo(CFrame.new(O) * yaw)
		end
	end
	return function(dt: number)
		untilNext -= dt
		if untilNext <= 0 then
			untilNext = 1 / BAND_RATE
			layOut()
		end
		local t = os.clock()
		table.clear(shipParts)
		table.clear(shipCFrames)
		for _, g in groups do
			local f = g.fleet
			for i, p in if f then f.parts else {} do
				local cf = f.off * WorldMapView.ship(i, t, f.radius, f.height) -- map studs out from the city's foot
				table.insert(shipParts, p)
				table.insert(shipCFrames, g.base * (cf.Rotation + cf.Position * FAR))
			end
		end
		workspace:BulkMoveTo(shipParts, shipCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Opens the hub. onClose runs when the player backs out to the main menu; onFallback runs (after the hub closes)
-- when the world map says to play the lobby's own battle instead.
function Hub.open(onClose: () -> (), onFallback: () -> ())
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local camera = workspace.CurrentCamera

	local model = Instance.new("Model")
	model.Name = "Hub"
	local legs, head = buildTurtle(model)
	local centres = buildTower(model)
	-- Double size: everything built so far is the turtle and tower. Legs and floors are found again afterwards.
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local cf = p.CFrame
			p.Size *= S
			p.CFrame = cf.Rotation + O + (cf.Position - O) * S
		end
	end
	for _, l in legs do
		l.hip = l.p.CFrame * CFrame.new(0, 4.5 * S, 0)
	end
	for i, c in centres do
		centres[i] = O + (c - O) * S
	end
	local stepWorld = buildWorld(model)
	local stepBands = buildBands(model)
	stepBands(0)
	model.Parent = workspace

	local gui = Instance.new("ScreenGui")
	gui.Name = "Hub"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	local running = true
	local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()
	local hubRemote = ReplicatedStorage:WaitForChild("Hub") :: RemoteEvent

	local function close(after: () -> ())
		running = false
		RunService:UnbindFromRenderStep("HubWalk")
		ContextActionService:UnbindAction("HubBack")
		controls:Enable(true)
		hubRemote:FireServer(false) -- before `after`: the server only starts a mode for a player with no hero out
		gui:Destroy()
		model:Destroy()
		after()
	end

	-- Hidden while a full-screen page (the world map) is up, your hero standing still; show() brings it all back.
	local function setShown(on: boolean)
		gui.Enabled = on
		controls:Enable(on)
	end
	local function show()
		camera.CameraType = Enum.CameraType.Custom
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			camera.CameraSubject = hum -- the map moved the camera; CameraFollow sets it when the hero first arrives
		end
		setShown(true)
	end

	local back = Ui.plate(gui, UDim2.fromScale(0.07, 0.035), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(back, "< MENU", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	back.Activated:Connect(function()
		close(onClose)
	end)
	ContextActionService:BindAction("HubBack", function(_, state)
		if state == Enum.UserInputState.Begin and gui.Enabled then
			close(onClose)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonSelect) -- a gamepad can't click < MENU while it walks
	local title = Ui.text(gui, "ONSLAUGHT: ON THE ROAD", UDim2.fromScale(0.25, 0.035), UDim2.fromScale(0.72, 0.03), Ui.YELLOW)
	title.TextXAlignment = Enum.TextXAlignment.Right

	-- A sign in each room, over its open front: its name and what it's for. Seen only from near the room.
	for i, room in ROOMS do
		local anchor = part(model, Vector3.one, CFrame.new(centres[i] + Vector3.new(0, 8, 8) * S), Color3.new())
		anchor.Transparency = 1
		local sign = Instance.new("BillboardGui")
		sign.Size = UDim2.fromScale(14, 4) -- studs
		sign.MaxDistance = 30 * S
		sign.Parent = anchor
		Ui.text(sign, room.name, UDim2.fromScale(1, 0.4), UDim2.new(), Ui.YELLOW).TextXAlignment = Enum.TextXAlignment.Center
		local blurb = Ui.text(sign, room.blurb, UDim2.fromScale(1, 0.6), UDim2.fromScale(0, 0.4), Ui.WHITE, Enum.Font.GothamBold)
		blurb.TextWrapped = true
		blurb.TextXAlignment = Enum.TextXAlignment.Center
	end

	-- The things you use: a prompt (E, or a tap) on a prop, opening the page it stands for.
	local function prompt(room: number, at: Vector3, action: string, fn: () -> ())
		local anchor = part(model, Vector3.one, CFrame.new(centres[room] + at * S), Color3.new())
		anchor.Transparency = 1
		local p = Instance.new("ProximityPrompt")
		p.ActionText = action
		p.ObjectText = ROOMS[room].name
		p.HoldDuration = 0
		p.MaxActivationDistance = if action == "Open map" then 30 else 12 -- PROF: was 12 for all; the hero isn't doubled, so props sit further from it
		p.RequiresLineOfSight = false -- the anchors sit inside solid props
		p.Triggered:Connect(fn)
		p.Parent = anchor
	end
	prompt(1, Vector3.new(0, 4, 0), "Open map", function()
		setShown(false)
		WorldMapView.open(show, function()
			close(onFallback)
		end)
	end)
	prompt(4, Vector3.new(-3, 4.5, -8), "Factions", function()
		FactionPanel.open(playerGui)
	end)
	prompt(4, Vector3.new(6, 3.5, 1), "Lore", function()
		LoreBook.open(playerGui)
	end)
	prompt(5, Vector3.new(-6, 2, -6), "Choose hero", function()
		HeroSelect.open(playerGui, player:GetAttribute("Hero") or Heroes.default)
	end)

	-- Walk cycle: legs swing in diagonal pairs, the head nods; the world scrolls past. A hero that falls off the
	-- tower is put back on the lobby floor (its client owns it, so moving it here sticks).
	local t = 0
	local headHome = head.CFrame
	local home = CFrame.new(Config.Hub.spawn + Vector3.new(0, ROOT_Y, 0))
	RunService:BindToRenderStep("HubWalk", Enum.RenderPriority.Last.Value, function(dt)
		if not running or not gui.Enabled then
			return -- paused under the world map
		end
		t += dt
		local swing = Config.Hub.speed / 6 -- stride rate follows walking speed
		for _, l in legs do
			l.p.CFrame = l.hip * CFrame.Angles(0, 0, math.sin(t * swing + l.phase) * 0.35) * CFrame.new(0, -4.5 * S, 0)
		end
		head.CFrame = headHome * CFrame.new(0, math.sin(t * swing * 2) * 0.4 * S, 0)
		stepWorld(dt)
		stepBands(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and root.Position.Y < O.Y + DECK * S - 6 then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = home
		end
	end)

	gui.Parent = playerGui
	show()
	hubRemote:FireServer(true) -- your hero arrives on the lobby floor
end

return Hub
