-- How a fight sounds from where you are. Every sound falls in one of four bands by its distance from the camera, and
-- each band is a SoundGroup with its own loudness, muffling and echo: next to you it's sharp and dry, really far it's a
-- dull rumble. Together they are the battlefield's ambience. Guns, blasts and block fights (BattleNoise) carry through
-- all four; blows and abilities stop at the second.
-- To tune by ear while playing: SoundService's NextTo, Near, Far and ReallyFar groups.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Gear = require(ReplicatedStorage.Shared.Gear)
local Heroes = require(ReplicatedStorage.Shared.Heroes)

local Soundscape = {}

-- to: studs from the camera the band ends at. volume: the group's. mid, high: dB off those pitches, as air and distance
-- take them. echo: { how loud in dB, seconds it rings }. gap: seconds between two sounds of a kind, so a crowd of guns
-- crackles instead of roaring, and is only a pop here and there from really far.
Soundscape.BANDS = {
	{ name = "NextTo", to = 30, volume = 1, mid = 0, high = 0, gap = 0.03 },
	{ name = "Near", to = 120, volume = 0.65, mid = -1, high = -5, echo = { -18, 1 }, gap = 0.06 },
	{ name = "Far", to = 300, volume = 0.45, mid = -7, high = -22, echo = { -10, 2.5 }, gap = 0.12 },
	{ name = "ReallyFar", to = 1000, volume = 0.4, mid = -16, high = -50, echo = { -4, 5 }, gap = 0.3 },
}
local BANDS = Soundscape.BANDS
local groups = {}
for i, b in BANDS do
	local g = Instance.new("SoundGroup")
	g.Name, g.Volume = b.name, b.volume
	local eq = Instance.new("EqualizerSoundEffect")
	eq.LowGain, eq.MidGain, eq.HighGain = 0, b.mid, b.high
	eq.Priority = 1
	eq.Parent = g
	if b.echo then
		local echo = Instance.new("ReverbSoundEffect")
		echo.DryLevel, echo.WetLevel, echo.DecayTime = 0, b.echo[1], b.echo[2]
		echo.Parent = g
	end
	g.Parent = SoundService
	groups[i] = g
end

local RIFLE = "rbxassetid://120199496780539" -- hero_fly_rifle
local MG = "rbxassetid://100234073289433" -- turret_mg
local GRUB = "rbxassetid://134584299131852" -- enemy_grublauncher_shooting
local LAUNCH = "rbxassetid://75021162744892" -- turret_firecracker_launch
local BANG = "rbxasset://sounds/impact_explosion_03.mp3" -- comes with Roblox
-- ids: one is picked at random. speed: lower is deeper. bands: how many it carries through, 4 if not said. gap: beats the
-- band's when longer. length: cut off (faded) after this many seconds.
-- shortcut: a kind's bands share its clips, told apart by the groups; give a band its own once there are recordings.
local KINDS = {
	-- guns (`sound` in Guns.kinds and Gear.stats)
	pistol = { ids = { RIFLE }, volume = 0.35, speed = 1.3 },
	smg = { ids = { MG }, volume = 0.35, speed = 1.2 },
	rifle = { ids = { RIFLE }, volume = 0.45 },
	marksman = { ids = { RIFLE }, volume = 0.55, speed = 0.8 },
	shotgun = { ids = { "rbxassetid://101122958443701" }, volume = 0.5 }, -- hero_worm_shotgun
	lmg = { ids = { MG }, volume = 0.5 },
	sniper = { ids = { "rbxassetid://87319288693937" }, volume = 0.6 }, -- turret_sniper
	launcher = { ids = { GRUB }, volume = 0.5 },
	mortar = { ids = { GRUB }, volume = 0.6, speed = 0.7 },
	fireball = { ids = { LAUNCH }, volume = 0.5 },
	-- turrets and fortress guns
	turret = { ids = { MG }, volume = 0.5, speed = 0.85 },
	cannon = { ids = { GRUB }, volume = 0.8, speed = 0.55 },
	boom = { ids = { BANG }, volume = 0.6 },
	-- the Spider Lord's web shot
	-- shortcut: a fast swing until Sounds/web_shot.ogg is uploaded; then ids = { its ID }, and no speed.
	web = { ids = Heroes.SWING_SOUNDS, volume = 0.5, speed = 1.8, bands = 2 },
	-- hand to hand
	melee = { ids = Heroes.SWING_SOUNDS, volume = 0.4, bands = 2 },
	-- abilities
	dash = { ids = Heroes.SWING_SOUNDS, volume = 0.6, speed = 0.7, bands = 2 },
	call = { ids = { "rbxassetid://98178763992442" }, volume = 0.35, bands = 2, length = 3 }, -- war_horn_wave_start
	hum = { ids = { "rbxassetid://109242268523033" }, volume = 0.5, speed = 0.7, bands = 2 }, -- turret_magni
	set = { ids = { "rbxassetid://71669324978990", "rbxassetid://115729161131824" }, volume = 1.5, bands = 2 }, -- ui_gear, ui_gear2 (quiet clips)
	toss = { ids = { LAUNCH }, volume = 0.5, speed = 0.8, bands = 2 },
	zap = { ids = { "rbxassetid://105169454918767" }, volume = 0.5, bands = 2, gap = 0.12 }, -- turret_zapper
	slam = { ids = { BANG }, volume = 0.6, speed = 0.8, bands = 2 },
	quake = { ids = { BANG }, volume = 1, speed = 0.5 }, -- the few that shake the whole field
}
-- What each kind of ability sounds like as it's used (Abilities.use).
local CASTS = {
	charge = "dash", whirl = "dash", roll = "dash", leap = "dash", flare = "dash", grab = "dash", smash = "dash", descent = "dash",
	summon = "call", flag = "call", rush = "call", claim = "call",
	will = "hum", wrath = "hum",
	barrage = "set", clip = "set", hunker = "set", counter = "set", hole = "set",
	bomb = "toss", wall = "toss",
	power = "dash",
	web = false, grapple = false, trap = false, -- (heard as it leaves his wrist: BugAnim)
	bite = "dash", kit = "call",
}

