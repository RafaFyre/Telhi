-- Existing unarmed Fleas, animated in deck space and batched with the weapons.
local storage=game:GetService("ReplicatedStorage")
local Heroes=require(storage.Shared.Heroes)
local Crew={}
local C,A,V=CFrame.new,CFrame.Angles,Vector3.new
local template
local function actor(parent,height,role)
	if not template then
		template=Heroes.buildModel({name="Flea",model="Flea",weapons={}})
		template.PrimaryPart=nil
		template.WorldPivot=C()
		for _,p in template:GetDescendants() do
			if p.Name=="Banner" or p.Name=="Pole" or p.Name=="Mark" then p:Destroy() end
		end
	end
	local model=template:Clone()
	model.Name=role
	model:ScaleTo(model:GetScale()*height/model:GetExtentsSize().Y)
	local parts={}
	local joints={}
	for _,p in model:GetDescendants() do
		if not p:IsA("BasePart") then continue end
		p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
		local name=p.Name:lower()
		local leg=name=="leg" or name=="shin"
		local arm=name:find("arm")~=nil
		local side=if p.Position.X<0 then -1 else 1
		local key=if leg then side else 2*side
		if name=="leg" or (arm and not name:find("fore")) then
			local half=p.CFrame.YVector*p.Size.Y/2
			joints[key]=p.Position+(if half.Y>=0 then half else -half)
		end
		table.insert(parts,{p=p,cf=p.CFrame,key=(leg or arm) and key,side=side,leg=leg})
	end
	model.Parent=parent
	local function pose(at,step,reach,emit)
		for _,item in parts do
			local cf=item.cf
			local joint=joints[item.key]
			if joint then
				local angle=if item.leg then step*item.side else reach-step*item.side*.65
				cf=C(joint)*A(angle,0,0)*C(-joint)*cf
			end
			emit(item.p,at*cf)
		end
	end
	return {model=model,pose=pose}
end

function Crew.room(floor,room)
	local scale=room.scale
	local loader=actor(floor.part,3.7*scale,"Loader")
	local gunner=actor(floor.part,3.7*scale,"Gunner")
	function room.removeCrew()
		loader.model:Destroy()
		gunner.model:Destroy()
	end
	function room.crew(at,progress,kick,emit)
		local lean=math.sin(progress*math.pi)^2
		local load=at*C(-2.45*scale,0,(1.65-lean*.65)*scale)*A(-.32*lean,-1,0)
		loader.pose(load,0,.38+lean*1.15,emit)
		gunner.pose(at*C(0,0,(2.35+kick*.28)*scale)*A(.12*kick,0,0),0,1.2,emit)
		return load*V(0,2.2*scale,-scale)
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
			local length=(finish-start).Magnitude
			local cycle=(route.cycle+dt*12/length)%2
			route.cycle=cycle
			local sign=if cycle<1 then 1 else -1
			local stride=now*17+route.offset
			local at=start:Lerp(finish,1-math.abs(1-cycle))+V(0,.16*math.abs(math.sin(stride)),0)
			local look=(finish-start)*V(1,0,1)*sign
			route.runner.pose(CFrame.lookAt(at,at+look),.62*math.sin(stride),.2,emit)
		end
	end, function()
		for _,route in routes do route.runner.model:Destroy() end
	end
end
return Crew
