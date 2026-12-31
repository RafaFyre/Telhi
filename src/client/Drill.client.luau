local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local AbilityText=require(RS:WaitForChild("Shared"):WaitForChild("AbilityText"))
-- Budget two minutes for the five decks and 79 seconds for the closing scene.
local LESSON_SECONDS=10*60
local TOUR_SECONDS=120
local OUTRO_SECONDS=79
local player=game.Players.LocalPlayer
local remote=RS:WaitForChild("Drill")
local Heroes=require(RS.Shared.Heroes)
local Ui=require(script.Parent.Ui)
local HeroSelect=require(script.Parent.HeroSelect)
local build=require(script.Parent.DrillScene)
local surfaces=require(RS.Shared.Surfaces)
local Camp=require(RS.Shared.DrillCamp)
local gui=Instance.new("ScreenGui")
gui.Name="RifleSchool"
gui.IgnoreGuiInset=true
gui.ResetOnSpawn=false
gui.DisplayOrder=80
gui.Parent=player:WaitForChild("PlayerGui")
local U=UDim2.fromScale
local V=Vector3.new
local function panel(parent,x,y,w,h)
	local f=Instance.new("Frame")
	f.Position=U(x,y) f.Size=U(w,h)
	f.BackgroundColor3=Color3.fromRGB(18,23,28)
	f.BorderSizePixel=0
	f.Parent=parent
	return f
end
local function text(parent,value,x,y,w,h,color)
	local label=Ui.text(parent,value,U(w,h),U(x,y),color or Ui.WHITE)
	label.TextXAlignment=Enum.TextXAlignment.Center
	label.TextWrapped=true
	return label
end
-- The same, of bolted steel.
local function plate(parent,x,y,w,h) return Ui.plate(parent,U(w,h),U(x,y),false,.3) end
local black=panel(gui,0,0,1,1)
black.ZIndex=50
black.BackgroundColor3=Color3.new()
black.BackgroundTransparency=1
local function fade(to)
	game:GetService("TweenService"):Create(black,TweenInfo.new(.85),{BackgroundTransparency=to}):Play()
