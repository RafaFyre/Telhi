-- Local-only relief map, well above the lobby and all battle terrain.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Atlas = require(Shared.OnslaughtAtlas)
local Travel = require(Shared.Travel)
local WorldWar = require(Shared.WorldWar)
local Journey = require(script.Parent.Journey)
local Models = require(script.Parent.AtlasModels)
local Names = require(script.Parent.AtlasNames)
local Ui = require(script.Parent.Ui)
local field = require(script.Parent.AtlasField)
local player = Players.LocalPlayer
local View = {}
local origin = Vector3.new(0,12000,0)
local half = #field*2
local terrain = workspace.Terrain
local materials = {Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Water,
	Enum.Material.Rock, Enum.Material.Sandstone, Enum.Material.Cobblestone, Enum.Material.Ground}

-- Roblox draws the ground about two studs over its voxels' tops, up through the countries' colours, borders and roads.
-- So the land is written this many voxels (four studs each) lower than the field says, but never under the water.
local SINK = 1

-- The field stores a material index and a height in two-stud steps per column.
-- Write narrow slices to cap the lifetime of the nested voxel tables.
local function paint(alive, progress)
	local n = #field
	local rows = 15
	-- Decode each possible field byte once. WriteVoxels consumes the slice
	-- synchronously, so reuse its rows and overwrite even the air cells.
	local kinds, fills = {}, {}
	for y=1,rows do
		local k,f = table.create(256,Enum.Material.Air),table.create(256,0)
		if y<=2 then
			k[2],f[2] = if y==1 then Enum.Material.Sand else Enum.Material.Water,1
		end
		for v=2,255 do
			local fill = 3+math.max((v%29)*0.5-SINK,0)-y
			if fill>0 then
				k[v+1],f[v+1] = materials[math.floor(v/29)],math.min(fill,1)
			end
		end
		kinds[y],fills[y]=k,f
	end
	local mat,occ,column = {},{},table.create(n)
	for first=1,n,24 do
		if not alive() then return end
		local count = math.min(24,n-first+1)
		for x=count+1,#mat do mat[x],occ[x]=nil,nil end
		for x=1,count do
			local offset = (first+x-2)*2+1
			for z=1,n do
				column[z] = tonumber(string.sub(field[z],offset,offset+1),16)+1
			end
			if not mat[x] then mat[x],occ[x] = {},{} end
			for y=1,rows do
				local k,f = kinds[y],fills[y]
				local m,o = mat[x][y] or table.create(n),occ[x][y] or table.create(n)
				for z=1,n do
					local code = column[z]
					m[z],o[z] = k[code],f[code]
				end
				mat[x][y],occ[x][y] = m,o
			end
		end
		local left = (first-1)*4-half
		terrain:WriteVoxels(Region3.new(origin+Vector3.new(left,-8,-half),
			origin+Vector3.new(left+count*4,rows*4-8,half)),4,mat,occ)
		progress(first+count-1,n)
		Run.Heartbeat:Wait()
	end
end

local function piece(parent, at, size, color, material, shape)
	local p=Instance.new("Part")
	p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch=true,false,false,false
	p.Size,p.Position,p.Color,p.Material=size,at,color,material
	if shape then p.Shape=shape end
	p.Parent=parent
	return p
end

-- The countries, their borders and the roads: one smooth sheet over the land, baked by server/AtlasBake.server.luau.
-- The roads, the mountain wall and the fog go in `map`, the rest in `layer`, which the BORDERS button hides.
local STAYS={road=true,wall=true,fog=true,veil=true}
local function sheet(map, layer, alive)
	local bank=game:GetService("ReplicatedStorage"):WaitForChild("AtlasMeshes",60)
	if not alive() then return end
	if not bank then
		warn("The world map's borders and roads never came (server/AtlasBake.server.luau).")
		return
	end
	for _,p in bank:GetChildren() do
		local piece=p:Clone()
		piece.Position+=origin
		piece.Parent=if STAYS[p:GetAttribute("Kind")] then map else layer
	end
end

