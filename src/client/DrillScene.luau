-- The training camp's scenery and recruits, and its scenes, for the one player in it. The server only has the ground.
-- Points in braces are the drawing's own (DrillCamp.at); vectors are from the camp's middle.
local RS=game:GetService("ReplicatedStorage")
local Heroes=require(RS.Shared.Heroes)
local Camp=require(RS.Shared.DrillCamp)
local V,C,A=Vector3.new,CFrame.new,CFrame.Angles
local O=require(RS.Shared.Config).DrillOrigin
local pi=math.pi
local M=Enum.Material
local rgb=Color3.fromRGB
local brass=rgb(230,175,69)
local red=rgb(190,51,34)
local pale=rgb(250,236,193)
local iron=rgb(49,51,56)
local log=rgb(122,90,60)
local dark=rgb(87,64,44)
local plank=rgb(160,138,108)
local sand=rgb(205,182,140)
local grass=rgb(111,174,53)
local dirt=rgb(184,154,102)
local rope=rgb(216,201,160)
local steel=rgb(143,154,150)
local function make(parent,name,size,cf,color,solid,material,class)
	local p=Instance.new(class or "Part")
	p.Name=name
	p.Anchored=true
	p.CanCollide,p.CanTouch,p.CanQuery=solid==true,false,solid==true
	p.Size,p.CFrame,p.Color=size,cf,color
	p.Material=material or M.Wood
	p.TopSurface,p.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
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
			a.arm=make(a.model,"Salute",V(.27,.27,(hand-elbow).Magnitude),CFrame.lookAt((hand+elbow)/2,hand),head.Color,false,M.SmoothPlastic)
			a.fist=make(a.model,"Glove",V(.38,.35,.38),C(hand),head.Color,false,M.SmoothPlastic)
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
	p.Material=M.Neon
	game:GetService("Debris"):AddItem(p,.09)
end

