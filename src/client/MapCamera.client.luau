-- The map camera: press V in battle to pan over the whole map, however big it is (made for Revelation's mega map). It only looks: orders
-- are Strategic View's (`), which has its own camera. Left-drag grabs the ground, WASD / arrows pan (Shift: three times
-- as fast), the wheel zooms to the pointer, right- or middle-drag and Q / E turn and tilt. V again goes back.
-- On Revelation's mega map a button drops an Elder Shellrazer where you click next (MegaMap.luau), and its generals have their orders here:
-- press one, then click where it goes (a push: also where to).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local MapPan = require(script.Parent.MapPan)
local Ui = require(script.Parent.Ui)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local MegaLayout = require(ReplicatedStorage.Shared.MegaLayout)
local Council = require(ReplicatedStorage.Shared.Council)
local Orders = require(ReplicatedStorage.Shared.Orders)
local player = Players.LocalPlayer
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local GLIDE = 0.8 -- seconds from the hero up to the map
local FLING = 0.15 -- seconds the map slides on at the speed it was let go
local CLEAR = 400 -- past this many studs the haze thins with distance, or the ground would fade out

local gui = Instance.new("ScreenGui")
gui.Name = "TelhiMapCamera"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local help = Ui.text(gui, "Drag or WASD: pan  ·  Shift: faster  ·  Wheel: zoom  ·  Right-drag or Q / E: turn  ·  V: back",
	UDim2.new(1, 0, 0, 24), UDim2.new(0, 0, 1, -40), Ui.WHITE, Enum.Font.BuilderSansBold)
help.TextXAlignment = Enum.TextXAlignment.Center

local goal, shown -- the wanted view and the one on the screen (MapPan); nil while it's off
local noticeGui = Instance.new("ScreenGui") -- what an order paid you
noticeGui.Name, noticeGui.ResetOnSpawn = "TelhiOrderNotice", false
noticeGui.Parent = player:WaitForChild("PlayerGui")
local notice = Ui.text(noticeGui, "", UDim2.new(0.5, 0, 0, 26), UDim2.new(0.25, 0, 0.075, 108), Ui.YELLOW, Enum.Font.BuilderSansBold)
notice.TextXAlignment = Enum.TextXAlignment.Center

-- The drop: the button, a line saying what came of it, and a ring under the pointer while you pick the spot.
local picking: any = false -- the drop is true, an order its row (Orders.LIST)
local firstSpot: Vector3? = nil -- where they form up, once that's been clicked
local dropRemote = ReplicatedStorage:WaitForChild("MegaDrop") :: RemoteEvent
local PICK = "Click the ground to drop it. Click the button again to cancel."
local say = Ui.text(gui, "", UDim2.new(0.5, 0, 0, 26), UDim2.new(0.25, 0, 1, -150), Ui.YELLOW, Enum.Font.BuilderSansBold)
say.TextXAlignment = Enum.TextXAlignment.Center
local ring = Instance.new("Part")
ring.Name, ring.Shape = "DropSpot", Enum.PartType.Cylinder
ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
ring.Size = Vector3.new(6, 2 * MegaLayout.CRUSH, 2 * MegaLayout.CRUSH)
ring.Material, ring.Color, ring.Transparency = Enum.Material.Neon, Color3.fromRGB(255, 150, 40), 0.45
local function pick(value: any)
	picking, firstSpot = value, nil
	say.Text = if value == true then PICK elseif value then `{value.name}: click {if value.id == "form" then "where they form up" else "the spot"}. Press the order again to cancel.` else ""
	ring.Color = if value == true then Color3.fromRGB(255, 150, 40) else Ui.YELLOW
	ring.Parent = nil
end
local dropButton = Ui.button(gui, "DROP SHELLRAZER", UDim2.new(0, 260, 0, 58), UDim2.new(0.5, -130, 1, -112), Ui.YELLOW, function()
	pick(not picking)
end)
local function tell(text: string)
	if not picking then
		say.Text = text
		task.delay(6, function()
			if say.Text == text then
				say.Text = ""
			end
		end)
	end
