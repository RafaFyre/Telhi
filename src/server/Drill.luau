-- The range is an annex of Proving Grounds. The audience and scenery live on its sole client.
local RS=game:GetService("ReplicatedStorage")
local Players=game:GetService("Players")
local TS=game:GetService("TeleportService")
local Studio=game:GetService("RunService"):IsStudio()
local Heroes=require(RS.Shared.Heroes)
local Body=require(script.Parent.HeroBody)
local Bugs=require(script.Parent.Bugs)
local event=require(script.Parent.Remote)("Drill")
local Drill={}
local origin=require(RS.Shared.Config).DrillOrigin
local surfaces=require(RS.Shared.Surfaces)
local target=origin+Vector3.new(0,3,-36)
local active={}
local pending={}
local function failed(p)
	if pending[p] then
		pending[p]=nil
		event:FireClient(p,"retry")
	end
end
TS.TeleportInitFailed:Connect(failed)

function Drill.stop(p)
	local s=active[p]
	if not s then return end
	active[p]=nil
	surfaces.drillOrigin=nil
	if s.trevor then
		s.trevor.training=nil
		s.trevor.hp=0
		require(script.Parent.Abilities).forget(p)
	end
	s.floor:Destroy()
	p:SetAttribute("DrillStage",nil)
	p:SetAttribute("DrillSword",nil)
	p:SetAttribute("Secondary",nil)
	local complete=s.graduated
	p:SetAttribute("Hero",if complete then s.choice else s.old)
	if not complete then p:SetAttribute("HeroLoadout",s.loadout) end
	p:SetAttribute("Ammo",nil)
end
Players.PlayerRemoving:Connect(function(p)
	pending[p]=nil
	Drill.stop(p)
end)

local function stage(p,name)
	p:SetAttribute("DrillStage",name)
end
function Drill.start(p)
	if pending[p] or active[p] then return end
	if not Studio and RS:GetAttribute("DrillOwner")~=p.UserId then
		pending[p]=true
		local options=Instance.new("TeleportOptions")
		options.ShouldReserveServer=true
		options:SetTeleportData({drill=p.UserId})
		local ok,err=pcall(TS.TeleportAsync,TS,game.PlaceId,{p},options)
		if not ok then warn(err) failed(p) end
		return
	end
	if next(active) then event:FireClient(p,"retry") return end
	-- Extend the Proving Grounds floor for 200 firing lanes without moving its public dummies.
	local arena=workspace:FindFirstChild("ProvingGrounds")
	local source=arena and arena:FindFirstChild("Floor",true)
	local floor=if source and source:IsA("Part") then source:Clone() else Instance.new("Part")
	floor.Transparency=0
	floor.CanCollide=true
	floor.Name="ProvingGroundsRange"
	floor.Anchored=true
	floor.Size=Vector3.new(1100,8,370)
	floor.Position=origin+Vector3.new(0,-4,15)
	floor.Material=Enum.Material.Grass
	floor.Color=Color3.fromRGB(105,121,65)
	floor.Parent=workspace
	local hill=floor:Clone()
	hill.Name="FiringLine"
	hill.Size=Vector3.new(1040,4,18)
	hill.Position=origin+Vector3.new(0,2,0)
	hill.Parent=floor
	for _,side in {-1,1} do
		local slope=hill:Clone()
		slope:ClearAllChildren()
		slope.Name="Slope"
		slope.Size=Vector3.new(1040,1,math.sqrt(116))
		slope.CFrame=CFrame.new(origin+Vector3.new(0,2,side*14))*CFrame.Angles(side*math.atan(.4),0,0)*CFrame.new(0,-.5,0)
		slope.Parent=hill
	end
	local s={old=p:GetAttribute("Hero"),floor=floor,ammo=12,loadout=p:GetAttribute("HeroLoadout")}
	active[p]=s
	surfaces.drillOrigin=origin
	p:SetAttribute("Hero","ace")
	p:SetAttribute("Secondary",nil)
	p:SetAttribute("DrillSword",false)
	p:SetAttribute("DrillDamage",0)
	p:SetAttribute("DrillHits",0)
	p:SetAttribute("DrillSkills",0)
	stage(p,"move")
	p:SetAttribute("Mode","Tutorial")
	Body.spawn(p,Heroes.drillGunner,CFrame.new(origin+Vector3.new(0,Body.ROOT_Y+5,0)))
	task.spawn(function()
		while active[p]==s do
			local current=p.Character
			local root=current and current.PrimaryPart
			local liveHum=current and current:FindFirstChildOfClass("Humanoid")
			if not root or not liveHum or liveHum.Health<=0 then
				require(script.Parent.Session).endMode(p)
				break
			end
			local d=root.Position-origin
			if math.abs(d.X)>490 or d.Z < -130 or d.Z>155 or d.Y < -3 then
				root.CFrame=CFrame.new(origin+Vector3.new(0,6,if s.trevor then 65 else 0))
				root.AssemblyLinearVelocity=Vector3.zero
			end
			task.wait(.25)
		end
	end)
