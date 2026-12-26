-- The noise of battle (Sounds/War cuts): where blocks fight hand to hand there's a spot of fighting, with one looped
-- battle sound however many blocks are in it, and a clash the moment its lines meet. Blocks.think steps it twice a
-- second, after it has settled which blocks are fighting. Armies fighting as regiments are too far off to hear.
-- And ants a player orders off bark and march (marchOff).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Bugs = require(script.Parent.Bugs)
local Fx = require(script.Parent.Fx)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

-- Paste the asset IDs from Studio's Asset Manager, as "rbxassetid://123". One left empty is skipped.
local BATTLE = {
	"rbxassetid://94624861935770", -- rome_battle_loop_1
	"rbxassetid://79066170799978", -- rome_battle_loop_2
	"rbxassetid://83197993186219", -- rome_battle_loop_3
}
local CLASH_SHORT = "" -- rome_clash_1: another part of the line meets, with fighting already near it
local CLASH_LONG = "" -- rome_clash_2: two armies meet

local AntAudio = require(script.Parent.AntAudio)

local SPOT = 60 -- studs: blocks fighting this close to a spot are part of it
local NEAR = 300 -- studs from a player's camera focus a spot is heard at, and within which a clash is the same battle's
local LINGER = 6 -- seconds a spot outlasts its last fight, so a lull or a fresh block stepping up is no new clash
local FADE = TweenInfo.new(1.5, Enum.EasingStyle.Linear)
local BATTLE_VOLUME, CLASH_VOLUME, BARK_VOLUME = 0.8, 1.2, 1
local BARK_TIME = 4 -- seconds bark_march lasts: no other bark within SPOT of it meanwhile
local BARK_STEP = 8 -- studs: sent less far than this, they only shuffle

local BattleSound = {}

local loops = {}
for _, id in BATTLE do
	if id ~= "" then
		table.insert(loops, id)
	end
end

local function within(ax: number, az: number, bx: number, bz: number, d: number): boolean
	return (ax - bx) ^ 2 + (az - bz) ^ 2 <= d * d
end

-- Puts each fight { cx, cz } in its nearest spot, or a new one, and moves every spot to the middle of its fights.
-- Returns the spots still going, the ones that ended, and the new ones.
local function track(spots, fights, now: number)
	local fresh = {}
	for _, s in spots do
		s.n, s.sx, s.sz = 0, 0, 0
	end
	for _, k in fights do
		local best, bestD = nil, SPOT * SPOT
		for _, s in spots do
			local d = (s.x - k.cx) ^ 2 + (s.z - k.cz) ^ 2
			if d <= bestD then
				best, bestD = s, d
			end
		end
		if not best then
			best = { x = k.cx, z = k.cz, n = 0, sx = 0, sz = 0, first = true }
			for _, s in spots do
				if within(s.x, s.z, k.cx, k.cz, NEAR) then
					best.first = false -- this battle has already begun
					break
				end
			end
			table.insert(spots, best)
			table.insert(fresh, best)
		end
		best.n += 1
		best.sx += k.cx
		best.sz += k.cz
		best.last = now
	end
	local going, over = {}, {}
	for _, s in spots do
		if s.n > 0 then
			s.x, s.z = s.sx / s.n, s.sz / s.n
		end
		table.insert(if now - s.last > LINGER then over else going, s)
	end
	return going, over, fresh
end

local function sound(part: BasePart, id: string, volume: number): Sound
	local s = Instance.new("Sound")
	s.SoundId, s.Volume = id, volume
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 25, NEAR
	s.Parent = part
	return s
end

local function emitter(x: number, z: number): BasePart
	local p = Instance.new("Part")
	p.Name = "Battle"
	p.Position, p.Size, p.Transparency = Vector3.new(x, Surfaces.ground(x, z) + 3, z), Vector3.one, 1
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = workspace:FindFirstChild("BlockSounds") -- Bugs.luau's, with the march sounds
	return p
end

local function hush(spot)
	local part = spot.part
	if part then
		spot.part = nil
		for _, s in part:GetChildren() do
			TweenService:Create(s, FADE, { Volume = 0 }):Play()
		end
		Debris:AddItem(part, FADE.Time)
	end
end

