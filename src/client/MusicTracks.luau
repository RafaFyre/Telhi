-- The game's songs. Paste each one's asset ID from Studio's Asset Manager. An empty list is silent, or for a cue is passed over.
-- A song: { id = "rbxassetid://123", volume = 1, layers = { duel = "rbxassetid://456" } }; only the id is needed.
-- layers: extra recordings of that same song by cue (MusicCues.luau), as long as it and exported with it. They run along unheard, in
-- step, and one fades in over the song when its cue comes. A cue with no layer in the song playing has its own song from `cues`
-- instead: the playlist fades out for it, and goes on from there after.
return {
	volume = 0.5, -- all of it, against the battle's own sounds
	-- What plays by where you are. With several songs they take turns, shuffled; one alone loops.
	beds = {
		menu = {},
		lobby = {}, -- the hub, and Revelation's war room
		worldMap = {}, -- Onslaught's map and the campaign's
		match = {}, -- every mode, the tutorial and the Proving Grounds too
	},
	-- By cue, most pressing first (MusicCues.luau says when each comes). One of its songs is picked at random, and loops while it lasts.
	cues = {
		victory = {},
		defeat = {},
		killed = {},
		execution = {},
		duel = {},
		boss = {},
		lastStand = {},
		sniperBattle = {},
		retreat = {},
		meatGrinder = {},
		barrage = {},
		charge = {},
		enemyCharge = {},
		charging = {},
		sniping = {},
		flying = {},
		skirmish = {},
		matchStart = {},
	},
} :: { volume: number, beds: { [string]: { any } }, cues: { [string]: { any } } }
