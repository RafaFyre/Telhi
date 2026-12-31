-- Short-lived visual effects, drawn on each client from the batches the server's Fx.luau sends each frame (drawn on
-- the server, every bolt and shell replicated its every move to every player). Cleaned up by Debris.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Moves = require(ReplicatedStorage.Shared.Moves)
local Web = require(ReplicatedStorage.Shared.Web)
local muzzleFlash = require(script.Parent.MuzzleFlash)
local Soundscape = require(script.Parent.Soundscape)
local BugView = require(script.Parent.BugView)
local Peons = require(script.Parent.Peons)
local Corpses = require(script.Parent.Corpses)
local BodyNet = require(ReplicatedStorage.Shared.BodyNet)
local Gore = require(script.Parent.Gore)
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")

local Fx = {}
local FAR = 700 -- studs from the camera past which effects aren't drawn
local LASTS = { crater = true, fell = true, dead = true, bury = true } -- but these last, so they always are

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

-- Bugs killed: their bodies (BodyNet), the first of them the server's n-th.
function Fx.fell(bodies: buffer, n: number, before: boolean?)
	local eye = workspace.CurrentCamera.CFrame.Position
	for i = 0, buffer.len(bodies) // BodyNet.SIZE - 1 do
		local pos, id, kind, ally, gore, way, finished, born = BodyNet.read(bodies, i)
		local old = before or (pos - eye).Magnitude > FAR
		local left = Corpses.add(pos, id, kind, ally, gore, way, finished, n + i, born, old)
		if not old and not (left and Gore.on()) then
			Fx.puff(pos, BugView.look({ kind = kind }).color)
		end
	end
end
function Fx.dead(bodies: buffer, n: number) -- they fell before
	Fx.fell(bodies, n, true)
end
Fx.bury = Corpses.bury
function Fx.blood(pos: Vector3)
	Gore.burst(pos, 14)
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

