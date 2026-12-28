local storage = game:GetService("ReplicatedStorage")
local http = game:GetService("HttpService")
local Rules = require(storage.Shared.WeaponRooms)
local View = {}
local V,C,A,rgb = Vector3.new,CFrame.new,CFrame.Angles,Color3.fromRGB
local iron,brass,wood,dark = rgb(75,87,96),rgb(233,165,66),rgb(128,66,41),rgb(31,35,40)

-- Mount on the outer rail so the hub furniture and stair lanes stay accessible.
local Crew=require(script.Parent.ShellrazerCrew)
local Ui=require(script.Parent.Ui)
local function build(floor,weapon,battle)
	local base,scale=Rules.mount(floor)
	local pieces = {}
	local rotating={}
	local movable=false
	local function part(size,cf,color,round)
		local p = Instance.new("Part")
		p.Name = weapon
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery = true,false,false,false
		p.Size,p.Color = size*scale,color
		p.Material = Enum.Material.Concrete
		if round then p.Shape=Enum.PartType.Cylinder end
		local offset = base*(cf.Rotation+cf.Position*scale)
		p.CFrame = floor.part.CFrame*offset
		p.Parent = floor.part
		pieces[p] = offset
		if movable then rotating[p]=true end
		return p
	end
	part(V(4,.5,3),C(0,.25,0),wood)
	part(V(2,2.4,1.8),C(0,1.7,0),iron)
	part(V(3.6,.35,2.5),C(0,2.8,0),brass)
	local function tube(cf,length,d,color)
		part(V(length,d,d),cf*A(0,math.pi/2,0),color,true)
	end
	local function barrel(x,y,pitch,length,d)
		local pivot=C(x,y,.5)*A(battle and 0 or pitch,0,0)
		tube(pivot*C(0,0,-length/2),length,d,iron)
		tube(pivot*C(0,0,-length),.5,d*1.3,brass)
		tube(pivot*C(0,0,-length-.26),.04,d*.86,dark)
	end
	movable=true
	if weapon=="War Horn" then
		for i=0,5 do tube(C(0,3.55,-i*.65),.7,.8+i*i*.09,brass) end
		tube(C(0,3.55,-3.61),.05,2.65,dark)
	elseif weapon=="Machine Gun" then
		part(V(1.6,1.2,2.7),C(0,3.5,0),dark)
		barrel(0,3.55,0,5,.48)
		movable=false
		part(V(1.6,1.5,2),C(2.55,1,0),wood)
		for i=0,10 do
			local t=i/10
			part(V(.32,.33,.78),C(.9+1.65*t+.42*math.sin(t*math.pi*2),3.62-1.85*t,.4),brass)
		end
	elseif weapon=="Flak Cannon" then
		for _,x in {-.68,.68} do
			for _,y in {3.3,4.1} do barrel(x,y,.33,4,.55) end
		end
	elseif weapon=="Shotgun" then
		for _,x in {-.73,.73} do barrel(x,3.6,0,3.2,1.14) end
	else
		for _,x in {-1.35,0,1.35} do barrel(x,3.6,.2,6,1) end
	end
	local room={weapon=weapon,pieces=pieces,rotating=rotating,base=base,scale=scale,
		pivot=base*C(0,3.55*scale,0),rotation=C(),shot=-100,duration=1,last=0}
	if battle then
		Crew.room(floor,room)
		if Rules.stats[weapon] then
			movable=false
			local flash=part(V(1.65,1.65,2.1),C(),rgb(255,202,67))
			flash.Material=Enum.Material.Neon
			flash.Shape=Enum.PartType.Ball
			flash.Transparency=1
			room.flash=flash
			local ammo=part(V(1.12,.46,.46),C(),brass,true)
			ammo.Transparency=1
			room.ammo=ammo
		end
	end
	-- Compile deck-local and barrel-local streams when equipment changes.
	-- Lobby models and horns never need the aiming solver.
	local fixed,turning={},{}
	local inverse=room.pivot:Inverse()
	for p,offset in pieces do
		if p==room.flash or p==room.ammo then continue end
		if room.flash and rotating[p] then
			table.insert(turning,{p,inverse*offset})
		else
			table.insert(fixed,{p,offset})
		end
	end
	room.fixed,room.turning=fixed,turning
	room.pieces,room.rotating=nil,nil
	if room.flash then
		room.muzzle=C(0,0,-Rules.stats[weapon].length*scale)
		room.breech=V(0,0,.8*scale)
	end
	return room
end

