-- A hiveliner's shape (docs/revelation-plan.md section 2): three steel rings end to end, open at both ends, blue light in the joints
-- between them, a city and fields round the inside, a helium tank in each ring, and floor doors in the middle one. Its nose is -z and
-- its middle 0, 0, 0. shortcut: plain parts, about 640 and 270 for its guns; a real mesh once the look is settled.
local HiveGuns = require(game:GetService("ReplicatedStorage").Shared.HiveGuns)

local Shared = game:GetService("ReplicatedStorage").Shared
local Layout = require(Shared.MegaLayout)
local March = require(Shared.March)

local HivelinerModel = {}

-- The numbers below are a hive at full size; `scaled` and SCALE make everything that leaves this file its real size.
local SCALE = HiveGuns.SCALE
local function scaled(cf: CFrame): CFrame
	return cf.Rotation + cf.Position * SCALE
end
local R, SIDES = 1080, 24 -- flat plates round a ring
local RING = 2160 -- from one ring's middle to the next
local PLATE = 2040 -- a plate's length: a part is at most 2048
local WIDE = 2 * R * math.tan(math.pi / SIDES) * 1.01
HivelinerModel.DOOR = { width = WIDE / 2 * SCALE, length = 600 * SCALE, floor = -(R - 40) * SCALE } -- each of the two doors; the height of the hold's floor

-- Where its six Elder Shellrazers stand on that floor (z), noses forward: three in the front ring, three in the rear, clear of the doors.
HivelinerModel.PARKED = { -RING - 600, -RING, -RING + 600, RING - 600, RING, RING + 600 }
for i, z in HivelinerModel.PARKED do
	HivelinerModel.PARKED[i] = z * SCALE
end

local STEEL, DARK, PALE = Color3.fromRGB(88, 94, 102), Color3.fromRGB(46, 50, 56), Color3.fromRGB(150, 156, 160)
local BLUE, HONEY = Color3.fromRGB(70, 170, 255), Color3.fromRGB(255, 176, 60)
local FIELD, BRICK = Color3.fromRGB(96, 104, 62), Color3.fromRGB(120, 112, 104)

-- Every part: { size, cf, color, neon, shape, inside (only drawn from near) }. team: the colour of its bands.
function HivelinerModel.parts(team: Color3)
	local out = {}
	local function put(size: Vector3, cf: CFrame, color: Color3, neon: boolean?, shape: string?, inside: boolean?)
		table.insert(out, { size = size * SCALE, cf = scaled(cf), color = color, neon = neon, shape = shape, inside = inside })
	end
	-- On the hull at side i (0 is the bottom, 12 the top), `r` out from the axis, up toward the axis.
	local function at(i: number, r: number, x: number, z: number): CFrame
		return CFrame.Angles(0, 0, i * 2 * math.pi / SIDES) * CFrame.new(x, -r, z)
	end
	for ring = -1, 1 do
		local z = ring * RING
		for i = 0, SIDES - 1 do
			if ring == 0 and i == 0 then -- the doors are here (Hiveliners.client.luau moves them)
				local rest = (PLATE - 600) / 2
				for _, s in { -1, 1 } do
					put(Vector3.new(WIDE, 40, rest), at(i, R - 20, 0, s * (PLATE - rest) / 2), STEEL)
				end
			else
				put(Vector3.new(WIDE, 40, PLATE), at(i, R - 20, 0, z), if i % 2 == 0 then STEEL else STEEL:Lerp(DARK, 0.25))
			end
			for _, s in { -1, 1 } do -- the bands at a ring's ends
				put(Vector3.new(WIDE * 1.04, 110, 90), at(i, R - 5, 0, z + s * (PLATE / 2 - 45)), if ring == 0 then team else DARK)
			end
			if ring < 1 then
				put(Vector3.new(WIDE * 0.94, 30, 140), at(i, R - 30, 0, z + RING / 2), BLUE, true)
			end
			if i % 3 == 0 and i ~= 0 then
				put(Vector3.new(16, 12, 1500), at(i, R + 4, 0, z), BLUE, true)
			end
		end
		-- The city and the fields, all the way round but for the five plates along the bottom, where the Shellrazers stand and the armies walk (March.LANES).
		local random = 77 + ring
		local function roll(lo: number, hi: number): number
			random = random * 48271 % 2147483647
			return lo + (hi - lo) * random / 2147483647
		end
		for i = 3, SIDES - 3 do
			if (i + ring) // 4 % 2 == 0 then
				put(Vector3.new(WIDE * 0.9, 8, 1880), at(i, R - 42, 0, z), FIELD, false, nil, true)
			elseif i ~= 12 then -- the tank hangs at the top
				for j = 0, 5 do
					local w, h = roll(120, 220), roll(70, 300)
					local cf = at(i, R - 40 - h / 2, roll(-20, 20), z + (j - 2.5) * 310)
					put(Vector3.new(w, h, roll(130, 250)), cf, BRICK:Lerp(DARK, roll(0, 0.7)), false, nil, true)
					if j % 2 == 0 then
						put(Vector3.new(w + 6, 10, 90), cf * CFrame.new(0, h * roll(0, 0.35), 0), HONEY, true, nil, true)
					end
				end
			end
		end
		local tank = at(12, R - 220, 0, z)
		put(Vector3.new(700, 260, 260), tank * CFrame.Angles(0, math.pi / 2, 0), PALE, false, "Cylinder", true)
		for _, s in { -1, 1 } do
			put(Vector3.new(260, 260, 260), tank * CFrame.new(0, 0, s * 350), PALE, false, "Ball", true)
			put(Vector3.new(50, 276, 276), tank * CFrame.new(0, 0, s * 220) * CFrame.Angles(0, math.pi / 2, 0), BLUE, true, "Cylinder", true)
		end
	end
	for _, i in { 5, 9, 15, 19 } do -- the engines, along the rear ring
		local cf = at(i, R + 170, 0, RING + 350) * CFrame.Angles(0, math.pi / 2, 0)
		put(Vector3.new(1000, 280, 280), cf, DARK, false, "Cylinder")
		put(Vector3.new(60, 220, 220), cf * CFrame.new(-510, 0, 0), BLUE, true, "Cylinder")
		put(Vector3.new(120, 160, 700), at(i, R + 40, 0, RING + 350), STEEL)
	end
	put(Vector3.new(340, 150, 620), at(12, R + 70, 0, -RING - 500), DARK) -- the bridge, over the nose
	put(Vector3.new(350, 40, 540), at(12, R + 95, 0, -RING - 560), HONEY, true)
	return out
