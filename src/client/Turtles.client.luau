-- The server owns the trip clock and troop path. Each client poses the same
-- juvenile as the caravan, turned so its starboard ramp faces the battlefield.
local RunService = game:GetService("RunService")
local shared = game:GetService("ReplicatedStorage").Shared
local TurtleRun = require(shared.TurtleRun)
local Config = require(shared.Config)
local Shellrazer = require(shared.Shellrazer)
local folder = workspace:WaitForChild("Turtles")
local turtles = {}
local waiting = {} -- runs whose turtle isn't built yet: one a frame, as a battle opens with several
local spare = {} -- by kind and size: turtles that have left, for the next delivery (one is hundreds of parts to build)
local SPARES = 2 -- kept of each
local facing = CFrame.Angles(0,-math.pi/2,0)

local function add(run)
	-- Beast: a Lobby Beast (Sides.luau's beasts). Size: one that stands at the attackers' edge all battle, that many times bigger.
	local beast,size=run:GetAttribute("Beast"),run:GetAttribute("Size")
	local key=`{beast} {size}`
	local old=spare[key] and table.remove(spare[key])
	local model,rig
	if old then
		model,rig=old.model,old.rig
	else
		local _
		model,_,rig=Shellrazer.build(beast~=nil,nil,false,false,size or true,nil,beast)
		if not size then -- (you can climb the attackers')
			for _,p in rig.parts do
				p.CanCollide,p.CanQuery,p.CanTouch=false,false,false
			end
		end
	end
	turtles[run]={
		start=run:GetAttribute("Start"),stop=CFrame.new(run:GetAttribute("Stop")),
		facing=if beast then facing*TurtleRun.shift(rig.unit,rig.ramp.rear,size or 1) else facing,
		key=key,stands=size~=nil,model=model,rig=rig,frames={},last=-math.huge,
	}
end
folder.ChildAdded:Connect(function(run) table.insert(waiting,run) end)
folder.ChildRemoved:Connect(function(run)
	local t=turtles[run]
	if not t then return end
	turtles[run]=nil
	local kept=spare[t.key] or {}
	spare[t.key]=kept
	if #kept<SPARES then
		t.model.Parent=nil
		table.insert(kept,t)
	else
		t.model:Destroy()
	end
end)
for _,run in folder:GetChildren() do table.insert(waiting,run) end

RunService.RenderStepped:Connect(function()
	local run=table.remove(waiting,1)
	if run and run.Parent==folder and not turtles[run] then add(run) end
	local clock=workspace:GetServerTimeNow()
	for _,t in turtles do
		local now=clock-t.start
		local at,d,down=TurtleRun.at(if t.stands then TurtleRun.OPEN else now)
		if t.stands then at*=CFrame.Angles(0,math.pi,0) end
		local base=t.stop*at*t.facing
		if t.stands and t.seen==1 and (base.Position-workspace.CurrentCamera.CFrame.Position).Magnitude>1500 then continue end -- too far to see it breathe
		local changing=down>0 and down<1
		if not changing and down==t.down and now-t.last<1/15
			and (base.Position-workspace.CurrentCamera.CFrame.Position).Magnitude>500 then continue end
		t.last,t.down=now,down
		local seen=if t.stands then 1 else math.clamp(math.min(now,TurtleRun.TOTAL-now)/Config.Turtle.fade,0,1)
		if seen~=t.seen then
			t.seen=seen
			for _,p in t.rig.parts do p.LocalTransparencyModifier=1-seen end
		end
		local walked=if now<TurtleRun.TRAVEL then -d else d
		t.rig.pose(base,t.frames,now,walked,math.min(1,d/4),-10,down)
		if not t.model.Parent then t.model.Parent=workspace end
		workspace:BulkMoveTo(t.rig.parts,t.frames,Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
