-- The background system (Background.luau) round the battle map while you're in a battle, seen from beside the landmark
-- the battle is at: that landmark is the parallax band, past the map's +z edge and never any nearer, and the rest lie
-- in their true directions.
-- Not in Proving Grounds, the menu or the hub (which has its own), so the two never show at once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Background = require(script.Parent.Background)
local buildDistrict = require(script.Parent.DistrictScenery)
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

local SLICE = 0.004 -- seconds a frame it's built for
local model: Model? = nil
local stepping: RBXScriptConnection? = nil
local shown: string? = nil

local shownWidth, shownDistrict
local building = 0 -- goes up with every change, so a build it overtook throws its work away
local kept = nil -- the last landmark's { key, model, step }, for the next battle there (one is thousands of parts to build)
local resetSky
local sky = {
	rustspires = {Color3.fromRGB(247,192,127), Color3.fromRGB(166,92,51),.29},
	cinderveil = {Color3.fromRGB(196,112,103), Color3.fromRGB(94,42,57),.19},
}
local function update()
	local mode = player:GetAttribute("Mode")
	local district = map:GetAttribute("DistrictId")
	local scene = if district == "fungal" then nil else district -- the mouldy village keeps the usual horizon
	local want = if mode and mode ~= "ProvingGrounds" and mode ~= "Revelation" and mode ~= "Tutorial" then scene or landmark() else nil
	local width=map:GetAttribute("BattleWidth")
	if want == shown and shownWidth == width and shownDistrict == district then
		return
	end
	shown,shownWidth = want,width
	shownDistrict = district
	building += 1
	local ticket = building
	if resetSky then resetSky(); resetSky=nil end
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if model then
		if kept and kept.model == model then
			model.Parent = nil
		else
			model:Destroy()
		end
		model = nil
	end
	if not want then
		return
	end
	local key = `{want} {width} {district}`
	if kept and kept.key == key and not scene then
		model = kept.model
		model.Parent = workspace
		stepping = RunService.RenderStepped:Connect(kept.step)
		return
	end
	if kept then
		kept.model:Destroy()
		kept = nil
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
	if scene then
		buildDistrict(m,scene,width or half.X*2,map:GetAttribute("BattleDepth") or half.Z*2)
		local air = game:GetService("Lighting"):FindFirstChildOfClass("Atmosphere")
		local palette = sky[scene] -- (the fungal forest's is Incursion.client.luau's)
		if air and palette then
			local color,decay,density = air.Color,air.Decay,air.Density
			resetSky = function() air.Color,air.Decay,air.Density = color,decay,density end
			air.Color,air.Decay,air.Density = palette[1],palette[2],palette[3]
		end
		m.Parent = workspace
		model = m
		return
	end
	local extra=math.max(0,(width or half.X*2)/2-half.X)
	local edge = Vector3.new(-0.33 * (half.X+extra), -1, half.Z) -- a third of the way along toward the -x corner
	local at = Journey.beside(want, -Vector2.yAxis)
	-- Built out of sight a few milliseconds a frame, then shown whole: in one go it froze the battle's first frame.
	local deadline = os.clock() + SLICE
	local step = Background.build(m, Vector3.zero, function()
		return at, Vector2.xAxis
	end, Background.BATTLE, { id = want, edge = edge, extra = extra }, function()
		if os.clock() >= deadline then
			task.wait()
			deadline = os.clock() + SLICE
		end
	end)
	if ticket ~= building then
		m:Destroy()
		return
	end
	step(0)
	m.Parent = workspace
	model = m
	kept = { key = key, model = m, step = step }
	stepping = RunService.RenderStepped:Connect(step) -- the hive cities' ships
end

player:GetAttributeChangedSignal("Mode"):Connect(update)
campaignState.Changed:Connect(update)
map:GetAttributeChangedSignal("BattleWidth"):Connect(update)
map:GetAttributeChangedSignal("DistrictId"):Connect(update)
ReplicatedStorage:GetAttributeChangedSignal("CityId"):Connect(update)
update()
