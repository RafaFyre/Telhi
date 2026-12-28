-- Ants a player orders off bark and march (marchOff). The noise of the battle itself is each client's own
-- (client/BattleNoise.client.luau).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local AntAudio = require(script.Parent.AntAudio)

local SPOT = 60 -- studs: groups sent off this close together bark once
local NEAR = 300 -- studs a bark is heard at
local BARK_VOLUME = 1
local BARK_TIME = 4 -- seconds bark_march lasts: no other bark within SPOT of it meanwhile
local BARK_STEP = 8 -- studs: sent less far than this, they only shuffle

local BattleSound = {}

local function within(ax: number, az: number, bx: number, bz: number, d: number): boolean
	return (ax - bx) ^ 2 + (az - bz) ^ 2 <= d * d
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
	p.Name = "Bark"
	p.Position, p.Size, p.Transparency = Vector3.new(x, Surfaces.ground(x, z) + 3, z), Vector3.one, 1
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = workspace:FindFirstChild("BlockSounds") -- Bugs.luau's, with the march sounds
	return p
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
end

return BattleSound
