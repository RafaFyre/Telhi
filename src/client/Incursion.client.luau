-- A Fungal Incursion on your screen (server/Incursion.luau runs it): the flights in, with your own hero and camera when
-- you're aboard, the match's status along the top, and the sick air over the zone.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Zone = require(ReplicatedStorage.Shared.Incursion)
local DropShip = require(script.Parent.DropShip)
local HeroArm = require(script.Parent.HeroArm)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Incursion") :: RemoteEvent
local status = ReplicatedStorage:WaitForChild("Status") :: StringValue
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local FADE = 1 -- seconds the flight takes to come up from black
local KNEEL = 1.1 -- seconds a legend stays down on landing
local BLEND = 0.7 -- seconds the camera takes to come back behind you
-- The camera while you ride, from the vehicle.
local RIDE = {
	dragonfly = Vector3.new(26, 13, 30), helicopter = Vector3.new(30, 14, 34),
	airship = Vector3.new(62, 14, 72), bird = Vector3.new(16, 17, 44),
}

------------------------------------------------------------------ the screen

local gui = Instance.new("ScreenGui")
gui.Name = "IncursionHud"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
local black = Instance.new("Frame")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new()
black.BorderSizePixel = 0
black.BackgroundTransparency = 1
black.Parent = gui
local line = Ui.text(gui, "", UDim2.fromScale(0.6, 0.032), UDim2.fromScale(0.2, 0.075), Ui.WHITE, Enum.Font.BuilderSansBold)
line.TextXAlignment = Enum.TextXAlignment.Center
line.Visible = false
gui.Parent = player:WaitForChild("PlayerGui")

local function showStatus()
	line.Text = status.Value
end
status.Changed:Connect(showStatus)
showStatus()

------------------------------------------------------------------ flights

local flights: { any } = {} -- on the way now, whoever is aboard
local ride = nil :: any -- your own part in one: { began, by, i, spot, land, root, hum, done }

local function now(began: number): number
	return workspace:GetServerTimeNow() - began
end

local flightConnection, riderConnection
local function finish()
	local r = ride
	if not r then
		return
	end
	ride = nil
	RunService:UnbindFromRenderStep("TelhiIncursion")
	if riderConnection then riderConnection:Disconnect() riderConnection = nil end
	player:SetAttribute("Arriving", nil)
	black.BackgroundTransparency = 1
	controls:Enable()
	if r.hum.Parent then
		r.hum.PlatformStand = false
	end
	if player:GetAttribute("Mode") then -- (else the menu has the camera already)
		local cam = workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Custom
		if r.hum.Parent then
			cam.CameraSubject = r.hum
		end
	end
end

local function beginFlight(began: number, by: string, lanes: { any })
	if not player:GetAttribute("Mode") then
		return -- in the menu
	end
	local flight = { began = began, by = by, lanes = {} }
	table.insert(flights, flight)
	for n, lane in lanes do
		local ship = DropShip.build(by)
		DropShip.pose(ship, lane.spot + Zone.fly(by, 0), 0)
		ship.model.Parent = workspace
		flight.lanes[n] = { ship = ship, spot = lane.spot }
		for i, rider in lane.riders do
			if rider.id ~= player.UserId then continue end
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum then
				finish()
				ride = {
					began = began, by = by, i = i, jumpAt = Zone.jumpAt(by, i), landAt = Zone.landAt(by, i), spot = lane.spot, land = rider.land, root = root, hum = hum,
					done = Zone.landAt(by, i) + BLEND + (if by == "bird" then KNEEL else 0),
				}
				player:SetAttribute("Arriving", true) -- no attacks, no ShiftLock, no Strategic View
				black.BackgroundTransparency = 0
				controls:Disable()
			end
		end
	end
end

local function updateFlights()
	for n = #flights, 1, -1 do
		local f = flights[n]
		local t = now(f.began)
		local over = t >= Zone.FLIGHTS[f.by].length or not player:GetAttribute("Mode")
		local offset = if over then Vector3.zero else Zone.fly(f.by, t)
		for _, lane in f.lanes do
			if over then
				lane.ship.model:Destroy()
			else
				DropShip.pose(lane.ship, lane.spot + offset, t)
			end
		end
		if over then
			table.remove(flights, n)
		end
	end
	if #flights == 0 and flightConnection then
		flightConnection:Disconnect()
		flightConnection = nil
	end
