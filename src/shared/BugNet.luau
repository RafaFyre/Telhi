--!native
--!optimize 2
-- Wire format for bug snapshots, server Bugs.luau -> client BugView.luau (docs/band-plan.md section 6). The server keeps
-- bugs as data and never replicates a bug model; each client draws them itself, so this is all that crosses the network.
--
-- Packet (a buffer), one per player per tick, sections in this order, each a u16 count then its records:
--   f64 server time (workspace:GetServerTimeNow), then
--   dead      u16 ids: live bugs gone this tick (killed, or back to numbers in their block)
--   live      LIVE bytes each: bugs stepped one by one (band 2 at 10 Hz, band 3 at about 3 Hz)
--   blocks    BLOCK bytes each: a block's layout, from which clients draw the members they have no live record for
--   moved     SHORT bytes each: a block the client has, when only its position, speed or count changed
--   goneB     u16 ids: blocks gone (emptied, merged into a regiment)
--   volleys   VOLLEY bytes each: "block A shot n shells at block B" (band 4 shooters)
--   regiments REGIMENT bytes each: a whole wing past band 5
--   goneR     u16 ids: regiments gone (split back into blocks, routed off the field)
--   onto      ONTO bytes each: the surface (Surfaces.luau) of a live bug in this packet that isn't on the ground
--   ontoB     ONTO bytes each: the same for a block in this packet (blocks or moved)
--   middle    MIDDLE bytes, none or one: where the player looks, on a map wider than 8,192 studs either way (the mega map). Every x and z in the packet has
--             lost whole turns of 16,384 studs then, and is the one nearest to this. Only what's within FAR studs of it is sent.
-- A bug or block with no onto record is on the ground, where its x, z are world x, z; on any other surface they're
-- its u, v there (docs/mobility-plan.md section 7).
local Config = require(script.Parent.Config)

local BugNet = {}

BugNet.LIVE, BugNet.BLOCK, BugNet.SHORT, BugNet.VOLLEY, BugNet.REGIMENT, BugNet.ONTO = 14, 16, 10, 6, 18, 4
BugNet.FAR = 6000
local MIDDLE, TURN = 4, 16384

-- Bug kinds by index, the same list on server and client.
BugNet.kinds = { Config.General, Config.Generals.ant, Config.Generals.bee, Config.Generals.rodent, Config.Generals.redant, table.unpack(Config.Enemies) }
BugNet.kindOf = {} :: { [string]: number }
BugNet.bears = {} :: { [number]: boolean } -- kinds that carry their team's flag (a general's is his own)
for i, s in BugNet.kinds do
	BugNet.kindOf[s.name] = i
	BugNet.bears[i] = (s.model:find("Banner Bearer") or table.find(s.armor or {}, "War Banner")) ~= nil and not s.flag
