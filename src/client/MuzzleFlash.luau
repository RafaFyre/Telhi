-- The flash at a gun's muzzle as it fires: a stretched glow pointing the way it shoots, and a light, for a few frames.
-- BugAnim calls it for guns in the hand, FxView for turrets.
local GuiService = game:GetService("GuiService")

local TIME = 0.05
local SEEN = 250 -- drawn within this many studs per stud of its size: further off it's too small to see (nor is one behind the camera, unless it's near enough to light what's in front)
local LIT = 80 -- studs from the camera within which it lights what's round it
local COLOR = Color3.fromRGB(255, 225, 150)

local folder = Instance.new("Folder")
folder.Name = "MuzzleFlashes"
folder.Parent = workspace
local free: { Part } = {}

-- at: the muzzle; dir: which way it shoots; size: how wide the flash is, in studs.
return function(at: Vector3, dir: Vector3, size: number)
	local eye = workspace.CurrentCamera.CFrame
	local to = at - eye.Position
	local d2 = to:Dot(to)
	if size < 0 or d2 > (size * SEEN)^2 or d2 > LIT * LIT and to:Dot(eye.LookVector) < 0 or dir:Dot(dir) < 0.0001 or GuiService.ReducedMotionEnabled then
		return
	end
	local p: any = table.remove(free)
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material, p.Color = Enum.Material.Neon, COLOR
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		local light = Instance.new("PointLight")
		light.Color, light.Brightness = COLOR, 5
		light.Parent = p
		p.Parent = folder
	end
	p.Size = Vector3.new(size, size, size * 2.5)
	p.CFrame = CFrame.lookAt(at, at + dir) * CFrame.new(0, 0, -size)
	p.Transparency = 0
	p.PointLight.Range, p.PointLight.Enabled = math.min(60, size * 10), d2 < LIT * LIT
	task.delay(TIME, function()
		p.Transparency, p.PointLight.Enabled = 1, false
		table.insert(free, p)
	end)
end
