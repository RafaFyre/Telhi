-- Revelation's war council (docs/revelation-plan.md sections 3 and 5): the tactic cards, the roles, and how a side settles on a card.
-- Rules only: server/Revelation.luau runs it and client/WarRoom.luau draws it.
local Council = {}

Council.TIME = 120 -- seconds to vote, talk and change equipment before each assault
Council.ASSAULT = 600
Council.ASSAULTS = 5
Council.OVER = 12 -- seconds the result shows before everyone goes home
Council.IDLE = 30 -- a general who hasn't finished discarding by then has it done at random
Council.KEEP = 6 -- cards left for the vote

-- A split of the assault's 1,000,000 soldiers over the left, middle and right fronts, in thousands. The rest is the reserve.
Council.CARDS = {
	{ name = "Even Line", split = { 300, 300, 300 } },
	{ name = "Push Left", split = { 500, 200, 200 } },
	{ name = "Push Middle", split = { 200, 500, 200 } },
	{ name = "Push Right", split = { 200, 200, 500 } },
	{ name = "Left Fist", split = { 400, 400, 100 } },
	{ name = "Right Fist", split = { 100, 400, 400 } },
	{ name = "Pincer", split = { 400, 100, 400 } },
	{ name = "All In Left", split = { 700, 100, 100 } },
	{ name = "All In Middle", split = { 100, 700, 100 } },
	{ name = "All In Right", split = { 100, 100, 700 } },
	{ name = "Hold Back", split = { 200, 200, 200 } },
	{ name = "Everything", split = { 400, 300, 300 } },
}
function Council.reserve(card): number
	return 1000 - card.split[1] - card.split[2] - card.split[3]
end

-- aboard: it starts in the hold of one of its side's landed hiveliners, not on the ground of a front.
-- shortcut: all six fight on foot until there are craft to fly (build order steps 7 and 9).
Council.ROLES = {
	{ id = "ground", name = "Ground Hero", job = "Fights the land battle on the front you pick." },
	{ id = "captain", name = "Captain", job = "Drives an airship, the hiveliner being the biggest.", aboard = true },
	{ id = "fighter", name = "Fighter", job = "Dogfights for the sky and clears the way for boarders.", aboard = true },
	{ id = "boarder", name = "Boarder", job = "Lands on a hive, plants the bomb at its helium tank and sets it off.", aboard = true },
	{ id = "defender", name = "Hive Defender", job = "Holds your own hive against boarders.", aboard = true },
	{ id = "lander", name = "Dropship Lander", job = "Picks up allies who call for a dropship.", aboard = true },
}
Council.roleById = {}
for _, r in Council.ROLES do
	Council.roleById[r.id] = r
end

