-- The end of a match, in every mode: the camera pans and zooms over the map while VICTORY or DEFEAT stands across the screen, then the
-- match score and what it paid, then the leaderboard. The server's Score.luau says when, and counts it all.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local MapPan = require(script.Parent.MapPan)
local Ui = require(script.Parent.Ui)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local player = Players.LocalPlayer
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local FADE = 0.5
local BAR = 0.12 -- the black bars' share of the screen: enough to cover a battle's own score bar
local WIDEST = 1600 -- studs of map the shots cross at most
local MINE, OTHER = Color3.fromRGB(70, 125, 245), Color3.fromRGB(215, 60, 50) -- as Carnage's bar
local CENTER, RIGHT = Enum.TextXAlignment.Center, Enum.TextXAlignment.Right

-- One shot for each page, from one view to another: x and z in half maps from its middle, dist in studs, yaw and pitch in degrees.
-- shortcut: they stay within 420 studs, where the haze is thin; fly higher only by thinning it (MapCamera).
local SHOTS = {
	{ { x = -0.5, z = 0.35, dist = 420, yaw = 25, pitch = 42 }, { x = 0.05, z = 0.05, dist = 200, yaw = 50, pitch = 30 } },
	{ { x = 0.5, z = -0.3, dist = 170, yaw = 140, pitch = 28 }, { x = 0, z = -0.1, dist = 280, yaw = 110, pitch = 36 } },
	{ { x = 0, z = 0.2, dist = 220, yaw = -60, pitch = 32 }, { x = 0, z = 0, dist = 420, yaw = 0, pitch = 50 } },
}

local show: any = nil -- { gui, shot, at, length, middle, half } while the end screen is up

local function box(parent: Instance, size: UDim2, pos: UDim2, color: Color3, clear: number?): Frame
	local f = Instance.new("Frame")
	f.Size, f.Position, f.BackgroundColor3, f.BorderSizePixel = size, pos, color, 0
	f.BackgroundTransparency = clear or 0
	f.Parent = parent
	return f
end

-- A page that fades in, and out again before its time is up (the last one stays until the screen goes).
local function page(gui: Instance, seconds: number, last: boolean?): CanvasGroup
	local g = Instance.new("CanvasGroup")
	g.Size, g.BackgroundTransparency, g.GroupTransparency = UDim2.fromScale(1, 1), 1, 1
	g.Parent = gui
	TweenService:Create(g, TweenInfo.new(FADE), { GroupTransparency = 0 }):Play()
	if not last then
		task.delay(seconds - FADE, function()
			TweenService:Create(g, TweenInfo.new(FADE), { GroupTransparency = 1 }):Play()
		end)
	end
	return g
end

local function subtitle(won: boolean): string
	local side = player:GetAttribute("Revelation")
	if side then
		return if (side == "attack") == won then "THE CAPITAL HAS FALLEN" else "THE CAPITAL STANDS"
	end
	return string.upper("The battle for " .. (ReplicatedStorage:GetAttribute("BattlePlace") or "the outskirts"))
end

local function titlePage(gui: Instance, result, seconds: number)
	local g, color = page(gui, seconds), if result.won then Ui.YELLOW else Ui.RED
	local word = Ui.text(g, if result.won then "V I C T O R Y" else "D E F E A T", UDim2.fromScale(0.84, 0.24), UDim2.fromScale(0.5, 0.47), Ui.WHITE)
	word.AnchorPoint, word.TextXAlignment = Vector2.new(0.5, 0.5), CENTER
	for _, y in { 0.33, 0.61 } do
		local line = box(g, UDim2.new(0, 0, 0, 3), UDim2.fromScale(0.5, y), color)
		line.AnchorPoint = Vector2.new(0.5, 0)
		TweenService:Create(line, TweenInfo.new(1.2, Enum.EasingStyle.Quint), { Size = UDim2.new(0.7, 0, 0, 3) }):Play()
	end
	Ui.text(g, subtitle(result.won), UDim2.fromScale(0.7, 0.045), UDim2.fromScale(0.15, 0.64), color, Enum.Font.BuilderSansBold).TextXAlignment = CENTER
	if not GuiService.ReducedMotionEnabled then
		local scale = Instance.new("UIScale")
		scale.Parent = word
		TweenService:Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Scale = 1.12 }):Play()
	end
