-- What each hero ability and passive does, in words for hero select. The numbers come from its data (Heroes.luau), so
-- a tuning change there shows here by itself.
-- Each has its own art (AbilityArt) on a background in its type's color; the emoji stands in until the art is uploaded.
local AbilityArt = require(script.Parent.AbilityArt)
local Web = require(script.Parent.Web)
local SpiderLord = require(script.Parent.SpiderLord)
local AbilityText = {}

local TYPES = {
	offense = Color3.fromRGB(200, 45, 40),
	summon = Color3.fromRGB(125, 65, 200),
	mobility = Color3.fromRGB(50, 115, 220),
	support = Color3.fromRGB(50, 150, 70), -- and status effects
}
export type Icon = { image: string?, emoji: string, color: Color3 }
local function iconOf(x, emoji: string, kind: string): Icon
	return { image = AbilityArt[x.art or x.name], emoji = emoji, color = TYPES[kind] }
end

local f = string.format
local function pct(x: number): number
	return math.round(x * 100)
end

local KINDS: { [string]: { icon: string, type: string, text: (any) -> string } } = {
	charge = { type = "offense", icon = "💨", text = function(a)
		return f("Dash %d studs ahead, dealing %d damage to enemies %s.", a.distance, a.damage, if a.push then "and carrying them along" else "in the way")
	end },
	whirl = { type = "offense", icon = "🌀", text = function(a)
		return f("Hit every enemy within %d studs for %d damage.", a.radius, a.damage)
	end },
	flare = { type = "offense", icon = "💥", text = function(a)
		return f("Strike a spot %d studs ahead: %d damage within %d studs.", a.distance, a.damage, a.radius)
	end },
	summon = { type = "summon", icon = "📯", text = function(a)
		local who = table.concat(a.units or { a.unit }, " and ")
		return f("Call %d %s %s", a.count, who, if a.burrow then "to burrow up beside you and join your army." elseif a.life then f("to fight for you for %d seconds.", a.life) else "to join your creeps.")
	end },
	flag = { type = "support", icon = "🚩", text = function(a)
		return f("Plant a flag for %d seconds. Creeps within %d studs deal %d%% more damage and reach %d%% farther.", a.life, a.radius, pct(a.damage), pct(a.range))
	end },
	rush = { type = "support", icon = "⚡", text = function(a)
		return f(
			"You and creeps within %d studs move %d%% faster for %d seconds, then %d%% slower for %d. For %d seconds each enemy you hit heals them by %d.",
			a.radius, pct(a.boost), a.fast, pct(a.drag), a.slow, a.healFor, a.heal
		)
	end },
	smash = { type = "offense", icon = "🔨", text = function(a)
		if a.torrent then
			return f("Slash loose a torrent that rolls %d studs, spreading to %d wide, dealing %d damage to every enemy it sweeps over.", a.distance, a.width, a.damage)
		end
		return f("Send out a shockwave %d studs long and %d wide for %d damage.", a.distance, a.width, a.damage)
	end },
	barrage = { type = "offense", icon = "🎆", text = function(a)
		return f("Your next %d shots need no reload.", a.shots)
	end },
	clip = { type = "offense", icon = "🔋", text = function(a)
		return if a.splash then f("Load a clip of rounds that burst over %d studs.", a.splash) else f("Load a clip of rounds with %d armor piercing.", a.ap)
	end },
	roll = { type = "mobility", icon = "👟", text = function(a)
		return f("Move %d%% faster for %d seconds.", pct(a.boost), a.fast)
	end },
	hunker = { type = "support", icon = "⚓", text = function(a)
		return f("Dig in and stop moving. After %d seconds shots fly %d%% faster and reach %d%% farther. Use again to get up.", a.delay, pct(a.speed), pct(a.range))
	end },
	descent = { type = "offense", icon = "☄️", text = function(a)
		return f("Fly up and slam down: %d damage within %d studs. Costs you %d health.", a.damage, a.radius, a.self)
	end },
	bomb = { type = "offense", icon = "💣", text = function(a)
		return f("Lob a bomb up to %d studs: %d damage within %d studs.", a.range, a.shot.damage, a.shot.splash)
	end },
	wall = { type = "offense", icon = "🔥", text = function(a)
		return f("Raise a wall of fire %d studs long for %d seconds. It deals %d damage a second and sets enemies alight.", a.length, a.life, a.damage)
	end },
	counter = { type = "support", icon = "🔰", text = function(a)
		return f("For %d seconds, block the next melee hit and strike back for %d%% of its damage. Shots bounce back.", a.window, pct(a.mul))
	end },
	will = { type = "support", icon = "👑", text = function(a)
		return f("Stun everyone within %d studs who isn't a Bee or Royalty: enemies for %d seconds, allies for %d.", a.radius, a.enemy, a.ally)
	end },
	web = { type = "support", icon = "🕸️", text = function(a)
		return f("Shoot a web up to %d studs: enemies within %d studs of where it lands are stuck for %.1f seconds. %d shots, one for each arm; an arm takes %d seconds to recharge.", a.range, a.radius, Web.STUN, a.shots, a.recharge)
	end },
	bite = { type = "offense", icon = "🦷", text = function(a)
		return f("Grab an enemy within %d studs and bite it for %d damage. You heal %d%% of the damage dealt.", a.reach, a.damage, pct(a.heal))
	end },
	grapple = { type = "mobility", icon = "🪝", text = function(a)
		return f("Shoot a web at a wall, roof or the ground up to %d studs away and pull yourself there.", a.range)
	end },
	trap = { type = "support", icon = "🕷️", text = function(a)
		return f("Spin a web on the ground. When an enemy steps on it, everyone within %d studs is stuck for %.1f seconds. Up to %d at once, for %d seconds.", a.radius, Web.STUN, a.max, a.life)
	end },
	kit = { type = "support", icon = "🔄", text = function()
		return "Six peons dig up, take your weapons and hand you the next set: " .. table.concat(SpiderLord.order, ", ") .. "."
	end },
	grab = { type = "offense", icon = "✊", text = function(a)
		return f("Seize an enemy within %d studs, hit it %d times in the air, then crash down for %d damage within %d studs.", a.reach, a.hits, a.finish, a.radius)
	end },
	power = { type = "offense", icon = "💪", text = function(a)
		return f("Strike or shoot with the weapon you're holding for %d times its damage.", a.mul)
	end },
	hole = { type = "summon", icon = "🐜", text = function(a)
		return f("Dig a hole for %d seconds that sends out %d %s every %d seconds. Up to %d at once.", a.life, a.per, a.unit, a.every, a.max)
	end },
	wrath = { type = "offense", icon = "⚡", text = function(a)
		local l = a.levels
		return f(
			"Hold to charge, up to %d times: a blow dealing %d, %d or %d damage within %d, %d or %d studs. It tires you: less armor, slower. %d, %d or %d second cooldown.",
			#l, l[1].damage, l[2].damage, l[3].damage, l[1].radius, l[2].radius, l[3].radius, l[1].cooldown, l[2].cooldown, l[3].cooldown
		)
	end },
	transport = { type = "mobility", icon = "🛬", text = function()
		return "Call in a dragonfly transport. It flies you and your creeps back to the hive, or where you right-click on the map."
	end },
	claim = { type = "summon", icon = "📜", text = function(a)
		return f("Enemy Ant blocks within %d studs join you. Majors and captains don't.", a.radius)
	end },
}

