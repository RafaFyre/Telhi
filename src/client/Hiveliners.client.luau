-- Draws the mega map's hiveliners and the Shellrazers they drop. The server (MegaMap.luau) only says where each flies
-- from and to and when; every client works out the same picture from the server's clock, so nothing is sent each frame.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.MegaLayout)
local HivelinerModel = require(script.Parent.HivelinerModel)
local Soundscape = require(script.Parent.Soundscape)
local HiveBattle = require(script.Parent.HiveBattle)
local HiveArmies = require(script.Parent.HiveArmies)

local NEAR = 9000 -- studs from a hiveliner its inside is drawn
local PARKED = 6000 -- studs from a hiveliner its parked Shellrazers are drawn
local BREATHE = 1500 -- past this a parked one holds still
local SHAKE = 5000 -- studs a landing is felt
local STILL = 4000 -- past this a standing Shellrazer stops breathing
local TRAIL, DUST = 12, 18 -- glowing balls behind one as it falls, clouds round it when it lands

local RAMPS = HivelinerModel.ramps()

local folder = Instance.new("Folder")
folder.Name = "Hiveliners"
folder.Parent = workspace
local ships = {} -- Configuration -> { model, inside, doors, at, open }
local drops = {} -- Configuration -> { model, rig, frames, trail, dust, landed, posed }
local templates = {} -- by attacks
-- shortcut: six parked rigs in all, moved to whichever hiveliner is nearest: a rig is about 1,000 parts, and sixty would be too many.
-- Fronts are 20,000 studs apart, so you're never in two at once.
local parked = {} -- { model, rig, frames }
local host, hostAt -- the hiveliner they stand in, and where it was
local trauma = 0

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function addShip(c: Configuration)
	local attacks = c:GetAttribute("Attacks") == true
	local model = templates[attacks]
	if not model then
		model = HivelinerModel.build(if attacks then Config.Flags.ally else Config.Flags.enemy)
		templates[attacks] = model
	end
	model = model:Clone()
	ships[c] = { attacks = attacks, model = model, inside = model:FindFirstChild("Inside"), ramps = model:FindFirstChild("Ramps"), turn = CFrame.identity,
		doors = { [-1] = model:FindFirstChild("DoorLeft"), [1] = model:FindFirstChild("DoorRight") } }
end

local function ball(parent: Instance, color: Color3, neon: boolean): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = if neon then Enum.Material.Neon else Enum.Material.Concrete
	p.Color, p.Transparency = color, 1
	p.Parent = parent
	return p
end

local function elder(color: Color3)
	return HiveArmies.beast("Elder Shellrazer", color)
end

