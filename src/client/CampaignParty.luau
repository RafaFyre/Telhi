-- Campaigns lobby: play solo, or make or join a party; the leader starts and the whole party goes together.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Ui)
local partyCmd = ReplicatedStorage:WaitForChild("Party") :: RemoteEvent
local partyList = ReplicatedStorage:WaitForChild("PartyList") :: RemoteEvent
local partyResult = ReplicatedStorage:WaitForChild("PartyResult") :: RemoteEvent

local CampaignParty = {}

local function button(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = Ui.plate(parent, size, pos, true) :: TextButton
	local t = Ui.text(b, text, UDim2.fromScale(0.9, 0.7), UDim2.fromScale(0.05, 0.15), color)
	t.TextXAlignment = Enum.TextXAlignment.Center
	b.Activated:Connect(onClick)
	return b
end

function CampaignParty.open(onClose: () -> ())
	local me = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "CampaignParty"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local bg = Ui.sheet(gui)
	local conns: { RBXScriptConnection } = {}

	local function close()
		for _, c in conns do
			c:Disconnect()
		end
		gui:Destroy()
		onClose()
	end
	button(bg, "< BACK", UDim2.fromScale(0.14, 0.07), UDim2.fromScale(0.03, 0.03), Ui.YELLOW, close)
	local title = Ui.text(bg, "CAMPAIGNS", UDim2.fromScale(0.5, 0.09), UDim2.fromScale(0.47, 0.03), Ui.YELLOW)
	title.TextXAlignment = Enum.TextXAlignment.Right
	local sub = Ui.text(bg, "Take the ruins back from the Swarm, city by city. Solo or with up to 6 friends.", UDim2.fromScale(0.6, 0.04), UDim2.fromScale(0.37, 0.12), Ui.WHITE, Enum.Font.GothamBold)
	sub.TextXAlignment = Enum.TextXAlignment.Right

	local left = Ui.plate(bg, UDim2.fromScale(0.44, 0.72), UDim2.fromScale(0.03, 0.2), false)
	local right = Ui.plate(bg, UDim2.fromScale(0.47, 0.72), UDim2.fromScale(0.5, 0.2), false)
	local message = Ui.text(bg, "", UDim2.fromScale(0.94, 0.04), UDim2.fromScale(0.03, 0.94), Ui.WHITE, Enum.Font.GothamBold)
	table.insert(conns, partyResult.OnClientEvent:Connect(function(text: string)
		message.Text = text
	end))

	local function render(list)
		left:ClearAllChildren()
		right:ClearAllChildren()
		local mine = nil
		for _, party in list do
			for _, m in party.members do
				if m.id == me.UserId then
					mine = party
				end
			end
		end

		-- Left: open parties to join (only while you're not in one)
		Ui.text(left, "OPEN PARTIES", UDim2.new(1, -24, 0.09, 0), UDim2.new(0, 12, 0.02, 0), Ui.GREEN)
		local row = 0
		for _, party in list do
			if party ~= mine then
				row += 1
				local y = 0.04 + row * 0.11
				Ui.text(left, string.format("%s's party (%d/6)", party.leader, #party.members), UDim2.new(0.6, 0, 0.07, 0), UDim2.new(0, 12, y + 0.015, 0), Ui.WHITE, Enum.Font.GothamBold)
				if not mine and #party.members < 6 then
					button(left, "JOIN", UDim2.fromScale(0.28, 0.09), UDim2.fromScale(0.69, y), Ui.GREEN, function()
						partyCmd:FireServer("join", party.leaderId)
					end)
				end
			end
		end
		if row == 0 then
			Ui.text(left, "No open parties on this server. Friends who join your server will see yours here.", UDim2.new(1, -24, 0.12, 0), UDim2.new(0, 12, 0.14, 0), Ui.WHITE, Enum.Font.Gotham).TextWrapped = true
		end

		-- Right: your party, or the ways to start
		if not mine then
			Ui.text(right, "START", UDim2.new(1, -24, 0.09, 0), UDim2.new(0, 12, 0.02, 0), Ui.GREEN)
			button(right, "PLAY SOLO", UDim2.fromScale(0.9, 0.16), UDim2.fromScale(0.05, 0.16), Ui.GREEN, function()
				partyCmd:FireServer("create")
				partyCmd:FireServer("start", false) -- continue your saved campaign, or start one
			end)
			button(right, "CREATE PARTY", UDim2.fromScale(0.9, 0.16), UDim2.fromScale(0.05, 0.36), Ui.YELLOW, function()
				partyCmd:FireServer("create")
			end)
			return
		end

		local leader = mine.leaderId == me.UserId
		Ui.text(right, if leader then "YOUR PARTY" else mine.leader .. "'S PARTY", UDim2.new(1, -24, 0.09, 0), UDim2.new(0, 12, 0.02, 0), Ui.GREEN)
		for i, m in mine.members do
			Ui.text(right, (if m.id == mine.leaderId then "★ " else "• ") .. m.name, UDim2.new(1, -24, 0.06, 0), UDim2.new(0, 16, 0.1 + i * 0.065, 0), Ui.WHITE, Enum.Font.GothamBold)
		end
		if leader then
			button(right, "CONTINUE", UDim2.fromScale(0.43, 0.14), UDim2.fromScale(0.05, 0.62), Ui.GREEN, function()
				partyCmd:FireServer("start", false)
			end)
			button(right, "NEW CAMPAIGN", UDim2.fromScale(0.43, 0.14), UDim2.fromScale(0.52, 0.62), Ui.YELLOW, function()
				partyCmd:FireServer("start", true)
			end)
			button(right, "DISBAND", UDim2.fromScale(0.43, 0.12), UDim2.fromScale(0.05, 0.82), Ui.DIM, function()
				partyCmd:FireServer("leave")
			end)
		else
			Ui.text(right, "Waiting for " .. mine.leader .. " to start...", UDim2.new(1, -24, 0.07, 0), UDim2.new(0, 12, 0.64, 0), Ui.YELLOW, Enum.Font.GothamBold)
			button(right, "LEAVE", UDim2.fromScale(0.43, 0.12), UDim2.fromScale(0.05, 0.82), Ui.DIM, function()
				partyCmd:FireServer("leave")
			end)
		end
	end

	table.insert(conns, partyList.OnClientEvent:Connect(render))
	render({})
	partyCmd:FireServer("list")
	gui.Parent = me:WaitForChild("PlayerGui")

	-- Close once the campaign has us (Studio runs it in this server; live servers teleport us away).
	table.insert(conns, me:GetAttributeChangedSignal("Campaign"):Connect(function()
		if me:GetAttribute("Campaign") then
			close()
		end
	end))
end

return CampaignParty
