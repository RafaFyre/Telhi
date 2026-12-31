-- The forts' guns: which of them fires at whom, and where a shell lands. MediumGuns.luau, LargeGuns.luau and HugeGuns.luau have where they stand and how far
-- each can turn. The server runs it (MegaMap.luau), sends each shot once and settles what it hits; FortGuns.client.luau draws it. No parts here.
-- shortcut: every number here is a guess, to be tuned.
local FortGuns = { FORTS = table.clone(require(script.Parent.MediumGuns) :: any) } -- the medium ones by the version of their walls
FortGuns.FORTS.large, FortGuns.FORTS.huge = require(script.Parent.LargeGuns), require(script.Parent.HugeGuns)

-- every: seconds between a gun's shots. speed: its shells', studs a second. range: studs. men: what a shell fells in each block with its middle within `r` of it.
-- size: of its blast, drawn. hurt, ap: what it does to a hero in the middle of its blast (HIT). ahead, long, side: how far before the gun's axis its barrels are
-- hung, their length, and how far apart (by their number), for a gun of size 1; a mount's own shape goes before that.
FortGuns.KINDS = {
	Heavy = { every = 10, speed = 1400, range = 5000, men = 24, r = 160, size = 150, hurt = 120, ap = 6, ahead = 0.7, long = 2.9, side = { 0, 0.8, 0.62, 0.62 } },
	Turret = { every = 5, speed = 1100, range = 3000, men = 5, r = 120, size = 60, hurt = 50, ap = 3, ahead = 0, long = 2.4, side = { 0, 0.6 } },
	Flak = { every = 4, speed = 1100, range = 2500, men = 4, r = 120, size = 45, hurt = 35, ap = 2, ahead = 0, long = 3, side = { 0, 0.5 } },
}
FortGuns.HIT = 0.4 -- of its size: how far from it a blast hurts a hero, half as much at the edge
FortGuns.AIM = 2 -- seconds a shot is known before it's fired: the gun turns, and the news gets to every client
FortGuns.OUT = 40 -- seconds a gun is silent that a shell from another fort has hit
-- What they shoot at. arcs: how high a shell flies, against how far, the first that does. wide: studs it may land beside where it's aimed. far: only the Heavy
-- guns can, from LONG and at RUSH: forts and hives stand that far apart. wait: seconds before the same one is shot at again, by any gun of the fort.
FortGuns.FOES = {
	troop = { arcs = { 0.4, 0.8 }, wide = 60 },
	beast = { arcs = { 0.4, 0.8 }, wide = 60 },
	hero = { arcs = { 0.4, 0.8, 1.2 }, wide = 35, wait = 2.5 },
	hive = { arcs = { 0.2, 0.35 }, wide = 0, far = true },
	fort = { arcs = { 0.3 }, wide = 40, far = true },
	air = { arcs = { 0.05, 0.2 }, wide = 40 }, -- the dragonflies of the air battle
}
FortGuns.LONG, FortGuns.RUSH = 15000, 2500
local ORDER = { "troop", "beast", "hero", "hive", "fort", "air" }
local TRIES = 16 -- foes of a kind a gun looks at, picked at random, before it lets a shot go by
local NEAR = 20 -- no nearer than so many times a gun's size: its muzzle is some way out, and the shell would leave it askew
local LOW, HIGH = math.rad(12), math.rad(60) -- the export measured the arcs from 6 to 20 degrees, and a shell falls below where its gun points; tools/test-fort-guns.mjs flies the steeper ones

-- The gun's frame in the world: on its axis, as high as its barrels are hung, -z where they point at rest.
function FortGuns.frame(fort: CFrame, m): CFrame
	return fort * CFrame.new(m.at) * CFrame.Angles(0, m.turn, 0)
end

local function toward(m, v: Vector3, arc: number): (number, number) -- v: the point, in the gun's frame
	local flat = math.max(1e-3, math.sqrt(v.X * v.X + v.Z * v.Z))
	local y = math.atan2(-v.X, -v.Z)
	if y > m.hi then
		y -= 2 * math.pi
	elseif y < m.lo then
		y += 2 * math.pi
	end
	return y, math.atan((v.Y + arc * v.Magnitude) / flat)
