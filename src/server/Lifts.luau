-- The elevators' server side: hears which one a hero calls, or rides, to which stop, and sends them there one after another.
-- Elevator.client.luau moves them. shortcut: only heroes ride: no live creep comes where there are elevators yet (MegaMap.luau); they take the stairs then, or this learns to call.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lift = require(ReplicatedStorage.Shared.Lift)
local remote = require(script.Parent.Remote)("Lift") -- client: the elevator, the height of the stop

local STAY = 3 -- seconds it stands open before it goes where it's wanted next
local wanted = setmetatable({}, { __mode = "k" }) -- elevator -> the stops it's yet to go to, while it's at work

local function run(model: Model, bottom: number)
	local list = wanted[model]
	while #list > 0 and model:IsDescendantOf(workspace) do
		local from, to = model:GetAttribute("To") or bottom, table.remove(list, 1)
		if from ~= to then
			model:SetAttribute("From", from)
			model:SetAttribute("Start", workspace:GetServerTimeNow())
			model:SetAttribute("To", to)
			task.wait(Lift.time(from, to) + STAY)
		end
	end
	wanted[model] = nil
end

remote.OnServerEvent:Connect(function(plr: Player, model, height)
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if not root or typeof(model) ~= "Instance" or not model:IsDescendantOf(workspace) or not CollectionService:HasTag(model, "Elevator") then
		return
	end
	local stops = Lift.stops(model)
	local stop, near = nil, false
	for _, s in stops do
		if s.height == height then
			stop = s
		end
	end
	-- in its shaft (any stop's button is beside that), or at the button of the stop it's called to
	for _, s in if stop then stops else {} do
		local button = s.model:FindFirstChild("Call button")
		local off = button and root.Position - button.Position
		near = near or off and (if s == stop then off.Magnitude < Lift.REACH + 6 else (off * Vector3.new(1, 0, 1)).Magnitude < Lift.REACH + 6)
	end
	if not near then
		return
	end
	local list = wanted[model]
	if not list then
		wanted[model] = { height }
		task.spawn(run, model, stops[1].height)
	elseif not table.find(list, height) then
		table.insert(list, height)
	end
end)

return {}
