-- Short-lived visual effects, drawn on each client from the batches the server's Fx.luau sends each frame (drawn on
-- the server, every bolt and shell replicated its every move to every player). Cleaned up by Debris.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Fx = {}

local folder = Instance.new("Folder")
folder.Name = "FxLocal" -- (the server's workspace.Fx holds rally flags)
folder.Parent = workspace

local function fxPart(size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Parent = folder
	return p
end

-- Burst of bits where a bug died. One emitter per colour, moved to each death and fired there (its bits stay where
-- they were let go), so a big battle doesn't make and destroy a part and emitter per death. Per colour, not one for
-- all: changing an emitter's Color recolours the bits it already let go.
local puffers: { [string]: ParticleEmitter } = {}
function Fx.puff(pos: Vector3, color: Color3)
	local key = color:ToHex()
	local e = puffers[key]
	if not e then
		local p = fxPart(Vector3.one, CFrame.new(pos), color)
		p.Transparency = 1
		e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new(0.6, 0)
		e.Lifetime = NumberRange.new(0.3, 0.6)
		e.Speed = NumberRange.new(6, 12)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 0
		e.Parent = p
		puffers[key] = e
	end
	(e.Parent :: Part).CFrame = CFrame.new(pos)
	e:Emit(10)
end

-- Shot from a ranged bug: a bolt that flies to the target at `speed` studs a second, trailing a streak. Bugs.fire
-- lands the hit when it arrives. Like BugView's dots, every bolt is a clone of one part, reused, so they batch-draw
-- and don't churn instances.
local bullet = fxPart(Vector3.new(0.2, 0.2, 0.8), CFrame.new(), Color3.new(1, 1, 1))
bullet.Parent = nil
local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
a0.Position, a1.Position = Vector3.new(0, 0.1, 0), Vector3.new(0, -0.1, 0) -- trail width
a0.Parent, a1.Parent = bullet, bullet
local trail = Instance.new("Trail")
trail.Attachment0, trail.Attachment1 = a0, a1
trail.Lifetime = 0.12
trail.LightEmission = 1
trail.FaceCamera = true
trail.Transparency = NumberSequence.new(0, 1)
trail.Parent = bullet
local freeBullets: { Part } = {}

function Fx.tracer(from: Vector3, to: Vector3, color: Color3, speed: number)
	local len = (to - from).Magnitude
	if len < 0.1 then
		return
	end
	local p = table.remove(freeBullets) or bullet:Clone()
	local t = p:FindFirstChildOfClass("Trail") :: Trail
	p.Color, t.Color = color, ColorSequence.new(color)
	p.CFrame = CFrame.lookAt(from, to)
	p.Parent = folder -- pooled bolts sit outside workspace, so the trail starts here, not at the last shot's end
	local tw = TweenService:Create(p, TweenInfo.new(len / speed, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + (to - from)) })
	tw.Completed:Once(function()
		task.delay(t.Lifetime, function() -- let the trail fade out
			p.Parent = nil
			table.insert(freeBullets, p)
		end)
	end)
	tw:Play()
end

-- Lobbed shell: a ball arcing from `from` to `to` over `time` seconds, peaking higher the further it goes.
local lobs = {}
local freeLobs: { Part } = {} -- landed shells, reused as tracers are
function Fx.lob(from: Vector3, to: Vector3, time: number, color: Color3)
	local p = table.remove(freeLobs)
	if p then
		p.Position, p.Color = from, color
		p.Parent = folder
	else
		p = fxPart(Vector3.one * 1.2, CFrame.new(from), color)
		p.Shape = Enum.PartType.Ball
		p.Material = Enum.Material.SmoothPlastic
	end
	table.insert(lobs, { p = p, from = from, to = to, t0 = os.clock(), time = time, apex = math.max(6, (to - from).Magnitude * 0.4) })
end
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for i = #lobs, 1, -1 do
		local l = lobs[i]
		local a = (now - l.t0) / l.time
		if a >= 1 then
			l.p.Parent = nil
			table.insert(freeLobs, l.p)
			lobs[i] = lobs[#lobs]
			lobs[#lobs] = nil
		else
			l.p.Position = l.from:Lerp(l.to, a) + Vector3.new(0, 4 * l.apex * a * (1 - a), 0)
		end
	end
end)

-- Where a lobbed shell will land: a faint red disc of its splash for the `time` it's in the air, so it can be dodged.
function Fx.mark(pos: Vector3, radius: number, time: number)
	local p = fxPart(Vector3.new(0.1, radius * 2, radius * 2), Surfaces.frame(0, pos.X, pos.Z, 0.25) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 60, 40))
	p.Shape = Enum.PartType.Cylinder
	p.Transparency = 0.75
	TweenService:Create(p, TweenInfo.new(time), { Transparency = 0.4 }):Play()
	Debris:AddItem(p, time)
end

-- Crater a heavy shell leaves: a dark scorch that fades over CRATER_LIFE seconds. At most CRATERS at once; the
-- oldest goes first.
local CRATERS, CRATER_LIFE = 30, 20
local craters: { Part } = {}
function Fx.crater(pos: Vector3, radius: number)
	local p = fxPart(Vector3.new(0.05, radius * 2, radius * 2), Surfaces.frame(0, pos.X, pos.Z, 0.15) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(40, 30, 22)) -- 0.15: any lower z-fights the ground from Strategic View's height
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Slate
	table.insert(craters, p)
	if #craters > CRATERS then
		table.remove(craters, 1):Destroy()
	end
	TweenService:Create(p, TweenInfo.new(CRATER_LIFE, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }):Play()
	task.delay(CRATER_LIFE, function()
		local i = table.find(craters, p)
		if i then
			table.remove(craters, i)
			p:Destroy()
		end
	end)
end

-- Expanding, fading flat ring: whirls and flares.
function Fx.ring(pos: Vector3, radius: number, color: Color3)
	local p = fxPart(Vector3.new(0.3, 1, 1), Surfaces.frame(0, pos.X, pos.Z, 0.3) * CFrame.Angles(0, 0, math.rad(90)), color)
	p.Shape = Enum.PartType.Cylinder
	p.Transparency = 0.2
	TweenService:Create(p, TweenInfo.new(0.25), { Size = Vector3.new(0.3, radius * 2, radius * 2), Transparency = 1 }):Play()
	Debris:AddItem(p, 0.3)
end

-- Streak along a charge path.
function Fx.streak(from: Vector3, to: Vector3, color: Color3)
	local len = (to - from).Magnitude
	if len < 0.1 then
		return
	end
	local p = fxPart(Vector3.new(2, 0.3, len), CFrame.lookAt((from + to) / 2, to), color)
	p.Transparency = 0.3
	TweenService:Create(p, TweenInfo.new(0.3), { Transparency = 1 }):Play()
	Debris:AddItem(p, 0.35)
end

-- Lightning bolt (Kaido, a hero with `bolts`): a jagged white-hot core inside a glow of `color`, with forks. It
-- re-strikes in a new shape FLICKERS times, a frame-ish apart, then the last shape thins and fades as an afterimage,
-- with a flash of light at its middle: the thunderclap-dash look.
local FLICKERS, FLICKER, AFTER = 3, 0.045, 0.3
local WHITE = Color3.new(1, 1, 1)
-- Points from a to b, each inner one knocked sideways up to `jag` studs.
local function jagged(a: Vector3, b: Vector3, jag: number): { Vector3 }
	local d = b - a
	local side = d:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	local up = side:Cross(d).Unit
	local n = math.clamp(math.floor(d.Magnitude / 3), 3, 10)
	local pts = { a }
	for i = 1, n - 1 do
		pts[i + 1] = a + d * (i / n) + (side * (math.random() - 0.5) + up * (math.random() - 0.5)) * 2 * jag
	end
	pts[n + 1] = b
	return pts
end
-- Sharp zigzag from a to b, the anime's thunder-dash Z: 3-5 long straight legs swinging far side to side in one plane
-- (turned at random about the line), so the turns are hard and narrow, not a wiggle.
local function zigzag(a: Vector3, b: Vector3): { Vector3 }
	local d = b - a
	local side = d:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	local turn = math.random() * math.pi
	local swing = side * math.cos(turn) + side:Cross(d).Unit * math.sin(turn)
	local n = math.random(3, 5)
	local width = math.clamp(d.Magnitude * 0.35, 2, 15)
	local pts = { a }
	for i = 1, n - 1 do
		pts[i + 1] = a + d * (i / n) + swing * (if i % 2 == 0 then 1 else -1) * width * (0.7 + math.random() * 0.3)
	end
	pts[n + 1] = b
	return pts
end
-- glow: how thick the coloured glow is, as a multiple of the white core; seeThrough: its transparency.
local function drawLine(pts: { Vector3 }, core: number, color: Color3, out: { Part }, glow: number?, seeThrough: number?, coreColor: Color3?)
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local cf, len = CFrame.lookAt((a + b) / 2, b), (b - a).Magnitude + core -- + core: segments overlap at the bends
		out[#out + 1] = fxPart(Vector3.new(core, core, len), cf, coreColor or WHITE)
		local g = (glow or 4) * core
		local p = fxPart(Vector3.new(g, g, len + g - core), cf, color)
		p.Transparency = seeThrough or 0.6
		out[#out + 1] = p
	end
end
local function fadeOut(parts: { Part }, time: number)
	for _, p in parts do
		TweenService:Create(p, TweenInfo.new(time), { Transparency = 1, Size = p.Size * Vector3.new(0.3, 0.3, 1) }):Play()
		Debris:AddItem(p, time)
	end
end
local GOLD = Color3.fromRGB(255, 220, 90)
-- style "sharp": one clean zigzag (grab, Slam) that holds its shape, its glow blinking gold for a frame, then fades.
-- style "dash": the charge, a white star flash where it starts, a fat white beam in a cyan glow with crackles off it,
-- and orange speed streaks shooting along it.
-- style "dark": the forking crackle with a thick black core in place of the white one (Kingswrath).
function Fx.bolt(from: Vector3, to: Vector3, color: Color3, style: string?)
	local len = (to - from).Magnitude
	if len < 0.1 then
		return
	end
	local jag = math.clamp(len * 0.12, 0.4, 3)
	local flash = fxPart(Vector3.one, CFrame.new((from + to) / 2), color)
	flash.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = color, math.clamp(len, 10, 40), if style == "dash" then 8 else 4
	light.Parent = flash
	TweenService:Create(light, TweenInfo.new(FLICKERS * FLICKER + AFTER), { Brightness = 0 }):Play()
	Debris:AddItem(flash, FLICKERS * FLICKER + AFTER)
	if style == "sharp" then
		local parts: { Part } = {}
		drawLine(zigzag(from, to), 0.3, color, parts, 4, 0.35)
		task.spawn(function()
			task.wait(FLICKER)
			for i = 2, #parts, 2 do -- the glows
				parts[i].Color = GOLD
			end
			task.wait(FLICKER)
			for i = 2, #parts, 2 do
				parts[i].Color = color
			end
			task.wait(FLICKER)
			fadeOut(parts, AFTER)
		end)
		return
	elseif style == "dash" then
		local parts: { Part } = {}
		local dir = (to - from).Unit
		local side = dir:Cross(Vector3.yAxis)
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
		local up = side:Cross(dir).Unit
		-- the star: two long thin bars crossed where he sets off
		local star: { Part } = {}
		for _, axis in { side, up } do
			star[#star + 1] = fxPart(Vector3.new(0.3, 0.3, 14), CFrame.lookAt(from, from + axis), WHITE)
		end
		TweenService:Create(star[1], TweenInfo.new(0.2), { Size = Vector3.new(0.05, 0.05, 20), Transparency = 1 }):Play()
		TweenService:Create(star[2], TweenInfo.new(0.2), { Size = Vector3.new(0.05, 0.05, 20), Transparency = 1 }):Play()
		Debris:AddItem(star[1], 0.2)
		Debris:AddItem(star[2], 0.2)
		drawLine(jagged(from, to, 0.3), 1.4, color, parts, 2.5, 0.3)
		for _ = 1, 4 do -- crackles off the beam
			local at = from:Lerp(to, math.random())
			local tip = at + (side * (math.random() - 0.5) + up * (math.random() - 0.5)).Unit * (3 + math.random() * 4)
			drawLine(jagged(at, tip, 0.8), 0.12, color, parts)
		end
		for _ = 1, 8 do -- speed streaks, shooting on along the dash as they fade
			local off = (side * (math.random() - 0.5) + up * (math.random() - 0.5)) * 10
			local at = from:Lerp(to, math.random()) + off
			local s = fxPart(Vector3.new(0.15, 0.15, 4 + math.random() * 8), CFrame.lookAt(at, at + dir), GOLD)
			TweenService:Create(s, TweenInfo.new(0.3), { CFrame = s.CFrame + dir * 8, Transparency = 1 }):Play()
			Debris:AddItem(s, 0.3)
		end
		task.delay(FLICKERS * FLICKER, fadeOut, parts, AFTER + 0.1)
		return
	end
	local dark = style == "dark"
	local coreColor = if dark then Color3.new() else WHITE
	local thick = if dark then 3 else 1
	task.spawn(function()
		local parts: { Part } = {}
		for _ = 1, FLICKERS do
			for _, p in parts do
				p:Destroy()
			end
			table.clear(parts)
			local pts = jagged(from, to, jag)
			drawLine(pts, 0.25 * thick, color, parts, nil, nil, coreColor)
			for i = 2, #pts - 1 do
				if math.random() < 0.3 then -- a fork leaning on along the bolt
					local tip = pts[i] + ((pts[i + 1] - pts[i - 1]).Unit * 0.5 + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)) * len * 0.3
					drawLine(jagged(pts[i], tip, jag * 0.6), 0.12 * thick, color, parts, nil, nil, coreColor)
				end
			end
			task.wait(FLICKER)
		end
		for _, p in parts do
			TweenService:Create(p, TweenInfo.new(AFTER), { Transparency = 1, Size = p.Size * Vector3.new(0.3, 0.3, 1) }):Play()
			Debris:AddItem(p, AFTER)
		end
	end)
end

-- shortcut: a player joining mid-match doesn't see craters made before they came; send the live ones on join if it shows.
local batchRemote = ReplicatedStorage:WaitForChild("FxBatch") :: RemoteEvent
-- Effects past FAR from the camera aren't drawn (the server only culls by our focus, sent twice a second). Craters always
-- are: they last, and the camera may get there. An effect with two ends (tracer, lob, streak) is drawn if either is near.
-- shortcut: a long shot between two far ends that passes right by the camera isn't drawn; test the line if it shows.
local FAR = 700
batchRemote.OnClientEvent:Connect(function(batch)
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, e in batch do
		local f = Fx[e[1]]
		local b = e[3]
		if e[1] ~= "crater" and (e[2] - eye).Magnitude > FAR and not (typeof(b) == "Vector3" and (b - eye).Magnitude <= FAR) then
			continue
		end
		if f then
			f(table.unpack(e, 2))
		end
	end
end)