end
dropRemote.OnClientEvent:Connect(tell)

-- The generals' orders. Commands (Revelation.luau): 1 to 3 is your wing, 0 every wing.
local orderRemote = ReplicatedStorage:WaitForChild("WingOrder") :: RemoteEvent
local board = Instance.new("Frame")
board.Size, board.Position = UDim2.new(0, 268, 0.8, 0), UDim2.new(0, 14, 0.09, 0)
board.BackgroundTransparency = 1
board.Parent = gui
local boardTitle = Ui.text(board, "", UDim2.fromScale(1, 0.045), UDim2.fromScale(0, 0), Ui.YELLOW)
local WINGS = { [0] = "SUPREME GENERAL: ALL WINGS", "LEFT WING ORDERS", "CENTRE ORDERS", "RIGHT WING ORDERS" }
local wait, ready = 2, 0 -- which of Orders.WAITS; when the next order may go
local orderButtons = {}
for i, o in Orders.LIST do
	orderButtons[o.id] = Ui.button(board, o.name, UDim2.fromScale(1, 0.07), UDim2.fromScale(0, 0.055 + (i - 1) * 0.077), Ui.WHITE, function()
		pick(if picking == o then false else o)
	end)
end
local waitButton
waitButton = Ui.button(board, "", UDim2.fromScale(1, 0.07), UDim2.fromScale(0, 0.055 + #Orders.LIST * 0.077), Ui.GREEN, function()
	wait = wait % #Orders.WAITS + 1
end)
local mega: Model? = nil -- the mega map (MegaMap.luau), while that's what is looked at: it isn't in Surfaces
local function drawBoard()
	local mine = player:GetAttribute("Commands")
	board.Visible = mega ~= nil and mine ~= nil and mega:FindFirstChild("March") ~= nil
	if not board.Visible then
		return
	end
	local left = math.ceil(ready - os.clock())
	boardTitle.Text = if left > 0 then `NEXT ORDER IN {left}` else WINGS[mine]
	waitButton:FindFirstChild("Label").Text = `PUSH AFTER {Council.clock(Orders.WAITS[wait])}`
	for id, b in orderButtons do
		b:FindFirstChild("Label").TextColor3 = if picking and picking ~= true and picking.id == id then Ui.YELLOW elseif left > 0 then Ui.DIM else Ui.WHITE
	end
end
orderRemote.OnClientEvent:Connect(function(text: string, out: boolean?)
	if out then -- one that's refused costs no time
		ready = os.clock() + Orders.EVERY
	end
	tell(text)
	if not goal then -- away from the map: a line of its own, over the battle
		notice.Text = text
		task.delay(4, function()
			if notice.Text == text then
				notice.Text = ""
			end
		end)
	end
end)
local function over(g: GuiObject): boolean
	local p, lo, size = UserInputService:GetMouseLocation(), g.AbsolutePosition, g.AbsoluteSize
	return g.Visible and p.X >= lo.X and p.X <= lo.X + size.X and p.Y >= lo.Y and p.Y <= lo.Y + size.Y
end

local from: CFrame, at = CFrame.identity, 0 -- where it glides in from, and when it began
local grabbed: Vector3?, slide = nil, Vector3.zero -- the ground held by the pointer, and how fast it's dragged
local spinning: Vector2? = nil
local center, width, depth = Vector3.zero, 0, 0
local air: Atmosphere?, density, thinned = nil, 0, 0 -- its own density, and the last one set here

local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Include

local function groundAt(x: number, z: number): number
	if not mega then
		return Surfaces.ground(x, z)
	end
	local hit = workspace:Raycast(Vector3.new(x, center.Y + 1000, z), Vector3.new(0, -1100, 0), rays)
	return if hit then hit.Position.Y else center.Y
end

local function measure(root: BasePart?)
	mega = workspace:FindFirstChild("MegaMap") :: Model?
	if mega and root and root.Position.Y > mega:GetAttribute("Ground") - 500 then
		rays.FilterDescendantsInstances = { mega }
		center = Vector3.new(0, mega:GetAttribute("Ground"), 0)
		width, depth = mega:GetAttribute("BattleWidth"), mega:GetAttribute("BattleDepth")
		return
	end
	mega = nil
	local map = workspace:FindFirstChild("Map") :: Model?
	if not map then
		return
	end
	local ground = map:FindFirstChild("Ground") :: BasePart?
	local size
	if ground then
		center, size = ground.Position, ground.Size
	else
		local cf, box = map:GetBoundingBox()
		center, size = cf.Position, box
	end
	width, depth = map:GetAttribute("BattleWidth") or size.X, map:GetAttribute("BattleDepth") or size.Z
end

local function close()
	if not goal then
		return
	end
	goal, shown, grabbed, spinning = nil, nil, nil, nil
	gui.Enabled = false
	pick(false)
	if air and air.Density == thinned then -- else the battle has set a new sky since
		air.Density = density
	end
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

local function open()
	local mode = player:GetAttribute("Mode")
	-- Strategic: Strategic View or a leap has the camera
	if not mode or mode == "Tutorial" or player:GetAttribute("Arriving") or player:GetAttribute("Strategic") then
		return
	end
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	measure(root)
	-- the server only drops for a tester (MegaMap.allowed)
	dropButton.Visible = mega ~= nil and (game:GetService("RunService"):IsStudio() or player.UserId == game.CreatorId)
	local p = if root then root.Position else center
	local look = cam.CFrame.LookVector
	goal = { focus = Vector3.new(p.X, groundAt(p.X, p.Z), p.Z), dist = 400, yaw = math.atan2(-look.X, -look.Z), pitch = math.rad(55) }
	shown = table.clone(goal)
	from, at, slide = cam.CFrame, os.clock(), Vector3.zero
	air = Lighting:FindFirstChildOfClass("Atmosphere")
	if air then
		density, thinned = air.Density, air.Density
	end
	gui.Enabled = true
	player:SetAttribute("Strategic", true) -- frees the mouse, hides the HUD and holds your strikes, as Strategic View does
	controls:Disable()
end

local function covered(): boolean -- the battle map (M) or the settings are over the field
	return player:GetAttribute("MapOpen") or player:GetAttribute("MenuOpen") or false
end

-- The ground under the pointer, from the focus, for each stud of dist.
local function under(): Vector3
	local m = UserInputService:GetMouseLocation()
	return MapPan.under(MapPan.back(shown.yaw, shown.pitch), workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y).Direction)