-- Stands the six in the hiveliner nearest the camera; far says how far that is.
local function park(s, far: number, now: number, eye: Vector3, made: boolean)
	if not s or far > PARKED then
		for _, e in parked do
			e.model.Parent = nil
		end
		host = nil
		return
	end
	if #parked < #HivelinerModel.PARKED and not made then
		table.insert(parked, elder(Config.Flags.ally))
	end
	local moved = host ~= s or hostAt ~= s.at
	for i, e in parked do
		local base = CFrame.new(s.at) * s.turn * CFrame.new(0, HivelinerModel.DOOR.floor, HivelinerModel.PARKED[i])
		if moved or not e.model.Parent or (eye - base.Position).Magnitude < BREATHE then
			HiveArmies.dye(e, if s.attacks then Config.Flags.ally else Config.Flags.enemy)
			e.rig.pose(base, e.frames, now % 3600 + i * 7, 0, 0, -1e6, 0) -- i * 7: not all in step
			e.model.Parent = folder
			workspace:BulkMoveTo(e.rig.parts, e.frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	host, hostAt = s, s.at
end

local function addDrop(c: Configuration)
	local fx = Instance.new("Folder")
	fx.Parent = folder
	local d = elder(Config.Flags.ally)
	d.fx, d.trail, d.dust, d.landed = fx, {}, {}, false
	for i = 1, TRAIL do
		d.trail[i] = ball(fx, Color3.fromRGB(255, 190, 80):Lerp(Color3.fromRGB(200, 50, 20), i / TRAIL), true)
	end
	for i = 1, DUST do
		d.dust[i] = ball(fx, Color3.fromRGB(150, 146, 138), false)
	end
	drops[c] = d
end

-- Where a dropped one is `t` seconds after its hiveliner got there, and how far it's tucked.
local function falling(c: Configuration, t: number): (CFrame, number, number)
	local tuck, down = Layout.drop(t)
	local ground, hull = c:GetAttribute("Ground"), c:GetAttribute("Hull")
	local y = hull.Y + HivelinerModel.DOOR.floor
	local at = Vector3.new(ground.X, y + (ground.Y - y) * down, ground.Z)
	local f = math.clamp((t - Layout.RELEASE) / Layout.DROP.fall, 0, 1)
	-- It turns once and rocks on the way, and comes down flat.
	return CFrame.new(at) * CFrame.Angles(0.22 * math.sin(f * 9) * (1 - f), smooth(f) * 2 * math.pi, 0.18 * math.sin(f * 7) * (1 - f)), tuck, down
end

local function effects(c: Configuration, d, t: number)
	local fall = t - Layout.RELEASE
	local burning = fall > 1 and fall < Layout.DROP.fall
	for i, p in d.trail do
		p.Transparency = if burning then 0.25 + 0.7 * i / TRAIL else 1
		if burning then
			local at = falling(c, t - (i - 1) * 0.07).Position -- where it was
			local size = 230 * (1 - 0.65 * i / TRAIL)
			p.Size = Vector3.one * size
			p.CFrame = CFrame.new(at + Vector3.new(math.noise(t * 6, i) * 40, if i == 1 then 60 else 110, math.noise(i, t * 6) * 40))
		end
	end
	local since = t - Layout.LAND
	local k = math.clamp(since / 5, 0, 1)
	for i, p in d.dust do
		p.Transparency = if since >= 0 then 0.35 + 0.65 * k else 1
		if since >= 0 and k < 1 then
			local a = i / DUST * 2 * math.pi
			local out = 90 + 520 * (1 - (1 - k) ^ 3) * (0.8 + 0.4 * (i * 7 % 5) / 5)
			local size = 110 + 190 * k
			p.Size = Vector3.one * size
			p.CFrame = CFrame.new(c:GetAttribute("Ground") + Vector3.new(math.cos(a) * out, size * 0.2 + 60 * k, math.sin(a) * out))
		end
	end
	return since > 5 -- all spent
end

RunService.PreSimulation:Connect(function()
	local map = workspace:FindFirstChild("MegaMap")
	local fleet, dropped = map and map:FindFirstChild("Fleet"), map and map:FindFirstChild("Drops")
	if not map and not next(ships) and not next(drops) then
		return
	end
	for c, s in ships do
		if not (fleet and c.Parent == fleet) then
			s.model:Destroy()
			s.inside:Destroy() -- they may be put away
			s.ramps:Destroy()
			ships[c] = nil
		end
	end
	for c, d in drops do
		if not (dropped and c.Parent == dropped) then
			if dropped and c:GetAttribute("Fallen") and d.landed then -- a fort's guns had it: it goes up with its powder
				local now, at = workspace:GetServerTimeNow(), c:GetAttribute("Ground") + Vector3.new(0, 60, 0)
				HiveBattle.shell(at + Vector3.new(0, 20, 0), at, now, now + 0.2, 400)
			end
			d.model:Destroy()
			d.fx:Destroy()
			drops[c] = nil
		end
	end
	if not (map and fleet and dropped) then
		for _, e in parked do
			e.model:Destroy()
		end
		parked, host = {}, nil
		HiveBattle.clear()
		HiveArmies.clear()
		return
	end
	local now, eye = workspace:GetServerTimeNow(), workspace.CurrentCamera.CFrame.Position
	local base = Vector3.new(0, map:GetAttribute("Ground"), 0)
	local made = false -- one big model a frame
	local nearest, far = nil, math.huge
	local hulls = {} -- by number, for the guns
	for _, c in fleet:GetChildren() do
		if not ships[c] then
			if made or c:GetAttribute("Time") == nil then
				continue
			end
			addShip(c)
			made = true
		end
		local s = ships[c]
		local hull = Layout.hull(s.attacks, c:GetAttribute("From"), c:GetAttribute("To"), (now - c:GetAttribute("Start")) / c:GetAttribute("Time")) + base
		local at = hull.Position
		s.turn = hull.Rotation
		local open = 0
		local start = c:GetAttribute("Drop")
		if start then
			open = select(3, Layout.drop(now - start))
		end
		if at ~= s.at or open ~= s.open then
			s.at, s.open = at, open
			local cf = hull
			s.model.PrimaryPart.CFrame = cf
			for side, door in s.doors do
				door.CFrame = cf * HivelinerModel.door(side, open)
			end
			s.landed = at.Y == base.Y + Layout.HULL.radius
			if s.landed then
				for i, r in RAMPS do
					(s.ramps:FindFirstChild(tostring(i)) :: BasePart).CFrame = cf * r.cf
				end
			end
			s.ramps.Parent = if s.landed then s.model else nil
		end
		hulls[tonumber(c.Name:match("%d+"))] = { cf = hull, model = s.model }
		local half = Layout.HULL.length / 2
		local q = hull:PointToObjectSpace(eye)
		local off = Vector3.new(q.X, q.Y, q.Z - math.clamp(q.Z, -half, half)).Magnitude -- from its axis
		if off < far then
			nearest, far = s, off
		end
		local d = (eye - at).Magnitude
		if d < NEAR then
			s.inside.Parent = s.model
		elseif d > NEAR + 1000 then
			s.inside.Parent = nil
		end
		if s.model.Parent ~= folder then
			s.model.Parent = folder
		end
	end
	for _, c in dropped:GetChildren() do
		local start = c:GetAttribute("Start")
		if not start or not c:GetAttribute("Ground") or not c:GetAttribute("Hull") then
			continue
		end
		if not drops[c] then
			if made then
				continue
			end
			addDrop(c) -- made while its hiveliner is on the way, so nothing stalls when it falls
			made = true
		end
		local d, t = drops[c], now - start
		if t < 0 then
			continue
		end
		if not d.spent then
			d.spent = effects(c, d, t)
		end
		if t >= Layout.LAND and not d.landed then
			d.landed = true
			if t < Layout.LAND + 1 then -- not for one that was already down when you came
				local ground = c:GetAttribute("Ground")
				Soundscape.play("boom", ground, true)
				trauma = math.max(trauma, math.clamp(1 - (eye - ground).Magnitude / SHAKE, 0, 1))
			end
		end
		if d.posed and t > Layout.UP + 1 and (eye - c:GetAttribute("Ground")).Magnitude > STILL then
			continue
		end
		d.posed = t > Layout.UP + 1
		local at, tuck = falling(c, t)
		-- Its clock is set so that its roar (20 seconds into the rig's cycle) comes as it finishes standing up;
		-- held at 14 until then, past the yawn, which would open its mouth inside the shell.
		d.rig.pose(at, d.frames, 20 + math.max(-6, t - Layout.UP), 0, 0, -1e6, 0, tuck)
		if not d.model.Parent then
			d.model.Parent = folder
		end
		workspace:BulkMoveTo(d.rig.parts, d.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if nearest and nearest.landed and map:FindFirstChild("March") then
		nearest = nil -- its beasts have walked out with the army
	end
	park(nearest, far, now, eye, made)
	HiveArmies.step(map, now, hulls)
	HiveBattle.step(now, eye, hulls)
end)

-- After every camera, the map camera's too, which place it anew each frame.
RunService:BindToRenderStep("TelhiHivelinerShake", Enum.RenderPriority.Camera.Value + 3, function(dt)
	if trauma <= 0 then
		return
	end
	if not GuiService.ReducedMotionEnabled then
		local s, t = trauma * trauma * 0.05, os.clock() * 25
		workspace.CurrentCamera.CFrame *= CFrame.Angles(math.noise(t, 1.5) * s, math.noise(t, 7.5) * s, math.noise(t, 13.5) * s * 0.5)
	end
	trauma = math.max(0, trauma - dt * 0.8)
end)
