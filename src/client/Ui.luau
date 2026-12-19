-- Shared menu style (BH2's look: cardboard, graph paper, steel plates, chunky green and yellow lettering) and small builders.
local Ui = {}

Ui.GREEN = Color3.fromRGB(130, 210, 60)
Ui.YELLOW = Color3.fromRGB(250, 210, 50)
Ui.CARDBOARD = Color3.fromRGB(196, 160, 110)
Ui.STEEL = Color3.fromRGB(125, 130, 135)
Ui.INK = Color3.fromRGB(40, 30, 20)
Ui.DIM = Color3.fromRGB(170, 170, 170)
Ui.WHITE = Color3.new(1, 1, 1)

function Ui.text(parent: Instance, value: string, size: UDim2, pos: UDim2, color: Color3, font: Enum.Font?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Text = value
	t.TextColor3 = color
	t.Font = font or Enum.Font.LuckiestGuy
	t.TextScaled = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	local stroke = Instance.new("UIStroke")
	stroke.Color = Ui.INK
	stroke.Thickness = 2
	stroke.Parent = t
	t.Parent = parent
	return t
end

-- A steel plate with a dark rim. Returns a TextButton when clickable, else a Frame.
function Ui.plate(parent: Instance, size: UDim2, pos: UDim2, clickable: boolean): GuiObject
	local p: GuiObject
	if clickable then
		local b = Instance.new("TextButton")
		b.Text = ""
		p = b
	else
		p = Instance.new("Frame")
	end
	p.Size = size
	p.Position = pos
	p.BackgroundColor3 = Ui.STEEL
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = p
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Rim"
	stroke.Color = Ui.INK
	stroke.Thickness = 3
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = p
	p.Parent = parent
	return p
end

-- A clickable plate with centred text (its TextLabel is named Label) that calls onClick.
function Ui.button(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, onClick: () -> ()): TextButton
	local b = Ui.plate(parent, size, pos, true) :: TextButton
	local t = Ui.text(b, text, UDim2.fromScale(0.9, 0.7), UDim2.fromScale(0.05, 0.15), color)
	t.Name = "Label"
	t.TextXAlignment = Enum.TextXAlignment.Center
	b.Activated:Connect(onClick)
	return b
end

-- Full-screen cardboard sheet with graph-paper lines.
function Ui.sheet(parent: Instance): Frame
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Ui.CARDBOARD
	bg.BackgroundTransparency = 0.12
	bg.BorderSizePixel = 0
	for i = 1, 31 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(0, 1, 1, 0)
		line.Position = UDim2.fromScale(i / 32, 0)
		line.BackgroundColor3 = Ui.INK
		line.BackgroundTransparency = 0.85
		line.BorderSizePixel = 0
		line.Parent = bg
	end
	for i = 1, 17 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.fromScale(0, i / 18)
		line.BackgroundColor3 = Ui.INK
		line.BackgroundTransparency = 0.85
		line.BorderSizePixel = 0
		line.Parent = bg
	end
	bg.Parent = parent
	return bg
end

-- Fills an ability's box (AbilityText's icon): its art, or its emoji while that isn't uploaded, on its type's color.
function Ui.abilityIcon(box: GuiObject, icon: { image: string?, emoji: string, color: Color3 })
	local old = box:FindFirstChild("Icon")
	if old then
		old:Destroy()
	end
	box.BackgroundColor3 = icon.color
	if icon.image then
		local art = Instance.new("ImageLabel")
		art.Name = "Icon"
		art.BackgroundTransparency = 1
		art.Size = UDim2.fromScale(1, 1)
		art.Image = icon.image
		art.Parent = box
	else
		local t = Ui.text(box, icon.emoji, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1), Ui.WHITE)
		t.Name = "Icon"
		t.TextXAlignment = Enum.TextXAlignment.Center
	end
end

-- Shows a model in a ViewportFrame. Returns the frame and its camera so callers can reframe or spin.
function Ui.viewport(parent: Instance, model: Model, cameraCFrame: CFrame): (ViewportFrame, Camera)
	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(170, 160, 150)
	vp.LightColor = Color3.fromRGB(255, 240, 220)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = cameraCFrame
	cam.Parent = vp
	vp.CurrentCamera = cam
	model.Parent = vp
	vp.Parent = parent
	return vp, cam
end

return Ui