function View.mount(floors,rig)
	local active,parts,frames = {},{},{}
	local runners,removeRunners
	if rig then runners,removeRunners=Crew.runners(rig) end
	local lastFrame=0
	local function update(layout)
		for id,floor in floors do
			local old = active[id]
			if old and old.weapon~=layout[id] then
				if old.removeCrew then old.removeCrew() end
				for _,piece in old.fixed do piece[1]:Destroy() end
				for _,piece in old.turning do piece[1]:Destroy() end
				if old.flash then old.flash:Destroy() old.ammo:Destroy() end
				active[id]=nil
			end
			if layout[id] and not active[id] then active[id]=build(floor,layout[id],rig~=nil) end
		end
	end
	local function action(id,aim,cooldown)
		local room=active[id]
		if not room or not room.flash then return end
		room.aim=aim
		room.last=os.clock()
		if cooldown>0 then
			room.shot=room.last
			room.duration=cooldown
		end
	end
	local function emit(p,cf)
		table.insert(parts,p)
		table.insert(frames,cf)
	end
	local function pose(output)
		if not runners and not next(active) then return end
		local emit=output or emit
		if not output then table.clear(parts) table.clear(frames) end
		local now=os.clock()
		if runners then
			local camera=workspace.CurrentCamera
			local distance=camera and (camera.CFrame.Position-floors.Rear_Floor1.part.Position).Magnitude or 0
			local interval=if distance>900 then .15 elseif distance>400 then .05 else 0
			if now-lastFrame<interval then return end
			lastFrame=now
			runners(now,emit)
		end
		for id,room in active do
			local cf=floors[id].part.CFrame
			for _,piece in room.fixed do emit(piece[1],cf*piece[2]) end
			if not room.flash then
				if room.crew then room.crew(cf*room.base,1,0,emit) end
				continue
			end
			local pivot=cf*room.pivot
			local desired=C()
			if room.aim and now-room.last<room.duration+1 then
				local direction=pivot:PointToObjectSpace(room.aim)
				if direction.Magnitude>.01 then desired=CFrame.lookAt(Vector3.zero,direction) end
			end
			local age=now-room.shot
			local dt=now-(room.previous or now)
			room.previous=now
			room.rotation=room.rotation:Lerp(desired,if age<.1 then 1 else 1-math.exp(-dt*17))
			local kick=math.max(0,1-age/.23)^2
			local prog=math.clamp(age/room.duration,0,1)
			local scale=room.scale
			local barrel=pivot*room.rotation*C(0,0,kick*.72*scale)
			local hand=room.crew(cf*room.base,prog,kick,emit)
			for _,piece in room.turning do emit(piece[1],barrel*piece[2]) end
			-- Hidden effects stay out of the move stream until visible again.
			local flashing=age<.12
			if flashing or room.flashing then
				room.flash.Transparency=math.min(1,age/.12)
				if flashing then emit(room.flash,barrel*room.muzzle) end
			end
			room.flashing=flashing
			local loading=prog>.08 and prog<.78
			if loading~=room.loading then
				room.ammo.Transparency=if loading then 0 else 1
				room.loading=loading
			end
			if loading then
				local breech=barrel*room.breech
				emit(room.ammo,C(hand:Lerp(breech,math.clamp((prog-.22)/.55,0,1)))*barrel.Rotation*A(0,math.pi/2,0))
			end
		end
		if not output and #parts>0 then workspace:BulkMoveTo(parts,frames,Enum.BulkMoveMode.FireCFrameChanged) end
	end
	local function destroy()
		update({})
		if removeRunners then removeRunners() end
	end
	return {update=update,pose=pose,action=action,destroy=destroy}
end

function View.open(gui,player,battle)
	local attribute=battle and "PersonalShellrazer" or "Warband"
	if gui:FindFirstChild("WeaponRooms") then return end
	local function read()
		local w=http:JSONDecode(player:GetAttribute(attribute) or "{}")
		return w.fortress,Rules.clean(w.weapons)[w.fortress] or {}
	end
	local name,layout=read()
	local slots=Rules.slots[name]
	if not slots then return end
	local selected=slots[1]
	local panel=Ui.plate(gui,UDim2.fromScale(.9,.82),UDim2.fromScale(.5,.5),false)
	panel.Name="WeaponRooms"
	panel.AnchorPoint=Vector2.new(.5,.5)
	panel.Active=true
	panel.ZIndex=20
	local limit=Instance.new("UISizeConstraint")
	limit.MaxSize=Vector2.new(670,460)
	limit.Parent=panel
	local function button(parent,label,x,y,w,h)
		local b=Ui.button(parent,label,UDim2.new(w,-6,0,h),UDim2.new(x,3,0,y),Ui.WHITE)
		local cap=Instance.new("UITextSizeConstraint")
		cap.MaxTextSize=17
		cap.Parent=b.Label
		return b
	end
	Ui.text(panel,string.upper(name).."  /  "..#slots.." WEAPON ROOMS",UDim2.new(.8,-20,0,24),UDim2.fromOffset(20,15),Ui.YELLOW)
	button(panel,"Close",.8,12,.18,32).Activated:Connect(function() panel:Destroy() end)
	local function column(x,w,count)
		local list=Instance.new("ScrollingFrame")
		list.Size=UDim2.new(w,-8,1,-66)
		list.Position=UDim2.new(x,4,0,50)
		list.CanvasSize=UDim2.fromOffset(0,count*44)
		list.BackgroundTransparency=1
		list.BorderSizePixel=0
		list.ScrollBarThickness=4
		list.Parent=panel
		return list
	end
	local left,right=column(.02,.54,#slots),column(.56,.42,6)
	local rows,choices={},{}
	local function refresh()
		for id,b in rows do
			b.Label.Text=id:gsub("_Floor","  /  ").."    "..(layout[id] or "Empty")
			b.BackgroundColor3=if id==selected then Color3.fromRGB(214,140,60) else Ui.STEEL
		end
		for id,b in choices do
			b.Label.TextColor3=if id==(layout[selected] or "") then Ui.YELLOW else Ui.WHITE
		end
	end
	for i,id in slots do
		local b=button(left,id,0,(i-1)*44,1,40)
		rows[id]=b
		b.Activated:Connect(function() selected=id refresh() end)
	end
	local options=table.clone(Rules.options)
	table.insert(options,"")
	for i,id in options do
		local label=if id=="" then "Clear floor" elseif id=="War Horn" then "War Horn  +15% reload" else id
		local b=button(right,label,0,(i-1)*44,1,40)
		choices[id]=b
		b.Activated:Connect(function()
			if battle then storage.ShellrazerEquip:FireServer(name,selected,id)
			else storage.WarbandCmd:FireServer("weapon",id,selected,name) end
		end)
	end
	refresh()
	local changed=player:GetAttributeChangedSignal(attribute):Connect(function()
		local current,newLayout=read()
		if current~=name then panel:Destroy() return end
		layout=newLayout
		refresh()
	end)
	panel.Destroying:Connect(function() changed:Disconnect() end)
end
return View
