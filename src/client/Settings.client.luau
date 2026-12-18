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
local title = Ui.text(card, "SETTINGS", UDim2.new(1, -24, 0.14, 0), UDim2.new(0, 12, 0.04, 0), Ui.YELLOW)
title.TextXAlignment = Enum.TextXAlignment.Center
local hint = Ui.text(card, "Tab to close  ·  Esc for Roblox settings", UDim2.new(1, -24, 0.06, 0), UDim2.new(0, 12, 0.9, 0), Ui.WHITE, Enum.Font.GothamBold)
hint.TextXAlignment = Enum.TextXAlignment.Center

local open = false
local function setOpen(value: boolean)
	open = value
	panel.Visible = value
	player:SetAttribute("MenuOpen", value) -- local only; ShiftLock frees the mouse while it's set
	GuiService.SelectedObject = nil
end

local function button(text: string, y: number, color: Color3, onClick: () -> ()): TextButton
	return Ui.button(card, text, UDim2.fromScale(0.8, 0.12), UDim2.fromScale(0.1, y), color, onClick)
end

local resume = button("RESUME", 0.17, Ui.GREEN, function()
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
detailButton = button("", 0.59, Ui.WHITE, function()
	player:SetAttribute("NearbyDetail", nextOf(DETAILS, player:GetAttribute("NearbyDetail")))
	detailButton.Label.Text = "NEARBY DETAIL: " .. player:GetAttribute("NearbyDetail")
end)
detailButton.Label.Text = "NEARBY DETAIL: " .. player:GetAttribute("NearbyDetail")
distanceButton = button("", 0.73, Ui.WHITE, function()
	player:SetAttribute("ModelDistance", nextOf(DISTANCES, player:GetAttribute("ModelDistance")))
	distanceButton.Label.Text = "MODEL DISTANCE: " .. string.upper(player:GetAttribute("ModelDistance"))
end)
distanceButton.Label.Text = "MODEL DISTANCE: " .. string.upper(player:GetAttribute("ModelDistance"))

-- Back to the hub (the main menu with the hub off): lobby modes leave straight away, campaigns quit to the lobby.
-- Hidden where neither applies. ReturnToHub (local only) tells Menu.client.luau to open the hub, not the menu.
local mainMenu = button(if Config.Hub.enabled then "RETURN TO HUB" else "MAIN MENU", 0.31, Ui.YELLOW, function()
	setOpen(false)
	player:SetAttribute("ReturnToHub", Config.Hub.enabled)
	if player:GetAttribute("Campaign") then
		campaignCmd:FireServer("quit")
	else
		leaveMode:FireServer()
	end
end)

button("LEAVE GAME", 0.45, Color3.fromRGB(240, 110, 90), function()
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
	if state == Enum.UserInputState.Begin then
		toggle()
	end
	return Enum.ContextActionResult.Sink
end, false, Enum.KeyCode.Tab, Enum.KeyCode.ButtonSelect)
-- Tab normally toggles Roblox's player list; hide that list so Tab is ours.
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
-- ` normally toggles Roblox's backpack; hide it so ` is the strategic view's.
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
-- Clear Roblox's top bar: chat off, and the bar itself hidden (the Roblox button always stays; Roblox doesn't allow hiding it).
game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
task.spawn(function()
	for _ = 1, 20 do -- SetCore errors until the core scripts have registered it
		if pcall(game:GetService("StarterGui").SetCore, game:GetService("StarterGui"), "TopbarEnabled", false) then
			return
		end
		task.wait(0.5)
	end
end)
-- Roblox's menu opening over ours (Esc) closes ours, so the two never stack.
GuiService.MenuOpened:Connect(function()
	setOpen(false)
end)

local gear = Ui.plate(gui, UDim2.fromOffset(44, 44), UDim2.new(1, -56, 0, 8), true) :: TextButton
local icon = Ui.text(gear, "⚙", UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1), Ui.WHITE, Enum.Font.GothamBold)
icon.TextXAlignment = Enum.TextXAlignment.Center
gear.Activated:Connect(toggle)
-- Hidden in battle mode (Tab still opens settings) and on the main menu (it has its own Settings button).
-- Touch has no Tab, so in a mode it keeps the gear.
local function showGear()
	local mode = player:GetAttribute("Mode")
	local onMenu = mode == nil and not player:GetAttribute("Campaign") and ReplicatedStorage:GetAttribute("ServerKind") == "lobby"
	local inBattle = mode ~= nil and not player:GetAttribute("Strategic")
	gear.Visible = not onMenu and (not inBattle or UserInputService.TouchEnabled)
end
player:GetAttributeChangedSignal("Campaign"):Connect(showGear)
player:GetAttributeChangedSignal("Mode"):Connect(showGear)
player:GetAttributeChangedSignal("Strategic"):Connect(showGear)
showGear()

refresh()
gui.Parent = player:WaitForChild("PlayerGui")