end
assert(#BugNet.kinds <= 255, "a record's kind is one byte")

-- A miniboss and his two flagbearers are a block of their own (Bugs.retinue): three abreast, him in the middle, or first once one of them is dead.
BugNet.RETINUE = 3
BugNet.leads = {} :: { [number]: boolean } -- the kinds that have one
for i, s in BugNet.kinds do
	BugNet.leads[i] = s.flank ~= nil
end

-- Block states (u8).
BugNet.STATE = { forming = 0, marching = 1, fighting = 2, routed = 3, holding = 4 }

local wraps = false -- the packet being made has a `middle`
local function quarter(v: number): number
	local q = math.round(v * 4)
	return if wraps then (q + 32768) % 65536 - 32768 else math.clamp(q, -32768, 32767) -- quarter studs, +-8192 studs
end
local function speed(v: number): number
	return math.clamp(math.round(v * 4), -128, 127) -- quarter studs a second, +-32
end

-- A height in a byte: half studs from 8 underground (burrowing) to 20 up, then steps of 2 to 418 (a dragon turtle's ramp).
local function packHeight(h: number): number
	local v = (h + 8) * 2
	return math.clamp(math.round(if v > 56 then 56 + (v - 56) / 4 else v), 0, 255)
end
local function unpackHeight(v: number): number
	return (if v > 56 then 56 + (v - 56) * 4 else v) / 2 - 8
end

-- live: { id, kind, owner (BugOwner index, 0 none), ally, x, z, hp (share of max), attacks, h (height), block (id, 0
-- none), slot (rank in its block) }. Layout: u16 id, u8 kind, u8 owner + 128 if allied, i16 x, i16 z, u8 hp (1-255
-- while alive), u8 attacks (wraps), u8 height (packHeight), u16 block, u8 slot.
local HIGH = 255
local function writeLive(buf: buffer, at: number, r)
	buffer.writeu16(buf, at, r.id)
	buffer.writeu8(buf, at + 2, r.kind)
	buffer.writeu8(buf, at + 3, r.owner + (if r.ally then 128 else 0))
	buffer.writei16(buf, at + 4, quarter(r.x))
	buffer.writei16(buf, at + 6, quarter(r.z))
	buffer.writeu8(buf, at + 8, math.clamp(math.ceil(r.hp * 255), 1, 255))
	buffer.writeu8(buf, at + 9, r.attacks % 256)
	buffer.writeu8(buf, at + 10, packHeight(r.h))
	if r.block == 0 and r.h > 400 then -- in the air battle over the mega map: slot HIGH, and quarter studs in place of the block
		buffer.writeu16(buf, at + 11, math.min(math.round(r.h * 4), 65535))
		buffer.writeu8(buf, at + 13, HIGH)
		return
	end
	buffer.writeu16(buf, at + 11, r.block)
	buffer.writeu8(buf, at + 13, math.clamp(r.slot, 0, HIGH - 1))
end
local function readLive(buf: buffer, at: number)
	local o = buffer.readu8(buf, at + 3)
	local high = buffer.readu8(buf, at + 13) == HIGH
	return {
		id = buffer.readu16(buf, at), kind = buffer.readu8(buf, at + 2), owner = o % 128, ally = o >= 128,
		x = buffer.readi16(buf, at + 4) / 4, z = buffer.readi16(buf, at + 6) / 4, hp = buffer.readu8(buf, at + 8) / 255,
		attacks = buffer.readu8(buf, at + 9), h = if high then buffer.readu16(buf, at + 11) / 4 else unpackHeight(buffer.readu8(buf, at + 10)),
	
		block = if high then 0 else buffer.readu16(buf, at + 11), slot = if high then 0 else buffer.readu8(buf, at + 13),
	}
end

-- block: { id, ally, alive, kind, kind2 (0 none; its flagbearer's if it has one), flag (his slot, 0 none), x, z (front rank's centre), vx, vz, facing (radians, of (fx, fz)
-- as atan2(fx, fz)), state, aloft (it's flying) }. Layout: u16 id, u8 army (128 if allied, + flag), u8 alive, u8 kind, u8 kind2, i16 x, i16 z,
-- i8 vx, i8 vz, u8 facing (256 steps), u8 state (+ 128 if aloft), u16 ms (since the header's time; 0: the record is as of then).
local function writeBlock(buf: buffer, at: number, r)
	buffer.writeu16(buf, at, r.id)
	buffer.writeu8(buf, at + 2, math.clamp(r.flag, 0, 127) + (if r.ally then 128 else 0))
	buffer.writeu8(buf, at + 3, math.clamp(r.alive, 0, 255))
	buffer.writeu8(buf, at + 4, r.kind)
	buffer.writeu8(buf, at + 5, r.kind2)
	buffer.writei16(buf, at + 6, quarter(r.x))
	buffer.writei16(buf, at + 8, quarter(r.z))
	buffer.writei8(buf, at + 10, speed(r.vx))
	buffer.writei8(buf, at + 11, speed(r.vz))
	buffer.writeu8(buf, at + 12, math.round(r.facing / (2 * math.pi) * 256) % 256)
	buffer.writeu8(buf, at + 13, r.state + (if r.aloft then 128 else 0))
	buffer.writeu16(buf, at + 14, 0)
end
local function readBlock(buf: buffer, at: number)
	return {
		id = buffer.readu16(buf, at), ally = buffer.readu8(buf, at + 2) >= 128, flag = buffer.readu8(buf, at + 2) % 128, alive = buffer.readu8(buf, at + 3),
		kind = buffer.readu8(buf, at + 4), kind2 = buffer.readu8(buf, at + 5),
		x = buffer.readi16(buf, at + 6) / 4, z = buffer.readi16(buf, at + 8) / 4,
		vx = buffer.readi8(buf, at + 10) / 4, vz = buffer.readi8(buf, at + 11) / 4,
		facing = buffer.readu8(buf, at + 12) / 256 * 2 * math.pi, state = buffer.readu8(buf, at + 13) % 128, aloft = buffer.readu8(buf, at + 13) >= 128,
		ms = buffer.readu16(buf, at + 14),
	}
end

-- Short block record, for a block the client has whose facing, state and kinds haven't changed (the plan's first
-- extra trim): { id, alive, x, z, vx, vz }. Layout: u16 id, u8 alive, i16 x, i16 z, i8 vx, i8 vz, u8 0.
local function writeShort(buf: buffer, at: number, r)
	buffer.writeu16(buf, at, r.id)
	buffer.writeu8(buf, at + 2, math.clamp(r.alive, 0, 255))
	buffer.writei16(buf, at + 3, quarter(r.x))
	buffer.writei16(buf, at + 5, quarter(r.z))
	buffer.writei8(buf, at + 7, speed(r.vx))
	buffer.writei8(buf, at + 8, speed(r.vz))
	buffer.writeu8(buf, at + 9, 0)
end
local function readShort(buf: buffer, at: number)
	return {
		id = buffer.readu16(buf, at), alive = buffer.readu8(buf, at + 2),
		x = buffer.readi16(buf, at + 3) / 4, z = buffer.readi16(buf, at + 5) / 4,
		vx = buffer.readi8(buf, at + 7) / 4, vz = buffer.readi8(buf, at + 8) / 4,
	}
end

-- volley: { from, at (block ids), shells, kind }. Layout: u16, u16, u8, u8.
local function writeVolley(buf: buffer, at: number, r)
	buffer.writeu16(buf, at, r.from)
	buffer.writeu16(buf, at + 2, r.at)
	buffer.writeu8(buf, at + 4, math.clamp(r.shells, 0, 255))
	buffer.writeu8(buf, at + 5, r.kind)
end
local function readVolley(buf: buffer, at: number)
	return { from = buffer.readu16(buf, at), at = buffer.readu16(buf, at + 2), shells = buffer.readu8(buf, at + 4), kind = buffer.readu8(buf, at + 5) }
end

-- regiment: { id, ally, count, x1, z1, x2, z2 (its front line's ends), vx, vz, state }. Layout: u16 id, u8 army,
-- u24 count, i16 x 4, i8 vx, i8 vz, u8 state, u16 ms.
local function writeRegiment(buf: buffer, at: number, r)
	buffer.writeu16(buf, at, r.id)
	buffer.writeu8(buf, at + 2, if r.ally then 128 else 0)
	local n = math.clamp(r.count, 0, 16777215)
	buffer.writeu16(buf, at + 3, n % 65536)
	buffer.writeu8(buf, at + 5, n // 65536)
	buffer.writei16(buf, at + 6, quarter(r.x1))
	buffer.writei16(buf, at + 8, quarter(r.z1))
	buffer.writei16(buf, at + 10, quarter(r.x2))
	buffer.writei16(buf, at + 12, quarter(r.z2))
	buffer.writei8(buf, at + 14, speed(r.vx))
	buffer.writei8(buf, at + 15, speed(r.vz))
	buffer.writeu8(buf, at + 16, r.state)
	buffer.writeu8(buf, at + 17, 0) -- shortcut: the plan's u16 ms is one byte here (always 0), so the record stays 18
end
local function readRegiment(buf: buffer, at: number)
	return {
		id = buffer.readu16(buf, at), ally = buffer.readu8(buf, at + 2) >= 128,
		count = buffer.readu16(buf, at + 3) + buffer.readu8(buf, at + 5) * 65536,
		x1 = buffer.readi16(buf, at + 6) / 4, z1 = buffer.readi16(buf, at + 8) / 4,
		x2 = buffer.readi16(buf, at + 10) / 4, z2 = buffer.readi16(buf, at + 12) / 4,
		vx = buffer.readi8(buf, at + 14) / 4, vz = buffer.readi8(buf, at + 15) / 4, state = buffer.readu8(buf, at + 16),
	}
end

-- onto: { id, s }. Layout: u16 id (a bug's or a block's), u16 surface.
local function writeOnto(buf: buffer, at: number, r)
	buffer.writeu16(buf, at, r.id)
	buffer.writeu16(buf, at + 2, r.s)
end
local function readOnto(buf: buffer, at: number)
	return { id = buffer.readu16(buf, at), s = buffer.readu16(buf, at + 2) }
end

-- middle: { x, z }, in whole studs, +-32,767.
local function writeMiddle(buf: buffer, at: number, r)
	buffer.writei16(buf, at, math.round(r.x))
	buffer.writei16(buf, at + 2, math.round(r.z))
end
local function readMiddle(buf: buffer, at: number)
	return { x = buffer.readi16(buf, at), z = buffer.readi16(buf, at + 2) }
end

local SECTIONS = {
	{ "dead", 2 }, { "live", BugNet.LIVE, writeLive, readLive }, { "blocks", BugNet.BLOCK, writeBlock, readBlock },
	{ "moved", BugNet.SHORT, writeShort, readShort },
	{ "goneB", 2 }, { "volleys", BugNet.VOLLEY, writeVolley, readVolley },
	{ "regiments", BugNet.REGIMENT, writeRegiment, readRegiment }, { "goneR", 2 },
	{ "onto", BugNet.ONTO, writeOnto, readOnto }, { "ontoB", BugNet.ONTO, writeOnto, readOnto },
	{ "middle", MIDDLE, writeMiddle, readMiddle },
}

-- p: { time, dead, live, blocks, goneB, volleys, regiments, goneR } (lists; missing ones are empty).
-- Within one capture each block ID has one immutable wire representation
-- per section. Compare the entire ordered ID list before copying any bytes.
local function sameBlocks(list, cached, stride)
	if not cached or cached.count ~= #list then return false end
	local source, pos = cached.source, cached.pos
	for _, r in list do
		if r.id ~= buffer.readu16(source, pos) then return false end
		pos += stride
	end
	return true
end

function BugNet.pack(p, captureCache: any?): buffer
	local size = 8
	wraps = p.middle ~= nil and #p.middle > 0
	for _, s in SECTIONS do
		size += 2 + #(p[s[1]] or {}) * s[2]
	end
	local buf = buffer.create(size)
	buffer.writef64(buf, 0, p.time or 0)
	local at = 8
	for _, s in SECTIONS do
		local list = p[s[1]] or {}
		buffer.writeu16(buf, at, #list)
		at += 2
		if captureCache and #list >= 16 and (s[1] == "blocks" or s[1] == "moved") then
			local cached = captureCache[s[1]]
			if sameBlocks(list, cached, s[2]) then
				local bytes = #list * s[2]
				buffer.copy(buf, at, cached.source, cached.pos, bytes)
				at += bytes
				continue
			end
			captureCache[s[1]] = {source = buf, pos = at, count = #list}
		end
		for _, r in list do
			if s[3] then
				s[3](buf, at, r)
			else
				buffer.writeu16(buf, at, r)
			end
			at += s[2]
		end
	end
	return buf
end

-- Packets with nothing in them aren't worth sending.
function BugNet.empty(p): boolean
	for _, s in SECTIONS do
		if p[s[1]] and #p[s[1]] > 0 then
			return false
		end
	end
	return true
end

function BugNet.unpack(buf: buffer)
	local p = { time = buffer.readf64(buf, 0) }
	local at = 8
	for _, s in SECTIONS do
		local n = buffer.readu16(buf, at)
		at += 2
		local list = table.create(n)
		for i = 1, n do
			list[i] = if s[4] then s[4](buf, at) else buffer.readu16(buf, at)
			at += s[2]
		end
		p[s[1]] = list
	end
	local m = p.middle[1]
	for _, list in if m then { p.live, p.blocks, p.moved, p.regiments } else {} do
		for _, r in list do
			for _, k in if r.x1 then { "x1", "x2" } else { "x" } do
				r[k] += TURN * math.round((m.x - r[k]) / TURN)
			end
			for _, k in if r.x1 then { "z1", "z2" } else { "z" } do
				r[k] += TURN * math.round((m.z - r[k]) / TURN)
			end
		end
	end
	return p
end

function BugNet.selfTest()
	for h = -8, 418 do
		assert(math.abs(unpackHeight(packHeight(h)) - h) <= (if h <= 20 then 0.25 else 1), "heights, up to the great dragon turtle's ramps")
	end
	local buf = BugNet.pack({
		time = 1234.5,
		dead = { 7, 65535 },
		live = { { id = 65000, kind = 3, owner = 25, ally = true, x = -1500.3, z = 812.6, hp = 0.5, attacks = 300, h = 3.3, block = 4000, slot = 17 } },
		blocks = { { id = 9, ally = false, alive = 20, kind = 2, kind2 = 0, flag = 10, x = 10, z = -20, vx = 3.5, vz = -40, facing = math.pi, state = 2, aloft = true } },
		volleys = { { from = 9, at = 12, shells = 6, kind = 4 } },
		moved = { { id = 9, alive = 13, x = -4.25, z = 7, vx = -1.5, vz = 0 } },
		regiments = { { id = 3, ally = true, count = 100008, x1 = 0, z1 = 0, x2 = 300, z2 = -5, vx = 0, vz = 2, state = 1 } },
		goneR = { 5 },
		onto = { { id = 65000, s = 9887 } },
	})
	assert(buffer.len(buf) == 8 + 2 * 11 + 2 * 2 + 14 + 16 + 10 + 6 + 18 + 2 + 4, "packet size")
	local o = BugNet.unpack(buf)
	assert(o.onto[1].id == 65000 and o.onto[1].s == 9887 and #o.ontoB == 0, "onto")
	local s = BugNet.unpack(buf).moved[1]
	assert(s.id == 9 and s.alive == 13 and s.x == -4.25 and s.z == 7 and s.vx == -1.5 and s.vz == 0, "short block record")
	local p = BugNet.unpack(buf)
	assert(p.time == 1234.5 and p.dead[2] == 65535 and #p.goneB == 0 and p.goneR[1] == 5, "header and id lists")
	local l = p.live[1]
	assert(l.id == 65000 and l.kind == 3 and l.owner == 25 and l.ally and l.block == 4000 and l.slot == 17, "live ids")
	assert(math.abs(l.x + 1500.3) <= 0.125 and math.abs(l.z - 812.6) <= 0.125, "live position")
	assert(math.abs(l.hp - 0.5) < 0.01 and l.attacks == 300 % 256 and math.abs(l.h - 3.3) <= 0.25, "live hp, attacks, height")
	local b = p.blocks[1]
	assert(b.id == 9 and not b.ally and b.alive == 20 and b.kind == 2 and b.state == 2 and b.aloft and b.flag == 10, "block ids")
	assert(b.x == 10 and b.z == -20 and b.vx == 3.5 and b.vz == -32 and math.abs(b.facing - math.pi) < 0.03, "block motion")
	assert(p.volleys[1].from == 9 and p.volleys[1].at == 12 and p.volleys[1].shells == 6, "volley")
	local r = p.regiments[1]
	assert(r.count == 100008 and r.ally and r.x2 == 300 and r.vz == 2, "regiment")
	local wide = BugNet.unpack(BugNet.pack({ middle = { { x = -20000.4, z = 19000 } }, moved = { { id = 9, alive = 13, x = -25999.25, z = 14000.5, vx = 0, vz = 0 } },
		regiments = { { id = 3, ally = true, count = 9, x1 = -20000, z1 = 24000, x2 = -14100, z2 = 18000, vx = 0, vz = 0, state = 1 } } }))
	assert(wide.moved[1].x == -25999.25 and wide.moved[1].z == 14000.5 and wide.regiments[1].x2 == -14100 and wide.regiments[1].z1 == 24000, "far out on the mega map")
	assert(BugNet.unpack(BugNet.pack({ moved = { { id = 9, alive = 1, x = 9000, z = 0, vx = 0, vz = 0 } } })).moved[1].x == 8191.75, "elsewhere they stop at the edge")
	assert(BugNet.empty({ time = 1 }) and not BugNet.empty({ goneR = { 1 } }), "empty")
end

return BugNet
