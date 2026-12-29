-- The battle map: press M in a battle for a top-down view of it. Across the top, the battle's status (the Director's
-- Status line) and every running mission, each numbered as its marker on the map is. M again closes it.
-- It only shows: your hero still walks and fights under it.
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
view.Parent = gui

local legend = Ui.text(gui, "", UDim2.fromScale(0.96, 0.028), UDim2.fromScale(0.02, 0.965), Ui.WHITE, FONT)
legend.RichText = true
legend.TextXAlignment = Enum.TextXAlignment.Center
-- The two sides by their factions' names (Sides.luau).
local function nameSides()
	local ours = Factions.byId[ReplicatedStorage:GetAttribute("BattleFaction") or ""]
	local theirs = Factions.byId[ReplicatedStorage:GetAttribute("BattleEnemy") or ""]
	legend.Text = string.format(
		'<font color="#%s">▲ you</font>   <font color="#%s">● heroes</font>   <font color="#%s">● %s</font>   <font color="#%s">● %s</font>   ◆ points   <font color="#%s">● missions</font>   M: close',
		HERO:ToHex(), HERO:ToHex(), TELHI:ToHex(), if ours then ours.symbol .. " " .. ours.name else "Us",
		SWARM:ToHex(), if theirs then theirs.symbol .. " " .. (if theirs == ours then theirs.house else theirs.name) else "Enemy", Ui.YELLOW:ToHex()
	)
end
nameSides()
ReplicatedStorage:GetAttributeChangedSignal("BattleFaction"):Connect(nameSides)
ReplicatedStorage:GetAttributeChangedSignal("BattleEnemy"):Connect(nameSides)

-- What the view covers: its centre, and half its side in studs.
local center, half = Vector3.zero, 1200

local function place(g: GuiObject, x: number, z: number)
	g.Position = UDim2.fromScale(
		math.clamp(0.5 + (x - center.X) / (2 * half), 0, 1),
		math.clamp(0.5 + (z - center.Z) / (2 * half), 0, 1)
	)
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
	f.Parent = view
	return f
end)
local sites = pool(function() -- the camps (squares) and the points (diamonds)
	local f = outlined(shape(14, 3, false))
	f.Parent = view
	return f
end)
local heroes = pool(function()
	local f = outlined(shape(9, 4, true))
	f.BackgroundColor3 = HERO
	f.Parent = view
	return f
end)
local marks = pool(function()
	return badge(view, 26)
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
stashMark.Parent = view
local stashName = centred(stashMark, "STASH", Ui.WHITE)
stashName.Size, stashName.Position = UDim2.fromOffset(60, 14), UDim2.new(0.5, -30, 1, 2)

local you = shape(24, 5, false)
you.BackgroundTransparency = 1
centred(you, "▲", HERO)
you.Parent = view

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
	local ground = map:FindFirstChild("Ground") :: BasePart?
	local at, size
	if ground then
		at, size = ground.Position, ground.Size
	else
		local cf, box = map:GetBoundingBox()
		at, size = cf.Position, box
	end
	center, half = Vector3.new(at.X, 0, at.Z), math.max(map:GetAttribute("BattleWidth") or size.X, size.Z) / 2
	view.BackgroundColor3 = if ground then ground.Color else Color3.fromRGB(110, 150, 70)
	local copy = map:Clone()
	for _, p in copy:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Road" then -- hidden where the roads are Terrain (World.luau)
			p.Transparency = 0
		end
	end
	local mid = copy:GetPivot().Position:Lerp(center, SHRINK) -- where its centre ends up: ScaleTo shrinks it about its pivot
	copy:ScaleTo(copy:GetScale() * SHRINK)
	local up = half * SHRINK / math.tan(math.rad(FOV / 2))
	local vp, cam = Ui.viewport(view, copy, CFrame.lookAt(mid + Vector3.yAxis * up, mid, -Vector3.zAxis)) -- -z is up the screen
	cam.FieldOfView = FOV
	vp.ZIndex = 1
end

local function drawTroops()
	-- Merge markers closer than a dot width on large maps. Keep the two sides separate.
	local pixels=math.max(1,view.AbsoluteSize.X)
	local cell=math.max(40,2*half/math.clamp(pixels/10,32,100))
	for _, c in Troops.cells(cell) do
		local dot = troops.take()
		local size = math.clamp(3 + math.sqrt(c.n) * 1.2, 4, 18)
		dot.Size = UDim2.fromOffset(size, size)
		dot.BackgroundColor3 = if c.ally then TELHI else SWARM
		place(dot, c.x, c.z)
	end
	troops.finish()
end

local function drawSites()
	local onslaught = workspace:FindFirstChild("Onslaught")
	for _, p in if onslaught then onslaught:GetChildren() else {} do
		local m = sites.take()
		m.BackgroundColor3 = p.Color -- a Clash point wears its holder's colour
		m.Rotation = if p.Name == "Poi" then 45 else 0
		place(m, p.Position.X, p.Position.Z)
	end
	sites.finish()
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
		if m:GetAttribute("AiHero") then
			dot(rootOf(m))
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
local function setOpen(value: boolean)
	local mode = player:GetAttribute("Mode")
	value = value and mode ~= nil and mode ~= "ProvingGrounds" and mode ~= "Revelation" -- the arena has no battle to show, and Revelation has a map of its own
	if gui.Enabled == value then
		return
	end
	gui.Enabled = value
	player:SetAttribute("MapOpen", value or nil) -- local only; Strategic View ignores clicks while it's set
	if value then
		drawGround()
		drawnAt=os.clock()
		draw()
	else
		local copy = view:FindFirstChildOfClass("ViewportFrame")
		if copy then
			copy:Destroy() -- a whole second map: drawGround makes a fresh one next time anyway
		end
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.M then
		setOpen(not gui.Enabled)
	end
end)
player:GetAttributeChangedSignal("Mode"):Connect(function()
	setOpen(false)
end)

RunService.Heartbeat:Connect(function()
	if gui.Enabled and os.clock() - drawnAt >= RATE then
		drawnAt = os.clock()
		draw()
	end
end)