-- An ability's icon and description.
function AbilityText.ability(a): (Icon, string)
	local k = KINDS[a.kind]
	return iconOf(a, k.icon, k.type), k.text(a) .. (if a.levels or a.shots then "" else f(" %d second cooldown.", a.cooldown))
end

-- A passive's icon and description. A passive has one or more of these fields.
function AbilityText.passive(p): (Icon, string)
	local icon, kind, parts = "⭐", "support", {}
	local function add(t: string, i: string, text: string)
		kind, icon = t, i
		table.insert(parts, text)
	end
	if p.settle then
		add("support", "⏳", f("Fires only after standing still for %d seconds.", p.settle))
	end
	if p.regen then
		add("support", "💚", f("Creeps within %d studs regain %d health a second.", p.radius, p.regen))
	end
	if p.platoons then
		add("summon", "🏰", f("Commands up to %d platoons of summoned creeps.", p.platoons))
	end
	if p.flight then
		add("mobility", "🐝", f("Double-tap Jump to fly for up to %d seconds.", p.flight.time))
	end
	if p.burn then
		add("offense", "🔥", f("While flying, enemies within %d studs burn for %d seconds.", p.radius, p.burnFor))
	end
	if p.toughness then
		add("offense", "👊", f("Takes %d%% less damage.", pct(1 - p.toughness)))
	end
	if p.splash then
		add("offense", "👊", f("Basic attacks also hit enemies within %d studs of the target.", p.splash))
	end
	if p.escort then
		add("summon", "🛡️", f("Keeps up to %d %s escorts, a new one every %d seconds.", p.max, p.escort, p.every))
	end
	if p.presence then
		add("support", "👑", f("Ant creeps within %d studs deal %d%% more damage, move %d%% faster and slowly heal.", p.radius, pct(p.presence), pct(p.presence)))
	end
	if p.leap then
		add("mobility", "⏫", f(
			"Jump leaps up to %d studs with your escorts; hold it to pick the spot from above. Each landing deals %d damage within %d studs. %d second cooldown.",
			p.leap.range, p.leap.damage, p.leap.radius, p.leap.cooldown
		))
	end
	if p.crash then
		add("offense", "☄️", f("Ends a flight in a dive: %d damage within %d studs.", p.crash.damage, p.crash.radius))
	end
	return iconOf(p, icon, kind), table.concat(parts, " ")
end

do -- self-check: every hero's kit has words
	for _, h in require(script.Parent.Heroes).list do
		for _, a in h.abilities do
			assert(KINDS[a.kind], "AbilityText needs the ability kind " .. a.kind)
			assert(AbilityText.ability(a).color, "AbilityText needs a type for the ability kind " .. a.kind)
		end
		for _, p in h.passives or {} do
			local icon, text = AbilityText.passive(p)
			assert(icon.color and text ~= "", "AbilityText can't describe the passive " .. p.name)
		end
	end
end

return AbilityText
