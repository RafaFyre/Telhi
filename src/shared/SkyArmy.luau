-- The dragonflies of a Revelation's air battle (server MegaArmy.luau, client SkyView.luau): one battle over each front, between the hives.
-- They're the game's own blocks and fight as any do, but the game's armies fight on the flat. So far from any hero each front's fight has a field to itself off the
-- map's edge, and it's shown SCALE times as large between the hives. Here is the way from one to the other, and what's sent of it. A swarm is flights of twenty;
-- those near a hero in the air are real dragonflies there (server AirFight.luau), and `out` says which.
local Layout = require(script.Parent.MegaLayout)

local SkyArmy = {}

SkyArmy.MEN = 6000 -- to a side over each front
SkyArmy.LEAST = 10000 -- of both together there are never fewer
SkyArmy.SCALE = 3
SkyArmy.LOW, SkyArmy.HIGH = 1900, 7600 -- studs over the ground, from the lowest swarm to the highest: the hives are at 4000 and 6500, and flak reaches to 2500
SkyArmy.FLIGHT = 20 -- dragonflies
local DEEP = 3600 -- studs along the front that the swarms are strewn over
local WEAVE = 170 -- studs a second a flight goes about its swarm's middle
SkyArmy.HOME = 1500 -- studs of its field from the middle to where a side's swarms come in: out by its hives (MegaLayout.posts)
local FIELD, APART = 100000, 12000 -- where the fields are (x), and from one to the next

-- The middle of a front's field.
function SkyArmy.field(front: number): number
	return FIELD + front * APART
end

-- Where x, z of a front's field is on the map, the battle being over cz.
function SkyArmy.shown(front: number, x: number, z: number, cz: number): (number, number)
	return Layout.middle(front, 1) + (x - SkyArmy.field(front)) * SkyArmy.SCALE, cz + z * SkyArmy.SCALE
end

-- How high block `id` flies, the same for everybody.
function SkyArmy.height(id: number): number
	return SkyArmy.LOW + (id * 0.6180339 % 1) * (SkyArmy.HIGH - SkyArmy.LOW)
end

-- Each swarm's way back from the middle of its front's battle, between the middles of its two sides: s.back.
function SkyArmy.reckon(swarms: { [any]: any })
	local sums = {}
	for _, s in swarms do
		local key = math.round(s.x / Layout.FRONT) * 2 + (if s.attacks then 1 else 0)
		local sum = sums[key] or { 0, 0 }
		sum[1], sum[2] = sum[1] + s.z, sum[2] + 1
		sums[key] = sum
	end
	for _, s in swarms do
		local key = math.round(s.x / Layout.FRONT) * 2
		local a, b = sums[key], sums[key + 1]
		s.back = if a and b then math.abs(s.z - (a[1] / a[2] + b[1] / b[2]) / 2) else 0
	end
end

-- Where a swarm's middle is, itself being at x, z: strewn in depth, and over or under the hives rather than through them. y: over the map's ground.
function SkyArmy.middle(s, x: number, z: number): Vector3
	local y = SkyArmy.height(s.id)
	local side = if s.attacks then 1 else -1 -- its hives' way
	local front = math.clamp(math.round(x / Layout.FRONT), -1, 1) * Layout.FRONT
	if math.abs(x - front) < 1700 then
		local past = math.clamp((s.back - 1500) / 700, 0, 1)
		local clear = if s.attacks then math.max(y, 5500) else math.min(y, 4900)
		y += (clear - y) * past
	end
	return Vector3.new(x, y, z + side * ((s.id * 0.3819660 % 1) - 0.35) * DEEP * 0.5)
end
-- Where its i-th flight is about that middle at a time (the server's), and which way it goes round: x, z.
function SkyArmy.weave(s, i: number, now: number): (Vector3, number, number)
	local seed = s.id * 11 + i
	local r = 140 + (seed * 0.7548777 % 1) * 520
	local turn = if seed % 2 == 0 then 1 else -1
	local a = seed * 2.4 + turn * (now % 100000) * WEAVE / r
	return Vector3.new(math.cos(a) * r, ((seed * 0.5698403 % 1) - 0.5) * 700 + math.sin(now % 100000 * 0.7 + seed) * 40, math.sin(a) * r), -math.sin(a) * turn * WEAVE, math.cos(a) * turn * WEAVE
end
function SkyArmy.flight(s, i: number, x: number, z: number, now: number): Vector3
	return SkyArmy.middle(s, x, z) + (SkyArmy.weave(s, i, now))
end

local SIZE = 12
export type Swarm = { id: number, x: number, z: number, facing: number, men: number, kind: number, attacks: boolean, fights: boolean, out: number }
function SkyArmy.pack(list: { Swarm }): buffer
	local buf = buffer.create(#list * SIZE)
	for i, s in list do
		local at = (i - 1) * SIZE
		buffer.writeu16(buf, at, s.id % 65536)
		buffer.writei16(buf, at + 2, math.clamp(math.round(s.x), -32768, 32767))
		buffer.writei16(buf, at + 4, math.clamp(math.round(s.z), -32768, 32767))
		buffer.writeu8(buf, at + 6, math.round(s.facing / (2 * math.pi) * 256) % 256)
		buffer.writeu8(buf, at + 7, math.min(s.men, 255))
		buffer.writeu8(buf, at + 8, s.kind)
		buffer.writeu8(buf, at + 9, (if s.attacks then 1 else 0) + (if s.fights then 2 else 0))
		buffer.writeu16(buf, at + 10, s.out)
	end
	return buf
end
function SkyArmy.unpack(buf: buffer): { Swarm }
	local out = {}
	for at = 0, buffer.len(buf) - SIZE, SIZE do
		local flags = buffer.readu8(buf, at + 9)
		table.insert(out, {
			id = buffer.readu16(buf, at), x = buffer.readi16(buf, at + 2), z = buffer.readi16(buf, at + 4), facing = buffer.readu8(buf, at + 6) / 256 * 2 * math.pi,
			men = buffer.readu8(buf, at + 7), kind = buffer.readu8(buf, at + 8), attacks = flags % 2 == 1, fights = flags >= 2, out = buffer.readu16(buf, at + 10),
		})
	end
	return out
end

return SkyArmy
