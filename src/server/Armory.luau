-- The armory: sells ReplicatedStorage.Shared.Armory's items for Coin, and pays Coin through the match.
-- Everything here lasts one match on this server: leave and rejoin and you keep it, a new match (Armory.reset) or
-- another server starts you at nothing. Hero items add to that player's hero (Armory.hero); Base items are everyone's.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Armory)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Progress = require(script.Parent.Progress)
local remote = require(script.Parent.Remote)

local Rooms = require(ReplicatedStorage.Shared.WeaponRooms)
local http = game:GetService("HttpService")
local Armory = {}

-- Set by Structures.luau: stands a bought Base item on the map; takes them all down for a new match.
Armory.onBuild = function(_item) end
Armory.onReset = function() end

local BATTLE = { Onslaught = true, QuickMatch = true, Incursion = true } -- the modes that earn and spend Coin
local saved: { [number]: { coin: number, owned: { [string]: boolean }, personal: any? } } = {} -- by UserId, so it outlasts a leave
local base: { [string]: boolean } = {} -- Base items, bought for everyone

local function data(plr: Player)
	local d = saved[plr.UserId]
	if not d then
		d = { coin = Catalog.START_COIN, owned = {} }
		saved[plr.UserId] = d
	end
	return d
end

-- Clients read Coin and ArmoryOwned (item ids, comma-separated) to draw the armory.
local function sync(plr: Player)
	local d = data(plr)
	local owned = {}
	for id in d.owned do
		table.insert(owned, id)
	end
	for id in base do
		table.insert(owned, id)
	end
	plr:SetAttribute("PersonalShellrazer", d.personal and d.personal.json)
	plr:SetAttribute("Coin", d.coin)
	plr:SetAttribute("ArmoryOwned", table.concat(owned, ","))
end

Armory.swinging = setmetatable({}, { __mode = "k" }) :: any -- player -> when its melee swing ends (Main)

