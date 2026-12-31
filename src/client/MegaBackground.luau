-- The background system's bands (Background.luau) round Revelation's mega map, 60,000 x 52,000 studs: mid ground, parallax, landmarks,
-- forest, sky wall and horizon, with fog between them. A battle's own would stand in the middle of it, so these follow its edges, each
-- band a set way past them and as big as it must be to be seen from the middle. BattleBackground.client.luau shows it.
-- Nothing in it moves but the ships round the landmark you're at: you can't come nearer than the map's edge, so that needn't follow you.
local Background = require(script.Parent.Background)
local HiveCity = require(script.Parent.HiveCity)
local WorldMapView = require(script.Parent.WorldMapView)

local MegaBackground = {}

-- How far past the map's edges each band's middle lies, in studs.
local MID, LANDMARKS, FOREST, WALL, HORIZON = 5000, 11000, 19000, 31500, 54000 -- the map camera (V) goes 31,000 past an edge, zoomed right out
local FOG = { { out = 1600, high = 500 }, { out = 8500, high = 1100 }, { out = 14000, high = 1600 }, { out = 28000, high = 2600 } } -- before each band
MegaBackground.REACH = 90000 -- how far the ground goes from the middle
local HILLS, RUINS, WOODS, PEAKS, TREES = 48, 36, 40, 16, 5 -- how many go round; every TREES-th of the peaks is a world tree
local MID_HAZE, LANDMARK_HAZE, FOREST_HAZE = 0.25, 0.4, 0.5 -- less than a battle's: the air over such distances adds its own
local HOME, FAR = 1600, 260 -- studs for each stud of the world map: the landmark you're at, and the others
-- A hive city is 1,500 to 2,500 homes on the world map, most of them walled in by others. At these distances fewer and bigger homes
-- piled the same way have the same outline, and only the ones that show are made. The one you're at is this mode's own (HiveCity.luau).
local FAR_HOMES = 140
local SHIP = 400 -- times the size of the world map's ships
local CLEAR = 3000 -- from the map's edge to the core of the city you're at
local HORIZON_SIZE = 20 -- times the size Background draws its mountains at

-- The spot `share` (0 to 1) of the way round the line `out` studs past the edges of a map `half` wide and deep; +x points away from the map.
function MegaBackground.along(half: Vector2, out: number, share: number): CFrame
	local at = share % 1 * (4 * (half.X + half.Y) + 2 * math.pi * out)
	for i = 0, 3 do
		local away, side = half.X, half.Y -- from the middle to this edge, and half its length
		if i % 2 == 1 then
			away, side = side, away
		end
		local turn = CFrame.Angles(0, -i * math.pi / 2, 0)
		if at < 2 * side then
			return turn * CFrame.new(away + out, 0, at - side)
		end
		at -= 2 * side
		if at < math.pi / 2 * out then
			return turn * CFrame.new(away, 0, side) * CFrame.Angles(0, -at / out, 0) * CFrame.new(out, 0, 0)
		end
		at -= math.pi / 2 * out
	end
	return CFrame.new(half.X + out, 0, -half.Y) -- rounding, at the very end
end

