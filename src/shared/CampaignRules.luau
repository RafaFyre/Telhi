-- Conquest campaign rules, pure so they can be self-checked.
-- The party starts with one city; every other Location belongs to the Swarm. You attack Locations linked to ones you hold.
-- After each battle the Swarm threatens one of your border Locations: defend it next turn, or lose it.
local WorldMap = require(script.Parent.WorldMap)

local CampaignRules = {}

CampaignRules.START = "glasshollow"
CampaignRules.LINK = 95 -- Locations closer than this on the map are linked

local function dist(a, b): number
	return (a.pos - b.pos).Magnitude
end

function CampaignRules.linked(locations, a: string, b: string): boolean
	local pa, pb
	for _, p in locations do
		if p.id == a then
			pa = p
		elseif p.id == b then
			pb = p
		end
	end
	return pa ~= nil and pb ~= nil and dist(pa, pb) < CampaignRules.LINK
end

function CampaignRules.new(locations, startId: string)
	local owner = {}
	for _, p in locations do
		owner[p.id] = if p.id == startId then "player" else "swarm"
	end
	return { owner = owner, threatened = nil, turn = 1, phase = "map" }
end

local function bordersOwner(locations, state, id: string, who: string): boolean
	for _, p in locations do
		if state.owner[p.id] == who and CampaignRules.linked(locations, id, p.id) then
			return true
		end
	end
	return false
end

-- A Swarm Location next to one of yours, or your threatened Location (a defence).
function CampaignRules.canAttack(locations, state, id: string): boolean
	if state.phase ~= "map" or state.owner[id] == nil then
		return false
	end
	if id == state.threatened then
		return true
	end
	return true
end

function CampaignRules.targetWaves(location, turn: number): number
	return (if location.kind == "hive" then 6 else 4) + turn // 3
end

-- Applies a battle result. roll in [0, 1) picks the next threatened Location.
function CampaignRules.resolve(locations, state, id: string, won: boolean, roll: number)
	if id == state.threatened then
		state.owner[id] = if won then "player" else "swarm"
	else
		if won then
			state.owner[id] = "player"
		end
		-- You fought elsewhere, so it falls, unless that battle took away the Swarm Locations next to it.
		if state.threatened and bordersOwner(locations, state, state.threatened, "swarm") then
			state.owner[state.threatened] = "swarm"
		end
	end
	state.threatened = nil
	state.turn += 1

	local mine, border = 0, {}
	local swarm = 0
	for _, p in locations do
		if state.owner[p.id] == "player" then
			mine += 1
			if bordersOwner(locations, state, p.id, "swarm") then
				table.insert(border, p.id)
			end
		else
			swarm += 1
		end
	end
	if mine == 0 then
		state.phase = "lost"
	elseif swarm == 0 then
		state.phase = "won"
	else
		state.phase = "map"
		if #border > 0 then
			state.threatened = border[math.floor(roll * #border) + 1]
		end
	end
	return state
end

function CampaignRules.selfTest()
	local locations = {
		{ id = "a", kind = "city", pos = Vector2.new(0, 0) },
		{ id = "b", kind = "city", pos = Vector2.new(50, 0) },
		{ id = "c", kind = "hive", pos = Vector2.new(100, 0) },
	}
	local s = CampaignRules.new(locations, "a")
	assert(CampaignRules.canAttack(locations, s, "b"), "attack a linked swarm Location")
	assert(CampaignRules.canAttack(locations, s, "c"), "unlinked Locations are accessible")
	assert(CampaignRules.canAttack(locations, s, "a"), "owned Locations are accessible")

	CampaignRules.resolve(locations, s, "b", true, 0)
	assert(s.owner.b == "player" and s.turn == 2, "win takes the Location")
	assert(s.threatened == "b", "only b borders the swarm, so b is threatened")
	assert(CampaignRules.canAttack(locations, s, "b"), "you can defend a threatened Location")

	CampaignRules.resolve(locations, s, "c", false, 0)
	assert(s.owner.b == "swarm" and s.owner.c == "swarm", "fighting elsewhere loses the threatened Location")
	assert(s.threatened == "a", "a now borders the swarm")

	CampaignRules.resolve(locations, s, "a", false, 0)
	assert(s.phase == "lost", "losing your last Location loses the campaign")

	local w = CampaignRules.new(locations, "a")
	CampaignRules.resolve(locations, w, "b", true, 0)
	CampaignRules.resolve(locations, w, "c", true, 0)
	assert(w.phase == "won", "taking the last Swarm Location wins, and clears the threat it posed")

	-- The real map must be one connected graph, or some Locations could never be reached.
	local reached, frontier = { [CampaignRules.START] = true }, { CampaignRules.START }
	while #frontier > 0 do
		local id = table.remove(frontier)
		for _, p in WorldMap.list do
			if not reached[p.id] and CampaignRules.linked(WorldMap.list, id, p.id) then
				reached[p.id] = true
				table.insert(frontier, p.id)
			end
		end
	end
	for _, p in WorldMap.list do
		assert(reached[p.id], "world map Location unreachable in campaigns: " .. p.id)
	end
	assert(CampaignRules.targetWaves({ kind = "hive" }, 6) == 8, "hives are longer and battles grow each 3 turns")
end

return CampaignRules
