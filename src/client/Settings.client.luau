-- Telhi settings menu, toggled by Tab (Select on a gamepad) or the gear button in the top-right.
-- Not Esc: Roblox opens its own menu on Esc before any game script sees the key, and it can't be blocked.
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local leaveMode = ReplicatedStorage:WaitForChild("LeaveMode") :: RemoteEvent
local campaignCmd = ReplicatedStorage:WaitForChild("CampaignCmd") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "TelhiSettings"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.IgnoreGuiInset = true

local panel = Instance.new("Frame")
panel.Size = UDim2.fromScale(1, 1)
panel.BackgroundColor3 = Color3.new(0, 0, 0)
panel.BackgroundTransparency = 0.45
panel.Visible = false
panel.Parent = gui

local card = Ui.plate(panel, UDim2.fromScale(0.34, 0.56), UDim2.fromScale(0.33, 0.22), false)
local title = Ui.text(card, "SETTINGS", UDim2.new(1, -48, 0.1, 0), UDim2.new(0, 24, 0.05, 0), Ui.YELLOW)
title.TextXAlignment = Enum.TextXAlignment.Center
local hint = Ui.text(card, "Tab to close  ·  Esc for Roblox settings", UDim2.new(1, -48, 0.05, 0), UDim2.new(0, 24, 0.89, 0), Ui.WHITE, Enum.Font.BuilderSansBold)
hint.TextXAlignment = Enum.TextXAlignment.Center

local open = false
local function setOpen(value: boolean)
	open = value
	panel.Visible = value
	player:SetAttribute("MenuOpen", value) -- local only; ShiftLock frees the mouse while it's set
	GuiService.SelectedObject = nil
end

local function button(text: string, y: number, color: Color3, onClick: () -> ()): TextButton
	return Ui.button(card, text, UDim2.fromScale(0.8, 0.09), UDim2.fromScale(0.1, y), color, onClick)
end

local resume = button("RESUME", 0.15, Ui.GREEN, function()
	setOpen(false)
end)

-- The band plan's two settings (docs/band-plan.md section 8), as player attributes BugView reads. Nearby detail: how
-- many bugs near you are full models on 10 Hz updates (the server has the final say). Model distance: how many
-- bugs are drawn one by one before blocks draw whole. Local to this session.
local Config = require(ReplicatedStorage.Shared.Config)
local D = Config.Bands.detail
local DETAILS = { 30, 40, 60, 80, 100, 150 }
local DISTANCES = { "Low", "Medium", "High" }
if player:GetAttribute("NearbyDetail") == nil then
	player:SetAttribute("NearbyDetail", if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then D.phone else D.pc)
end
if player:GetAttribute("ModelDistance") == nil then
	player:SetAttribute("ModelDistance", "Medium")
