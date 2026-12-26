-- Your arrival at a battle (Shared/Arrival.luau has its timing, server/Arrival.luau starts it). Your hero comes down its
-- turtle's ramp and runs, or with flight flies, to the stash, while the camera takes five shots and the general talks
-- (Shared/Dialogue.luau). The Arriving attribute (local only) is set meanwhile: ShiftLock, Strategic View and your
-- attacks wait for it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Arrival = require(ReplicatedStorage.Shared.Arrival)
local Dialogue = require(ReplicatedStorage.Shared.Dialogue)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local DialogueBox = require(script.Parent.DialogueBox)
local Troops = require(script.Parent.Troops)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Arrival") :: RemoteEvent
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local FADE = 1 -- seconds the first shot takes to come up from black
local FLY_HEIGHT = 28 -- studs up a flier goes
local FRONT = 90 -- studs: troops of both sides this close together are a frontline
local HANDOVER = 0.4 -- seconds the last shot blends into the player's own camera

------------------------------------------------------------------ the black

local gui = Instance.new("ScreenGui")
gui.Name = "ArrivalFade"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
local black = Instance.new("Frame")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new()
black.BorderSizePixel = 0
black.BackgroundTransparency = 1
black.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")

local scene = nil -- the arrival under way

-- On entering a battle the screen goes black at once, before the server has answered. Nothing came: back up again.
local function entered()
	if not Arrival.MODES[player:GetAttribute("Mode")] then
		return
	end
	player:SetAttribute("ArrivalComplete",nil)
	black.BackgroundTransparency = 0
	task.delay(3, function()
		if not scene then
			TweenService:Create(black, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		end
	end)
end

------------------------------------------------------------------ looking for a shot

local function scenery(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace:FindFirstChild("Map") :: Instance, workspace.Terrain }
	return params
end

local function groundAt(s, x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -200, 0), s.rays)
	return if hit then hit.Position.Y else 0
end

-- A camera `dist` from focus, looking `pitch` (radians) down at it: from `yaw` round it (0 is +z), or the nearest way
-- round with nothing between.
local function lookFrom(s, focus: Vector3, dist: number, pitch: number, yaw: number): CFrame
	local first = nil
	for _, turn in { 0, 0.5, -0.5, 1, -1, 1.6, -1.6, 2.4, -2.4, math.pi } do
		local from = focus + (CFrame.Angles(0, yaw + turn, 0) * CFrame.Angles(-pitch, 0, 0)).ZVector * dist
		first = first or from
		local at = focus + Vector3.new(0, 3, 0)
		if not workspace:Raycast(at, from - at, s.rays) then
			return CFrame.lookAt(from, focus)
		end
	end
	return CFrame.lookAt(first, focus)
end

local function yawOf(v: Vector3): number
	return math.atan2(v.X, v.Z)
end

-- The third shot: the frontline; none: the enemies on the march; none: a turret; no turret: the stash.
local function onGround(x: number, z: number): Vector3
	return Vector3.new(x, Surfaces.ground(x, z), z)
end