-- The player's hero with its skills, weapon upgrades and banner (Progression) and their Hero items' stats added. Use it wherever the server reads a player's hero stats.
function Armory.hero(plr: Player)
	local hero = Heroes.mine(plr)
	if plr:GetAttribute("Mode") == "ProvingGrounds" then
		return hero
	end
	if hero.guard and os.clock() < (Armory.swinging[plr] or 0) then -- Unstoppable (only on a player's own copy)
		hero.toughness *= 1 - hero.guard
	end
	local d = saved[plr.UserId]
	if not d or not next(d.owned) then
		return hero
	end
	local h = table.clone(hero)
	for id in d.owned do
		local item = Catalog.byId[id]
		if item.section == "Hero" then
			for k, v in item.stats do
				h[k] = (h[k] or 0) + v
			end
		end
	end
	if h.gun then
		h.damage = hero.damage * (1 + (h.gunDamage or 0))
		h.gun = table.clone(h.gun)
		h.gun.damage, h.gun.ap = h.damage, h.ap -- its shots carry their own (Heroes.luau)
	end
	return h
end

-- Whether a Base item has been bought this match.
function Armory.hasBase(id: string): boolean
	return base[id] == true
end

-- War turtle slots bought this match: how many War Turtles the field may hold.
function Armory.warTurtles(): number
	local n = 0
	for id in base do
		n += if Catalog.byId[id].warTurtle then 1 else 0
	end
	return n
end

-- A new match: everyone's Coin and items go.
function Armory.reset()
	table.clear(saved)
	table.clear(base)
	Armory.onReset()
	for _, plr in Players:GetPlayers() do
		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local hp = Armory.hero(plr).hp
			hum.MaxHealth = hp
			hum.Health = math.min(hum.Health, hp)
		end
		sync(plr)
	end
end

-- Pays every COIN_EVERY seconds: 1 Coin a second times the wave (wave 0 and Carnage, which has none, pay as wave 1).
function Armory.run(wave: () -> number, running: () -> boolean)
	task.spawn(function()
		while true do
			task.wait(Catalog.COIN_EVERY)
			if running() then
				local pay = Catalog.COIN_EVERY * math.max(1, wave())
				for _, plr in Players:GetPlayers() do
					if BATTLE[plr:GetAttribute("Mode")] then
						Armory.give(plr, pay)
						Progress.earn(plr, 0, Progression.BXP_PAYOUT)
					end
				end
			end
		end
	end)
end

-- Pays a player n Coin (the payouts, a Clash coin cache). It goes in the bank too, to keep (Progress.luau): the armory
-- only spends the match's.
function Armory.give(plr: Player, n: number)
	Progress.earn(plr, n, 0)
	data(plr).coin += n
	sync(plr)
end

function Armory.personal(plr)
	local d = saved[plr.UserId]
	return d and d.personal
end

local function configure(d,name,layout)
	local json=http:JSONEncode({fortress=name,weapons={[name]=layout}})
	local personal=d.personal or {}
	personal.name,personal.layout,personal.json=name,layout,json
	d.personal=personal
end

remote("ShellrazerEquip").OnServerEvent:Connect(function(plr,name,floor,weapon)
	local personal=Armory.personal(plr)
	if not personal or personal.name~=name or typeof(weapon)~="string"
		or not BATTLE[plr:GetAttribute("Mode")] or not Catalog.canShop(plr) then return end
	local layout=table.clone(personal.layout)
	if Rooms.set({[name]=layout},name,floor,weapon) then
		configure(data(plr),name,layout)
		sync(plr)
	end
end)

-- Buys the selected items (a list of ids): all of them, or none if the Coin doesn't cover the lot.
remote("ArmoryBuy").OnServerEvent:Connect(function(plr, ids)
	if typeof(ids) ~= "table" or not BATTLE[plr:GetAttribute("Mode")] or not Catalog.canShop(plr) then
		return
	end
	local d = data(plr)
	local items, total = {}, 0
	for _, id in ids do
		local item = typeof(id) == "string" and Catalog.byId[id]
		if not item or not Catalog.available(item) or (if item.section == "Base" then base else d.owned)[id] or items[item] then
			return -- unknown, already owned or listed twice: a stale or forged request
		end
		items[item] = true
		total += item.cost
	end
	if not next(items) or d.coin < total then
		return
	end
	d.coin -= total
	for item in items do
		local owned = if item.section == "Base" then base else d.owned
		owned[item.id] = true
		if item.id=="PersonalShellrazer" then
			local w=http:JSONDecode(plr:GetAttribute("Warband") or "{}")
			local name=Rooms.slots[w.fortress] and w.fortress or Rooms.defaultName
			configure(d,name,Rooms.clean(w.weapons)[name] or Rooms.defaultLayout(name))
		end
		if item.build then
			Armory.onBuild(item)
		end
		-- Health counts now, not only from the next spawn.
		local hum = item.stats.hp and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.MaxHealth += item.stats.hp
			hum.Health += item.stats.hp
		end
	end
	for _, p in Players:GetPlayers() do
		sync(p) -- everyone: Base items are theirs too
	end
end)

-- "/coin 500" gives you 500 Coin; "/coin 500 Name" gives that player, "/coin 500 all" everyone. Studio, or the
-- game's creator live, like /stress.
local cmd = Instance.new("TextChatCommand")
cmd.Name = "CoinCommand"
cmd.PrimaryAlias = "/coin"
cmd.Parent = game:GetService("TextChatService")
cmd.Triggered:Connect(function(source: TextSource, text: string)
	local plr = Players:GetPlayerByUserId(source.UserId)
	if not plr or not (game:GetService("RunService"):IsStudio() or plr.UserId == game.CreatorId) then
		return
	end
	local amount, who = text:match("^%S+%s+(%d+)%s*(%S*)")
	if not amount then
		return
	end
	local targets = if who == "" then { plr } elseif who:lower() == "all" then Players:GetPlayers() else {}
	for _, p in Players:GetPlayers() do
		if who ~= "" and who:lower() ~= "all" and p.Name:lower():sub(1, #who) == who:lower() then
			table.insert(targets, p) -- the start of a name is enough
		end
	end
	for _, p in targets do
		data(p).coin += tonumber(amount) :: number
		sync(p)
	end
end)

Players.PlayerAdded:Connect(sync) -- a rejoining player sees what they had
for _, plr in Players:GetPlayers() do
	sync(plr)
end

return Armory
