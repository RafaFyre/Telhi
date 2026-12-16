-- Proving Grounds HUD: swap to any hero (locked ones included), floating damage numbers, and Leave.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local tryHero = ReplicatedStorage:WaitForChild("TryHero") :: RemoteEvent
local hitFx = ReplicatedStorage:WaitForChild("HitFx") :: RemoteEvent
local leave = ReplicatedStorage:WaitForChild("LeaveMode") :: RemoteEvent

local TIER = { free = "Free", grind = "Earned", pass = "Game pass" }

local gui = Instance.new("ScreenGui")
gui.Name = "ProvingGroundsHud"
gui.ResetOnSpawn = false
gui.Enabled = false

local leaveButton = Ui.plate(gui, UDim2.fromScale(0.12, 0.06), UDim2.new(0.02, 0, 0, 10), true) :: TextButton
Ui.text(leaveButton, "< LEAVE", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
leaveButton.Activated:Connect(function()
	leave:FireServer()
end)

local panel = Ui.plate(gui, UDim2.fromScale(0.2, 0.62), UDim2.fromScale(0.78, 0.2), false)
local title = Ui.text(panel, "PROVING GROUNDS", UDim2.new(1, -16, 0.08, 0), UDim2.new(0, 8, 0.02, 0), Ui.YELLOW)
title.TextXAlignment = Enum.TextXAlignment.Center
local sub = Ui.text(panel, "Try any hero, even locked ones", UDim2.new(1, -16, 0.05, 0), UDim2.new(0, 8, 0.1, 0), Ui.WHITE, Enum.Font.GothamBold)
sub.TextXAlignment = Enum.TextXAlignment.Center

local list = Instance.new("ScrollingFrame")
list.Size = UDim2.new(1, -12, 0.82, 0)
list.Position = UDim2.new(0, 6, 0.17, 0)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 8
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local rows: { [string]: GuiObject } = {}
for i, hero in Heroes.list do
	local row = Ui.plate(list, UDim2.new(1, -10, 0, 44), UDim2.new(), true) :: TextButton
	row.LayoutOrder = i
	Ui.text(row, hero.name, UDim2.new(0.55, 0, 0.7, 0), UDim2.new(0, 8, 0.15, 0), Ui.GREEN)
	local tier = Ui.text(row, TIER[hero.tier], UDim2.new(0.4, -8, 0.45, 0), UDim2.new(0.6, 0, 0.28, 0), Ui.WHITE, Enum.Font.GothamBold)
	tier.TextXAlignment = Enum.TextXAlignment.Right
	row.Activated:Connect(function()
		tryHero:FireServer(hero.id)
	end)
	rows[hero.id] = row
end

local function highlight()
	local current = player:GetAttribute("TrialHero")
	for id, row in rows do
		(row:FindFirstChild("Rim") :: UIStroke).Color = if id == current then Ui.YELLOW else Ui.INK
	end
end
player:GetAttributeChangedSignal("TrialHero"):Connect(highlight)

local function onMode()
	gui.Enabled = player:GetAttribute("Mode") == "ProvingGrounds"
	highlight()
end
player:GetAttributeChangedSignal("Mode"):Connect(onMode)
onMode()
gui.Parent = player:WaitForChild("PlayerGui")

-- Floating damage numbers: rise and fade over the dummy that was hit.
hitFx.OnClientEvent:Connect(function(pos: Vector3, damage: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = pos + Vector3.new(math.random() * 2 - 1, 2, 0)
	anchor.Parent = workspace

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(80, 40)
	billboard.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = tostring(damage)
	t.TextColor3 = if damage <= 3 then Color3.fromRGB(180, 180, 180) else Ui.YELLOW -- grey: armor soaked most of it
	t.TextStrokeTransparency = 0
	t.Font = Enum.Font.LuckiestGuy
	t.TextScaled = true
	t.Parent = billboard
	billboard.Parent = anchor

	local info = TweenInfo.new(0.8)
	TweenService:Create(anchor, info, { Position = anchor.Position + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(t, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.9)
end)
