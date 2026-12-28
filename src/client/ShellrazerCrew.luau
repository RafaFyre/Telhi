-- Existing unarmed Fleas, animated in deck space and batched with the weapons.
local storage=game:GetService("ReplicatedStorage")
local Heroes=require(storage.Shared.Heroes)
local Crew={}
local C,A,V=CFrame.new,CFrame.Angles,Vector3.new
local template,scalePerStud
local horizontal=V(1,0,1)
local function actor(parent,height,role)
	if not template then
		template=Heroes.buildModel({name="Flea",model="Flea",weapons={}})
		template.PrimaryPart=nil
		template.WorldPivot=C()
		for _,p in template:GetDescendants() do
			if p.Name=="TeamBand" then
				p:Destroy()
			elseif p:IsA("BasePart") then
				p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
			end
		end
		scalePerStud=template:GetScale()/template:GetExtentsSize().Y
	end
	local model=template:Clone()
	model.Name=role
	model:ScaleTo(scalePerStud*height)
	local parts={}
	local joints={}
	-- Each arm and leg is a Model of its own (RightArm, RightLowerArm, RightLeg...), and swings whole from its shoulder or hip.
	for _,p in model:GetDescendants() do
		if not p:IsA("BasePart") then continue end
		local limb=p
		while limb.Parent~=model do limb=limb.Parent end
		local leg=limb.Name:find("Leg")~=nil
		local moves=limb:IsA("Model") and (leg or limb.Name:find("Arm")~=nil)
		if p.Name=="Hip" then
			joints[limb]=p.Position
		elseif p.Name=="Arm" or p.Name=="WeaponArm" then
			joints[limb]=p.CFrame*p.Joint.Position
		end
		table.insert(parts,{p=p,cf=p.CFrame,key=moves and limb,side=if p.Position.X<0 then -1 else 1,leg=leg})
	end
	-- Resolve pivots once. Parts with the same limb and side share one
	-- rotation, even when the model has several meshes on that limb.
	local groups={}
	for _,item in parts do
		local joint=joints[item.key]
		if joint then
			local sides=groups[item.key]
			if not sides then sides={} groups[item.key]=sides end
			local group=sides[item.side]
			if not group then
				group={pivot=C(joint)}
				sides[item.side]=group
			end
			item.group=group
			item.rest=C(-joint)*item.cf
		end
	end
	model.Parent=parent
	local lastStep,lastReach
	local function pose(at,step,reach,emit)
		if step~=lastStep or reach~=lastReach then
			lastStep,lastReach=step,reach
			for _,item in parts do
				local group=item.group
				if not group then continue end
				local angle=if item.leg then step*item.side else reach-step*item.side*.65
				if item.angle==angle then continue end
				item.angle=angle
				if group.angle~=angle then
					group.angle=angle
					group.frame=group.pivot*A(angle,0,0)
				end
				item.cf=group.frame*item.rest
			end
		end
		for _,item in parts do emit(item.p,at*item.cf) end
	end
	return {model=model,pose=pose}
end

function Crew.room(floor,room)
	local scale=room.scale
	local loader=actor(floor.part,3.7*scale,"Loader")
	local gunner=actor(floor.part,3.7*scale,"Gunner")
	local hand=V(0,2.2*scale,-scale)
	function room.removeCrew()
		loader.model:Destroy()
		gunner.model:Destroy()
	end
	function room.crew(at,progress,kick,emit)
		local lean=math.sin(progress*math.pi)^2
		local load=at*C(-2.45*scale,0,(1.65-lean*.65)*scale)*A(-.32*lean,-1,0)
		loader.pose(load,0,.38+lean*1.15,emit)
		gunner.pose(at*C(0,0,(2.35+kick*.28)*scale)*A(.12*kick,0,0),0,1.2,emit)
		return load*hand
	end
end

-- Each crossing uses the actual swaying deck endpoints, including diagonal bridges.
function Crew.runners(rig)
	local routes={}
	for i,span in rig.spans do
		local suffix=if span.upper then "_Floor2" else "_Floor1"
		local a,b=rig.floors[span.a..suffix],rig.floors[span.b..suffix]
		if a and b then
			local runner=actor(a.part,4,"Runner")
			table.insert(routes,{a=a,b=b,runner=runner,offset=i*.39,cycle=(i*.39)%2})
		end
	end
	local previous=os.clock()
	return function(now,emit)
		local dt=now-previous
		previous=now
		for _,route in routes do
			local a,b=route.a,route.b
			local start=a.part.CFrame*a.socket.Position
			local finish=b.part.CFrame*b.socket.Position
			local delta=finish-start
			local length=delta.Magnitude
			local cycle=(route.cycle+dt*12/length)%2
			route.cycle=cycle
			local sign=if cycle<1 then 1 else -1
			local stride=math.sin(now*17+route.offset)
			local at=start:Lerp(finish,1-math.abs(1-cycle))+V(0,.16*math.abs(stride),0)
			local look=delta*horizontal*sign
			route.runner.pose(CFrame.lookAt(at,at+look),.62*stride,.2,emit)
		end
	end, function()
		for _,route in routes do route.runner.model:Destroy() end
	end
end
return Crew
