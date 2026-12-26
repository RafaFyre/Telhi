-- Sound templates can be placed in SoundService/TelhiAudio before play.
local service = game:GetService("SoundService")
local folder = service:FindFirstChild("TelhiAudio") or service
local function find(names)
	for _, name in names do
		local s = folder:FindFirstChild(name, true)
		if s and s:IsA("Sound") and s.SoundId ~= "" then return s.SoundId end
	end
end

local Audio = {}
function Audio.onslaughtHorn(name)
	return find({name})
end
Audio.horn = find({"AntOrderHorn", "order_horn", "rome_horn"}) or "rbxassetid://98178763992442"
local bark = "rbxassetid://133269223687276"
local commands = {
	"rbxassetid://89720099862625", -- Command_01
	"rbxassetid://84737691355337", -- Command_02
	"rbxassetid://120798512691568", -- Command_03
}
local chants = {
	"rbxassetid://126045457968218", -- Chant_01
	"rbxassetid://112880247039653", -- Chant_02
	"rbxassetid://128810136100300", -- Chant_03
}
local rng = Random.new()
function Audio.order(rally)
	return if rally then bark else commands[rng:NextInteger(1, #commands)]
end
local loops = {}
for i = 1, 2 do
	local id = find({"AntMarch" .. i, "rome_march_loop_" .. i})
	if id then table.insert(loops, id) end
end

function Audio.march(sound, members, defaults)
	local ants, count = 0, 0
	for _, m in members do
		if m.hp > 0 then
			count += 1
			if m.stats.keywords and table.find(m.stats.keywords, "Ant") then ants += 1 end
		end
	end
	if ants * 2 > count then
		local pool = if #loops > 0 then loops else chants
		sound.SoundId = pool[rng:NextInteger(1, #pool)]
		return
	end
	sound.SoundId = defaults[math.random(#defaults)]
end

return Audio