end

-- The spot on the ground the pointer is on.
local function pointed(): Vector3
	local m = UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 15000, rays) -- a ray's longest
	return if hit then hit.Position else shown.focus + under() * shown.dist
end

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.V then
		if processed then -- typing in chat
			return
		elseif goal then
			close()
		else
			open()
		end
	elseif not goal or covered() then
		return
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and (over(dropButton) or over(board)) then
		return -- the button takes it
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and picking then
		local spot = pointed()
		local o = picking
		if o == true then
			pick(false)
			dropRemote:FireServer(spot)
		elseif o.id == "form" and not firstSpot then
			firstSpot = spot
			say.Text = `{o.name}: now click where they push to.`
		else
			local from = firstSpot
			pick(false)
			if os.clock() >= ready then
				orderRemote:FireServer({ id = o.id, at = from or spot, to = if from then spot else nil, wait = if from then Orders.WAITS[wait] else nil })
			else
				tell(`One order every {Orders.EVERY} seconds.`)
			end
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and os.clock() - at > GLIDE then
		grabbed, slide = shown.focus + under() * shown.dist, Vector3.zero
		goal.focus = shown.focus -- a grab stops a slide
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3 then
		spinning = UserInputService:GetMouseLocation()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and grabbed then
		grabbed = nil
		goal.focus += slide * FLING
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3 then
		spinning = nil
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if goal and not covered() and not grabbed and input.UserInputType == Enum.UserInputType.MouseWheel then
		local cam = workspace.CurrentCamera
		local v = cam.ViewportSize
		MapPan.zoom(goal, 0.82 ^ input.Position.Z, under(), MapPan.far(width, depth, cam.FieldOfView, v.X / v.Y))
	end
