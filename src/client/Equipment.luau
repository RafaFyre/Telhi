-- The hero screen's Equipment window (HeroSelect.luau opens it): the hero's two weapon slots, every weapon it may carry in the
-- picked slot, and what the one pointed at does beside the one equipped. A click equips; the server checks and saves it (Progress.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Gear = require(ReplicatedStorage.Shared.Gear)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Ui = require(script.Parent.Ui)
local heroCmd = ReplicatedStorage:WaitForChild("HeroCmd") :: RemoteEvent

local Equipment = {}

local COLUMNS = 3
local CELL_SHAPE = 1.15 -- a cell's width over its height
local BLUE = Color3.fromRGB(125, 175, 210)

-- A weapon's numbers: label, how to read it (nil: it has none), how to write it, and whether less is better.
type Stat = { label: string, of: (any) -> number?, text: ((any) -> string)?, less: boolean? }
local STATS: { Stat } = {
	{ label = "Damage", of = function(s)
		return s.damage * (s.gun and s.gun.pellets or 1)
	end, text = function(s)
		return if s.gun and s.gun.pellets then `{s.damage} x {s.gun.pellets}` else `{s.damage}`
	end },
	{ label = "AP", of = function(s) return s.ap end },
	{ label = "Knockback", of = function(s) return s.heft end },
	{ label = "Shots/s", of = function(s) return s.gun and math.round(10 / s.gun.rate) / 10 end },
	{ label = "Clip", of = function(s) return s.gun and s.gun.clip end },
	{ label = "Reload", of = function(s) return s.gun and s.gun.reload end, text = function(s) return `{s.gun.reload} s` end, less = true },
	{ label = "Range", of = function(s) return s.gun and s.gun.range end },
}

-- The weapon from its side, pointing right, filling a box `shape` times as wide as it's high; its class if it has no model of
-- its own (a fist, a Beetle's branch: part of the hero).
local function picture(parent: Frame, name: string, shape: number)
	if not Gear.weapons[name] then
		local t = Ui.text(parent, string.upper(Gear.tags[name].weight), UDim2.fromScale(0.8, 0.3), UDim2.fromScale(0.1, 0.35), Ui.DIM)
		t.TextXAlignment = Enum.TextXAlignment.Center
		return
	end
	parent.BackgroundColor3, parent.BackgroundTransparency = Ui.WHITE, 0.6 -- the guns are black: they need light behind them
	local model = Gear.model(name)
	local cf, size = model:GetBoundingBox()
	local dist = math.max(size.Z / shape, size.Y) / 2 / math.tan(math.rad(20)) * 1.15 + size.X / 2 -- (Ui.viewport sees 40 degrees)
	Ui.viewport(parent, model, CFrame.lookAt(cf.Position + Vector3.new(1, 0.22, 0.3).Unit * dist, cf.Position))
end

local function box(parent: Instance, size: UDim2, pos: UDim2): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size, f.Position = size, pos
	f.Parent = parent
	return f
end

local function pick(b: GuiObject, on: boolean) -- marks the picked slot and the equipped weapon
	local rim = b:FindFirstChild("Rim") :: UIStroke
	rim.Color, rim.Thickness = if on then Ui.YELLOW else Ui.INK, if on then 3 else 1.5
end

-- Fills `parent` (the side window, under its title). Returns the window's frame, and show(hero, unlocked): the hero with its
-- weapons equipped (Heroes.equipped), drawn again only as far as it changed.
function Equipment.new(parent: Instance): (Frame, (any, boolean) -> ())
	local frame = box(parent, UDim2.fromScale(0.94, 0.89), UDim2.fromScale(0.03, 0.1))
	frame.Visible = false
	local hero, unlocked, open = nil :: any, false, "Melee"
	local shown = "" -- the hero and slot the grid was last filled for
	local cells: { [string]: GuiObject } = {}
	local pointed: string? = nil
	local draw: () -> ()

	local slots = {}
	for i, category in { "Melee", "Ranged" } do
		local slot = Ui.plate(frame, UDim2.fromScale(0.485, 0.23), UDim2.fromScale((i - 1) * 0.515, 0), true)
		Ui.text(slot, string.upper(category), UDim2.fromScale(0.5, 0.15), UDim2.fromScale(0.07, 0.07), Ui.DIM)
		local weight = Ui.text(slot, "", UDim2.fromScale(0.42, 0.13), UDim2.fromScale(0.51, 0.08), BLUE)
		weight.TextXAlignment = Enum.TextXAlignment.Right
		local name = Ui.text(slot, "", UDim2.fromScale(0.86, 0.17), UDim2.fromScale(0.07, 0.76), Ui.WHITE)
		name.TextXAlignment = Enum.TextXAlignment.Center
		slots[category] = { slot = slot, weight = weight, name = name, art = box(slot, UDim2.fromScale(0.86, 0.5), UDim2.fromScale(0.07, 0.24)), shown = "" };
		(slot :: ImageButton).Activated:Connect(function()
			open, pointed = category, nil
			draw()
		end)
	end
	Ui.girder(frame, UDim2.fromScale(1, 0.035), UDim2.fromScale(0, 0.247))

	local well = Ui.plate(frame, UDim2.fromScale(1, 0.44), UDim2.fromScale(0, 0.3), false)
	well.BackgroundColor3 = Ui.DARK
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size, scroll.Position = UDim2.new(1, -16, 1, -16), UDim2.fromOffset(8, 8)
	scroll.BackgroundTransparency, scroll.BorderSizePixel = 1, 0
	scroll.ScrollBarThickness, scroll.ScrollBarImageColor3 = 10, Ui.DIM
	scroll.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	scroll.AutomaticCanvasSize, scroll.CanvasSize = Enum.AutomaticSize.Y, UDim2.new()
	scroll.Parent = well
	local pad = Instance.new("UIPadding") -- room for the rims
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 5), UDim.new(0, 3), UDim.new(0, 3)
	pad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	local function fit()
		local w = math.max(1, math.floor((scroll.AbsoluteSize.X - 10 - 8 - 6 * (COLUMNS - 1)) / COLUMNS)) -- less the bar, padding and gaps
		grid.CellSize = UDim2.fromOffset(w, math.floor(w / CELL_SHAPE))
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	local info = Ui.plate(frame, UDim2.fromScale(1, 0.235), UDim2.fromScale(0, 0.755), false)
	local title = Ui.text(info, "", UDim2.fromScale(0.6, 0.18), UDim2.fromScale(0.05, 0.08), Ui.YELLOW)
	local note = Ui.text(info, "", UDim2.fromScale(0.3, 0.14), UDim2.fromScale(0.65, 0.1), Ui.DIM)
	note.TextXAlignment = Enum.TextXAlignment.Right
	local lines = {}
	for i = 1, 6 do -- two columns of three: a gun has six numbers, a melee weapon three
		local l = Ui.text(info, "", UDim2.fromScale(0.43, 0.15), UDim2.fromScale(0.05 + (i - 1) % 2 * 0.47, 0.32 + (i - 1) // 2 * 0.2), Ui.WHITE)
		l.RichText = true
		lines[i] = l
	end

	-- The weapon pointed at, else the one equipped: its numbers, and how far each is from the equipped one's.
	local function describe()
		local worn = hero.arsenal[open]
		local name = pointed or worn
		local s, w = Gear.stats[name], Gear.stats[worn]
		title.Text = string.upper(name)
		note.Text = if not unlocked then "Unlock this hero first" elseif name == worn then "Equipped" else Gear.tags[name].weight
		local n = 0
		for _, stat in STATS do
			local now, was = stat.of(s), stat.of(w)
			if now then
				n += 1
				local more = if was then math.round((now - was) * 100) / 100 else 0
				local good = (more > 0) ~= (stat.less == true)
				lines[n].Text = `{stat.label}: {if stat.text then stat.text(s) else now}`
					.. (if more ~= 0 then string.format(' <font color="#%s">(%+g)</font>', (if good then Ui.GREEN else Ui.RED):ToHex(), more) else "")
			end
		end
		for i = n + 1, #lines do
			lines[i].Text = ""
		end
	end

	function draw()
		for category, s in slots do
			local name = hero.arsenal[category]
			pick(s.slot, category == open)
			s.name.Text, s.weight.Text = name, hero.weaponTags[category]
			if s.shown ~= name then
				s.shown = name
				s.art:ClearAllChildren()
				picture(s.art, name, 1.7)
			end
		end
		local key = hero.id .. open
		if key ~= shown then
			shown, pointed = key, nil
			for _, c in cells do
				c:Destroy()
			end
			table.clear(cells)
			scroll.CanvasPosition = Vector2.zero
			for i, name in Heroes.choices(hero, open) do
				local cell = Ui.plate(scroll, UDim2.new(), UDim2.new(), true, 0.3) :: ImageButton
				cell.LayoutOrder = i
				picture(box(cell, UDim2.fromScale(0.88, 0.62), UDim2.fromScale(0.06, 0.08)), name, CELL_SHAPE * 0.88 / 0.62)
				local label = Ui.text(cell, name, UDim2.fromScale(0.88, 0.2), UDim2.fromScale(0.06, 0.73), Ui.WHITE)
				label.TextXAlignment = Enum.TextXAlignment.Center
				cells[name] = cell
				local function point()
					pointed = name
					describe()
				end
				local function leave()
					if pointed == name then
						pointed = nil
						describe()
					end
				end
				cell.MouseEnter:Connect(point)
				cell.SelectionGained:Connect(point)
				cell.MouseLeave:Connect(leave)
				cell.SelectionLost:Connect(leave)
				cell.Activated:Connect(function()
					point() -- (a touch has no pointing: the tap shows its numbers too)
					if unlocked and hero.arsenal[open] ~= name then
						heroCmd:FireServer("equip", hero.id, name)
					end
				end)
			end
		end
		for name, c in cells do
			pick(c, name == hero.arsenal[open]);
			(c :: ImageButton).AutoButtonColor = unlocked
		end
		describe()
	end

	local function show(with: any, owned: boolean)
		local fresh = not frame.Visible
		hero, unlocked = with, owned
		frame.Visible = true
		draw()
		if fresh and UserInputService.GamepadEnabled then
			GuiService.SelectedObject = cells[hero.arsenal[open]]
		end
	end
	return frame, show
end

return Equipment