-- The wisps that drift over the fog's meshes (Names.wisps).
-- shortcut: Roblox thins particles out far away and on low quality; the meshes alone hide the Ruin then.
local function wisps(map)
	for _,w in Names.wisps do
		local p=piece(map,origin+Vector3.new(w[1],w[3],w[2]),Vector3.new(60,4,60),Color3.new(),Enum.Material.SmoothPlastic)
		p.Name="Wisps"
		p.Transparency,p.CastShadow=1,false
		local e=Instance.new("ParticleEmitter")
		e.Texture="rbxasset://textures/particles/smoke_main.dds"
		e.Color=ColorSequence.new(Color3.fromRGB(226,232,235),Color3.fromRGB(190,200,206))
		e.LightEmission,e.LightInfluence=0,.6
		e.Size=NumberSequence.new(34,62)
		e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.25,.55),NumberSequenceKeypoint.new(.7,.65),NumberSequenceKeypoint.new(1,1)})
		e.Lifetime=NumberRange.new(12,18)
		e.Speed=NumberRange.new(1,2.5)
		e.SpreadAngle=Vector2.new(70,70)
		e.Acceleration=Vector3.new(.12,0,.05) -- a slow wind
		e.Rotation,e.RotSpeed=NumberRange.new(0,360),NumberRange.new(-5,5)
		e.Rate=.35
		e.Parent=p
		e:Emit(3)
	end
end

-- Each country's name, lying across its land and tilted to fit it. Returns their labels.
local function names(layer)
	local labels={}
	for _,row in Names.names do
		local text,x,z,y,turn,wide,high=table.unpack(row)
		local p=Instance.new("Part")
		p.Name="Name"
		p.Anchored,p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow=true,false,false,false,false
		p.Transparency=1
		p.Size=Vector3.new(wide,high,.05)
		local a=math.rad(turn)
		local at=origin+Vector3.new(x,y,z)
		p.CFrame=CFrame.lookAt(at,at+Vector3.yAxis,Vector3.new(math.sin(a),0,-math.cos(a))) -- its front to the sky, its top to the north
		local gui=Instance.new("SurfaceGui")
		gui.Face=Enum.NormalId.Front
		gui.SizingMode=Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize=Vector2.new(800,800*high/wide)
		gui.AlwaysOnTop=true -- hills don't cut the letters
		gui.LightInfluence=0
		local t=Instance.new("TextLabel")
		t.BackgroundTransparency=1
		t.Size=UDim2.fromScale(1,1)
		t.Text=text
		t.TextScaled=true
		t.Font=Enum.Font.Merriweather
		t.TextColor3=Color3.fromRGB(38,28,22)
		t.TextTransparency=.15
		t.Parent=gui
		gui.Parent=p
		p.Parent=layer
		table.insert(labels,gui)
	end
	return labels
end