end

-- Your hero: held in its seat, through the air, and for a legend down on one knee where it hits.
local function updateRider()
	local r = ride
	if not r then
		return
	end
	if player.Character ~= r.root.Parent or r.hum.Health <= 0 or not player:GetAttribute("Mode") then
		finish()
		return
	end
	local t = now(r.began)
	local feet = Zone.rider(r.by, r.i, r.spot, r.land, t)
	local since = t - r.landAt
	-- shortcut: the kneel is the whole body dipped and tipped forward; give the landing a pose of its own in BugAnim.
	local down = if r.by == "bird" and since >= 0 then 1 - math.clamp(since / KNEEL, 0, 1) ^ 4 else 0
	r.hum.PlatformStand = true
	r.root.CFrame = CFrame.new(feet + Vector3.new(0, ROOT_Y - down * 0.9, 0)) * CFrame.Angles(-0.4 * down, 0, 0)
	r.root.AssemblyLinearVelocity, r.root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
end

-- The camera, after the camera scripts.
local function updateCamera()
	local r = ride
	if not r then
		return
	end
	local t = now(r.began)
	if t >= r.done then
		finish()
		return
	end
	black.BackgroundTransparency = math.clamp(t / FADE, 0, 1)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	local jump, land = r.jumpAt, r.landAt
	local function riding(at: number): CFrame
		local ship = r.spot + Zone.fly(r.by, at)
		return CFrame.lookAt(ship + RIDE[r.by], ship + Vector3.new(0, 6, 0))
	end
	local cf, back = nil, 0 -- back: when the camera starts back to you
	if t < jump then
		cam.CFrame = riding(t)
		return
	elseif r.by == "bird" then
		local hero = r.root.Position
		if t < land - 0.8 then -- over your shoulder, all the way down
			cam.CFrame = CFrame.lookAt(hero + Vector3.new(5, 15, 12), hero - Vector3.new(0, 6, 0))
			return
		end
		cf, back = CFrame.lookAt(r.land + Vector3.new(15, 3, -24), hero), land + KNEEL -- low on the ground, as you hit it
	else
		cf, back = riding(jump), jump
	end
	local u = TweenService:GetValue(math.clamp((t - back) / (r.done - back), 0, 1), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	cam.CFrame = cf:Lerp(HeroArm.frame(r.root.Parent, r.root), u)
end

remote.OnClientEvent:Connect(function(began, by, lanes)
	beginFlight(began, by, lanes)
	if #flights > 0 and not flightConnection then
		flightConnection = RunService.PreRender:Connect(updateFlights)
	end
	if ride and not riderConnection then
		riderConnection = RunService.PreSimulation:Connect(updateRider)
		RunService:BindToRenderStep("TelhiIncursion", Enum.RenderPriority.Camera.Value + 3, updateCamera)
	end
end)

------------------------------------------------------------------ being in one

local resetAir = nil :: (() -> ())?

local function entered()
	local inside = player:GetAttribute("Mode") == "Incursion"
	line.Visible = inside
	if resetAir then
		resetAir()
		resetAir = nil
	end
	if not inside then
		black.BackgroundTransparency = 1
		return
	end
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if air then
		local color, decay, density = air.Color, air.Decay, air.Density
		resetAir = function()
			air.Color, air.Decay, air.Density = color, decay, density
		end
		if Zone.ground(ReplicatedStorage:GetAttribute("IncursionTier") or 1) == "fungalheart" then
			air.Color, air.Decay, air.Density = Color3.fromRGB(190, 140, 168), Color3.fromRGB(96, 52, 84), 0.42
		else
			air.Color, air.Decay, air.Density = Color3.fromRGB(176, 178, 122), Color3.fromRGB(96, 92, 50), 0.42
		end
	end
	if ReplicatedStorage:GetAttribute("IncursionKind") == "drop" then
		black.BackgroundTransparency = 0 -- until the flight begins; if none comes, up again
		task.delay(8, function()
			if not ride then
				black.BackgroundTransparency = 1
			end
		end)
	end
end
player:GetAttributeChangedSignal("Mode"):Connect(entered)
entered()
remote:FireServer() -- ready
