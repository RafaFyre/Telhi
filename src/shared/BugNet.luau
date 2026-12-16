-- Wire format for bug snapshots, server Bugs.luau -> client BugView.luau. The server keeps bugs as data and never
-- replicates a bug model; each client draws them itself in render tiers (design doc), so this is all that crosses the
-- network for thousands of bugs.
--
-- Packet (a buffer): u8 full, u16 dead count, u16 dead ids..., then records to the end.
-- full = 1: every live bug is in it, and the client drops any it knows that isn't. Sent to everyone every FULL_EVERY ticks.
-- full = 0: only the bugs near that player's camera (NEAR studs), sent to them on every other tick.
local Config = require(script.Parent.Config)

local BugNet = {}

BugNet.NEAR = 150 -- studs from a player's camera focus that get updates every tick (10 Hz)
BugNet.FULL_EVERY = 5 -- ticks between full snapshots: 2 Hz for everything else
BugNet.RECORD = 11 -- bytes per bug

-- Bug kinds by index, the same list on server and client.
BugNet.kinds = { Config.General, table.unpack(Config.Enemies) }
BugNet.kindOf = {} :: { [string]: number }
for i, s in BugNet.kinds do
	BugNet.kindOf[s.name] = i
end
assert(#BugNet.kinds <= 255, "a record's kind is one byte")

local function quarter(v: number): number
	return math.clamp(math.round(v * 4), -32768, 32767) -- quarter studs, +-8192 studs
end

-- Record: u16 id, u8 kind, u8 owner (BugOwner index of a player, 0 for none; bit 7 = allied), i16 x, i16 z,
-- u8 hp (share of max, 1-255 while alive), u8 attack count (wraps), u8 height off the ground (quarter studs, to 63.75:
-- a knocked-back bug in its arc).
function BugNet.write(buf: buffer, at: number, id: number, kind: number, owner: number, ally: boolean, x: number, z: number, hpShare: number, attacks: number, height: number)
	buffer.writeu16(buf, at, id)
	buffer.writeu8(buf, at + 2, kind)
	buffer.writeu8(buf, at + 3, owner + (if ally then 128 else 0))
	buffer.writei16(buf, at + 4, quarter(x))
	buffer.writei16(buf, at + 6, quarter(z))
	buffer.writeu8(buf, at + 8, math.clamp(math.ceil(hpShare * 255), 1, 255))
	buffer.writeu8(buf, at + 9, attacks % 256)
	buffer.writeu8(buf, at + 10, math.clamp(math.round(height * 4), 0, 255))
end

function BugNet.read(buf: buffer, at: number): (number, number, number, boolean, number, number, number, number, number)
	local o = buffer.readu8(buf, at + 3)
	return buffer.readu16(buf, at),
		buffer.readu8(buf, at + 2),
		o % 128,
		o >= 128,
		buffer.readi16(buf, at + 4) / 4,
		buffer.readi16(buf, at + 6) / 4,
		buffer.readu8(buf, at + 8) / 255,
		buffer.readu8(buf, at + 9),
		buffer.readu8(buf, at + 10) / 4
end

-- Packet header with the dead ids; records go from the returned offset on.
function BugNet.header(full: boolean, dead: { number }, records: number): (buffer, number)
	local at = 3 + 2 * #dead
	local buf = buffer.create(at + records * BugNet.RECORD)
	buffer.writeu8(buf, 0, if full then 1 else 0)
	buffer.writeu16(buf, 1, #dead)
	for i, id in dead do
		buffer.writeu16(buf, 1 + 2 * i, id)
	end
	return buf, at
end

function BugNet.selfTest()
	local dead = { 7, 65535 }
	local buf, at = BugNet.header(true, dead, 1)
	BugNet.write(buf, at, 65000, 3, 25, true, -1500.3, 812.6, 0.5, 300, 3.3)
	assert(buffer.readu8(buf, 0) == 1 and buffer.readu16(buf, 1) == 2 and buffer.readu16(buf, 5) == 65535, "header")
	local id, kind, owner, ally, x, z, hp, attacks, height = BugNet.read(buf, at)
	assert(id == 65000 and kind == 3 and owner == 25 and ally, "record ids")
	assert(math.abs(x + 1500.3) <= 0.125 and math.abs(z - 812.6) <= 0.125, "record position")
	assert(math.abs(hp - 0.5) < 0.01 and attacks == 300 % 256, "record hp and attacks")
	assert(math.abs(height - 3.3) <= 0.125, "record height")
	BugNet.write(buf, at, 1, 1, 0, false, 0, 0, 0.0001, 0, 0)
	assert(select(7, BugNet.read(buf, at)) > 0, "a live bug never reads as 0 hp")
end

return BugNet
