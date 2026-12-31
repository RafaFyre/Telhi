-- The battle map: press M in a battle for a top-down view of it. Across the top, the battle's status (the Director's
-- Status line) and every running mission, each numbered as its marker on the map is. M again closes it.
-- The wheel zooms in on what the pointer is on and a drag pans; it opens as you left it, until the battle is over. The button beside it
-- brings it back to your hero.
-- It only shows: your hero still walks and fights under it. When you fall in Carnage it opens by itself (PickSpawn, Session.luau) and
-- each flag of ours is a button: where you come back.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Factions = require(ReplicatedStorage.Shared.Factions)
local Troops = require(script.Parent.Troops)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local status = ReplicatedStorage:WaitForChild("Status") :: StringValue

local spawnPick = ReplicatedStorage:WaitForChild("SpawnPick") :: RemoteEvent

local RATE = 0.2 -- seconds between redraws while open
local FOV = 20 -- narrow, so the view is nearly flat and a marker's place is a plain scale of its x, z
local SHRINK = 0.01 -- the map's copy is drawn this size: at full size the camera is ~7,000 studs up, where roofs and ground z-fight
local FONT = Enum.Font.BuilderSansBold
local TELHI, SWARM = Config.Flags.ally, Config.Flags.enemy
local HERO = Color3.fromRGB(120, 255, 120)

local gui = Instance.new("ScreenGui")
gui.Name = "BattleMap"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 4 -- over the HUD, under the armory
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local shade = Instance.new("Frame")
shade.Size = UDim2.fromScale(1, 1)
shade.BackgroundColor3 = Color3.new(0, 0, 0)
shade.BackgroundTransparency = 0.4
shade.BorderSizePixel = 0
shade.Parent = gui

local statusLabel = Ui.text(gui, "", UDim2.fromScale(0.96, 0.045), UDim2.fromScale(0.02, 0.01), Ui.WHITE, FONT)
statusLabel.TextXAlignment = Enum.TextXAlignment.Center

-- Room for 8 missions (Config.War.objective.max), four to a row.
local COLS, ROWS = 4, 2
local missionRow = Instance.new("Frame")
missionRow.BackgroundTransparency = 1
missionRow.Position, missionRow.Size = UDim2.fromScale(0.02, 0.065), UDim2.fromScale(0.96, 0.135)
missionRow.Parent = gui
local noMissions = Ui.text(missionRow, "No missions right now", UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0.35), Ui.DIM, FONT)
noMissions.TextXAlignment = Enum.TextXAlignment.Center

local casualties = Ui.plate(missionRow, UDim2.fromScale(.64,.94), UDim2.fromScale(.18,.03), false)
casualties.Name = "Casualties"
local heading = Ui.text(casualties, "CASUALTIES  /  ALL DAYS", UDim2.fromScale(1,.32), UDim2.fromScale(0,.06), Ui.WHITE, FONT)
heading.TextXAlignment = Enum.TextXAlignment.Center
local losses = {}
for i, color in {TELHI, SWARM} do
	local line = Ui.text(casualties, "", UDim2.fromScale(.46,.42), UDim2.fromScale(.02+(i-1)*.5,.47), color, FONT)
	line.TextXAlignment = Enum.TextXAlignment.Center
	losses[i] = line
end

local view = Instance.new("Frame")
view.AnchorPoint = Vector2.new(0.5, 0)
view.Position, view.Size = UDim2.fromScale(0.5, 0.215), UDim2.fromScale(0.74, 0.74)
view.SizeConstraint = Enum.SizeConstraint.RelativeYY -- square, as the map is
view.BorderColor3, view.BorderSizePixel = Ui.INK, 3
view.ClipsDescendants = true
view.Active = true -- a drag on it isn't one on the world under it
view.Parent = gui
local layer = Instance.new("Frame") -- the whole map, however much of it shows: every marker's place is on this
layer.BackgroundTransparency, layer.Size, layer.ZIndex = 1, UDim2.fromScale(1, 1), 2
layer.Parent = view