end

-- A gun's parts: { size, cf, color, shape, on }. `on` is what each turns with: "base" stands still, "yaw" turns on the base, "pitch" also
-- tilts with the barrels. base and yaw are in the mount's frame (HiveGuns.MOUNTS), pitch in the barrels' own, from PIVOT[kind].
local function across(x: number, y: number, z: number): CFrame -- a cylinder lying along the barrel
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0)
end
local PIVOT = { Capital = Vector3.new(0, 105, -110), Broadside = Vector3.new(0, 85, -40), CIWS = Vector3.new(0, 105, -20) }
HivelinerModel.LENGTH = { Capital = 430 * SCALE, Broadside = 200 * SCALE, CIWS = 190 * SCALE } -- from the pivot to the muzzle
function HivelinerModel.gun(kind: string)
	local out = {}
	local function put(on: string, size: Vector3, cf: CFrame, color: Color3, shape: string?)
		table.insert(out, { on = on, size = size * SCALE, cf = scaled(cf), color = color, shape = shape })
	end
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	if kind == "Capital" then -- a battleship's turret, two long barrels
		put("base", Vector3.new(70, 250, 250), CFrame.new(0, 25, 0) * upright, DARK, "Cylinder")
		put("yaw", Vector3.new(210, 100, 250), CFrame.new(0, 110, 20), STEEL)
		put("yaw", Vector3.new(170, 30, 190), CFrame.new(0, 172, 30), STEEL:Lerp(DARK, 0.4))
		put("pitch", Vector3.new(190, 70, 60), CFrame.identity, DARK)
		for _, x in { -48, 48 } do
			put("pitch", Vector3.new(400, 36, 36), across(x, 0, -200), DARK, "Cylinder")
			put("pitch", Vector3.new(60, 52, 52), across(x, 0, -400), STEEL, "Cylinder")
		end
	elseif kind == "Broadside" then -- short and fat, three barrels
		put("base", Vector3.new(50, 180, 180), CFrame.new(0, 20, 0) * upright, DARK, "Cylinder")
		put("yaw", Vector3.new(190, 90, 130), CFrame.new(0, 85, 25), BRICK)
		put("pitch", Vector3.new(180, 60, 50), CFrame.identity, DARK)
		for _, x in { -58, 0, 58 } do
			put("pitch", Vector3.new(190, 46, 46), across(x, 0, -105), DARK, "Cylinder")
		end
	else -- CIWS: a pale dome over a drum, one thick bundle of barrels
		put("base", Vector3.new(50, 120, 120), CFrame.new(0, 20, 0) * upright, DARK, "Cylinder")
		put("yaw", Vector3.new(100, 110, 90), CFrame.new(0, 95, 25), PALE)
		put("yaw", Vector3.new(100, 100, 100), CFrame.new(0, 155, 25), PALE, "Ball")
		put("pitch", Vector3.new(80, 60, 60), across(0, 0, 0), DARK, "Cylinder")
		put("pitch", Vector3.new(180, 30, 30), across(0, 0, -100), DARK, "Cylinder")
	end
	return out
end

