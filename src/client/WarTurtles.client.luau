-- Draws the War Turtle creeps (server WarTurtle.luau), big and baby, and makes them solid: your hero can walk up the ramp
-- at a big one's back, stand on any deck and ride along. Not BugView's work like other bugs: a thing you stand on can't jitter,
-- so its place comes in its own remote and is drawn a little late, gliding between two known places.
-- Each client moves its own copy and carries its own hero, before physics runs, so the deck never slides underfoot.
-- shortcut: only players ride; the server walks AI heroes and has no decks for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)

local Weapons=require(script.Parent.WeaponRoomView)
local Rules=require(ReplicatedStorage.Shared.WeaponRooms)
local Beasts=require(ReplicatedStorage.Shared.Beasts)
local Scale=require(ReplicatedStorage.Shared.Scale)
local LATE = 0.2 -- seconds behind the server it's drawn: two of its ticks
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local JUMP = 40 -- studs over the deck a rider stays carried, so jumping on it lands where it left
local player = Players.LocalPlayer

-- Drawn as a baked standing copy far off. A player's own Adult or beast is always the full rig.
local function isLarge(name, owner)
	return name=="Elder Shellrazer" or ((name=="Adult Shellrazer" or Beasts.kinds[name]~=nil) and not owner)
end

-- Times a second a large one is posed (0: every frame). touch: your hero is on it or could walk onto it. The rest only have to
-- look right, and one standing still only breathes.
local function cadence(touch, distance: number, still: boolean): number
	if touch then return 0 end
	return if distance<1500 then (if still then 15 elseif distance<600 then 30 else 20) elseif distance<3500 then 10 else 5
end
assert(cadence(true,2000,true)==0 and cadence(false,100,true)==15 and cadence(false,100,false)==30 and cadence(false,4000,false)==5)

local turtles = {} -- id -> { model, parts, offsets, legs, places = { { t, at, yaw } }, base, walked, born, seen, bar, fill }
Scale.beasts = turtles -- who climbs them finds them there (HeroClimb, BugView)
local riding = nil -- the one your hero is on
local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Include
rays.RespectCanCollide = true

local function refilter()
	local models = {}
	for _, t in turtles do
		table.insert(models, t.model)
	end
	rays.FilterDescendantsInstances = models
end

-- Full rigs put away as they went far off, two at most of a name: building one anew held up the frame as you came back to it.
local spares = {}
local function putAway(t, name: string)
	local kept = spares[name] or {}
	spares[name] = kept
	if not t.rig or #kept >= 2 then
		t.model:Destroy()
		return
	end
	t.bar:Destroy()
	t.model.Parent = nil
	table.insert(kept, { t.model, t.rig })
end

local function add(id: number, name: string, ally: boolean?, owner)
	local spare = spares[name] and table.remove(spares[name])
	local model, legs, rig
	if spare then
		model, legs, rig = spare[1], {}, spare[2]
	else
		model, legs, rig = TurtleModel.fortress(name)
	end
	local k = if rig then rig.unit/5 else TurtleModel.sizes[name].scale / 2 -- its size, the War Turtle's 1
	local t = { rig = rig, hurt = -10, moving = 0, deployed = 0, k = k, model = model, parts = {}, offsets = {}, legs = {}, places = {}, base = nil, walked = 0, born = os.clock(), seen = -1, cframes = {} }
	t.largeRig=isLarge(name,owner)
	t.phase=(id*.618033989)%1
	if rig and not t.largeRig then t.weapons=Weapons.mount(rig.floors,rig) end
	for _, p in (if rig then rig.parts else model:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(t.parts, p)
			if not rig then table.insert(t.offsets, p.CFrame) end -- it's made standing at the origin
			if p.Name == "Banner" then
				p.Color = if ally==false then Config.Flags.enemy else Config.Flags.ally
			end
		end
	end
	for _, l in legs do
		table.insert(t.legs, { i = table.find(t.parts, l.p), hip = l.hip, leg = l.hip:ToObjectSpace(l.p.CFrame), phase = l.phase })
	end
	local gui = Instance.new("BillboardGui") -- its health, from its first hit on
	gui.Size = UDim2.fromOffset(140, 12)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 12 * k, 0)
	gui.AlwaysOnTop, gui.MaxDistance, gui.Enabled = true, 800, false
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3, back.BorderSizePixel = Color3.new(0, 0, 0), 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3, fill.BorderSizePixel = Color3.fromRGB(110, 220, 70), 0
	fill.Parent = back
	gui.Parent = model:FindFirstChild("Banner")
	t.bar, t.fill = gui, fill
	turtles[id] = t
	return t
end

