-- The main menu's Fungal Incursion screen: pick a tier and a way in, then go (server/Session.luau checks the pick).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Zone = require(ReplicatedStorage.Shared.Incursion)
local Ui = require(script.Parent.Ui)
local play = ReplicatedStorage:WaitForChild("Play") :: RemoteEvent
local joinResult = ReplicatedStorage:WaitForChild("JoinResult") :: RemoteEvent

local IncursionPanel = {}

local WAYS = {
	dragonfly = "A dragonfly lands you in the middle of the zone.",
	helicopter = "A helicopter lands you in the middle of the zone.",
	airship = "Jump off an airship as it passes low over the zone.",
	bird = "Leap off a giant bird, high over the zone, and land like a legend.",
}
local tier, kind = 1, "push" -- your last pick

-- onClose: back to the menu. onStart: the server has let you in, and the match has the screen.
function IncursionPanel.open(onClose: () -> (), onStart: () -> ())
	local me = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "IncursionPanel"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local bg = Ui.sheet(gui)
	local conns: { RBXScriptConnection } = {}
	local function close(after: () -> ())
		for _, c in conns do
			c:Disconnect()
		end
		gui:Destroy()
		after()
	end
	Ui.button(bg, "< BACK", UDim2.fromScale(0.14, 0.07), UDim2.fromScale(0.03, 0.03), Ui.YELLOW, function()
		close(onClose)
	end)
	Ui.sign(bg, "FUNGAL INCURSION", UDim2.fromScale(0.3, 0.08), UDim2.fromScale(0.67, 0.025))
	local sub = Ui.text(bg, "Nations put their borders aside for this. Destroy every nest before time or lives run out.", UDim2.fromScale(0.7, 0.04), UDim2.fromScale(0.27, 0.12), Ui.WHITE, Enum.Font.BuilderSansBold)
	sub.TextXAlignment = Enum.TextXAlignment.Right

	local left = Ui.plate(bg, UDim2.fromScale(0.44, 0.72), UDim2.fromScale(0.03, 0.2), false)
	local right = Ui.plate(bg, UDim2.fromScale(0.47, 0.72), UDim2.fromScale(0.5, 0.2), false)
	local message = Ui.text(bg, "", UDim2.fromScale(0.94, 0.04), UDim2.fromScale(0.03, 0.94), Ui.YELLOW, Enum.Font.BuilderSansBold)

	Ui.text(left, "INTENSITY", UDim2.new(1, -48, 0.09, 0), UDim2.new(0, 24, 0.02, 0), Ui.GREEN)
	Ui.text(right, "WAY IN", UDim2.new(1, -48, 0.09, 0), UDim2.new(0, 24, 0.02, 0), Ui.GREEN)
	local tiers, kinds = {}, {}
	local function label(b: Instance): TextLabel
		return b:FindFirstChild("Label") :: TextLabel
	end
	local about = Ui.text(right, "", UDim2.new(1, -48, 0.3, 0), UDim2.new(0, 24, 0.36, 0), Ui.WHITE, Enum.Font.BuilderSansBold)
	about.TextWrapped, about.TextYAlignment = true, Enum.TextYAlignment.Top
	local size = Instance.new("UITextSizeConstraint")
	size.MaxTextSize = 26
	size.Parent = about

	local function draw()
		for i, b in tiers do
			label(b).TextColor3 = if i == tier then Ui.YELLOW else Ui.DIM
		end
		for k, b in kinds do
			label(b).TextColor3 = if k == kind then Ui.YELLOW else Ui.DIM
		end
		local t = Zone.TIERS[tier]
		about.Text = (if kind == "drop" then WAYS[t.by] else "Walk in from outside the zone and fight your way through.")
			.. `\n{t.nests} nests, {t.lives} {if t.lives == 1 then "life" else "lives"} a player, {Zone.TIME // 60} minutes.`
			.. (if tier == 1 then "\nA good place to learn the game." elseif tier == #Zone.TIERS then "\nFor endgame heroes." else "")
			.. (if Zone.needsLegend(tier, kind) then "\nLegendary heroes only: " .. table.concat(Heroes.legends, ", ") .. "." else "")
	end
	for i in Zone.TIERS do
		local col, row = (i - 1) % 3, (i - 1) // 3
		tiers[i] = Ui.button(left, "TIER " .. i, UDim2.fromScale(0.28, 0.22), UDim2.fromScale(0.05 + col * 0.31, 0.16 + row * 0.27), Ui.DIM, function()
			if tier == i then return end
			tier = i
			draw()
		end)
	end
	for n, k in { "push", "drop" } do
		kinds[k] = Ui.button(right, if k == "push" then "PUSH IN" else "DROP IN", UDim2.fromScale(0.43, 0.16), UDim2.fromScale(0.05 + (n - 1) * 0.47, 0.15), Ui.DIM, function()
			if kind == k then return end
			kind = k
			draw()
		end)
	end
	Ui.button(right, "DEPLOY", UDim2.fromScale(0.9, 0.2), UDim2.fromScale(0.05, 0.74), Ui.GREEN, function()
		message.Text = ""
		play:FireServer("Incursion", tier, kind)
	end)
	draw()

	table.insert(conns, joinResult.OnClientEvent:Connect(function(_ok: boolean, text: string)
		message.Text = text
	end))
	table.insert(conns, me:GetAttributeChangedSignal("PendingMode"):Connect(function()
		if me:GetAttribute("PendingMode") then
			close(onStart)
		end
	end))
	gui.Parent = me:WaitForChild("PlayerGui")
end

return IncursionPanel
