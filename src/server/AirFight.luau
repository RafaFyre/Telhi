-- The air battle of a Revelation (MegaArmy.luau) near a hero: the game's own dragonflies. As with every army, those far off are numbers, drawn as photos
-- (Shared/SkyArmy.luau), and the flights of twenty near a hero in the air take the field: live, crewed, flown by Dogfight.luau at the height they fight at, for
-- heroes and flak to hit and to be hit by. They leave their swarm's numbers for it, and those left go back to them once no hero is near.
-- b.sky: how high (world y) its fight is. Bugs.luau flies it over that and not over the ground, and nobody on the ground sees it (Field.luau).
-- shortcut: they fly through a hiveliner's hull, not round it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bugs = require(script.Parent.Bugs)
local Config = require(ReplicatedStorage.Shared.Config)
local SkyArmy = require(ReplicatedStorage.Shared.SkyArmy)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local AirFight = {}

local WAKE, SLEEP = 900, 1300 -- studs from a hero that a flight takes the field, and that it leaves it again
local MOST = 80 -- of each side at once. shortcut: over all heroes together; more if the server has room
local HIGH = 600 -- studs over the ground from which a hero is in the air
local SEEN = 1500 -- studs they go for an enemy from

function AirFight.aboard(side: string, p: Vector3): boolean -- in his hive's hull? MegaMap.luau fills it in
	return false
end

local flights = {} -- { k = its swarm, i = which of its flights, side, faction, stats, bugs }
local plain = {} -- by stats: the same without the Dropship that comes along to land troops
local function statsOf(s)
	if not s.with then
		return s
	end
	if not plain[s] then
		plain[s] = table.clone(s)
		plain[s].with = nil
	end
	return plain[s]
end

-- By swarm: how many of it are out, and which of its flights (a bit each).
function AirFight.out(): ({ [any]: number }, { [any]: number })
	local men, mask = {}, {}
	for _, f in flights do
		men[f.k] = (men[f.k] or 0) + #f.bugs
		mask[f.k] = bit32.bor(mask[f.k] or 0, bit32.lshift(1, f.i - 1))
	end
	return men, mask
end

-- One of each flight of a side's: for flak to aim at.
function AirFight.leads(side: string): { any }
	local out = {}
	for _, f in flights do
		for _, b in if f.side == side then f.bugs else {} do
			if b.hp > 0 and b.live then
				table.insert(out, b)
				break
			end
		end
	end
	return out
end

local function home(f)
	for _, b in f.bugs do
		Bugs.sleepNow(b)
		b.hp = 0
		if not f.k.gone and #f.k.members > 0 then -- (if its swarm has fallen, the hives send another)
			Bugs.spawnNumber(f.faction, f.stats, f.k)
		end
	end
end

local function wake(f, at: Vector3)
	local n = 0
	for i = #f.k.members, 1, -1 do -- off the numbers, those still standing
		local m = f.k.members[i]
		if m.hp > 0 and n < SkyArmy.FLIGHT then
			m.hp = 0
			n += 1
		end
	end
	f.k.dirty = true
	if Bugs.spatial then
		Bugs.spatial.wake(f.k)
	end
	for i = 1, n do
		local x, z = at.X + (i * 0.7548777 % 1 - 0.5) * 420, at.Z + (i * 0.5698403 % 1 - 0.5) * 420
		local b = Bugs.spawn(f.faction, statsOf(f.stats), Vector3.new(x, 0, z))
		b.sky = at.Y + (i * 0.3819660 % 1 - 0.5) * 260
		b.hover = b.sky - Surfaces.ground(x, z)
		table.insert(f.bugs, b)
	end
end

-- Whom each goes for: the nearest enemy up there, dragonfly or hero.
local function aim(heroes)
	local all = {}
	for _, f in flights do
		for _, b in f.bugs do
			table.insert(all, b)
		end
	end
	for _, b in Bugs.list do -- the defenders' heroes stand in it, the attackers' don't
		if b.guise and b.hp > 0 and heroes[b.guise.root] then
			table.insert(all, b)
		end
	end
	for _, b in all do
		if b.guise then
			continue
		end
		local best, near, at = nil, SEEN ^ 2, nil
		local p = Bugs.posOf(b)
		local function look(o, q: Vector3)
			local d = (q - p):Dot(q - p)
			if d < near then
				best, near, at = o, d, q
			end
		end
		for _, o in all do
			if o.faction ~= b.faction then
				look(o, Bugs.aimOf(o))
			end
		end
		b.foe, b.foeHero = best, nil
		for root, side in heroes do
			if side == "attack" and b.faction ~= Config.AllyFaction then
				look(root, root.Position)
			end
		end
		if best and best ~= b.foe then
			b.foe, b.foeHero = nil, best
		end
		if at then
			b.sky, b.rally, b.exact = at.Y, Vector3.new(at.X, 0, at.Z), true -- (over there, till it's in sight)
		end
	end
end

-- Once a second. swarms: SkyArmy.Swarm's, each with its block k, and faction. base: how high the map's ground is.
function AirFight.step(swarms: { any }, base: number, now: number)
	local heroes, spots = {}, {}
	for _, plr in Players:GetPlayers() do
		local side, c = plr:GetAttribute("Revelation"), plr.Character
		local root, hum = c and c.PrimaryPart, c and c:FindFirstChildOfClass("Humanoid")
		if side and root and hum and hum.Health > 0 then
			local p = root.Position
			if p.Y - Surfaces.ground(p.X, p.Z) > HIGH and not AirFight.aboard(side, p) then
				heroes[root] = side
				table.insert(spots, p)
			end
		end
	end
	local function off(p: Vector3): number -- how far from the nearest of them
		local d = math.huge
		for _, q in spots do
			d = math.min(d, (p - q).Magnitude)
		end
		return d
	end
	local count, is = { attack = 0, defend = 0 }, {}
	for j = #flights, 1, -1 do
		local f = flights[j]
		local near = math.huge
		for i = #f.bugs, 1, -1 do
			local b = f.bugs[i]
			if b.hp <= 0 or not b.live then
				table.remove(f.bugs, i)
			else
				near = math.min(near, off(Bugs.posOf(b)))
			end
		end
		if #f.bugs == 0 or near > SLEEP then
			home(f)
			table.remove(flights, j)
		else
			count[f.side] += #f.bugs
			is[f.k] = is[f.k] or {}
			is[f.k][f.i] = true
		end
	end
	local close = {}
	for _, s in if #spots > 0 then swarms else {} do
		for i = 1, math.ceil(s.men / SkyArmy.FLIGHT) do
			if not (is[s.k] and is[s.k][i]) and #s.k.members > 0 then
				local at = SkyArmy.flight(s, i, s.x, s.z, now) + Vector3.new(0, base, 0)
				local d = off(at)
				if d < WAKE then
					table.insert(close, { s = s, i = i, at = at, d = d })
				end
			end
		end
	end
	table.sort(close, function(a, b)
		return a.d < b.d
	end)
	for _, e in close do
		local side = if e.s.attacks then "attack" else "defend"
		if count[side] + SkyArmy.FLIGHT <= MOST then
			local f = { k = e.s.k, i = e.i, side = side, faction = e.s.k.faction, stats = e.s.k.members[1].stats, bugs = {} }
			wake(f, e.at)
			count[side] += #f.bugs
			table.insert(flights, f)
		end
	end
	aim(heroes)
end

function AirFight.close()
	for _, f in flights do
		for _, b in f.bugs do
			Bugs.sleepNow(b)
			b.hp = 0
		end
	end
	table.clear(flights)
end

return AirFight
