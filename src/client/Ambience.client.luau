-- Level ambience: the frontyard day loop, or its night loop while Lighting's clock is between 18:00 and 06:00.
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local VOLUME, FADE = 0.4, 3 -- FADE: seconds to cross-fade when day turns to night or back

local function loop(name: string, id: string): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.Parent = SoundService
	s:Play()
	return s
end
local day = loop("AmbienceDay", "rbxassetid://96304292240847") -- level_frontyard_ambience
local night = loop("AmbienceNight", "rbxassetid://126780384465956") -- level_frontyard_ambience_night

local isNight: boolean? = nil
local function update()
	local t = Lighting.ClockTime
	local n = t >= 18 or t < 6
	if n == isNight then
		return
	end
	isNight = n
	local fade = TweenInfo.new(FADE)
	TweenService:Create(day, fade, { Volume = if n then 0 else VOLUME }):Play()
	TweenService:Create(night, fade, { Volume = if n then VOLUME else 0 }):Play()
end
Lighting:GetPropertyChangedSignal("ClockTime"):Connect(update)
update()
