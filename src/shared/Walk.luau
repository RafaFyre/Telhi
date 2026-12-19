-- A keyed walk cycle (Mereum's, hero.walk), in place of BugAnim's sine walk: upright and unhurried, read frame by frame
-- off the "Good Posture" walk in Sounds/100 Ways to Walk.mp4 (1:29.5 to 1:33, 29.5 frames a cycle).
-- Each row is { phase, ... } with phase 0..1 through the cycle and angles in degrees; BugAnim poses the limbs by them.
local Walk = {}

-- phase (0: this foot's heel strikes), thigh (+ forward), knee (+ folded), foot (its own tilt to the ground, + toes up)
Walk.leg = {
	{ 0.00, 20, 4, 15 }, { 0.05, 20, 9, 6 }, { 0.12, 16, 12, 0 }, { 0.22, 7, 8, 0 }, { 0.34, -3, 5, 0 }, { 0.44, -10, 4, -4 },
	{ 0.51, -12, 10, -15 }, { 0.58, -9, 22, -32 }, { 0.64, 0, 34, -48 }, { 0.71, 8, 44, -45 }, { 0.78, 13, 34, -22 }, { 0.88, 19, 7, 8 },
}
-- phase (0: the arm is furthest forward, as the opposite heel strikes), shoulder (+ forward), elbow (+ folded)
Walk.arm = {
	{ 0.00, 22, 45 }, { 0.07, 20, 43 }, { 0.14, 10, 45 }, { 0.20, 3, 38 }, { 0.27, -2, 22 }, { 0.37, -10, 8 },
	{ 0.47, -21, 8 }, { 0.54, -21, 8 }, { 0.61, -15, 8 }, { 0.71, -4, 10 }, { 0.83, 6, 18 }, { 0.93, 19, 36 },
}

-- Column `k` of `rows` (2 is the first angle) at `phase`, any number, in radians: a smooth curve through the rows.
function Walk.at(rows: { { number } }, k: number, phase: number): number
	local n = #rows
	local p = phase % 1
	local i = n
	while rows[i][1] > p do
		i -= 1
	end
	local function row(j: number): (number, number) -- a row's phase and angle, carrying on past either end of the cycle
		local w = (j - 1) // n
		local r = rows[j - w * n]
		return r[1] + w, r[k]
	end
	local p0, a0 = row(i - 1)
	local p1, a1 = row(i)
	local p2, a2 = row(i + 1)
	local p3, a3 = row(i + 2)
	local d = p2 - p1
	local m1, m2 = (a2 - a0) / (p2 - p0) * d, (a3 - a1) / (p3 - p1) * d
	local u = (p - p1) / d
	return math.rad(a1 + u * (m1 + u * (3 * (a2 - a1) - 2 * m1 - m2 + u * (m1 + m2 - 2 * (a2 - a1)))))
end

do -- self-check: it passes through its rows, repeats, and has no jump where the cycle starts over
	for _, rows in { Walk.leg, Walk.arm } do
		assert(rows[1][1] == 0, "a walk's first row is phase 0")
		for _, r in rows do
			assert(math.abs(Walk.at(rows, 2, r[1]) - math.rad(r[2])) < 1e-6 and math.abs(Walk.at(rows, 3, r[1] - 3) - math.rad(r[3])) < 1e-4, "Walk.at rows")
		end
		assert(math.abs(Walk.at(rows, 2, 0.9999) - Walk.at(rows, 2, 0)) < 0.01, "Walk.at wraps round")
	end
end

return Walk
