-- Main menu on black: the title and a column of mode boards on the left, taken down by a claw (MenuRig); Settings and Credits bottom right.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)
local WorldMapView = require(script.Parent.WorldMapView)
local CampaignParty = require(script.Parent.CampaignParty)
local IncursionPanel = require(script.Parent.IncursionPanel)
local Hub = require(script.Parent.Hub)
local MenuRig = require(script.Parent.MenuRig)
local Rank = require(script.Parent.Rank)
local Config = require(ReplicatedStorage.Shared.Config)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local play = ReplicatedStorage:WaitForChild("Play") :: RemoteEvent
local quickMatch = ReplicatedStorage:WaitForChild("QuickMatch") :: RemoteEvent
local joinResult = ReplicatedStorage:WaitForChild("JoinResult") :: RemoteEvent

local travelGui = Instance.new("ScreenGui")
travelGui.Name = "Travel"
travelGui.ResetOnSpawn = false
travelGui.DisplayOrder = 100
local banner = Ui.text(travelGui, "", UDim2.fromScale(.56,.045), UDim2.fromScale(.22,.02), Ui.YELLOW)
banner.TextXAlignment = Enum.TextXAlignment.Center
banner.BackgroundColor3 = Color3.fromRGB(20,18,16)
banner.BackgroundTransparency = .18
local function updateTravel()
	local place = player:GetAttribute("TravelTo")
	travelGui.Enabled = place ~= nil
	banner.Text = if place then "Travelling to " .. place .. "..." else ""
end
player:GetAttributeChangedSignal("TravelTo"):Connect(updateTravel)
updateTravel()
travelGui.Parent = playerGui

while player:GetAttribute("TutorialDone") == nil do
	player:GetAttributeChangedSignal("TutorialDone"):Wait()
end

-- Only the lobby has a menu. A city or campaign server sets ServerKind before TutorialDone, so this is reliable here.
if ReplicatedStorage:GetAttribute("ServerKind") ~= "lobby" then
	return
end

-- Keep the battle map out of the menu camera.
local camera = workspace.CurrentCamera
local function menuCamera()
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(Vector3.new(0,5000,0), Vector3.new(0,5100,-1))
end
if not player:GetAttribute("Mode") then -- the tutorial's own server starts it before this script gets here
	menuCamera()
end

local gui = Instance.new("ScreenGui")
gui.Name = "MainMenu"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
MenuRig.build(gui)

-- One line for Quick Match progress and errors.
local message = Ui.text(gui, "", UDim2.fromScale(0.32, 0.05), UDim2.fromScale(0.65, 0.74), Ui.WHITE, Enum.Font.BuilderSansBold)
message.ZIndex = 4 -- over the black the claw leaves
message.TextXAlignment = Enum.TextXAlignment.Right

local function startMode(mode: string)
	if mode=="Tutorial" then
		if player:GetAttribute("DrillFade") then return end
		player:SetAttribute("DrillFade",true)
		task.wait(.95)
	end
	play:FireServer(mode)
	gui.Enabled = false
	GuiService.SelectedObject = nil
	camera.CameraType = Enum.CameraType.Custom
end

local firstEnabled: GuiObject? = nil -- first usable button, for gamepad focus

-- Back to the menu, unless a campaign has taken over (its map runs the screen then).
local function showMenu()
	if player:GetAttribute("Campaign") or player:GetAttribute("Revelation") then
		return
	end
	menuCamera()
	MenuRig.reset()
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
	else
		MenuRig.reset() -- no battle: bring the boards back
	end
end)

local function openCampaigns()
	gui.Enabled = false
	GuiService.SelectedObject = nil
	CampaignParty.open(showMenu)
end

local function openIncursion()
	gui.Enabled = false
	GuiService.SelectedObject = nil
	IncursionPanel.open(showMenu, function()
		camera.CameraType = Enum.CameraType.Custom
	end)
end