end

function Drill.strike(p,root,aim)
	local s=active[p]
	if not s then return false end
	if s.trevor then return p:GetAttribute("DrillStage")~="duel" end
	local phase=p:GetAttribute("DrillStage")
	if (phase=="fire" or phase=="practice") and s.ammo>0 and not s.melee and aim then
		s.ammo-=1
		Body.swing(p.Character)
		local from=root.Position+Vector3.yAxis
		local ray=(aim-from).Unit
		local d=math.clamp((target-from):Dot(ray),0,85)
		local hit=(from+ray*d-target).Magnitude<=3.2
		s.hit=s.hit or hit
		event:FireClient(p,"shot",s.ammo,hit,if hit then target else aim)
		if s.ammo==0 then
			if phase=="fire" then stage(p,"reload")
			elseif s.hit then stage(p,"collect")
			else stage(p,"miss") end
		end
	end
	return true
end

event.OnServerEvent:Connect(function(p,action,value)
	local s=active[p]
	if not s or not p.Character then return end
	local root=p.Character.PrimaryPart
	local phase=p:GetAttribute("DrillStage")
	if action=="move" and phase=="move" and (root.Position-origin).Magnitude>3 then
		stage(p,"look")
	elseif action=="look" and phase=="look" then stage(p,"fire")
	elseif action=="reload" and (phase=="reload" or phase=="miss") then
		stage(p,"loading")
		task.wait(2)
		if active[p]~=s then return end
		s.ammo,s.hit=12,false
		stage(p,if phase=="miss" then "practice" else "switch")
	elseif action=="switch" and (phase=="switch" or phase=="sprint" or phase=="practice") then
		if os.clock()<(s.nextSwitch or 0) then return end
		s.nextSwitch=os.clock()+.25
		s.melee=not s.melee
		Body.hold(p.Character,if s.melee then Heroes.drillSword else Heroes.drillGunner)
		p:SetAttribute("DrillSword",s.melee)
		if phase=="switch" then stage(p,"sprint") end
	elseif action=="sprint" and phase=="sprint" and p.Character.Humanoid.WalkSpeed>16 then
		stage(p,"practice")
	elseif action=="pickup" and phase=="collect" and (root.Position-target).Magnitude<12 then
		root.Anchored=true
		stage(p,"arrival")
	elseif action=="choose" and phase=="arrival" and table.find(Heroes.starters,value) then
		s.choice=value
		stage(p,"salute")
	elseif action=="duel" and phase=="salute" then
		local stats=table.clone(require(RS.Shared.Units).byName["Ant Gunner"])
		stats.hp,stats.static,stats.mass=60000,true,1000
		s.trevor=Bugs.spawn("Dummy",stats,origin+Vector3.new(0,0,55))
		s.trevor.training=p
		p:SetAttribute("DrillSword",nil)
		p:SetAttribute("Secondary",nil)
		p:SetAttribute("AltWeapon",nil)
		p:SetAttribute("Ammo",nil)
		require(script.Parent.Abilities).forget(p)
		p:SetAttribute("Hero",s.choice)
		p:SetAttribute("HeroLoadout",s.choice)
		local at=CFrame.new(origin+Vector3.new(0,Body.ROOT_Y+.2,64))
		local heroChar=Body.spawn(p,Heroes.byId[s.choice],at)
		heroChar.PrimaryPart.Anchored=true
		s.heroChar=heroChar
		stage(p,"handoff")
	elseif action=="ready" and phase=="handoff" and value==s.heroChar and p.Character==value then
		root.AssemblyLinearVelocity=Vector3.zero
		root.AssemblyAngularVelocity=Vector3.zero
		root.Anchored=false
		root:SetNetworkOwner(p)
		s.heroChar=nil
		stage(p,"duel")
	elseif action=="depart" and phase=="duel" and p:GetAttribute("DrillHits")==3 and p:GetAttribute("DrillSkills")==31 then
		root.Anchored=true
		s.trevor.training=nil
		s.trevor.hp=0
		Bugs.removeOwner(p)
		stage(p,"depart")
	elseif action=="finish" and phase=="depart" then
		s.graduated=true
		p:SetAttribute("Tour",true)
		p:SetAttribute("TourRooms",0)
		require(script.Parent.Session).endMode(p)
	end
end)
return Drill
