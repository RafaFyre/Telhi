-- The armory's look (flat orange cards, ink rules, brown bars), shared by the armory and the warband screen.
local ArmoryUi = {}

ArmoryUi.ORANGE = Color3.fromRGB(254, 159, 77)
ArmoryUi.BROWN = Color3.fromRGB(155, 74, 8)
ArmoryUi.INK = Color3.fromRGB(26, 26, 26)
ArmoryUi.FONT = Enum.Font.SourceSansBold

-- A flat box at pixels x0..x1, y0..y1 (inclusive). Children of a box use coordinates relative to it.
function ArmoryUi.box(parent: Instance, x0: number, y0: number, x1: number, y1: number, color: Color3?, class: string?): GuiObject
	local f = Instance.new(class or "Frame") :: GuiObject
	f.Position = UDim2.fromOffset(x0, y0)
	f.Size = UDim2.fromOffset(x1 - x0 + 1, y1 - y0 + 1)
	f.BackgroundColor3 = color or ArmoryUi.ORANGE
	f.BackgroundTransparency = if color == nil and class == nil then 1 else 0
	f.BorderSizePixel = 0
	if f:IsA("TextButton") then
		f.Text = ""
		f.AutoButtonColor = false
	end
	f.Parent = parent
	return f
end

function ArmoryUi.text(parent: Instance, value: string, size: number, align: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = value
	t.TextColor3 = ArmoryUi.INK
	t.Font = ArmoryUi.FONT
	t.TextSize = size
	t.TextXAlignment = align or Enum.TextXAlignment.Center
	t.Parent = parent
	return t
end

-- One stroke of the check mark: a white bar with round ends from (x0, y0) to (x1, y1), th thick.
local function stroke(parent: Instance, x0: number, y0: number, x1: number, y1: number, th: number)
	local dx, dy = x1 - x0, y1 - y0
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset((x0 + x1) / 2, (y0 + y1) / 2)
	f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + th, th)
	f.Rotation = math.deg(math.atan2(dy, dx))
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BorderSizePixel = 0
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = f
	f.Parent = parent
end

-- The check mark on a select box; s scales it (1: the armory's 63 x 61 box).
function ArmoryUi.check(parent: Instance, s: number)
	stroke(parent, 19.6 * s, 29.2 * s, 30.6 * s, 37 * s, 4.2 * s)
	stroke(parent, 30.6 * s, 37 * s, 54.1 * s, 16.4 * s, 4.2 * s)
end

return ArmoryUi
