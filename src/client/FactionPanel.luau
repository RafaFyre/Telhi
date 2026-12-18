-- The faction panel, opened from the faction button on Onslaught's map: your save slot, your standing with every
-- faction and Join / Leave. The server (server/Standing.luau) checks every command and updates the attributes.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Factions = require(ReplicatedStorage.Shared.Factions)
local Ui = require(script.Parent.Ui)
local factionCmd = ReplicatedStorage:WaitForChild("FactionCmd") :: RemoteEvent

local FactionPanel = {}

function FactionPanel.open(playerGui: PlayerGui)
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "FactionPanel"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local bg = Ui.sheet(gui)

	local heading = Ui.text(bg, "FACTIONS", UDim2.fromScale(0.5, 0.07), UDim2.fromScale(0.47, 0.03), Ui.YELLOW)
	heading.TextXAlignment = Enum.TextXAlignment.Right
	local member = Ui.text(bg, "", UDim2.fromScale(0.6, 0.045), UDim2.fromScale(0.2, 0.12), Ui.WHITE, Enum.Font.GothamBold)

	-- Save slots: each keeps its own standings and membership.
	Ui.text(bg, "SAVE", UDim2.fromScale(0.07, 0.05), UDim2.fromScale(0.2, 0.04), Ui.WHITE)
	local saves = {}
	for i = 1, Factions.SAVES do
		saves[i] = Ui.button(bg, tostring(i), UDim2.fromScale(0.05, 0.06), UDim2.fromScale(0.21 + i * 0.06, 0.035), Ui.DIM, function()
			factionCmd:FireServer("load", i)
		end)
	end

	local rows = {}
	for i, f in Factions.list do
		local row = Ui.plate(bg, UDim2.fromScale(0.6, 0.13), UDim2.fromScale(0.2, 0.05 + i * 0.15), false)
		local symbol = Ui.text(row, f.symbol, UDim2.fromScale(0.1, 0.8), UDim2.fromScale(0.02, 0.1), Ui.WHITE)
		symbol.TextXAlignment = Enum.TextXAlignment.Center
		Ui.text(row, f.name, UDim2.fromScale(0.55, 0.35), UDim2.fromScale(0.14, 0.1), f.color:Lerp(Ui.WHITE, 0.3))
		local track = Instance.new("Frame") -- -100 at the left, +100 at the right; a tick marks JOIN
		track.Size = UDim2.fromScale(0.55, 0.14)
		track.Position = UDim2.fromScale(0.14, 0.6)
		track.BackgroundColor3 = Ui.INK
		track.BorderSizePixel = 0
		track.Parent = row
		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.Parent = track
		local tick = Instance.new("Frame")
		tick.Size = UDim2.new(0, 2, 1.6, 0)
		tick.Position = UDim2.new((Factions.JOIN - Factions.MIN) / (Factions.MAX - Factions.MIN), -1, -0.3, 0)
		tick.BackgroundColor3 = Ui.YELLOW
		tick.BorderSizePixel = 0
		tick.Parent = track
		local value = Ui.text(row, "", UDim2.fromScale(0.1, 0.3), UDim2.fromScale(0.7, 0.52), Ui.WHITE, Enum.Font.GothamBold)
		local action = ""
		local button = Ui.button(row, "", UDim2.fromScale(0.17, 0.6), UDim2.fromScale(0.81, 0.2), Ui.GREEN, function()
			if action ~= "" then
				factionCmd:FireServer(action, f.id)
			end
		end)
		rows[f.id] = {
			fill = fill,
			value = value,
			label = button:FindFirstChild("Label") :: TextLabel,
			setAction = function(a: string)
				action = a
			end,
		}
	end

	local function refresh()
		local mine = player:GetAttribute("Faction")
		member.Text = if mine and Factions.byId[mine]
			then "Member of the " .. Factions.byId[mine].name
			else "No faction. Win battles in a faction's lands to earn its trust; at +" .. Factions.JOIN .. " you can join."
		for i, b in saves do
			(b:FindFirstChild("Label") :: TextLabel).TextColor3 = if player:GetAttribute("Save") == i then Ui.GREEN else Ui.DIM
		end
		for _, f in Factions.list do
			local r = rows[f.id]
			local n = player:GetAttribute("Standing_" .. f.id) or 0
			local mid = -Factions.MIN / (Factions.MAX - Factions.MIN) -- where 0 sits on the bar
			local at = (n - Factions.MIN) / (Factions.MAX - Factions.MIN)
			r.fill.Position = UDim2.fromScale(math.min(mid, at), 0)
			r.fill.Size = UDim2.fromScale(math.abs(at - mid), 1)
			r.fill.BackgroundColor3 = if n >= 0 then Ui.GREEN else Color3.fromRGB(200, 60, 50)
			r.value.Text = string.format("%+d", math.round(n))
			local can = n >= Factions.JOIN
			r.setAction(if mine == f.id then "leave" elseif can then "join" else "")
			r.label.Text = if mine == f.id then "LEAVE" elseif can then "JOIN" else "LOCKED"
			r.label.TextColor3 = if mine == f.id then Ui.YELLOW elseif can then Ui.GREEN else Ui.DIM
		end
	end
	refresh()
	local changed = player.AttributeChanged:Connect(refresh)

	local back = Ui.plate(bg, UDim2.fromScale(0.14, 0.07), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(back, "< BACK", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	back.Activated:Connect(function()
		changed:Disconnect()
		gui:Destroy()
	end)

	gui.Parent = playerGui
end

return FactionPanel
