-- The background system: the far scenery round a place on the Onslaught world map, in bands from near to far: mid
-- ground, parallax (battles only: the landmark you're at), landmarks, forest, sky wall and horizon, with fog banks
-- between them. The hub shows it round the turtle (Hub.luau) and battles round the landmark they're fought at
-- (BattleBackground.client.luau). Revelation's mega map has the same bands laid out for its size (MegaBackground.luau).
local WorldMapView = require(script.Parent.WorldMapView)

local Background = {}

-- The two near bands come from the world map, laid out around where you are on it, turned so your heading is +x:
-- the map's terrain (hills, rubble, water) is the mid ground, its Locations the landmarks behind.
-- A thing d map studs away sits NEAR + its own radius + d * SPREAD studs out, so nothing lands on the road.
local NEAR = 220
local SPREAD = 3 -- studs per map stud of distance
local MID, FAR = 4, 24 -- how much bigger than on the map the terrain and the Locations are drawn
-- The parallax band: a battle's own landmark. It moves with the camera, so you never get any nearer to it. It looks as
-- it would from the middle of the map if it stood against the map's edge, this many times bigger than the others: size
-- 1, 2 or 3.
local HOME_SIZES = { 2, 4, 8 }
local HOME_SIZE = HOME_SIZES[2]
-- It's really this many times further out and bigger again (so it looks the same), or following the camera to the far
-- side of the map would drag it onto the battlefield.
local PARALLAX_OUT = 2.4
local PARALLAX_STEP = 4 -- studs the camera moves before it follows: a pixel or two at that distance, and it's thousands of parts
local LANDMARK_OUT = 10 -- the landmarks (Locations) sit this many times further out than that, well behind the mid ground
local LANDMARK_SPREAD = 0.5 -- and closer together: their share of the distance that grows with map distance is cut to this
-- The forest and mountain rings are built at their old size and distance, then scaled up this much about the
-- turtle, so they stay behind the landmarks. Parts are capped at 2048 studs, so big blobs grow by their mesh.
local FAR_OUT = 10
-- Fog: the further band is washed further toward HAZE, and rings of low fog banks lie between the bands.
local HAZE = Color3.fromRGB(215, 200, 180) -- near the battle map's Atmosphere colour (World.luau)
local MID_HAZE, FAR_HAZE = 0.3, 0.55
-- The horizon band: world trees and mountains in a ring this far out, too far to move as you travel. It turns with
-- the turtle so they keep their places in the world; they aren't on the map.
local HORIZON = 2600 -- times FAR_OUT
local HORIZON_HAZE = 0.75
-- Between the landmarks and the mountains: a ring of rolling hills under forest, like the mountains turning with
-- the turtle. A fog ring sits either side of it.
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

-- How a place shows the bands. near, midSpread: NEAR and SPREAD for the mid ground. midOut: the mid ground is
-- pushed out and drawn this many times bigger. fog: the fog rings' radii, in studs.
Background.HUB = { near = 2 * NEAR, midSpread = SPREAD, midOut = 1, fog = { 420, 900, 1900, 12000, 23500 } } -- past the convoy, past most of the mid ground, before the landmarks, before the forest, before the mountains
-- A battle map is up to 2400 studs square (1700 to a corner) and the great dragon turtle stands off its edge (to 2080
-- studs out), so its mid ground and first fog start past that and end before the landmarks. shortcut: fixed; raise near * midOut and the first fog ring for a bigger battle map.
Background.BATTLE = { near = 360, midSpread = 0.5, midOut = 6, fog = { 2340, 3800, 12000, 23500 } }

function Background.part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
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
function Background.blob(parent: Instance, size: Vector3, cf: CFrame, color: Color3, shape: Enum.MeshType?): Part
	local grow = math.ceil(math.max(size.X, size.Y, size.Z) / 2048) -- past a part's limit the mesh makes up the rest
	local p = Background.part(parent, size / grow, cf, color)
	local m = Instance.new("SpecialMesh")
	m.MeshType = shape or Enum.MeshType.Sphere
	m.Scale = Vector3.one * grow
	m.Parent = p
	return p
end
local part, blob = Background.part, Background.blob

-- The ground out past the mountains (or `reach` studs each way), its top at `origin`: a part is at most 2048 across, so its mesh stretches it.
function Background.ground(model: Model, origin: Vector3, color: Color3, reach: number?): Part
	local ground = part(model, Vector3.new(2048, 1, 2048), CFrame.new(origin + Vector3.new(0, -0.5, 0)), color)
	ground.CastShadow = false
	local stretch = Instance.new("SpecialMesh")
	stretch.MeshType = Enum.MeshType.Brick
	local across = 2 * (reach or HORIZON * FAR_OUT) / 2048 + 4
	stretch.Scale = Vector3.new(across, 1, across)
	stretch.Parent = ground
	return ground
end

Background.HAZE, Background.WALL_ROWS, Background.WALL_GLOW = HAZE, WALL_ROWS, WALL_GLOW

-- One piece of the horizon, standing at `at` with +x away from the turtle: a world tree, or a mountain range. put: makes each part.
type Put = (size: Vector3, cf: CFrame, color: Color3, shape: Enum.MeshType?) -> ()
local ROCK, BARK, LEAF = Color3.fromRGB(105, 110, 125), Color3.fromRGB(85, 60, 40), Color3.fromRGB(55, 105, 55)
function Background.worldTree(put: Put, at: CFrame, rng: Random)
	local h = rng:NextNumber(1400, 1900)
	put(Vector3.new(140, h * 2, 140), at, BARK:Lerp(HAZE, HORIZON_HAZE)) -- the trunk, buried to its middle
	put(Vector3.new(1300, 550, 1300), at * CFrame.new(0, h, 0), LEAF:Lerp(HAZE, HORIZON_HAZE))
	put(Vector3.new(800, 400, 800), at * CFrame.new(0, h + 250, 0), LEAF:Lerp(HAZE, HORIZON_HAZE))
end
-- A range: a cluster of sharp peaks and one long slope running off to a side. Each peak is two wedges
-- back to back with the ridge pointing at the turtle (local x), so from the deck it shows as a triangle.
function Background.mountains(put: Put, at: CFrame, rng: Random)
	local w, h = rng:NextNumber(700, 1300), rng:NextNumber(650, 1000)
	local lit, shade = ROCK:Lerp(Color3.new(1, 1, 1), 0.12):Lerp(HAZE, HORIZON_HAZE), ROCK:Lerp(Color3.new(0, 0, 0), 0.12):Lerp(HAZE, HORIZON_HAZE)
	local side = rng:NextNumber() < 0.5 and 0 or math.pi
	local slope = at * CFrame.Angles(0, side, 0) -- its high end in the cluster, falling away along the ring
	local sh = h * rng:NextNumber(0.6, 0.85)
	put(Vector3.new(w, sh, w * 2.5), slope * CFrame.new(0, sh / 2 - 20, -w * 1.25), lit:Lerp(shade, 0.5), Enum.MeshType.Wedge)
	for k = 1, rng:NextInteger(4, 6) do
		local ph = k == 1 and h or h * rng:NextNumber(0.4, 0.85)
		local b = ph * rng:NextNumber(0.6, 0.95) -- half the base: steep, like the sketch's peaks
		local peak = at * CFrame.new(rng:NextNumber(-0.3, 0.3) * w, ph / 2 - 20, rng:NextNumber(-0.6, 0.6) * w) * CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0)
		put(Vector3.new(b * 1.5, ph, b), peak * CFrame.new(0, 0, -b / 2), shade, Enum.MeshType.Wedge)
		put(Vector3.new(b * 1.5, ph, b), peak * CFrame.new(0, 0, b / 2) * CFrame.Angles(0, math.pi, 0), lit, Enum.MeshType.Wedge)
	end
