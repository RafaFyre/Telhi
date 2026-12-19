-- A hero's skill tree (Shared/Progression.luau): fades to black, then shows the web of skills. Click one to read it,
-- then unlock it with a point. Opened from hero select.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Progression = require(ReplicatedStorage.Shared.Progression)
local Ui = require(script.Parent.Ui)
local heroCmd = ReplicatedStorage:WaitForChild("HeroCmd") :: RemoteEvent

local SkillTree = {}

local FADE = 0.35
local NODE, RING = 0.1, 0.145 -- node size and ring spacing, as fractions of the web's square
local TAKEN, OPEN, SHUT = Color3.fromRGB(0, 150, 255), Color3.fromRGB(90, 95, 105), Color3.fromRGB(40, 42, 48)
local MIDDLE = Vector2.new(0.5, 0.5)

local function place(skill): Vector2
	local a = (skill.spoke - 1) / skill.spokes * 2 * math.pi - math.pi / 2
	return MIDDLE + Vector2.new(math.cos(a), math.sin(a)) * RING * skill.ring
end

function SkillTree.open(playerGui: PlayerGui, hero)
	local player = Players.LocalPlayer
	local focus = GuiService.SelectedObject
	local gui = Instance.new("ScreenGui")
	gui.Name = "SkillTree"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 21 -- over hero select
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local black = Instance.new("Frame")
	black.Active = true -- clicks don't reach hero select underneath
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.Parent = gui
	local page = Instance.new("Frame")
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = gui

	local conn: RBXScriptConnection
	local back = Ui.button(page, "< BACK", UDim2.fromScale(0.14, 0.07), UDim2.fromScale(0.03, 0.04), Ui.YELLOW, function()
		conn:Disconnect()
		page.Visible = false -- and with it this button
		local t = TweenService:Create(black, TweenInfo.new(FADE), { BackgroundTransparency = 1 })
		t.Completed:Once(function()
			gui:Destroy()
		end)
		t:Play()
		GuiService.SelectedObject = focus
	end)

	Ui.text(page, hero.name, UDim2.fromScale(0.2, 0.08), UDim2.fromScale(0.03, 0.16), Ui.YELLOW)
	Ui.text(page, "Skill Tree", UDim2.fromScale(0.2, 0.05), UDim2.fromScale(0.03, 0.245), Ui.WHITE)
	local pointsLabel = Ui.text(page, "", UDim2.fromScale(0.2, 0.045), UDim2.fromScale(0.03, 0.32), Ui.GREEN)

	local web = Instance.new("Frame")
	web.AnchorPoint = MIDDLE
	web.Position = UDim2.fromScale(0.48, 0.5)
	web.Size = UDim2.fromScale(0.48, 0.92)
	web.BackgroundTransparency = 1
	web.Parent = page
	Instance.new("UIAspectRatioConstraint").Parent = web -- square

	-- Lines first, so the nodes sit on them. from and to: the two skills a line joins (from nil: the middle).
	local lines: { any } = {}
	local function line(p: Vector2, q: Vector2, from: string?, to: string)
		local l = Instance.new("Frame")
		l.AnchorPoint = MIDDLE
		l.Position = UDim2.fromScale((p.X + q.X) / 2, (p.Y + q.Y) / 2)
		l.Size = UDim2.fromScale((q - p).Magnitude, 0.008)
		l.Rotation = math.deg(math.atan2(q.Y - p.Y, q.X - p.X))
		l.BorderSizePixel = 0
		l.Parent = web
		table.insert(lines, { frame = l, from = from, to = to })
	end
	for _, s in Progression.skills do
		if s.ring == 1 then
			line(MIDDLE, place(s), nil, s.id)
		end
		for _, l in s.links do
			local other = Progression.skillById[l]
			if other and s.id < l then -- each pair once
				line(place(s), place(other), s.id, l)
			end
		end
	end

	local function node(at: Vector2, icon: string, clickable: boolean): GuiObject
		local b = Ui.plate(web, UDim2.fromScale(NODE, NODE), UDim2.fromScale(at.X, at.Y), clickable)
		b.AnchorPoint = MIDDLE
		b.ZIndex = 2;
		(b:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.5, 0)
		local t = Ui.text(b, icon, UDim2.fromScale(0.64, 0.64), UDim2.fromScale(0.18, 0.18), Ui.WHITE)
		t.Name = "Icon"
		t.TextXAlignment = Enum.TextXAlignment.Center
		return b
	end
	node(MIDDLE, "★", false).BackgroundColor3 = TAKEN

	local card = Ui.plate(page, UDim2.fromScale(0.23, 0.5), UDim2.fromScale(0.75, 0.25), false)
	local skillName = Ui.text(card, "", UDim2.fromScale(0.88, 0.14), UDim2.fromScale(0.06, 0.06), Ui.YELLOW)
	local skillText = Ui.text(card, "", UDim2.fromScale(0.88, 0.12), UDim2.fromScale(0.06, 0.26), Ui.WHITE)
	local skillNote = Ui.text(card, "", UDim2.fromScale(0.88, 0.2), UDim2.fromScale(0.06, 0.46), Ui.WHITE, Enum.Font.GothamBold)
	skillNote.TextWrapped = true

	local selected = Progression.skills[1].id
	local unlock = Ui.button(card, "UNLOCK", UDim2.fromScale(0.88, 0.2), UDim2.fromScale(0.06, 0.74), Ui.GREEN, function()
		heroCmd:FireServer("skill", hero.id, selected) -- the server checks it
	end)

	local nodes: { [string]: GuiObject } = {}
	local function refresh()
		local rec = Progression.of(player)[hero.id] or Progression.newRecord()
		local points = Progression.points(rec)
		pointsLabel.Text = if points == 1 then "1 skill point" else points .. " skill points"
		for id, b in nodes do
			local open = rec.skills[id] or Progression.reachable(rec, id)
			b.BackgroundColor3 = if rec.skills[id] then TAKEN elseif open then OPEN else SHUT;
			(b:FindFirstChild("Icon") :: TextLabel).TextTransparency = if open then 0 else 0.6;
			(b:FindFirstChild("Rim") :: UIStroke).Color = if id == selected then Ui.YELLOW elseif Progression.canTake(rec, id) then Ui.GREEN else Ui.DIM
		end
		for _, l in lines do
			local lit = (l.from == nil or rec.skills[l.from]) and rec.skills[l.to]
			l.frame.BackgroundColor3 = if lit then TAKEN else OPEN
		end
		local s = Progression.skillById[selected]
		skillName.Text = s.name
		skillText.Text = s.text
		skillNote.Text = if rec.skills[selected] then "Unlocked"
			elseif not Progression.reachable(rec, selected) then "Unlock a skill next to this one first."
			elseif points < 1 then "Needs a skill point. Upgrade this hero to earn one."
			else "Costs 1 skill point."
		unlock.Visible = Progression.canTake(rec, selected)
	end
	for _, s in Progression.skills do
		local b = node(place(s), s.icon, true) :: TextButton
		nodes[s.id] = b
		b.Activated:Connect(function()
			selected = s.id
			refresh()
		end)
	end
	conn = player:GetAttributeChangedSignal("HeroProgress"):Connect(refresh)
	refresh()

	gui.Parent = playerGui
	local fade = TweenService:Create(black, TweenInfo.new(FADE), { BackgroundTransparency = 0 })
	fade.Completed:Once(function()
		page.Visible = true
		if UserInputService.GamepadEnabled then
			GuiService.SelectedObject = back
		end
	end)
	fade:Play()
end

return SkillTree
