-- Ability 6's dragonflies (server/Transport.luau): draws each by the server's clock, holds whoever it carries in his seat, and tells its owner how it goes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Path = require(ReplicatedStorage.Shared.Transport)
local Units = require(ReplicatedStorage.Shared.Units)
local BugView = require(script.Parent.BugView) :: any
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Transport") :: RemoteEvent
local folder = workspace:WaitForChild("Transports")
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local gui = Instance.new("ScreenGui")
gui.Name = "TransportHint"
gui.ResetOnSpawn = false
gui.DisplayOrder = 13 -- over the war council's map
gui.Parent = player:WaitForChild("PlayerGui")
local hint = Ui.text(gui, "", UDim2.fromScale(0.7, 0.045), UDim2.fromScale(0.15, 0.085), Ui.YELLOW)
hint.TextXAlignment = Enum.TextXAlignment.Center
local said, saidUntil = "", 0
remote.OnClientEvent:Connect(function(text: string)
	said, saidUntil = text, os.clock() + 4
end)

local NAMES = { attack = "Dragonfly Dropship", defend = "Red Dragonfly Dropship" }
-- The model as BugAnim takes them: everything welded to the Body, which alone is anchored (as RoomCreeps.luau).
local function build(side: string): (Model, BasePart, CFrame)
	local model = Units.build(Units.byName[NAMES[side]])
	model:ScaleTo(Path.SCALE)
	local body = model:FindFirstChild("Body") :: BasePart
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p ~= body then
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, false, true
			local w = Instance.new("Weld")
			w.Part0, w.Part1, w.C0 = body, p, body.CFrame:ToObjectSpace(p.CFrame)
			w.Parent = p
		end
	end
	body.Anchored, body.CanCollide, body.CanQuery, body.CanTouch = true, false, false, false
	body:SetAttribute("Aloft", true) -- BugAnim beats its wings
	return model, body, body.CFrame.Rotation
end

local drawn = {} -- by the server's model: { model, body, rest }
local riding: Humanoid? = nil -- your own hero's, while he's aboard

local function rider(m: Instance): (Humanoid?, BasePart?)
	local plr = Players:GetPlayerByUserId(m:GetAttribute("Owner"))
	local char = plr and plr.Character
	return char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function alight(landed: Vector3?)
	local hum = riding :: Humanoid
	riding = nil
	controls:Enable()
	player:SetAttribute("Arriving", nil)
	if hum.Parent then
		hum.PlatformStand = false
		local root = hum.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
		if landed and root then
			root.CFrame = CFrame.new(landed) * root.CFrame.Rotation
		end
	end
end

local function word(m: Instance, now: number): string
	local phase = m:GetAttribute("Phase")
	local left = math.max(0, math.ceil(m:GetAttribute("Start") + m:GetAttribute("Time") - now))
	if phase == "coming" then
		return `TRANSPORT IN {left}: STAY HERE`
	elseif phase == "waiting" then
		return "GET TO YOUR TRANSPORT"
	elseif phase == "carrying" then
		return if m:GetAttribute("Picked") then `LANDING WHERE YOU POINTED IN {left}` else `BACK TO THE HIVE IN {left}. M, THEN RIGHT-CLICK THE MAP: LAND THERE INSTEAD`
	end
	return ""
end

-- Before the camera, so that he, his mount and the view agree.
RunService:BindToRenderStep("TelhiTransport", Enum.RenderPriority.Camera.Value - 1, function()
	local now = workspace:GetServerTimeNow()
	local bugs = workspace:FindFirstChild("Bugs")
	local text, aboard, landed = "", false, nil
	for _, m in folder:GetChildren() do
		if not m:GetAttribute("Phase") or not bugs then
			continue
		end
		local d = drawn[m]
		if not d then
			local model, body, rest = build(m:GetAttribute("Side"))
			d = { model = model, body = body, rest = rest }
			drawn[m] = d
			model:PivotTo(Path.at(m, now) * rest * body.CFrame:Inverse() * model:GetPivot())
			model.Parent = bugs
		end
		local cf = Path.at(m, now)
		if not (BugView.stageBase and BugView.stageBase(d.model, cf * d.rest)) then
			d.body.CFrame = cf * d.rest
		end
		local mine = m:GetAttribute("Owner") == player.UserId
		if m:GetAttribute("Phase") == "carrying" then
			local hum, root = rider(m)
			if hum and root and hum.Health > 0 then
				root.CFrame = cf * CFrame.new(Path.SEAT)
				if mine then
					aboard = true
					if not riding then
						riding = hum
						controls:Disable()
						player:SetAttribute("Arriving", true) -- no attacks, no ShiftLock, no Strategic View
					end
					hum.PlatformStand = true
					root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
				end
			end
		end
		if mine then
			text, landed = word(m, now), m:GetAttribute("Landed")
		end
	end
	for m, d in drawn do
		if m.Parent ~= folder then
			d.model:Destroy()
			drawn[m] = nil
		end
	end
	if riding and not aboard then
		alight(landed)
	end
	text = if os.clock() < saidUntil then said else text
	if hint.Text ~= text then
		hint.Text = text
	end
end)
