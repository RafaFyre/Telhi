-- TEMPORARY profiler (lag hunt): wraps hot module functions and prints ms spent per second every 5 s. Delete after.
local RunService = game:GetService("RunService")
local S = script.Parent
local acc, calls = {}, {}
_G.profAdd = function(name: string, t: number)
	acc[name] = (acc[name] or 0) + t
	calls[name] = (calls[name] or 0) + 1
end
local function wrap(mod, modName: string, fnName: string)
	local f = mod[fnName]
	if type(f) ~= "function" then
		return
	end
	local name = modName .. "." .. fnName
	mod[fnName] = function(...)
		local t0 = os.clock()
		local r = table.pack(xpcall(f, debug.traceback, ...))
		if not r[1] then
			if not _G.profErr then
				_G.profErr = true
				warn("PROFERR " .. name .. ": " .. tostring(r[2]))
			end
			error(r[2], 0)
		end
		table.remove(r, 1)
		r.n -= 1
		_G.profAdd(name, os.clock() - t0)
		return table.unpack(r, 1, r.n)
	end
end
local Bugs = require(S.Bugs)
local Field = require(S.Field)
for _, n in { "step", "send", "awaken", "all", "heroes", "shoot", "hit" } do
	wrap(Bugs, "Bugs", n)
end
for _, n in { "target", "think" } do
	wrap(Field, "Field", n)
end
wrap(require(S.Wing), "Wing", "think")
wrap(require(S.Director), "Director", "tick")
wrap(require(S.HeroBody), "HeroBody", "falls")
wrap(require(S.Abilities), "Abilities", "use")
wrap(require(S.Abilities), "Abilities", "shoot")
wrap(require(S.Missions), "Missions", "tick")
-- What Bugs.step calls into (nested calls count in both). Off unless ReplicatedStorage has the attribute ProfDeep when
-- Play starts: these run tens of thousands of times a second, so timing each one costs more than most of them do.
local Shared = game:GetService("ReplicatedStorage").Shared
for name, mod in { Nav = require(S.Nav), Routes = require(S.Routes), Blocks = require(S.Blocks), Climb = require(Shared.Climb), Surfaces = require(Shared.Surfaces) } do
	for k, v in mod do
		if type(v) == "function" and Shared.Parent:GetAttribute("ProfDeep") then
			wrap(mod, name, k)
		end
	end
end

local frames, worst, t0 = 0, 0, os.clock()
RunService.Heartbeat:Connect(function(dt)
	frames += 1
	worst = math.max(worst, dt)
	local el = os.clock() - t0
	if el < 5 then
		return
	end
	local rows = {}
	for k, v in acc do
		table.insert(rows, { k, v })
	end
	table.sort(rows, function(a, b)
		return a[2] > b[2]
	end)
	local out = {}
	for i = 1, math.min(18, #rows) do
		local k, v = rows[i][1], rows[i][2]
		table.insert(out, string.format("%s %.1fms/s x%d", k, v / el * 1000, calls[k]))
	end
	print(string.format("PROF fps %.0f worst %.0fms live %d | %s", frames / el, worst * 1000, #Bugs.list, table.concat(out, " | ")))
	table.clear(acc)
	table.clear(calls)
	frames, worst, t0 = 0, 0, os.clock()
end)