-- One side's council: out (card -> discarded), left (how many aren't) and votes (voter -> card).
function Council.new()
	return { out = {}, left = #Council.CARDS, votes = {} }
end

-- The wing generals, under the Supreme General: one to a front. Whoever volunteers first has the seat; the Supreme General may put someone
-- else in a taken one SWAPS times a match. A side's wings are { [front] = holder, swaps = how many are left }.
Council.WINGS = { "Left Wing General", "Centre General", "Right Wing General" }
Council.SWAPS = 2
function Council.wings()
	return { swaps = Council.SWAPS }
end
function Council.wingOf(wings, who: any): number?
	for front = 1, 3 do
		if wings[front] == who then
			return front
		end
	end
	return nil
end
-- Takes an empty seat (giving up any other), or gives up your own. Each returns whether it changed anything.
function Council.volunteer(wings, who: any, general: any, front: any): boolean
	if not (front == 1 or front == 2 or front == 3) or who == general or (wings[front] and wings[front] ~= who) then
		return false
	end
	local had = Council.wingOf(wings, who)
	if had then
		wings[had] = nil
	end
	wings[front] = if had == front then nil else who
	return true
end
function Council.replace(wings, by: any, general: any, front: any, who: any): boolean
	if by ~= general or who == nil or who == general or wings.swaps < 1 or not (front == 1 or front == 2 or front == 3) or not wings[front] or wings[front] == who then
		return false
	end
	local had = Council.wingOf(wings, who)
	if had then
		wings[had] = nil
	end
	wings[front] = who
	wings.swaps -= 1
	return true
end
-- Which wing's orders are his to give: 1 to 3, 0 for every one, or nil.
function Council.commands(wings, who: any, general: any): number?
	return if who == general then 0 else Council.wingOf(wings, who)
end

local function card(i: any): boolean -- from a client: anything at all
	return typeof(i) == "number" and Council.CARDS[i] ~= nil
end

-- Each returns whether it changed anything.
function Council.discard(c, i: any): boolean
	if not card(i) or c.out[i] or c.left <= Council.KEEP then
		return false
	end
	c.out[i] = true
	c.left -= 1
	return true
end

function Council.voting(c): boolean
	return c.left <= Council.KEEP
end

function Council.vote(c, who: any, i: any): boolean
	if not card(i) or c.out[i] or not Council.voting(c) or c.votes[who] == i then
		return false
	end
	c.votes[who] = i
	return true
end

function Council.tally(c): { number }
	local n = table.create(#Council.CARDS, 0)
	for _, i in c.votes do
		n[i] += 1
	end
	return n
end

-- random: 0 up to 1. Discards for a general who is idle.
function Council.finish(c, random: () -> number)
	while not Council.voting(c) do
		Council.discard(c, math.floor(random() * #Council.CARDS) + 1)
	end
end

-- The card with the most votes. The general breaks a tie; if they voted for none of the tied cards, chance does.
function Council.decide(c, general: any, random: () -> number): number
	Council.finish(c, random)
	local tally, best, tied = Council.tally(c), 0, {}
	for i, n in tally do
		if not c.out[i] then
			if n > best then
				best, tied = n, {}
			end
			if n == best then
				table.insert(tied, i)
			end
		end
	end
	local own = general ~= nil and c.votes[general]
	return if own and table.find(tied, own) then own else tied[math.floor(random() * #tied) + 1]
end

-- The Supreme General: the highest ranked player who wasn't one in their last match; if they all were, the highest ranked.
-- xp: their battle experience, which rank is read off.
function Council.general(who: { any }, xp: (any) -> number, was: { [any]: boolean }): any
	local best, from = nil, nil
	for _, p in who do
		local key = (if was[p] then 0 else 1e12) + xp(p)
		if not from or key > from then
			best, from = p, key
		end
	end
	return best
end

-- The war rooms (Config.WarRoom), in studs, inside: x, y, z; ring: how wide the creeps' walkway round the lobby is; how high the walkway,
-- the lobby (deck) and the general's platform stand; lanes: where the creeps run, out from the walkway's middle; door: how wide their doors
-- are, and doors, how many a corner has (1: in the end walls; 2: in the side walls too). The capital's end is -z.
Council.ROOMS = {
	lowered = { x = 168, y = 52, z = 160, ring = 22, walk = 8, deck = 0, platform = 14, lanes = { -3.5, 3.5 }, door = 14, doors = 1 },
	raised = { x = 212, y = 60, z = 204, ring = 44, walk = 0, deck = 8, platform = 16, lanes = { -9, -3, 3, 9 }, door = 28, doors = 2 },
}
Council.HIDE = 28 -- studs a creep goes on along the passage behind the wall, out of sight
Council.TABLE = { z = 10, x = 63, y = 55 } -- the map table's middle, and its rim
-- The officers thinking over the map: { unit, x, z, yaw, the height of what they stand on, hand on chin }. (Red Ants for the defenders.)
Council.OFFICERS = {
	{ "Ant Major", -15, -21, math.pi, 0, true }, { "Ant Warrior", 13, -20, math.pi, 0, false },
	{ "Roach Warrior", 34.5, 0, math.pi / 2, 0, true }, { "Flea", 33.5, 24, math.pi / 2, 1.6, false },
	{ "Ant Engineer", 9, 40, 0, 0, true }, { "Sword Flea", -17, 39.5, 0, 1.6, true },
	{ "Ant Gunner", -34, 21, -math.pi / 2, 0, false }, { "Flea Shielder", -33.5, -5, -math.pi / 2, 1.6, true },
}
local TURN = 8 -- the radius a creep turns its corners with
function Council.passage(room): number -- how far back the passage behind a door reaches, from the wall's face
	return 2 + TURN + room.lanes[#room.lanes] - room.lanes[1] + 5
end
local CORNERS = { { 1, -1 }, { -1, -1 }, { -1, 1 }, { 1, 1 } }
-- A creep's way through a room, over and over: in by corner `from`'s door, along `sides` walls, and out by that corner's door. wallIn, wallOut:
-- 1, the door in the end wall, or 2, in the side wall. Odd lanes run one way round and even ones the other. All of a lane share its lap,
-- and are out of sight for what they skip of it, so those a way apart on it stay so.
function Council.way(room, lane: number, from: number, sides: number, wallIn: number, wallOut: number)
	local o, round = room.lanes[lane], if lane % 2 == 1 then 1 else -1
	local hx, hz = (room.x - room.ring) / 2 + o, (room.z - room.ring) / 2 + o
	local behind = 2 + TURN + o - room.lanes[1] -- how far out from the wall's face: they turn once they're through it
	local function corner(i: number)
		return CORNERS[(i - 1) % 4 + 1]
	end
	local function passage(i: number, wall: number): (Vector2, Vector2) -- where it turns behind the door, and where it ends
		local c = corner(i)
		if wall == 1 then
			local z = c[2] * (room.z / 2 + behind)
			return Vector2.new(c[1] * hx, z), Vector2.new(c[1] * (hx - Council.HIDE), z)
		end
		local x = c[1] * (room.x / 2 + behind)
		return Vector2.new(x, c[2] * hz), Vector2.new(x, c[2] * (hz - Council.HIDE))
	end
	local first, start = passage(from, wallIn)
	local points = { start, first }
	for k = 0, sides do
		local c = corner(from + round * k)
		table.insert(points, Vector2.new(c[1] * hx, c[2] * hz))
	end
	local last, stop = passage(from + round * sides, wallOut)
	table.insert(points, last)
	table.insert(points, stop)

	local pieces, length, at = {}, 0, start -- { from where, heading, what it turns to (nil: straight on), length }
	for i = 2, #points do
		local ahead = (points[i] - points[i - 1]).Unit
		local after = if points[i + 1] then (points[i + 1] - points[i]).Unit else ahead
		local turns = ahead:Dot(after) < 0.5
		local to = if turns then points[i] - ahead * TURN else points[i]
		table.insert(pieces, { at = at, ahead = ahead, long = (to - at).Magnitude })
		at = to
		if turns then
			table.insert(pieces, { at = at, ahead = ahead, after = after, long = math.pi / 2 * TURN })
			at = points[i] + after * TURN
		end
	end
	for _, p in pieces do
		length += p.long
	end
	-- how far round the lane its first corner is, less the way to it from behind the wall
	local begin, i = -(first - start).Magnitude - (points[3] - first).Magnitude, 1
	while corner(i) ~= corner(from) do
		begin += if corner(i)[2] == corner(i + round)[2] then 2 * hx else 2 * hz
		i += round
	end
	return { pieces = pieces, length = length, lap = 4 * (hx + hz), begin = begin }
end
-- Where it is with the lane's clock at `s` studs: x and z from the room's middle, and its yaw (it faces -z at 0).
function Council.on(way, s: number): (number, number, number)
	s = math.min((s - way.begin) % way.lap, way.length)
	local p
	for i, piece in way.pieces do
		p = piece
		if s <= p.long or i == #way.pieces then
			break
		end
		s -= p.long
	end
	local at, ahead = p.at + p.ahead * s, p.ahead
	if p.after then
		local b = s / TURN
		at = p.at + p.after * TURN * (1 - math.cos(b)) + p.ahead * TURN * math.sin(b)
		ahead = p.ahead * math.cos(b) + p.after * math.sin(b)
	end
	return at.X, at.Y, math.atan2(-ahead.X, -ahead.Y)
end

function Council.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

return Council
