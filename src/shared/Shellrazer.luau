-- Local units are five studs on the juvenile. Nose points down -Z.
local R = {}
local spec=require(script.Parent.ShellrazerSpec)
-- Each rig has its own boarding dimensions.
local bounds = require(script.Parent.ShellrazerBounds)
local Beasts = require(script.Parent.Beasts)
local Wind = require(script.Parent.Wind)
local generated = if game:GetService("RunService"):IsClient() then require(script.Parent.ShellrazerMeshes) else {}

-- Import each GLB as separate MeshParts with its original node names.
-- Resolve the entire set before hiding any geometry so partial imports stay usable.
local function resolveBank(adult, bankName, layouts)
	local key = adult and "Adult" or "Juvenile"
	local bank = game:GetService("ReplicatedStorage"):FindFirstChild(bankName)
	local source = bank and bank:FindFirstChild(key)
	if not source then return nil end
	local meshes = {}
	for _,item in source:GetDescendants() do
		if item:IsA("MeshPart") then meshes[item.Name] = item end
	end
	for id in layouts[key] do
		if not meshes[id] then
			warn("Missing Shellrazer mesh", key, id)
			return nil
		end
	end
	return meshes, layouts[key]
end

local function imported(adult)
	local key = adult and "Adult" or "Juvenile"
	if generated[key] then return generated[key], bounds[key] end
	return resolveBank(adult, "ShellrazerMeshes", bounds)
end
local V, C, A, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local sin, cos, pi = math.sin, math.cos, math.pi
local wood, timber, iron, pin, rope = rgb(155,99,52),rgb(85,49,30),rgb(51,60,65),rgb(149,158,149),rgb(218,177,105)
local ink, ivory, gold = rgb(32,34,23),rgb(247,222,161),rgb(243,158,44)
local function pivot(p,r)
	return C(p)*r*C(-p)
end

