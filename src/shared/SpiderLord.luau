-- The Spider Lord's four loadouts (Rafa, 2026-12-28): a weapon for each of his six hands. Give him one with
-- Gear.equip(model, loadout.weapons, nil, loadout.holds, SpiderLord.build). His model is tools/build-spider-lord.py's.
local Gear = require(script.Parent.Gear)

local SpiderLord = {}

-- His own, in none of Gear's classes, so no hero is offered them: a scythe, and a silencer on the barrel.
Gear.weapons.Scythe = { hold = "reap", from = { "Weapons", "Scythe" }, grip = CFrame.identity }
Gear.weapons["Silenced Hand Cannon"] = { hold = "shoot", from = { "Guns", "Hand Cannon" }, grip = CFrame.identity, parts = {
	{ size = Vector3.new(0.32, 0.32, 0.9), at = Vector3.new(0, 0.35, -1.6), color = Color3.fromRGB(17, 17, 17), shape = "round" },
} }

-- In Zil's hands (Heroes.luau). own: nobody else is given them.
Gear.tags.Scythe, Gear.stats.Scythe = { category = "Melee", weight = "Medium" }, { damage = 30, ap = 4, heft = 6, own = true }
do
	local silenced = table.clone(Gear.stats["Hand Cannon"])
	silenced.own = true
	Gear.tags["Silenced Hand Cannon"], Gear.stats["Silenced Hand Cannon"] = Gear.tags["Hand Cannon"], silenced
end

-- size: how many times an ant's his weapons are. upper: which way each pair's upper arms point (Gear.holds' upper, for the pair), fanned out so six weapons clear each other.
SpiderLord.look = { scale = 0.9 } -- Rafa, 2026-12-29: 10% smaller than his model; `size` below went down with it
SpiderLord.build = {
	size = 2.34, fist = 0.76,
	upper = { [""] = Vector3.new(0.96, -0.38, 0.1), Mid = Vector3.new(0.72, -0.85, 0), Low = Vector3.new(0.5, -0.95, -0.3) },
}

-- uses: the two of them Zil fights with, switched with Q; the first is out when he gets the set.
SpiderLord.loadouts = {
	Assassin = {
		weapons = { right = "Scythe", left = "Scythe", rightMid = "Scythe", leftMid = "Scythe", rightLow = "Silenced Hand Cannon", leftLow = "Silenced Hand Cannon" },
		holds = { rightMid = "sweep", leftMid = "sweep" },
		uses = { "Scythe", "Silenced Hand Cannon" },
	},
	Loud = {
		weapons = { right = "M240B", left = "M240B", rightMid = "MP7", leftMid = "MP7", rightLow = "Knife", leftLow = "Knife" },
		holds = { rightLow = "prong", leftLow = "prong" },
		uses = { "M240B", "Knife" },
	},
	Bloody = {
		weapons = { right = "Auto-Shotgun", left = "Knife", rightMid = "Knife", leftMid = "Knife", rightLow = "Knife", leftLow = "Knife" },
		holds = { left = "bristle", rightMid = "sweep", leftMid = "sweep", rightLow = "prong", leftLow = "prong" },
		uses = { "Knife", "Auto-Shotgun" },
	},
	Denial = {
		weapons = { right = "SRR-61", left = "SRR-61", rightMid = "Auto-Shotgun", leftMid = "Auto-Shotgun", rightLow = "Auto-Shotgun", leftLow = "Auto-Shotgun" },
		uses = { "SRR-61", "Auto-Shotgun" },
	},
} :: { [string]: { weapons: { [string]: string }, holds: { [string]: string }?, uses: { string } } }
SpiderLord.order = { "Loud", "Assassin", "Bloody", "Denial" } -- as Zil's peons bring them
SpiderLord.SWAP = 0.8 -- seconds after he calls them that his weapons change hands

for name, l in SpiderLord.loadouts do -- self-check
	for _, hand in Gear.HANDS do
		assert(l.weapons[hand], `{name}: nothing in his {hand} hand`)
	end
	assert(table.find(SpiderLord.order, name), name .. " is never brought")
end

return SpiderLord
