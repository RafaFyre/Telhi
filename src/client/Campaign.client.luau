-- Campaign map: shows while you're in a campaign and not in a battle. Green labels are yours, red the Swarm's,
-- and the threatened one flashes. The commander picks where to attack or what to defend.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local CampaignRules = require(ReplicatedStorage.Shared.CampaignRules)
local Ui = require(script.Parent.Ui)
local HeroSelect = require(script.Parent.HeroSelect)
local WorldMapView = require(script.Parent.WorldMapView)

local player = Players.LocalPlayer
local stateValue = ReplicatedStorage:WaitForChild("CampaignState") :: StringValue
local cmd = ReplicatedStorage:WaitForChild("CampaignCmd") :: RemoteEvent

local YOURS = Color3.fromRGB(70, 130, 50)
local SWARM = Color3.fromRGB(130, 40, 35)

local view = nil -- the open map, or nil

local function readState()
	if stateValue.Value == "" then
		return nil
	end
	return HttpService:JSONDecode(stateValue.Value)
end

local function close()
	if view then
		view.destroyScene()
		view.gui:Destroy()
		view = nil
	end
end

local function refresh()
	if not view then
		return
	end
	local s = readState()
	if not s then
		return
	end
	local commander = s.commanderId == player.UserId
	view.top.Text = string.format("CAMPAIGN  |  Turn %d  |  Commander: %s", s.turn, s.commander)
	view.result.Text = (s.result or "") .. (if s.threatened then "  The Swarm is marching on " .. WorldMap.byId[s.threatened].name .. "!" else "")

	for id, b in view.buttons do
		b.BackgroundColor3 = if s.owner[id] == "player" then YOURS else SWARM
		local name = b:FindFirstChild("Name") :: TextLabel
		name.Text = (if id == s.threatened then "⚠ " else "") .. WorldMap.byId[id].name
		name.TextColor3 = if id == s.threatened then Ui.YELLOW else Ui.WHITE
	end

	local over = s.phase == "won" or s.phase == "lost"
	view.endBanner.Visible = over
	if over then
		view.endText.Text = if s.phase == "won" then "THE RUINS ARE YOURS!" else "THE SWARM HAS OVERRUN YOU"
		view.newButton.Visible = commander
	end

	local poi = view.selected
	local p = view.panel
	if not poi or over then
		p.frame.Visible = false
		return
	end
	local mine = s.owner[poi.id] == "player"
	local threatened = poi.id == s.threatened
	-- canAttack reads owner/threatened/phase, which the decoded JSON has.
	local can = CampaignRules.canAttack(WorldMap.list, s, poi.id)
	p.name.Text = poi.name
	p.detail.Text = string.format(
		"%s  |  %s  |  %d waves",
		if poi.kind == "city" then "City" else "Hive",
		if mine then "Yours" else "Held by the Swarm",
		CampaignRules.targetWaves(poi, s.turn)
	)
	p.blurb.Text = poi.blurb
	p.buttonLabel.Text = if threatened then "DEFEND" else "ATTACK"
	p.button.Visible = can and commander
	p.message.Text = if s.phase == "battle" then "A battle is under way."
		elseif can and not commander then "Only " .. s.commander .. " gives orders."
		elseif not can and mine then "Held. Defend it if the Swarm comes."
		elseif not can then "Too far. Take a POI next to it first."
		else ""
	p.frame.Visible = true
end

local function open()
	if view then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "CampaignMap"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	view = { gui = gui, selected = nil }

	view.panel = WorldMapView.panel(gui)
	view.buttons, view.destroyScene = WorldMapView.scene(function(poi)
		view.selected = poi
		refresh()
	end)
	view.panel.button.Activated:Connect(function()
		if view.selected then
			cmd:FireServer("attack", view.selected.id)
		end
	end)

	local quit = Ui.plate(gui, UDim2.fromScale(0.07, 0.035), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(quit, "< QUIT", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	quit.Activated:Connect(function()
		cmd:FireServer("quit")
	end)
	view.top = Ui.text(gui, "", UDim2.fromScale(0.31, 0.03), UDim2.fromScale(0.66, 0.03), Ui.YELLOW)
	view.top.TextXAlignment = Enum.TextXAlignment.Right
	view.result = Ui.text(gui, "", UDim2.fromScale(0.31, 0.0175), UDim2.fromScale(0.66, 0.065), Ui.WHITE, Enum.Font.GothamBold)
	view.result.TextXAlignment = Enum.TextXAlignment.Right
	HeroSelect.button(gui, UDim2.fromScale(0.085, 0.12), UDim2.fromScale(0.02, 0.86))

	local banner = Ui.plate(gui, UDim2.fromScale(0.5, 0.28), UDim2.fromScale(0.25, 0.3), false)
	view.endBanner = banner
	view.endText = Ui.text(banner, "", UDim2.fromScale(0.9, 0.4), UDim2.fromScale(0.05, 0.1), Ui.YELLOW)
	view.endText.TextXAlignment = Enum.TextXAlignment.Center
	view.newButton = Ui.plate(banner, UDim2.fromScale(0.5, 0.3), UDim2.fromScale(0.25, 0.6), true) :: TextButton
	Ui.text(view.newButton, "NEW CAMPAIGN", UDim2.fromScale(0.9, 0.7), UDim2.fromScale(0.05, 0.15), Ui.GREEN).TextXAlignment = Enum.TextXAlignment.Center
	view.newButton.Activated:Connect(function()
		cmd:FireServer("new")
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
	refresh()
end

-- Map while in a campaign and between battles; off during battles and outside campaigns.
local function update()
	local inCampaign = player:GetAttribute("Campaign") == true
	local inBattle = player:GetAttribute("Mode") ~= nil
	if inCampaign and not inBattle then
		open()
	else
		close()
		if inBattle then
			workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		end
	end
end
player:GetAttributeChangedSignal("Campaign"):Connect(update)
player:GetAttributeChangedSignal("Mode"):Connect(update)
stateValue.Changed:Connect(refresh)
update()
