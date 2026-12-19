-- The background system (Background.luau) round the battle map while you're in a battle, seen from beside the landmark
-- the battle is at: that landmark is the parallax band, past the map's +z edge and never any nearer, and the rest lie
-- in their true directions.
-- Not in Proving Grounds, the menu or the hub (which has its own), so the two never show at once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Background = require(script.Parent.Background)
local Journey = require(script.Parent.Journey)

local player = Players.LocalPlayer
local campaignState = ReplicatedStorage:WaitForChild("CampaignState") :: StringValue
local map = workspace:WaitForChild("Map")

-- The battle's landmark: a city server's city, a campaign battle's target, or for the lobby's own battle (which isn't
-- anywhere on the map) the last place you picked on it.
local function landmark(): string
	if player:GetAttribute("Campaign") and campaignState.Value ~= "" then
		local id = HttpService:JSONDecode(campaignState.Value).battle
		if id then
			return id
		end
	end
	return ReplicatedStorage:GetAttribute("CityId") or Journey.place
end

local model: Model? = nil
local stepping: RBXScriptConnection? = nil
local shown: string? = nil

local function update()
	local mode = player:GetAttribute("Mode")
	local want = if mode and mode ~= "ProvingGrounds" then landmark() else nil
	if want == shown then
		return
	end
	shown = want
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if model then
		model:Destroy()
		model = nil
	end
	if not want then
		return
	end
	local m = Instance.new("Model")
	m.Name = "BattleBackground"
	local ground = map:FindFirstChild("Ground") :: BasePart?
	-- Just under the battle map's own ground, in its colour and material, so the map runs on to the horizon.
	-- shortcut: flat, so it would show in a Terrain map's valleys deeper than this; lower it when a map has them.
	local far = Background.ground(m, Vector3.new(0, -1, 0), if ground then ground.Color else Color3.fromRGB(110, 150, 70))
	if ground then
		far.Material, far.MaterialVariant = ground.Material, ground.MaterialVariant
	end
	local half = if ground then ground.Size / 2 else Vector3.one * 1200
	local edge = Vector3.new(-0.33 * half.X, -1, half.Z) -- a third of the way along toward the -x corner
	local at = Journey.beside(want, -Vector2.yAxis)
	local step = Background.build(m, Vector3.zero, function()
		return at, Vector2.xAxis
	end, Background.BATTLE, { id = want, edge = edge })
	step(0)
	m.Parent = workspace
	model = m
	stepping = RunService.RenderStepped:Connect(step) -- the hive cities' ships
end

player:GetAttributeChangedSignal("Mode"):Connect(update)
campaignState.Changed:Connect(update)
update()
