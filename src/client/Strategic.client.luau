-- Strategic View: press ` in battle for a top-down camera, strategy-game style, and command your creeps and your hero.
-- Left-drag or click to select (Shift adds), right-click the ground to move the selection there, WASD / arrows to pan,
-- mouse wheel to zoom. Press ` again to go back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local command = ReplicatedStorage:WaitForChild("Command") :: RemoteEvent
local BugView = require(script.Parent.BugView)
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local gui = Instance.new("ScreenGui")
gui.Name = "TelhiStrategic"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- frame positions are viewport pixels, same as WorldToViewportPoint
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local box = Instance.new("Frame")
box.BackgroundColor3 = Color3.fromRGB(80, 160, 255)
box.BackgroundTransparency = 0.8
box.BorderSizePixel = 0
box.Visible = false
box.Parent = gui
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(120, 190, 255)
stroke.Parent = box

local help = Instance.new("TextLabel")
help.Size = UDim2.new(1, 0, 0, 28)
help.Position = UDim2.new(0, 0, 1, -150) -- above the card track
help.BackgroundTransparency = 0.4
help.BackgroundColor3 = Color3.new(0, 0, 0)
help.TextColor3 = Color3.new(1, 1, 1)
help.Font = Enum.Font.GothamBold
help.TextScaled = true
help.Parent = gui

-- Card track: one card per platoon you have out (the server's Platoons folder under you), empty slots after them.
local CARD_W, CARD_H, SLOTS = 66, 102, 8
local rail = Instance.new("Frame")
rail.AnchorPoint = Vector2.new(0.5, 1)
rail.Position = UDim2.new(0.5, 0, 1, 0)
rail.Size = UDim2.new(0.95, 0, 0, 50)
rail.BackgroundColor3 = Color3.fromRGB(75, 75, 75)
rail.BorderSizePixel = 0
rail.Parent = gui
local track = Instance.new("ScrollingFrame")
track.AnchorPoint = Vector2.new(0.5, 1)
track.Position = UDim2.new(0.5, 0, 1, -18)
track.Size = UDim2.new(0.85, 0, 0, CARD_H + 8)
track.BackgroundTransparency = 1
track.BorderSizePixel = 0
track.ScrollingDirection = Enum.ScrollingDirection.X
track.AutomaticCanvasSize = Enum.AutomaticSize.X
track.CanvasSize = UDim2.new()
track.ScrollBarThickness = 4
track.Parent = gui
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 12)
layout.Parent = track

local function cardText(parent: Instance, text: string, y: number, h: number, size: number)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.new(0, 2, 0, y)
	t.Size = UDim2.new(1, -4, 0, h)
	t.RichText = true
	t.Text = text
	t.TextColor3 = Color3.fromRGB(40, 30, 20)
	t.Font = Enum.Font.Fantasy
	t.TextSize = size
	t.TextWrapped = true
	t.Parent = parent
	return t
end

local toggleCard: (data: Instance) -> () -- set below, once selection exists