end
local function bears(m, v: Vector3, arc: number): boolean
	local y, p = toward(m, v, arc)
	return y >= m.lo and y <= m.hi and p >= LOW and p <= HIGH and v.Magnitude > NEAR * m.s
end

-- Its turn from rest and its tilt to lob a shell to a point. The turn is in its arc if it can be.
function FortGuns.aim(fort: CFrame, m, point: Vector3, arc: number): (number, number)
	return toward(m, FortGuns.frame(fort, m):Inverse() * point, arc)
end

-- Can it shoot there without hitting its own fort?
function FortGuns.bears(fort: CFrame, m, point: Vector3, arc: number): boolean
	return bears(m, FortGuns.frame(fort, m):Inverse() * point, arc)
end

-- Its house's and its barrels' frames in the world, turned y and tilted p, and one barrel's muzzle. kick: how far the barrels are thrown back.
function FortGuns.pose(fort: CFrame, m, y: number, p: number, kick: number, barrel: number): (CFrame, CFrame, Vector3)
	local shape = m.shape or FortGuns.KINDS[m.kind]
	local house = FortGuns.frame(fort, m) * CFrame.Angles(0, y, 0)
	local guns = house * CFrame.new(0, 0, -shape.ahead * m.s) * CFrame.Angles(p, 0, 0)
	return house, guns * CFrame.new(0, 0, kick), guns * Vector3.new((barrel - (m.guns + 1) / 2) * shape.side[m.guns] * m.s, 0, -shape.long * m.s)
end

-- One fort's guns. random: 0 up to 1. out: by gun, until when it's silent.
-- step(now, foes) returns the shots decided since last time, each { gun, spot, fire, arrive, arc }, and whom each is at.
-- foes: by kind, lists of { p = where it is, at = (time, from) -> where to hit it then, key = the same thing every time }.
function FortGuns.new(fort: string, at: CFrame, random: () -> number, start: number)
	local guns, last = {}, {} -- last: by key, when it was last shot at
	for i, m in FortGuns.FORTS[fort].MOUNTS do
		local frame = FortGuns.frame(at, m)
		guns[i] = { m = m, kind = FortGuns.KINDS[m.kind], from = frame.Position, inv = frame:Inverse(), due = start + random() * FortGuns.KINDS[m.kind].every }
	end
	local battery = { out = {} }
	local function pick(g, foes, now: number): (any, string?, number?)
		local first = math.floor(random() * #ORDER) -- each kind gets its share of the shots
		for k = 1, #ORDER do
			local name = ORDER[(first + k) % #ORDER + 1]
			local rule, list = FortGuns.FOES[name], foes[name]
			if not list or #list == 0 or rule.far and g.m.kind ~= "Heavy" then
				continue
			end
			local range = if rule.far then FortGuns.LONG else g.kind.range
			for _ = 1, math.min(TRIES, #list * 2) do
				local foe = list[math.min(#list, 1 + math.floor(random() * #list))]
				if (foe.p - g.from).Magnitude < range and not (rule.wait and now - (last[foe.key] or -math.huge) < rule.wait) then
					local v = g.inv * foe.p
					for _, arc in rule.arcs do
						if bears(g.m, v, arc) then
							return foe, name, arc
						end
					end
				end
			end
		end
		return nil
	end
	function battery.step(now: number, foes): ({ any }, { any })
		local shots, whom = {}, {}
		for i, g in guns do
			if now < g.due then
				continue
			end
			g.due = now + g.kind.every * (0.85 + 0.3 * random())
			if now < (battery.out[i] or 0) then
				continue
			end
			local foe, name, arc = pick(g, foes, now)
			if foe then
				local rule = FortGuns.FOES[name]
				local fire = now + FortGuns.AIM
				local arrive = fire + (foe.p - g.from).Magnitude / (if rule.far then FortGuns.RUSH else g.kind.speed)
				local spot = (foe.at(arrive, g.from) or foe.p) + Vector3.new(random() * 2 - 1, 0, random() * 2 - 1) * rule.wide
				if bears(g.m, g.inv * spot, arc) then
					if rule.wait then
						last[foe.key] = now
					end
					table.insert(shots, { i, spot, fire, arrive, arc })
					table.insert(whom, foe)
				end
			end
		end
		return shots, whom
	end
	return battery
end

return FortGuns
