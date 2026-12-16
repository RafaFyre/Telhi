-- Pure game rules, kept apart from Roblox objects so they can be self-checked.
local Rules = {}

-- BH2-style armor, two kinds:
-- light armor soaks damage point for point, and armor piercing cancels it point for point;
-- heavy armor halves the hit unless the attacker's armor piercing is at least as high. Every hit does at least 1.
function Rules.damage(damage: number, ap: number, light: number, heavy: number): number
	local d = damage - math.max(0, light - ap)
	if heavy > ap then
		d *= 0.5
	end
	return math.max(1, math.floor(d))
end

-- Waves grow with the wave number and with every player past the first.
function Rules.waveSize(wave: number, players: number, w): number
	return math.floor((w.base + w.perWave * (wave - 1)) * (1 + w.perExtraPlayer * math.max(0, players - 1)))
end

-- Onslaught: the attacking army for wave w (Config.War).
function Rules.attackers(wave: number, war): number
	return war.attackers + war.attackersPerWave * (wave - 1)
end

-- An enemy type's weight on this wave: its base weight, plus `rise` per wave since it unlocked.
local function weight(e, wave: number): number
	return e.weight + (e.rise or 0) * (wave - e.minWave)
end

-- Weighted pick among enemy types unlocked by this wave. roll is in [0, 1).
function Rules.pick(enemies, wave: number, roll: number)
	local total = 0
	for _, e in enemies do
		if e.minWave <= wave then
			total += weight(e, wave)
		end
	end
	local x = roll * total
	local last
	for _, e in enemies do
		if e.minWave <= wave then
			last = e
			x -= weight(e, wave)
			if x < 0 then
				return e
			end
		end
	end
	return last
end

function Rules.selfTest()
	assert(Rules.damage(25, 0, 0, 0) == 25, "no armor")
	assert(Rules.damage(6, 0, 4, 0) == 2, "light armor soaks damage")
	assert(Rules.damage(6, 4, 4, 0) == 6, "armor piercing cancels light armor")
	assert(Rules.damage(2, 0, 10, 0) == 1, "minimum 1 damage")
	assert(Rules.damage(20, 0, 0, 3) == 10, "heavy armor halves the hit")
	assert(Rules.damage(20, 3, 0, 3) == 20, "enough armor piercing ignores heavy armor")
	assert(Rules.damage(20, 1, 4, 3) == 8, "both: light first, then heavy halves")

	local w = { base = 6, perWave = 3, perExtraPlayer = 0.5 }
	assert(Rules.waveSize(1, 1, w) == 6, "first wave, solo")
	assert(Rules.waveSize(3, 3, w) == 24, "wave 3 with 3 players: 12 * 2")

	local list = { { name = "a", minWave = 1, weight = 1 }, { name = "b", minWave = 5, weight = 99 } }
	assert(Rules.pick(list, 1, 0.99).name == "a", "locked types never picked")
	assert(Rules.pick(list, 5, 0.5).name == "b", "weights respected")
	assert(Rules.pick(list, 5, 0).name == "a", "low roll picks first")
	local rising = { { name = "a", minWave = 1, weight = 10 }, { name = "b", minWave = 1, weight = 1, rise = 10 } }
	assert(Rules.pick(rising, 1, 0.5).name == "a" and Rules.pick(rising, 3, 0.5).name == "b", "elites rise each wave")
	local war = { attackers = 6000, attackersPerWave = 2000 }
	assert(Rules.attackers(1, war) == 6000 and Rules.attackers(2, war) == 8000, "army resupplies each wave")
end

return Rules
