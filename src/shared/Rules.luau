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

-- Weight, on one scale (a Flea is 1): mass (how heavy a body is), heft (a melee weapon), shell (a bullet).
-- Knockback: studs a hit throws its target, heft or shell past the target's mass.
Rules.KNOCK = 1.2
function Rules.knockback(heft: number, mass: number): number
	return math.max(0, heft - mass) * Rules.KNOCK
end

-- Of an overlap between two bodies, the share `mine` moves: the other's mass over both, so heavy shoves light.
function Rules.share(mine: number, theirs: number): number
	return theirs / (mine + theirs)
end

-- Seconds a shell stops a body in its tracks: none unless the shell is at least as heavy as the body.
function Rules.stagger(shell: number, mass: number): number
	if shell < mass then
		return 0
	end
	return math.min(1.5, 0.3 + (shell - mass) * 0.08)
end

-- Waves grow with the wave number and with every player past the first.
function Rules.waveSize(wave: number, players: number, w): number
	return math.floor((w.base + w.perWave * (wave - 1)) * (1 + w.perExtraPlayer * math.max(0, players - 1)))
end

-- Band 4 block math (docs/band-plan.md section 4). Melee: damage a second from `front` bugs of a block in contact,
-- each hitting for `damage` (ap) every `cooldown` against armour (light, heavy), times (1 + bonus).
function Rules.blockMelee(front: number, damage: number, ap: number, light: number, heavy: number, cooldown: number, bonus: number): number
	return front * Rules.damage(damage, ap, light, heavy) / cooldown * (1 + bonus)
end

-- Shooters: damage a second from `shooters` in range, `hitShare` of their shots landing.
function Rules.volley(shooters: number, damage: number, cooldown: number, hitShare: number): number
	return shooters * damage * hitShare / cooldown
end

-- Lanchester's square law: A and B bugs fighting, each A taking `a` B's a second (its damage a second over a B's hp),
-- each B taking `b` A's. Who's left after t seconds (never below 0).
function Rules.lanchester(A0: number, B0: number, a: number, b: number, t: number): (number, number)
	if a <= 0 or b <= 0 then -- a side that can't hurt: the other just grinds it down
		return math.max(0, A0 - b * B0 * t), math.max(0, B0 - a * A0 * t)
	end
	local k = math.sqrt(a * b)
	-- The formulas only hold until one side is wiped out: stop the clock there.
	for _, r in { B0 * math.sqrt(b / a) / math.max(A0, 1e-9), A0 * math.sqrt(a / b) / math.max(B0, 1e-9) } do
		if r < 1 then
			t = math.min(t, 0.5 * math.log((1 + r) / (1 - r)) / k) -- atanh(r) / k
		end
	end
	local c, s = math.cosh(k * t), math.sinh(k * t)
	return math.max(0, A0 * c - math.sqrt(b / a) * B0 * s), math.max(0, B0 * c - math.sqrt(a / b) * A0 * s)
end

-- Seconds until one side of a Lanchester fight falls to half or its supplied survivor limit (bisection, 30 steps), at most `cap`.
function Rules.lanchesterHalf(A0: number, B0: number, a: number, b: number, cap: number, stopA: number?, stopB: number?): number
	local function done(t: number): boolean
		local A, B = Rules.lanchester(A0, B0, a, b, t)
		return A <= (stopA or A0 / 2) or B <= (stopB or B0 / 2)
	end
	if not done(cap) then
		return cap
	end
	local lo, hi = 0, cap
	for _ = 1, 30 do
		local mid = (lo + hi) / 2
		if done(mid) then
			hi = mid
		else
			lo = mid
		end
	end
	return hi
end

-- Squared distance to a unit's edge from that to its middle: only the War Turtle's `girth` makes a difference.
function Rules.edge2(d2: number, stats): number
	return if stats.girth then math.max(0, math.sqrt(d2) - stats.girth) ^ 2 else d2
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

-- Speed multiplier under the Ant Captain's Charge: r = { fast, slow, boost, drag } (os.clock() times and
-- fractions), faster by boost until fast, then slower by drag until slow, then back to normal. r nil: no charge.
function Rules.rush(r, now: number): number
	if not r or now >= r.slow then
		return 1
	end
	return if now < r.fast then 1 + r.boost else 1 - r.drag