-- Mark the moving foot of the owner's bridge only once it is safe to board.
local function boardingMarker(t)
	local leaf
	for _,p in t.parts do
		if p.Name=="BoardingBridge" then leaf=p end
	end
	if not leaf then return end
	local tip=Instance.new("Attachment")
	tip.Position=Vector3.new(leaf.Size.X/2,leaf.Size.Y/2,0)
	tip.Parent=leaf
	local marker=Instance.new("BillboardGui")
	marker.Enabled=false
	marker.Size=UDim2.fromOffset(195,28)
	marker.StudsOffsetWorldSpace=Vector3.new(0,5,0)
	marker.MaxDistance=800
	marker.AlwaysOnTop=true
	local label=Instance.new("TextLabel")
	label.Size=UDim2.fromScale(1,1)
	label.BackgroundColor3=Color3.fromRGB(12,14,16)
	label.BackgroundTransparency=.15
	label.BorderSizePixel=0
	label.TextColor3=Color3.fromRGB(235,190,100)
	label.Text="BOARD YOUR SHELLRAZER"
	label.Font=Enum.Font.BuilderSansBold
	label.TextSize=13
	label.Parent=marker
	marker.Parent=tip
	t.marker=marker
end

-- Bake one standing pose per size. Only large visible geometry travels
-- with distant armies. Deck collision and crews belong to the near rig.
local distantTemplates={}
local function distant(id,r)
	local name=r[2]
	local template=distantTemplates[name]
	if not template then
		local source,_,rig=TurtleModel.fortress(name)
		if not rig then
			source:Destroy()
			return add(id,name,r[11],r[10])
		end
		local frames={}
		rig.pose(CFrame.identity,frames,0,0,0,-10,0)
		template=Instance.new("Model")
		template.Name=name
		for i,p in rig.parts do
			local s=p.Size
			local area=math.max(s.X*s.Y,s.X*s.Z,s.Y*s.Z)
			if p.Transparency<1 and (area>=rig.unit^2*1.6 or p.Name=="Banner" or p.Name=="Post") then
				p.CFrame=frames[i]
				p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
				p.Parent=template
			end
		end
		source:Destroy()
		distantTemplates[name]=template
	end
	local model=template:Clone()
	local parts,offsets=model:GetChildren(),{}
	for i,p in parts do
		offsets[i]=p.CFrame
		if p.Name=="Banner" then p.Color=if r[11]==false then Config.Flags.enemy else Config.Flags.ally end
	end
	local t={model=model,parts=parts,offsets=offsets,cframes={},places={},largeRig=true,
		distant=true,phase=(id*.618033989)%1,born=os.clock()}
	turtles[id]=t
	return t
end

-- Fixed ten-sample history, shared by both visual tiers.
local function push(places,time,r)
	local i=(places.head or 0)%10+1
	local p=places[i] or {}
	p.t,p.at,p.yaw=time,Vector3.new(r[3],r[4],r[5]),r[6]
	places[i],places.head=p,i
end

local pending={}
local function receive(t,r,time)
	t.latest=r
	push(t.places,time,r)
	if t.distant then return end
	t.boarding=r[9]
	if t.code~=r[8] and t.rig then
		t.code=r[8]
		local layout={}
		for i,key in Rules.slots[r[2]] do
			layout[key]=Rules.options[tonumber(t.code:sub(i,i))]
		end
		t.layout=layout
		if t.weapons then t.weapons.update(layout) end
		if r[10]==player.UserId and not t.marker then
			t.model.Name="Personal Shellrazer"
			boardingMarker(t)
		end
	end
	if r[7] < (t.hp or 1) then t.hurt = os.clock() - t.born end
	if t.hp~=r[7] then
		t.hp = r[7]
		t.bar.Enabled = r[7] < 1
		t.fill.Size = UDim2.fromScale(r[7], 1)
	end

end

