-- Shared menu style (the main menu's: brushed steel plates, beam-framed boards, girders, pale lettering) and small builders.
-- The pictures are the main menu's own (MenuArt, drawn by tools/ui-parts.js).
local TweenService = game:GetService("TweenService")
local ART = require(script.Parent.MenuArt)

local Ui = {}

Ui.GREEN = Color3.fromRGB(150, 205, 125) -- go, on, good
Ui.YELLOW = Color3.fromRGB(235, 190, 100) -- headings, and what's picked
Ui.RED = Color3.fromRGB(235, 120, 100)
Ui.STEEL = Color3.fromRGB(125, 130, 135) -- a plate's own colour: any other BackgroundColor3 tints it
Ui.INK = Color3.fromRGB(12, 14, 16)
Ui.DARK = Color3.fromRGB(38, 42, 46) -- wells and empty slots
Ui.DIM = Color3.fromRGB(170, 175, 180)
Ui.WHITE = Color3.fromRGB(232, 232, 232)
Ui.FONT = Enum.Font.BuilderSansExtraBold

-- Each picture's middle, which stretches; the bolts and beams around it keep their size.
local SKINS = {
	plate = { image = ART["billboard-square-small"], center = Rect.new(24, 24, 232, 232) },
	board = { image = ART["billboard-rough-border-rectangle-small"], center = Rect.new(32, 32, 352, 96) },
}

-- Dresses an ImageLabel or ImageButton in steel, tinted by its BackgroundColor3 from then on. scale: its bolts' and beams' size.
function Ui.skin(p: any, name: string, scale: number?)
	local skin = SKINS[name]
	p.Image = skin.image or ""
	p.ScaleType = Enum.ScaleType.Slice
	p.SliceCenter = skin.center
	p.SliceScale = scale or 0.5
	p.BackgroundTransparency = if skin.image then 1 else 0
	p.BorderSizePixel = 0
	local function tint()
		p.ImageColor3 = if p.BackgroundColor3 == Ui.STEEL then Color3.new(1, 1, 1) else p.BackgroundColor3:Lerp(Color3.new(1, 1, 1), 0.35)
	end
	p:GetPropertyChangedSignal("BackgroundColor3"):Connect(tint)
	tint()
end

-- A white flash when pointed at, as the main menu's boards.
local function flashes(b: ImageButton)
	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Parent = b
	local function go()
		if b.AutoButtonColor then -- off: nothing to press
			flash.BackgroundTransparency = 0.6
			TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		end
	end
	b.MouseEnter:Connect(go)
	b.SelectionGained:Connect(go)
end

function Ui.text(parent: Instance, value: string, size: UDim2, pos: UDim2, color: Color3, font: Enum.Font?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Text = value
	t.TextColor3 = color
	t.Font = font or Ui.FONT
	t.TextScaled = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	local stroke = Instance.new("UIStroke")
	stroke.Color = Ui.INK
	stroke.Thickness = 1
	stroke.Transparency = 0.4
	stroke.Parent = t
	t.Parent = parent
	return t
end

-- A bolted steel plate with a hairline rim. Returns an ImageButton when clickable, else an ImageLabel.
function Ui.plate(parent: Instance, size: UDim2, pos: UDim2, clickable: boolean, scale: number?): GuiObject
	local p = Instance.new(if clickable then "ImageButton" else "ImageLabel") :: any
	p.Size = size
	p.Position = pos
	p.BackgroundColor3 = Ui.STEEL
	Ui.skin(p, "plate", scale)
	if clickable then
		flashes(p)
	end
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Rim"
	stroke.Color = Ui.INK
	stroke.Thickness = 1.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = p
	p.Parent = parent
	return p
end

-- A beam-framed board with centred text (its TextLabel is named Label).
local function board(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, clickable: boolean): any
	local b = Ui.plate(parent, size, pos, clickable)
	Ui.skin(b, "board")
	local function fit() -- thinner beams on a small board, to leave room for its lettering
		b.SliceScale = math.clamp(b.AbsoluteSize.Y / 128, 0.15, 0.5)
	end
	b:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit();
	(b:FindFirstChild("Rim") :: UIStroke).Enabled = false -- its edge is chipped: a straight rim would show the gaps
	local t = Ui.text(b, text, UDim2.fromScale(0.84, 0.56), UDim2.fromScale(0.08, 0.22), color)
	t.Name = "Label"
	t.TextXAlignment = Enum.TextXAlignment.Center
	return b
end

-- A heading on a board.
function Ui.sign(parent: Instance, text: string, size: UDim2, pos: UDim2): ImageLabel
	return board(parent, text, size, pos, Ui.WHITE, false)
end

-- A board that calls onClick (leave it out to connect Activated later).
function Ui.button(parent: Instance, text: string, size: UDim2, pos: UDim2, color: Color3, onClick: (() -> ())?): ImageButton
	local b = board(parent, text, size, pos, color, true)
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

-- A girder `size` across, repeated to fill it.
function Ui.girder(parent: Instance, size: UDim2, pos: UDim2): ImageLabel
	local g = Instance.new("ImageLabel")
	g.Name = "Girder"
	g.BackgroundTransparency = 1
	g.Size = size
	g.Position = pos
	g.Image = ART["girder"] or ""
	g.ScaleType = Enum.ScaleType.Tile
	local function fit()
		local h = math.max(1, g.AbsoluteSize.Y)
		g.TileSize = UDim2.fromOffset(h * 512 / 176, h) -- the picture's shape
	end
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	g.Parent = parent
	return g
end

-- A full screen of black, with a girder across the top for its buttons and heading to hang on.
function Ui.sheet(parent: Instance): Frame
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Ui.INK
	bg.BorderSizePixel = 0
	Ui.girder(bg, UDim2.fromScale(1, 0.055), UDim2.fromScale(0, 0.0375))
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