end
player:GetAttributeChangedSignal("DrillFade"):Connect(function()
	fade(if player:GetAttribute("DrillFade") then 0 else 1)
end)
local running=false
local function run()
	if running or player:GetAttribute("Mode")~="Tutorial" then return end
	running=true
	surfaces.drillOrigin=require(RS.Shared.Config).DrillOrigin
	black.BackgroundTransparency=0
	local world=Instance.new("Folder")
	world.Name="RifleSchool"
	world.Parent=workspace
	local caption=plate(gui,.2,.072,.6,.125)
	caption.Visible=false
	local portrait=panel(caption,0,0,.21,1)
	portrait.BackgroundColor3=Ui.DARK
	local square=Instance.new("UIAspectRatioConstraint")
	square.AspectRatio=1
	square.Parent=portrait
	portrait.AnchorPoint=Vector2.new(0,.5)
	portrait.Position=U(0,.5)
	local stripe=panel(portrait,.97,0,.03,1)
	stripe.BackgroundColor3=Ui.YELLOW
	stripe.ZIndex=2
	local who=text(caption,"",.03,.09,.94,.22,Ui.YELLOW)
	local line=text(caption,"",.04,.37,.92,.52)
	local cards=plate(gui,.025,.26,.95,.49)
	cards.Visible=false
	local cam=workspace.CurrentCamera
	local function check()
		if player:GetAttribute("Mode")~="Tutorial" then error("left training") end
	end
	local function waitFor(n)
		local deadline=os.clock()+n
		repeat task.wait(math.min(n,.1)) check() until os.clock()>=deadline
	end
	local function animate(seconds,fn)
		local start=os.clock()
		repeat
			local t=math.min(1,(os.clock()-start)/seconds)
			fn(t)
			if t==1 then break end
			Run.RenderStepped:Wait() check()
		until false
	end
	local function say(name,msg,seconds)
		local speaking=name=="DRILL SERGEANT"
		portrait.Visible=speaking
		caption.Position=if speaking then U(.16,.765) else U(.2,.072)
		caption.Size=if speaking then U(.68,.165) else U(.6,.125)
		local left=if speaking then .23 else .04
		who.Position=U(left,.09)
		who.Size=U(.96-left,.22)
		line.Position=U(left,.37)
		line.Size=U(.96-left,.52)
		local align=if speaking then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
		who.TextXAlignment,line.TextXAlignment=align,align
		caption.Visible=true
		who.Text=name
		line.Text=msg
		if seconds then waitFor(seconds) end
	end
	local function drill(msg,n) say("DRILL SERGEANT",msg,n or 5) end
	local function guide(msg) say("FIELD MANUAL",msg) end
	local function phase() return player:GetAttribute("DrillStage") end
	local connection
	local movement
	local suspended=false
	local function play()
		movement=require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
		local scene=build(world,waitFor,animate)
		local model,portraitCamera=scene.portrait()
		Ui.viewport(portrait,model,portraitCamera)
		while not player.Character or not player.Character.PrimaryPart do waitFor(.05) end
		local char=player.Character
		local root=char.PrimaryPart
		local hum=char:WaitForChild("Humanoid")
		-- Only the range recruit uses these settings. The hero spawns with
		-- a separate Humanoid and keeps normal combat knockdowns.
		hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown,false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll,false)
		local function cinematic(on)
			if on and not suspended then
				suspended=true
				player:SetAttribute("DrillCamera",true)
				movement:Disable()
			end
			cam=workspace.CurrentCamera
			cam.CameraType=if on then Enum.CameraType.Scriptable else Enum.CameraType.Custom
			for _,p in char:GetDescendants() do
				if p:IsA("BasePart") then p.LocalTransparencyModifier=if on then 1 else 0 end
			end
			if not on then
				cam.CameraSubject=hum
				cam.CFrame=CFrame.lookAt(root.Position+V(0,6,12),root.Position-V(0,1,28))
				if suspended then
					movement:Enable()
					suspended=false
				end
				player:SetAttribute("DrillCamera",false)
			end
		end
		local ammo=12
		local hits=0
		connection=remote.OnClientEvent:Connect(function(action,left,hit,at)
			if action~="shot" then return end
			ammo=left
			if hit then
				hits+=1
				scene.target.Color=Color3.new(1,1,1)
				task.delay(.14,function() if scene.target.Parent then scene.target.Color=Color3.fromRGB(190,51,34) end end)
			end
			scene.shot(root.Position+Vector3.yAxis,at)
		end)
		local function marker(part,title)
			local b=Instance.new("BillboardGui")
			b.Adornee=part b.AlwaysOnTop=true
			b.Size=UDim2.fromOffset(156,28)
			b.StudsOffset=V(0,4,0)
			text(plate(b,0,0,1,1),title,.08,.16,.84,.68,Ui.YELLOW)
			b.Parent=world
			return b
		end
		local target=marker(scene.target,"YOUR TARGET")
		target.Enabled=false
		-- Follow the sergeant to a point of the camp. path: the way he runs there. done (optional) ends it early.
		local function go(spot,title,msg,path,done)
			local flag=Instance.new("Part")
			flag.Anchored,flag.CanCollide,flag.CanQuery,flag.CanTouch,flag.Transparency=true,false,false,false,1
			flag.Size,flag.Position=Vector3.one,Camp.at(spot,3)
			flag.Parent=world
			local sign=marker(flag,title)
			scene.lead(table.unpack(path))
			while not Camp.near(root.Position,spot,14) and not (done and done()) do
				guide(msg.."    •    "..math.round((Camp.at(spot)-root.Position).Magnitude).." studs")
				waitFor(.1)
			end
			sign:Destroy() flag:Destroy()
		end
		local began=os.clock()
		cinematic(false)
		caption.Visible=false
		fade(1) waitFor(3)
		drill("Alright maggots! One last time, for our mighty Black Ant Empire army. Let's go over the basics.",8)
		drill("First, evasive maneuvers!",3)
		drill("Follow me, maggot! Through the obstacle lane!",3)
		go(Camp.lane,"OBSTACLE LANE","Use WASD to move. Weave through the log walls",
			{{280,490},{300,490},{328,516},{356,490},{384,516},{412,490},{440,516},{468,490},{496,516},{524,490},{550,445}})
		while phase()=="move" do remote:FireServer("move") waitFor(.2) end
		target.Enabled=true
		drill("Now take in your surroundings!",4)
		guide("Look around by moving your mouse. Find your marked target.")
		local start=cam.CFrame.LookVector
		while phase()=="look" do
			waitFor(.1)
			if start:Dot(cam.CFrame.LookVector)<.93 then remote:FireServer("look") end
		end
		go(Camp.range,"RIFLE RANGE","Run to the gap in the sandbags",{{590,434},{655,438}})
		drill("Now take some potshots at those targets!")
		while phase()=="fire" do
			guide(if Camp.near(root.Position,Camp.range,45) then "Click to shoot. Empty the magazine.    •    "..ammo.." / 12" else "Go back to the sandbags to shoot.")
			waitFor(.1)
		end
		drill("When yer magazine is empty, don't forget to reload.")
		while phase()=="reload" or phase()=="loading" do
			guide(if phase()=="reload" then "Hit R to reload." else "Reloading…")
			waitFor(.1)
		end
		target.Enabled=false
		drill("And what happens when the enemy gets too close?",3)
		go(Camp.yard,"BAYONET YARD","Follow the sergeant to the straw dummies",{{665,425},{698,386}})
		while phase()=="switch" do
			guide("Things can get dicey at the front line. Press Q to switch between ranged and melee.")
			waitFor(.1)
		end
		drill("Cold steel! Run that dummy through!",3)
		while phase()=="stab" do
			guide(if player:GetAttribute("DrillSword") then "Get close to a straw dummy and click to strike.    •    "..(player:GetAttribute("DrillStabs") or 0).." / 3" else "Press Q to draw your sword.")
			waitFor(.1)
		end
		drill("And when you're out of options, remember to retreat!")
		go(Camp.track,"SPRINT LANE","Run to the foot of the sprint lane",{{618,330},{605,240},{575,214}})
		scene.lead(Camp.finish,{655,438})
		local finish=Instance.new("Part")
		finish.Anchored,finish.CanCollide,finish.CanQuery,finish.CanTouch,finish.Transparency=true,false,false,false,1
		finish.Size,finish.Position=Vector3.one,Camp.at(Camp.finish,3)
		finish.Parent=world
		marker(finish,"FINISH")
		local distance=0
		while phase()=="sprint" do
			waitFor(.1)
			local there=Camp.near(root.Position,Camp.finish,30)
			if hum.WalkSpeed>16 and hum.MoveDirection.Magnitude>.1 then distance+=hum.WalkSpeed*.1 end
			guide(if there and distance<100 then "Too slow! Sprint back down the lane and up again."
				else "Sometimes the best thing you can do is run away. Hold Ctrl while moving, or double-tap W, and sprint to the finish.")
			if distance>=100 and there and hum.WalkSpeed>16 then remote:FireServer("sprint") end
		end
		finish:Destroy()
		target.Enabled=true
		hits=0
		drill("Now let's do one final target practice. Unload your clip onto your target, then grab it.",7)
		while phase()~="collect" do
			if phase()=="miss" or phase()=="loading" then
				guide("No hits. Press R to reload, then aim at your marked target.")
			elseif player:GetAttribute("DrillSword") then guide("Press Q to draw your rifle.")
			elseif not Camp.near(root.Position,Camp.range,45) then guide("Go back to the gap in the sandbags.")
			else guide("Shoot your target, then sprint to pick it up.    •    "..(if ammo==0 then 12 else ammo).." / 12   |   Hits: "..hits) end
			waitFor(.1)
		end
		guide("Hold Ctrl while moving, or double-tap W, to sprint to your target. Press E to pick it up.")
		local ran=false
		while not ran do
			waitFor(.05)
			ran=hum.WalkSpeed>16 and hum.MoveDirection.Magnitude>.1
		end
		local prompt=Instance.new("ProximityPrompt")
		prompt.ActionText="Pick up" prompt.KeyboardKeyCode=Enum.KeyCode.E
		prompt.RequiresLineOfSight=false
		prompt.MaxActivationDistance=9
		prompt.Parent=scene.target
		prompt.Triggered:Connect(function() remote:FireServer("pickup") end)
		while phase()=="collect" do waitFor(.1) end
		target:Destroy()
		caption.Visible=false
		cinematic(true)
		scene.arrive()
		drill("Line up, maggots! Looks like your newly appointed unit captain has arrived!",7)
		guide("Pick your hero")
		local specialties={"Charge and hold the line","Lead platoons and rally allies","Strike fast and counter","Shoot from range and reposition","Cast bursts of moonlight and acid"}
		local choice
		for i,id in Heroes.starters do
			local h=Heroes.byId[id]
			local b=Ui.plate(cards,U(.186,.92),U(.012+.198*(i-1),.04),true,.3)
			local photo=panel(b,.03,.02,.94,.46)
			photo.BackgroundColor3=h.color
			HeroSelect.headshot(photo,Heroes.buildModel(h))
			text(b,string.upper(h.name),.03,.51,.94,.09,Ui.YELLOW)
			text(b,h.title,.03,.62,.94,.064)
			text(b,string.format("%d HP   /   %s",h.hp,string.upper(h.weapon)),.03,.73,.94,.055,Ui.YELLOW)
			text(b,specialties[i],.06,.82,.88,.13)
			b.Activated:Connect(function()
				if choice then return end
				choice=h remote:FireServer("choose",id)
			end)
		end
		cards.Visible=true
		while phase()~="salute" do waitFor(.1) end
		cards.Visible=false caption.Visible=false
		scene.introduce(choice)
		drill("Great to see you again, "..choice.name..". I see you're here to collect fresh meat for the grinder. How's the front?",9)
		say(choice.name,"As forgiving as ever.",4)
		drill("HA! Just what I like to hear. Say, why don't you show these recruits how it's done?",7)
		say(choice.name,"My pleasure.",3)
		drill("Maggots! Line up for a show!")
		caption.Visible=false
		scene.arena()
		local gunner=char
		remote:FireServer("duel")
		-- Character replication, model descendants and player attributes can arrive
		-- in different frames. Only acknowledge the selected hero's complete rig.
		local deadline=os.clock()+25
		while true do
			local nextChar=player.Character
			local body=nextChar and nextChar:FindFirstChild("HeroBody")
			local nextHum=nextChar and nextChar:FindFirstChildOfClass("Humanoid")
			local nextRoot=nextChar and nextChar:FindFirstChild("HumanoidRootPart")
			if phase()=="handoff" and nextChar~=gunner and nextChar and nextChar.Parent
				and player:GetAttribute("Hero")==choice.id and body and body:GetAttribute("Hero")==choice.id
				and body:FindFirstChild("Body") and nextHum and nextHum.Health>0 and nextRoot and nextRoot.Anchored then
				char,root,hum=nextChar,nextRoot,nextHum
				break
			end
			assert(os.clock()<deadline,"Timed out waiting for the selected tutorial hero")
			waitFor(.05)
		end
		local post=Instance.new("Part")
		post.Anchored=true post.Transparency=1 post.CanCollide=false post.CanQuery=true post.Size=V(3.4,4,2)
		post.Position=scene.ring+V(0,2,0) post.Parent=world
		cinematic(true)
		local name=marker(post,"TREVOR")
		say(choice.name,"Trevor.",3)
		say("TREVOR  /  TRAINING ANT","Go easy on me this time.",5)
		remote:FireServer("ready",char)
		deadline=os.clock()+15
		while phase()~="duel" or root.Anchored do
			assert(os.clock()<deadline and player.Character==char,"Tutorial hero control transfer failed")
			waitFor(.05)
		end
		cinematic(false)
		say("FIELD MANUAL","Different heroes have different abilities. Try them now.",5)
		while player:GetAttribute("DrillHits")~=3 do
			local mask=player:GetAttribute("DrillHits")
			guide("Heroes are much stronger than regular creeps. Left click to attack, Q to switch.  "..(if mask==1 then "Shoot Trevor." elseif mask==2 then "Get close and strike Trevor." else "Land both attacks on Trevor."))
			waitFor(.1)
		end
		say("FIELD MANUAL","Heroes have five abilities that define their play style. Use them now.",5)
		-- Scale practice time to the pace of the range, keeping every action mandatory.
		local endPractice=began+LESSON_SECONDS-TOUR_SECONDS-OUTRO_SECONDS
		local checklist=plate(caption,0,1.06,1,.28)
		local keys={}
		for i,a in choice.abilities do
			keys[i]=text(checklist,i.."  "..a.name,(i-1)*.2+.005,.1,.19,.8)
		end
		for i,a in choice.abilities do
			local _,description=AbilityText.ability(a)
			local slotEnd=os.clock()+math.clamp((endPractice-os.clock())/(6-i),5,42)
			local before=player:GetAttribute("DrillDamage") or 0
			repeat
				local mask=player:GetAttribute("DrillSkills") or 0
				for j,key in keys do
					key.TextColor3=if bit32.band(mask,2^(j-1))~=0 then Ui.GREEN elseif j==i then Ui.YELLOW else Ui.WHITE
				end
				local used=bit32.band(mask,2^(i-1))~=0
				local left=math.max(0,math.ceil(slotEnd-os.clock()))
				local damage=math.round((player:GetAttribute("DrillDamage") or 0)-before)
				local action=if used then "Combine with basic attacks" else "Press "..i
				say("PRACTICE  "..i.." / 5     |     "..a.name.."     |     "..left.."s     |     "..damage.." damage",action..". "..description)
				waitFor(.2)
			until os.clock()>=slotEnd and bit32.band(player:GetAttribute("DrillSkills") or 0,2^(i-1))~=0
		end
		checklist:Destroy()
		remote:FireServer("depart")
		while phase()~="depart" do waitFor(.1) end
		name:Destroy()
		drill("What a guy! Troops, say hello to your new unit commander!",6)
		say("TROOPS","Sir yes sir!",4)
		drill("They're all yours.")
		cinematic(true) caption.Visible=false
		scene.depart()
		fade(0) waitFor(1)
		remote:FireServer("finish")
		while player:GetAttribute("Mode")=="Tutorial" do task.wait(.1) end
	end
	local ok,err=xpcall(play,debug.traceback)
	if connection then connection:Disconnect() end
	if suspended then movement:Enable() end
	surfaces.drillOrigin=nil
	world:Destroy() cards:Destroy() caption:Destroy()
	player:SetAttribute("DrillCamera",nil)
	player:SetAttribute("DrillFade",nil)
	fade(1)
	running=false
	if not ok and player:GetAttribute("Mode")=="Tutorial" then
		warn(err)
		RS.LeaveMode:FireServer()
	end
end
player:GetAttributeChangedSignal("Mode"):Connect(run)
run()
