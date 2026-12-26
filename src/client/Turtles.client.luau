-- The server owns the trip clock and troop path. Each client poses the same
-- juvenile as the caravan, turned so its starboard ramp faces the battlefield.
local RunService = game:GetService("RunService")
local shared = game:GetService("ReplicatedStorage").Shared
local TurtleRun = require(shared.TurtleRun)
local Config = require(shared.Config)
local Shellrazer = require(shared.Shellrazer)
local folder = workspace:WaitForChild("Turtles")
local turtles = {}
local facing = CFrame.Angles(0,-math.pi/2,0)

local function add(run)
	if turtles[run] then return end
	local model,_,rig=Shellrazer.build(false,nil,false,false,true)
	for _,p in rig.parts do
		p.CanCollide,p.CanQuery,p.CanTouch=false,false,false
	end
	turtles[run]={
		start=run:GetAttribute("Start"),stop=CFrame.new(run:GetAttribute("Stop")),
		model=model,rig=rig,frames={},last=-math.huge,
	}
end
folder.ChildAdded:Connect(add)
folder.ChildRemoved:Connect(function(run)
	local t=turtles[run]
	if t then t.model:Destroy() turtles[run]=nil end
end)
for _,run in folder:GetChildren() do add(run) end

RunService.RenderStepped:Connect(function()
	local clock=workspace:GetServerTimeNow()
	for _,t in turtles do
		local now=clock-t.start
		local at,d,down=TurtleRun.at(now)
		local base=t.stop*at*facing
		local changing=down>0 and down<1
		if not changing and down==t.down and now-t.last<1/15
			and (base.Position-workspace.CurrentCamera.CFrame.Position).Magnitude>500 then continue end
		t.last,t.down=now,down
		local seen=math.clamp(math.min(now,TurtleRun.TOTAL-now)/Config.Turtle.fade,0,1)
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
