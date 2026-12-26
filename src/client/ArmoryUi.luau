-- The armory's look (steel cards, ink rules, dark bars), shared by the armory and the warband screen.
local Ui = require(script.Parent.Ui)

local ArmoryUi = {}

ArmoryUi.CARD = Ui.STEEL -- a box this colour, or PICKED, is a bolted plate
ArmoryUi.PICKED = Color3.fromRGB(214, 140, 60)
ArmoryUi.BAR = Ui.DARK
ArmoryUi.INK = Ui.INK -- rules, tick boxes and small buttons
ArmoryUi.TEXT = Ui.WHITE
ArmoryUi.FONT = Enum.Font.BuilderSansBold

-- A flat box at pixels x0..x1, y0..y1 (inclusive). Children of a box use coordinates relative to it.
function ArmoryUi.box(parent: Instance, x0: number, y0: number, x1: number, y1: number, color: Color3?, class: string?): GuiObject
	local steel = color == ArmoryUi.CARD or color == ArmoryUi.PICKED
	local f = Instance.new(if not steel then class or "Frame" elseif class then "ImageButton" else "ImageLabel") :: any
	f.Position = UDim2.fromOffset(x0, y0)
	f.Size = UDim2.fromOffset(x1 - x0 + 1, y1 - y0 + 1)
	f.BackgroundColor3 = color or ArmoryUi.CARD
	f.BackgroundTransparency = if color == nil and class == nil then 1 else 0
	f.BorderSizePixel = 0
	if f:IsA("TextButton") then
		f.Text = ""
	end
	if f:IsA("GuiButton") then
		f.AutoButtonColor = false
	end
	if color == ArmoryUi.BAR and class then -- a tick box or an arrow: a hairline, or it's lost on the dark
		f.BorderSizePixel, f.BorderColor3 = 1, Ui.STEEL
	end
	if steel then
		Ui.skin(f, "plate", 0.25)
	end
	f.Parent = parent
	return f
end

-- `size` is the most its letters may be: they shrink to fit their box.
function ArmoryUi.text(parent: Instance, value: string, size: number, align: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = value
	t.TextColor3 = ArmoryUi.TEXT
	t.Font = ArmoryUi.FONT
	t.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size
	limit.Parent = t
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