-- Everything that stands still. Returns the player's own target, ring by ring.
local function build(parent,waitFor)
	local at=Camp.at
	-- A block by its corner nearest the road, on the left.
	local function box(name,x,z,w,d,h,color,solid,material,y)
		return make(parent,name,V(w,h,d),C(at({x+w/2,z+d/2},(y or 0)+h/2)),color,solid,material)
	end
	-- Paint on the ground, `level` coats up so that no two lie in one plane.
	local function patch(x,z,w,d,color,material,level)
		return box("Ground",x,z,w,d,.2,color,false,material,level*.1-.2)
	end
	local function disc(x,z,r,color,material,level)
		local p=make(parent,"Ground",V(.2,r*2,r*2),C(at({x,z},level*.1-.1))*A(0,0,pi/2),color,false,material)
		p.Shape=Enum.PartType.Cylinder
	end
	local function beam(name,a,b,w,color,material)
		return make(parent,name,V(w,w,(b-a).Magnitude),CFrame.lookAt((a+b)/2,b),color,false,material)
	end
	local function post(x,z,h,w,color)
		return box("Post",x-w/2,z-w/2,w,w,h,color or dark)
	end
	-- A log wall along x (or z), with its posts.
	local function wall(x,z,length,h,along,color)
		local w,d=if along then 2.5 else length,if along then length else 2.5
		box("LogWall",x,z,w,d,h,color or log,true,M.WoodPlanks)
		local n=math.max(1,math.round(length/24))
		for i=0,n do
			local k=i*length/n
			post(if along then x+1.25 else x+k,if along then z+k else z+1.25,h+1.5,3.4)
		end
	end
	-- The top of a ball that is mostly under the ground: r across at the ground, h high.
	local function mound(x,z,r,h)
		local q=(r*r+h*h)/(2*h)
		local p=make(parent,"Mound",V(q,q,q)*2,C(at({x,z},h-q)),rgb(125,106,66),true,M.Ground)
		p.Shape=Enum.PartType.Ball
	end
	local function tent(x,z,w,d,h,color,y)
		local slope,lift=math.sqrt(d*d/4+h*h),y or 0
		for _,s in {-1,1} do
			local cf=C(at({x+w/2,z+d/2+s*d/4},lift+h/2))*A(-s*math.atan2(h,d/2),0,0)
			make(parent,"Roof",V(w,.8,slope+.6),cf,color,true,M.WoodPlanks)
			for _,e in {0,w} do
				make(parent,"Gable",V(.6,h,d/2),C(at({x+e,z+d/2+s*d/4},lift+h/2))*A(0,if s>0 then 0 else pi,0),dark,true,M.WoodPlanks,"WedgePart")
			end
		end
	end
	-- A round corrugated hut: a cylinder sunk to its middle, its ribs the same.
	local function hut(x,z,w,d)
		local function drum(name,k,length,wide,color,solid)
			local p=make(parent,name,V(length,wide,wide),C(at({x+k,z+d/2})),color,solid,M.Concrete)
			p.Shape=Enum.PartType.Cylinder
			return p
		end
		drum("Hut",w/2,w,d,steel,true)
		for k=2,w-2,3 do drum("Rib",k,1.2,d+.8,rgb(124,135,131)).CastShadow=false end
		for _,e in {0,w} do
			drum("HutEnd",e,.5,d-3,rgb(101,113,108))
			box("Door",x+e-.4,z+d/2-4,.8,8,10,iron,false,M.Concrete)
		end
	end

	-- ground
	local G=Camp.GROUND
	patch(400-G,-200,G*2,180,sand,M.Sand,1)
	patch(Camp.W+16,-20,50,1300-20,sand,M.Sand,1)
	patch(400-G,744,G+416,42,sand,M.Sand,1)
	patch(0,0,Camp.W,Camp.D,grass,M.Grass,1)
	for _,p in {{-250,430,168},{-310,410,150}} do disc(p[1],p[2],p[3],rgb(169,155,88),M.Sand,2) end
	for _,p in {{-250,430,142},{-310,410,126}} do disc(p[1],p[2],p[3],rgb(127,163,179),M.Slate,3) end
	disc(300,850,40,rgb(127,163,179),M.Slate,2)
	local gate=Camp.gate
	local g0,g1=gate[1]-gate[2]/2,gate[1]+gate[2]/2
	patch(g0,-21,gate[2],72,sand,M.Sand,2)
	patch(300,50,260,150,sand,M.Sand,3)
	patch(Camp.track[1]-15,215,30,215,dirt,M.Ground,2)
	patch(84,372,24,186,dirt,M.Ground,2)
	patch(162,372,24,186,dirt,M.Ground,2)
	for _,p in Camp.pits do
		disc(p[1],p[2],p[3]+22,dirt,M.Ground,2)
		disc(p[1],p[2],p[3]-3,rgb(211,187,139),M.Sand,3)
	end
	-- fence and gate
	wall(0,0,g0-12,12)
	wall(g1+12,0,Camp.W-g1-12,12)
	wall(0,Camp.D,Camp.W,12)
	wall(0,0,Camp.D,12,true)
	wall(Camp.W,0,Camp.D,12,true)
	for _,x in {g0-12,g1} do
		box("GateTower",x,-5,12,12,40,dark,true,M.WoodPlanks)
		box("GateTop",x-2,-7,16,16,3,plank,true,M.WoodPlanks,40)
		post(x+6,1,68,1)
		box("Flag",x+6.5,.9,18,.3,11,iron,false,M.Fabric,56)
		box("FlagStripe",x+6.5,.8,18,.5,2,brass,false,M.Fabric,60.5)
	end
	waitFor(.01)
	-- barracks, and the tents by the platform
	for _,x in {40,114,192} do
		for _,z in {380,446,512} do hut(x,z,46,34) end
	end
	for _,x in {612,674,736} do tent(x,34,42,34,20,plank) end
	-- obstacle lane
	for i=0,8 do wall(300+i*28,if i%2==1 then 462 else 500,44,if i%2==1 then 6 else 9,true) end
	wall(290,572,245,8)
	-- range: sandbags with your gap in them, targets, back wall
	for _,p in {{566,86},{678,92}} do box("Sandbags",p[1],443,p[2],3.5,3,rgb(179,161,115),true,M.Fabric) end
	wall(556,520,226,20)
	wall(556,458,62,9,true)
	wall(780,458,62,9,true)
	local target={}
	for i=0,17 do
		local x=577+i*11
		post(x,484,3,.6)
		for j,c in {pale,red,pale,red} do
			local r=5.8-j*1.18
			local p=make(parent,"Target",V(.15,r,r),C(at({x,483},3)+V(0,0,j*.09))*A(0,pi/2,0),c)
			p.Shape=Enum.PartType.Cylinder
			p.CanQuery=true
			if x==Camp.target[1] then table.insert(target,p) end
		end
	end
	-- straw dummies and the sprint lane's rails
	local straw=rgb(205,176,96)
	for _,p in Camp.dummies do
		post(p[1],p[2],5.4,1.5,straw)
		box("Arms",p[1]-2.2,p[2]-.4,4.4,.8,.8,straw,false,M.Fabric,3.6)
	end
	for _,x in {Camp.track[1]-16,Camp.track[1]+16} do
		for z=215,425,14 do post(x,z,3.5,.7) end
	end
	-- fighting pits
	for _,p in Camp.pits do
		local n=math.round(p[3]*.8)
		for i=2,n-2 do
			local a=p[4]+i*2*pi/n
			local x,z=p[1]+math.cos(a)*p[3],p[2]+math.sin(a)*p[3]
			local h=if p[3]>40 then 4 else 3
			make(parent,"RingLog",V(3,h,2*pi*p[3]/n+.4),CFrame.lookAt(at({x,z},h/2),at({p[1],p[2]},h/2))*A(0,pi/2,0),if i%2==0 then log else dark,true)
		end
	end
	waitFor(.01)
	-- rope towers and their bridges
	local rows={{290,300},{345,300},{400,300},{455,300},{505,300},{318,370},{373,370},{428,370},{483,370}}
	for n,p in rows do
		for _,q in {{0,0},{16,0},{0,16},{16,16}} do post(p[1]+q[1],p[2]+q[2],40,1.8) end
		for _,y in {15,30} do
			box("Platform",p[1]-1,p[2]-1,18,18,1.2,plank,true,M.WoodPlanks,y)
			local m=rows[n+1]
			if m and m[2]==p[2] then
				for _,k in {5,11} do
					beam("Bridge",at({p[1]+16,p[2]+k},y+1),at({m[1],m[2]+k},y+1),.5,rope,M.Fabric)
					beam("Handrail",at({p[1]+16,p[2]+k},y+5),at({m[1],m[2]+k},y+5),.35,rope,M.Fabric)
				end
			end
		end
		if n<=5 then
			for _,k in {-4,0,4} do beam("Rope",at({p[1]+8+k,p[2]-1},30),at({p[1]+8+k*2.4,p[2]-16}),.35,rope,M.Fabric) end
		end
	end
	-- climbing wall, platform, crawling net, mud hill
	wall(40,318,190,18)
	for i=0,15 do beam("Rope",at({50+i*11.5,318},18),at({50+i*11.5,306}),.4,rope,M.Fabric) end
	box("Deck",630,130,130,50,10,log,true,M.WoodPlanks)
	box("Step",612,146,18,16,5,plank,true,M.WoodPlanks)
	for _,z in {132,178} do
		for x=632,758,42 do post(x,z,36,1.8) end
		for _,y in {22,35} do beam("Rail",at({632,z},y),at({758,z},y),1.2,dark) end
	end
	for i=0,14 do beam("Net",at({290+i*10,240},3),at({290+i*10,262},3),.3,rope,M.Fabric) end
	for _,z in {240,251,262} do beam("Net",at({290,z},3),at({430,z},3),.3,rope,M.Fabric) end
	mound(490,245,26,10)
	-- outside the fence
	for _,p in {{180,850,50,24},{420,850,58,28},{500,920,46,22},{660,840,36,17}} do mound(table.unpack(p)) end
	patch(600,630,90,30,rgb(93,138,150),M.Slate,1)
	wall(596,662,100,7)
	wall(596,626,100,7)
	tent(720,632,40,30,20,rgb(79,90,82))
	tent(766,640,40,30,22,rgb(79,90,82))
	for _,q in {{0,0},{18,0},{0,18},{18,18}} do post(-50+q[1],14+q[2],42,1.8) end
	box("Watchtower",-52,12,22,22,2,plank,false,M.WoodPlanks,40)
	tent(-54,10,26,26,12,rgb(79,90,82),50)
	-- The pines hide the ground's edge: thick behind the camp, one row deep where only the road's end shows.
	local random=Random.new(7)
	local function tree(x,z,h)
		local trunk=post(x,z,h*.75,2.2,rgb(138,82,54))
		trunk.CastShadow=false
		local crown=make(parent,"Pine",V(h*.4,h*.66,h*.4),C(at({x,z},h*.66)),rgb(47,74,43):Lerp(rgb(66,96,56),random:NextNumber()),false,M.Grass)
		crown.CastShadow=false
		local mesh=Instance.new("SpecialMesh")
		mesh.MeshType=Enum.MeshType.Sphere
		mesh.Parent=crown
	end
	for row=0,3 do
		for i=0,49 do tree(400-G+20+i*40+random:NextNumber(-14,14),1010+row*62+random:NextNumber(-20,20),random:NextNumber(95,130)) end
	end
	for _,side in {-1,1} do
		for i=0,59 do -- either side, clear of the roads
			local z=-640+i*28
			if z<-225 or z>5 and (z<725 or z>805) then tree(400+side*(G-30-i%2*48),z,random:NextNumber(85,115)) end
		end
	end
	for i=0,99 do tree(400-G+20+i*20,-560-i%2*60+random:NextNumber(-15,15),random:NextNumber(85,115)) end
	for _=1,30 do tree(random:NextNumber(890,1250),random:NextNumber(20,560),random:NextNumber(40,66)) end
	return target