-- Optional adult cosmetics are independent so the unadorned animal remains available.
-- beast: a name in Beasts.kinds, to put that animal under the adult's towers instead.
-- delivery: it brings troops, down a ramp on its right. A beast that does is sized so its ramp is just where a juvenile's
-- is (TurtleRun), or that many times bigger if delivery is a number.
local ADULT_RAMP = 15.15 -- an adult's ramp surface, in units
function R.build(adult, cosmetics, lobby, elder, delivery, partsOnly, beast)
	local animal = beast and Beasts.bodies[beast]
	assert(not beast or (animal and adult and not elder), "a beast carries the adult's towers")
	local e=spec.elder
	local nose=bounds.Adult.jaw[1]+bounds.Adult.jaw[4]/2-e.shorten
	local tail=bounds.Adult.tail[4]/2-bounds.Adult.tail[1]
	local u = elder and e.length/(nose+tail) or adult and 10 or 5
	if beast and delivery then
		u=spec.ramp.surface*spec.ramp.scale/ADULT_RAMP*(type(delivery)=="number" and delivery or 1)
	end
	local faceShift=elder and V(0,-e.lower,e.shorten) or Vector3.zero
	local eyeScale=elder and e.eye or 1
	local m = Instance.new("Model")
	m.Name = beast or elder and "Elder Shellrazer" or adult and "Adult Shellrazer" or "Juvenile Shellrazer"
	local parts, home, groups, motions = {}, {}, {}, {}
	local group = "body"
	-- Match the Blender shoulder height and dome while keeping the toes grounded.
	local lift = 4.5
	local dome = adult and 2.35 or 2
	local offset = lift
	local function put(name,size,cf,color,solid,shape)
		cf += V(0,offset,0)
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame = name,size*u,cf.Rotation+cf.Position*u
		p.Color, p.Anchored, p.CanCollide = color,true,solid == true
		p.CanTouch, p.CastShadow = false, solid == true
		p.TopSurface,p.BottomSurface = Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
		p.Material = if name == "Eye" or name == "Pupil" then Enum.Material.SmoothPlastic else Enum.Material.Concrete -- matte, but for wet eyes
		if shape then p.Shape = shape end
		p.Parent = m
		table.insert(parts,p)
		table.insert(home,p.CFrame)
		table.insert(groups,group)
		return p
	end
	local function oval(name,size,cf,color,solid)
		return put(name,size,cf,color,solid,Enum.PartType.Ball)
	end
	local function rod(name,a,b,w,h,color,solid)
		return put(name,V(w,h,(b-a).Magnitude),CFrame.lookAt((a+b)/2,b),color,solid)
	end
	local skin = adult and rgb(101,130,65) or rgb(135,164,79)
	local shade = adult and rgb(72,99,52) or rgb(99,131,61)
	local shell = rgb(41,71,42)
	local scute = adult and rgb(66,99,53) or rgb(83,121,56)
	local meshes, layout
	if not partsOnly then meshes,layout=imported(adult) end
	if beast then -- the adult's towers (capitals), on another animal
		local key=Beasts.kinds[beast]
		local skin=generated[key]
		if meshes and skin then
			local towersOnly,all={},table.clone(meshes)
			for id,b in layout do if id:match("^%u") then towersOnly[id]=b end end
			for id,piece in animal.pieces do
				towersOnly[id],all[id]=Beasts.bounds[key][piece.mesh],skin[piece.mesh]
			end
			meshes,layout=all,towersOnly
		else
			meshes,layout=nil,nil
		end
	end
	local layered = meshes and not beast and meshes.shin0
	if elder and meshes and not layered then meshes,layout=nil,nil end
	if layered then
		layout = table.clone(layout)
		for i=0,3 do layout["shin"..i]=layout["foot"..i] end
		for _,s in {-1,1} do
			layout["look"..s]=layout["eye"..s]
			layout["lid"..s]=layout["eye"..s]
		end
	end
	local legs, eyes = {}, {}
	local seed = math.random()*31
	m:SetAttribute("ShellrazerMeshSource", if meshes and generated[adult and "Adult" or "Juvenile"] then "Blender" elseif meshes then "Imported" else "Parts")
	local drop = .2*((adult and 9 or 10)+dome-4.85)
	local crown = (adult and 9 or 10) + dome - drop
	local width = adult and 6.5 or 6
	local extendRear = lobby and not adult
	local floors = {}
	cosmetics = adult and cosmetics or {}
	local neck, jaw
	if beast then
		animal.parts(function(id,name,size,cf,color,solid,ball)
			group,offset=id,0
			put(name,size,cf,color,solid,ball and Enum.PartType.Ball or nil)
		end,beast)
	else
		oval("Body",V(1.12,.8,1.12),C(0,4,0),shell)
		oval("Plastron",V(width*1.95,5.7,15.3),C(0,4.17,0),rgb(188,151,88),true)
		oval("Carapace",V(width*1.94,crown-3.1,15.6),C(0,(crown+3.1)/2,0),shell,true)
		for i=0,15 do
			local a = i*pi/8
			local f = C(sin(a)*(width-.48),4.85,7.48*cos(a))*A(0,a,0)
			put("Rim",V(2.33+.65*sin(a)^2,.81,1.05),f*A(.18,0,0),i%2==0 and scute or shade,true)
			if cosmetics.spikes and i%2==0 then
				put("Spine",V(.64,.64,.64),f*C(0,.51,.28)*A(.78,0,.78),ivory)
			end
		end
		for j,n in {14,10,6} do
			local b = .24+(j-1)*.42
			for i=1,n do
				local a = (i+j*.5)*2*pi/n
				local f = C(width*.953*cos(b)*sin(a),5+(crown-5)*sin(b),7.68*cos(b)*cos(a))*A(0,a,0)*A(-b,0,0)
				put("Scute",V((2.67+.62*sin(a)^2)*cos(b)*14/n,2.05,.54),f,i%3==0 and shade or scute,true)
			end
		end
		oval("Crown",V(6,.87,7),C(0,crown-.38,0),scute,true)
		group="tail"
		rod("Tail",V(0,4,6),V(0,2.9,9.7),1.34,1.25,shade)
		rod("TailTip",V(0,3,9.25),V(0,2.4,12),.64,.59,skin)
		for i=0,3 do
			offset=lift
			group="hip"..i
			local side = i%2==0 and -1 or 1
			local x,z = side*(adult and 4.18 or 3.68),i<2 and -4.28 or 4.45
			legs[i]={hip=V(x,9.35,z),ankle=V(x,1.22,z-.156)}
			oval("Haunch",V(3.5,5.66,3.65),C(x,2.91,z),shade)
			offset=0
			group="shin"..i
			put("Shin",V(2.35,5.15,2.35),C(x,3.55,z)*A(0,-side*.12,0),skin)
			group="foot"..i
			oval("Foot",V(3,1.7,3.35),C(x,.85,z-.18),skin)
			for k=-1,1 do
				put("Claw",V(.59,.65,.85),C(x+k*.82,.4,z-1.59+.26*k*k)*A(.17,-k*.32,0),ivory)
			end
			offset=lift
			group="hip"..i
			if i<2 or cosmetics.armor then
				put("Pauldron",V(.52,1.92,2.5),C(x+side*1.42,3.57,z)*A(0,0,side*.21),cosmetics.armor and iron or scute)
				for _,s in {-1,1} do
					put("Stud",V(.24,.28,.28),C(x+side*1.72,3.65,z+s*.76),pin)
				end
			end
		end
		group="neck"
		neck = V(0,3.35+lift,-6)
		jaw = V(0,8.13+lift+1.65,-13.47)+faceShift
		oval("Throat",V(3.7,4.45,7.9),C(0,3.93,-8.31)*A(.31,0,0),skin)
		oval("Neck",V(3.1,10.1,3.55),C(0,6.82,-11.87)*A(-.55,0,0),skin)
		offset=lift+1.65
		group="head"
		put("Crown",V(2.88,1.23,3.72),C(0,9.59,-13.53),skin)
		oval("Cheek",V(2.93,2.4,3.1),C(0,8.97,-12.96),skin)
		put("Smile",V(2.86,.06,1.39),C(0,8.96,-14.72)*A(-.08,0,0),ink)
		for _,s in {-1,1} do
			rod("SmileCorner",V(s*1.445,8.14,-13.47),V(s*1.445,9.02,-14.08),.05,.06,ink)
			put("Brow",V(.5,cosmetics.brows and .72 or .39,2.6),C(s*1.4,10.04,-12.72)*A(-.18,0,0),skin)
			if cosmetics.scars then
				for k=0,1 do
					put("Scar",V(.1,.75,.11),C(s*1.58,9.1,-13.74+k*.33)*A(.5,0,0),rgb(195,149,99))
				end
			end
			local eye=meshes and V(s*1.85,9.9,-12.84) or V(s*1.43,9.61,-12.96)
			if not layered then
				group="eye"..s
				put("Eye",V(.12,.63,1.69),C(eye),ivory)
				group="look"..s
				put("Pupil",V(.08,.48,.43),C(eye+V(s*.09,0,-.31)),ink)
				group="lid"..s
				put("Lid",V(.07,.63,1.69),C(eye-V(s*.04,0,0)),skin)
			end
			group="head"
		end
		group="jaw"
		put("Jaw",V(2.78,.86,2.42),C(0,8.49,-14.16),skin)
		put("Tongue",V(1.93,.05,1.38),C(0,8.92,-14.43),rgb(166,67,58))
	end

	if elder then
		for i,p in parts do
			local id=groups[i]
			local eye=id:match("^eye") or id:match("^look") or id:match("^lid")
			if eye or id=="head" or id=="jaw" then
				if eye then p.Size*=V(1,e.eye,e.eye) end
				home[i]+=faceShift*u
				p.CFrame=home[i]
			elseif p.Name=="Neck" then
				p.Size*=V(1,.7,1)
				home[i]+=faceShift*(u*.5)
				p.CFrame=home[i]
			end
		end
	end
	local towers, spans = {}, {}
	offset=0
	local deck = crown+.48+lift
	local ramp=spec.ramp
	if adult then
		ramp={edge=elder and 1.35 or 1.655, rear=elder and 5.55 or 5, surface=deck+.12,
			hinge=7, reach=19.2, leaves=6, width=1.25}
		if beast and delivery then
			assert(math.abs(ramp.surface-ADULT_RAMP)<1e-6,"ADULT_RAMP is out of date")
			local k=ramp.surface/spec.ramp.surface
			ramp.hinge,ramp.reach,ramp.width=spec.ramp.hinge*k,spec.ramp.reach*k,spec.ramp.width*k
		end
	end
	local battle=not lobby and not delivery
	local function tower(id,x,z,w,levels,top,flag,lower)
		local deck=deck-(lower or 0)
		top+=lift+dome-drop
		if extendRear and id=="Rear" then
			top=deck+5*(top-deck)/levels
			levels=5
		end
		local at = V(x,deck,z)
		towers[id]={at=at,w=w,top=top,levels=levels}
		group=id
		local drop = math.max(.3,(crown-5)*(1-math.sqrt(math.max(0,1-(x/width)^2-(z/7.8)^2)))+.49-(lower or 0))
		for _,s in {-1,1} do
			local mount=C(at)*C(s*w*.28,-drop,0)
			put("Anchor",V(.83,.38,1.13),mount,iron)
			put("Hinge",V(.97,.44,.44),mount*C(0,.27,0),pin,false,Enum.PartType.Cylinder)
			put("Strap",V(.45,drop,.61),mount*C(0,drop*.5+.15,0),timber)
			put("Buckle",V(.62,.29,.78),mount*C(0,drop-.12,0),iron)
		end
		local taper=if not elder then 0 elseif id=="Keep" then .49 elseif lower then .1 else .19
		towers[id].taper=taper
		local function breadth(i) return w-taper*i end
		local rise=(top-deck)/levels
		if not elder then
			for _,s in {-1,1} do
				for _,r in {-1,1} do
					local post=C(at)*C(s*(w/2-.16),0,r*(w/2-.16))
					put("Post",V(.21,top-deck+.5,.21),post*C(0,(top-deck)/2,0),timber,true)
					for _,y in {.28,top-deck-.27} do
						put("Lashing",V(.28,.24,.28),post*C(0,y,0),rope)
					end
				end
			end
		end
		do
			for level=0,levels do
				local y=deck+rise*level
				local w=breadth(level)
				if elder then
					local cap=level==levels
					-- A broad timber plinth steps back at each storey. Open bays
					-- on all four sides leave the bridge entrances clear.
					put("Cornice",V(w+.18,.14,w+.18),C(x,y-.14,z),timber)
					for k=0,3 do
						local side=C(x,y,z)*A(0,k*pi/2,0)
						local edge=side*C(0,0,w/2)
						put("BrassTrim",V(w+.12,.055,.09),edge*C(0,-.09,.055),gold)
						if cap then
							for j=-1,1 do
								put("Merlon",V(w*.19,.34,.2),edge*C(j*w*.35,.26,0),scute)
							end
						else
							local r=breadth(level+1)/2-.12
							local post=side*C(r,0,r)
							put("Post",V(.19,rise,.19),post*C(0,rise/2,0),timber,true)
							for _,h in {.22,rise-.32} do
								put("Collar",V(.24,.17,.24),post*C(0,h,0),iron)
							end
							for _,s in {-1,1} do
								local bay=side*C(s*r*.76,0,r)
								put("Bulwark",V(r*.5,rise*.57,.14),bay*C(0,rise*.28,0),wood)
								put("Sill",V(r*.53,.11,.19),bay*C(0,rise*.57,0),timber)
							end
						end
					end
				end
				local floor = put("Deck",V(w,.24,w),C(x,y,z),wood,true)
				local socket=Instance.new("Attachment")
				socket.Name=id..(level==levels and "_Roof" or "_Floor"..(level+1))
				socket.Position=V(0,floor.Size.Y/2,0)
				socket:SetAttribute("ClearWidth",(w-.6)*u)
				socket:SetAttribute("ClearHeight",((top-deck)/levels-.24)*u)
				socket.Parent=floor
				if level<levels then
					floors[socket.Name]={part=floor,group=id,socket=socket}
				end
				for _,s in {-1,1} do
					put("Beam",V(.21,.31,w+.24),C(x+s*(w/2-.23),y-.09,z),timber)
					if id=="Keep" and not lobby and not elder then
						put("Parapet",V(.19,.66,w*.62),C(x+s*w/2,y+.39,z),scute,true)
					end
				end
			end
		end
		if id=="Keep" and not lobby and not elder then
			-- Overhanging crenellations frame the roof without filling its socket.
			for i=0,3 do
				local edge=C(x,top,z)*A(0,i*pi/2,0)*C(0,0,w/2)
				put("Cornice",V(w+.35,.32,.39),edge,timber)
				for k=-1,1 do
					put("Merlon",V(.63,.58,.29),edge*C(k*1.43,.37,0),scute)
				end
			end
		end
		if flag then
			local pole=V(x-breadth(levels)*.39,top,z+breadth(levels)*.39)
			put("Mast",V(.106,2.32,.106),C(pole)*C(0,1.1,0),timber)
			towers[id].pole=pole
			group=id.."Flag"
			put("Banner",V(.09,1.14,1.84),C(pole)*C(0,1.56,.92),rgb(179,53,37))
			put("Crest",V(.13,.46,.46),C(pole)*C(0,1.56,.92)*A(.78,0,0),gold)
			for _,s in {-1,1} do
				put("Antenna",V(.13,.35,.072),C(pole)*C(0,1.89,.92+s*.22)*A(s*.57,0,0),gold)
			end
		end
	end
	local hinge, leaf
	local flank=delivery and 1 or -1
	local function boardingBridge()
		-- Slide the bearing to the shell rim. Six stacked leaves telescope
		-- outward as the bridge falls. Local +Y is along the planks.
		hinge=V(flank*(ramp.edge+.505),ramp.surface,ramp.rear)
		local length=math.sqrt(ramp.surface^2+ramp.reach^2)
		leaf=length/ramp.leaves
		group="Slide"
		local extension=ramp.hinge-ramp.edge
		put("Landing",V(extension,.18,ramp.width),C(hinge-V(flank*extension/2,.09,0)),wood,true)
		put("HingePin",V(ramp.width+.24,.28,.28),C(hinge)*A(0,pi/2,0),iron,false,Enum.PartType.Cylinder)
		for k=0,ramp.leaves-1 do
			group="Leaf"..k
			local f=C(hinge)*C(flank*(.09+.22*k),0,0)
			put("BoardingBridge",V(.18,leaf,ramp.width),f*C(0,leaf/2,0),wood,true)
			for j=1,6 do
				put("PlankSeam",V(.19,.03,ramp.width),f*C(0,leaf*j/7,0),timber)
			end
			for _,side in {-1,1} do
				put("Rail",V(.21,leaf,.12),f*C(0,leaf/2,side*(ramp.width/2-.06)),iron)
			end
			put("Strap",V(.2,.13,ramp.width),f*C(0,.15,0),iron)
		end
	end
	local function bridge(a,b,upper)
		local t=towers[a]
		local delta=towers[b].at-t.at
		local v=V(delta.X,0,delta.Z).Unit
		local edge=math.max(math.abs(v.X),math.abs(v.Z))
		local from=t.at+v*(t.w*.5/edge-.06)
		local to=towers[b].at-v*(towers[b].w*.5/edge-.06)
		if upper then
			from+=V(0,(t.top-deck)/t.levels,0)
			to+=V(0,(towers[b].top-deck)/towers[b].levels,0)
		end
		local f=CFrame.lookAt((from+to)/2,to)
		local length=(to-from).Magnitude
		group="span"..(#spans+1)
		table.insert(spans,{id=group,a=a,b=b,upper=upper,from=from,to=to,f=f})
		local w=adult and .91 or 1.82
		put("Drawbridge",V(w,.17,length),f,wood,true)
		local n=math.ceil(length/(adult and .55 or .63))
		for i=1,n-1 do
			put("PlankSeam",V(w,.025,.039),f*C(0,.088,length*(i/n-.5)),timber)
		end
		for _,s in {-1,1} do
			local h=w*.41
			local mid=f*V(s*w*.48,h*.67,0)
			for _,r in {-1,1} do
				local endCF=f*C(s*w*.48,0,r*(length/2-.07))
				put("Cleat",V(.11,h*2,.11),endCF,iron)
				rod("Rope",mid,endCF*V(0,h,0),.064,.064,rope)
			end
		end
	end
	if elder then
		tower("Keep",0,0,4.6,4,18.63,true)
		tower("Front",0,-5.55,2.7,3,15.83,true)
		tower("Rear",0,5.55,2.7,3,15.83,true)
		bridge("Keep","Front")
		bridge("Keep","Rear")
		for _,s in {-1,1} do
			local flank=s<0 and "Port" or "Starboard"
			for _,endSign in {-1,1} do
				local id=flank..(endSign<0 and "A" or "B")
				tower(id,s*5.05,endSign*2.15,2.08,2,12.35,false,1.08)
				bridge("Keep",id)
			end
		end
	elseif adult then
		tower("Keep",0,0,3.98,3,18,true)
		tower("Rear",0,5,3.31,3,16.95,true)
		tower("Front",0,-5,2.4,2,14.7)
		for _,s in {-1,1} do
			local id=s<0 and "Port" or "Starboard"
			tower(id.."A",s*4,-2,2.43,2,13.78)
			tower(id.."B",s*4,2,2.43,2,13.78)
			bridge(id.."A",id.."B")
			bridge(id.."A","Front")
			bridge(id.."B","Rear")
		end
		bridge("Keep","Rear")
		bridge("Keep","Front")
	else
		tower("Rear",0,3.82,4.85,2,20,true)
		tower("Front",0,-3.82,4.85,battle and 3 or 2,battle and 24.25 or 19.66)
		bridge("Rear","Front")
		if not lobby then boardingBridge() end
		bridge("Rear","Front",true)
	end

	if adult and not lobby then boardingBridge() end

	-- Stairs share the same motion and pitch as their own tower.
	if lobby or (battle and adult) then
		for id,t in towers do
			group=id
			local levels=t.levels
			local rise=(t.top-t.at.Y)/levels
			local side=(t.at.X<0 or id=="Rear") and -1 or 1
			local lane=5/u
			local run=t.w
			for k=0,levels do
				local z=(k%2==0 and 1 or -1)
				local landing=t.at+V(side*(t.w/2+.5*lane),k*rise,z*run/2)
				-- The landing starts at the ramp end. Centring it there would
				-- put a lip across the last four studs of the climbing lane.
				local pad=landing+V(-side*.3*lane,0,z*(lane*.8-.08))
				put("Landing",V(lane*3.6,.21,lane*1.6),C(pad),wood,true)
				if elder and k>0 then
					-- Reach the inset floor without crossing either stair lane.
					local half=(t.w-t.taper*k)/2
					local inner,outer=half-.75,t.w/2
					local near,far=half-.65,run/2+lane*.8
					local center=t.at+V(side*(inner+outer)/2,k*rise,z*(near+far)/2)
					put("Landing",V(outer-inner,.21,far-near),C(center),wood,true)
				end
				if k<levels then
					local start=landing+V(side*(k%2)*lane,0,0)
					local finish=start+V(0,rise,-z*run)
					rod("Stairs",start,finish,lane,.17,timber,true)
				end
			end
		end
	elseif not adult then
		for _,id in {"Front","Rear"} do
			group=id
			local t=towers[id]
			local rise=(t.top-deck)/t.levels
			for k=0,t.levels-1 do
				local z=t.w*.48*(1-2*(k%2))
				local start=t.at+V(-flank*3,k*rise,z)
				local finish=t.at+V(3,(k+1)*rise,-z)
				rod("Stairs",start,finish,1.39,.16,wood,true)
				for _,p in {start,finish} do
					put("Landing",V(1.48,.2,1.32),C(p),timber,true)
				end
			end
		end
	end

	-- What heroes and creeps climb (Scale.luau): off the meshes' bounds, which the server has too, and the lowest floors, thick
	-- enough to reach down to the back.
	local hide={}
	local function limb(id,b,k)
		table.insert(hide,{group=id,cf=C(V(-b[2],b[3],-b[1])*k*u),half=V(b[5],b[6],b[4])*k*(u/2),round=id=="body" or id=="tail"})
	end
	if beast then
		for id,piece in animal.pieces do
			if id~="howdah" and id~="head" and not id:match("^jaw") and not id:match("^ear") then
				limb(id,Beasts.bounds[Beasts.kinds[beast]][piece.mesh],piece.scale)
			end
		end
	else
		local set,one=bounds[adult and "Adult" or "Juvenile"],V(1,1,1)
		limb("body",set.body,one)
		limb("tail",set.tail,one)
		for i=0,3 do
			limb("hip"..i,set["hip"..i],one)
			limb("shin"..i,set["foot"..i],one) -- its bounds take in the whole lower leg
		end
	end
	for i,p in parts do
		if p.Name=="Howdah" or p.Name=="Deck" and home[i].Position.Y<(deck+.01)*u then
			table.insert(hide,{group=groups[i],cf=home[i]*C(0,p.Size.Y/2-.9*u,0),half=V(p.Size.X/2,.9*u,p.Size.Z/2)})
		end
	end

	if meshes and layout then
		-- Preserve floor sockets and moving colliders beneath the visuals.
		local keep = {Stairs=true, Landing=true, Spine=true, Scar=true}
		local function replaced(id)
			if battle and not adult and (id=="Front" or id=="FrontFlag") then return false end
			if elder and (towers[id] or id:match("Flag$")) then return false end
			if id:match("^eye") and not layered then return false end
			if extendRear and id=="Rear" and not layered then return false end
			if not layered and not beast and id:match("^foot") then return false end
			return layout[id]
		end
		local used=0
		for i,p in parts do
			local id=groups[i]
			local replace=replaced(id) and not keep[p.Name]
			if lobby and (layered and id=="body" or beast and meshes and (id=="body" or id=="tail")) then p.CanCollide=false end -- its mesh is solid there
			if replace and not p.CanCollide and p.Name~="Banner" and p.Name~="Body" then
				p:Destroy()
			else
				if replace then p.Transparency=1 end
				used+=1
				parts[used],home[used],groups[used]=p,home[i],id
			end
		end
		for i=#parts,used+1,-1 do
			parts[i],home[i],groups[i]=nil,nil,nil
		end
		for id,b in layout do
			if not replaced(id) then continue end
			local source=if extendRear and id=="Rear" then "RearFive"
				elseif elder and id=="neck" then "ElderNeck"
				elseif elder and id=="head" then "ElderHead" else id
			local p=meshes[source]:Clone()
			for _,child in p:GetDescendants() do
				if child:IsA("BasePart") or child:IsA("JointInstance") or child:IsA("WeldConstraint") then
					child:Destroy()
				end
			end
			p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
			-- glTF Y-up. Rotate the exported +X nose onto Roblox -Z.
			p.Size=(p:GetAttribute("SectionSize") or V(b[4],b[6],b[5]))*u
			local at=V(-b[2],b[3],-b[1])
			local piece=animal and animal.pieces[id]
			if piece then
				local k=piece.scale
				p.Size*=V(k.Z,k.Y,k.X)
				at*=k
			end
			if extendRear and id=="RearFlag" then at+=V(0,3*4.76,0) end
			local center=p:GetAttribute("CenterOffset") or Vector3.zero
			if elder then
				if id=="jaw" or id=="head" then
					at+=faceShift
				elseif id:match("^eye") or id:match("^look") or id:match("^lid") then
					at+=faceShift
					center*=V(e.eye,e.eye,1)
					p.Size*=V(e.eye,e.eye,1)
				end
			end
			p.CFrame=C(at*u)*A(0,pi/2,0)*C(center*u)
			if lobby and p:GetAttribute("WalkSurface") then
				p.CanCollide,p.CanQuery=true,true
			end
			p.Parent=m
			table.insert(parts,p)
			table.insert(home,p.CFrame)
			table.insert(groups,id)
		end
	end
	for i,p in parts do
		local id=groups[i]
		if id:match("^eye") or id:match("^look") then
			eyes[id]={part=p,size=p.Size}
		end
	end
	local rig={parts=parts,floors=floors,unit=u,spans=spans,ramp=ramp,hide=hide,motions=motions}
	-- Register a prop before the first pose, in studs relative to its floor surface.
	function rig.mount(floor,p,relative)
		p.CFrame=floor.part.CFrame*C(floor.socket.Position)*relative
		p.Parent=floor.part
		table.insert(parts,p)
		table.insert(home,p.CFrame)
		table.insert(groups,floor.group)
	end
	local lastShut=0
	local function aim(v)
		-- Rotate local down onto the link, including lateral body sway.
		return A(math.atan2(-v.Z,-v.Y),0,math.asin(v.X/v.Magnitude))
	end
	-- tuck: 0 standing to 1 shut in its shell on the ground. The head goes in first, then the body sits down, then the legs
	-- fold; standing up runs the other way.
	function rig.pose(base,out,time,distance,moving,hurt,deployed,tuck)
		local function ease(x)
			x=math.clamp(x,0,1)
			return x*x*(3-2*x)
		end
		tuck=tuck or 0
		local inside,sit,fold=ease(tuck/.4),-5.7*ease((tuck-.25)/.45),ease((tuck-.5)/.5)
		local phase=distance/(u*.95)
		local roll=sin(phase)*moving
		local breath=sin(time*1.76)
		local function pulse(t,d)
			if t<=0 or t>=d then return 0 end
			return sin(pi*t/d)^2
		end
		local wince=pulse(time-hurt,.67)
		local yawn=pulse(time%31-7,3.7)*(1-.4*moving)
		local roar=pulse(time%31-20,2.2)
		local open=math.max(yawn*.74,roar)*(1-wince)
		local body=C(0,.064*breath+.11*sin(phase*2)*moving+sit,0)*pivot(V(0,4+lift,0),A(.018*roll,0,.029*roll))
		if beast then
			animal.pose(motions,body,distance/u,time,moving,deployed,flank,beast)
		else
			motions.body=body
			motions.tail=body*C(0,inside,-5.5*inside)*pivot(V(0,4+lift,6),A(.055*breath,.14*roll+.06*sin(time),0))
			if elder then
				-- The long neck magnifies shell pitch. Keep the fused neck and skull
				-- level through each stride while retaining breathing and reactions.
				motions.neck=C(0,.024*breath+sit,0)*pivot(neck,A(.12*open-.13*wince,.038*sin(time*.78),0))
			else
				motions.neck=body*pivot(neck,A(.023*breath+.032*roll+.12*open-.13*wince,.038*sin(time*.78),0))
			end
			motions.head=C(0,-3*inside,10*inside)*motions.neck
			motions.neck=C(0,inside+sit,9*inside)*pivot(V(0,9,-10),A(-.55*inside,0,0))*C(0,-sit,0)*motions.neck -- skull and neck are now fused; face moves with them
			motions.jaw=motions.head*pivot(jaw,A(-open*.81,0,0))
			local function blink(t)
				return ease(t/.07)-ease((t-.11)/.13)
			end
			local clock=(time+seed)%12
			local shut=math.max(blink(clock),blink(clock-3.7),blink(clock-4.05),blink(clock-9),
				ease(wince*3),ease((yawn-.5)*2))
			local gaze=(time+seed)/1.62
			local n=math.floor(gaze)
			local function scan(rate)
				return sin(n*rate)+(sin((n+1)*rate)-sin(n*rate))*ease((gaze-n)*10)
			end
			local sideways,up=scan(2.34),scan(4.91)
			for _,s in {-1,1} do
				-- The original angular white and pupil close down over a matching
				-- skin-coloured profile. Keep the dark socket and brow untouched.
				local z=(.14+.15*s*sideways)*eyeScale
				local squeeze=1-.98*shut
				for _,key in {"eye","look"} do
					local layer=eyes[key..s]
					if lastShut~=shut then
						layer.part.Size=layer.size*V(1,squeeze,1)
						layer.part.Transparency=shut>.985 and 1 or 0
					end
				end
				motions["eye"..s]=motions.head*C(0,-.21*shut*eyeScale,0)
				motions["look"..s]=motions.head*C(0,(-.16*shut+.035*up*squeeze)*eyeScale,z)
				motions["lid"..s]=motions.head*C(-s*(layered and .022 or 0),0,0)
			end
			lastShut=shut
			for i=0,3 do
				local p=(phase/(2*pi)+i%2*.5+math.floor(i/2)*.25)%1
				local swing=math.max(0,(p-.68)/.32)
				local reach=.34*2*pi*.95
				local z=p<.68 and (p-.34)*2*pi*.95 or reach*cos(pi*swing)
				local liftFoot=sin(pi*swing)^2*moving
				local leg=legs[i]
				local h=body*leg.hip
				local a=leg.ankle+V(0,1.05*liftFoot,z*moving)
				if fold>0 then -- hip and ankle move in under the dome
					local side=leg.hip.X<0 and -2.4 or 2.4
					h=h:Lerp(body*V(side,10,leg.hip.Z*.25),fold)
					a=a:Lerp(body*V(side,8.4,leg.hip.Z*.25),fold)
				end
				-- Both knees bend forward. The paw plants flat during stance,
				-- pitches on lift-off and levels out again before contact.
				local d=a-h
				local bend=math.sqrt(math.max(.09,4.32^2-d:Dot(d)/4))
				local knee=(h+a)/2-V(0,d.Z,-d.Y).Unit*bend
				motions["hip"..i]=C(h)*aim(knee-h)*C(-leg.hip)
				motions["shin"..i]=C(a)*aim(a-knee)*C(-leg.ankle)
				local pitch=-.28*sin(2*pi*swing)*liftFoot
				motions["foot"..i]=C(a)*A(pitch,0,0)*C(-leg.ankle)
			end
		end
		for id,t in towers do
			local sway=moving*sin(phase-.41+t.at.Z*.054)
			local f=body*pivot(t.at,A(.014*sway,0,.028*sway))
			motions[id]=if hinge and id=="Rear" and (deployed or 0)>0 then C() else f
			if t.pole then
				-- Its cloth is out along +Z.
				-- shortcut: a distant turtle's baked flag (WarTurtles.client) keeps the way it had; turn it there if anyone sees it at 1,000 studs
				local to=(base*motions[id]):VectorToObjectSpace(Wind.direction())
				motions[id.."Flag"]=motions[id]*pivot(t.pole,A(0,math.atan2(to.X,to.Z)+.24*sin(time*4+t.at.Z),.07*breath))
			end
		end
		if hinge then
			local progress=math.clamp(deployed or 0,0,1)
			local slide=ease(progress/.28)
			local unfold=ease((progress-.24)/.6)
			local dropTime=math.clamp((progress-.25)/.75,0,1)
			local angle=-flank*(pi/2+math.atan2(ramp.surface,ramp.reach))*dropTime^2
			local shift=motions.Rear*C((flank*ramp.hinge-hinge.X)*slide,0,0)
			motions.Slide=shift
			local swing=shift*pivot(hinge,A(0,0,angle))
			for k=0,ramp.leaves-1 do
				motions["Leaf"..k]=swing*C(-flank*.22*k*unfold,leaf*k*unfold,0)
			end
		end
		for _,s in spans do
			local a=motions[s.a]*s.from
			local b=motions[s.b]*s.to
			motions[s.id]=CFrame.lookAt((a+b)/2,b)*s.f:Inverse()
		end
		for id,f in motions do
			motions[id]=base*(f.Rotation+f.Position*u)
		end
		for i,f in home do out[i]=motions[groups[i]]*f end
	end
	if beast then -- its legs are made lying at the origin: stand it up (the towers don't move)
		local frames={}
		rig.pose(C(),frames,0,0,0,-10)
		for i,p in parts do p.CFrame=frames[i] end
	end
	return m,{},rig
end
return R