local function heard(spot): boolean
	for _, f in Fx.focusOf do
		if within(f.X, f.Z, spot.x, spot.z, NEAR) then
			return true
		end
	end
	return false
end

local spots = {}
function BattleSound.step(now: number)
	local fights = {}
	for _, k in Bugs.blocks do
		if k.fighting and not k.ranged then -- shooters "fight" from range: that's no contact
			table.insert(fights, k)
		end
	end
	local over, fresh
	spots, over, fresh = track(spots, fights, now)
	for _, s in over do
		hush(s)
	end
	for _, s in spots do
		if not heard(s) then
			hush(s)
			continue
		end
		if s.part then
			s.part.Position = Vector3.new(s.x, Surfaces.ground(s.x, s.z) + 3, s.z)
			continue
		end
		local p = emitter(s.x, s.z)
		s.part = p
		if #loops > 0 then
			local loop = sound(p, loops[math.random(#loops)], 0)
			loop.Looped = true
			loop.TimePosition = math.random() * 6 -- so two spots with the same loop don't play in step
			loop:Play()
			TweenService:Create(loop, FADE, { Volume = BATTLE_VOLUME }):Play()
		end
		local clash = if s.first then CLASH_LONG else CLASH_SHORT
		if clash ~= "" and table.find(fresh, s) then -- not when a camera comes up to a fight already going
			sound(p, clash, CLASH_VOLUME):Play()
		end
	end
end

-- The middle of `troops` (bugs, live or numbers in their blocks), if most of them are ants.
local function antsAt(troops): (number?, number?)
	local ants, n, x, z = 0, 0, 0, 0
	for _, m in troops do
		if m.hp > 0 then
			n += 1
			x += if m.live then m.x else m.block.cx
			z += if m.live then m.z else m.block.cz
			if table.find(m.stats.keywords or {}, "Ant") then
				ants += 1
			end
		end
	end
	if n == 0 or ants * 2 <= n then
		return nil, nil
	end
	return x / n, z / n
end

-- A player has ordered `troops` to `to`: ants bark and march off, once however many groups went together.
local barks = {}
function BattleSound.marchOff(troops, to: Vector3, rally: boolean?)
	local x, z = antsAt(troops)
	if not x or within(x, z, to.X, to.Z, BARK_STEP) then
		return
	end
	local now = os.clock()
	for i = #barks, 1, -1 do
		local b = barks[i]
		if now - b.t > BARK_TIME then
			table.remove(barks, i)
		elseif within(b.x, b.z, x, z, SPOT) then
			return
		end
	end
	table.insert(barks, { x = x, z = z, t = now })
	local p = emitter(x, z)
	local voice = sound(p, AntAudio.order(rally), BARK_VOLUME)
	local horn = sound(p, AntAudio.horn, 0.45)
	Debris:AddItem(p, 20)
	horn:Play()
	voice:Play()
end

-- Self-check (runs on server start).
do
	local ant = { hp = 1, live = true, x = 10, z = 0, stats = { keywords = { "Insect", "Ant" } } }
	local asleep = { hp = 1, live = false, x = 0, z = 0, block = { cx = 30, cz = 0 }, stats = ant.stats }
	local bee = { hp = 1, live = true, x = 0, z = 0, stats = { keywords = { "Bee" } } }
	assert(antsAt({ ant, asleep }) == 20 and antsAt({ ant, bee }) == nil and antsAt({}) == nil, "battle sound: only ants bark")
	local list, over, fresh = track({}, { { cx = 0, cz = 0 }, { cx = 20, cz = 0 }, { cx = 200, cz = 0 }, { cx = 900, cz = 0 } }, 0)
	assert(#list == 3 and #fresh == 3 and #over == 0, "battle sound: one spot for fights side by side")
	assert(list[1].x == 10 and list[1].first and not list[2].first and list[3].first, "battle sound: the long clash is for a new battle")
	list, over, fresh = track(list, { { cx = 5, cz = 0 } }, LINGER)
	assert(#list == 3 and #fresh == 0, "battle sound: a lull is no new clash")
	list, over = track(list, { { cx = 5, cz = 0 } }, LINGER + 1)
	assert(#list == 1 and #over == 2, "battle sound: a spot ends once its fights have")
end

return BattleSound