end

return function(world,waitFor,animate)
	local scene={origin=O,ring=Camp.at(Camp.pits[1])}
	local camp=Instance.new("Model")
	camp.Name="Black Ant Empire • Training Camp"
	camp.Parent=world
	local mine=build(camp,waitFor)
	scene.target=mine[#mine]
	-- A point of the drawing, from the camp's middle.
	local function G(x,z,y) return Camp.at({x,z},y)-O end

	-- 199 recruits at their exercises. You are the 200th.
	local crowd,runners,sparring,shooters={},{},{},{}
	local function recruit(x,z,turn,y)
		local a=actor(camp,Heroes.byId.ace,C(O+G(x,z,y))*A(0,turn or 0,0))
		table.insert(crowd,a)
		if #crowd%12==0 then waitFor(.01) end
		return a
	end
	for i=0,109 do recruit(320+i%22*10.4,84+i//22*16,pi) end
	for i=0,17 do
		if 577+i*11~=Camp.target[1] then table.insert(shooters,recruit(577+i*11,437)) end
	end
	for i=0,9 do recruit(638+i%5*24,294+i//5*32,.9) end
	for i=0,15 do table.insert(runners,recruit(314+i%8*28,464)) end
	for i=0,8 do recruit(({298,353,408,463,513,326,381,436,491})[i+1],if i<5 then 308 else 378,i,if i%2==1 then 16.2 else 31.2) end
	for i=0,7 do recruit(55+i*23,308) end
	for i=0,8 do recruit(246+i%3*9,470+i//3*12,pi+i) end
	for i=0,7 do recruit(620+i%4*36,82+i//4*18,i) end
	for i=2,4 do
		local p=Camp.pits[i]
		for _,k in {-12,8} do
			table.insert(sparring,recruit(p[1]+k,p[2],-pi/2))
			table.insert(sparring,recruit(p[1]+k+5,p[2],pi/2))
		end
	end

	local sergeant=actor(camp,Heroes.byId.captain,C(O+G(Camp.spawn[1],Camp.spawn[2]+12))*A(0,pi,0))
	local head=sergeant.model:FindFirstChild("Head",true) or sergeant.model.PrimaryPart
	local mouth=C(head.Position)*sergeant.at.Rotation*C(.24,-.24,-.86)
	make(sergeant.model,"Cigarette",V(.11,.11,.85),mouth,pale)
	make(sergeant.model,"Ember",V(.12,.12,.12),mouth*C(0,0,-.45),red).Material=M.Neon
	local shoulder=C(head.Position)*sergeant.at.Rotation*C(-1,-.55,0)*A(1.1,0,0)
	make(sergeant.model,"Haft",V(.2,3.7,.2),shoulder,dark)
	make(sergeant.model,"Maul",V(1.7,.9,.9),shoulder*C(0,1.85,0),iron)
	-- Reuse the dressed sergeant, including the cigarette and shoulder hammer.
	function scene.portrait()
		local copy=sergeant.model:Clone()
		copy:PivotTo(sergeant.at:ToObjectSpace(sergeant.model:GetPivot()))
		local focus=sergeant.at:PointToObjectSpace(head.Position)-Vector3.yAxis*.12
		return copy,CFrame.lookAt(focus+V(1.4,.35,-4.1),focus)
	end
	-- The sergeant runs on ahead through these points, then turns to wait for you.
	local leading=0
	function scene.lead(...)
		leading+=1
		local mine,path=leading,{...}
		task.spawn(function()
			for _,p in path do
				local goal=O+G(p[1],p[2])
				while world.Parent and leading==mine do
					local from=sergeant.at.Position
					local left=V(goal.X-from.X,0,goal.Z-from.Z)
					local step=22*task.wait()
					if left.Magnitude<=step then break end
					local to=from+left.Unit*step
					move(sergeant,face(V(to.X,O.Y+.2*math.abs(math.sin(os.clock()*11)),to.Z),goal))
				end
			end
			local char=game.Players.LocalPlayer.Character
			local root=char and char.PrimaryPart
			if world.Parent and leading==mine and root then
				local p=sergeant.at.Position
				local on=V(p.X,O.Y,p.Z)
				if (root.Position-on).Magnitude>1 then move(sergeant,face(on,root.Position)) end
			end
		end)
	end

	local training=true
	task.spawn(function()
		while world.Parent and training do
			for _=1,2 do
				local a=shooters[math.random(#shooters)].at.Position
				tracer(camp,a+V(0,2.4,-1),V(a.X,O.Y+3,Camp.at(Camp.target).Z))
			end
			task.wait(.15)
		end
	end)
	task.spawn(function()
		while world.Parent and training do
			local now=os.clock()
			for i,a in runners do -- up the lane between two walls and back
				local k=(now*13+i*41)%180
				local up=k<90
				move(a,C(O+G(314+(i-1)%8*28+(if i>8 then 4 else -4),464+(if up then k else 180-k),.25*math.abs(math.sin(now*9+i))))*A(0,if up then 0 else pi,0))
			end
			for i,a in sparring do -- a lunge each in turn
				a.home=a.home or a.at
				local pair=(i+1)//2
				move(a,a.home*C(0,0,-1.6*math.max(0,math.sin(now*4+pair*2+(i%2)*pi))))
			end
			task.wait(.1)
		end
	end)
	function scene.shot(from,to)
		tracer(camp,from,from+(to-from).Unit*math.min((to-from).Magnitude,85))
	end

	local cam=workspace.CurrentCamera
	local function view(a,b) cam.CFrame=CFrame.lookAt(O+a,O+b) end
	-- The Shellrazer stops broadside to the gate, so that its ramp, at its left and behind its middle, comes down through it.
	local ramp=require(RS.Shared.ShellrazerSpec).ramp
	local dock=G(Camp.gate[1]+ramp.rear*ramp.scale,-100)
	local along=A(0,-pi/2,0)
	-- From its own space (it looks down -Z) to the camp's.
	local function L(x,y,z) return dock+along:VectorToWorldSpace(V(x,y,z)) end
	local turtle,rig
	local frames={}
	local function pose(z,drop,motion)
		rig.pose(C(O+L(0,0,z))*along,frames,os.clock(),-z,motion,0,drop)
		workspace:BulkMoveTo(rig.parts,frames,Enum.BulkMoveMode.FireCFrameChanged)
	end
	function scene.arrive()
		training=false
		leading+=1
		table.insert(crowd,100,actor(camp,Heroes.byId.ace,C(O+G(Camp.spawn[1],Camp.spawn[2]))))
		for _,p in mine do p:Destroy() end
		for i,a in crowd do move(a,C(O+G(430+((i-1)%25-12)*10,82+(i-1)//25*14))*A(0,pi,0)) end
		move(sergeant,C(O+G(422,58))*A(0,-pi/2,0))
		local sound=Instance.new("Sound")
		sound.SoundId="rbxassetid://98178763992442"
		sound.Parent=world sound:Play()
		local unused
		-- Avoid runtime mesh transcoding during the cutscene. Stage off-world
		-- so no deck colliders or unposed parts enter the physics scene.
		turtle,unused,rig=require(RS.Shared.Shellrazer).build(false,nil,false,false,false,true)
		rig.pose(C(O+L(0,0,130))*along,frames,os.clock(),-130,1,0,0)
		for i,p in rig.parts do
			p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
			p.CFrame=frames[i]
		end
		turtle.Parent=world
		animate(15,function(t)
			pose(130*(1-t),0,1)
			view(L(-109,36,-89),L(0,36,104*(1-t)))
		end)
		pose(0,0,0)
	end
	local hero
	local stride={}
	local top=L(-ramp.hinge*ramp.scale,ramp.surface*ramp.scale,ramp.rear*ramp.scale)
	local bottom=L(-(ramp.hinge+ramp.reach)*ramp.scale,0,ramp.rear*ramp.scale)
	local post=G(428,58)
	local function walk(b,seconds,eye)
		local start=hero.at.Position-O
		local way=V(b.X-start.X,0,b.Z-start.Z)
		animate(seconds,function(t)
			local at=start:Lerp(b,t)+Vector3.yAxis*(.18*math.abs(math.sin(t*seconds*8)))
			move(hero,face(O+at,O+at+way)*A(0,0,.035*math.sin(t*seconds*8)))
			local hip=hero.offset.Position.Y*.68
			for _,leg in stride do
				local swing=.37*math.sin(t*seconds*8)*leg.sign
				leg.part.CFrame=hero.at*C(0,hip,0)*A(swing,0,0)*C(0,-hip,0)*leg.rest
			end
			view(at+eye,at+V(0,2,0))
		end)
	end
	function scene.introduce(h)
		for _,a in crowd do salute(a,true) end
		hero=actor(world,h,C(O+top))
		for _,p in hero.model:GetDescendants() do
			if p:IsA("BasePart") and (p.Name=="Leg" or p.Name=="Shin" or p.Name=="Foot" or p.Name=="Ankle" or p.Name=="Knee") then
				local rest=hero.at:ToObjectSpace(p.CFrame)
				table.insert(stride,{part=p,rest=rest,sign=if rest.X>0 then 1 else -1})
			end
		end
		animate(6,function(t) pose(0,t,0) view(L(-102,43,155),L(-62,35,19)) end)
		walk(bottom,14,V(-12,5,-12))
		walk(post,4,V(-11,4,-3))
		move(hero,face(hero.at.Position,sergeant.at.Position))
		view(post+V(-2,4,10),post+V(-2,2,0))
		salute(hero,true) waitFor(2)
		salute(sergeant,true) waitFor(2)
		salute(hero,false) salute(sergeant,false)
		for _,a in crowd do salute(a,false) end
	end
	-- Moves the whole crowd, 12 times a second. to(i, a, t): where recruit i stands, and what it looks at.
	local function formation(seconds,shot,to)
		local last=-1
		for _,a in crowd do a.start=a.at.Position-O end
		view(table.unpack(shot))
		animate(seconds,function(t)
			if t-last<1/(seconds*12) and t<1 then return end
			last=t
			for i,a in crowd do
				local at,look=to(i,a,t)
				local flat=V(look.X-at.X,0,look.Z-at.Z)
				at+=Vector3.yAxis*(.16*math.abs(math.sin(t*seconds*6+i)))
				move(a,if flat.Magnitude>.05 then face(O+at,O+at+flat) else C(O+at)*a.at.Rotation)
			end
		end)
	end
	-- Four rows about Trevor's logs, open at the gap: the front half of the parade takes one side, the back half the other.
	function scene.arena()
		hero.model.Parent=world
		move(hero,C(O+V(0,-200,0)))
		local ring=scene.ring-O
		formation(22,{ring+V(30,90,110),ring+V(10,0,0)},function(i,a,t)
			local j,side=(i-1)%100,if i<=100 then 1 else -1
			local row=j//25
			local from=V(a.start.X-ring.X,0,a.start.Z-ring.Z)
			local a0=math.atan2(from.Z,from.X)
			local a1=side*(.35+(j%25)/24*(pi-.4))
			-- They close in first and go round after, so nobody cuts across the ring.
			local r=62+row*6+(from.Magnitude-62-row*6)*(1-t)^3
			local angle=a0+(a1-a0)*t
			return ring+V(math.cos(angle)*r,0,math.sin(angle)*r),ring
		end)
		view(ring+V(4,5,10),ring+V(0,2,0))
	end
	function scene.depart()
		hero.model.Parent=world
		move(hero,C(scene.ring+V(0,0,9)))
		walk(G(262,118),4,V(10,6,9))
		walk(bottom,9,V(10,6,9))
		walk(top,14,V(-12,6,-11))
		hero.model:Destroy()
		animate(6,function(t) pose(0,1-t,0) view(L(-114,35,136),L(-45,32,19)) end)
		local function slot(i) return L(((i-1)%10-4.5)*4,0,77+(i-1)//10*4) end
		formation(16,{L(-108,86,195),L(-10,18,67)},function(i,a,t)
			local door=G(Camp.gate[1]+((i-1)%13-6)*4,0)
			local goal=slot(i)
			if t<.6 then return a.start:Lerp(door,t/.6),door end
			return door:Lerp(goal,(t-.6)/.4),if t==1 then goal+L(0,0,-9)-dock else goal
		end)
		local last=-1
		animate(17,function(t)
			pose(-t*145,0,1)
			view(L(-127,84,122-t*130),L(0,23,41-t*145))
			if t-last<1/(17*12) and t<1 then return end
			last=t
			for i,a in crowd do
				move(a,C(O+slot(i)+L(0,0,-145*t)-dock+V(0,.22*math.abs(math.sin(t*130+i)),0))*along*A(0,0,.04*math.sin(t*65+i)))
			end
		end)
	end
	return scene
end
