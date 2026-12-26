-- Saves and changes what players keep between battles (rules in Shared/Progression.luau): Coin in the bank, battle
-- experience, and each hero's level, skills and banner. DataStore "Heroes".
-- Every save adds what changed to what's stored instead of writing over it, so a city server and the lobby saving the
-- same player around a teleport can't lose each other's Coin.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Progression = require(ReplicatedStorage.Shared.Progression)
local HeroBody = require(script.Parent.HeroBody)

local okStore, store = pcall(DataStoreService.GetDataStore, DataStoreService, "Heroes")
if not okStore or game.GameId == 0 then
	store = nil -- Session.luau already warns that progress won't save
end

local Progress = {}

local BATTLE = { Onslaught = true, QuickMatch = true }
local AUTOSAVE = 60 -- seconds between saves of what battles pay; anything bought saves at once
local RECEIPTS = 100 -- purchase ids remembered, so one is never paid out twice

-- plr -> { key, coin, bxp, heroes, loaded; not saved yet: dCoin, dBxp, buys (purchase id -> Coin), dirty (hero ids) }.
-- loaded = false after a failed load: never save for someone we couldn't read.
local profiles: { [Player]: any } = {}
local saving = 0 -- saves under way on this server

local function count(n: any): number
	return if typeof(n) == "number" and n == n and n > 0 and n < math.huge then math.floor(n) else 0
end

-- A saved profile, checked field by field; anything missing or wrong starts fresh.
local function clean(saved: any): any
	local d = { coin = 0, bxp = 0, heroes = {}, receipts = {} }
	if typeof(saved) ~= "table" then
		return d
	end
	d.coin, d.bxp = count(saved.coin), count(saved.bxp)
	for id, r in if typeof(saved.heroes) == "table" then saved.heroes else {} do
		if typeof(id) == "string" and typeof(r) == "table" then
			local rec = Progression.newRecord()
			rec.level = math.clamp(count(r.level), 1, Progression.MAX_LEVEL)
			rec.banner = if Progression.bannerById[r.banner or ""] then r.banner else nil
			for skill in if typeof(r.skills) == "table" then r.skills else {} do
				if Progression.skillById[skill] then
					rec.skills[skill] = true
				end
			end
			d.heroes[id] = rec
		end
	end
	if typeof(saved.receipts) == "table" then
		d.receipts = table.clone(saved.receipts)
	end
	return d
end

local function sync(plr: Player)
	local p = profiles[plr]
	plr:SetAttribute("Bank", p.coin)
	plr:SetAttribute("Bxp", p.bxp)
	plr:SetAttribute("HeroProgress", HttpService:JSONEncode(p.heroes))
end

-- Yields. A second call while one is running returns at once: the first goes round again for what changed since.
local function save(plr: Player, p: any)
	if not store or not p.loaded or p.saving then
		return
	end
	p.saving = true
	saving += 1
	while p.dirty do
		local coin, bxp, buys, dirty = p.dCoin, p.dBxp, p.buys, p.dirty
		p.dCoin, p.dBxp, p.buys, p.dirty = 0, 0, {}, nil
		local ok, result = pcall(store.UpdateAsync, store, p.key, function(old)
			local d = clean(old)
			for id, n in buys do
				if not table.find(d.receipts, id) then
					d.coin += n
					table.insert(d.receipts, id)
					if #d.receipts > RECEIPTS then
						table.remove(d.receipts, 1)
					end
				end
			end
			d.coin = math.max(0, d.coin + coin)
			d.bxp += bxp
			for id in dirty do
				d.heroes[id] = p.heroes[id]
			end
			return d
		end)
		if ok then
			p.coin, p.bxp = result.coin + p.dCoin, result.bxp + p.dBxp
			if profiles[plr] == p then
				sync(plr)
			end
		else
			warn("Telhi: couldn't save " .. plr.Name .. "'s heroes: " .. tostring(result))
			p.dCoin += coin
			p.dBxp += bxp
			p.dirty = p.dirty or {}
			for id in dirty do
				p.dirty[id] = true
			end
			for id, n in buys do
				p.buys[id] = n
			end
			break -- the autosave tries again
		end
	end
	saving -= 1
	p.saving = nil
end

-- Yields. Call before anything checks Heroes.unlocked for this player (Session does, before Cities.arrive).
function Progress.load(plr: Player)
	local key = require(script.Parent.SaveKey)("h_", plr.UserId)
	local saved, ok = nil, true
	if store then
		ok, saved = pcall(store.GetAsync, store, key)
		if not ok then
			warn("Telhi: couldn't load " .. plr.Name .. "'s heroes: " .. tostring(saved))
		end
	end
	local d = clean(if ok then saved else nil)
	if plr.Parent then
		profiles[plr] = { key = key, coin = d.coin, bxp = d.bxp, heroes = d.heroes, loaded = ok, dCoin = 0, dBxp = 0, buys = {} }
		sync(plr)
	end
