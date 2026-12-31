-- A menu in a ring round the pointer, while a key is held (Hero.client.luau's G): let go over one of its options to take it, in the middle for none.
-- A click or a tap on one takes it too, and the right stick points on a gamepad. The player's Radial attribute (local) frees the cursor and holds blows.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local Radial = {}
local RING, DEAD, SIZE = 120, 36, Vector2.new(170, 54) -- pixels: its middle to an option's, the middle that picks none, an option
local TOUCH = 5 -- seconds it waits for a tap once the finger is off the button

local gui: ScreenGui? = nil
local options, buttons = {}, {}
local middle, stick = Vector2.zero, Vector2.zero
local steps: { RBXScriptConnection } = {}

-- Which of n options, the first straight up and the rest clockwise, lies `way` (pixels, y down) from the middle.
function Radial.at(way: Vector2, n: number): number?
	if way.Magnitude < DEAD then
		return nil
	end
	return math.round(math.atan2(way.X, -way.Y) / (2 * math.pi) * n) % n + 1
end

local function chosen(): number?
	return Radial.at(if stick.Magnitude > 0.4 then stick * RING else UserInputService:GetMouseLocation() - middle, #options)
end

function Radial.close()
	if gui then
		gui:Destroy()
		gui = nil
	end
	for _, c in steps do
		c:Disconnect()
	end
	table.clear(steps)
	player:SetAttribute("Radial", nil)
end

local function take(i: number?)
	local o = i and options[i]
	Radial.close()
	if o then
		o[2]()
	end
end

-- list: { { what it says, what it does }, ... }
function Radial.open(list: { { any } })
	Radial.close()
	options, stick = list, Vector2.zero
	table.clear(buttons)
	local g = Instance.new("ScreenGui")
	g.Name, g.IgnoreGuiInset, g.DisplayOrder = "TelhiRadial", true, 20
	local view, room = workspace.CurrentCamera.ViewportSize, Vector2.new(RING + SIZE.X / 2, RING + SIZE.Y)
	local touch = UserInputService:GetLastInputType() == Enum.UserInputType.Touch
	local at = if touch then view / 2 else UserInputService:GetMouseLocation()
	middle = at:Max(room):Min((view - room):Max(room))
	for i, o in list do
		local a = (i - 1) / #list * 2 * math.pi
		local p = middle + Vector2.new(math.sin(a), -math.cos(a)) * RING - SIZE / 2
		buttons[i] = Ui.button(g, o[1], UDim2.fromOffset(SIZE.X, SIZE.Y), UDim2.fromOffset(p.X, p.Y), Ui.WHITE, function()
			take(i)
		end)
	end
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
	player:SetAttribute("Radial", true)
	table.insert(steps, UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = Vector2.new(input.Position.X, -input.Position.Y)
		end
	end))
	table.insert(steps, RunService.RenderStepped:Connect(function()
		if GuiService.MenuIsOpen or not player:GetAttribute("Mode") or player:GetAttribute("Arriving") then
			Radial.close()
			return
		end
		local on = chosen()
		for i, b in buttons do
			b:FindFirstChild("Label").TextColor3 = if i == on then Ui.YELLOW else Ui.WHITE
		end
	end))
end

-- The key is up: the option pointed at. pick: false when it was taken away instead.
function Radial.release(pick: boolean)
	local g = gui
	if not g then
		return
	elseif not pick then
		Radial.close()
	elseif UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
		task.delay(TOUCH, function()
			if gui == g then
				Radial.close()
			end
		end)
	else
		take(chosen())
	end
end

return Radial