local function battleShot(s): CFrame
	if ReplicatedStorage:GetAttribute("BattleType")=="Clash" then
		local folder=workspace:FindFirstChild("Clash")
		local general=folder and folder:FindFirstChild((player:GetAttribute("ClashWing") or "Centre").." General")
		return lookFrom(s,if general then general.Position else Vector3.zero,42,math.rad(24),math.rad(140))
	end
	local stash = (workspace:FindFirstChild("Map") :: Instance):FindFirstChild("FoodStash") :: BasePart
	-- Only adjacent cells can produce a frontline. Keep the original tie order.
	local ours, theirs = {}, {}
	for order,c in Troops.cells() do
		if c.ally then
			local key=(c.x//FRONT)*100003+c.z//FRONT
			local cell=ours[key] or {}
			ours[key]=cell
			cell[#cell+1]={c=c,order=order}
		else
			theirs[#theirs+1]=c
		end
	end
	local best, front, side = 0, nil, nil
	for _, e in theirs do
		if e.n<=best then continue end
		local gx,gz=e.x//FRONT,e.z//FRONT
		local selected,order=nil,math.huge
		for x=gx-1,gx+1 do
			for z=gz-1,gz+1 do
				local cell=ours[x*100003+z]
				if not cell then continue end
				for _,entry in cell do
					local a=entry.c
					local n=math.min(a.n,e.n)
					if (n>best or (selected and n==best and entry.order<order))
						and (a.x-e.x)^2+(a.z-e.z)^2<FRONT*FRONT then
						best,selected,order=n,a,entry.order
					end
				end
			end
		end
		if selected then
			front=onGround((selected.x+e.x)/2,(selected.z+e.z)/2)
			side=Vector3.new(selected.z-e.z,0,e.x-selected.x)
		end
	end
	if front then
		return lookFrom(s, front, 80, math.rad(22), yawOf(side)) -- side on, an army either side
	end
	local most = nil
	for _, e in theirs do
		if not most or e.n > most.n then
			most = e
		end
	end
	if most then
		local at = onGround(most.x, most.z)
		return lookFrom(s, at, 80, math.rad(14), yawOf((if stash then stash.Position else Vector3.zero) - at) + 0.35) -- low, from where they're headed
	end
	local folder = workspace:FindFirstChild("Structures")
	local turrets = {}
	for _, m in if folder then folder:GetChildren() else {} do
		if m.Name == "Turret" then
			table.insert(turrets, m)
		end
	end
	if #turrets > 0 then
		return lookFrom(s, turrets[math.random(#turrets)]:GetPivot().Position, 26, math.rad(35), math.rad(140))
	end
	return lookFrom(s, (if stash then stash.Position else Vector3.zero), 45, math.rad(30), math.rad(140))
end

------------------------------------------------------------------ the five shots

-- start(s) sets a shot up; frame(s, u, t) is the camera u (0 to 1) of the way through it.
local SHOTS = {
	{ -- right behind you, down the ramp
		frame = function(s, _, t: number): CFrame
			local at = s.rampAt(t)
			local back = math.min(9, 1 + s.top.Z - at.Z) -- it follows you out of the door
			return CFrame.lookAt(at + Vector3.new(0, 2 + back * 0.45, back), at + Vector3.new(0, 1, -10))
		end,
	},
	{ -- wide, far off to your right, moving with you
		start = function(s)
			local ahead = s.pointAt(40) - s.foot
			local right = if ahead.Magnitude > 1 then ahead.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
			local from = s.foot + Vector3.new(0, ROOT_Y, 0)
			for _, up in { 12, 25, 45, 70 } do
				s.beside = right * 75 + Vector3.new(0, up, 0)
				if not workspace:Raycast(from, s.beside, s.rays) then
					break
				end
			end
		end,
		frame = function(s): CFrame
			return CFrame.lookAt(s.root.Position + s.beside, s.root.Position)
		end,
	},
	{ -- the battle, drifting in
		start = function(s)
			s.battle = battleShot(s)
		end,
		frame = function(s, u: number): CFrame
			return s.battle * CFrame.new(0, 0, -10 * u)
		end,
	},
	{ -- across the whole map, from behind your side
		start = function(s)
			local map = workspace:FindFirstChild("Map") :: Model
			local ground = map:FindFirstChild("Ground") :: BasePart?
			local cf, size
			if ground then
				cf, size = ground.CFrame, ground.Size
			else
				cf, size = map:GetBoundingBox()
			end
			s.middle, s.half = Vector3.new(cf.X, 0, cf.Z), math.max(map:GetAttribute("BattleWidth") or size.X, size.Z) / 2
		end,
		frame = function(s, u: number): CFrame
			local x = TweenService:GetValue(u, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut) * 2 - 1
			local from = s.middle + Vector3.new(x * 0.75, 0.4, 0.9) * s.half
			return CFrame.lookAt(from, s.middle + Vector3.new(x * 0.35, 0, 0) * s.half)
		end,
	},
	{ -- back to you: fast at first, then easing in over your shoulder
		start = function(s)
			s.from = workspace.CurrentCamera.CFrame
		end,
		frame = function(s, u: number): CFrame
			-- Where Roblox's camera will be: round 1.5 over the root, ShiftLock's offset from it.
			local focus = s.root.CFrame * Vector3.new(4, 2.5, 0)
			local look = s.root.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			local down = CFrame.lookAt(Vector3.zero, if flat.Magnitude > 0.01 then flat else -Vector3.zAxis) * CFrame.Angles(math.rad(-10), 0, 0)
			local behind = down + focus - down.LookVector * s.zoom
			return s.from:Lerp(behind, TweenService:GetValue(u, Enum.EasingStyle.Quart, Enum.EasingDirection.Out))
		end,
	},
}
assert(#SHOTS == #Arrival.SHOTS, "every shot has a length (Shared/Arrival.luau)")

------------------------------------------------------------------ running it

local handover = nil -- { from, at }: the last shot's camera and when it ended

local function finish()
	local s = scene
	if not s then
		return
	end
	scene = nil
	player:SetAttribute("AutoFly", nil)
	player:SetAttribute("Arriving", nil)
	player:SetAttribute("ArrivalComplete",true)
	black.BackgroundTransparency = 1
	controls:Enable()
	if s.hum.Parent then
		s.hum.PlatformStand = s.hum:GetAttribute("Aloft") == true -- a flier still up stays up (HeroFlight)
		s.hum.WalkSpeed = s.walk
	end
	local cam = workspace.CurrentCamera
	if player:GetAttribute("Mode") then -- (else the menu has it already)
		cam.CameraType = Enum.CameraType.Custom
		if s.hum.Parent then
			cam.CameraSubject = s.hum
		end
		handover = { from = cam.CFrame, at = os.clock() }
	end
end

local function now(s): number
	return workspace:GetServerTimeNow() - s.began
end

local function begin(stop: Vector3, began: number, path: { Vector3 })
	finish()
	local char = player.Character
	local root = char and char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum) or not player:GetAttribute("Mode") then
		return
	end
	local cam = workspace.CurrentCamera
	local zoom = (cam.CFrame.Position - cam.Focus.Position).Magnitude
	local s: any = {
		began = began, root = root, hum = hum, rays = scenery(), shot = 0,
		walk = if hum.WalkSpeed > 0 then hum.WalkSpeed else 16,
		zoom = if cam.CameraType == Enum.CameraType.Custom and zoom > 2 and zoom < 130 then zoom else 12.5, -- 12.5: Roblox's own to start with
		flies = Heroes.active(player).flight ~= nil, flown = false,
	}
	local top, foot, joint = Arrival.ramp(stop)
	foot = Vector3.new(foot.X, groundAt(s, foot.X, foot.Z), foot.Z)
	s.top, s.foot = top, foot
	function s.rampAt(t: number): Vector3 -- the root, t seconds after stepping off
		return Arrival.point(top,joint,foot,t/Arrival.SHOTS[1]) + Vector3.new(0, ROOT_Y, 0)
	end

	-- The way to the stash, by studs along it.
	local points, lengths, total = { Vector3.new(foot.X, 0, foot.Z) }, { 0 }, 0
	for _, p in path do
		total += (p - points[#points]).Magnitude
		table.insert(points, p)
		table.insert(lengths, total)
	end
	s.length = total
	function s.pointAt(d: number): Vector3
		for i = 2, #points do
			if d < lengths[i] then
				return points[i - 1]:Lerp(points[i], (d - lengths[i - 1]) / (lengths[i] - lengths[i - 1]))
			end
		end
		return points[#points]
	end

	scene, handover = s, nil
	player:SetAttribute("ArrivalComplete",nil)
	player:SetAttribute("Arriving", true)
	black.BackgroundTransparency = 0
	controls:Disable()

	local name, pages = Dialogue.pick(
		ReplicatedStorage:GetAttribute("BattleType") or "",
		ReplicatedStorage:GetAttribute("BattleFaction"),
		ReplicatedStorage:GetAttribute("BattleEnemy"),
		Heroes.active(player),
		ReplicatedStorage:GetAttribute("BattlePlace") or "the outskirts",
		math.random()
	)
	DialogueBox.play(name, pages, Arrival.LEAD + Arrival.LENGTH)
end

-- Your hero: held to the ramp on the way down, then off to the stash, there at RUN_END.
RunService.PreSimulation:Connect(function()
	local s = scene
	if not s then
		return
	end
	if player.Character ~= s.root.Parent or s.hum.Health <= 0 or not player:GetAttribute("Mode") then
		finish()
		DialogueBox.stop()
		return
	end
	local t, down = now(s), Arrival.SHOTS[1]
	if t < down then
		local at = s.rampAt(t)
		s.hum.PlatformStand = true
		s.root.CFrame = CFrame.lookAt(at, at - Vector3.zAxis)
		s.root.AssemblyLinearVelocity = if t > 0 then (s.rampAt(t+.01)-at)*100 else Vector3.zero
		s.root.AssemblyAngularVelocity = Vector3.zero
		return
	elseif not s.landed then
		s.landed = true
		s.hum.PlatformStand = false
		s.root.AssemblyLinearVelocity = Vector3.zero
	end

	local speed = s.length / (Arrival.RUN_END - down)
	local gone = math.min(s.length, speed * (t - down))
	local goal = s.pointAt(gone)
	local y = groundAt(s, goal.X, goal.Z) + ROOT_Y
	local off = goal - s.root.Position
	if s.shot == #SHOTS and not s.caughtUp then -- the camera is coming back: be where you should be, if something held you up
		s.caughtUp = true
		if Vector3.new(off.X, 0, off.Z).Magnitude > 20 then
			s.root.CFrame = s.root.CFrame.Rotation + Vector3.new(goal.X, y, goal.Z)
			return
		end
	end

	if s.flies then
		local aloft = s.hum:GetAttribute("Aloft") == true
		s.flown = s.flown or aloft
		if s.flown and not aloft and gone > s.length / 2 then
			s.flies = false -- touched down: on foot from here
			player:SetAttribute("AutoFly", nil)
		else
			local share = gone / math.max(1, s.length)
			local up = FLY_HEIGHT * math.clamp(math.min(share, 1 - share) / 0.15, 0, 1)
			local v = (Vector3.new(goal.X, y + up, goal.Z) - s.root.Position) * 4
			if share >= 1 then
				v = Vector3.new(v.X, -12, v.Z) -- down to the ground, so the flight ends
			end
			local most = math.max(40, speed * 1.6)
			player:SetAttribute("AutoFly", if v.Magnitude > most then v.Unit * most else v)
			return
		end
	end
	local flat = Vector3.new(off.X, 0, off.Z)
	s.hum.WalkSpeed = math.clamp(flat.Magnitude * 4, 4, math.max(24, speed * 1.4)) -- eases to a stop, hurries if it's behind
	s.hum:Move(if flat.Magnitude > 1 then flat.Unit else Vector3.zero)
end)

-- The camera, after the camera scripts and everything that adds to them.
RunService:BindToRenderStep("TelhiArrival", Enum.RenderPriority.Camera.Value + 3, function()
	local cam = workspace.CurrentCamera
	local s = scene
	if not s then
		if handover then
			local u = (os.clock() - handover.at) / HANDOVER
			if u >= 1 or player:GetAttribute("Strategic") or not player:GetAttribute("Mode") then
				handover = nil
			else
				cam.CFrame = handover.from:Lerp(cam.CFrame, u)
			end
		end
		return
	end
	local t = now(s)
	if t >= Arrival.LENGTH then
		finish()
		return
	end
	black.BackgroundTransparency = math.clamp(t / FADE, 0, 1)
	local i, left = 1, math.max(0, t)
	while i < #SHOTS and left >= Arrival.SHOTS[i] do
		left -= Arrival.SHOTS[i]
		i += 1
	end
	local shot = SHOTS[i] :: any
	if s.shot ~= i then
		s.shot = i
		if shot.start then
			shot.start(s)
		end
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = shot.frame(s, left / Arrival.SHOTS[i], t)
	cam.Focus = CFrame.new(s.root.Position)
end)

remote.OnClientEvent:Connect(begin)
player:GetAttributeChangedSignal("Mode"):Connect(entered)
entered()
remote:FireServer() -- ready