-- The band `d` studs away is in, nil past the last.
local function bandAt(d: number): number?
	for i, b in BANDS do
		if d < b.to then
			return i
		end
	end
	return nil
end

-- How much of band `i` is heard `d` studs away, 0 to 1: a sound that goes on fades from one band to the next around the
-- edge between them, and the shares always add up to 1 (its rolloff ends it past the last).
function Soundscape.share(i: number, d: number): number
	local function past(edge: number): number
		return math.clamp((d - edge * 0.8) / (edge * 0.4), 0, 1)
	end
	return (if i == 1 then 1 else past(BANDS[i - 1].to)) - (if i == #BANDS then 0 else past(BANDS[i].to))
end

-- A sound in band `i` at `parent`, not yet playing, that dies away in a straight line `reach` studs off.
function Soundscape.sound(parent: Instance, id: string, volume: number, i: number, reach: number): Sound
	local s = Instance.new("Sound")
	s.SoundId, s.Volume, s.SoundGroup = id, volume, groups[i]
	s.RollOffMode = Enum.RollOffMode.Linear
	s.RollOffMinDistance, s.RollOffMaxDistance = 10, reach
	s.Parent = parent
	return s
end

-- Plays a kind of sound (KINDS) once at `at`. own: you made it, so it's never dropped for coming too soon after another.
local last: { [string]: { number } } = {} -- by kind and band
for name in KINDS do
	last[name] = table.create(#BANDS, -math.huge)
end
function Soundscape.play(name: string, at: Vector3, own: boolean?)
	local k = KINDS[name] :: any
	local i = bandAt((workspace.CurrentCamera.CFrame.Position - at).Magnitude)
	if not i or i > (k.bands or #BANDS) then
		return
	end
	local now, times = os.clock(), last[name]
	if not own and now - times[i] < math.max(BANDS[i].gap, k.gap or 0) then
		return
	end
	times[i] = now
	local a = Instance.new("Attachment")
	a.Position = at -- Terrain sits at the origin, so this is world space
	a.Parent = workspace.Terrain
	local s = Soundscape.sound(a, k.ids[math.random(#k.ids)], k.volume, i, BANDS[k.bands or #BANDS].to)
	s.PlaybackSpeed = (k.speed or 1) * (0.93 + math.random() * 0.14)
	s:Play()
	if k.length then
		task.delay(k.length, function()
			TweenService:Create(s, TweenInfo.new(0.7), { Volume = 0 }):Play()
		end)
	end
	Debris:AddItem(a, 5)
end

-- An ability used at `at`, by its kind.
function Soundscape.cast(kind: string, at: Vector3)
	if CASTS[kind] then
		Soundscape.play(CASTS[kind], at)
	end
end

-- What a shot by one of these units (Units.luau) sounds like; nil for lightning, which FxView's bolt sounds.
function Soundscape.shotOf(stats): string?
	if stats.bolt then
		return nil
	end
	for _, w in stats.weapons or {} do
		if Gear.holds[Gear.weapons[w].hold] == Gear.holds.carry then
			return "melee" -- a bomb, thrown
		end
		local s = Gear.stats[w]
		if s and s.gun and s.gun.sound then
			return s.gun.sound
		end
	end
	return if stats.lob then "mortar" else "rifle"
end

-- Self-check (runs on client start).
do
	assert(bandAt(0) == 1 and bandAt(30) == 2 and bandAt(299) == 3 and bandAt(999) == 4 and bandAt(1000) == nil, "soundscape: bands")
	for _, d in { 0, 27, 30, 60, 120, 140, 300, 350, 900 } do
		local sum = 0
		for i in BANDS do
			local share = Soundscape.share(i, d)
			assert(share >= 0, "soundscape: no band below silence")
			sum += share
		end
		assert(math.abs(sum - 1) < 1e-9, "soundscape: the bands' shares add up")
	end
	for name, w in Gear.stats :: { [string]: any } do
		assert(not w.gun or KINDS[w.gun.sound or "rifle"], name .. " has a sound that isn't in Soundscape")
	end
	for _, h in Heroes.list :: { any } do
		for _, a in h.abilities do
			assert(CASTS[a.kind] ~= nil, a.kind .. " abilities have no sound (Soundscape CASTS)")
		end
	end
	for kind, name in CASTS :: { [string]: any } do
		assert(not name or KINDS[name], kind .. " casts a sound that isn't in Soundscape")
	end
end

return Soundscape
