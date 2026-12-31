-- The music: a playlist for the menu, the lobby, the world map and the match, and songs or layers that fade in over it with what happens
-- to you in battle. The songs are in MusicTracks.luau, the moments in MusicCues.luau.
-- In Studio your Player's MusicCue attribute says which cue is on, or would be if it had music.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local STUDIO = game:GetService("RunService"):IsStudio()
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local BugView = require(script.Parent.BugView)
local LockOn = require(script.Parent.LockOn)
local MusicCues = require(script.Parent.MusicCues)
local Tracks = require(script.Parent.MusicTracks)
local Troops = require(script.Parent.Troops)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local STEP = 0.25 -- seconds between looks at the battle
local FADE = 2 -- seconds: one place's music to another's, and a cue's out
local PATIENCE = 15 -- seconds a song has to load before the playlist goes on without it
local NEAR, FAR = 45, 160 -- studs: the troops round you, and those in sight
local MOVING = 5 -- studs a second towards the other side: a charge. (Troops go at 9 to 16.)

local group = Instance.new("SoundGroup")
group.Name = "Music"
group.Parent = SoundService
local function readVolume()
	group.Volume = Tracks.volume * (player:GetAttribute("MusicVolume") or 1) -- Settings.client.luau
end
player:GetAttributeChangedSignal("MusicVolume"):Connect(readVolume)
readVolume()

-- Songs. One is its recording ("main") and its layers, all running together or not at all, each at its own volume.

local function load(track, looped: boolean)
	local song = { track = track, at = os.clock(), on = false, voices = {} }
	local function voice(name: string, id: string)
		local s = Instance.new("Sound")
		s.Name, s.SoundId, s.Volume, s.Looped, s.SoundGroup = "Music_" .. name, id, 0, looped, group
		s.Parent = SoundService
		song.voices[name] = { sound = s, to = 0 }
	end
	voice("main", track.id)
	for name, id in track.layers or {} do
		voice(name, id)
	end
	song.main = song.voices.main.sound
	return song
end

local function run(song, on: boolean)
	song.on = on
	for _, v in song.voices do
		v.sound.Playing = on
	end
end

-- Fades one of a song's voices to `to`, 0 to 1 of the song's volume. The whole song pauses once its main voice is silent.
local function fade(song, name: string, to: number, seconds: number)
	local v = song.voices[name]
	if v.to == to then
		return
	end
	v.to = to
	if name == "main" and to > 0 and not song.on then
		run(song, true)
	end
	local tween = TweenService:Create(v.sound, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Volume = to * (song.track.volume or 1) })
	tween.Completed:Connect(function(how)
		if how == Enum.PlaybackState.Completed and name == "main" and v.to == 0 then
			run(song, false)
		end
	end)
	tween:Play()
end

local function drop(song)
	for name, v in song.voices do
		fade(song, name, 0, FADE)
		task.delay(FADE + 0.5, v.sound.Destroy, v.sound)
	end
end

-- The playlist of where you are.

