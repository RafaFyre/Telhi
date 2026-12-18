-- The lore book, opened from the book button on Onslaught's map: a tab per Lore.sections entry, its entries below.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lore = require(ReplicatedStorage.Shared.Lore)
local Ui = require(script.Parent.Ui)

local LoreBook = {}

function LoreBook.open(playerGui: PlayerGui)
	local gui = Instance.new("ScreenGui")
	gui.Name = "LoreBook"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local bg = Ui.sheet(gui)

	local back = Ui.plate(bg, UDim2.fromScale(0.14, 0.07), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(back, "< BACK", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	back.Activated:Connect(function()
		gui:Destroy()
	end)
	local heading = Ui.text(bg, "LORE", UDim2.fromScale(0.5, 0.07), UDim2.fromScale(0.47, 0.03), Ui.YELLOW)
	heading.TextXAlignment = Enum.TextXAlignment.Right

	local page = Ui.plate(bg, UDim2.fromScale(0.94, 0.72), UDim2.fromScale(0.03, 0.25), false)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -24, 1, -24)
	scroll.Position = UDim2.fromOffset(12, 12)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 8
	scroll.Parent = page

	local tabs = {}
	local function show(section)
		for s, b in tabs do
			(b:FindFirstChild("Label") :: TextLabel).TextColor3 = if s == section then Ui.GREEN else Ui.DIM
		end
		scroll:ClearAllChildren()
		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 10)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = scroll
		for i, e in section.entries do
			local title = Ui.text(scroll, e.title, UDim2.new(1, -16, 0, 34), UDim2.new(), Ui.YELLOW)
			title.LayoutOrder = i * 2
			local body = Instance.new("TextLabel")
			body.LayoutOrder = i * 2 + 1
			body.BackgroundTransparency = 1
			body.Size = UDim2.new(1, -16, 0, 0)
			body.AutomaticSize = Enum.AutomaticSize.Y
			body.Font = Enum.Font.Gotham
			body.TextSize = 20
			body.TextColor3 = Ui.INK
			body.TextWrapped = true
			body.TextXAlignment = Enum.TextXAlignment.Left
			body.Text = e.text
			body.Parent = scroll
		end
		scroll.CanvasPosition = Vector2.zero
	end
	for i, section in Lore.sections do
		tabs[section] = Ui.button(bg, string.upper(section.name), UDim2.fromScale(0.22, 0.08), UDim2.fromScale(0.03 + (i - 1) * 0.24, 0.14), Ui.DIM, function()
			show(section)
		end)
	end
	show(Lore.sections[1])

	gui.Parent = playerGui
end

return LoreBook
