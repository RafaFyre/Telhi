-- Stress test for the band plan (docs/band-plan.md build order). "/stress 2000" in chat, or with chat off Studio's
-- command bar on the Server tab: game.ServerScriptService:SetAttribute("Stress", 2000). Adds that many bugs as two
-- armies of blocks (Field.luau), half Telhi in a line in front of the stash and half Swarm SWARM_GAP studs further
-- out, marching on each other, so a real battle breaks out. Every bug starts as numbers in its block (Bugs.spawnNumber);
-- Blocks.luau wakes the ones near heroes. "/stress 0" removes every bug. Studio, or the game's creator in a live
-- server. The clients show a readout while it runs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)

local F = Config.Field
local MAX = 300000
local TELHI_LINE = -60 -- studs from the stash (z), as Carnage's telhiLine
local SWARM_GAP = 300 -- studs between the two lines
local MAX_FILES, FILES_PER_WING = 100, 10

local allies, swarm = {}, {}
for _, e in Config.Enemies do
	if e.ally then
		table.insert(allies, e)
	end
	if not e.stashOnly then
		table.insert(swarm, e)
	end
end
local rng = Random.new()
local armies = {} -- the stress test's own, so "/stress 0" can drop them without touching a running battle's

-- One side: an army of n bugs in blocks of F.size, its wings side by side across x, filed by Field.
local function side(faction: string, pool, n: number, line: number, toward: number)
	local stash = (Bugs.stash :: any).pos
	local blocks = math.ceil(n / F.size)
	local files = math.clamp(math.ceil(math.sqrt(blocks * 2)), 1, MAX_FILES)
	local wings = math.ceil(files / FILES_PER_WING)
	local perWing = math.ceil(files / wings)
	local fz = math.sign(toward - line)
	local width = perWing * Field.PITCH + 30
	local plan = {}
	for w = 1, wings do
		local x = (w - (wings + 1) / 2) * width
		table.insert(plan, { at = stash + Vector3.new(x, 0, line), goal = stash + Vector3.new(x, 0, toward), files = perWing })
	end
	local army = Field.army(faction, nil, 0, fz, plan)
	table.insert(armies, army)
	local left = n
	for b = 1, blocks do
		local w = (b - 1) % wings + 1
		local at = plan[w].at
		local k = Bugs.newBlock(faction, at, 0, fz)
		local stats = Rules.pick(pool, 99, rng:NextNumber()) -- one kind a block, so shooters stand apart
		for _ = 1, math.min(F.size, left) do
			local m = Bugs.spawnNumber(faction, stats, k)
			m.army, m.muster = army, at
		end
		left -= #k.members
		k.started, k.ranged = #k.members, stats.ranged == true
		Field.file(army, w, k)
		-- Stand it where its file will want it, so the army doesn't start as one heap at the muster point.
		for _, file in army.files do
			local back = nil
			for i, q in file.queue do
				if q == k then
					back = #file.shooters * F.shootBack + (i - 1) * F.lineGap
				end
			end
			for i, q in file.shooters do
				if q == k then
					back = i * F.shootBack
				end
			end
			if back then
				k.cx, k.cz = file.x, file.z - fz * back
				k.tx, k.tz = k.cx, k.cz
			end
		end
		if left <= 0 then
			break
		end
	end
end

local function run(n: number)
	n = math.clamp(math.floor(n), 0, MAX)
	if n == 0 then
		for _, a in armies do
			local i = table.find(Field.armies, a)
			if i then
				table.remove(Field.armies, i)
			end
			for _, wing in a.wings do
				for _, k in wing.forming do
					k.forming = nil -- Bugs.step drops it once empty
				end
			end
		end
		table.clear(armies)
		Bugs.clear()
		ReplicatedStorage:SetAttribute("StressTest", nil)
		return
	end
	side(Config.AllyFaction, allies, n // 2, TELHI_LINE, TELHI_LINE - SWARM_GAP)
	side("Enemy", swarm, n - n // 2, TELHI_LINE - SWARM_GAP, TELHI_LINE)
	ReplicatedStorage:SetAttribute("StressTest", (ReplicatedStorage:GetAttribute("StressTest") or 0) + n)
end

local cmd = Instance.new("TextChatCommand")
cmd.Name = "StressCommand"
cmd.PrimaryAlias = "/stress"
cmd.Parent = TextChatService

cmd.Triggered:Connect(function(source: TextSource, text: string)
	local plr = Players:GetPlayerByUserId(source.UserId)
	if not plr or not (RunService:IsStudio() or plr.UserId == game.CreatorId) then
		return
	end
	run(tonumber(text:match("%d+")) or 1000)
end)

-- With chat off: Studio's command bar, on the Server tab, runs
-- game.ServerScriptService:SetAttribute("Stress", 2000). Server-only, so clients can't trigger it.
ServerScriptService:GetAttributeChangedSignal("Stress"):Connect(function()
	local n = ServerScriptService:GetAttribute("Stress")
	if typeof(n) == "number" then
		ServerScriptService:SetAttribute("Stress", nil)
		run(n)
	end
end)

return {}
