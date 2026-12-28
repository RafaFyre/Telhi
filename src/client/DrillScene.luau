local RS=game:GetService("ReplicatedStorage")
local Heroes=require(RS.Shared.Heroes)
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local O=require(RS.Shared.Config).DrillOrigin
local wood=Color3.fromRGB(109,72,44)
local brass=Color3.fromRGB(230,175,69)
local red=Color3.fromRGB(190,51,34)
local pale=Color3.fromRGB(250,236,193)
local iron=Color3.fromRGB(49,51,56)
local function make(parent,name,size,cf,color,solid)
	local p=Instance.new("Part")
	p.Name=name
	p.Anchored=true
	p.CanCollide,p.CanTouch,p.CanQuery=solid==true,false,solid==true
	p.Size,p.CFrame,p.Color=size,cf,color
	p.Material=Enum.Material.SmoothPlastic
	p.Parent=parent
	return p
end
local function face(a,b) return CFrame.lookAt(a,V(b.X,a.Y,b.Z)) end
local function actor(parent,h,cf)
	local m=Heroes.buildModel(h)
	local offset=m:GetPivot()
	for _,p in m:GetDescendants() do
		if p:IsA("BasePart") then p.CanCollide=false p.CanQuery=false p.CanTouch=false end
	end
	m:PivotTo(cf*offset)
	m.Parent=parent
	return {model=m,at=cf,offset=offset}
end
local function move(a,cf)
	a.model:PivotTo(cf*a.offset)
	a.at=cf
end
local function salute(a,on)
	if on then
		a.saved={}
		local molded -- a forearm in one piece with its hand
		local head=a.model:FindFirstChild("Head",true) or a.model.PrimaryPart
		local hand=head.Position+a.at.RightVector*.62+a.at.LookVector*.48
		local elbow=hand+a.at.RightVector*.83-Vector3.yAxis*.55
		for _,p in a.model:GetDescendants() do
			if p:IsA("BasePart") and (p.Name=="Forearm" or p.Name=="Hand" or p.Name=="Finger") and a.at:PointToObjectSpace(p.Position).X>0 then
				molded=molded or p:FindFirstChild("Joint") and p
				a.saved[p]=p.Transparency
				p.Transparency=1
			end
		end
		if molded then
			a.arm=molded:Clone()
			a.arm:ClearAllChildren()
			a.arm.Name,a.arm.Transparency="Salute",0
			a.arm.CFrame=CFrame.lookAt((hand+elbow)/2,hand)*A(math.pi/2,0,0) -- it hangs down its own -Y
			a.arm.Size*=(hand-elbow).Magnitude/a.arm.Size.Y
			a.arm.Parent=a.model
		else
			a.arm=make(a.model,"Salute",V(.27,.27,(hand-elbow).Magnitude),CFrame.lookAt((hand+elbow)/2,hand),head.Color)
			a.fist=make(a.model,"Glove",V(.38,.35,.38),C(hand),head.Color)
			a.fist.Shape=Enum.PartType.Ball
		end
	elseif a.arm then
		a.arm:Destroy()
		if a.fist then a.fist:Destroy() end
		for p,v in a.saved do p.Transparency=v end
	end
end
local function tracer(parent,a,b)
	local p=make(parent,"Volley",V(.065,.065,(b-a).Magnitude),CFrame.lookAt((a+b)/2,b),brass)
	p.Material=Enum.Material.Neon
	game:GetService("Debris"):AddItem(p,.09)
end

