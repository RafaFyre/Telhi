-- Main menu over the live map: title plate, a centred column of mode buttons, Settings and Credits underneath.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local WorldMapView = require(script.Parent.WorldMapView)
local CampaignParty = require(script.Parent.CampaignParty)
local Hub = require(script.Parent.Hub)
local Config = require(ReplicatedStorage.Shared.Config)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local play = ReplicatedStorage:WaitForChild("Play") :: RemoteEvent
local quickMatch = ReplicatedStorage:WaitForChild("QuickMatch") :: RemoteEvent
local joinResult = ReplicatedStorage:WaitForChild("JoinResult") :: RemoteEvent

while player:GetAttribute("TutorialDone") == nil do
	player:GetAttributeChangedSignal("TutorialDone"):Wait()
end

-- Only the lobby has a menu. A city or campaign server sets ServerKind before TutorialDone, so this is reliable here.
if ReplicatedStorage:GetAttribute("ServerKind") ~= "lobby" then
	return
end

-- The live map sits behind the menu.
local camera = workspace.CurrentCamera
local function menuCamera()
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(Vector3.new(70, 45, 70), Vector3.zero)
end
menuCamera()

local gui = Instance.new("ScreenGui")
gui.Name = "MainMenu"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
local bg = Instance.new("Frame") -- clear: the live battle shows behind the menu
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundTransparency = 1
bg.Parent = gui
-- Every menu piece is placed on a canvas with the mockup's shape (795 x 522), filling the screen's height from the
-- left, so buttons keep the mockup's proportions on any screen instead of stretching on wide ones.
local canvas = Instance.new("Frame")
canvas.Size = UDim2.fromScale(1, 1)
canvas.BackgroundTransparency = 1
canvas.Parent = bg
local aspect = Instance.new("UIAspectRatioConstraint")
aspect.AspectRatio = 795 / 522
aspect.Parent = canvas
-- The same canvas centred on the screen, for the buttons; the title plate stays on the left one.
local middle = canvas:Clone()
middle.AnchorPoint = Vector2.new(0.5, 0)
middle.Position = UDim2.fromScale(0.5, 0)
middle.Parent = bg

-- Flat menu: light title plate, yellow mode buttons, orange small buttons, dark lettering with an underline bar.
local INK = Color3.fromRGB(30, 30, 30)
local BUTTON = Color3.fromRGB(255, 220, 80)
local SMALL = Color3.fromRGB(255, 160, 80)
local function label(parent: Instance, value: string, size: UDim2, pos: UDim2): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Text = value
	t.TextColor3 = INK
	t.Font = Enum.Font.BuilderSansBold
	t.TextScaled = true
	t.Parent = parent
	return t
end
local function bar(parent: Instance, x: number, y: number, w: number, h: number)
	local b = Instance.new("Frame")
	b.Position = UDim2.fromScale(x, y)
	b.Size = UDim2.fromScale(w, h)
	b.BackgroundColor3 = INK
	b.BorderSizePixel = 0
	b.Parent = parent
end
local titlePlate = Instance.new("Frame")
titlePlate.Size = UDim2.fromScale(0.438, 0.148)
titlePlate.Position = UDim2.fromScale(0.01, 0.063)
titlePlate.BackgroundColor3 = Color3.fromRGB(232, 232, 232)
titlePlate.BorderSizePixel = 0
titlePlate.Parent = canvas
label(titlePlate, "T E L H I", UDim2.fromScale(0.9, 0.52), UDim2.fromScale(0.05, 0.04)).Font = Enum.Font.BuilderSansExtraBold
bar(titlePlate, 0.04, 0.58, 0.94, 0.08)
label(titlePlate, "EMPIRES BIG & SMALL", UDim2.fromScale(0.9, 0.24), UDim2.fromScale(0.05, 0.71))

-- One line for Quick Match progress and errors.
local message = Ui.text(bg, "", UDim2.fromScale(0.32, 0.05), UDim2.fromScale(0.65, 0.9), Ui.WHITE, Enum.Font.GothamBold)
message.TextXAlignment = Enum.TextXAlignment.Right

local column = Instance.new("Frame")
column.BackgroundTransparency = 1
column.Size = UDim2.fromScale(0.3, 0.615)
column.Position = UDim2.fromScale(0.35, 0.239)
column.Parent = middle
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0.044, 0)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = column

local function startMode(mode: string)
	play:FireServer(mode)
	gui.Enabled = false
	GuiService.SelectedObject = nil
	camera.CameraType = Enum.CameraType.Custom
end

local firstEnabled: GuiObject? = nil -- first usable button, for gamepad focus

-- Back to the menu, unless a campaign has taken over (its map runs the screen then).
local function showMenu()
	if player:GetAttribute("Campaign") then
		return
	end
	menuCamera()
	gui.Enabled = true
	if UserInputService.GamepadEnabled and firstEnabled then
		GuiService.SelectedObject = firstEnabled
	end
end

local function openWorldMap()
	gui.Enabled = false
	GuiService.SelectedObject = nil
	local onslaught = if Config.Hub.enabled then Hub else WorldMapView -- the hub's map table opens the world map
	onslaught.open(showMenu, function()
		startMode("QuickMatch") -- the lobby's own Onslaught battle
	end)
