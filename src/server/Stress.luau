-- Stress test for the design doc's bug ceiling. In chat: "/stress 2000" adds that many bugs, half allies spread around
-- the stash (they hold their spot) and half enemies on a ring that march in, so a real battle breaks out.
-- "/stress 0" removes every bug. Studio, or the game's creator in a live server. The clients show a readout while it runs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Bugs = require(script.Parent.Bugs)

local MAX = 10000
local RING = 200 -- studs from the stash the enemies start at

local allies = {}
for _, e in Config.Enemies do
	if e.ally then
		local s = table.clone(e)
		s.minWave, s.leash = 1, Config.Creep.leash -- like Main's creeps: anything with a rally point needs a leash
		table.insert(allies, s)
	end
end
local rng = Random.new()

local cmd = Instance.new("TextChatCommand")
cmd.Name = "StressCommand"
cmd.PrimaryAlias = "/stress"
cmd.Parent = TextChatService

cmd.Triggered:Connect(function(source: TextSource, text: string)
	local plr = Players:GetPlayerByUserId(source.UserId)
	if not plr or not (RunService:IsStudio() or plr.UserId == game.CreatorId) then
		return
	end
	-- Capped so the live total stays well under the 65,535 snapshot ids.
	local n = math.clamp(math.floor(tonumber(text:match("%d+")) or 1000), 0, math.min(MAX, 60000 - #Bugs.list))
	if n == 0 then
		Bugs.clear()
		ReplicatedStorage:SetAttribute("StressTest", nil)
		return
	end
	local stash = (Bugs.stash :: any).pos
	for i = 1, n do
		local a = rng:NextNumber(0, 2 * math.pi)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		if i % 2 == 0 then
			local at = stash + dir * rng:NextNumber(30, RING * 0.6)
			-- exact: no slot to form up on, so hold the rally point itself (slotOffset(nil) would break the tick)
			Bugs.spawn(Config.AllyFaction, Rules.pick(allies, 1, rng:NextNumber()), at, nil, nil, at).exact = true
		else
			Bugs.spawn("Enemy", Rules.pick(Config.Enemies, 99, rng:NextNumber()), stash + dir * RING)
		end
	end
	ReplicatedStorage:SetAttribute("StressTest", (ReplicatedStorage:GetAttribute("StressTest") or 0) + n)
end)

return {}