-- Where a gun's turning part (in the mount's frame) and its barrels (in the turning part's) are; kick: studs the barrels are thrown back.
function HivelinerModel.turned(kind: string, yaw: number, pitch: number, kick: number): (CFrame, CFrame)
	return CFrame.Angles(0, yaw, 0), CFrame.new(PIVOT[kind] * SCALE) * CFrame.Angles(pitch, 0, 0) * CFrame.new(0, 0, kick)
end

-- The model, welded to one anchored root (its PrimaryPart), so moving the root moves it all.
function HivelinerModel.build(team: Color3): Model
	local model = Instance.new("Model")
	model.Name = "Hiveliner"
	local inside = Instance.new("Folder")
	inside.Name = "Inside"
	inside.Parent = model
	local function part(size: Vector3, cf: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Size, p.CFrame, p.Color = size, cf, color
		p.Material = Enum.Material.Concrete
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CanTouch = false
		return p
	end
	local root = part(Vector3.one, CFrame.identity, DARK)
	root.Name, root.Anchored, root.Transparency, root.CanCollide, root.CanQuery = "Root", true, 1, false, false
	root.Parent = model
	local function weld(p: Part, to: BasePart, cf: CFrame): Weld
		local w = Instance.new("Weld")
		w.Part0, w.Part1, w.C0 = to, p, cf
		w.Parent = p
		return w
	end
	-- Each gun has two unseen parts that carry the rest, YawN and PitchN (N: its mount); HiveBattle.luau turns their welds.
	local guns = Instance.new("Folder")
	guns.Name = "Guns"
	guns.Parent = model
	for m, mount in HiveGuns.MOUNTS do
		local yaw, pitch = HivelinerModel.turned(mount.kind, 0, 0, 0)
		local on = { base = root }
		for _, name in { "Yaw", "Pitch" } do
			local p = part(Vector3.one, CFrame.identity, DARK)
			p.Name, p.Transparency, p.CanCollide, p.CanQuery, p.Massless = name .. m, 1, false, false, true
			p.Parent = guns
			on[name:lower()] = p
		end
		weld(on.yaw, root, mount.cf * yaw)
		weld(on.pitch, on.yaw, pitch)
		for _, e in HivelinerModel.gun(mount.kind) do
			local p = part(e.size, CFrame.identity, e.color)
			if e.shape then
				p.Shape = (Enum.PartType :: any)[e.shape]
			end
			p.CanQuery, p.Massless, p.CastShadow = false, true, mount.kind ~= "CIWS"
			p.Parent = guns
			weld(p, on[e.on], if e.on == "base" then mount.cf * e.cf else e.cf)
		end
	end
	for _, e in HivelinerModel.parts(team) do
		local p = part(e.size, e.cf, e.color)
		if e.neon then
			p.Material = Enum.Material.Neon
		end
		if e.shape then
			p.Shape = (Enum.PartType :: any)[e.shape]
		end
		p.CastShadow = not e.inside and not e.neon
		p.Massless = true
		p.Parent = if e.inside then inside else model
		weld(p, root, e.cf)
	end
	for _, s in { -1, 1 } do
		local door = part(Vector3.new(WIDE / 2, 40, 600) * SCALE, CFrame.identity, team)
		door.Name, door.Anchored = if s < 0 then "DoorLeft" else "DoorRight", true
		door.Parent = model
	end
	local ramps = Instance.new("Folder") -- put out by Hiveliners.client.luau
	ramps.Name = "Ramps"
	ramps.Parent = model
	for i, e in HivelinerModel.ramps() do
		local p = part(e.size, e.cf, if i % 4 < 2 then DARK else STEEL)
		p.Name, p.Anchored = tostring(i), true
		p.Parent = ramps
	end
	model.PrimaryPart = root
	return model
end

-- The ramps down from its ends once it has landed, one to each lane the armies walk (March.luau): { size, cf }, in the hull's frame.
function HivelinerModel.ramps()
	local out = {}
	for _, lane in March.LANES do
		local across, high = March.lane(lane)
		local tilt = math.asin(across / (Layout.HULL.radius - 30)) / 2 -- halfway between its plate's lean and the ground's
		for _, s in { -1, 1 } do
			local top = Vector3.new(across, high - Layout.HULL.radius, s * (Layout.HULL.length / 2 - 40))
			local foot = Vector3.new(across, -Layout.HULL.radius, s * (Layout.HULL.length / 2 + Layout.RAMP))
			local cf = CFrame.lookAt((top + foot) / 2, foot, Vector3.new(-math.sin(tilt), math.cos(tilt), 0))
			table.insert(out, { size = Vector3.new(206, 14, (top - foot).Magnitude), cf = cf * CFrame.new(0, -7, 0) })
		end
	end
	return out
end

-- A door (side -1 or 1) in the hull's frame, `open` 0 to 1: it swings down about its outer edge.
function HivelinerModel.door(side: number, open: number): CFrame
	return scaled(CFrame.new(side * WIDE / 2, -(R - 20), 0) * CFrame.Angles(0, 0, side * open * math.rad(100)) * CFrame.new(-side * WIDE / 4, 0, 0))
end

return HivelinerModel