local bed, song, lastTrack = nil :: string?, nil, nil
local function nextSong()
	local list = if bed then Tracks.beds[bed] else {}
	song = nil
	if #list == 0 then
		return
	end
	local i = math.random(#list)
	if #list > 1 and list[i] == lastTrack then
		i = i % #list + 1
	end
	lastTrack = list[i]
	local new = load(lastTrack, #list == 1)
	song = new
	new.main.Ended:Connect(function()
		if song == new then
			drop(new)
			nextSong()
		end
	end)
end

local function place(): string?
	local kind = ReplicatedStorage:GetAttribute("ServerKind")
	if kind == nil then
		return nil -- not known yet
	elseif player:GetAttribute("Mode") then
		return "match"
	elseif playerGui:FindFirstChild("WorldMapHud") or playerGui:FindFirstChild("CampaignMap") then
		return "worldMap"
	elseif player:GetAttribute("InHub") then
		return "lobby"
	end
	return if kind == "lobby" then "menu" else "match" -- a battle's own server, on the way in
end

-- What's happening to you.

local never = -math.huge
local cues = {} -- MusicCues.pick's state
local won: boolean? = nil
local wasOver = false
local startedAt, day = never, nil
local body: Instance?, hp, attacks = nil, 0, 0 -- as of the last look
local hurtAt, struckAt = never, never
local shots: { { at: number, n: number } } = {}

;(ReplicatedStorage:WaitForChild("MatchEnd") :: RemoteEvent).OnClientEvent:Connect(function(result)
	won = result.won
end)

local function newMatch(now: number)
	table.clear(cues)
	table.clear(shots)
	won, startedAt, hurtAt, struckAt = nil, now, never, never
end

local function isSniper(weapon: string?): boolean
	local w = weapon and Gear.stats[weapon]
	return w ~= nil and w.gun ~= nil and w.gun.sound == "sniper"
end

local around = {} -- the troops part, looked at every other step: it goes through every bug there is
local function lookAround(at: Vector3)
	local defends = player:GetAttribute("Revelation") == "defend" -- the enemies' side everywhere else
	local a = { foes = 0, friends = 0, ahead = 0, nearest = math.huge, allied = 0, enemy = 0, snipers = 0, bosses = 0, way = Vector3.zero }
	local cells, mass, sum = {}, 0, Vector3.zero
	for _, c in Troops.cells() do
		local off = Vector3.new(c.x - at.X, 0, c.z - at.Z)
		local d = off.Magnitude
		if d > FAR then
			continue
		end
		local foe = c.ally == defends
		table.insert(cells, { foe = foe, n = c.n, off = off, d = d, v = Vector3.new(c.vx, 0, c.vz) })
		if foe then
			mass += c.n
			sum += off * c.n
			a.nearest = math.min(a.nearest, d)
			if d < NEAR then a.foes += c.n else a.ahead += c.n end
		elseif d < NEAR then
			a.friends += c.n
		end
	end
	local middle = if mass > 0 then sum / mass else Vector3.zero
	a.way = if middle.Magnitude > 1 then middle.Unit else Vector3.zero
	for _, c in cells do
		if c.foe then
			if c.d > 1 and -c.v:Dot(c.off / c.d) > MOVING then
				a.enemy += c.n
			end
		elseif mass > 0 and c.d < 100 then
			local to = middle - c.off
			if to.Magnitude > 1 and c.v:Dot(to.Unit) > MOVING then
				a.allied += c.n
			end
		end
	end
	for _, b in BugView.blocks do
		if b.ally == defends and b.alive > 0 then
			local d = Vector3.new(b.x - at.X, 0, b.z - at.Z).Magnitude
			local stats = BugNet.kinds[b.kind]
			if d < FAR and stats and stats.traits and stats.traits.line == "sniper" then
				a.snipers += b.alive
			elseif d < 60 and BugNet.leads[b.kind] then
				a.bosses += 1
			end
		end
	end
	around = a
end

local function sense(now: number, steps: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then
		return nil
	end
	local worn = char:FindFirstChild("HeroBody")
	local model = worn and worn:FindFirstChild("Body")
	local gun = Heroes.active(player).gun
	local n = model and model:GetAttribute("Attack") or 0 -- the server counts each swing and shot there
	if model ~= body then -- another body, or another hero's: nothing to compare with
		body, hp, attacks = model, hum.Health, n
	end
	if hum.Health < hp then
		hurtAt = now
	end
	if n > attacks then
		struckAt = now
		if gun then
			table.insert(shots, { at = now, n = n - attacks })
		end
	end
	hp, attacks = hum.Health, n
	while shots[1] and now - shots[1].at > 4 do
		table.remove(shots, 1)
	end
	local fired = 0
	for _, s in shots do
		fired += s.n
	end

	local at = root.Position
	if steps % 2 == 0 or not around.foes then
		lookAround(at)
	end
	local rivals, snipers = 0, around.snipers
	for _, r in LockOn.rivals() do
		local d = (r.Position - at).Magnitude
		if d < 60 then
			rivals += 1
		end
		local held = (r.Parent :: Instance):FindFirstChild("HeroBody")
		if d < FAR and held and isSniper(held:GetAttribute("Weapon")) then
			snipers += 1
		end
	end
	return {
		won = won, started = now - startedAt,
		dead = hum.Health <= 0 or hum:GetAttribute("Downed") ~= nil,
		executing = player:GetAttribute("Executing") == true,
		flying = hum:GetAttribute("Aloft") == true, sprinting = hum:GetAttribute("Sprinting") == true,
		hp = hum.Health / math.max(1, hum.MaxHealth), hurt = now - hurtAt, struck = now - struckAt, shots = fired,
		sniper = gun ~= nil and gun.sound == "sniper",
		foes = around.foes, friends = around.friends, ahead = around.ahead, nearest = around.nearest,
		toward = root.AssemblyLinearVelocity:Dot(around.way),
		allied = around.allied, enemy = around.enemy, rivals = rivals, bosses = around.bosses, snipers = snipers,
	}
end

local cueName, cueSong = nil :: string?, nil -- the cue playing, and its own song unless it's a layer of the playlist's
local function layered(name: string?): boolean
	return name ~= nil and song ~= nil and song.voices[name] ~= nil
end
local function has(name: string): boolean
	return layered(name) or #(Tracks.cues[name] or {}) > 0
end

-- Whether a song is ready to be heard. Warns once of one that isn't after PATIENCE: a bad ID, or a recording this game may not use.
local function ready(one): boolean
	if not one.main.IsLoaded and not one.late and os.clock() - one.at > PATIENCE then
		one.late = true
		warn("Music: this song doesn't load: " .. one.track.id)
	end
	return one.main.IsLoaded
end

local function mix(cue)
	local name = cue and cue.name
	local over = layered(name)
	if cueSong and (over or name ~= cueName) then
		drop(cueSong)
		cueSong = nil
	end
	cueName = name
	if name and not over and not cueSong then
		local list = Tracks.cues[name]
		cueSong = load(list[math.random(#list)], true)
	end
	local taken = cueSong ~= nil and ready(cueSong) -- until then the playlist goes on
	local seconds = if cue then cue.fade else FADE
	if cueSong and taken then
		fade(cueSong, "main", 1, seconds)
	end
	if not song then
		return
	end
	if not ready(song) then
		if song.late and #Tracks.beds[bed :: string] > 1 then
			drop(song)
			nextSong()
		end
		return
	end
	fade(song, "main", if taken then 0 else 1, seconds)
	for layer, v in song.voices do
		if layer ~= "main" then
			fade(song, layer, if over and layer == name then 1 else 0, seconds)
			if song.on and v.sound.IsLoaded and math.abs(v.sound.TimePosition - song.main.TimePosition) > 0.1 then
				v.sound.TimePosition = song.main.TimePosition -- back in step
			end
		end
	end
end

-- Self-check (runs on client start).
do
	local known = {}
	for _, c in MusicCues.list do
		known[c.name] = true
		assert(Tracks.cues[c.name], c.name .. " has no row in MusicTracks")
	end
	for name in Tracks.cues do
		assert(known[name], name .. " in MusicTracks isn't a cue of MusicCues")
	end
	for _, lists in { Tracks.beds, Tracks.cues } do
		for name, list in lists do
			for _, track in list do
				assert(typeof(track.id) == "string", "a song of " .. name .. " has no id")
				for layer in track.layers or {} do
					assert(known[layer], layer .. " isn't a cue a song can have a layer for")
				end
			end
		end
	end
end

local steps, modeWas = 0, nil
while true do
	local now, mode = os.clock(), player:GetAttribute("Mode")
	local over = player:GetAttribute("MatchOver") == true
	local dayNow = ReplicatedStorage:GetAttribute("ClashDayStarted")
	if mode and (mode ~= modeWas or wasOver and not over or dayNow ~= day and (dayNow or 0) > 1) then
		newMatch(now) -- you're in, or the next match has begun, or Clash's next day
	end
	modeWas, wasOver, day = mode, over, dayNow

	local here = place()
	if here ~= bed then
		bed = here
		if song then
			drop(song)
		end
		nextSong()
	end
	local s = if mode then sense(now, steps) else nil
	local cue = s and MusicCues.pick(cues, s, now, has)
	mix(cue)
	if STUDIO then
		local heard = cue or s and MusicCues.pick(cues, s, now, function() return true end)
		player:SetAttribute("MusicCue", heard and heard.name)
	end
	steps += 1
	task.wait(STEP)
end
