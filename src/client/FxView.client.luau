-- Short-lived visual effects, drawn on each client from the batches the server's Fx.luau sends each frame (drawn on
-- the server, every bolt and shell replicated its every move to every player). Cleaned up by Debris.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
function Fx.lob(from: Vector3, to: Vector3, time: number, color: Color3)
	local p = fxPart(Vector3.one * 1.2, CFrame.new(from), color)
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.SmoothPlastic
	table.insert(lobs, { p = p, from = from, to = to, t0 = os.clock(), time = time, apex = math.max(6, (to - from).Magnitude * 0.4) })
end
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	for i = #lobs, 1, -1 do
		local l = lobs[i]
		local a = (now - l.t0) / l.time
		if a >= 1 then
			l.p:Destroy()
			lobs[i] = lobs[#lobs]
			lobs[#lobs] = nil
		else
			l.p.Position = l.from:Lerp(l.to, a) + Vector3.new(0, 4 * l.apex * a * (1 - a), 0)
		end
	end
end)

-- Where a lobbed shell will land: a faint red disc of its splash for the `time` it's in the air, so it can be dodged.
function Fx.mark(pos: Vector3, radius: number, time: number)
	local p = fxPart(Vector3.new(0.1, radius * 2, radius * 2), CFrame.new(pos.X, 0.1, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 60, 40))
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
	local p = fxPart(Vector3.new(0.05, radius * 2, radius * 2), CFrame.new(pos.X, 0.05, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(40, 30, 22))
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
	local p = fxPart(Vector3.new(0.3, 1, 1), CFrame.new(pos.X, 0.3, pos.Z) * CFrame.Angles(0, 0, math.rad(90)), color)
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