local legend = Ui.text(gui, "", UDim2.fromScale(0.96, 0.028), UDim2.fromScale(0.02, 0.965), Ui.WHITE, FONT)
legend.RichText = true
legend.TextXAlignment = Enum.TextXAlignment.Center
-- The two sides by their factions' names (Sides.luau).
local function nameSides()
	local ours = Factions.byId[ReplicatedStorage:GetAttribute("BattleFaction") or ""]
	local theirs = Factions.byId[ReplicatedStorage:GetAttribute("BattleEnemy") or ""]
	legend.Text = string.format(
		'<font color="#%s">▲ you</font>   <font color="#%s">● heroes</font>   <font color="#%s">● %s</font>   <font color="#%s">● %s</font>   ◆ points   <font color="#%s">● missions</font>   Wheel: zoom   Drag: pan   M: close',
		HERO:ToHex(), HERO:ToHex(), TELHI:ToHex(), if ours then ours.symbol .. " " .. ours.name else "Us",
		SWARM:ToHex(), if theirs then theirs.symbol .. " " .. (if theirs == ours then theirs.house else theirs.name) else "Enemy", Ui.YELLOW:ToHex()
	)
end
nameSides()
ReplicatedStorage:GetAttributeChangedSignal("BattleFaction"):Connect(nameSides)
ReplicatedStorage:GetAttributeChangedSignal("BattleEnemy"):Connect(nameSides)

-- The whole map: its centre, and half its side in studs.
local center, half = Vector3.zero, 1200

local function place(g: GuiObject, x: number, z: number)
	g.Position = UDim2.fromScale(
		math.clamp(0.5 + (x - center.X) / (2 * half), 0, 1),
		math.clamp(0.5 + (z - center.Z) / (2 * half), 0, 1)
	)
end

-- What shows of it: how many times nearer than the whole, and the spot in the middle, as shares of the map's sides.
local CLOSEST = 120 -- studs from the middle to the edge at the nearest zoom
local zoom, focus = 1, Vector2.new(0.5, 0.5)
local ground: { cam: Camera, pivot: Vector3 }? = nil -- the drawn ground's camera, and what the copy was shrunk about

local function aim()
	layer.Size = UDim2.fromScale(zoom, zoom)
	layer.Position = UDim2.fromScale(0.5 - focus.X * zoom, 0.5 - focus.Y * zoom)
	if ground then
		local at = center + Vector3.new(focus.X - 0.5, 0, focus.Y - 0.5) * (2 * half)
		local mid = ground.pivot:Lerp(at, SHRINK) -- where that spot is on the copy
		local up = half / zoom * SHRINK / math.tan(math.rad(FOV / 2))
		ground.cam.CFrame = CFrame.lookAt(mid + Vector3.yAxis * up, mid, -Vector3.zAxis) -- -z is up the screen
	end
end

local function look(x: number, y: number)
	focus = Vector2.new(math.clamp(x, 0, 1), math.clamp(y, 0, 1))
	aim()
end

-- Zooms by `factor`, keeping what's under the pointer where it is. at: the pointer, from the view's middle, in shares of its side.
local function zoomBy(factor: number, at: Vector2)
	local was = zoom
	zoom = math.clamp(zoom * factor, 1, math.max(1, half / CLOSEST))
	if zoom == 1 then
		look(0.5, 0.5) -- all the way out: the whole map
	else
		look(focus.X + at.X * (1 / was - 1 / zoom), focus.Y + at.Y * (1 / was - 1 / zoom))
	end
end

-- Markers of each kind, made as needed and reused. finish() hides the ones this redraw didn't ask for.
local function pool(make: () -> GuiObject)
	local list, n, visible = {}, 0, 0
	return {
		take = function(): any
			n += 1
			local g = list[n]
			if not g then
				g = make()
				list[n] = g
			end
			if n>visible then g.Visible = true end
			return g
		end,
		finish = function()
			for i = n + 1, visible do
				list[i].Visible = false
			end
			visible,n = n,0
		end,
	}
end

local function shape(size: number, z: number, round: boolean): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(size, size)
	f.BorderSizePixel = 0
	f.ZIndex = z
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
	end
	return f
end

local function outlined(f: Frame): Frame
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness = Ui.INK, 2
	s.Parent = f
	return f
end

local function centred(parent: Instance, text: string, color: Color3): TextLabel
	local t = Ui.text(parent, text, UDim2.fromScale(1, 1), UDim2.new(), color, FONT)
	t.TextXAlignment = Enum.TextXAlignment.Center
	return t