return function(world,waitFor,animate)
	local scene={origin=O}
	local range=Instance.new("Model")
	range.Name="Black Ant Empire • Rifle School"
	range.Parent=world
	local function prop(name,size,cf,color,solid) return make(range,name,size,cf+O,color,solid) end
	for i=-10,9 do
		prop("Canopy",V(49.9,.6,11),C(i*50+25,14,1)*A(.12,0,0),if i%2==0 then wood else iron)
		prop("Beam",V(.65,10,.65),C(i*50+2.5,9,5),wood)
		prop("Parapet",V(49,.45,.45),C(i*50+25,13,-4),brass)
		local bank=prop("Excavated earth",V(62,15,18),C(i*50+25,1,-49),wood)
		bank.Shape=Enum.PartType.Ball
		bank.Material=Enum.Material.Ground
	end
	for i=-50,49 do
		local x=i*10
		prop("Post",V(.6,3,.6),C(x,1.5,-36),wood)
		for j,c in {pale,red,pale,red} do
			local r=5.8-j*1.18
			local p=prop("Target",V(.15,r,r),C(x,3,-36+j*.09)*A(0,math.pi/2,0),c)
			p.Shape=Enum.PartType.Cylinder
			p.CanQuery=true
			if i==0 then
				table.insert(scene,p)
				if j==4 then scene.target=p end
			end
		end
	end
	for i=-9,9 do
		for _,side in {-1,1} do
			local mound=prop("Ridgeline",V(134,42+20*math.sin(i*8),100),C(i*65,-3,15+side*175),Color3.fromRGB(87,104,53))
			mound.Shape=Enum.PartType.Ball
			mound.Material=Enum.Material.Grass
		end
	end
	local crowd={}
	for i=-99,100 do
		if i~=0 then
			local a=actor(range,Heroes.byId.ace,C(O+V(i*5,4,0)))
			table.insert(crowd,a)
			if #crowd%12==0 then waitFor(.01) end
		end
	end
	local sergeant=actor(range,Heroes.byId.captain,C(O+V(-4,4,8))*A(0,-math.pi/2,0))
	local head=sergeant.model:FindFirstChild("Head",true) or sergeant.model.PrimaryPart
	local mouth=C(head.Position)*sergeant.at.Rotation*C(.24,-.24,-.86)
	make(sergeant.model,"Cigarette",V(.11,.11,.85),mouth,pale)
	make(sergeant.model,"Ember",V(.12,.12,.12),mouth*C(0,0,-.45),red).Material=Enum.Material.Neon
	local shoulder=C(head.Position)*sergeant.at.Rotation*C(-1,-.55,0)*A(1.1,0,0)
	make(sergeant.model,"Haft",V(.2,3.7,.2),shoulder,wood)
	make(sergeant.model,"Maul",V(1.7,.9,.9),shoulder*C(0,1.85,0),iron)
	-- Reuse the dressed sergeant, including the cigarette and shoulder hammer.
	function scene.portrait()
		local copy=sergeant.model:Clone()
		copy:PivotTo(sergeant.at:ToObjectSpace(sergeant.model:GetPivot()))
		local focus=sergeant.at:PointToObjectSpace(head.Position)-Vector3.yAxis*.12
		return copy,CFrame.lookAt(focus+V(1.4,.35,-4.1),focus)
	end
	local firing=true
	task.spawn(function()
		while world.Parent and firing do
			for _=1,7 do
				local x=crowd[math.random(#crowd)].at.X-O.X
				tracer(range,O+V(x,6.4,-1),O+V(math.round(x/10)*10,3,-36))
			end
			task.wait(.15)
		end
	end)
	function scene.shot(from,to)
		tracer(range,from,from+(to-from).Unit*math.min((to-from).Magnitude,85))
	end
	local cam=workspace.CurrentCamera
	local function view(a,b) cam.CFrame=CFrame.lookAt(O+a,O+b) end
	local turtle,rig
	local frames={}
	local dock=V(146,0,-9)
	local function pose(z,drop,motion)
		rig.pose(C(O+dock+V(0,0,z)),frames,os.clock(),-z,motion,0,drop)
		workspace:BulkMoveTo(rig.parts,frames,Enum.BulkMoveMode.FireCFrameChanged)
	end
	function scene.arrive()
		firing=false
		table.insert(crowd,100,actor(range,Heroes.byId.ace,C(O+V(0,4,0))))
		for _,p in ipairs(scene) do p:Destroy() end
		local sound=Instance.new("Sound")
		sound.SoundId="rbxassetid://98178763992442"
		sound.Parent=world sound:Play()
		local unused
		-- Avoid runtime mesh transcoding during the cutscene. Stage off-world
		-- so no deck colliders or unposed parts enter the physics scene.
		turtle,unused,rig=require(RS.Shared.Shellrazer).build(false,nil,false,false,false,true)
		rig.pose(C(O+dock+V(0,0,130)),frames,os.clock(),-130,1,0,0)
		for i,p in rig.parts do
			p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
			p.CFrame=frames[i]
		end
		turtle.Parent=world
		animate(15,function(t)
			pose(130*(1-t),0,1)
			view(V(37,36,-98),dock+V(0,36,95*(1-t)))
		end)
		pose(0,0,0)
	end
	local hero
	local stride={}
	local ramp=require(RS.Shared.ShellrazerSpec).ramp
	local top=dock+V(-ramp.hinge,ramp.surface,ramp.rear)*ramp.scale
	local bottom=dock+V(-ramp.hinge-ramp.reach,0,ramp.rear)*ramp.scale
	local function walk(a,b,seconds,eye)
		local start=hero.at.Position-O
		animate(seconds,function(t)
			local at=start:Lerp(b,t)
			if math.abs(at.Z)<19 then at=V(at.X,math.max(at.Y,math.min(4,(19-math.abs(at.Z))*.4)),at.Z) end
			at+=Vector3.yAxis*(.18*math.abs(math.sin(t*seconds*8)))
			move(hero,face(O+at,O+at+a)*A(0,0,.035*math.sin(t*seconds*8)))
			local hip=hero.offset.Position.Y*.68
			for _,leg in stride do
				local swing=.37*math.sin(t*seconds*8)*leg.sign
				leg.part.CFrame=hero.at*C(0,hip,0)*A(swing,0,0)*C(0,-hip,0)*leg.rest
			end
			view(at+eye,at+V(0,2,0))
		end)
	end
	function scene.introduce(h)
		for _,a in crowd do
			move(a,C(a.at.Position)*A(0,math.pi,0))
			salute(a,true)
		end
		hero=actor(world,h,C(O+top)*A(0,math.pi/2,0))
		for _,p in hero.model:GetDescendants() do
			if p:IsA("BasePart") and (p.Name=="Leg" or p.Name=="Shin" or p.Name=="Foot" or p.Name=="Ankle" or p.Name=="Knee") then
				local rest=hero.at:ToObjectSpace(p.CFrame)
				table.insert(stride,{part=p,rest=rest,sign=if rest.X>0 then 1 else -1})
			end
		end
		animate(6,function(t) pose(0,t,0) view(V(44,43,146),V(84,35,10)) end)
		walk(-Vector3.xAxis,bottom,14,V(-12,5,12))
		walk(-Vector3.xAxis,V(1,4,8),3,V(-3,4,11))
		view(V(-1,8,17),V(-1,6,8))
		salute(hero,true) waitFor(2)
		salute(sergeant,true) waitFor(2)
		salute(hero,false) salute(sergeant,false)
		for _,a in crowd do salute(a,false) end
	end
	local function formation(depart)
		local last=-1
		for _,a in crowd do a.start=a.at.Position end
		animate(if depart then 13 else 22,function(t)
			if t-last<.004 and t<1 then return end
			last=t
			for i,a in crowd do
				local angle=math.pi*((i-1)%50/49-.5)
				local r=31+math.floor((i-1)/50)*5
				local goal=if depart then V(146+((i-1)%10-4.5)*4,0,68+math.floor((i-1)/10)*4) else V(math.sin(angle)*r,0,55-math.cos(angle)*r)
				local at=a.start:Lerp(O+goal,t)
				at=V(at.X,math.max(0,4-(at.Z-O.Z-9)*.4)+.16*math.abs(math.sin(t*120+i)),at.Z)
				move(a,face(at,if depart then at-Vector3.zAxis else O+V(0,0,55)))
			end
			if depart then view(V(38,86,186),V(136,18,58)) else view(V(8,51,110),V(0,0,34)) end
		end)
	end
	function scene.arena()
		hero.model.Parent=world
		move(hero,C(O+V(0,-200,0)))
		formation(false)
		view(V(4,5,65),V(0,2,55))
	end
	function scene.depart()
		hero.model.Parent=world
		move(hero,C(O+V(0,0,64)))
		walk(V(16,0,-54),bottom,7,V(10,6,9))
		walk(Vector3.xAxis,top,14,V(-11,6,12))
		hero.model:Destroy()
		animate(6,function(t) pose(0,1-t,0) view(V(32,35,127),V(101,32,10)) end)
		formation(true)
		local last=-1
		animate(17,function(t)
			pose(-t*145,0,1)
			view(V(19,84,113-t*130),V(146,23,32-t*145))
			if t-last<1/(17*12) and t<1 then return end
			last=t
			for i,a in crowd do
				local at=O+V(146+((i-1)%10-4.5)*4,.22*math.abs(math.sin(t*130+i)),68+math.floor((i-1)/10)*4-145*t)
				move(a,C(at)*A(0,0,.04*math.sin(t*65+i)))
			end
		end)
	end
	return scene
end
