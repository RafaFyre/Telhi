-- The rules of a Revelation's capture points: A, B and C in every front's live sector (MegaLayout.points says where). The defenders hold them
-- at first; when the attackers hold all three, the sector falls and the front moves on. Troops give a side strength at a point, but only a
-- hero standing at it can take it. Numbers only: Capture.luau runs them, PointsView.luau draws them.
local Points = {}

Points.NAMES = { "A", "B", "C" }
Points.RADIUS = 120 -- studs from its flag a hero counts, and that high over it
Points.HERO = 10 -- a hero is worth this many blocks of a thousand
Points.TIME = 45 -- seconds to take one with LEAD more strength than the other side, or beyond; less, slower
Points.LEAD = 20
Points.SLOW = 0.25 -- of that speed at the least
Points.BACK = 60 -- seconds a point nobody goes on taking needs to be whole again
Points.NEAR = 500 -- the files of the line that face a point, this far to its sides, count there, and all who answer an order this near it
-- What everyone of the side at a point earns when it changes hands. shortcut: a guess, to be tuned.
Points.COIN, Points.XP = 50, 10

function Points.new()
	return { owner = "defend", take = 0 } -- take: 0 to 1, how much of it the other side has
end

-- heroes, troops: { attack, defend }, how many heroes are at it and how many blocks. Returns true when it changes hands.
function Points.step(p, heroes: { [string]: number }, troops: { [string]: number }, dt: number): boolean
	local taker = if p.owner == "attack" then "defend" else "attack"
	local lead = (heroes[taker] - heroes[p.owner]) * Points.HERO + troops[taker] - troops[p.owner]
	if heroes[taker] > 0 and lead > 0 then
		p.take += dt / Points.TIME * math.clamp(lead / Points.LEAD, Points.SLOW, 1)
	elseif heroes[taker] == 0 or lead < 0 then
		p.take -= dt / Points.BACK
	end
	p.take = math.clamp(p.take, 0, 1)
	if p.take < 1 then
		return false
	end
	p.owner, p.take = taker, 0
	return true
end

return Points