end

function Rules.selfTest()
	assert(Rules.edge2(400, {}) == 400 and Rules.edge2(400, { girth = 15 }) == 25 and Rules.edge2(9, { girth = 15 }) == 0, "edge")
	assert(Rules.damage(25, 0, 0, 0) == 25, "no armor")
	assert(Rules.damage(6, 0, 4, 0) == 2, "light armor soaks damage")
	assert(Rules.damage(6, 4, 4, 0) == 6, "armor piercing cancels light armor")
	assert(Rules.damage(2, 0, 10, 0) == 1, "minimum 1 damage")
	assert(Rules.damage(20, 0, 0, 3) == 10, "heavy armor halves the hit")
	assert(Rules.damage(20, 3, 0, 3) == 20, "enough armor piercing ignores heavy armor")
	assert(Rules.damage(20, 1, 4, 3) == 8, "both: light first, then heavy halves")

	assert(Rules.knockback(1, 1) == 0 and Rules.knockback(1, 8) == 0, "light weapons don't move equal or heavier bodies")
	assert(math.abs(Rules.knockback(12, 2) - 10 * Rules.KNOCK) < 1e-9, "knockback grows with heft past mass")
	assert(Rules.share(1, 1) == 0.5, "equal masses split an overlap")
	assert(Rules.share(8, 1) < 0.2 and Rules.share(1, 8) > 0.8, "heavy shoves light")
	assert(Rules.stagger(1, 8) == 0 and Rules.stagger(8, 8) == 0.3 and Rules.stagger(100, 1) == 1.5, "stagger")

	local w = { base = 6, perWave = 3, perExtraPlayer = 0.5 }
	assert(Rules.waveSize(1, 1, w) == 6, "first wave, solo")
	assert(Rules.waveSize(3, 3, w) == 24, "wave 3 with 3 players: 12 * 2")

	local list = { { name = "a", minWave = 1, weight = 1 }, { name = "b", minWave = 5, weight = 99 } }
	assert(Rules.pick(list, 1, 0.99).name == "a", "locked types never picked")
	assert(Rules.pick(list, 5, 0.5).name == "b", "weights respected")
	assert(Rules.pick(list, 5, 0).name == "a", "low roll picks first")
	local rising = { { name = "a", minWave = 1, weight = 10 }, { name = "b", minWave = 1, weight = 1, rise = 10 } }
	assert(Rules.pick(rising, 1, 0.5).name == "a" and Rules.pick(rising, 3, 0.5).name == "b", "elites rise each wave")
	local r = { fast = 10, slow = 25, boost = 0.5, drag = 0.5 }
	assert(Rules.rush(nil, 0) == 1 and Rules.rush(r, 5) == 1.5 and Rules.rush(r, 20) == 0.5 and Rules.rush(r, 25) == 1, "charge: fast, slow, done")
	local war = { attackers = 6000, attackersPerWave = 2000 }
	assert(Rules.attackers(1, war) == 6000 and Rules.attackers(2, war) == 8000, "army resupplies each wave")

	assert(Rules.blockMelee(10, 4, 0, 0, 0, 1, 0) == 40 and Rules.blockMelee(10, 4, 0, 0, 0, 2, 0.5) == 30, "block melee")
	assert(math.abs(Rules.volley(10, 5, 1, 0.6) - 30) < 1e-9, "block volley")
	-- Even sides halve together after ln 2 / k; the bigger side wins by the square law.
	local t = Rules.lanchesterHalf(20, 20, 0.1, 0.1, 1000)
	assert(math.abs(t - math.log(2) / 0.1) < 0.01, "lanchester: even sides halve at ln 2 / k")
	local A, B = Rules.lanchester(20, 10, 0.1, 0.1, 1000)
	assert(B < 1e-6 and math.abs(A - math.sqrt(300)) < 0.01, "lanchester: square law survivors")
	assert(Rules.lanchesterHalf(20, 20, 0, 0, 50) == 50, "lanchester: no damage, no end")
end

return Rules
