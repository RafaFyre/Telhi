-- What the general says as you arrive at a battle. THE FILE TO EDIT: nothing else needs to change.
--
-- To add a speech, copy one { ... } block under its battle type and rewrite it; one is picked at random. Each string is
-- one page of the dialogue box, shown for as long as it takes to read. `royal` is for a hero who is royalty of the
-- general's own faction (the Bee Prince with a bee general, the Ant King with an ant one). `civil` and `civilRoyal` are the
-- same two for a civil struggle, when a rival house of the general's own faction attacks ({enemy} is that house, and
-- the houses' names are in Factions.luau).
-- In any line:
--   {enemy}    who attacks ("the Hive")  {faction}  the general's faction     {brag}     that faction's boast (below)
--   {place}    where the battle is       {hero}     your hero's name          {general}  the general's own name
local Config = require(script.Parent.Config)
local Factions = require(script.Parent.Factions)
local Keywords = require(script.Parent.Keywords)

local Dialogue = {}

-- The general who speaks for each faction when it defends. short: what speeches call that faction, after "the" and as
-- one thing ("the Hive is", not "are"), as {faction} for its own general and {enemy} for anyone it attacks.
Dialogue.generals = {
	ant = { short = "Empire", name = "General Morrak", brag = "The Empire was holding lines before anyone else had legs to stand on one." },
	bee = { short = "Hive", name = "General Aurelle", brag = "Every wing in the Hive would die for this comb, and not one expects to." },
	flea = { short = "Nomad horde", name = "General Skitch", brag = "We Nomads ride monsters to breakfast. This is a light morning." },
	spider = { short = "Conclave", name = "General Vesper", brag = "The Conclave had this battle won before the enemy heard of it." },
	rodent = { short = "Republic", name = "General Brannock", brag = "The Republic builds the best guns in the ruins, and we brought all of them." },
}

