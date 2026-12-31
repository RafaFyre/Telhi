-- Which moments of a battle have music of their own (MusicTracks.luau), and when each comes and goes. Music.client.luau looks at the battle
-- and plays what this picks. Every number here is a first guess: tune by playing with the MusicCue attribute of your Player in view.
--
-- What `when` is given (s):
--   won: true or false once the match is over. dead, executing, flying, sprinting. started: seconds since the match began.
--   hp: 0 to 1. hurt, struck: seconds since you were last hit, and last struck or shot. shots: yours in the last 4 seconds. sniper: you hold a sniper rifle.
--   foes, friends: troops within 45 studs. ahead: enemies from there out to 160. nearest: studs to the nearest enemy troops.
--   toward: how fast you're going at the enemy, in studs a second; below 0, away from them.
--   allied, enemy: troops running at the other side round you, and enemies running at you.
--   rivals: enemy heroes within 60 studs. bosses: enemy minibosses within 60. snipers: enemy ones within 160.
local MusicCues = {}

local FIGHT = 5 -- seconds a blow, yours or theirs, counts as fighting
local function fighting(s): boolean
	return math.min(s.hurt, s.struck) < FIGHT
end

-- Most pressing first. rise: seconds it must have been so before its music comes, so a passing moment brings none. hold: seconds
-- it stays after it's last so. fade: seconds it takes to fade in. last: it can come once the match is over or you're dead; the rest end there.
MusicCues.list = {
	{ name = "victory", last = true, rise = 0, hold = 0, fade = 0.5, when = function(s) return s.won == true end },
	{ name = "defeat", last = true, rise = 0, hold = 0, fade = 0.5, when = function(s) return s.won == false end },
	{ name = "killed", last = true, rise = 0, hold = 0, fade = 0.3, when = function(s) return s.dead end },
	{ name = "execution", last = true, rise = 0, hold = 1, fade = 0.3, when = function(s) return s.executing end },
	-- one enemy hero, whoever else is about: a hero is never without troops round it
	{ name = "duel", rise = 1, hold = 6, fade = 1, when = function(s) return s.rivals == 1 and fighting(s) end },
	{ name = "boss", rise = 1, hold = 8, fade = 1, when = function(s) return s.bosses > 0 and fighting(s) end },
	{ name = "lastStand", rise = 1, hold = 5, fade = 1, when = function(s) return s.hp < 0.25 and s.foes >= 5 and s.toward > -8 end },
	{ name = "sniperBattle", rise = 0.5, hold = 10, fade = 1.5, when = function(s) return s.sniper and s.snipers > 0 and s.struck < 10 end },
	{ name = "retreat", rise = 1.5, hold = 4, fade = 1.5, when = function(s) return s.toward < -8 and s.hurt < 8 and s.foes + s.ahead >= 10 end },
	{ name = "meatGrinder", rise = 2, hold = 8, fade = 2, when = function(s) return s.foes >= 25 and s.friends >= 25 and fighting(s) end },
	{ name = "barrage", rise = 0, hold = 6, fade = 1, when = function(s) return s.shots >= 22 end },
	{ name = "charge", rise = 1, hold = 5, fade = 1, when = function(s) return s.allied >= 30 and s.nearest < 120 and s.toward > 5 end },
	{ name = "enemyCharge", rise = 1, hold = 5, fade = 1.5, when = function(s) return s.enemy >= 40 and s.nearest < 120 end },
	{ name = "charging", rise = 1, hold = 4, fade = 1, when = function(s) return s.sprinting and s.toward > 12 and s.foes + s.ahead >= 10 end },
	{ name = "sniping", rise = 0, hold = 8, fade = 2, when = function(s) return s.sniper and s.struck < 6 and s.nearest > 30 end },
	{ name = "flying", rise = 2, hold = 3, fade = 2, when = function(s) return s.flying end },
	{ name = "skirmish", rise = 1, hold = 8, fade = 2, when = function(s) return fighting(s) and s.foes + s.ahead > 0 end },
	{ name = "matchStart", rise = 0, hold = 0, fade = 1, when = function(s) return s.started < 40 end },
} :: { { name: string, last: boolean?, rise: number, hold: number, fade: number, when: (any) -> boolean } }

-- The cue to play at `now`, or nil for the playlist alone: the most pressing one that's on and has music (has). state: a table of the
-- caller's, empty for a new match.
function MusicCues.pick(state, s, now: number, has: (string) -> boolean): any
	local best = nil
	for _, c in MusicCues.list do
		local t = state[c.name]
		if not t then
			t = { on = false, last = now }
			state[c.name] = t
		end
		if c.when(s) then
			t.since = t.since or now
			t.last = now
			t.on = t.on or now - t.since >= c.rise
		else
			t.since = nil
			t.on = t.on and now - t.last < c.hold
		end
		if (s.won ~= nil or s.dead) and not c.last then
			t.on = false
		end
		if t.on and not best and has(c.name) then
			best = c
		end
	end
	return best
end

return MusicCues
