-- Plays UI sounds for every button in PlayerGui, so no menu script needs its own sound code.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

-- Paste the asset IDs from Studio's Asset Manager (right-click the sound > Copy Asset ID).
local IDS = {
	click = "rbxassetid://81169756221384", -- ui_sound_button_click: ordinary buttons
	press = "rbxassetid://96969553061855", -- ui_sound_buttonpress: big steel plate buttons
	hover = "rbxassetid://110754068199981", -- ui_sound_button_click2: mouse-over tick
}

local sounds = {}
for key, id in IDS do
	local s = Instance.new("Sound")
	s.Name = "Ui_" .. key
	s.SoundId = id
	s.Volume = key == "hover" and 0.3 or 0.6
	s.Parent = SoundService
	sounds[key] = s
end

local function hook(b: Instance)
	if not b:IsA("GuiButton") then
		return
	end
	-- Ui.plate buttons carry a "Rim" stroke; they get the heavier press sound.
	local main = if b:FindFirstChild("Rim") then sounds.press else sounds.click
	b.Activated:Connect(function()
		SoundService:PlayLocalSound(main)
	end)
	b.MouseEnter:Connect(function()
		SoundService:PlayLocalSound(sounds.hover)
	end)
end

local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
gui.DescendantAdded:Connect(function(d)
	task.defer(hook, d) -- defer so Ui.plate has added its Rim before we check
end)
for _, d in gui:GetDescendants() do
	hook(d)
end
