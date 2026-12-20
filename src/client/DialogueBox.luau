-- The dialogue box: someone's picture on the left, their name on a tab at the top and what they say, typed out page by
-- page. It stands where your health and abilities are, which hide while the Talking attribute is set (Hero.client).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local HeroSelect = require(script.Parent.HeroSelect)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer

local DARK = Color3.fromRGB(28, 28, 28) -- the battle panel's (Hero.client)
local HEIGHT, TAB, PAD = 112, 24, 10
local TYPE = 45 -- letters typed a second
local READ = 18 -- letters a page gives you a second, typing included

local DialogueBox = {}

local current: ScreenGui? = nil

function DialogueBox.stop()
	if current then
		current:Destroy()
		current = nil
		player:SetAttribute("Talking", nil)
	end
end

-- The stash's General, gold flag and all.
local function portrait(parent: Instance)
	local who = Config.Generals[game:GetService("ReplicatedStorage"):GetAttribute("BattleFaction") or ""] or Config.General
	local model = Heroes.buildModel(who)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Banner" then
			p.Color = who.flag
		end
	end
	Ui.viewport(parent, model, HeroSelect.faceCamera(model))
end

-- Says `pages`, one after another, spread over `atLeast` seconds or longer if they take longer to read.
function DialogueBox.play(name: string, pages: { string }, atLeast: number)
	DialogueBox.stop()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Dialogue"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60 -- over the arrival's black
	current = gui

	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 1, -8)
	box.Size = UDim2.new(0.9, 0, 0, HEIGHT)
	box.BackgroundColor3 = DARK
	box.BorderSizePixel = 0
	local widest = Instance.new("UISizeConstraint")
	widest.MaxSize = Vector2.new(680, HEIGHT)
	widest.Parent = box
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(75, 75, 75)
	edge.Parent = box
	box.Parent = gui

	local face = Instance.new("Frame")
	face.Position = UDim2.fromOffset(6, 6)
	face.Size = UDim2.fromOffset(HEIGHT - 12, HEIGHT - 12)
	face.BackgroundColor3 = Color3.fromRGB(70, 60, 45)
	face.BorderSizePixel = 0
	face.Parent = box
	portrait(face)

	local tab = Instance.new("TextLabel")
	tab.AnchorPoint = Vector2.new(0, 1)
	tab.AutomaticSize = Enum.AutomaticSize.X
	tab.Size = UDim2.fromOffset(0, TAB)
	tab.BackgroundColor3 = DARK
	tab.BorderSizePixel = 0
	tab.Font = Enum.Font.SourceSansBold
	tab.TextSize = 20
	tab.TextColor3 = Ui.YELLOW
	tab.Text = string.upper(name)
	local tabPad = Instance.new("UIPadding")
	tabPad.PaddingLeft, tabPad.PaddingRight = UDim.new(0, PAD), UDim.new(0, PAD)
	tabPad.Parent = tab
	tab.Parent = box

	local words = Instance.new("TextLabel")
	words.Position = UDim2.fromOffset(HEIGHT + PAD, PAD)
	words.Size = UDim2.new(1, -HEIGHT - 2 * PAD, 1, -2 * PAD)
	words.BackgroundTransparency = 1
	words.Font = Enum.Font.SourceSans
	words.TextScaled = true -- a long page on a phone shrinks to fit
	words.TextColor3 = Ui.WHITE
	words.TextWrapped = true
	words.TextXAlignment, words.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	local largest = Instance.new("UITextSizeConstraint")
	largest.MaxTextSize = 24
	largest.Parent = words
	words.Parent = box

	gui.Parent = player:WaitForChild("PlayerGui")
	player:SetAttribute("Talking", true) -- local only

	local total = 0
	for _, page in pages do
		total += utf8.len(page) or #page
	end
	local each = math.max(1 / READ, atLeast / math.max(1, total)) -- seconds a letter
	task.spawn(function()
		for _, page in pages do
			local letters = utf8.len(page) or #page
			words.MaxVisibleGraphemes = 0
			words.Text = page
			local began = os.clock()
			while os.clock() - began < letters * each do
				words.MaxVisibleGraphemes = math.min(letters, math.floor((os.clock() - began) * TYPE))
				task.wait()
				if current ~= gui then
					return -- someone else is talking, or the battle's over
				end
			end
		end
		DialogueBox.stop()
	end)
end

return DialogueBox
