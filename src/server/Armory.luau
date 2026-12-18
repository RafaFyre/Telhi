-- The armory: sells ReplicatedStorage.Shared.Armory's items for Coin, and pays Coin through the match.
-- Everything here lasts one match on this server: leave and rejoin and you keep it, a new match (Armory.reset) or
-- another server starts you at nothing. Hero items add to that player's hero (Armory.hero); Base items are everyone's.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Armory)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local remote = require(script.Parent.Remote)

local Armory = {}

local BATTLE = { Onslaught = true, QuickMatch = true } -- the modes that earn and spend Coin
local saved: { [number]: { coin: number, owned: { [string]: boolean } } } = {} -- by UserId, so it outlasts a leave
local base: { [string]: boolean } = {} -- Base items, bought for everyone

local function data(plr: Player)
	local d = saved[plr.UserId]
	if not d then
		d = { coin = 0, owned = {} }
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
	plr:SetAttribute("Coin", d.coin)
	plr:SetAttribute("ArmoryOwned", table.concat(owned, ","))
end

-- The player's hero with their Hero items' stats added. Use it wherever the server reads a player's hero stats.
function Armory.hero(plr: Player)
	local hero = Heroes.active(plr)
	local d = saved[plr.UserId]
	if not d or not next(d.owned) or plr:GetAttribute("Mode") == "ProvingGrounds" then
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
	return h
end

-- A new match: everyone's Coin and items go.
function Armory.reset()
	table.clear(saved)
	table.clear(base)
	for _, plr in Players:GetPlayers() do
		local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local hp = Heroes.active(plr).hp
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
						data(plr).coin += pay
						sync(plr)
					end
				end
			end
		end
	end)
end

-- Pays a player n Coin (a Clash coin cache).
function Armory.give(plr: Player, n: number)
	data(plr).coin += n
	sync(plr)
end

-- Buys the selected items (a list of ids): all of them, or none if the Coin doesn't cover the lot.
remote("ArmoryBuy").OnServerEvent:Connect(function(plr, ids)
	if typeof(ids) ~= "table" or not BATTLE[plr:GetAttribute("Mode")] or not Catalog.canShop(plr) then
		return
	end
	local d = data(plr)
	local items, total = {}, 0
	for _, id in ids do
		local item = typeof(id) == "string" and Catalog.byId[id]
		if not item or (if item.section == "Base" then base else d.owned)[id] or items[item] then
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