-- What the server says (WarTurtle.luau) as rows: { id, name, x, y, z, yaw, share of its health left, weapons, boarding, owner, ours }.
local cards = {} -- id -> its card, sent apart from its place
local function rowsOf(places: buffer, new)
	for _, c in new or {} do
		cards[c[1]] = c
	end
	local rows = {}
	for at = 0, buffer.len(places) - 24, 24 do
		local c = cards[buffer.readu32(places, at)]
		if c then -- (else you've just come: its card is a second away at most)
			table.insert(rows, { c[1], c[2], buffer.readf32(places, at + 4), buffer.readf32(places, at + 8), buffer.readf32(places, at + 12),
				buffer.readf32(places, at + 16), buffer.readf32(places, at + 20), c[3], c[4], c[5], c[6] })
		end
	end
	return rows
end

-- Keep only the newest sample for each unbuilt Shellrazer during a mass deployment.
(ReplicatedStorage:WaitForChild("WarTurtles") :: RemoteEvent).OnClientEvent:Connect(function(time: number, places: buffer, new)
	local here, changed = {}, false
	table.clear(pending)
	for _,r in rowsOf(places, new) do
		local id=r[1]
		here[id]=true
		local t=turtles[id]
		if not t and isLarge(r[2],r[10]) and r[10]~=player.UserId then
			pending[id]={row=r,time=time}
			continue
		end
		receive(t or add(id,r[2],r[11],r[10]),r,time)
	end
	for id, t in turtles do
		if not here[id] then
			t.model:Destroy()
			turtles[id] = nil
			changed = true
			if riding == t then
				riding = nil
			end
		end
	end
	if changed then
		if not next(turtles) then -- the battle is over
			for _, kept in spares do
				for _, spare in kept do spare[1]:Destroy() end
			end
			table.clear(spares)
		end
		refilter() -- not on every packet: setting a filter is costly
	end
end)

local action=ReplicatedStorage:WaitForChild("ShellrazerAction") :: RemoteEvent
local function dispatch(id,floor,aim,cooldown)
	local t=turtles[id]
	if t and t.weapons then t.weapons.action(floor,aim,cooldown) end
end
action.OnClientEvent:Connect(function(batch,...)
	if type(batch)~="table" then dispatch(batch,...) return end
	for i=1,#batch,4 do dispatch(batch[i],batch[i+1],batch[i+2],batch[i+3]) end
end)

-- Where it stands at server time `at`, between the two places either side.
local function poseAt(places, at: number): CFrame
	local count=#places
	local a,b=places[places.head%count+1],nil
	for offset=0,count-1 do
		local p=places[(places.head+offset)%count+1]
		b = p
		if p.t >= at then
			break
		end
		a = p
	end
	local k = if b.t > a.t then math.clamp((at - a.t) / (b.t - a.t), 0, 1) else 1
	local turn = (b.yaw - a.yaw + math.pi) % (2 * math.pi) - math.pi -- the short way round
	return CFrame.new(a.at:Lerp(b.at, k)) * CFrame.Angles(0, a.yaw + turn * k, 0)
end

-- The turtle under your hero's feet, where it was drawn last; a rider in the air over it still counts.
local function under(root: BasePart?, hum: Humanoid?)
	if not (root and hum) or hum.Health <= 0 or hum:GetAttribute("Aloft") or (root.Parent :: Instance):GetAttribute("Climbing") then
		return nil
	end
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(ROOT_Y + (if riding then JUMP else 1.5)), 0), rays)
	if hit then
		for _, t in turtles do
			if hit.Instance:IsDescendantOf(t.model) then
				return t, hit.Instance
			end
		end
	end
	return nil
end

-- Hull movement must precede deck reads. Decorative weapons and crew
-- have no collision or queries, so submit them together after all hulls.
local deckParts,deckFrames={},{}
local function queueDeck(part,frame)
	local i=#deckParts+1
	deckParts[i],deckFrames[i]=part,frame
end

