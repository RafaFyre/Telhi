-- Warbands on the server: hiring and equipping (rules in Shared/Warband.luau), and which creep a hero gets next in
-- battle. The warband itself lives in the player's save slot (Standing.luau). Clients read two attributes: Warband (it,
-- as JSON, set by Standing) and At (the Location their turtle is beside, nil on the road).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Warband)
local Units = require(ReplicatedStorage.Shared.Units)
local Travel = require(ReplicatedStorage.Shared.Travel)
local WorldMap = require(ReplicatedStorage.Shared.OnslaughtAtlas)
local Standing = require(script.Parent.Standing)
local Progress = require(script.Parent.Progress)
local remote = require(script.Parent.Remote)

Rules.selfTest()
Travel.selfTest()

local Warband = {}

------------------------------------------------------------------ where you are

-- Sets At now and, on the road, again on arrival. Runs whenever the trip changes (a pick, or another save loaded).
local function arrive(plr: Player)
	local s = Standing.slot(plr)
	if not s then
		return -- not loaded yet, or left
	end
	local _, _, left = Travel.now(s.trip)
	plr:SetAttribute("At", Travel.at(s.trip))
	if left > 0 then
		task.delay(left + 0.1, arrive, plr)
	end
end

local function watch(plr: Player)
	plr:GetAttributeChangedSignal("Trip"):Connect(function()
		arrive(plr)
	end)
	arrive(plr)
end
Players.PlayerAdded:Connect(watch)
for _, plr in Players:GetPlayers() do
	watch(plr)
end

remote("Travel").OnServerEvent:Connect(function(plr, id)
	local s = Standing.slot(plr)
	if s and typeof(id) == "string" and WorldMap.byId[id] and id ~= s.trip.place then
		s.trip = Travel.goTo(s.trip, id)
		Standing.commitSoon(plr)
	end
end)

------------------------------------------------------------------ hiring and equipping

-- WarbandCmd: ("hire", id), ("equip", id, slot?), ("unequip", id), ("level", id, 1 or -1) or ("fortress", one of Rules.FORTRESSES). Lobby only, outside a battle, like FactionCmd.
local WeaponRooms = require(ReplicatedStorage.Shared.WeaponRooms)
remote("WarbandCmd").OnServerEvent:Connect(function(plr, action, id, slot, fortress)
	local s = Standing.slot(plr)
	if not s or typeof(id) ~= "string" or ReplicatedStorage:GetAttribute("ServerKind") ~= "lobby" or plr:GetAttribute("Mode") then
		return
	end
	local w = s.warband
	if action == "hire" and Rules.canHire(w, id, Travel.at(s.trip), s.faction, plr:GetAttribute("Bank") or 0) and Progress.spend(plr, Rules.byId[id].cost) then
		w.owned[id] = true
		Rules.equip(w, id) -- straight into an empty slot, if there is one
		Standing.commit(plr)
	elseif action == "weapon" and fortress == w.fortress and WeaponRooms.set(w.weapons, w.fortress, slot, id) then
		Standing.commitSoon(plr)
	elseif action == "level" and Rules.level(w, id, slot) then
		Standing.commitSoon(plr)
	elseif action == "fortress" and table.find(Rules.FORTRESSES, id) then
		w.fortress = id
		Standing.commitSoon(plr)
	elseif (action == "equip" and (slot == nil or typeof(slot) == "number") and Rules.equip(w, id, slot)) or (action == "unequip" and Rules.unequip(w, id)) then
		Standing.commitSoon(plr)
	end
end)

------------------------------------------------------------------ in battle

-- Each kind as it fights for a hero: its own stats, at creep speed so it keeps up (a Super Creep that's faster stays so).
local stats = {}
for id, c in Rules.byId do
	stats[id] = Units.altered(c.stats, { speed = if c.super then math.max(c.stats.speed, Config.Creep.speed) else Config.Creep.speed, leash = Config.Creep.leash })
end

local out: { [Player]: { { bug: any, id: string } } } = {} -- a player's warband creeps on the field

local due: { [Player]: { any } } = {} -- the slots still to come: { id, n (not off their turtle yet), own (on the player's, not a Warband Turtle), aboard }

-- The most creeps plr may have in battle: what their hero commands, or their whole warband if that's more, up to
-- Config.Warband.most times that.
function Warband.cap(plr: any, command: number): number
	local s = typeof(plr) == "Instance" and Standing.slot(plr)
	local n = 0
	for _, k in if s then Rules.field(s.warband, command * Config.Warband.most) else {} do
		n += k
	end
	return math.max(command, n)
end

-- The stats of the warband creep plr is missing most, or nil if they're all out (or none is equipped): then the stash
-- gives one of its own. Not one still to come. cap: the most creeps plr may have (Warband.cap). Spawn it, then hand it to Warband.add.
function Warband.next(plr: Player, cap: number): any?
	local s = Standing.slot(plr)
	if not s then
		return nil
	end
	local have, list = {}, out[plr] or {}
	for i = #list, 1, -1 do
		local m = list[i]
		if m.bug.hp <= 0 then
			list[i] = list[#list]
			list[#list] = nil
		else
			have[m.id] = (have[m.id] or 0) + 1
		end
	end
	local want = Rules.field(s.warband, cap)
	for _, d in due[plr] or {} do
		want[d.id] = nil
	end
	local id = Rules.next(want, have)
	return id and stats[id]
end

function Warband.add(plr: Player, bug)
	out[plr] = out[plr] or {}
	table.insert(out[plr], { bug = bug, id = bug.stats.name })
end

-- A battle plr just joined: none of their warband is out yet, and every slot is due. Returns the ones that come with the
-- player, as Warband.board does.
function Warband.muster(plr: Player, cap: number, all: boolean?): { { plr: Player, due: any } }
	out[plr], due[plr] = nil, nil
	local s, list = Standing.slot(plr), {}
	if s then
		due[plr] = Rules.split(s.warband, cap, if all then math.huge else Config.Warband.withYou)
		for _, d in due[plr] do
			if d.own then
				d.aboard = true
				table.insert(list, { plr = plr, due = d })
			end
		end
	end
	return list
end

-- How many of plr's are still to come: room to keep for them.
function Warband.pending(plr: any): number
	local n = 0
	for _, d in due[plr] or {} do
		n += d.n
	end
	return n
end

-- Fills the next Warband Turtle: the next slot due of every player ready says is in the battle, while they fit in `load`.
-- So a player's come one slot a turtle, and a full server doesn't wait for a hundred turtles.
function Warband.board(load: number, ready: (Player) -> boolean): { { plr: Player, due: any } }
	local list, n = {}, 0
	for plr, slots in due do
		for _, d in slots do
			if not d.aboard then
				if ready(plr) and (n == 0 or n + d.n <= load) then
					d.aboard = true
					n += d.n
					table.insert(list, { plr = plr, due = d })
				end
				break
			end
		end
	end
	return list
end

-- One of them gets off: its stats, or nil if that battle is over for them. Spawn it, then hand it to Warband.add.
function Warband.unload(plr: Player, d): any?
	local i = due[plr] and table.find(due[plr], d)
	if not i then
		return nil
	end
	d.n -= 1
	if d.n <= 0 then
		table.remove(due[plr], i)
	end
	return stats[d.id]
end

Players.PlayerRemoving:Connect(function(plr)
	out[plr], due[plr] = nil, nil
end)

return Warband