end

-- A plate with a heading and { label, value } rows, the last of them large.
local function sheet(parent: Instance, heading: string, x: number, rows: { { string } })
	local p = Ui.plate(parent, UDim2.fromScale(0.36, 0.54), UDim2.fromScale(x, 0.23), false)
	Ui.text(p, heading, UDim2.fromScale(0.86, 0.11), UDim2.fromScale(0.07, 0.07), Ui.YELLOW)
	for i, row in rows do
		local last = i == #rows
		local y, h, color = 0.25 + (i - 1) * 0.15, if last then 0.13 else 0.09, if last then Ui.YELLOW else Ui.WHITE
		Ui.text(p, row[1], UDim2.fromScale(0.52, h), UDim2.fromScale(0.07, y), color, Enum.Font.BuilderSansBold)
		Ui.text(p, row[2], UDim2.fromScale(0.32, h), UDim2.fromScale(0.61, y), color).TextXAlignment = RIGHT
	end
end

local function rewardsPage(gui: Instance, result, seconds: number)
	local g = page(gui, seconds)
	local lines = {}
	for i, l in result.lines do
		lines[i] = { `{l[1]}  x{l[2]}`, tostring(l[3]) }
	end
	table.insert(lines, { "MATCH SCORE", tostring(result.score) })
	sheet(g, "SCORE", 0.13, lines)
	local _, _, _, rank = Progression.title(Progression.rankOf(player:GetAttribute("Bxp") or 0))
	sheet(g, "REWARDS", 0.51, {
		{ "Coin", `+{result.coin}` },
		{ "Prestige", `+{result.prestige}` },
		{ "RANK", rank },
	})
end

local COLUMNS = { { "CK", 0.5 }, { "HK", 0.61 }, { "D", 0.72 }, { "SCORE", 0.83 } } -- each one's left edge; the name has what's before them

local function boardPage(gui: Instance, result, seconds: number)
	local p = Ui.plate(page(gui, seconds, true), UDim2.fromScale(0.7, 0.66), UDim2.fromScale(0.15, 0.17), false)
	Ui.text(p, "LEADERBOARD", UDim2.fromScale(0.42, 0.075), UDim2.fromScale(0.05, 0.05), Ui.YELLOW)
	for _, c in COLUMNS do
		Ui.text(p, c[1], UDim2.fromScale(0.1, 0.05), UDim2.fromScale(c[2], 0.07), Ui.DIM).TextXAlignment = RIGHT
	end
	Ui.text(p, "CK creep kills  ·  HK hero kills  ·  D deaths", UDim2.fromScale(0.88, 0.035), UDim2.fromScale(0.06, 0.92), Ui.DIM, Enum.Font.BuilderSansBold).TextXAlignment = CENTER
	local list = Instance.new("ScrollingFrame")
	list.Size, list.Position = UDim2.fromScale(0.92, 0.75), UDim2.fromScale(0.04, 0.15)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness = 1, 0, 6
	list.CanvasSize, list.AutomaticCanvasSize = UDim2.new(), Enum.AutomaticSize.Y
	list.Parent = p
	local layout = Instance.new("UIListLayout")
	layout.Padding, layout.SortOrder = UDim.new(0, 4), Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i, r in result.rows do
		local me = r.id == player.UserId
		local row = box(list, UDim2.new(1, -8, 0, 32), UDim2.new(), Ui.DARK, if me then 0 else 0.35)
		row.LayoutOrder = i
		box(row, UDim2.new(0, 5, 1, 0), UDim2.new(), if r.won == result.won then MINE else OTHER)
		local color = if me then Ui.YELLOW else Ui.WHITE
		local name = Ui.text(row, `{i}   {r.name}`, UDim2.fromScale(0.46, 0.7), UDim2.fromScale(0.02, 0.15), color, Enum.Font.BuilderSansBold)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		for k, value in { r.ck, r.hk, r.d, r.score } do
			-- the headings are laid out on the plate, the rows on the list inside it
			Ui.text(row, tostring(value), UDim2.fromScale(0.1 / 0.92, 0.7), UDim2.fromScale((COLUMNS[k][2] - 0.04) / 0.92, 0.15), color).TextXAlignment = RIGHT
		end
	end
end