RunService.PreSimulation:Connect(function(dt)
	table.clear(deckParts)
	table.clear(deckFrames)
	local frameStart=os.clock()
	local camera=workspace.CurrentCamera
	local eye=camera and camera.CFrame.Position
	local tanY=if camera then math.tan(math.rad(camera.FieldOfView)*0.5) else 1
	local tanX=if camera then tanY*camera.ViewportSize.X/math.max(1,camera.ViewportSize.Y) else 1
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if next(pending) then
		local nearest,dist=nil,math.huge
		for id,item in pending do
			local r=item.row
			local d=if eye then (eye.X-r[3])^2+(eye.Z-r[5])^2 else 0
			if d<dist then nearest,dist=id,d end
		end
		local item=pending[nearest]
		pending[nearest]=nil
		local r=item.row
		local far=dist>1100^2 and not r[10] and (not root or (root.Position-Vector3.new(r[3],r[4],r[5])).Magnitude>550)
		receive(if far then distant(nearest,r) else add(nearest,r[2],r[11],r[10]),r,item.time)
	end
	if not next(turtles) then
		return
	end
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local carrier, surface = under(root, hum)
	riding = carrier
	local previous = surface and surface.CFrame
	local at, now = workspace:GetServerTimeNow() - LATE, os.clock()
	local swapped=false
	for id, current in turtles do
		local t=current
		if t.largeRig then
			local pos=t.places[t.places.head].at
			local distance=if eye then (eye-pos).Magnitude else 0
			local near=riding==t or (root and (root.Position-pos).Magnitude<550)
			local promote=t.distant and (near or distance<1000)
			local demote=not t.distant and not near and distance>1300 and not t.latest[10]
			if (promote or demote) and (not swapped or near) then
				local r=t.latest
				local nextRig=if promote then add(id,r[2],r[11],r[10]) else distant(id,r)
				receive(nextRig,r,t.places[t.places.head].t)
				nextRig.places,nextRig.born=t.places,t.born
				if t.weapons then t.weapons.destroy() end
				putAway(t,r[2])
				t=nextRig
				swapped=true
			end
			-- Hysteresis prevents rebuilding crews when the camera hovers at the boundary.
			if t.weapons and not near and distance>1500 then
				t.weapons.destroy()
				t.weapons=nil
			elseif not t.distant and not t.weapons and (near or distance<1200) then
				t.weapons=Weapons.mount(t.rig.floors,t.rig)
				t.weapons.update(t.layout)
				t.lastPose=nil
			end
			-- Keep the full deck live where the hero could step on it, even with a detached camera.
			-- Skip posing the rest outside an expanded frustum. Force a
			-- fresh pose on re-entry before applying the distance cadence.
			local touch=riding==t or (root and t.rig and (root.Position-pos).Magnitude<t.rig.unit*25)
			if not touch and camera then
				local q=camera.CFrame:PointToObjectSpace(pos)
				local depth=360-q.Z
				if depth<0 or math.abs(q.X)>depth*tanX+360 or math.abs(q.Y)>depth*tanY+360 then
					if t.distant and t.model.Parent then t.model.Parent=nil end -- (a full rig stays: taking its hundreds of parts in and out cost more)
					t.lastPose=nil
					t.base=nil
					continue
				end
			end
			local still=not t.distant and t.moving<0.01 and (t.deployed==0 or t.deployed==1)
			local hz=cadence(touch,distance,still)
			local bucket=math.floor(now*hz+t.phase)
			if hz>0 and t.lastPose and t.hz==hz and bucket==t.bucket then continue end
			t.hz,t.bucket=hz,bucket
			if t.distant then
				local base=poseAt(t.places,at)
				t.lastPose=now
				if base~=t.base or not t.model.Parent then
					t.base=base
					for i,offset in t.offsets do t.cframes[i]=base*offset end
					if not t.model.Parent then t.model.Parent=workspace end
					workspace:BulkMoveTo(t.parts,t.cframes,Enum.BulkMoveMode.FireCFrameChanged)
				end
				continue
			end
		end
		local poseDt=if t.lastPose then now-t.lastPose else dt
		t.lastPose=now
		local base = poseAt(t.places, at)
		local was = t.base
		local before = t.walked
		if was then
			-- Legs swing by studs walked, so it stands square when it stops; turning on the spot they step too.
			local turned = math.acos(math.clamp(base.LookVector:Dot(was.LookVector), -1, 1))
			t.walked += (base.Position - was.Position).Magnitude + turned * 20 * t.k
		end
		t.base = base
		local seen = math.clamp((now - t.born) / Config.Turtle.fade, 0, 1)
		if seen ~= t.seen then
			t.seen = seen
			for _, p in t.parts do
				p.LocalTransparencyModifier = 1 - seen
			end
		end
		if not t.rig and base == was and t.model.Parent then
			continue -- standing still: its parts, and whoever rides it, are where they were put last
		end
		local cframes = t.cframes
		if t.rig then
			local target = if t.walked > before then 1 else 0
			t.moving += (target - t.moving) * math.min(1, poseDt * 9)
			-- A pause between network samples should not start a deployment.
			t.deployed = math.clamp(t.deployed + poseDt * (if t.boarding then .45 else -.75), 0, 1)
			if t.marker then t.marker.Enabled=t.deployed==1 and riding~=t end
			debug.profilebegin("Telhi.ShellPose")
			t.rig.pose(base, cframes, now - t.born, t.walked, t.moving, t.hurt, t.deployed)
			debug.profileend()
		else
			for i, off in t.offsets do
				cframes[i] = base * off
			end
			for _, l in t.legs do
				cframes[l.i] = base * l.hip * CFrame.Angles(0, 0, math.sin(t.walked / (6 * t.k) + l.phase) * 0.35) * l.leg
			end
		end
		if not t.model.Parent then
			t.model.Parent = workspace
			refilter() -- it's in the world now, for the ray that finds who stands on it
		end
		debug.profilebegin("Telhi.ShellMove")
		workspace:BulkMoveTo(t.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		debug.profileend()
		if t.weapons then t.weapons.pose(queueDeck) end
		if riding == t and was and root then
			-- Follow the actual moving deck, including the tower's small roll.
			local oldFrame = previous or was
			local newFrame = if surface then surface.CFrame else base
			root.CFrame = root.CFrame.Rotation + newFrame * oldFrame:PointToObjectSpace(root.Position)
		end
	end
	if #deckParts>0 then
		workspace:BulkMoveTo(deckParts,deckFrames,Enum.BulkMoveMode.FireCFrameChanged)
	end
	if _G.cprofAdd then _G.cprofAdd("Shellrazers",os.clock()-frameStart) end
end)
