-- Makes the map's surfaces on this client (Surfaces.luau) from the box list the server sends once, and checks they
-- match the server's. In Studio with Config.ShowSurfaces on, draws the surfaces near the camera (coloured by
-- kind) and their links (yellow along edges, orange for seams where a wall stands on a face).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.Config)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Blueprints = require(ReplicatedStorage.Shared.Blueprints)

local RANGE = 250 -- studs from the camera to draw
local CAP = 6000 -- most debug parts

local map = workspace:WaitForChild("Map")
while map:GetAttribute("SurfaceSum") == nil do
	map:GetAttributeChangedSignal("SurfaceSum"):Wait()
end
local remote = ReplicatedStorage:WaitForChild("Surfaces") :: RemoteEvent
local t0 = os.clock()
remote:FireServer()
local packed, heights = remote.OnClientEvent:Wait()
local wait = (os.clock() - t0) * 1000
local n, links, ms = Surfaces.fromPacked(packed, heights)
local same = Surfaces.sum() == map:GetAttribute("SurfaceSum")
local say = if same then print else warn
say(("Telhi: client made %d surfaces, %d links, %.0f ms (boxes came in %.0f ms): %s the server's"):format(n, links, ms, wait, if same then "same as" else "NOT the same as"))
-- What players have built, now and as it changes (Structures.luau).
local function structures()
	Blueprints.apply(map:GetAttribute("Built") or "")
end
map:GetAttributeChangedSignal("Built"):Connect(structures)
structures()

if not (Config.ShowSurfaces and RunService:IsStudio()) then
	return
end
local COLOURS = {
	[Surfaces.GROUND] = Color3.fromRGB(90, 160, 90),
	[Surfaces.ROOF] = Color3.fromRGB(80, 140, 230),
	[Surfaces.WALL] = Color3.fromRGB(200, 90, 200),
	[Surfaces.UNDER] = Color3.fromRGB(230, 70, 70),
	[Surfaces.WIRE] = Color3.fromRGB(80, 230, 230),
}
local folder = Instance.new("Folder")
folder.Name = "SurfaceDebug"
folder.Parent = workspace.CurrentCamera
local made = 0
local function part(cf: CFrame, size: Vector3, colour: Color3, transparency: number, neon: boolean)
	made += 1
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.CFrame, p.Color, p.Transparency = size, cf, colour, transparency
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Parent = folder
end
local eye = workspace.CurrentCamera.Focus.Position
for _, s in Surfaces.list do
	if made >= CAP then
		break
	end
	local mid = s.cf:PointToWorldSpace(Vector3.new(s.w / 2, 0, s.d / 2))
	local near = s.kind == Surfaces.GROUND or (mid - eye).Magnitude < RANGE
	if near and s.kind ~= Surfaces.GROUND then -- the ground is too big to draw; its seams show where walls stand on it
		part(s.cf * CFrame.new(s.w / 2, 0.05, s.d / 2), Vector3.new(s.w, 0.05, s.d), COLOURS[s.kind], 0.55, false)
	end
	for _, l in if near then s.links else {} do
		local a = s.cf:PointToWorldSpace(Vector3.new(l[1], 0.15, l[2]))
		local b = s.cf:PointToWorldSpace(Vector3.new(l[3], 0.15, l[4]))
		local edge = l[1] < 0.01 or l[2] < 0.01 or l[1] > s.w - 0.01 or l[2] > s.d - 0.01
		if (a - eye).Magnitude < RANGE and (a - b).Magnitude > 0.01 and made < CAP then
			part(CFrame.lookAt((a + b) / 2, b, s.cf.UpVector), Vector3.new(0.2, 0.2, (a - b).Magnitude), if edge then Color3.fromRGB(255, 230, 0) else Color3.fromRGB(255, 140, 0), 0, true)
		end
	end
end
print(("Telhi: drew %d surface debug parts within %d studs of the camera"):format(made, RANGE))
