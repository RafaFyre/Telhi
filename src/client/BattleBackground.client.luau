-- The background system (Background.luau) round the battle map while you're in a battle, seen from beside the landmark
-- the battle is at: that landmark is the parallax band, past the map's +z edge and never any nearer, and the rest lie
-- in their true directions.
-- Round Revelation's mega map too, while you're on it (MegaBackground.luau).
-- Not in Proving Grounds, the menu or the hub (which has its own), so the two never show at once.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Background = require(script.Parent.Background)
local MegaBackground = require(script.Parent.MegaBackground)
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
local BATCH = 120 -- parts that come into the world a frame: all 4,600 in one took up to half a second
-- Puts m in the world, the sky and horizon first and the landmarks after them (they were built last). One that's no longer wanted is made whole at once.
local function show(m: Model, ticket: number)
	local held = {}
	for _, box in { m, m:FindFirstChild("Horizon") } do
		for _, p in (box :: Instance):GetChildren() do
			if p:IsA("BasePart") then
				p.Parent = nil
				table.insert(held, { p, box })
			end
		end
	end
	m.Parent = workspace
	for i = #held, 1, -1 do
		held[i][1].Parent = held[i][2]
		if i % BATCH == 0 and building == ticket then
			task.wait()
		end
	end
end
local resetSky
local sky = {
	rustspires = {Color3.fromRGB(247,192,127), Color3.fromRGB(166,92,51),.29},
	cinderveil = {Color3.fromRGB(196,112,103), Color3.fromRGB(94,42,57),.19},
}
-- The mega map (MegaMap.luau), if you're on it: in a Revelation, or up there from the Proving Grounds (/mega).
local function megaMap(mode: string?): Instance?
	local mega = if mode == "Revelation" or mode == "ProvingGrounds" then workspace:FindFirstChild("MegaMap") else nil
	if mega and mode == "ProvingGrounds" then
		local char = player.Character
		return if char and char:GetPivot().Y > mega:GetAttribute("Ground") - 500 then mega else nil
	end
	return mega
end
local function update()
	local mode = player:GetAttribute("Mode")
	local mega = megaMap(mode)
	local district = if mega then nil else map:GetAttribute("DistrictId")
	local scene = if district == "fungal" then nil else district -- the mouldy village keeps the usual horizon
	local want = if mega then landmark() elseif mode and mode ~= "ProvingGrounds" and mode ~= "Revelation" and mode ~= "Tutorial" then scene or landmark() else nil
	local width=(mega or map):GetAttribute("BattleWidth")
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
		stepping = RunService.RenderStepped:Connect(kept.step)
		show(kept.model, ticket)
		return
	end
	if kept then
		kept.model:Destroy()
		kept = nil
	end
	local m = Instance.new("Model")
	m.Name = "BattleBackground"
	local ground = (mega or map):FindFirstChild("Ground") :: BasePart?
	-- Just under the battle map's own ground, in its colour and material, so the map runs on to the horizon.
	-- shortcut: flat, so it would show in a Terrain map's valleys deeper than this; lower it when a map has them.
	-- The mega map's lies further down (its tiles are 20 thick), or the two would flicker seen from high up.
	local O = if mega then Vector3.new(0, mega:GetAttribute("Ground") - 10, 0) else Vector3.new(0, -1, 0)
	local far = Background.ground(m, O, if ground then ground.Color else Color3.fromRGB(110, 150, 70), if mega then MegaBackground.REACH else nil)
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
		model = m
		show(m, ticket)
		return
	end
	local extra=math.max(0,(width or half.X*2)/2-half.X)
	local edge = Vector3.new(-0.33 * (half.X+extra), -1, half.Z) -- a third of the way along toward the -x corner
	local at = Journey.beside(want, -Vector2.yAxis)
	-- Built out of sight a few milliseconds a frame, then shown whole: in one go it froze the battle's first frame.
	local deadline = os.clock() + SLICE
	local function pause()
		if os.clock() >= deadline then
			task.wait()
			deadline = os.clock() + SLICE
		end
	end
	local step
	if mega then
		step = MegaBackground.build(m, O, Vector2.new(width, mega:GetAttribute("BattleDepth")) / 2, want, at, pause)
	else
		step = Background.build(m, Vector3.zero, function()
			return at, Vector2.xAxis
		end, Background.BATTLE, { id = want, edge = edge, extra = extra }, pause)
	end
	if ticket ~= building then
		m:Destroy()
		return
	end
	step(0)
	model = m
	kept = { key = key, model = m, step = step }
	stepping = RunService.RenderStepped:Connect(step) -- the hive cities' ships
	show(m, ticket)
end

player:GetAttributeChangedSignal("Mode"):Connect(update)
campaignState.Changed:Connect(update)
map:GetAttributeChangedSignal("BattleWidth"):Connect(update)
map:GetAttributeChangedSignal("DistrictId"):Connect(update)
ReplicatedStorage:GetAttributeChangedSignal("CityId"):Connect(update)
local was = nil
while true do -- the mega map comes and goes, and /mega takes you there, with no change of mode
	local mega = megaMap(player:GetAttribute("Mode"))
	if mega ~= was then
		was = mega
		task.spawn(update)
	end
	task.wait(1)
end