end)

for _, name in { "Mode", "Arriving", "MatchOver" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if not player:GetAttribute("Mode") or player:GetAttribute("Arriving") or player:GetAttribute("MatchOver") then
			close()
		end
	end)
end

local K = Enum.KeyCode
local PAN = {
	[K.W] = Vector3.new(0, 0, -1), [K.Up] = Vector3.new(0, 0, -1),
	[K.S] = Vector3.new(0, 0, 1), [K.Down] = Vector3.new(0, 0, 1),
	[K.A] = Vector3.new(-1, 0, 0), [K.Left] = Vector3.new(-1, 0, 0),
	[K.D] = Vector3.new(1, 0, 0), [K.Right] = Vector3.new(1, 0, 0),
}
local function down(k: Enum.KeyCode): boolean
	return UserInputService:IsKeyDown(k)
end

-- After the camera scripts, so nothing overrides our camera or locks the mouse after us.
RunService:BindToRenderStep("TelhiMapCamera", Enum.RenderPriority.Camera.Value + 2, function(dt)
	if not goal then
		return
	elseif mega and not mega.Parent then -- removed
		close()
		return
	end
	local cam = workspace.CurrentCamera
	if not UserInputService:GetFocusedTextBox() and not covered() then
		local move = Vector3.zero
		for k, dir in PAN do
			if down(k) then
				move += dir
			end
		end
		if move.Magnitude > 0 and not grabbed then
			local fast = if down(K.LeftShift) or down(K.RightShift) then 3 else 1
			goal.focus += CFrame.Angles(0, shown.yaw, 0):VectorToWorldSpace(move.Unit) * shown.dist * fast * dt
		end
		MapPan.turn(goal, ((if down(K.Q) then 1 else 0) - (if down(K.E) then 1 else 0)) * 1.8 * dt, 0)
	end
	if spinning then
		local m = UserInputService:GetMouseLocation()
		MapPan.turn(goal, -(m.X - spinning.X) * 0.006, (m.Y - spinning.Y) * 0.006)
		spinning = m
	end
	MapPan.keep(goal, center, width, depth)
	goal.focus = Vector3.new(goal.focus.X, groundAt(goal.focus.X, goal.focus.Z), goal.focus.Z)
	if grabbed then
		local step = grabbed - (shown.focus + under() * shown.dist)
		step = Vector3.new(step.X, 0, step.Z)
		slide = slide:Lerp(step / math.max(dt, 1 / 240), 0.3)
		shown.focus += step
		MapPan.keep(shown, center, width, depth)
		goal.focus = Vector3.new(shown.focus.X, goal.focus.Y, shown.focus.Z)
	end
	MapPan.ease(shown, goal, dt)

	local eye = shown.focus + MapPan.back(shown.yaw, shown.pitch) * shown.dist
	local lift = math.max(0, groundAt(eye.X, eye.Z) + 10 - eye.Y) -- over a hill between it and the focus
	local want = CFrame.lookAt(eye, shown.focus) + Vector3.new(0, lift, 0)
	local t = (os.clock() - at) / GLIDE
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = if t < 1 then from:Lerp(want, TweenService:GetValue(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)) else want
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	drawBoard()
	if picking then
		ring.CFrame = CFrame.new(pointed() + Vector3.new(0, 4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Parent = workspace
	end
	if air and air.Density == thinned then
		air.Density = density * math.min(1, CLEAR / shown.dist)
		thinned = air.Density -- as Roblox rounded it
	end
end)