end

-- Adds Coin (negative: spends it) and battle experience. Saved by the autosave, or the next purchase.
local function add(plr: Player, coin: number, bxp: number)
	local p = profiles[plr]
	if p then
		p.coin += coin
		p.bxp += bxp
		p.dCoin += coin
		p.dBxp += bxp
		p.dirty = p.dirty or {}
		sync(plr)
	end
end
Progress.earn = add

-- A battle won on this server (Standing.win).
function Progress.win()
	for _, plr in Players:GetPlayers() do
		if BATTLE[plr:GetAttribute("Mode")] then
			add(plr, 0, Progression.BXP_WIN)
		end
	end
end

-- HeroCmd: ("buy", heroId), ("level", heroId), ("skill", heroId, skillId) or ("banner", heroId, bannerId or nil).
-- Outside battle only.
require(script.Parent.Remote)("HeroCmd").OnServerEvent:Connect(function(plr, action, id, arg)
	local p = profiles[plr]
	local hero = typeof(id) == "string" and Heroes.byId[id]
	if not p or not hero or plr:GetAttribute("Mode") then
		return
	end
	local rec, cost = p.heroes[id], 0
	if action == "buy" then
		if Heroes.unlocked(hero, plr) or not hero.price or p.bxp < hero.bxp or p.coin < hero.price then
			return
		end
		rec, cost = Progression.newRecord(), hero.price
	elseif not Heroes.unlocked(hero, plr) then
		return
	else
		rec = rec or Progression.newRecord()
		if action == "level" then
			cost = Progression.levelCost(rec.level)
			if rec.level >= Progression.MAX_LEVEL or p.coin < cost then
				return
			end
			rec.level += 1
		elseif action == "skill" then
			if typeof(arg) ~= "string" or not Progression.skillById[arg] or not Progression.canTake(rec, arg) then
				return
			end
			rec.skills[arg] = true
		elseif action == "banner" then
			if arg ~= nil and (typeof(arg) ~= "string" or not Progression.bannerById[arg]) then
				return
			end
			rec.banner = arg
		else
			return
		end
	end
	p.heroes[id] = rec
	p.dirty = p.dirty or {}
	p.dirty[id] = true
	add(plr, -cost, 0)
	if action == "banner" and plr:GetAttribute("InHub") and plr.Character and plr:GetAttribute("Hero") == id then
		HeroBody.dress(plr.Character, Progression.apply(plr, hero)) -- worn at once
	end
	save(plr, p)
end)

-- Coin bought with Robux. Roblox calls again later until this says it was granted, which waits for the save.
MarketplaceService.ProcessReceipt = function(info)
	local plr = Players:GetPlayerByUserId(info.PlayerId)
	local p = plr and profiles[plr]
	if not store or not p or not p.loaded or info.ProductId ~= Progression.COIN_PRODUCT.id then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	p.buys[info.PurchaseId] = Progression.COIN_PRODUCT.coin
	p.dirty = p.dirty or {}
	save(plr, p)
	while p.saving do
		task.wait()
	end
	return if p.buys[info.PurchaseId] then Enum.ProductPurchaseDecision.NotProcessedYet else Enum.ProductPurchaseDecision.PurchaseGranted
end

Players.PlayerRemoving:Connect(function(plr)
	local p = profiles[plr]
	profiles[plr] = nil
	if p then
		save(plr, p)
	end
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE)
		for plr, p in table.clone(profiles) do
			task.spawn(save, plr, p)
		end
	end
end)

game:BindToClose(function()
	for plr, p in table.clone(profiles) do
		task.spawn(save, plr, p)
	end
	while saving > 0 do
		task.wait()
	end
end)

-- "/bank 5000 200" gives you 5,000 saved Coin and 200 battle experience (Studio, or the game's creator live, like /coin).
local chat = Instance.new("TextChatCommand")
chat.Name = "BankCommand"
chat.PrimaryAlias = "/bank"
chat.Parent = game:GetService("TextChatService")
chat.Triggered:Connect(function(source: TextSource, text: string)
	local plr = Players:GetPlayerByUserId(source.UserId)
	local coin, bxp = text:match("^%S+%s+(%d+)%s*(%d*)")
	if plr and coin and (RunService:IsStudio() or plr.UserId == game.CreatorId) then
		add(plr, tonumber(coin) :: number, tonumber(bxp) or 0)
	end
end)

return Progress