end

-- Quick Match asks the server for the busiest open city. In Studio, or if every city is full, the server says
-- to fall back, and we play the lobby's own battle instead.
local finding = false
local function findQuickMatch()
	if finding then
		return
	end
	finding = true
	message.Text = "Finding a battle..."
	quickMatch:FireServer()
end
joinResult.OnClientEvent:Connect(function(ok: boolean, text: string, fallback: boolean?)
	if not finding or not gui.Enabled then
		return -- a reply meant for the world map
	end
	message.Text = text
	if ok then
		return -- teleporting; keep the message up
	end
	finding = false
	if fallback then
		task.delay(1.5, function()
			message.Text = ""
			startMode("QuickMatch")
		end)
	end
end)

local function openCampaigns()
	gui.Enabled = false
	GuiService.SelectedObject = nil
	CampaignParty.open(showMenu)
end

local order = 0
local function button(title: string, enabled: boolean, mode: string?, highlight: boolean?)
	order += 1
	local b = Instance.new("TextButton")
	b.Text = ""
	b.Size = UDim2.fromScale(1, 0.165)
	b.LayoutOrder = order
	b.BorderSizePixel = 0
	b.BackgroundColor3 = if enabled then BUTTON else BUTTON:Lerp(Color3.new(0.5, 0.5, 0.5), 0.6) -- locked until the Tutorial is done
	b.AutoButtonColor = enabled
	b.Selectable = enabled
	if highlight then
		local rim = Instance.new("UIStroke")
		rim.Color = Color3.new(1, 1, 1)
		rim.Thickness = 3
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Parent = b
	end
	label(b, string.upper(title), UDim2.fromScale(0.9, 0.44), UDim2.fromScale(0.05, 0.26))
	bar(b, 0.03, 0.72, 0.945, 0.09)
	b.Parent = column

	if enabled and mode then
		b.Activated:Connect(function()
			if mode == "Onslaught" then
				openWorldMap()
			elseif mode == "QuickMatch" then
				findQuickMatch()
			elseif mode == "Campaigns" then
				openCampaigns()
			else
				startMode(mode)
			end
		end)
		firstEnabled = firstEnabled or b
	end
end

-- Rebuilt when the Tutorial is finished, so the modes unlock without rejoining.
local function buildButtons()
	for _, c in column:GetChildren() do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
	firstEnabled = nil
	local tutorialDone = player:GetAttribute("TutorialDone") == true
	button("Onslaught", tutorialDone, "Onslaught")
	button("Quick Match", tutorialDone, "QuickMatch")
	button("Campaign", tutorialDone, "Campaigns")
	button("Proving Grounds", tutorialDone, "ProvingGrounds")
	button("Tutorial", true, "Tutorial", not tutorialDone)
end
buildButtons()
player:GetAttributeChangedSignal("TutorialDone"):Connect(buildButtons)


local function smallButton(text: string, x: number, onClick: () -> ())
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromScale(0.126, 0.063)
	b.Position = UDim2.fromScale(x, 0.875)
	b.BackgroundColor3 = SMALL
	b.BorderSizePixel = 0
	b.Text = ""
	label(b, text, UDim2.fromScale(0.8, 0.42), UDim2.fromScale(0.1, 0.29))
	b.Activated:Connect(onClick)
	b.Parent = middle
end
smallButton("SETTINGS", 0.3675, function()
	(playerGui:WaitForChild("TelhiSettings"):WaitForChild("Open") :: BindableEvent):Fire()
end)
-- shortcut: placeholder credits card; fill in the real names.
local credits = Instance.new("TextButton")
credits.Size = UDim2.fromScale(0.3, 0.2)
credits.Position = UDim2.fromScale(0.69, 0.4) -- right of the column
credits.BackgroundColor3 = Color3.fromRGB(232, 232, 232)
credits.BorderSizePixel = 0
credits.Text = ""
credits.Visible = false
label(credits, "TELHI\nCredits coming soon", UDim2.fromScale(0.9, 0.8), UDim2.fromScale(0.05, 0.1))
credits.Activated:Connect(function()
	credits.Visible = false
end)
credits.Parent = middle
smallButton("CREDITS", 0.5065, function()
	credits.Visible = not credits.Visible
end)

gui.Parent = playerGui

showMenu()

-- Leaving a mode (Proving Grounds' Leave) clears Mode on the server, and quitting a Studio test campaign clears Campaign: bring the menu back.
-- Settings' RETURN TO HUB sets ReturnToHub first: open the hub instead (once, though both attributes may clear).
local function back()
	if player:GetAttribute("ReturnToHub") then
		player:SetAttribute("ReturnToHub", nil)
		openWorldMap()
	else
		showMenu()
	end
end
player:GetAttributeChangedSignal("Mode"):Connect(function()
	if player:GetAttribute("Mode") == nil and not player:GetAttribute("Campaign") then
		back()
	end
end)
player:GetAttributeChangedSignal("Campaign"):Connect(function()
	if player:GetAttribute("Campaign") then
		gui.Enabled = false
	elseif player:GetAttribute("Mode") == nil then
		back()
	end
end)