local function button(title: string, enabled: boolean, mode: string, highlight: boolean?)
	local b = MenuRig.board(title, enabled, highlight, function()
		if mode == "Onslaught" then
			openWorldMap()
		elseif mode == "QuickMatch" then
			findQuickMatch()
		elseif mode == "Campaigns" then
			openCampaigns()
		elseif mode == "Incursion" then
			openIncursion()
		else
			startMode(mode)
		end
	end)
	if enabled then
		firstEnabled = firstEnabled or b
	end
end

-- Rebuilt when the Tutorial is finished, so the modes unlock without rejoining.
local function buildButtons()
	MenuRig.clear()
	firstEnabled = nil
	local tutorialDone = player:GetAttribute("TutorialDone") == true
	local tour=player:GetAttribute("Tour")==true
	button("Onslaught", tutorialDone or tour, "Onslaught",tour)
	button("Quick Match", tutorialDone, "QuickMatch")
	button("Campaign", tutorialDone, "Campaigns")
	button("Fungal Incursion", tutorialDone, "Incursion")
	button("Revelation", tutorialDone, "Revelation")
	button("Proving Grounds", tutorialDone, "ProvingGrounds")
	button("Tutorial", not tour, "Tutorial", not tutorialDone and not tour)
end
buildButtons()
player:GetAttributeChangedSignal("Tour"):Connect(buildButtons)
player:GetAttributeChangedSignal("TutorialDone"):Connect(buildButtons)

local function afterTutorial(b: GuiObject)
	local function unlock() b.Visible=player:GetAttribute("TutorialDone")==true end
	unlock()
	player:GetAttributeChangedSignal("TutorialDone"):Connect(unlock)
end
local function smallButton(text: string, right: number, onClick: () -> ())
	afterTutorial(MenuRig.small(text, right, onClick))
end
local rankPanel = MenuRig.panel()
Rank.fill(rankPanel)
afterTutorial(rankPanel)
smallButton("SETTINGS", 354, function()
	(playerGui:WaitForChild("TelhiSettings"):WaitForChild("Open") :: BindableEvent):Fire()
end)
-- Match searching (Config.Pvp): Quick Match, the world map and Revelation. The server keeps the choice in the Pvp attribute.
local pvpRemote = ReplicatedStorage:WaitForChild("Pvp") :: RemoteEvent
local pvpBoard = MenuRig.small("PVP: ON", 574, function()
	pvpRemote:FireServer(player:GetAttribute("Pvp") ~= true)
end)
afterTutorial(pvpBoard)
local function showPvp()
	(pvpBoard:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel).Text = if player:GetAttribute("Pvp") then "PVP: ON" else "PVP: OFF"
end
player:GetAttributeChangedSignal("Pvp"):Connect(showPvp)
showPvp()
-- shortcut: placeholder credits card; fill in the real names.
local credits = MenuRig.card("TELHI\nCredits coming soon")
smallButton("CREDITS", 134, function()
	credits.Visible = not credits.Visible
end)

gui.Parent = playerGui
ReplicatedStorage:WaitForChild("Drill").OnClientEvent:Connect(function(action)
	if action=="retry" then
		player:SetAttribute("DrillFade",nil)
		showMenu()
		banner.Text="Training server unavailable. Try Tutorial again."
		travelGui.Enabled=true
		task.delay(5,updateTravel)
	end
end)
if player:GetAttribute("Mode") then gui.Enabled=false else showMenu() end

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
local revelation = false -- in one, Mode comes and goes with each assault; the attribute's end is what brings the menu back
player:GetAttributeChangedSignal("Revelation"):Connect(function()
	revelation = player:GetAttribute("Revelation") ~= nil
	if revelation then
		gui.Enabled = false
	else
		back()
	end
end)
player:GetAttributeChangedSignal("Mode"):Connect(function()
	if player:GetAttribute("Mode") == nil and not player:GetAttribute("Campaign") and not revelation then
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
