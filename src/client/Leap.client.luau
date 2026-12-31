-- Leap (a hero with a leap passive, Heroes.luau: Mereum), in place of his jump (HeroBody takes that away). Tap Jump to
-- leap where you point, or hold it HOLD seconds for a view from above, like Strategic View's: WASD / arrows pan, the
-- wheel zooms; point at the spot and let go of Jump (or click) to leap there with your escorts; right-click calls it
-- off. The server does the leaping and keeps the cooldown (Abilities).
-- shortcut: touch gets a Leap button that leaps to the last tap, and no view; a gamepad's view doesn't pan.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local remote = ReplicatedStorage:WaitForChild("Ability") :: RemoteEvent
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local HOLD = 0.7 -- seconds Jump is held before the view opens
local GLIDE = 0.4 -- seconds the camera takes to get up there
local PITCH = math.rad(61) -- how steeply it looks down (Strategic View's)
local COLOR = Color3.fromRGB(120, 255, 120)

local heldFrom: number? = nil -- when the Jump held now went down; nil once it has done something
local readyAt = 0 -- when the leap is off cooldown (this copy only skips pointless requests)
local view = nil -- while picking: { a (the leap), hum, root, from (the camera before), at (since when), yaw, spot, pan (camera focus from him), zoom }

-- A flat disc on the ground: how far he can leap, and where he'd land.
local function disc(transparency: number): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = Enum.PartType.Cylinder
	p.Material, p.Color, p.Transparency = Enum.Material.Neon, COLOR, transparency
	return p
end
local reach, landing = disc(0.85), disc(0.5)
local function lay(p: Part, at: Vector3, radius: number)
	p.Size = Vector3.new(0.2, radius * 2, radius * 2)
	p.CFrame = CFrame.new(at + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = workspace
end

local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Include

-- The leap you could start now, with your body: nil on cooldown, dead, arriving, in Strategic View or without one.
local function ready(): (any, Humanoid?, BasePart?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local a = Heroes.active(player).leap
	if not (a and hum and root) or hum.Health <= 0 or hum:GetAttribute("Downed") or os.clock() < readyAt or not player:GetAttribute("Mode")
		or player:GetAttribute("Arriving") or player:GetAttribute("Strategic") then
		return nil
	end
	return a, hum, root
end

local function leap(a, at: Vector3)
	heldFrom = nil
	readyAt = os.clock() + a.cooldown
	remote:FireServer("leap", at)
end

local function close()
	local v = view
	if not v then
		return
	end
	view, heldFrom = nil, nil
	reach.Parent, landing.Parent = nil, nil
	player:SetAttribute("Strategic", nil)
	if not player:GetAttribute("Arriving") then -- an arrival has them, and gives them back itself
		controls:Enable()
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
end

-- Leaps to the spot being pointed at, closing the view.
local function go()
	local a, spot = view.a, view.spot
	close()
	leap(a, spot)
end

local function isJump(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA
end
UserInputService.InputBegan:Connect(function(input)
	if view then
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			go()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			close()
		end
		return
	end
	if not isJump(input) or UserInputService:GetFocusedTextBox() or GuiService.SelectedObject then
		return -- typing, or pressing a button with a gamepad
	end
	heldFrom = os.clock()
end)
UserInputService.InputChanged:Connect(function(input)
	if view and input.UserInputType == Enum.UserInputType.MouseWheel then
		view.zoom = math.clamp(view.zoom * (1 - input.Position.Z * 0.12), 40, 365)
	end
end)
local function tap()
	local a = ready()
	if a then
		leap(a, mouse.Hit.Position)
	end
end
UserInputService.InputEnded:Connect(function(input)
	if isJump(input) then
		local tapped = heldFrom ~= nil
		heldFrom = nil
		if view then
			go()
		elseif tapped then
			tap()
		end
	end
end)

local PAN = {
	[Enum.KeyCode.W] = Vector3.new(0, 0, -1), [Enum.KeyCode.Up] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.S] = Vector3.new(0, 0, 1), [Enum.KeyCode.Down] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.A] = Vector3.new(-1, 0, 0), [Enum.KeyCode.Left] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.D] = Vector3.new(1, 0, 0), [Enum.KeyCode.Right] = Vector3.new(1, 0, 0),
}

-- The touch button, while you play a hero that leaps.
local bound = false
local function showButton()
	local want = player:GetAttribute("Mode") ~= nil and Heroes.active(player).leap ~= nil
	if want == bound then
		return
	end
	bound = want
	if want then
		ContextActionService:BindAction("Leap", function(_, state)
			if state == Enum.UserInputState.Begin then
				tap()
			end
		end, true)
		ContextActionService:SetTitle("Leap", "Leap")
	else
		ContextActionService:UnbindAction("Leap")
	end
end

-- Where the cursor is on the map, no further from him than the leap reaches.
local function pointed(cam: Camera, from: Vector3, range: number): Vector3
	local m = UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(m.X, m.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, rays)
	local p = if hit then Surfaces.pileOn(ray.Origin, hit.Position) or hit.Position
		elseif ray.Direction.Y < -1e-3 then ray.Origin - ray.Direction * (ray.Origin.Y / ray.Direction.Y)
		else from
	local d = Vector3.new(p.X - from.X, 0, p.Z - from.Z)
	if d.Magnitude <= range then
		return p
	end
	local edge = from + d.Unit * range
	local down = workspace:Raycast(edge + Vector3.new(0, 300, 0), Vector3.new(0, -600, 0), rays)
	return if down then Surfaces.pileOn(edge + Vector3.new(0, 300, 0), down.Position) or down.Position else Vector3.new(edge.X, 0, edge.Z)
end

-- After the camera scripts and ShiftLock, so nothing takes the camera or the mouse back.
RunService:BindToRenderStep("TelhiLeap", Enum.RenderPriority.Camera.Value + 2, function(dt)
	showButton()
	local cam = workspace.CurrentCamera
	if not view then
		if not heldFrom or os.clock() - heldFrom < HOLD then
			return
		end
		local a, hum, root = ready()
		if not a then
			return
		end
		local look = cam.CFrame.LookVector
		rays.FilterDescendantsInstances = { workspace:FindFirstChild("Map") or workspace.Terrain, workspace.Terrain }
		view = { a = a, hum = hum, root = root, from = cam.CFrame, at = os.clock(), yaw = math.atan2(-look.X, -look.Z), spot = (root :: BasePart).Position, pan = Vector3.zero, zoom = 200 }
		player:SetAttribute("Strategic", true) -- frees the mouse, hides the HUD and holds your strikes, as Strategic View does
		controls:Disable()
	end
	local v = view :: any
	if v.hum.Health <= 0 or v.hum:GetAttribute("Downed") or not v.root.Parent or not player:GetAttribute("Mode") or player:GetAttribute("Arriving") or player:GetAttribute("MatchOver") then
		close()
		return
	end
	local feet, turn = v.root.Position, CFrame.Angles(0, v.yaw, 0)
	local move = Vector3.zero
	for k, dir in PAN do
		if UserInputService:IsKeyDown(k) then
			move += dir
		end
	end
	v.pan += turn:VectorToWorldSpace(move) * v.zoom * 1.2 * dt
	if v.pan.Magnitude > v.a.range then
		v.pan = v.pan.Unit * v.a.range
	end
	local focus = feet + v.pan
	local back = turn:VectorToWorldSpace(Vector3.new(0, math.sin(PITCH), math.cos(PITCH)))
	local goal = CFrame.lookAt(focus + back * v.zoom, focus)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = v.from:Lerp(goal, math.min(1, (os.clock() - v.at) / GLIDE))
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	v.spot = pointed(cam, feet, v.a.range)
	lay(reach, feet - Vector3.new(0, 3, 0), v.a.range) -- 3: HeroBody.ROOT_Y, his feet
	lay(landing, v.spot, v.a.radius)
end)
