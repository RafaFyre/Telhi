-- How the server tells of the dead (server Fx.luau to client FxView): SIZE bytes a body, one after another.
local BodyNet = {}

local SIZE = 20
BodyNet.SIZE = SIZE
local GORE = { [""] = 0, cleave = 1, smash = 2 }
local HOW = { [0] = "", "cleave", "smash" }
local TURN = 65535 / (2 * math.pi)

-- way: which way the blow went, flat and a stud long, or zero. born: how high the pile was (to a thousandth of a stud).
function BodyNet.write(b: buffer, i: number, pos: Vector3, id: number, kind: number, ally: boolean, gore: string, way: Vector3, finished: boolean, born: number)
	local at = i * SIZE
	buffer.writef32(b, at, pos.X)
	buffer.writef32(b, at + 4, pos.Y)
	buffer.writef32(b, at + 8, pos.Z)
	buffer.writeu16(b, at + 12, id) -- (ids are 16 bits: Bugs.claimId)
	buffer.writeu8(b, at + 14, kind)
	local blown = way.X ~= 0 or way.Z ~= 0
	buffer.writeu8(b, at + 15, (if ally then 1 else 0) + (if finished then 2 else 0) + (if blown then 4 else 0) + GORE[gore] * 8)
	buffer.writeu16(b, at + 16, if blown then math.round(math.atan2(way.X, way.Z) % (2 * math.pi) * TURN) else 0)
	buffer.writeu16(b, at + 18, math.clamp(math.round(born * 1000), 0, 65535))
end

function BodyNet.read(b: buffer, i: number): (Vector3, number, number, boolean, string, Vector3, boolean, number)
	local at = i * SIZE
	local flags, turn = buffer.readu8(b, at + 15), buffer.readu16(b, at + 16) / TURN
	return Vector3.new(buffer.readf32(b, at), buffer.readf32(b, at + 4), buffer.readf32(b, at + 8)), buffer.readu16(b, at + 12), buffer.readu8(b, at + 14),
		flags % 2 == 1, HOW[flags // 8], if flags // 4 % 2 == 1 then Vector3.new(math.sin(turn), 0, math.cos(turn)) else Vector3.zero, flags // 2 % 2 == 1,
		buffer.readu16(b, at + 18) / 1000
end

return BodyNet
