local timers, workers = {}, {}
local task = {
	delay = function(_, fn) table.insert(timers, fn) end,
	wait = coroutine.yield,
	spawn = function(fn, ...)
		local co = coroutine.create(fn)
		table.insert(workers, co)
		assert(coroutine.resume(co, ...))
	end,
}
local writes, fail, pause = {}, false, false
local db = {
	GetAsync = function() return nil end,
	SetAsync = function(_, key, data)
		assert(key == "f_7")
		table.insert(writes, data.slots[1].standing.ant)
		if pause then coroutine.yield() end
		if fail then error("offline") end
	end,
}
local signal = {Connect = function() end}
local function noop() end
local game = {
	GameId = 1,
	GetService = function()
		return {
			Shared = {
				Factions = { SAVES = 1, list = {}, newSlot = function() return {standing = {ant = 0}} end },
				Heroes = {byId = {}}, Warband = {clean = noop}, Travel = {clean = noop},
			},
			GetDataStore = function() return db end,
			JSONEncode = noop, PlayerRemoving = signal,
		}
	end,
	BindToClose = function(self, fn) self.close = fn end,
}
local script = {Parent = {
	Remote = function() return {OnServerEvent = signal} end,
	LoadSave = function(store, prefix, id) return pcall(store.GetAsync, store, prefix .. id) end,
}}
local function require(x) return x end
local Instance = {new = function() return {Triggered = signal} end}
local warn = noop
local Standing = (function()
-- INSERT_STANDING
end)()
local plr = {Parent = true, UserId = 7, Name = "Test", GetAttribute = noop, SetAttribute = noop}
Standing.load(plr)
local slot = Standing.slot(plr)
Standing.commitSoon(plr)
slot.standing.ant = 1
Standing.commitSoon(plr)
assert(#timers == 1 and #writes == 0)
fail = true
timers[1]()
assert(#writes == 1 and not Standing.flush(plr))
fail = false
assert(coroutine.resume(workers[1]))
assert(#writes == 3 and Standing.flush(plr) and #writes == 3)
pause = true
task.spawn(Standing.commit, plr)
local writer = workers[#workers]
slot.standing.ant = 2
Standing.commitSoon(plr)
local flushed
task.spawn(function() flushed = Standing.flush(plr) end)
local waiter = workers[#workers]
assert(flushed == nil and #writes == 4)
pause = false
assert(coroutine.resume(writer))
assert(coroutine.resume(waiter))
assert(flushed and #writes == 5 and writes[5] == 2)
fail = true
Standing.commit(plr)
fail = false
db.GetAsync = function() error("offline") end
local other = table.clone(plr)
Standing.load(other)
Standing.commit(other)
assert(not Standing.flush(other) and #writes == 6)
game.close()
assert(#writes == 7 and not Standing.slot(plr))
return true
