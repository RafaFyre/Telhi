-- Short-lived visual effects made on the server (so everyone sees them) and cleaned up by Debris.
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Fx = {}

local folder = Instance.new("Folder")
folder.Name = "Fx"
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

-- Burst of bits where a bug died.
function Fx.puff(pos: Vector3, color: Color3)
	local p = fxPart(Vector3.one, CFrame.new(pos), color)
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(0.6, 0)
	e.Lifetime = NumberRange.new(0.3, 0.6)
	e.Speed = NumberRange.new(6, 12)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = p
	e:Emit(10)
	Debris:AddItem(p, 1)
end

-- Shot from a ranged bug: a bolt that flies to the target, trailing a streak.
-- Like BugView's dots, every bolt is a clone of one part, reused, so they batch-draw and don't churn instances.
local BULLET_SPEED = 160 -- studs a second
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

function Fx.tracer(from: Vector3, to: Vector3, color: Color3)
	local len = (to - from).Magnitude
	if len < 0.1 then
		return
	end
	local p = table.remove(freeBullets) or bullet:Clone()
	local t = p:FindFirstChildOfClass("Trail") :: Trail
	p.Color, t.Color = color, ColorSequence.new(color)
	p.CFrame = CFrame.lookAt(from, to)
	p.Parent = folder -- pooled bolts sit outside workspace, so the trail starts here, not at the last shot's end
	local tw = TweenService:Create(p, TweenInfo.new(len / BULLET_SPEED, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(to, to + (to - from)) })
	tw.Completed:Once(function()
		task.delay(t.Lifetime, function() -- let the trail fade out
			p.Parent = nil
			table.insert(freeBullets, p)
		end)
	end)
	tw:Play()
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

return Fx