Dialogue.battles = {
	-- Two armies fight over capture points; the side that runs out of tickets loses.
	Clash = {
		normal = {
			{
				"{hero}. Good timing. {enemy} is pouring into {place}, and it wants every inch.",
				"{brag}",
				"This is a Clash. Take the points, hold the points, and bleed them dry.",
				"So breathe in. Pick a point. Make it the last place they ever wanted. Lock in.",
			},
			{
				"Hear that? That's {enemy}, and it thinks numbers win wars.",
				"It has never met the {faction}. {brag}",
				"Whoever holds more ground outlasts the other. Finish my missions and they'll break sooner.",
				"No speeches after this one, {hero}. Just work. Lock in.",
			},
			{
				"Eyes up, {hero}. {enemy} has champions on the field today. Good. I was getting bored.",
				"{brag}",
				"Every point we own costs them. Every point they own costs us. Simple sums.",
				"Go and do some subtraction. Lock in.",
			},
		},
		royal = {
			{
				"Your Majesty. {enemy} dares to set foot in {place}, and under your very eyes.",
				"The {faction} stands ready. {brag}",
				"It is a Clash: we take the points, we hold them, and they wither.",
				"Name the ground you want, Your Majesty, and it is yours. We lock in on your word.",
			},
			{
				"Your Majesty, you honor the line. The troops are standing taller already.",
				"{enemy} came to take ground from the {faction}. I would pity it, if I had the time.",
				"Hold more points than they do, and their strength runs out before ours.",
				"Lead, Your Majesty, and we will be locked in at your side.",
			},
			{
				"They told me to expect reinforcements. They did not say it would be you, Your Majesty.",
				"{brag}",
				"{enemy} fights for every point on this field. So will we, and better.",
				"With respect, Your Majesty: lock in. Let them see whose blood they've woken.",
			},
		},
		civil = {
			{
				"Look at those banners, {hero}. Same colors as ours. That's {enemy}, and they used to march beside us.",
				"They say the queen chose wrong, so now they're choosing for her. It starts with {place}.",
				"This is a Clash. Hold more points than they do, and their cause runs dry before ours.",
				"They know every trick we know. So do it better. Lock in.",
			},
			{
				"I trained half of {enemy}, {hero}. Today I get to find out how well.",
				"One house wants the whole {faction}. No house is that big.",
				"Take the points and keep them. Every one we hold is an argument they lose.",
				"It's a family quarrel. Let's have the last word. Lock in.",
			},
		},
		civilRoyal = {
			{
				"Your Majesty. {enemy} has broken its oath, and it means to have {place} before it has your crown.",
				"They carry our colors and speak our tongue. They are not the {faction}. You are.",
				"Hold more points than they do, and their rebellion withers where it stands.",
				"Let them see what they swore to, Your Majesty. We lock in on your word.",
			},
			{
				"Your Majesty, {enemy} once knelt to your family. I remember the day. So do they.",
				"Now they would carve up the {faction}, one point of ground at a time.",
				"We take the ground back, and we keep it. The other houses are watching who holds it.",
				"Lead us, Your Majesty. Lock in, and let there be one banner by nightfall.",
			},
		},
	},

	-- Ten waves attack the stash; hold them all.
	Onslaught = {
		normal = {
			{
				"You made it, {hero}. {enemy} is coming for our stash. Ten waves of it.",
				"{brag}",
				"They march from three camps. Kill a camp's general and that whole camp runs home.",
				"Ten times they'll knock. Ten times we answer. Lock in.",
			},
			{
				"Look at that horizon, {hero}. That isn't weather. That's {enemy}.",
				"Behind us is everything the {faction} will eat this winter. In front of us is everyone who'd like it.",
				"This is an Onslaught. Each wave is bigger than the last, so spend your supplies between them.",
				"They're hungry. We're worse. We're stubborn. Lock in.",
			},
			{
				"Ten waves. I've counted them twice, and I liked it better the first time.",
				"{enemy} brings thousands. The {faction} brings us. {brag}",
				"Guard the stash, finish the missions, and don't chase what's already running.",
				"When they tell this story, {hero}, they'll need you in it. Lock in.",
			},
		},
		royal = {
			{
				"Your Majesty. {enemy} marches on the stash, ten waves deep.",
				"The {faction} has not lost a crumb on my watch, and will not lose one on yours.",
				"Three camps, three generals. Fell them, and the wave falls with them.",
				"Give the word, Your Majesty. We are locked in until the tenth wave breaks.",
			},
			{
				"You could have watched this from safety, Your Majesty. The troops know it. They'll fight like it.",
				"{brag}",
				"It is an Onslaught: each wave greater than the last, and the stash behind us.",
				"Stand with us, Your Majesty, and lock in. Ten waves will learn to bow.",
			},
			{
				"Your Majesty, the line is drawn, and {enemy} is fool enough to walk up to it.",
				"Ten waves, for the larders of the {faction}. They will leave as hungry as they came.",
				"Between waves we resupply. During them, we do not yield a step.",
				"For the crown, then. Lock in, Your Majesty. We are right behind you.",
			},
		},
		civil = {
			{
				"It isn't strangers at the gate today, {hero}. It's {enemy}. Our own kin, come for our own stash.",
				"They helped fill these larders. Now they've decided it was all theirs.",
				"Ten waves, three camps. Kill a camp's general and that whole camp runs home.",
				"They know where everything is kept. They'll have to get past us to reach it. Lock in.",
			},
			{
				"{enemy} sent a letter first, {hero}. Very polite. It asked us to open the gates.",
				"I sent it back with the spelling corrected. So now they're sending ten waves.",
				"Each is bigger than the last. Spend your supplies between them, and guard the stash.",
				"Whoever feeds the {faction} rules the {faction}. That won't be them. Lock in.",
			},
		},
		civilRoyal = {
			{
				"Your Majesty. {enemy} marches on your own stash, ten waves deep, and calls it justice.",
				"They mean to starve the {faction} until it crowns one of theirs.",
				"Three camps, three generals. Fell them, and the traitors' waves fall with them.",
				"They will not eat at your table again, Your Majesty. We are locked in.",
			},
			{
				"Your Majesty, some of those soldiers out there once stood guard at your door.",
				"{enemy} has promised them your larders. It was not theirs to promise.",
				"It is an Onslaught: ten waves, each greater than the last. We hold until they remember their oath.",
				"Stand where they can see you, Your Majesty, and lock in.",
			},
		},
	},

	-- A hundred thousand a side meet in the open until one army retreats.
	Carnage = {
		normal = {
			{
				"No hiding today, {hero}. A hundred thousand of ours, a hundred thousand of {enemy}.",
				"{brag}",
				"This is Carnage. Three armies a side. Drop a commander and his whole army comes apart.",
				"One of us walks away from {place}. I've already planned dinner. Lock in.",
			},
			{
				"I've fought my whole life, {hero}, and I've never seen a field this full.",
				"{enemy} filled half of it. The {faction} filled the half that matters.",
				"We push until they turn and run. Find their commanders and end them.",
				"It'll be loud, and it'll be ugly. Be the calm thing in the middle. Lock in.",
			},
			{
				"You feel the ground shaking? Half of that is us.",
				"{enemy} calls this a battle. The {faction} calls it an introduction. {brag}",
				"Carnage, plain and simple. The first side to break loses everything.",
				"So don't break. Lock in, {hero}.",
			},
		},
		royal = {
			{
				"Your Majesty. A hundred thousand of the {faction} await you. They've been asking if it's true you'd come.",
				"{enemy} has brought as many. It has not brought you.",
				"This is Carnage: army against army, until one turns its back. It will not be ours.",
				"Show yourself to them, Your Majesty, and lock in. They will follow you through anything.",
			},
			{
				"I have the honor of handing you an army, Your Majesty. Every last one of them volunteered.",
				"{brag}",
				"Three commanders hold {enemy} together. Fell one, and a third of it flees.",
				"The field is yours, Your Majesty. We are locked in.",
			},
			{
				"Your Majesty, history is usually written by whoever is left. I mean for that to be us.",
				"{enemy} covers the horizon. The {faction} has buried horizons before.",
				"We advance until they break. No waves, no second chances.",
				"Lock in, Your Majesty. Let today be the one they carve in stone.",
			},
		},
		civil = {
			{
				"A hundred thousand a side, {hero}, and every one of them born to the {faction}.",
				"{enemy} wants the throne, and it has brought an army to ask for it.",
				"This is Carnage. Three armies a side. Drop a commander and his whole army comes apart.",
				"Check the flag before you swing. Ours is blue. Lock in.",
			},
			{
				"There are families on both sides of this field, {hero}. Remember that tomorrow. Not today.",
				"{enemy} could have argued its case at court. It chose {place}.",
				"Find their commanders and end them. The sooner they break, the more of our kin go home.",
				"Let's make this the only time. Lock in.",
			},
		},
		civilRoyal = {
			{
				"Your Majesty. Half of the {faction} stands behind you. The other half stands with {enemy}.",
				"They were told you would not come. I would like them to see how wrong that was.",
				"Three commanders hold their rebellion together. Fell them, and the rest will remember who they are.",
				"End this war in a day, Your Majesty. We are locked in.",
			},
			{
				"Your Majesty, no enemy has ever put this many of us in one field. It took {enemy} to do it.",
				"They say the crown belongs to whoever can take it. Today they may try.",
				"Army against army, until one turns its back. Show no doubt, and they will have plenty.",
				"One {faction}, one crown. Lock in, Your Majesty.",
			},
		},
	},

	-- A campaign battle: clear so many waves, from every side.
	Campaign = {
		normal = {
			{
				"{place}, {hero}. {enemy} thinks it's theirs. We're here to settle that.",
				"{brag}",
				"They'll come from every side, wave after wave. Clear them all and this ground is ours.",
				"Watch your back, and I'll watch the rest. Lock in.",
			},
			{
				"Another mark on the map, {hero}, and {enemy} wants it.",
				"The {faction} doesn't ask twice. Frankly, I don't remember us asking once.",
				"Guard the stash and break every wave. Lose the stash and we lose {place}.",
				"The whole campaign leans on today. So lean back. Lock in.",
			},
			{
				"Quiet, isn't it? Give it a minute. {enemy} has us surrounded.",
				"Which means we can't miss. {brag}",
				"Outlast every wave and {place} is ours.",
				"Pick a direction, {hero}. They're all correct. Lock in.",
			},
		},
		royal = {
			{
				"Your Majesty, {place} lies before you. {enemy} merely happens to be standing in it.",
				"The {faction} marches where you point, and today you point here.",
				"They will come from every side. Break each wave, and the land is yours.",
				"At your command, Your Majesty. We are locked in.",
			},
			{
				"We fight for {place} today, Your Majesty, and the map looks better for it already.",
				"{brag}",
				"Wave upon wave, from all around. The stash must stand until the last of them falls.",
				"I would follow you into worse, Your Majesty. Lock in.",
			},
			{
				"Your Majesty. The scouts say we are surrounded. I told them {enemy} is simply easier to find this way.",
				"The {faction} claims what is yours, one field at a time.",
				"Clear every wave, and {place} flies your colors by nightfall.",
				"Lock in, Your Majesty. The campaign turns here.",
			},
		},
		civil = {
			{
				"{place} belonged to the {faction} yesterday, {hero}. Today {enemy} says it belongs to them.",
				"Same tunnels, same songs, different banner. That's all it takes.",
				"They'll come from every side, wave after wave. Clear them all and {place} comes home.",
				"Treason's a long word for a short mistake. Show them. Lock in.",
			},
			{
				"{enemy} has us surrounded, {hero}. My cousin's out there somewhere. Never liked my cousin.",
				"They want the {faction} split down the middle, and {place} is where they start cutting.",
				"Guard the stash and break every wave. Lose it, and the other houses start picking sides.",
				"So let's make it an easy pick. Lock in.",
			},
		},
		civilRoyal = {
			{
				"Your Majesty, {enemy} has raised its own banner over {place}. Your {place}.",
				"If one house may walk away with a piece of the {faction}, every house will want one.",
				"They will come from every side. Break each wave, and the rebellion ends here.",
				"At your command, Your Majesty. We are locked in.",
			},
			{
				"Your Majesty. The scouts report our own colors on every side. That is {enemy}, not reinforcements.",
				"They offered me a title to stand aside. I told them I already had a queen.",
				"The stash must stand until the last wave falls. So must we.",
				"Lock in, Your Majesty. Let us put the {faction} back together.",
			},
		},
	},
}