local function redrawCards(folder: Instance)
	for _, c in track:GetChildren() do
		if c ~= layout then -- ClearAllChildren would Destroy the layout, and a destroyed instance can't be re-parented
			c:Destroy()
		end
	end
	local list = folder:GetChildren()
	for i = 1, math.max(SLOTS, #list) do
		local data = list[i]
		local card = Instance.new(if data then "TextButton" else "Frame") :: GuiObject
		card.Size = UDim2.fromOffset(CARD_W, CARD_H)
		card.BorderSizePixel = 0
		card.BackgroundColor3 = if data then Color3.fromRGB(255, 245, 180) else Color3.fromRGB(230, 230, 230)
		card.LayoutOrder = if data then data:GetAttribute("Order") or 0 else 2 ^ 30 -- LayoutOrder is an int; math.huge wraps negative
		card.Parent = track
		if data then
			local button = card :: TextButton
			button.Text, button.AutoButtonColor = "", true
			button.Activated:Connect(function()
				toggleCard(data)
			end)
			cardText(card, "<u>" .. string.upper(data.Name) .. "</u>", 2, 28, 12)
			cardText(card, string.format("%d/%d", data:GetAttribute("Alive") or 0, data:GetAttribute("Total") or 0), CARD_H - 22, 20, 14)
		end
	end
end

task.spawn(function()
	local folder = player:WaitForChild("Platoons")
	local function watch(card: Instance)
		card.AttributeChanged:Connect(function()
			redrawCards(folder)
		end)
		redrawCards(folder)
	end
	folder.ChildAdded:Connect(watch)
	folder.ChildRemoved:Connect(function()
		redrawCards(folder)
	end)
	for _, c in folder:GetChildren() do
		watch(c)
	end
	redrawCards(folder)
end)

local on = false
local focus, zoom = Vector3.zero, 90
-- Your hero (its character, with a SelectionBox) and your creeps (BugView ids; BugView draws their highlight).
local selected: { [any]: SelectionBox | boolean } = {}
local dragStart: Vector2? = nil
local heroGoal: Vector3? = nil

local function myHum(): Humanoid?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if hum and hum.Health > 0 then hum else nil
end

-- The hero model's Body, which the hero is drawn and picked by.
local function heroBody(): BasePart?
	local hero = player.Character and player.Character:FindFirstChild("HeroBody")
	return hero and hero:FindFirstChild("Body") :: BasePart?
end

local function clearSelection()
	for key, sb in selected do
		if typeof(key) == "number" then
			BugView.select(key, false)
		else
			(sb :: SelectionBox):Destroy()
		end
	end
	table.clear(selected)
end

local function pick(key: any)
	if selected[key] then
		return
	end
	if typeof(key) == "number" then
		BugView.select(key, true)
		selected[key] = true
		return
	end
	local body = heroBody()
	if body then
		local sb = Instance.new("SelectionBox")
		sb.Adornee = body
		sb.Color3 = Color3.fromRGB(120, 255, 120)
		sb.LineThickness = 0.08
		sb.Parent = body
		selected[key] = sb
	end
end

-- A platoon card: select its living units (replacing the selection unless Shift), or deselect them if all already are.
toggleCard = function(data: Instance)
	local ids = {}
	for s in string.gmatch(data:GetAttribute("Ids") or "", "%d+") do
		local id = tonumber(s) :: number
		if BugView.bugs[id] then
			ids[#ids + 1] = id
		end
	end
	local all = #ids > 0
	for _, id in ids do
		all = all and selected[id] == true
	end
	if all then
		for _, id in ids do
			BugView.select(id, false)
			selected[id] = nil
		end
		return
	end
	if not (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)) then
		clearSelection()
	end
	for _, id in ids do
		pick(id)
	end
end

local function overTrack(p: Vector2): boolean
	local lo, size = track.AbsolutePosition, track.AbsoluteSize
	return p.X >= lo.X and p.X <= lo.X + size.X and p.Y >= lo.Y and p.Y <= lo.Y + size.Y
end

-- Your creeps (by BugView id) and your hero (by character), with where each is now.
local function myUnits(): { { key: any, pos: Vector3 } }
	local out = {}
	local now = os.clock()
	for id, v in BugView.bugs do
		if BugView.isMine(v) then
			table.insert(out, { key = id, pos = BugView.position(v, now) })
		end
	end
	local body = heroBody()
	if myHum() and body then
		table.insert(out, { key = player.Character, pos = body.Position })
	end
	return out
end

local function selectArea(a: Vector2, b: Vector2, add: boolean)
	if not add then
		clearSelection()
	end
	local cam = workspace.CurrentCamera
	local lo, hi = a:Min(b), a:Max(b)
	local click = (b - a).Magnitude < 6
	local best, bestDist = nil, 24 -- a click picks the nearest unit within this many pixels
	for _, u in myUnits() do
		local sp, visible = cam:WorldToViewportPoint(u.pos)
		if visible then
			local p = Vector2.new(sp.X, sp.Y)
			if click then
				local d = (p - a).Magnitude
				if d < bestDist then
					best, bestDist = u.key, d
				end
			elseif p.X >= lo.X and p.X <= hi.X and p.Y >= lo.Y and p.Y <= hi.Y then
				pick(u.key)
			end
		end
	end
	if best then
		pick(best)
	end
end

-- Where a click lands, and the surface's normal there: the map's parts (roofs, walls) and Terrain, not bugs or heroes;
-- off the map, the flat ground at y = 0.
local hitParams = RaycastParams.new()
hitParams.FilterType = Enum.RaycastFilterType.Include
local function ground(screen: Vector2): (Vector3?, Vector3)
	local ray = workspace.CurrentCamera:ViewportPointToRay(screen.X, screen.Y)
	hitParams.FilterDescendantsInstances = { workspace:FindFirstChild("Map"), workspace.Terrain }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, hitParams)
	if hit then
		return hit.Position, hit.Normal
	end
	if ray.Direction.Y >= -1e-3 then
		return nil, Vector3.yAxis
	end
	return ray.Origin + ray.Direction * (-ray.Origin.Y / ray.Direction.Y), Vector3.yAxis
end

-- Humanoid:MoveTo gives up after 8 seconds, so keep re-issuing until the hero gets there or gets a new order.
local function moveHero(hum: Humanoid, pos: Vector3)
	heroGoal = pos
	hum:MoveTo(pos)
	hum.MoveToFinished:Once(function(reached)
		if not reached and heroGoal == pos and myHum() == hum then
			moveHero(hum, pos)
		end
	end)
end

