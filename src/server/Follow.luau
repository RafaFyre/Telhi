-- The formation a hero's creeps keep while they follow it. It holds its ground while the hero is within `range` of the
-- hero's place in it (the middle of its front line, of the whole, or of its back line) and is drawn after the hero past
-- that, so turning on the spot moves no one. Its front wheels toward where it's drawn, a little a stud, so a few
-- steps back from a fight don't turn it round.
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local SP = Config.Platoon.spacing
local Follow = {}

Follow.places = { front = 0, middle = 0.5, back = 1 } -- how far back in it the hero stands (Strategic View picks)
local TURN = math.rad(2) -- its front turns at most this much per stud it's drawn

type Formation = { owner: any, list: { any }, x: number, z: number, fx: number, fz: number, files: number, front: number }
local formations = setmetatable({}, { __mode = "k" }) :: { [any]: Formation }

-- Whether b has nothing to do but follow its owner.
function Follow.follows(b): boolean
	return b.hp > 0 and not (b.block or b.post or b.rally or b.march or b.running or b.retreat)
end

-- Once a tick, before its creeps' spots are asked for: the hero is at (x, z), looking (lx, lz). files: how many across, or
-- 0 for as many as suits their number.
function Follow.step(owner, x: number, z: number, lx: number, lz: number, range: number, place: string?, files: number): Formation
	local g = formations[owner]
	if not g then
		local l = math.sqrt(lx * lx + lz * lz)
		g = { owner = owner, list = {}, x = x, z = z, fx = if l > 0.01 then lx / l else 0, fz = if l > 0.01 then lz / l else -1, files = 1, front = 0 }
		formations[owner] = g
	end
	local list = g.list
	for i = #list, 1, -1 do -- the last steps up into a gap
		if list[i].owner ~= owner or not Follow.follows(list[i]) then
			list[i].file = nil
			local last = table.remove(list) :: any
			if i <= #list then
				list[i], last.file = last, i
			end
		end
	end
	local dx, dz = x - g.x, z - g.z
	local d = math.sqrt(dx * dx + dz * dz)
	if d > range then
		local drawn = d - range
		g.x += dx / d * drawn
		g.z += dz / d * drawn
		local at = math.atan2(g.fz, g.fx)
		local off = (math.atan2(dz, dx) - at + math.pi) % (2 * math.pi) - math.pi
		at += math.clamp(off, -TURN * drawn, TURN * drawn)
		g.fx, g.fz = math.cos(at), math.sin(at)
	end
	g.files = if files > 0 then files elseif #list > 100 then 40 else 10
	g.front = (Follow.places[place or "front"] or 0) * math.max(0, math.ceil(#list / g.files) - 1) * SP
	return g
end

-- The formation of owner's creeps, drawn on to where its hero (root) is now, as a player set it in Strategic View. AI heroes
-- lead from the front.
function Follow.lead(owner, root): Formation
	local plr = if typeof(owner) == "Instance" then owner else nil
	local p, look = root.Position, root.CFrame.LookVector
	return Follow.step(owner, p.X, p.Z, look.X, look.Z, Config.Creep.follow, plr and plr:GetAttribute("FollowPlace"), plr and plr:GetAttribute("FollowFiles") or 0)
end

-- Where b stands in it: x, z. A spot within `room` of the hero (hx, hz) is moved out to that, so no one shoves the hero.
function Follow.spot(g: Formation, b, hx: number, hz: number, room: number): (number, number)
	local i = b.file
	if not i or g.list[i] ~= b then
		i = #g.list + 1
		g.list[i], b.file = b, i
	end
	local right = ((i - 1) % g.files - (g.files - 1) / 2) * SP
	local ahead = g.front - (i - 1) // g.files * SP
	local x, z = g.x + g.fx * ahead - g.fz * right, g.z + g.fz * ahead + g.fx * right
	local dx, dz = x - hx, z - hz
	local d2 = dx * dx + dz * dz
	if d2 >= room * room then
		return x, z
	elseif d2 < 0.0001 then
		return hx - g.fx * room, hz - g.fz * room
	end
	local d = math.sqrt(d2)
	return hx + dx / d * room, hz + dz / d * room
end

do -- self-check
	local me, bugs = {}, {}
	for i = 1, 30 do
		bugs[i] = { owner = me, hp = 1 }
	end
	local function lay(x, z, place)
		local g = Follow.step(me, x, z, 0, -1, 12, place, 10)
		for _, b in bugs do
			if Follow.follows(b) then
				b.x, b.z = Follow.spot(g, b, 1000, 1000, 3)
			end
		end
		return g
	end
	local near = function(a, b) return math.abs(a - b) < 1e-3 end
	lay(0, 0)
	assert(near(bugs[1].z, 0) and near(bugs[30].z, 2 * SP) and near(bugs[1].x, -4.5 * SP), "Follow: the front line is at the hero, the rest behind")
	lay(0, -10)
	assert(near(bugs[1].z, 0), "Follow: it holds while the hero is in range")
	lay(0, -30)
	assert(near(bugs[1].z, -18), "Follow: drawn after the hero, its front line in range")
	local g = lay(0, 0)
	assert(near(g.z, -12) and g.fz < -0.9, "Follow: a few steps back don't turn it round")
	formations[me] = nil
	lay(0, 0)
	lay(0, 0, "back")
	assert(near(bugs[30].z, 0) and near(bugs[1].z, -2 * SP), "Follow: the hero at the back line")
	lay(0, 0, "middle")
	assert(near(bugs[1].z, -SP) and near(bugs[30].z, SP), "Follow: the hero in the middle")
	bugs[1].hp = 0
	lay(0, 0)
	assert(bugs[30].file == 1 and #g.list == 30 and #formations[me].list == 29, "Follow: the last steps up into a gap")
	local x, z = Follow.spot(formations[me], bugs[30], bugs[30].x, bugs[30].z + 1, 3)
	assert(near(x, bugs[30].x) and near(z, bugs[30].z - 2), "Follow: room for the hero")
	formations[me] = nil
end

return Follow