-- onSelect(location, battle): battle is the one under way there (WorldWar.luau), or nil.
function View.open(gui,guided,onSelect)
	local camera=workspace.CurrentCamera
	local oldFov=camera.FieldOfView
	camera.CameraType=Enum.CameraType.Scriptable
	camera.FieldOfView=52
	local map=Instance.new("Model")
	map.Name="OnslaughtAtlas"
	map.Parent=workspace
	piece(map,origin-Vector3.new(0,11,0),Vector3.new(2048,5,2048),Color3.fromRGB(27,61,54),Enum.Material.Slate)
	local layer=Instance.new("Folder")
	layer.Name="Borders"
	layer.Parent=map
	-- The names and markers over the map, under every other piece of its screen.
	gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
	local over=Instance.new("Frame")
	over.Name="Markers"
	over.Size=UDim2.fromScale(1,1)
	over.BackgroundTransparency=1
	over.ZIndex=0
	over.Parent=gui
	local buttons,sites,connections={},{},{}
	local open,dirty=true,true
	local focus,yaw,range=if guided then Atlas.byId.glasshollow.pos else Vector2.zero,0,if guided then 255 else 1860
	local selected,drag,start,previous
	local moved=false
	local function listen(signal,fn)
		table.insert(connections,signal:Connect(fn))
	end
	local KEY=""
	for _,kind in {"Onslaught","Clash","Carnage"} do
		KEY..=(if KEY=="" then "" else "     ")..WorldWar.types[kind].icon.." "..WorldWar.types[kind].text
	end
	local status=Ui.sign(gui,"Mapping the Heartlands...",UDim2.fromScale(.36,.046),UDim2.fromScale(.4,.925)).Label
	local legend=Ui.sign(gui,KEY,UDim2.fromScale(.3,.05),UDim2.fromScale(.68,.832)).Label -- over the lore book
	local function hint(pointed,text)
		pointed.MouseEnter:Connect(function() legend.Text=text end)
		pointed.MouseLeave:Connect(function() legend.Text=KEY end)
	end
	local function zoom(factor)
		range=math.clamp(range*factor,90,2300)
		dirty=true
	end
	for i,caption in {"+","−","ALL","BORDERS: ON"} do
		local b
		b=Ui.button(gui,caption,UDim2.fromScale(if i==4 then .1 else .053,.055),UDim2.fromScale(.025,.33+i*.065),Ui.YELLOW,function()
			if i==4 then
				layer.Parent=if layer.Parent then nil else map
				b.Label.Text=if layer.Parent then "BORDERS: ON" else "BORDERS: OFF"
				b.Label.TextColor3=if layer.Parent then Ui.YELLOW else Ui.DIM
			elseif i==3 then
				range,focus,yaw=1860,Vector2.zero,0
				dirty=true
			else
				zoom(if i==1 then .62 else 1.62)
			end
		end)
	end

	-- A steel name plate, half the size the map's titles once were.
	local function title(text,tint,clickable)
		local b=Ui.plate(over,UDim2.fromOffset(math.max(56,#text*5),12),UDim2.new(),clickable,.1)
		b.AnchorPoint=Vector2.new(.5,.5)
		b.Visible=false
		b.Rim.Color,b.Rim.Thickness=tint,1
		local t=Ui.text(b,text,UDim2.fromScale(1,1),UDim2.new(),Ui.WHITE,Enum.Font.BuilderSansBold)
		t.Name="Label"
		t.TextScaled,t.TextSize=false,9
		t.TextXAlignment=Enum.TextXAlignment.Center
		return b
	end

	local war=WorldWar.now(workspace:GetServerTimeNow())
	local function battleAt(id)
		for _,b in war.battles do
			if b.location.id==id then return b end
		end
		return nil
	end
	local function selectSite(site,battle)
		if moved or (guided and site.location.id~="glasshollow") then return end
		selected=site
		focus,range=if battle and battle.field then battle.pos else site.location.pos,math.min(range,260)
		dirty=true
		onSelect(site.location,battle or battleAt(site.location.id))
	end
	local bySite={}
	for _,location in Atlas.list do
		if location.ruin then continue end -- lost in the fog
		local tint=Color3.fromHex(location.tint)
		local at=origin+Vector3.new(location.pos.X,Names.stand[location.id] or location.ground,location.pos.Y)
		local b=title(location.name,tint,true)
		b.Name=location.id
		local site={location=location,b=b,tint=tint,at=at}
		buttons[location.id],bySite[location.id]=b,site
		table.insert(sites,site)
		b.Activated:Connect(function() selectSite(site) end)
		hint(b,location.name.."   |   "..Atlas.kinds[location.kind].name.."   |   "..location.region)
	end
	local countries=names(layer)

	-- Things that aren't Locations: { at, b (its plate or badge), lift (pixels over the spot), always (shown from afar too), from (how close) }
	local pins={}
	local gap=0
	local function place(pin)
		if guided or not (pin.always or gap>(pin.from or 62)) then
			pin.b.Visible=false
			return
		end
		local point,shown=camera:WorldToScreenPoint(pin.at)
		pin.b.Visible=shown
		if not shown then return end
		pin.b.Position=UDim2.fromOffset(point.X,point.Y-pin.lift)
	end
	local function onGround(pos) -- on top of the countries' colours, borders and roads, which are higher than the terrain
		local x,z=math.clamp((pos.X+half)//8,0,#Names.over-1),math.clamp((pos.Y+half)//8,0,#Names.over-1)
		return origin+Vector3.new(pos.X,tonumber(string.sub(Names.over[z+1],x*2+1,x*2+2),16)/4,pos.Y)
	end

	-- The caravans, by who leads each: yours, a few other players', and the AI mercenaries'.
	local caravans={}
	local function caravan(key,name,flag,pos,facing)
		local c=caravans[key]
		if not c then
			c={model=Models.caravan(map,flag),pin={b=title(name,flag,false),lift=16,always=key==player}}
			c.pin.b.ZIndex=if key==player then 3 else 1
			caravans[key]=c
			table.insert(pins,c.pin)
		end
		c.seen=true
		if c.pos==pos then return end
		c.pos=pos
		local at=onGround(pos)
		if c.at~=at then
			c.at,c.pin.at=at,at
			c.model:PivotTo(CFrame.lookAt(at,at+Vector3.new(facing.X,0,facing.Y)))
			place(c.pin)
		end
	end
	local function drop(pin)
		pin.b:Destroy()
		table.remove(pins,table.find(pins,pin))
	end
	local battles={}
	local lastBattles
	local function refresh()
		war=WorldWar.now(workspace:GetServerTimeNow())
		for key,c in caravans do c.seen=key==player end
		for _,c in war.caravans do
			caravan(c.from.id..">"..c.to.id,"Mercenaries",Color3.fromHex(c.from.tint),c.pos,c.facing)
		end
		local shown=0
		for _,other in Players:GetPlayers() do
			local saved=other~=player and shown<6 and other:GetAttribute("Trip")
			if saved then
				shown+=1
				local c=caravans[other]
				local trip=if c and c.saved==saved then c.trip else Travel.clean(HttpService:JSONDecode(saved))
				local pos,facing=Travel.now(trip)
				caravan(other,other.DisplayName,Ui.WHITE,pos/Atlas.travelScale,facing)
				caravans[other].saved,caravans[other].trip=saved,trip
			end
		end
		for key,c in caravans do
			if not c.seen then
				c.model:Destroy()
				drop(c.pin)
				caravans[key]=nil
			end
		end
		-- WorldWar replaces the battle list only when a plan changes.
		if lastBattles==war.battles then return end
		lastBattles=war.battles
		for _,old in battles do old.seen=false end
		for _,b in war.battles do
			local key=b.location.id..b.type..tostring(b.field)
			if battles[key] and battles[key].pos~=b.pos then
				battles[key].model:Destroy()
				drop(battles[key].pin)
				battles[key]=nil
			end
			if not battles[key] then
				local kind=WorldWar.types[b.type]
				local color=Color3.fromHex(kind.color)
				local at=if b.field then onGround(b.pos) else bySite[b.location.id].at
				local badge=Ui.plate(over,UDim2.fromOffset(20,20),UDim2.new(),true,.12)
				badge.AnchorPoint=Vector2.new(.5,.5)
				badge.BackgroundColor3,badge.Rim.Color,badge.ZIndex=color,color,2
				local icon=Ui.text(badge,kind.icon,UDim2.fromScale(.8,.8),UDim2.fromScale(.1,.1),Ui.WHITE)
				icon.TextXAlignment=Enum.TextXAlignment.Center
				badge.Activated:Connect(function() selectSite(bySite[b.location.id],b) end)
				hint(badge,kind.text.."   |   "..b.sides)
				local pin={at=at,b=badge,lift=if b.field then 10 else 22,always=true}
				table.insert(pins,pin)
				place(pin)
				battles[key]={model=Models.battle(map,at,color),pin=pin,pos=b.pos}
			end
			battles[key].seen=true
		end
		for key,old in battles do
			if not old.seen then
				old.model:Destroy()
				drop(old.pin)
				battles[key]=nil
			end
		end
	end

	if Input.GamepadEnabled then GuiService.SelectedObject=buttons.glasshollow end
	local function axes()
		return Vector2.new(math.cos(yaw),-math.sin(yaw)),Vector2.new(math.sin(yaw),math.cos(yaw))
	end
	listen(Input.InputBegan,function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
			drag,start,previous=input,input.Position,input.Position
			moved=false
		elseif input.UserInputType==Enum.UserInputType.Gamepad1 then moved=false end
	end)
	listen(Input.InputEnded,function(input)
		if drag==input then drag=nil end
	end)
	listen(Input.InputChanged,function(input,processed)
		if input.UserInputType==Enum.UserInputType.MouseWheel then
			zoom(.8^input.Position.Z)
		elseif drag and (input==drag or input.UserInputType==Enum.UserInputType.MouseMovement) then
			local delta=input.Position-previous
			previous=input.Position
			if (input.Position-start).Magnitude>6 then moved=true end
			if moved then
				local right,down=axes()
				focus-=(right*delta.X+down*delta.Y)*range/math.max(1,camera.ViewportSize.Y)
				dirty=true
			end
		end
	end)
	listen(camera:GetPropertyChangedSignal("ViewportSize"),function() dirty=true end)
	local function key(k) return if Input:IsKeyDown(k) then 1 else 0 end
	Run:BindToRenderStep("AtlasCamera",Enum.RenderPriority.Camera.Value+1,function(dt)
		if not Input:GetFocusedTextBox() then
			local x=key(Enum.KeyCode.D)-key(Enum.KeyCode.A)
			local y=key(Enum.KeyCode.S)-key(Enum.KeyCode.W)
			local turn=key(Enum.KeyCode.Q)-key(Enum.KeyCode.E)
			if x~=0 or y~=0 or turn~=0 then
				yaw+=turn*dt*1.5
				local right,down=axes()
				focus+=(right*x+down*y)*range*dt*.65
				dirty=true
			end
		end
		local here,heading=Journey.now() -- yours walks on while you watch
		caravan(player,"You",Ui.YELLOW,here/Atlas.travelScale,heading)
		if not dirty then return end
		dirty=false
		focus=Vector2.new(math.clamp(focus.X,-830,830),math.clamp(focus.Y,-830,830))
		local target=origin+Vector3.new(focus.X,8,focus.Y)
		local pitch=math.rad(44+38*math.min(range/1450,1))
		local size=camera.ViewportSize
		local distance=range/math.min(1,size.X/math.max(1,size.Y))
		camera.CFrame=CFrame.lookAt(target+Vector3.new(math.sin(yaw)*math.cos(pitch),math.sin(pitch),math.cos(yaw)*math.cos(pitch))*distance,target)
		local previousGap=gap
		gap=size.Y*29/distance
		for _,site in sites do
			if guided and site.location.id~="glasshollow" then continue end
			local b=site.b
			local point,shown=camera:WorldToScreenPoint(site.at)
			local active=site==selected or (guided and site.location.id=="glasshollow")
			if site.shown~=shown then
				site.shown=shown
				b.Visible=shown
			end
			if shown then
				local named=active or gap>62
				b.Position=UDim2.fromOffset(point.X,point.Y+(if named then 12 else 0))
				local width=if named then math.max(56,#site.location.name*5) else math.clamp(gap*.165,2.5,5.5)
				if site.width==width and site.named==named and site.active==active then continue end
				site.width,site.named,site.active=width,named,active
				b.Size=UDim2.fromOffset(width,if named then 12 else width)
				b.Label.Visible=named
				if not guided then b.BackgroundColor3=if named then Ui.STEEL else site.tint end
				b.ZIndex=if active then 3 else 1
				b.Rim.Color=if active then Ui.YELLOW elseif named then site.tint else Ui.INK
			end
		end
		if previousGap==0 or (previousGap<=62)~=(gap<=62) then
			for _,name in countries do name.Enabled=gap<=62 end
		end -- up close the Locations' own names take over
		for _,pin in pins do place(pin) end
	end)
	task.defer(function()
		paint(function() return open end,function(done,total)
			status.Text=string.format("Mapping Telhi   %d%%",math.floor(100*done/total))
		end)
		for i,site in sites do
			if not open then return end
			local ground,deck=site.at.Y-origin.Y,Names.deck[site.location.id]
			Models.location(map,site.location,site.at,site.tint,deck and deck-ground,-ground)
			if i%32==0 then Run.Heartbeat:Wait() end
		end
		sheet(map,layer,function() return open end)
		if not open then return end
		wisps(map)
		for _,a in war.armies do -- they hold the same ground all war long
			local at=onGround(a.pos)
			Models.army(map,at,Vector3.new(a.facing.X,0,a.facing.Y),Color3.fromHex(a.tint))
			local pin={at=at,b=title(a.region.." army",Color3.fromHex(a.tint),false),lift=18,from=100}
			table.insert(pins,pin)
			place(pin)
		end
		task.spawn(function()
			while open do
				refresh()
				task.wait(1)
			end
		end)
		if open then status.Text="Drag / WASD to pan   |   Zoom + / −   |   Q / E to rotate" end
	end)
	return buttons,function()
		open=false
		Run:UnbindFromRenderStep("AtlasCamera")
		for _,c in connections do c:Disconnect() end
		layer:Destroy() -- it's out of the map while switched off
		map:Destroy()
		terrain:FillBlock(CFrame.new(origin+Vector3.new(0,22,0)),Vector3.new(half*2,60,half*2),Enum.Material.Air)
		camera.FieldOfView=oldFov
	end
end
return View
