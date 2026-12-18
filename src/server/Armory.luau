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

remote("ArmoryBuy").OnServerEvent:Connect(function(plr, id)
	local item = typeof(id) == "string" and Catalog.byId[id]
	if not item or not BATTLE[plr:GetAttribute("Mode")] or not Catalog.canShop(plr) then
		return
	end
	local d = data(plr)
	local owned = if item.section == "Base" then base else d.owned
	if owned[id] or d.coin < item.cost then
		return
	end
	d.coin -= item.cost
	owned[id] = true
	-- Health counts now, not only from the next spawn.
	local hum = item.stats.hp and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum.MaxHealth += item.stats.hp
		hum.Health += item.stats.hp
	end
	if item.section == "Base" then
		for _, p in Players:GetPlayers() do
			sync(p)
		end
	else
		sync(plr)
	end
end)

Players.PlayerAdded:Connect(sync) -- a rejoining player sees what they had
for _, plr in Players:GetPlayers() do
	sync(plr)
end

return Armory