end

-- A mission's number in a yellow circle: on its line at the top and on the map.
local function badge(parent: Instance, size: number): Frame
	local f = outlined(shape(size, 6, true))
	f.BackgroundColor3 = Ui.YELLOW
	local n = centred(f, "", Ui.INK)
	n.Name = "Number"
	n:FindFirstChildOfClass("UIStroke"):Destroy() -- ink on yellow needs no outline
	f.Parent = parent
	return f
end

local troops = pool(function()
	local f = shape(4, 2, true)
	f.Parent = layer
	return f
end)
local sites = pool(function() -- the camps (squares) and the points (diamonds)
	local f = outlined(shape(14, 3, false))
	f.Parent = layer
	return f
end)
local heroes = pool(function()
	local f = outlined(shape(9, 4, true))
	f.BackgroundColor3 = HERO
	f.Parent = layer
	return f
end)
local marks = pool(function()
	return badge(layer, 26)
end)
local picked: Instance? = nil -- the flag you chose to come back at
local flagOf: { [GuiObject]: Instance } = {} -- by its button
local spawns = pool(function()
	local b = Instance.new("TextButton")
	b.AnchorPoint, b.Size, b.ZIndex = Vector2.new(0.5, 0.5), UDim2.fromOffset(38, 38), 7
	b.Text, b.BorderSizePixel = "", 0
	centred(outlined(b :: any), "", Ui.WHITE).Name = "Letter"
	b.Activated:Connect(function()
		picked = flagOf[b]
		spawnPick:FireServer(picked)
	end)
	b.Parent = layer
	return b
end)
local lines = 0
local rows = pool(function()
	local i = lines
	lines += 1
	local p = Ui.plate(missionRow, UDim2.new(1 / COLS, -8, 1 / ROWS, -6), UDim2.new(i % COLS / COLS, 4, i // COLS / ROWS, 3), false)
	local b = badge(p, 26)
	b.Position = UDim2.new(0, 20, 0.5, 0)
	local t = Ui.text(p, "", UDim2.new(1, -46, 1, -8), UDim2.fromOffset(40, 4), Ui.WHITE, FONT)
	t.Name = "Text"
	t.TextWrapped = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 18
	cap.Parent = t
	return p
end)

local stashMark = outlined(shape(16, 3, true))
stashMark.BackgroundColor3 = Color3.fromRGB(240, 200, 80)
stashMark.Parent = layer
local stashName = centred(stashMark, "STASH", Ui.WHITE)
stashName.Size, stashName.Position = UDim2.fromOffset(60, 14), UDim2.new(0.5, -30, 1, 2)

local you = shape(24, 5, false)
you.BackgroundTransparency = 1
centred(you, "▲", HERO)
you.Parent = layer

-- The ground from above: a copy of the map in a ViewportFrame, made each time the map opens.
-- shortcut: ViewportFrames don't draw Terrain, so a Terrain map shows its parts on plain ground; give such maps an
-- uploaded top-down picture when there is one.
local function drawGround()
	local old = view:FindFirstChildOfClass("ViewportFrame")
	if old then
		old:Destroy()
	end
	local map = workspace:FindFirstChild("Map") :: Model?
	if not map then
		return
	end
	local floor = map:FindFirstChild("Ground") :: BasePart?
	local at, size
	if floor then
		at, size = floor.Position, floor.Size
	else
		local cf, box = map:GetBoundingBox()
		at, size = cf.Position, box
	end
	center, half = Vector3.new(at.X, 0, at.Z), math.max(map:GetAttribute("BattleWidth") or size.X, size.Z) / 2
	view.BackgroundColor3 = if floor then floor.Color else Color3.fromRGB(110, 150, 70)
	local copy = map:Clone()
	for _, p in copy:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Road" then -- hidden where the roads are Terrain (World.luau)
			p.Transparency = 0
		end
	end
	local pivot = copy:GetPivot().Position -- ScaleTo shrinks it about this
	copy:ScaleTo(copy:GetScale() * SHRINK)
	local vp, cam = Ui.viewport(view, copy, CFrame.identity)
	cam.FieldOfView = FOV
	vp.ZIndex = 1
	ground = { cam = cam, pivot = pivot }
end

local function drawTroops()
	-- Merge markers closer than a dot width on large maps. Keep the two sides separate.
	local pixels=math.max(1,view.AbsoluteSize.X)
	local cell=math.max(40,2*half/zoom/math.clamp(pixels/10,32,100))
	local x, z, reach = center.X + (focus.X - 0.5) * 2 * half, center.Z + (focus.Y - 0.5) * 2 * half, if zoom == 1 then math.huge else half / zoom + cell
	for _, c in Troops.cells(cell) do
		if math.abs(c.x - x) > reach or math.abs(c.z - z) > reach then
			continue -- out of the view
		end
		local dot = troops.take()
		local size = math.clamp(3 + math.sqrt(c.n) * 1.2, 4, 18)
		dot.Size = UDim2.fromOffset(size, size)
		dot.BackgroundColor3 = if c.ally then TELHI else SWARM
		place(dot, c.x, c.z)
	end
	troops.finish()
end

local function drawSites()
	local folder = workspace:FindFirstChild("Onslaught") or workspace:FindFirstChild("CarnagePoints") -- never both
	for _, p in if folder then folder:GetChildren() else {} do
		local m = sites.take()
		m.BackgroundColor3 = p.Color -- a capture point wears its holder's colour
		m.Rotation = if p.Name == "Poi" then 45 else 0
		place(m, p.Position.X, p.Position.Z)
		if player:GetAttribute("PickSpawn") and p:GetAttribute("Ours") then
			local b = spawns.take()
			flagOf[b] = p
			b.BackgroundColor3 = if p == picked then HERO else TELHI
			b:FindFirstChild("Letter").Text = p:GetAttribute("Letter") or "HQ"
			place(b, p.Position.X, p.Position.Z)
		end
	end
	sites.finish()
	spawns.finish()
	local battle = ReplicatedStorage:GetAttribute("BattleType")
	local stash = battle ~= "Clash" and battle ~= "Incursion" and workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("FoodStash")
	stashMark.Visible = not not stash
	if stash then
		place(stashMark, stash.Position.X, stash.Position.Z)
	end
end

local function rootOf(char: Instance?): BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if hum and hum.Health > 0 then (char :: Instance):FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function drawHeroes()
	local function dot(root: BasePart?)
		if root then
			place(heroes.take(), root.Position.X, root.Position.Z)
		end
	end
	for _, plr in Players:GetPlayers() do
		local mode = plr:GetAttribute("Mode")
		if plr ~= player and mode and mode ~= "ProvingGrounds" and mode ~= "Revelation" then
			dot(rootOf(plr.Character))
		end
	end
	for _, m in workspace:GetChildren() do
		local root = m:GetAttribute("AiHero") and not m:GetAttribute("Foe") and rootOf(m)
		if root and root.Position.Y < 5000 then -- (a Revelation's are over it)
			dot(root)
		end
	end
	heroes.finish()
	local root = rootOf(player.Character)
	you.Visible = root ~= nil
	if root then
		place(you, root.Position.X, root.Position.Z)
		local look = root.CFrame.LookVector
		you.Rotation = math.deg(math.atan2(look.X, -look.Z))
	end
end

-- The server's list (Director.luau): { { text, x, z, ends (server time) } }.
local function drawMissions()
	local list = HttpService:JSONDecode(ReplicatedStorage:GetAttribute("Missions") or "[]")
	for i, ms in list do
		local row, mark = rows.take(), marks.take()
		row:FindFirstChild("Number", true).Text = tostring(i)
		row:FindFirstChild("Text").Text = string.format("%s, %ds left", ms.text, math.max(0, math.ceil(ms.ends - workspace:GetServerTimeNow())))
		mark:FindFirstChild("Number").Text = tostring(i)
		place(mark, ms.x, ms.z)
	end
	rows.finish()
	marks.finish()
	casualties.Visible = ReplicatedStorage:GetAttribute("ClashPhase") ~= nil
	noMissions.Visible = #list == 0 and not casualties.Visible
	local back = player:GetAttribute("PickSpawn")
	if back then
		local left = math.max(0, math.ceil(back - workspace:GetServerTimeNow()))
		noMissions.Text = if picked and picked:GetAttribute("Ours") then `Coming back in {left}`
			elseif left > 0 then `You fell. Click a blue point to come back there ({left})`
			else "You fell. Click a blue point to come back there"
	else
		noMissions.Text = "No missions right now"
	end
	if casualties.Visible then
		for i, side in {"Allied","Enemy"} do
			local dead = ReplicatedStorage:GetAttribute("Clash"..side.."Dead") or 0
			local number = tostring(dead):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
			losses[i].Text = side.." dead   "..number
		end
	end
end

local function draw()
	statusLabel.Text = status.Value
	drawSites()
	drawTroops()
	drawHeroes()
	drawMissions()
end

local drawnAt = 0
local left: { zoom: number, focus: Vector2 }? = nil -- how you left it, while the whole map shows to pick where to come back
local function setOpen(value: boolean)
	local mode = player:GetAttribute("Mode")
	value = value and mode ~= nil and not player:GetAttribute("MatchOver") and mode ~= "ProvingGrounds" and mode ~= "Revelation" -- the arena has no battle to show, and Revelation has a map of its own
	if gui.Enabled == value then
		return
	end
	gui.Enabled = value
	player:SetAttribute("MapOpen", value or nil) -- local only; Strategic View ignores clicks while it's set
	if value then
		if player:GetAttribute("PickSpawn") then
			left, zoom, focus = { zoom = zoom, focus = focus }, 1, Vector2.new(0.5, 0.5)
		end
		drawGround()
		aim()
		drawnAt=os.clock()
		draw()
	else
		local copy = view:FindFirstChildOfClass("ViewportFrame")
		if copy then
			copy:Destroy() -- a whole second map: drawGround makes a fresh one next time anyway
		end
		ground = nil
		if left then
			zoom, focus, left = left.zoom, left.focus, nil
		end
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M and not player:GetAttribute("PickSpawn") then
		setOpen(not gui.Enabled)
	end
end)
for _, name in { "Mode", "MatchOver" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		setOpen(false)
		zoom, focus = 1, Vector2.new(0.5, 0.5) -- another battle, another map
	end)
end

local grab: InputObject?, grabbed = nil, Vector3.zero -- the button or finger dragging it, and where it was last
view.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		grab, grabbed = input, input.Position
	end
end)
view.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local at = (Vector2.new(input.Position.X, input.Position.Y) - view.AbsolutePosition) / view.AbsoluteSize
		zoomBy(1.25 ^ input.Position.Z, at - Vector2.new(0.5, 0.5))
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if grab and gui.Enabled and (input == grab or input.UserInputType == Enum.UserInputType.MouseMovement) then
		local by = input.Position - grabbed
		grabbed = input.Position
		if zoom > 1 then
			look(focus.X - by.X / view.AbsoluteSize.X / zoom, focus.Y - by.Y / view.AbsoluteSize.Y / zoom)
		end
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input == grab then
		grab = nil
	end
end)

-- Beside the map, whatever the screen's shape: on a frame that lies just where the view does.
local beside = Instance.new("Frame")
beside.AnchorPoint, beside.Position, beside.Size, beside.SizeConstraint = view.AnchorPoint, view.Position, view.Size, view.SizeConstraint
beside.BackgroundTransparency, beside.ZIndex = 1, 0
beside.Parent = gui
Ui.button(beside, "RECENTER", UDim2.fromScale(0.2, 0.08), UDim2.fromScale(1.02, 0.46), Ui.WHITE, function()
	local root = rootOf(player.Character)
	if root then
		zoom = math.max(zoom, math.min(2, math.max(1, half / CLOSEST))) -- (the whole map has nowhere to move to)
		look(0.5 + (root.Position.X - center.X) / (2 * half), 0.5 + (root.Position.Z - center.Z) / (2 * half))
	end
end)

player:GetAttributeChangedSignal("PickSpawn"):Connect(function()
	picked = nil
	setOpen(false) -- (open already: it opens anew, whole)
	setOpen(player:GetAttribute("PickSpawn") ~= nil)
end)

RunService.Heartbeat:Connect(function()
	if gui.Enabled and os.clock() - drawnAt >= RATE then
		drawnAt = os.clock()
		draw()
	end
end)