end
local function nextOf(list, value)
	local i = table.find(list, value) or 0
	return list[i % #list + 1]
end
local detailButton, distanceButton
detailButton = button("", 0.465, Ui.WHITE, function()
	player:SetAttribute("NearbyDetail", nextOf(DETAILS, player:GetAttribute("NearbyDetail")))
	detailButton.Label.Text = "NEARBY DETAIL: " .. player:GetAttribute("NearbyDetail")
end)
detailButton.Label.Text = "NEARBY DETAIL: " .. player:GetAttribute("NearbyDetail")
distanceButton = button("", 0.57, Ui.WHITE, function()
	player:SetAttribute("ModelDistance", nextOf(DISTANCES, player:GetAttribute("ModelDistance")))
	distanceButton.Label.Text = "MODEL DISTANCE: " .. string.upper(player:GetAttribute("ModelDistance"))
end)
distanceButton.Label.Text = "MODEL DISTANCE: " .. string.upper(player:GetAttribute("ModelDistance"))

-- Blood, and bodies cut in half or smashed (Gore.luau). Off, a body still falls, whole: bodies are part of the battlefield.
local goreButton
local function goreText()
	goreButton.Label.Text = "BLOOD & GORE: " .. (if player:GetAttribute("Gore") then "ON" else "OFF")
end
if player:GetAttribute("Gore") == nil then
	player:SetAttribute("Gore", true)
end
goreButton = button("", 0.675, Ui.WHITE, function()
	player:SetAttribute("Gore", not player:GetAttribute("Gore"))
	goreText()
end)
goreText()

-- How loud the music is (Music.client.luau), 0 to 1.
local LOUDNESS = { 1, 0.75, 0.5, 0.25, 0 }
local musicButton
local function musicText()
	local v = player:GetAttribute("MusicVolume")
	musicButton.Label.Text = "MUSIC: " .. (if v == 0 then "OFF" else `{v * 100}%`)
end
if player:GetAttribute("MusicVolume") == nil then
	player:SetAttribute("MusicVolume", 1)
end
musicButton = button("", 0.78, Ui.WHITE, function()
	player:SetAttribute("MusicVolume", nextOf(LOUDNESS, player:GetAttribute("MusicVolume")))
	musicText()
end)
musicText()

-- Back to the hub (the main menu with the hub off): lobby modes leave straight away, campaigns quit to the lobby.
-- Hidden where neither applies. ReturnToHub (local only) tells Menu.client.luau to open the hub, not the menu.
local mainMenu = button(if Config.Hub.enabled then "RETURN TO HUB" else "MAIN MENU", 0.255, Ui.YELLOW, function()
	setOpen(false)
	player:SetAttribute("ReturnToHub", Config.Hub.enabled and player:GetAttribute("TutorialDone"))
	if player:GetAttribute("Campaign") then
		campaignCmd:FireServer("quit")
	else
		leaveMode:FireServer()
	end
end)

button("LEAVE GAME", 0.36, Ui.RED, function()
	player:Kick("Thanks for playing Telhi!") -- the only way a game can make a player leave
end)

local function refresh()
	local inLobbyMode = ReplicatedStorage:GetAttribute("ServerKind") == "lobby" and player:GetAttribute("Mode") ~= nil
	mainMenu.Visible = inLobbyMode or player:GetAttribute("Campaign") == true
end
player:GetAttributeChangedSignal("Mode"):Connect(refresh)
player:GetAttributeChangedSignal("Campaign"):Connect(refresh)

local function toggle()
	refresh()
	setOpen(not open)
	if open and UserInputService.GamepadEnabled then
		GuiService.SelectedObject = resume
	end
end

-- The main menu's Settings button fires this.
local openEvent = Instance.new("BindableEvent")
openEvent.Name = "Open"
openEvent.Event:Connect(toggle)
openEvent.Parent = gui

ContextActionService:BindAction("TelhiSettings", function(_, state)
	if state == Enum.UserInputState.Begin and (player:GetAttribute("TutorialDone") or player:GetAttribute("Mode")) then
		toggle()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.Tab, Enum.KeyCode.ButtonSelect)
-- Tab normally toggles Roblox's player list; hide that list so Tab is ours.
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
-- ` normally toggles Roblox's backpack; hide it so ` is the strategic view's.
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
-- Roblox's menu opening over ours (Esc) closes ours, so the two never stack.
GuiService.MenuOpened:Connect(function()
	setOpen(false)
end)

local gear = Ui.plate(gui, UDim2.fromOffset(44, 44), UDim2.new(1, -56, 0, 8), true) :: TextButton
local icon = Instance.new("ImageLabel")
icon.BackgroundTransparency = 1
icon.Size, icon.Position = UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1)
icon.Image = require(script.Parent.MenuArt)["gear-heavy-small"]
icon.Parent = gear
gear.Activated:Connect(toggle)
-- Hidden in battle mode (Tab still opens settings) and on the main menu (it has its own Settings button).
-- Touch has no Tab, so in a mode it keeps the gear.
local function showGear()
	local mode = player:GetAttribute("Mode")
	local onMenu = mode == nil and not player:GetAttribute("Campaign") and not player:GetAttribute("Revelation") and ReplicatedStorage:GetAttribute("ServerKind") == "lobby"
	local inBattle = mode ~= nil and not player:GetAttribute("Strategic")
	gear.Visible = not onMenu and (not inBattle or UserInputService.TouchEnabled)
end
player:GetAttributeChangedSignal("Campaign"):Connect(showGear)
player:GetAttributeChangedSignal("Revelation"):Connect(showGear)
player:GetAttributeChangedSignal("Mode"):Connect(showGear)
player:GetAttributeChangedSignal("Strategic"):Connect(showGear)
showGear()

refresh()
gui.Parent = player:WaitForChild("PlayerGui")
