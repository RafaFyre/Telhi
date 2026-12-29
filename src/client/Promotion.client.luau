-- PROMOTED: the card along the top of the screen when your Prestige takes you up a rank (Shared/Progression.luau).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Progression = require(ReplicatedStorage.Shared.Progression)
local Rank = require(script.Parent.Rank)
local Ui = require(script.Parent.Ui)

local SHOW = 5 -- seconds it stays up
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "Promotion"
gui.ResetOnSpawn = false
gui.DisplayOrder = 55 -- over the battle's own lines
gui.Parent = player:WaitForChild("PlayerGui")

local sound = Instance.new("Sound")
sound.Name = "Promoted"
sound.SoundId = "rbxassetid://96969553061855" -- shortcut: the steel button press, lower; give promotions a fanfare once one is uploaded
sound.PlaybackSpeed, sound.Volume = 0.6, 1
sound.Parent = SoundService

local card: GuiObject? = nil
local function promote(rank: number)
	if card then
		card:Destroy()
	end
	local title, _, _, name = Progression.title(rank)
	local c = Ui.plate(gui, UDim2.fromScale(0.34, 0.14), UDim2.fromScale(0.5, 0.21), false, 0.4)
	card = c
	c.AnchorPoint = Vector2.new(0.5, 0.5)
	Rank.insignia(c, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.03, 0.1), rank)
	Ui.text(c, "PROMOTED", UDim2.fromScale(0.62, 0.24), UDim2.fromScale(0.34, 0.12), Ui.YELLOW)
	Ui.text(c, string.upper(name), UDim2.fromScale(0.62, 0.3), UDim2.fromScale(0.34, 0.38), title.color)
	Ui.text(c, "Rank " .. rank, UDim2.fromScale(0.62, 0.18), UDim2.fromScale(0.34, 0.7), Ui.WHITE, Enum.Font.BuilderSansBold)
	if not GuiService.ReducedMotionEnabled then
		local scale = Instance.new("UIScale")
		scale.Scale = 1.5
		scale.Parent = c
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play() -- stamped on
	end
	SoundService:PlayLocalSound(sound)
	task.delay(SHOW, function()
		if card == c then
			card = nil
			c:Destroy()
		end
	end)
end

local rank: number? = nil -- nil until the save is in: that isn't a promotion
local function update()
	local bxp = player:GetAttribute("Bxp")
	if not bxp then
		return
	end
	local now = Progression.rankOf(bxp)
	if rank and now > rank then
		promote(now)
	end
	rank = now
end
player:GetAttributeChangedSignal("Bxp"):Connect(update)
update()