-- The middle of the battlefield and half of what the shots cross. Revelation's map is far too big for that: they stay round your hero.
local function field(): (Vector3, Vector3)
	local map = workspace:FindFirstChild("Map")
	local ground = map and map:FindFirstChild("Ground") :: BasePart?
	if ground and player:GetAttribute("Mode") ~= "Revelation" then
		local w, d = map:GetAttribute("BattleWidth") or ground.Size.X, map:GetAttribute("BattleDepth") or ground.Size.Z
		return ground.Position, Vector3.new(math.min(w, WIDEST) / 2, 0, math.min(d, WIDEST) / 2)
	end
	local body = player.Character
	return if body then body:GetPivot().Position else workspace.CurrentCamera.CFrame.Position, Vector3.new(300, 0, 300)
end

local function stop()
	if not show then
		return
	end
	show.gui:Destroy()
	show = nil
	player:SetAttribute("MatchOver", nil)
	player:SetAttribute("Strategic", nil)
	if not player:GetAttribute("Arriving") then -- an arrival has them, and gives them back itself
		controls:Enable()
	end
	if not player:GetAttribute("Mode") then
		return -- out of the battle: the menu, the hub or the campaign's map has the camera now
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
end

local function start(result)
	stop()
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "MatchEnd", false, true, 48 -- over the battle's own lines, under Settings
	local mine = { gui = gui }
	show = mine
	player:SetAttribute("MatchOver", true) -- local only: shuts Strategic View, the maps, the armory and a leap's aim
	task.wait(0.1) -- they give the camera and the controls back first
	if show ~= mine then
		return
	end
	player:SetAttribute("Strategic", true) -- frees the mouse, hides the HUD and holds your strikes, as Strategic View does
	controls:Disable()
	mine.middle, mine.half = field()
	local dim = box(gui, UDim2.fromScale(1, 1), UDim2.new(), Ui.INK, 0.75)
	box(gui, UDim2.fromScale(1, BAR), UDim2.new(), Color3.new())
	box(gui, UDim2.fromScale(1, BAR), UDim2.fromScale(0, 1 - BAR), Color3.new())
	gui.Parent = player:WaitForChild("PlayerGui")
	for i, draw in { titlePage, rewardsPage, boardPage } do
		mine.shot, mine.at, mine.length = SHOTS[i], os.clock(), result.times[i]
		if i == 2 then
			TweenService:Create(dim, TweenInfo.new(FADE), { BackgroundTransparency = 0.45 }):Play()
			local word = Ui.text(gui, if result.won then "VICTORY" else "DEFEAT", UDim2.fromScale(0.5, BAR * 0.5), UDim2.fromScale(0.25, BAR * 0.3), if result.won then Ui.YELLOW else Ui.RED)
			word.TextXAlignment = CENTER
		end
		draw(gui, result, result.times[i])
		task.wait(result.times[i])
		if show ~= mine then
			return
		end
	end
	stop()
end

;(ReplicatedStorage:WaitForChild("MatchEnd") :: RemoteEvent).OnClientEvent:Connect(start)
player:GetAttributeChangedSignal("Mode"):Connect(function()
	if not player:GetAttribute("Mode") then
		stop()
	end
end)

-- After every other camera, so nothing overrides the shot.
RunService:BindToRenderStep("TelhiMatchEnd", Enum.RenderPriority.Camera.Value + 3, function()
	if not show or not show.shot then
		return
	end
	local a, b = show.shot[1], show.shot[2]
	local t = if GuiService.ReducedMotionEnabled then 0.5 else math.min(1, (os.clock() - show.at) / show.length)
	local function at(k: string): number
		return a[k] + (b[k] - a[k]) * t
	end
	local middle, half = show.middle, show.half
	local onMap = player:GetAttribute("Mode") ~= "Revelation" -- (its map isn't in Surfaces)
	local function ground(x: number, z: number): number
		return if onMap then Surfaces.ground(x, z) else middle.Y
	end
	local x, z = middle.X + at("x") * half.X, middle.Z + at("z") * half.Z
	local focus = Vector3.new(x, ground(x, z), z)
	local eye = focus + MapPan.back(math.rad(at("yaw")), math.rad(at("pitch"))) * at("dist")
	local lift = math.max(0, ground(eye.X, eye.Z) + 10 - eye.Y) -- over a hill
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(eye + Vector3.new(0, lift, 0), focus)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end)
