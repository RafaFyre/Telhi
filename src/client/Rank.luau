-- Draws a player rank (Shared/Progression.luau): its insignia, and the main menu's panel with your progress to the next.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Progression = require(ReplicatedStorage.Shared.Progression)
local Ui = require(script.Parent.Ui)

local Rank = {}

local STARS = { "★", "★★", "★★★", "★★\n★★", "★★★\n★★" }

-- A square badge as tall as `size` says: a chevron per grade for the first five titles, a star per grade for the officers.
function Rank.insignia(parent: Instance, size: UDim2, pos: UDim2, rank: number): GuiObject
	local title, i, grade = Progression.title(rank)
	local badge = Ui.plate(parent, size, pos, false, 0.3)
	badge.Name = "Insignia"
	badge.SizeConstraint = Enum.SizeConstraint.RelativeYY
	badge.BackgroundColor3 = Ui.DARK;
	(badge:FindFirstChild("Rim") :: UIStroke).Color = title.color
	if i > #Progression.titles / 2 then
		Ui.text(badge, STARS[grade], UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), title.color).TextXAlignment = Enum.TextXAlignment.Center
		return badge
	end
	for n = 1, grade do
		for _, side in { -1, 1 } do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Size = UDim2.fromScale(0.34, 0.07)
			bar.Position = UDim2.fromScale(0.5 + side * 0.145, 0.5 + (n - (grade + 1) / 2) * 0.13)
			bar.Rotation = side * 30
			bar.BackgroundColor3 = title.color
			bar.BorderSizePixel = 0
			bar.Parent = badge
		end
	end
	return badge
end

-- Fills `parent` with your rank and a bar toward the next, and keeps it up to date.
function Rank.fill(parent: GuiObject)
	local player = Players.LocalPlayer
	local board = Ui.plate(parent, UDim2.fromScale(1, 1), UDim2.new(), false, 0.3)
	local name = Ui.text(board, "", UDim2.fromScale(0.72, 0.36), UDim2.fromScale(0.25, 0.1), Ui.WHITE)
	local track = Instance.new("Frame")
	track.Size = UDim2.fromScale(0.72, 0.1)
	track.Position = UDim2.fromScale(0.25, 0.5)
	track.BackgroundColor3 = Ui.INK
	track.BorderSizePixel = 0
	track.Parent = board
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = Ui.YELLOW
	bar.BorderSizePixel = 0
	bar.Parent = track
	local progress = Ui.text(board, "", UDim2.fromScale(0.72, 0.25), UDim2.fromScale(0.25, 0.66), Ui.DIM, Enum.Font.BuilderSansBold)
	local badge: GuiObject? = nil
	local shown = 0
	local function update()
		local bxp = player:GetAttribute("Bxp") or 0
		local rank = Progression.rankOf(bxp)
		if rank ~= shown then
			shown = rank
			if badge then
				badge:Destroy()
			end
			badge = Rank.insignia(board, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.025, 0.1), rank)
			name.Text = `{rank}   {string.upper((select(4, Progression.title(rank))))}`
		end
		if rank == Progression.MAX_RANK then
			bar.Size = UDim2.fromScale(1, 1)
			progress.Text = "Top rank"
			return
		end
		local from, to = Progression.rankAt(rank), Progression.rankAt(rank + 1)
		bar.Size = UDim2.fromScale((bxp - from) / (to - from), 1)
		progress.Text = `{bxp - from} / {to - from} Prestige to rank {rank + 1}`
	end
	player:GetAttributeChangedSignal("Bxp"):Connect(update)
	update()
end

return Rank