end

-- The mid ground and landmarks (see NEAR above): copies of the world map's parts, scaled up. Returns the function
-- that lays them out around your map position (at most BAND_RATE times a second, and only when it
-- has changed: the hive cities are thousands of parts) and flies the hive cities' ships (every frame).
-- O: the middle of it all, on the ground. now: your place on the map and the way you face (Journey.now's shape).
-- view: Background.HUB or Background.BATTLE. home: the landmark you're at, to show in the
-- parallax band instead of out with the rest: from O its near (-z) side looks to touch `edge`.
local BAND_RATE = 4
function Background.build(model: Model, O: Vector3, now: () -> (Vector2, Vector2), view: typeof(Background.HUB), home: { id: string, edge: Vector3, extra: number? }?, pause: (() -> ())?): (number) -> ()
	local template = WorldMapView.template() -- its cities coated into hives
	local groups = {}
	local fleets = {} -- the groups with ships
	local shipParts: { BasePart } = {} -- every ship, fleet by fleet
	local homeGroup: any = nil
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
			local size = b.Size * scale
			local grow = math.ceil(math.max(size.X, size.Y, size.Z) / 2048)
			if grow > 1 then -- past a part's limit a mesh makes up the rest, as in blob
				local ball = b:IsA("Part") and b.Shape == Enum.PartType.Ball
				if ball then
					size = Vector3.one * math.min(size.X, size.Y, size.Z) -- how wide a ball part is drawn
				end
				local m = Instance.new("SpecialMesh")
				m.MeshType = if ball then Enum.MeshType.Sphere else Enum.MeshType.Brick
				m.Scale = Vector3.one * grow
				m.Parent = b
			end
			b.Size = size / grow
			b.Color = b.Color:Lerp(HAZE, haze)
			b.Parent = model
			table.insert(g.parts, b)
			table.insert(g.offsets, off.Rotation + off.Position * scale)
		end
		box:Destroy()
		table.insert(groups, g)
		return g
	end
	local rest = pause or function() end -- called between pieces: it may yield, so a build during play is spread over frames
	for _, p in template.Terrain:GetChildren() do
		rest()
		if p:IsA("BasePart") and p.Name ~= "Ground" then
			local g = add({ p }, MID * view.midOut, MID_HAZE)
			g.radius /= view.midOut -- layOut pushes it out again
			g.near, g.spread, g.out = view.near, view.midSpread, view.midOut
		end
	end
	for _, location in template.Locations:GetChildren() do
		rest()
		local ps = {}
		for _, d in location:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(ps, d)
			end
		end
		local own = home ~= nil and location.Name == home.id
		local scale, haze = if own then FAR * HOME_SIZE * PARALLAX_OUT else FAR, if own then MID_HAZE else FAR_HAZE
		local g = add(ps, scale, haze)
		if home and own then
			g.at = O + (home.edge - O) * Vector3.new(PARALLAX_OUT, 1, PARALLAX_OUT) + Vector3.new(0, 0, g.radius)
			homeGroup = g
		end
		g.near, g.spread, g.out = NEAR, SPREAD * LANDMARK_SPREAD, LANDMARK_OUT
		local hive = location:FindFirstChild("Hive") :: Model?
		if hive then -- its ships, flown by WorldMapView.ship like the map's
			local off = g.foot:ToObjectSpace(hive:GetPivot())
			g.fleet = { off = off, scale = scale, radius = hive:GetAttribute("Radius"), height = hive:GetAttribute("Height"), parts = {} }
			for i = 1, WorldMapView.SHIPS do
				g.fleet.parts[i] = part(model, WorldMapView.SHIP_SIZE * scale, CFrame.new(O), Color3.fromRGB(90, 70, 55):Lerp(HAZE, haze))
				g.fleet.parts[i].CastShadow = false
				table.insert(shipParts, g.fleet.parts[i])
			end
			table.insert(fleets, g)
		end
	end

	-- Fog banks: flattened, see-through blobs, long side along the ring, overlapping so the ring has no gaps.
	-- Wrap the two near fog bands around a stadium with the original end radii.
	local extra = if home then home.extra or 0 else 0
	local rng = Random.new(11)
	for _, radius in view.fog do
		local long = radius * 0.35
		local span = if radius < 10000 then extra else 0
		local perimeter = 2 * math.pi * radius + 4 * span
		local count = math.ceil(perimeter / (long * 0.6))
		for i = 1, count do
			local h = long * rng:NextNumber(0.15, 0.3)
			local d = (i-1+rng:NextNumber()) / count * perimeter
			local sign = if d < perimeter/2 then 1 else -1
			d %= perimeter/2
			local cf
			if d < 2*span then
				cf = CFrame.new(O + Vector3.new(sign*(d-span),h*.2,sign*radius)) * CFrame.Angles(0,math.pi/2,0)
			else
				local angle = (d-2*span)/radius-math.pi/2
				cf = CFrame.new(O + Vector3.new(sign*span,0,0)) * CFrame.Angles(0,angle,0) * CFrame.new(sign*radius,h*.2,0)
			end
			local bank = blob(model, Vector3.new(long * 0.4, h, long * rng:NextNumber(0.9, 1.2)), cf, HAZE)
			bank.Transparency = 0.5
			bank.CastShadow = false
			rest()
		end
	end

	-- The horizon: jagged mountain ranges (wedges) and a few world trees, round the ring.
	local horizon = Instance.new("Model")
	horizon.Name = "Horizon"
	horizon.Parent = model
	local function put(size, cf, color, shape)
		blob(horizon, size, cf, color, shape)
	end
	local SLOTS, TREES = 14, { [3] = true, [8] = true, [12] = true }
	for i = 1, SLOTS do
		rest()
		local at = CFrame.new(O) * CFrame.Angles(0, (i + rng:NextNumber(-0.3, 0.3)) / SLOTS * 2 * math.pi, 0) * CFrame.new(HORIZON + rng:NextNumber(-200, 200), 0, 0)
		;(if TREES[i] then Background.worldTree else Background.mountains)(put, at, rng)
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
		rest()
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
		rest()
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
	local shipCFrames: { CFrame } = {}
	local untilNext = 0
	local follow = Vector3.zero -- how far the parallax band has moved with the camera
	local function layOut()
		local pos, heading = now()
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
			local at = g.at or O + out * (g.near + g.radius + flat.Magnitude * g.spread) * g.out
			if extra>0 and not g.at then
				-- Move each cluster to the nearest point beyond the widened footprint.
				local dx=at.X-O.X
				at += Vector3.new(math.clamp(dx/1800,-1,1)*extra,0,0)
			end
			if homeGroup and g.out == LANDMARK_OUT and g ~= homeGroup then -- further out, if the landmark you're at is in the way
				while (at - homeGroup.at).Magnitude < homeGroup.radius + g.radius do
					at += out * 200
				end
			end
			local base = CFrame.new(if g == homeGroup then at + follow else at) * yaw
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
	local nextShip=0
	return function(dt: number)
		untilNext -= dt
		if untilNext <= 0 then
			untilNext = 1 / BAND_RATE
			layOut()
		end
		if homeGroup then
			local away = (workspace.CurrentCamera.CFrame.Position - O) * Vector3.new(1, 0, 1) -- its foot stays on the ground
			if (away - follow).Magnitude >= PARALLAX_STEP then
				follow = away
				homeGroup.base = homeGroup.base.Rotation + homeGroup.at + follow
				table.clear(cframes)
				for i, off in homeGroup.offsets do
					cframes[i] = homeGroup.base * off
				end
				workspace:BulkMoveTo(homeGroup.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end
		local t = os.clock()
		if t<nextShip or #shipParts==0 then return end
		nextShip=t+1/30
		local n = 0
		for _, g in fleets do
			local f = g.fleet
			for i = 1, #f.parts do
				local cf = f.off * WorldMapView.ship(i, t, f.radius, f.height) -- map studs out from the city's foot
				n += 1
				shipCFrames[n] = g.base * (cf.Rotation + cf.Position * f.scale)
			end
		end
		workspace:BulkMoveTo(shipParts, shipCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return Background