-- Which Keywords kin each faction's royalty is.
local KIN = { ant = "Ant", bee = "Bee" }

function Dialogue.isRoyal(hero, faction: string): boolean
	return Keywords.has(hero, "Royalty") and (hero.faction == faction or (KIN[faction] ~= nil and Keywords.has(hero, KIN[faction])))
end

-- The general's speech: their name, and its pages. battle: a Dialogue.battles key; faction, enemy: the ids of who
-- defends and who attacks (Sides.luau), the same in a civil struggle; roll in [0, 1) picks the variation.
function Dialogue.pick(battle: string, faction: string, enemy: string, hero, place: string, roll: number): (string, { string })
	local general = Dialogue.generals[faction]
	local set = Dialogue.battles[battle] or Dialogue.battles.Campaign
	local civil, royal = faction == enemy, Dialogue.isRoyal(hero, faction)
	local speeches = if civil then (if royal then set.civilRoyal else set.civil) elseif royal then set.royal else set.normal
	local words = { enemy = if civil then Factions.byId[enemy].house else "the " .. Dialogue.generals[enemy].short, faction = general.short, brag = general.brag, place = place, hero = hero.name, general = general.name }
	local pages = {}
	for i, line in speeches[math.floor(roll * #speeches) + 1] do
		local said = line:gsub("{(%a+)}", words)
		said = said:gsub("^%l", string.upper)
		said = said:gsub("[%.%?!] %l", string.upper) -- "the Hive" starting a sentence
		pages[i] = said
	end
	return general.name, pages
end

-- Catches a typo in this file as the game starts.
do
	local known = { enemy = true, faction = true, brag = true, place = true, hero = true, general = true }
	for _, battle in Config.Onslaught.battles do
		assert(Dialogue.battles[battle], "Dialogue.battles has no " .. battle)
	end
	for battle, set in Dialogue.battles do
		for _, kind in { "normal", "royal", "civil", "civilRoyal" } do
			assert(set[kind] and #set[kind] > 0, "Dialogue: " .. battle .. " needs a " .. kind .. " speech")
			for _, speech in set[kind] do
				for _, line in speech do
					for word in line:gmatch("{(.-)}") do
						assert(known[word], "Dialogue: unknown {" .. word .. "} in " .. battle .. ": " .. line)
					end
				end
			end
		end
	end
	for _, f in Factions.list do
		assert(Dialogue.generals[f.id], "Dialogue.generals has no " .. f.id)
	end
	local prince, beetle = { name = "Kaido", keywords = { "Bee", "Royalty" } }, { name = "Kett", keywords = { "Large" } }
	assert(Dialogue.isRoyal(prince, "bee") and not Dialogue.isRoyal(prince, "ant") and not Dialogue.isRoyal(beetle, "bee"), "royalty of that faction only")
	local name, pages = Dialogue.pick("Clash", "bee", "spider", beetle, "Signal Hill", 0)
	assert(name == Dialogue.generals.bee.name and #pages > 0 and not table.concat(pages):find("[{}]"), "fills in the words")
	for _, hero in { prince, beetle } do
		local _, civil = Dialogue.pick("Clash", "bee", "bee", hero, "Signal Hill", 0)
		assert(table.concat(civil):find(Factions.byId.bee.house, 1, true), "a civil struggle names the rival house")
	end
end

return Dialogue