local TURNS = 400 -- studs from the camera within which an outpost's gun turns to its shots
-- Where a shot is drawn from: the tip of the gun as `by` (a hero's character, or a bug's id) holds it here, or `from` if that's not drawn as a model.
-- by: a hero's character, an outpost gun's Head, or the bug whose gun it is, or minus its id for its second one (a dragonfly's rear gun). at: what it's shot at, which a mounted gun turns to.
local function gunTip(from: Vector3, by: (Model | number)?, at: Vector3?): Vector3
	local model
	local tail = type(by) == "number" and by < 0
	if type(by) == "number" then
		local v = BugView.bugs[math.abs(by)]
		model = v and v.model
		if v and at then
			BugView.aim(v, at, tail)
		end
	elseif by and by.Name == "Head" then -- an outpost's gun (Structures.luau): turned here, as only those near it see it turn
		local pivot = by:GetPivot()
		if at and (at - from).Magnitude > 0.1 and (pivot.Position - workspace.CurrentCamera.CFrame.Position).Magnitude < TURNS then
			local way = (at - from).Unit
			if pivot.LookVector:Dot(way) < 0.9995 then -- (not for a turn nobody would see)
				by:PivotTo(CFrame.lookAt(pivot.Position, pivot.Position + way))
			end
		end
	elseif by then
		model = by:FindFirstChild("HeroBody")
	end
	return model and BugView.muzzle and BugView.muzzle(model, tail) or from
end

local flights={}
function Fx.stopTracer(point,id)
	local f=flights[id]
	if f then
		f.part.Position=point
		f.tween:Cancel()
	end
end

-- flash: how wide its muzzle flash is, 0 for none (a gun in the hand has BugAnim's, and its sound from there or BugView).
function Fx.tracer(from: Vector3, to: Vector3, color: Color3, speed: number, id, flash: number, by: (Model | number)?)
	local time = (to - from).Magnitude / speed -- the server's, wherever it's drawn from
	from = gunTip(from, by, to)
	if flash > 0 then
		muzzleFlash(from, to - from, flash)
		Soundscape.play(if flash >= 3 then "cannon" else "turret", from)
	end
	if (to - from).Magnitude < 0.1 then
		return
	end
	local p = table.remove(freeBullets) or bullet:Clone()
	local t = p:FindFirstChildOfClass("Trail") :: Trail
	p.Transparency=bullet.Transparency
	p.Color, t.Color = color, ColorSequence.new(color)
	p.CFrame = CFrame.lookAt(from, to)
	p.Parent = folder -- pooled bolts sit outside workspace, so the trail starts here, not at the last shot's end
	local tw = TweenService:Create(p, TweenInfo.new(time, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + (to - from)) })
	if id then flights[id]={part=p,tween=tw} end
	tw.Completed:Once(function()
		if id then flights[id]=nil end
		p.Transparency=1
		task.delay(t.Lifetime, function() -- let the trail fade out
			p.Parent = nil
			table.insert(freeBullets, p)
		end)
	end)
	tw:Play()
end

-- The first of a machine gun's `rounds` shots (Bugs.shoot): it's drawn, the others are just flashes and noise from here.
local BETWEEN = 0.16 -- seconds between them (Structures.luau's MG)
function Fx.burst(from: Vector3, to: Vector3, color: Color3, speed: number, id, flash: number, rounds: number, by: (Model | number)?)
	Fx.tracer(from, to, color, speed, id, flash, by)
	for i = 1, rounds - 1 do
		task.delay(i * BETWEEN, function()
			muzzleFlash(from, to - from, flash)
			Soundscape.play("turret", from)
		end)
	end
end

-- BugAnim swings the arm and shoots the web, at the Body's WebAt: kept on the victim till the web leaves.
local webs = 0
function Fx.web(_: Vector3, to: Vector3, by: Model | number, move: string, victim: (Model | number)?, hold: number?)
	local v = if type(by) == "number" then BugView.bugs[by] else nil
	local worn = if typeof(by) == "Instance" then by:FindFirstChild("HeroBody") else nil
	local body = if worn then worn:FindFirstChild("Body") else v and v.body
	if not body then
		return
	end
	webs += 1
	body:SetAttribute("WebAt", to)
	body:SetAttribute("WebHold", hold)
	body:SetAttribute("Move", move .. " " .. webs)
	local leaves = os.clock() + Moves.WEB
	local follow
	follow = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now > leaves or not body.Parent then
			follow:Disconnect()
			return
		end
		local at
		if type(victim) == "number" then
			local o = BugView.bugs[victim]
			at = o and BugView.position(o, now)
		elseif victim and victim.PrimaryPart then
			at = victim.PrimaryPart.Position
		end
		body:SetAttribute("WebAt", at or to)
	end)
end

-- A net round whoever a web shot from `from` hit at `at`: the end of the Spider Lord's web, with no more than a stub of its thread. BugAnim steps it.
local WEB_DETAIL = 250 -- studs from the camera within which nets and webs on the ground are drawn: each is dozens of parts
function Fx.net(from: Vector3, at: Vector3)
	if (from - at).Magnitude < 0.1 or (workspace.CurrentCamera.CFrame.Position - at).Magnitude > WEB_DETAIL then
		return
	end
	local p = fxPart(Vector3.one * 0.1, CFrame.new(at + (from - at).Unit), Color3.new(1, 1, 1))
	p.Transparency = 1
	Debris:AddItem(p, Web.STUN + 1)
	Web.shoot(p, at, os.clock())
	Soundscape.play("web", at)
end

-- Adaptable Peons (Peons.luau): `char`'s weapons change from one set to the next.
function Fx.peons(_: Vector3, char: Model, old: string, new: string)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		Peons.come(root :: BasePart, old, new)
	end
end

-- A lobbed shell or a light explosive (flak, HE) going off: a flash (a glowing ball and a light), a burst of fire, smoke that hangs and rises, and a bang.
-- Sized by its splash, `radius`. The parts are reused once the smoke is gone.
local BLAST_TIME, FLASH_TIME = 3, 0.2
local DETAIL = 200 -- studs from the camera within which a blast has its light and all its bits
local FULL, MOST = 20, 60 -- blasts still smoking: past FULL new ones get fewer bits, past MOST only the flash (smoke is what costs)
local liveBlasts = 0
local FLASH = Color3.fromRGB(255, 225, 150)
local freeBlasts: { Part } = {}
local function newBlast(): Part
	local p = fxPart(Vector3.one, CFrame.new(), FLASH)
	p.Shape = Enum.PartType.Ball
	local at = Instance.new("Attachment") -- the bits start at the middle, however big the flash is
	at.Name = "At"
	at.Parent = p
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Enabled = FLASH, 0, false
	light.Parent = p
	for _, name in { "Smoke", "Fire" } do
		local fire = name == "Fire"
		local e = Instance.new("ParticleEmitter")
		e.Name = name
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = if fire then ColorSequence.new(Color3.fromRGB(255, 210, 110), Color3.fromRGB(255, 80, 20)) else ColorSequence.new(Color3.fromRGB(60, 55, 50), Color3.fromRGB(125, 120, 115))
		e.LightEmission, e.LightInfluence = if fire then 1 else 0, if fire then 0 else 1
		e.Transparency = NumberSequence.new(if fire then 0 else 0.3, 1)
		e.Lifetime = if fire then NumberRange.new(0.2, 0.45) else NumberRange.new(1.2, 2.2)
		e.Acceleration = Vector3.new(0, if fire then 0 else 5, 0)
		e.Drag = 3
		e.Rotation = NumberRange.new(0, 360)
		e.SpreadAngle = Vector2.new(180, 180)
		e.ZOffset = if fire then 1 else 0
		e.Rate = 0
		e.Parent = at
	end
	return p
end
-- ring (optional): the colour of a ring it throws out along the ground.
function Fx.explode(pos: Vector3, radius: number, ring: Color3?)
	if ring then
		Fx.ring(pos, radius, ring)
	end
	local d = (workspace.CurrentCamera.CFrame.Position - pos).Magnitude
	liveBlasts += 1
	local p: any = table.remove(freeBlasts) or newBlast()
	p.Position = pos
	p.Size, p.Transparency = Vector3.one, 1
	if not GuiService.ReducedMotionEnabled then -- no flashing for a player with Reduced Motion on
		p.Transparency = 0
		TweenService:Create(p, TweenInfo.new(FLASH_TIME), { Size = Vector3.one * radius * 1.2, Transparency = 1 }):Play()
		if d < DETAIL then
			p.PointLight.Range, p.PointLight.Brightness, p.PointLight.Enabled = math.min(60, radius * 4), 8, true
			TweenService:Create(p.PointLight, TweenInfo.new(FLASH_TIME), { Brightness = 0 }):Play()
		end
	end
	if liveBlasts <= MOST then
		local full = d < DETAIL and liveBlasts <= FULL
		local fire, smoke = p.At.Fire, p.At.Smoke
		fire.Size, fire.Speed = NumberSequence.new(radius * 0.3, radius * 0.6), NumberRange.new(radius, radius * 3)
		smoke.Size, smoke.Speed = NumberSequence.new(radius * 0.4, radius), NumberRange.new(radius * 0.5, radius * 1.5)
		fire:Emit(if full then 12 else 5)
		smoke:Emit(if full then 10 else 4)
	end
	Soundscape.play("boom", pos)
	task.delay(BLAST_TIME, function()
		liveBlasts -= 1
		p.PointLight.Enabled = false
		table.insert(freeBlasts, p)
	end)
end

-- Lobbed shell: a ball arcing from `from` to `to` over `time` seconds, peaking higher the further it goes, then exploding
-- `splash` studs wide each way. It trails a glowing streak as bolts do, wider and longer.
local shell = bullet:Clone()
shell.Shape = Enum.PartType.Ball
shell.Size = Vector3.one * 1.2
shell.Material = Enum.Material.SmoothPlastic
local shellTrail = shell:FindFirstChildOfClass("Trail") :: Trail
shellTrail.Attachment0.Position, shellTrail.Attachment1.Position = Vector3.new(0, 0.5, 0), Vector3.new(0, -0.5, 0)
shellTrail.Lifetime = 0.25
shellTrail.WidthScale = NumberSequence.new(1, 0)
shellTrail.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120)) -- the default bolt's: most shells are dirt brown, too dark to glow
local lobs = {}
local lobParts,lobFrames={},{}
local freeLobs: { Part } = {} -- landed shells, reused as tracers are
function Fx.lob(from: Vector3, to: Vector3, time: number, color: Color3, splash: number, flash: number, by: (Model | number)?, drop: boolean?, snare: number?)
	from = gunTip(from, by, if drop then nil else to)
	local apex = if drop then 0 else math.max(6, (to - from).Magnitude * 0.4)
	if flash > 0 then
		muzzleFlash(from, to - from + Vector3.new(0, 4 * apex, 0), flash) -- the way the shell sets off
		Soundscape.play("cannon", from)
	end
	Fx.mark(to, splash, time) -- where it'll land, so it can be dodged
	local p = table.remove(freeLobs) or shell:Clone()
	p.Position, p.Color, p.Transparency = from, color, 0;
	(p:FindFirstChildOfClass("Trail") :: Trail).Color = if snare then ColorSequence.new(color) else shellTrail.Color
	p.Parent = folder
	table.insert(lobs, { p = p, from = from, to = to, splash = splash, t0 = os.clock(), time = time, apex = apex, snare = snare })
