-- Makes the map's surfaces on this client (Surfaces.luau) from the box list the server sends once, and checks they
-- match the server's. In Studio with Config.ShowSurfaces on, draws the surfaces near the camera (coloured by
-- kind) and their links (yellow along edges, orange for seams where a wall stands on a face).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.Config)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local MoundFloor = require(ReplicatedStorage.Shared.MoundFloor)
local Blueprints = require(ReplicatedStorage.Shared.Blueprints)
local March = require(ReplicatedStorage.Shared.March)
local Layout = require(ReplicatedStorage.Shared.MegaLayout)

local RANGE = 250 -- studs from the camera to draw
local CAP = 6000 -- most debug parts

local map = workspace:WaitForChild("Map")
while map:GetAttribute("SurfaceSum") == nil do
	map:GetAttributeChangedSignal("SurfaceSum"):Wait()
end
local remote = ReplicatedStorage:WaitForChild("Surfaces") :: RemoteEvent
local generation, latest, loading = 0,nil,false
-- A Revelation's assault: the mega map is the ground (server MegaArmy.luau).
local function sky()
	local seed = ReplicatedStorage:GetAttribute("MegaGround")
	if not loading then
		Surfaces.sky(if seed then March.surface(Layout.new(seed), 6000) else nil)
	end
end
ReplicatedStorage:GetAttributeChangedSignal("MegaGround"):Connect(sky)
-- The floors and ramps of the hives that have landed are ground too, for the armies on their way out (March.deck).
task.spawn(function()
	while true do
		local landed = {}
		local mega = ReplicatedStorage:GetAttribute("MegaGround") and workspace:FindFirstChild("MegaMap")
		local fleet = mega and mega:FindFirstChild("Fleet")
		for _, c in if fleet then fleet:GetChildren() else {} do
			local to = c:GetAttribute("To")
			if to and to.Y == Layout.HULL.radius and workspace:GetServerTimeNow() >= c:GetAttribute("Start") + c:GetAttribute("Time") then
				table.insert(landed, to)
			end
		end
		March.landed = landed
		task.wait(1)
	end
end)
-- A bounded, terrain-only height cache for the last few studs of relief
-- between Cinderveil's shared samples. All nearby units share the same cells.
local detailStep
local function refineGround(g)
	if detailStep then detailStep:Disconnect(); detailStep=nil end
	if not g or map:GetAttribute("DistrictId")~="cinderveil" then return end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = {workspace.Terrain}
	local budget,eyeX,eyeZ = 0,0,0
	local cache,keys,slot = {},{},0
	detailStep = RunService.PreRender:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then return end
		local p = camera.CFrame.Position
		eyeX,eyeZ = p.X-g.x0,p.Z-g.z0
		budget = if p.Y-g.cf.Y<240 then 96 else 0
	end)
	local function sample(i,j)
		local key = j*8192+i
		local y = cache[key]
		if y or budget<=0 then return y end
		budget -= 1
		local hit = workspace:Raycast(Vector3.new(g.x0+i*4,g.cf.Y+80,g.z0+j*4),Vector3.new(0,-112,0),params)
		if not hit then return nil end
		slot = slot%16384+1
		if keys[slot] then cache[keys[slot]]=nil end
		keys[slot]=key
		y=hit.Position.Y-g.cf.Y
		cache[key]=y
		return y
	end
	g.detail = function(u,v)
		if math.abs(u-eyeX)>144 or math.abs(v-eyeZ)>144 then return nil end
		local i,j=u//4,v//4
		local a,b=sample(i,j),sample(i+1,j)
		local c,d=sample(i,j+1),sample(i+1,j+1)
		if not (a and b and c and d) then return nil end
		local x,z=u/4-i,v/4-j
		return (a+(b-a)*x)*(1-z)+(c+(d-c)*x)*z
	end
end
local function refresh(packed, heights, edges, revision)
	if revision and latest and revision<=latest then return end
	latest=revision
	generation+=1
	loading=true
	Surfaces.sky(nil)
	local token=generation
	local deadline=os.clock()+0.006
	local function cancelled() return token~=generation end
	local function checkpoint()
		if os.clock()>=deadline then
			task.wait()
			deadline=os.clock()+0.006
		end
	end
	local n, links, ms = Surfaces.fromPacked(packed, heights,{replay=edges,checkpoint=checkpoint,cancelled=cancelled})
	if cancelled() then return end
	loading=false
	local same = Surfaces.sum() == map:GetAttribute("SurfaceSum")
	refineGround(Surfaces.list[1])
	Blueprints.reset()
	Blueprints.apply(map:GetAttribute("Built") or "")
	sky()
	if revision and not cancelled() then remote:FireServer(revision) end
	local say = if same then print else warn
	say(("Telhi: client made %d surfaces, %d links, %.0f ms"):format(n, links, ms))
end
remote.OnClientEvent:Connect(refresh)
map:GetAttributeChangedSignal("SurfaceRevision"):Connect(function() remote:FireServer() end)
remote:FireServer()
-- What players have built, now and as it changes (Structures.luau).
local function structures()
	if loading then return end
	Blueprints.apply(map:GetAttribute("Built") or "")
end
map:GetAttributeChangedSignal("Built"):Connect(structures)
structures()
-- The mounds of the dead (server Mounds.luau), a tile each: those that change in a frame are raised together.
local turned = {} :: { [number]: boolean }
local function mounds()
	local texts = {}
	for tile in turned do
		local text = map:GetAttribute(`Mound_{tile}`)
		if text and text ~= "" then
			table.insert(texts, text)
		end
	end
	Surfaces.raise(table.concat(texts, ";"), turned)
	turned = {}
end
local function turn(name: string): boolean
	local tile = tonumber(name:match("^Mound_(%d+)$"))
	if not tile then
		return false
	end
	local first = not next(turned)
	turned[tile] = true
	return first
end
Surfaces.raise("")
for name in map:GetAttributes() do
	turn(name)
end
mounds()
map.AttributeChanged:Connect(function(name)
	if turn(name) then
		task.defer(mounds)
	end
end)

-- What your own hero stands on where they lie.
local player = game:GetService("Players").LocalPlayer
RunService.PreSimulation:Connect(function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	MoundFloor.step(if root then { root.Position } else {}, 36)
end)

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