-- Builds it into `model`. O: the map's middle, on the ground. half: half its width and depth. id: the landmark you're at, past the -z
-- edge, behind the capital it belongs to (MegaLayout.luau). place: where that is on the world map; the others lie in their true directions from it.
-- pause: called between pieces; it may yield, so the build is spread over frames. Returns what flies the ships, to call every frame.
function MegaBackground.build(model: Model, O: Vector3, half: Vector2, id: string, place: Vector2, pause: () -> ()): () -> ()
	local rng = Random.new(11)
	local function put(size: Vector3, cf: CFrame, color: Color3, haze: number, shape: (Enum.MeshType | Enum.PartType)?): Part -- cf: from O. An ellipsoid if no shape is said
		local p
		if shape == Enum.MeshType.Brick and math.max(size.X, size.Y, size.Z) <= 2048 then
			p = Background.part(model, size, cf + O, color:Lerp(Background.HAZE, haze)) -- no mesh needed
		elseif shape == Enum.PartType.Cylinder or shape == Enum.PartType.Ball then
			p = Background.part(model, size, cf + O, color:Lerp(Background.HAZE, haze), shape)
		else
			p = Background.blob(model, size, cf + O, color:Lerp(Background.HAZE, haze), shape)
		end
		p.CastShadow, p.CanTouch = false, false
		pause()
		return p
	end
	local function round(out: number, i: number, n: number, loose: number): CFrame -- the i-th of n spots round the map, a little out of line
		return MegaBackground.along(half, out, (i + rng:NextNumber(-loose, loose)) / n)
	end

	-- The landmarks, the one you're at first: nothing else stands in it.
	local template = WorldMapView.template()
	local taken: { { at: Vector3, r: number } } = {}
	local function free(at: Vector3, r: number): boolean
		for _, t in taken do
			if ((t.at - at) * Vector3.new(1, 0, 1)).Magnitude < t.r + r then
				return false
			end
		end
		return true
	end
	-- A pile's own way to make parts: its middle at `at`, each of its studs `size`.
	local function piled(at: CFrame, size: number, haze: number)
		return function(s: Vector3, cf: CFrame, color: Color3, shape: any, look: string?)
			local p = put(s * size, at * (cf.Rotation + cf.Position * size), color, if look == "glow" then 0 else haze, shape)
			if look == "glow" then
				p.Material = Enum.Material.Neon
			elseif look == "tower" then
				p.Material, p.MaterialVariant = Enum.Material.Concrete, HiveCity.MATERIAL
			end
		end
	end

	-- This mode's hive city, whichever landmark you're at, piled as that one is.
	local home = template.Locations:FindFirstChild(id) :: Model?
	local own = home and home:FindFirstChild("Hive")
	local cityRng = Random.new(if own then own:GetAttribute("Seed") else HiveCity.SEED)
	local plan = HiveCity.plan(cityRng, HOME)
	local city = CFrame.new(0.33 * half.X, 0, -(half.Y + CLEAR + plan.radius)) * CFrame.Angles(0, math.pi, 0) -- (its lit side is its -z)
	table.insert(taken, { at = city.Position, r = plan.radius * 1.1 })
	local build = piled(city, plan.size, MID_HAZE)
	HiveCity.build(function(s, cf, ...)
		local out = CLEAR + plan.radius + cf.Z * plan.size -- past the map's edge
		if out > 700 and out < WALL - 700 then -- the homes scattered round its foot stay off the map, and inside the sky wall
			build(s, cf, ...)
		end
	end, plan.homes, cityRng, pause)
	local ships, cframes = {}, table.create(WorldMapView.SHIPS)
	for i = 1, WorldMapView.SHIPS do
		ships[i] = put(WorldMapView.SHIP_SIZE * SHIP, city, Color3.fromRGB(90, 70, 55), MID_HAZE, Enum.MeshType.Brick)
	end
	local function fly()
		for i = 1, #ships do
			local ship = WorldMapView.ship(i, os.clock() / 2, plan.radius * 0.38, plan.radius * 1.5) -- close in, so none comes over the map
			cframes[i] = city * ship + O
		end
		workspace:BulkMoveTo(ships, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	for _, location in template.Locations:GetChildren() do
		if location == home then
			continue
		end
		local cf, box = (location :: Model):GetBoundingBox()
		local r = math.max(box.X, box.Z) / 2 * FAR
		local way = Vector3.new(cf.X - place.X, 0, cf.Z - place.Y).Unit
		local spot
		repeat -- on along the ring, if another is in the way
			spot = way * math.min((half.X + LANDMARKS) / math.max(math.abs(way.X), 1e-6), (half.Y + LANDMARKS) / math.max(math.abs(way.Z), 1e-6))
			way = CFrame.Angles(0, 0.05, 0) * way
		until free(spot, r)
		table.insert(taken, { at = spot, r = r })
		local at, hive = CFrame.new(spot), location:FindFirstChild("Hive") :: Model?
		if hive then
			local size = WorldMapView.HIVE_SCALE * (hive:GetAttribute("Homes") / FAR_HOMES) ^ (1 / 3) * FAR -- a pile is as wide as the cube root of its homes
			HiveCity.pile(piled(at, size, LANDMARK_HAZE), FAR_HOMES, Random.new(hive:GetAttribute("Seed")), pause)
		else
			local foot = CFrame.new(cf.X, 0, cf.Z)
			for _, d in location:GetDescendants() do
				if d:IsA("BasePart") then
					local off = foot:ToObjectSpace(d.CFrame)
					local ball = d:IsA("Part") and d.Shape == Enum.PartType.Ball
					put(d.Size * FAR, at * (off.Rotation + off.Position * FAR), d.Color, LANDMARK_HAZE, if ball then Enum.MeshType.Sphere else Enum.MeshType.Brick)
				end
			end
		end
	end

	-- The mid ground: the world map's hills, waters and ruins, in its colours.
	local look = {}
	for _, p in template.Terrain:GetChildren() do
		look[p.Name] = look[p.Name] or (p :: BasePart).Color
	end
	for i = 1, HILLS do
		local long, deep = rng:NextNumber(2600, 4600), rng:NextNumber(1500, 2400) -- half-sizes
		local at = round(MID + rng:NextNumber(-900, 2200), i, HILLS, 0.35)
		if free(at.Position, long) then
			if i % 6 == 0 then
				put(Vector3.new(deep * 2, 30, long * 2), at + Vector3.new(0, 14, 0), look.Water, MID_HAZE)
			else
				put(Vector3.new(deep * 2, rng:NextNumber(1400, 3400), long * 2), at * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0), look.Hill, MID_HAZE)
			end
		end
	end
	for i = 1, RUINS do -- in threes, leaning
		local at = round(MID - 2300, i // 3 * 3 + i % 3 * 0.12, RUINS, 0.03)
		if free(at.Position, 600) then
			local wide, high = rng:NextNumber(260, 480), rng:NextNumber(500, 1500)
			put(Vector3.new(wide, high, wide), at * CFrame.new(0, high * 0.4, 0) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 3), rng:NextNumber(-0.2, 0.2)), look.Rubble, MID_HAZE, Enum.MeshType.Brick)
		end
	end

	-- The forest: half-buried hills, their canopy on the top and the side to the map, all that's ever seen of them.
	for i = 1, WOODS do
		local at = round(FOREST + rng:NextNumber(-1500, 1500), i, WOODS, 0.3)
		local deep, high, long = rng:NextNumber(2600, 4200), rng:NextNumber(1900, 3600), rng:NextNumber(4500, 7000)
		if free(at.Position, long * 0.7) then
			put(Vector3.new(deep, high, long) * 2, at, Color3.fromRGB(95, 130, 60), FOREST_HAZE)
			for k = 1, 9 do
				local x, z = rng:NextNumber(-0.7, 0.1), (k - 5 + rng:NextNumber(-0.4, 0.4)) / 5.6
				local up = 1 - x * x - z * z
				if up > 0.05 then
					local s = rng:NextNumber(1500, 2600)
					put(Vector3.new(s, s * 0.7, s), at * CFrame.new(x * deep, high * math.sqrt(up), z * long), Color3.fromRGB(40, 85, 40):Lerp(Color3.fromRGB(80, 110, 45), rng:NextNumber()), FOREST_HAZE)
				end
			end
		end
	end

	-- Fog: long low banks lying along the edges, overlapping. Few and long: every layer of see-through parts is drawn over the last.
	for _, f in FOG do
		local n = math.ceil((4 * (half.X + half.Y) + 2 * math.pi * f.out) / 6500)
		for i = 1, n do
			put(Vector3.new(f.high * 3, f.high * rng:NextNumber(0.8, 1.3), rng:NextNumber(10000, 13000)), round(f.out, i, n, 0.2), Background.HAZE, 0).Transparency = 0.5
		end
	end

	-- The sky wall round it all: a pane to each edge and three to each corner, meeting at their ends. Each row's top is as steep to look up at as in a battle.
	local panes: { { cf: CFrame, wide: number } } = {}
	local bend = 2 * WALL * math.tan(math.pi / 16)
	for i = 0, 3 do
		local turn = CFrame.Angles(0, -i * math.pi / 2, 0)
		local away, side = half.X, half.Y
		if i % 2 == 1 then
			away, side = side, away
		end
		table.insert(panes, { cf = turn * CFrame.new(away + WALL, 0, 0), wide = 2 * side + bend })
		for k = 1, 3 do
			table.insert(panes, { cf = turn * CFrame.new(away, 0, side) * CFrame.Angles(0, -k * math.pi / 8, 0) * CFrame.new(WALL, 0, 0), wide = bend })
		end
	end
	local far, bottom = (half.X + half.Y) / 2 + WALL, 0
	for _, row in Background.WALL_ROWS do
		for _, pane in panes do
			local p = put(Vector3.new(10, (row.top - bottom) * far, pane.wide), pane.cf + Vector3.new(0, (row.top + bottom) / 2 * far, 0), Color3.new():Lerp(row.color, Background.WALL_GLOW), 0, Enum.MeshType.Brick)
			p.Material = Enum.Material.Neon -- unlit, like the sky
			p.Transparency = row.clear
		end
		bottom = row.top
	end

	-- The horizon, behind it.
	for i = 1, PEAKS do
		local at = round(HORIZON, i, PEAKS, 0.2)
		local function grown(size: Vector3, cf: CFrame, color: Color3, shape: Enum.MeshType?) -- cf: from `at`
			put(size * HORIZON_SIZE, at * (cf.Rotation + cf.Position * HORIZON_SIZE), color, 0, shape)
		end
		;(if i % TREES == 0 then Background.worldTree else Background.mountains)(grown, CFrame.identity, rng)
	end

	local nextShip = 0
	return function()
		local t = os.clock()
		if t >= nextShip then
			nextShip = t + 1 / 20
			fly()
		end
	end
end

return MegaBackground
