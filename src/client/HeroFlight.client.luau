-- Flight (a hero with a flight passive, Heroes.luau: Dalgo, Kleet, Sara, Kaido). Hold Jump HOLD seconds to take off;
-- for flight.time seconds you then fly at flight.speed: move keys steer where the camera looks (look up to climb),
-- Jump rises, Ctrl or C (left stick press on a gamepad) dives. When time's up you glide down slowly; touching down
-- ends it. While flying the Humanoid stands aside (PlatformStand) and a LinearVelocity and AlignOrientation fly the
-- root; the Humanoid's local Aloft attribute tells HeroClimb to leave walls alone, and the server hears when you're
-- up (HeroFlight: no fall damage, Fierce Wings). X (right stick press) ends a flight early: you glide down.
-- With Violent Landing (flight.crash, Kaido) ending a flight, or running out of time, dives you straight down
-- instead, and the server blows up where you hit (HeroFlight "dive" and "crash", Abilities).
-- shortcut: no touch control for take-off or diving yet; add buttons for mobile.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("HeroFlight") :: RemoteEvent
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local HOLD = 2 -- seconds Jump is held to take off
local GLIDE_FALL = 6 -- studs a second down while gliding
local GLIDE_SPEED = 0.5 -- of flight.speed, across, while gliding
local CLIMB = 0.6 -- of flight.speed, up or down with Jump or dive
local DIVE = 160 -- studs a second straight down, Violent Landing
local LAND = 3 + 0.6 -- HeroBody.ROOT_Y (root centre above the feet), and a little: ground this close lands you

local holdSince: number? = nil
local fly = nil -- in the air: { char, hum, start, att, lv, ao }

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function jumpHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
end
local function diveHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonL3)
end

local function endHeld(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.X) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR3)
end

local function land()
	if not fly then
		return
	end
	fly.att:Destroy() -- and the constraints on it
	fly.lv:Destroy()
	fly.ao:Destroy()
	if fly.hum.Parent then
		fly.hum.PlatformStand = false
		fly.hum:SetAttribute("Aloft", nil)
	end
	local crash = fly.diving
	fly = nil
	remote:FireServer(false, if crash then "crash" else nil)
end

local function takeOff(char: Model, root: BasePart, hum: Humanoid)
	local att = Instance.new("Attachment")
	att.Name = "FlightAttachment"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.RigidityEnabled = true
	ao.CFrame = root.CFrame.Rotation
	ao.Parent = root
	hum.PlatformStand = true
	hum:SetAttribute("Aloft", true)
	-- once a flight, not every frame: setting a filter is costly
	params.FilterDescendantsInstances = { char, workspace:FindFirstChild("Bugs"), workspace:FindFirstChild("Fx") }
	fly = { char = char, hum = hum, start = os.clock(), att = att, lv = lv, ao = ao }
	remote:FireServer(true)
end

RunService.Heartbeat:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local f = if char then Heroes.active(player).flight else nil
	if fly and fly.char ~= char then
		land() -- a new body: the old one's flight goes with it
	end
	if not (hum and root and f) or hum.Health <= 0 or player:GetAttribute("Strategic") or not player:GetAttribute("Mode") then
		land()
		holdSince = nil
		return
	end
	local now = os.clock()
	if not fly then
		if jumpHeld() then
			holdSince = holdSince or now
			if now - (holdSince :: number) >= HOLD then
				holdSince = nil
				takeOff(char :: Model, root, hum)
			end
		else
			holdSince = nil
		end
		return
	end
	local cam = workspace.CurrentCamera.CFrame
	local mv = controls:GetMoveVector()
	local dir = cam.RightVector * mv.X - cam.LookVector * mv.Z -- where the camera looks, up and down too
	if dir.Magnitude > 1 then
		dir = dir.Unit
	end
	if not fly.ending and (endHeld() or now - fly.start >= f.time) then
		fly.ending = true -- from here: glide down, or with Violent Landing dive
		if f.crash then
			fly.diving = true
			remote:FireServer(true, "dive")
		end
	end
	local v
	if fly.diving then
		v = Vector3.new(0, -DIVE, 0)
	elseif fly.ending then -- out of time or ended: glide down
		v = Vector3.new(dir.X, 0, dir.Z) * f.speed * GLIDE_SPEED - Vector3.new(0, GLIDE_FALL, 0)
	else
		local up = (if jumpHeld() then 1 else 0) - (if diveHeld() then 1 else 0)
		v = dir * f.speed + Vector3.new(0, up * f.speed * CLIMB, 0)
	end
	fly.lv.VectorVelocity = v
	local face = Vector3.new(v.X, 0, v.Z)
	if face.Magnitude < 0.5 then
		face = Vector3.new(cam.LookVector.X, 0, cam.LookVector.Z)
	end
	if face.Magnitude > 0.01 then
		fly.ao.CFrame = CFrame.lookAt(Vector3.zero, face)
	end
	-- Coming down near the ground or a roof: touch down.
	-- (looking a frame's fall ahead too, so a dive can't pass through the floor between checks)
	if v.Y < 0 and workspace:Raycast(root.Position, Vector3.new(0, -math.max(LAND, -v.Y / 20), 0), params) then
		land()
	end
end)