end
RunService.Heartbeat:Connect(function()
	if #lobs==0 then return end
	table.clear(lobParts)
	table.clear(lobFrames)
	local now = os.clock()
	for i = #lobs, 1, -1 do
		local l = lobs[i]
		local a = (now - l.t0) / l.time
		if a >= 1 then
			l.p.Position, l.p.Transparency = l.to, 1
			if not l.snare then
				Fx.explode(l.to, l.splash)
			elseif (workspace.CurrentCamera.CFrame.Position - l.to).Magnitude <= WEB_DETAIL then
				local web = Web.trap(l.to, l.splash)
				web.Parent = folder
				Debris:AddItem(web, l.snare)
				Soundscape.play("web", l.to)
			end
			task.delay(shellTrail.Lifetime, function() -- let the trail fade out
				l.p.Parent = nil
				table.insert(freeLobs, l.p)
			end)
			lobs[i] = lobs[#lobs]
			lobs[#lobs] = nil
		else
			local pos=l.from:Lerp(l.to,a)+Vector3.new(0,4*l.apex*a*(1-a),0)
			lobParts[#lobParts+1]=l.p
			lobFrames[#lobFrames+1]=CFrame.new(pos)
		end
	end
	if #lobParts>0 then workspace:BulkMoveTo(lobParts,lobFrames,Enum.BulkMoveMode.FireCFrameChanged) end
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

-- An ability used, or one landing (Soundscape).
function Fx.sound(pos: Vector3, kind: string)
	if kind == "slam" or kind == "quake" then
		Soundscape.play(kind, pos)
	else
		Soundscape.cast(kind, pos)
	end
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
function Fx.bolt(from: Vector3, to: Vector3, color: Color3, style: string?, by: (Model | number)?)
	from = gunTip(from, by, to)
	local len = (to - from).Magnitude
	if len < 0.1 then
		return
	end
	Soundscape.play("zap", from)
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

-- Torrent (the Ant King's Sovereign Gale): a wedge of energy tearing along the ground from `from`, where it's a
-- point, to `to`, where it's `width` across, at `speed` studs a second. There its widest part
-- stops dead for `lag` seconds, an impact frame, while the rest rushes on into it; then it all sinks. Rows of pyramid spikes shoot up as the front passes, swept back and fanned out,
-- roll on after it, spreading; the middle leads. Each spike is a fat
-- pale one with a thin green one through it that stands out at the tip. Rocks are torn up along it, in a green haze.
-- Only CFrames change after a spike is made (it rises out of the ground), so all of it moves in one BulkMoveTo.
local PALE, GREEN, ROCK = Color3.fromRGB(130, 255, 150), Color3.fromRGB(10, 220, 50), Color3.fromRGB(12, 62, 44)
-- Its roar (Sounds/mereum_torrent.ogg, 2.9 seconds), "rbxassetid://..." once it's uploaded; "" is silent.
local TORRENT_SOUND = ""
local ROW, RISE, SINK = 6, 0.2, 0.35 -- studs between rows; seconds a spike takes to come up and to go down
local WIDEST = 0.7 -- how far along the spikes that stand still at the end begin
local DRIFT = 0.25 -- a spike rolls on at this share of the front's speed
local spikes, rocks = {}, {}
local freeQuarters: { BasePart }, freeRocks: { BasePart } = {}, {}

-- A pyramid's four CornerWedgeParts, put round its base's middle: their tall corner is +X, -Z.
local function pyramid(base: number, height: number, color: Color3, out)
	for i = 0, 3 do
		local p = table.remove(freeQuarters)
		if not p then
			p = Instance.new("CornerWedgePart")
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.Neon
		end
		p.Size, p.Color = Vector3.new(base / 2, height, base / 2), color
		table.insert(out, { p = p, at = CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(-base / 4, height / 2, base / 4) })
	end
end

function Fx.torrent(from: Vector3, to: Vector3, width: number, lag: number, speed: number)
	local dir = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local len = dir.Magnitude
	if len < 1 then
		return
	end
	dir = dir.Unit
	local right = Vector3.new(-dir.Z, 0, dir.X)
	local now, high, run = os.clock(), width * 0.8, len / speed
	local stop = run + RISE -- when the last row is fully up
	for row = 0, len // ROW do
		local k = math.min(1, row * ROW / len) -- how far the wedge has opened here
		local big = math.max(0.35, k) -- its spikes grow with it
		for lane = -1, 1 do
			local h = high * big * (if lane == 0 then 0.8 + math.random() * 0.3 else 0.45 + math.random() * 0.25)
			if lane == 0 and row % 3 == 2 then
				h *= 1.4 -- the great spikes standing out of it
			end
			local parts = {}
			pyramid(width * 0.45 * big, h, PALE, parts)
			pyramid(width * 0.2 * big, h * 1.3, GREEN, parts)
			table.insert(spikes, {
				parts = parts, h = h * 1.3, from = from, side = right * ((lane * 0.3 + (math.random() - 0.5) * 0.15) * width), dir = dir, len = len, speed = speed * DRIFT,
				along = row * ROW, t0 = now + row * ROW / speed + math.abs(lane) * 0.04, stop = now + stop, lag = lag, phase = math.random() * 6,
				lean = CFrame.Angles(0.45 + math.random() * 0.25, 0, -lane * (0.25 + math.random() * 0.2) + (math.random() - 0.5) * 0.4) * CFrame.Angles(0, math.random() - 0.5, 0),
			})
		end
		for _ = 1, 3 do
			local side = if math.random() < 0.5 then -1 else 1
			table.insert(rocks, {
				at = from + dir * (row * ROW) + right * (side * width * k * (0.35 + math.random() * 0.2)), t0 = now + row * ROW / speed,
				v = dir * speed * 0.35 + right * (side * math.random() * 10) + Vector3.new(0, 25 + math.random() * 25, 0),
				size = Vector3.new(1 + math.random() * 2, 1 + math.random() * 3, 1 + math.random() * 2), spin = math.random() * 8 - 4,
			})
		end
	end
	-- The haze, the light and the roar run with the front.
	local y = Vector3.new(0, high * 0.3, 0)
	local function over(p: Vector3): CFrame
		return CFrame.lookAt(Surfaces.frame(0, p.X, p.Z, 0).Position + y, Surfaces.frame(0, p.X, p.Z, 0).Position + y + dir)
	end
	local head = fxPart(Vector3.new(4, high * 0.5, 4), over(from), GREEN)
	head.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = GREEN, 60, 6
	light.Parent = head
	local haze = Instance.new("ParticleEmitter")
	haze.Texture = "rbxasset://textures/particles/smoke_main.dds"
	haze.Color, haze.LightEmission, haze.LightInfluence = ColorSequence.new(GREEN), 1, 0
	haze.Size, haze.Transparency = NumberSequence.new(width * 0.3, width * 0.6), NumberSequence.new(0.7, 1)
	haze.Lifetime, haze.Speed, haze.Rate = NumberRange.new(0.5, 0.9), NumberRange.new(2, 8), 60
	haze.Parent = head
	if TORRENT_SOUND ~= "" then
		local roar = Instance.new("Sound")
		roar.SoundId, roar.Volume = TORRENT_SOUND, 1
		roar.RollOffMode = Enum.RollOffMode.InverseTapered
		roar.RollOffMinDistance, roar.RollOffMaxDistance = 40, 400
		roar.Parent = head
		roar:Play()
	end
	TweenService:Create(head, TweenInfo.new(run, Enum.EasingStyle.Linear), { CFrame = over(from + dir * len), Size = Vector3.new(width, high * 0.5, 4) }):Play()
	task.delay(stop, function()
		light.Brightness = 14 -- flares as it stops
	end)
	task.delay(stop + lag, function()
		haze.Enabled = false
		TweenService:Create(light, TweenInfo.new(SINK), { Brightness = 0 }):Play()
	end)
	Debris:AddItem(head, math.max(3, stop + lag + 1)) -- 3: the roar plays out after the wave is gone
end

local torrentParts, torrentFrames = {}, {} -- reused each frame
RunService.Heartbeat:Connect(function()
	if #spikes == 0 and #rocks == 0 then
		return
	end
	local now = os.clock()
	table.clear(torrentParts)
	table.clear(torrentFrames)
	for i = #spikes, 1, -1 do
		local s = spikes[i]
		local age = now - s.t0
		local left = s.stop + s.lag + SINK - now
		if left <= 0 then
			for _, q in s.parts do
				q.p.Parent = nil
				table.insert(freeQuarters, q.p)
			end
			spikes[i] = spikes[#spikes]
			spikes[#spikes] = nil
		elseif age > 0 then
			local up = 1 - (1 - math.min(1, age / RISE)) ^ 2 -- bursts out, then churns
			local t = math.min(now, s.stop) -- it all freezes at the stop, but for the rush
			up = math.min(up, left / SINK) - 0.05 + math.sin(t * 22 + s.phase) * 0.05
			local d = math.min(s.len, s.along + s.speed * (t - s.t0))
			if now > s.stop and s.along < s.len * WIDEST then
				d += (s.len - d) * math.min(1, (now - s.stop) / s.lag) ^ 2
			end
			local p = s.from + s.dir * d + s.side * (d / s.len)
			local at = Vector3.new(p.X,Surfaces.ground(p.X,p.Z),p.Z)
			local cf = CFrame.lookAt(at, at + s.dir) * s.lean * CFrame.new(0, (up - 1) * s.h - 1, 0) -- (- 1: no gap under it on a slope)
			for _, q in s.parts do
				if not q.p.Parent then
					q.p.Parent = folder
				end
				table.insert(torrentParts, q.p)
				table.insert(torrentFrames, cf * q.at)
			end
		end
	end
	for i = #rocks, 1, -1 do
		local r = rocks[i]
		local age = now - r.t0
		if age > 0 then
			local p = r.at + r.v * age - Vector3.new(0, 40 * age * age, 0)
			local ground = Surfaces.ground(p.X, p.Z)
			if not r.p then
				r.y0 = Surfaces.ground(r.at.X, r.at.Z) - r.at.Y
				r.p = table.remove(freeRocks) or fxPart(r.size, CFrame.new(), ROCK)
				r.p.Material, r.p.Size, r.p.Parent = Enum.Material.Slate, r.size, folder
			end
			p += Vector3.new(0, r.y0, 0)
			if p.Y < ground - 2 then
				r.p.Parent = nil
				table.insert(freeRocks, r.p)
				rocks[i] = rocks[#rocks]
				rocks[#rocks] = nil
			else
				table.insert(torrentParts, r.p)
				table.insert(torrentFrames, CFrame.new(p) * CFrame.Angles(age * r.spin, age * r.spin * 1.3, age * 2))
			end
		end
	end
	workspace:BulkMoveTo(torrentParts, torrentFrames, Enum.BulkMoveMode.FireCFrameChanged)
end)

-- shortcut: a player joining mid-match doesn't see craters made before they came; send the live ones on join if it shows.
local batchRemote = ReplicatedStorage:WaitForChild("FxBatch") :: RemoteEvent
-- Effects past FAR from the camera aren't drawn (the server only culls by our focus, sent twice a second). Craters always
-- are: they last, and the camera may get there. An effect with two ends (tracer, lob, streak) is drawn if either is near.
-- shortcut: a long shot between two far ends that passes right by the camera isn't drawn; test the line if it shows.
batchRemote.OnClientEvent:Connect(function(batch)
	local eye = workspace.CurrentCamera.CFrame.Position
	for _, e in batch do
		local f = Fx[e[1]]
		local b = e[3]
		if not LASTS[e[1]] and (e[2] - eye).Magnitude > FAR and not (typeof(b) == "Vector3" and (b - eye).Magnitude <= FAR) then
			continue
		end
		if f then
			f(table.unpack(e, 2))
		end
	end
end)
