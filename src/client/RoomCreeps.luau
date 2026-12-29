-- The creeps in a war room (Revelation.client.luau): squads of four that run in at one door, along the walkway and out at another, and the
-- officers thinking over the map table. Drawn as BugView draws the battle's nearest bugs, in workspace.Bugs, so BugAnim moves their limbs;
-- the server knows nothing of them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Council = require(ReplicatedStorage.Shared.Council)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Units = require(ReplicatedStorage.Shared.Units)
local BugView = require(script.Parent.BugView) :: any

local RoomCreeps = {}

local COUNT = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then 16 else 48 -- all full models, as the officers are: the battle isn't drawn meanwhile. shortcut: more than BugView's 30; lower it if the room is slow
local SQUAD, GAP = 4, 5 -- studs between a squad's creeps
-- shortcut: black ants attack and red ants defend until a Revelation is fought between the world map's factions
local ARMY = { attack = "ant", defend = "redant" }

local units = {}
for _, u in Units.list do
	units[u.name] = u
end

-- side: whose room. at: its middle, on its floor. room: its shape (Council.ROOMS). Returns show(on), which also stops and starts the
-- running, and one that ends it all.
function RoomCreeps.new(side: string, at: CFrame, room): ((boolean) -> (), () -> ())
	local folder = workspace:WaitForChild("Bugs")
	local line, rng = Sides.byId[ARMY[side]].line, Random.new()
	local templates, runners, officers, army = {}, {}, {}, {}
	local function make(unit): (Model, BasePart)
		templates[unit] = templates[unit] or Units.build(unit)
		local model = templates[unit]:Clone()
		local body = model:FindFirstChild("Body") :: BasePart
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p ~= body then
				if p.Name == "Banner" or p.Name == "TeamBand" then
					p.Color = if side == "attack" then Config.Flags.ally else Config.Flags.enemy
				end
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, false, true
				local w = Instance.new("Weld") -- not WeldConstraints: BugAnim poses the limbs
				w.Part0, w.Part1, w.C0 = body, p, body.CFrame:ToObjectSpace(p.CFrame)
				w.Parent = p
			end
		end
		body.Anchored, body.CanCollide, body.CanQuery, body.CanTouch = true, false, false, false
		return model, body
	end

	for i = 1, COUNT do
		local squad, place = (i - 1) // SQUAD, (i - 1) % SQUAD
		-- a flagbearer (first in its line) leads every third squad
		local unit = if squad % 3 == 0 and place == 0 then line[1] else Sides.pick(army, line, 5, rng:NextNumber())
		local model, body = make(unit)
		local last = runners[#runners]
		local way, start = last and last.way, last and last.start
		if place == 0 then
			local lane = squad % #room.lanes + 1
			local door = if room.doors == 2 then squad // #room.lanes % 2 + 1 else 1
			way = Council.way(room, lane, rng:NextInteger(1, 4), if squad % 3 == 2 then 2 else 3, door, room.doors + 1 - door)
			start = squad // #room.lanes / math.ceil(COUNT / SQUAD / #room.lanes) * way.lap
		end
		-- one pace to a lane, so no squad runs through the next
		table.insert(runners, { model = model, body = body, rest = body.CFrame, way = way, start = start, back = place * GAP, pace = 16 + squad % #room.lanes })
	end

	for _, o in Council.OFFICERS do
		local unit = assert(side == "defend" and units["Red " .. o[1]] or units[o[1]], o[1])
		unit = table.clone(unit)
		unit.weapons, unit.holds = {}, nil -- here to think
		local model, body = make(unit)
		if o[6] then -- its chin, for BugAnim to bring a hand to
			local head = model:FindFirstChild("Head", true) :: BasePart
			local function reach(v: Vector3): number -- how far the head goes that way from its middle
				v = head.CFrame:VectorToObjectSpace(v)
				return (math.abs(v.X) * head.Size.X + math.abs(v.Y) * head.Size.Y + math.abs(v.Z) * head.Size.Z) / 2
			end
			model:SetAttribute("Chin", body.CFrame:PointToObjectSpace(head.Position - Vector3.yAxis * reach(Vector3.yAxis) * 0.75 - Vector3.zAxis * reach(Vector3.zAxis) * 0.9))
		end
		model:SetAttribute("Thinks", true)
		table.insert(officers, { model = model, body = body, base = at * CFrame.new(o[2], room.deck + o[5], o[3]) * CFrame.Angles(0, o[4], 0) * body.CFrame })
	end
	for _, t in templates do
		t:Destroy()
	end

	local function place(r, base: CFrame)
		if not (BugView.stageBase and BugView.stageBase(r.model, base)) then -- BugAnim moves it from there, once it has it
			-- the whole model: out of the workspace its welds move nothing, and BugAnim measures where the limbs sit as it comes in
			r.model:PivotTo(base * r.body.CFrame:Inverse() * r.model:GetPivot())
		end
	end
	local started = os.clock()
	local function step()
		for _, o in officers do
			place(o, o.base) -- (every frame, or its breathing would carry it off)
		end
		local t = os.clock() - started
		for _, r in runners do
			local x, z, yaw = Council.on(r.way, r.start + r.pace * t - r.back)
			place(r, at * CFrame.new(x, room.walk, z) * CFrame.Angles(0, yaw, 0) * r.rest)
		end
	end
	local running: RBXScriptConnection? = nil
	local function show(on: boolean)
		if on == (running ~= nil) then
			return
		end
		if running then
			running:Disconnect()
			running = nil
		else
			step() -- in place before BugAnim sees them, or it would read the jump as running
			running = RunService.PreSimulation:Connect(step)
		end
		for _, r in runners do
			r.model.Parent = if on then folder else nil
		end
		for _, o in officers do
			o.model.Parent = if on then folder else nil
		end
	end
	return show, function()
		show(false)
		for _, r in runners do
			r.model:Destroy()
		end
		for _, o in officers do
			o.model:Destroy()
		end
	end
end

return RoomCreeps