-- A ring flat on the clicked surface (normal n), and an arrow over it that grows, its tip on the spot.
local function marker(pos: Vector3, n: Vector3)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(120, 255, 120)
	p.Size = Vector3.new(0.2, 6, 6)
	local side = if math.abs(n.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	p.CFrame = CFrame.fromMatrix(pos + n * 0.2, n, n:Cross(side).Unit) -- a cylinder's axis is its X: along the normal
	local arrow = Instance.new("BillboardGui")
	arrow.Adornee, arrow.AlwaysOnTop, arrow.LightInfluence = p, true, 0
	arrow.Size = UDim2.fromScale(1, 1) -- in studs
	arrow.StudsOffsetWorldSpace = Vector3.new(0, 0.5, 0)
	local glyph = Instance.new("TextLabel")
	glyph.BackgroundTransparency, glyph.Size, glyph.TextScaled = 1, UDim2.fromScale(1, 1), true
	glyph.Text, glyph.Font = "▼", Enum.Font.GothamBold
	glyph.TextColor3, glyph.TextStrokeTransparency = Color3.fromRGB(120, 255, 120), 0
	glyph.Parent = arrow
	arrow.Parent = p
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(0.5), { Size = Vector3.new(0.2, 1, 1), Transparency = 1 }):Play()
	local grow = TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(arrow, grow, { Size = UDim2.fromScale(6, 6), StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(glyph, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.6), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(p, 1.1)
end

local function orderMove(screen: Vector2)
	local pos, normal = ground(screen)
	if not pos or next(selected) == nil then
		return
	end
	local ids = {}
	for key in selected do
		if typeof(key) == "number" then
			table.insert(ids, key)
		elseif key == player.Character then
			local hum = myHum()
			if hum then
				moveHero(hum, pos)
			end
		end
	end
	if #ids > 0 then
		command:FireServer(ids, pos)
	end
	marker(pos, normal)
end

local function setOn(value: boolean)
	if on == value then
		return
	end
	on = value
	player:SetAttribute("Strategic", value or nil) -- local only; ShiftLock and Strike read it
	gui.Enabled = value
	local cam = workspace.CurrentCamera
	if value then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		focus = if root then Vector3.new(root.Position.X, 0, root.Position.Z) else Vector3.zero
		controls:Disable() -- WASD pans the camera instead of walking
		cam.CameraType = Enum.CameraType.Scriptable
	else
		clearSelection()
		dragStart = nil
		heroGoal = nil -- your own controls take over
		box.Visible = false
		controls:Enable()
		cam.CameraType = Enum.CameraType.Custom
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			cam.CameraSubject = hum
		end
	end
end

-- Mouse clicks skip the `processed` check: Strike's ContextActionService binding on MouseButton1 can mark them processed.
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.Backquote then
		if not processed then -- not while typing in chat
			setOn(not on and player:GetAttribute("Mode") ~= nil)
		end
	elseif not on then
		return
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		local at = UserInputService:GetMouseLocation()
		dragStart = if overTrack(at) then nil else at -- a card click isn't a ground click (it would clear the selection)
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		orderMove(UserInputService:GetMouseLocation())
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if on and dragStart and input.UserInputType == Enum.UserInputType.MouseButton1 then
		local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		selectArea(dragStart, UserInputService:GetMouseLocation(), shift)
		dragStart = nil
		box.Visible = false
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if on and input.UserInputType == Enum.UserInputType.MouseWheel then
		zoom = math.clamp(zoom * (1 - input.Position.Z * 0.12), 25, 320)
	end
end)

player:GetAttributeChangedSignal("Mode"):Connect(function()
	if not player:GetAttribute("Mode") then
		setOn(false) -- left the battle
	end
end)

local PAN = {
	[Enum.KeyCode.W] = Vector3.new(0, 0, -1), [Enum.KeyCode.Up] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.S] = Vector3.new(0, 0, 1), [Enum.KeyCode.Down] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.A] = Vector3.new(-1, 0, 0), [Enum.KeyCode.Left] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.D] = Vector3.new(1, 0, 0), [Enum.KeyCode.Right] = Vector3.new(1, 0, 0),
}

-- After the camera scripts, so nothing overrides our camera or frees/locks the mouse after us.
RunService:BindToRenderStep("TelhiStrategic", Enum.RenderPriority.Camera.Value + 2, function(dt)
	if not on then
		return
	end
	local move = Vector3.zero
	if not UserInputService:GetFocusedTextBox() then
		for key, dir in PAN do
			if UserInputService:IsKeyDown(key) then
				move += dir
			end
		end
	end
	focus += move * zoom * 1.2 * dt
	if focus.Magnitude > 1300 then -- the map is 2400 x 2400
		focus = focus.Unit * 1300
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(focus + Vector3.new(0, zoom, zoom * 0.55), focus)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default

	local n = 0
	for key, sb in selected do
		if typeof(key) == "number" then
			if BugView.bugs[key] then
				n += 1
			else
				selected[key] = nil -- died
			end
		elseif key == player.Character and myHum() then
			n += 1
		else
			(sb :: SelectionBox):Destroy()
			selected[key] = nil -- died
		end
	end
	help.Text = string.format("STRATEGIC VIEW  |  %d selected  |  drag: select (Shift adds)  |  right-click: move  |  WASD: pan  |  wheel: zoom  |  `: back", n)

	if dragStart then
		local now = UserInputService:GetMouseLocation()
		local lo, hi = dragStart:Min(now), dragStart:Max(now)
		box.Position = UDim2.fromOffset(lo.X, lo.Y)
		box.Size = UDim2.fromOffset(hi.X - lo.X, hi.Y - lo.Y)
		box.Visible = (hi - lo).Magnitude > 6
	end
end)
