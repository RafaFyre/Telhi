-- All six armies muster in full. Reserves transfer existing blocks only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Config = require(ReplicatedStorage.Shared.Config)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Nav = require(script.Parent.Nav)
local WarTurtle = require(script.Parent.WarTurtle)
local Blocks = require(script.Parent.Blocks)
local Turtles = require(script.Parent.Turtles)
local Wing = require(script.Parent.Wing)
local remote = require(script.Parent.Remote)("ClashGeneral")
local C, F, ALLY = Config.Clash, Config.Field, Config.AllyFaction
local Clash = {}
local match
local rng = Random.new()
local names = { "Left", "Centre", "Right" }
local tactics = {
	{ name = "Aggressive advance", order = "Advance rapidly and press the enemy's flank. Shock troops lead; reserves replace losses.", ranged = .24, pace = 1.1 },
	{ name = "Defensive centre", order = "Secure high or defensible ground near the centre. Ranged troops support the infantry; hold the line.", ranged = .42, pace = .82 },
	{ name = "Combined arms", order = "Keep a broad front and support it with ranged and mobile units. Exploit gaps as they open.", ranged = .32, pace = 1 },
}

local function updateShellrazers(m)
	for si, side in m.sides do
		for _, e in side do
			local range = if m.day < 3 and not m.engaged and not (si==1 and m.alliedEngaged) then 1600 else nil
			for _, slot in e.shellrazers do slot.turtle.reserveRange = range end
		end
	end
end

-- Same access as /stress. Orders during deployment take effect at battle start.
local engage = Instance.new("TextChatCommand")
engage.Name = "ClashEngage"
engage.PrimaryAlias = "/engage"
engage.Triggered:Connect(function(source, text)
	local m = match
	if not m or not source then return end
	local player = Players:GetPlayerByUserId(source.UserId)
	if not player or not (game:GetService("RunService"):IsStudio() or player.UserId == game.CreatorId) then return end
	if text and text:lower():match("^%S+%s+allied%s*$") then
		m.alliedEngaged = true
	else
		m.engaged = true
	end
	if m.phase == "Battle" then updateShellrazers(m) end
end)
engage.Parent = game:GetService("TextChatService")

local function phase(m, name, seconds)
	m.phase, m.untilAt = name, os.clock() + seconds
	Bugs.combatPaused = name ~= "Battle"
	if Bugs.combatPaused and name ~= "Night" then Blocks.pauseCombat() end
	Lighting.ClockTime = if name == "Night" then 0 else 12
	ReplicatedStorage:SetAttribute("ClashPhase", name)
	ReplicatedStorage:SetAttribute("ClashPhaseEnd", workspace:GetServerTimeNow() + seconds)
	ReplicatedStorage:SetAttribute("UpgradeOpen", false)
	ReplicatedStorage:SetAttribute("ClashDay", m.day)
	if name == "Battle" then
		updateShellrazers(m)
		m.nextReserve = os.clock() + C.reinforcementInterval
		ReplicatedStorage:SetAttribute("ClashDayStarted", m.day)
	end
end

local function open(x,z)
	local nx,nz = Nav.free(x,z)
	return Vector3.new(nx,0,nz)
end
local function poolOf(who, ranged)
	local list = {}
	for _, s in who.line do
		if not s.per and (s.ranged == true) == ranged then table.insert(list,s) end
	end
	return if #list > 0 then list else who.line
end

-- What a side's ready-made blocks are drawn from (Carnage.luau's too): its melee and its shooters, one kind a block; its flagbearer; and its
-- minibosses, by turns: one to every F.huge troops, over and above them, each with a small block of his own (Bugs.retinue).
function Clash.roster(who)
	local roster = { melee = poolOf(who, false), ranged = poolOf(who, true), banner = nil :: any, bosses = {} }
	for _, unit in who.line do
		if table.find(unit.keywords or {}, "Miniboss") then
			table.insert(roster.bosses, unit)
		elseif not roster.banner and unit.per and (unit.model:find("Banner Bearer", 1, true) or table.find(unit.armor or {}, "War Banner")) then
			roster.banner = unit
		end
	end
	return roster
end

local function muster(m, faction, who, wingIndex, x, z, fz, width, depth, files)
	local tactic = tactics[wingIndex]
	local at = open(x, z)
	local goal = open(x, 0)
	if wingIndex == 2 then -- look for a defensible spot near the centre of this sector
		local highest = Surfaces.ground(goal.X, goal.Z)
		for dx = -width/4, width/4, 45 do
			for dz = -100, 100, 40 do
				local p = open(x+dx, dz)
				local height = Surfaces.ground(p.X,p.Z)
				if height > highest then goal, highest = p, height end
			end
		end
	end
	local cmd = table.clone(who.general)
	cmd.hp, cmd.speed = C.commanderHp, F.generalSpeed
	local generalHome = open(x,z-fz*45)
	local general = Bugs.spawn(faction,cmd,generalHome)
	local plan={}
	local remaining=files
	local cursor=0
	for lane=1,3 do
		local n=math.floor(remaining/(4-lane)); remaining-=n
		local off=(cursor+(n+1)/2-(files+1)/2)*Field.PITCH
		plan[lane]={at=at+Vector3.new(-fz*off,0,0),goal=goal+Vector3.new(-fz*off,0,0),files=n}
		cursor+=n
	end
	local army = Field.army(faction,general,0,fz,plan)
	for _,file in army.files do file.clashX=file.x end
	army.clash, army.pace, army.tactic = true,tactic.pace,tactic.name
	local entry = { field=army, general=general, faction=faction, index=wingIndex, reserve={}, broken={}, tactic=tactic, start=at, goal=goal }
	local roster = Clash.roster(who)
	local melee, ranged, banner, bosses = roster.melee, roster.ranged, roster.banner, roster.bosses
	local size = m.blockSize
	local every = F.huge // size
	army.blockSize, army.muster = size, at
	army.rowDepth = size / F.files * F.spacing
	local interval = if banner then banner.per // size else 0
	assert(m.armySize % size == 0)
	local per = m.armySize // size
	local active = math.floor(per*(1-C.reserveShare))
	entry.active = active * size
	assert(active >= files and per > active)
	local step = math.min(army.rowDepth, (depth/2-math.abs(z)-200)/math.ceil(per/files))
	step = math.max(5,step)
	for i = 1, per do
		if match ~= m then return nil end
		local fi = (i-1)%files+1
		local row = (i-1)//files
		local file = army.files[fi]
		local boss = if #bosses > 0 and (i-1) % every == every // 2 then bosses[(i-1) // every % #bosses + 1] else nil
		local shooting = row > 0 and not boss and rng:NextNumber() < tactic.ranged
		local stats = Sides.pick(entry,if shooting then ranged else melee,C.tier,rng:NextNumber())
		local p = open(file.x, z - fz*row*step)
		local k = Bugs.newBlock(faction,p,0,fz,false)
		k.army,k.wing,k.started = army,file.wing,size
		k.homeX,k.homeZ = p.X,p.Z
		k.heroD,k.nearHero,k.marching,k.fighting = math.huge,1,false,false
		Traits.mark(k,stats.traits.line)
		local carries = interval > 0 and (i-1) % interval == interval // 2
		Bugs.muster(k,stats,if carries then banner else nil,size)
		if boss then Bugs.retinue(k,boss) end
		if i > active then
			k.reserve = true
			entry.reserve[per-i+1] = k
		elseif row == 0 then
			file.front = k
		else
			local list = if k.ranged then file.shooters else file.queue
			table.insert(list,k)
		end
		if i % (if m.grand then 40 else 100) == 0 then task.wait() end
	end
	-- Leave clearance for the broadside hull behind the last reserve rank.
	local rear = ((per-1)//files)*step
	entry.step, entry.generalHome = step, generalHome
	local count = if m.grand then 10 else 1
	-- Shift the outer lines inward to leave room for the broadside hulls.
	local pitch = 400
	local limit = (C.grand.width - (count-1)*pitch)/2 - 240
	local center = if m.grand then math.clamp(x,-limit,limit) else x
	entry.shellrazers = {}
	for i = 1, count do
		local offset = center-x + (i-(count+1)/2)*pitch
		local home = open(x+offset,z-fz*(rear+110))
		local target = if offset == 0 then goal else open(goal.X+offset,goal.Z)
		-- Three elders on each flank, four in the centre.
		local elder = not m.grand or (if wingIndex==2 then i%3==1 else i%3==2)
		local name = if who.beasts then who.beasts[(i+wingIndex)%#who.beasts+1] elseif elder then "Elder Shellrazer" else "Adult Shellrazer"
		entry.shellrazers[i] = {home=home, turtle=WarTurtle.armyShellrazer(faction,home,fz,target,name,elder)}
	end
	return entry
end

local function countSurvivors(byArmy)
	for _, e in byArmy do
		e.deployed,e.waiting = 0,0
	end
	for _, k in Bugs.blocks do
		local e = byArmy[k.army]
		if e and not k.gone then
			local alive = if k.dirty or k.hasLive then Blocks.strength(k) else #k.members
			if not k.reserve and not k.broken and not k.forming and alive > 0 and alive <= k.started * (1-C.routLoss) then
				-- Keep survivors in the simulation. Ordinary retreat despawns at camp.
				k.broken = true
				k.target,k.foe,k.pri,k.heroT,k.fighting = nil,nil,nil,nil,false
				k.tx,k.tz,k.ts = k.homeX or k.cx,k.homeZ or e.start.Z,nil
				k.fx,k.fz = 0,-e.field.fz
				table.insert(e.broken,k)
				if Bugs.spatial then Bugs.spatial.wake(k) end
			end
			if k.reserve or k.broken then e.waiting += alive else e.deployed += alive end
		end
	end
	for _, r in Bugs.regiments do
		local e = byArmy[r.army]
		if e and not r.gone then
			local alive = if r.dirty then Blocks.strength(r) else r.count
			if r.routed then e.waiting += alive else e.deployed += alive end
		end
	end
end
local function reinforce(entry, deficit)
	while deficit >= entry.field.blockSize and #entry.reserve > 0 do
		local k = table.remove(entry.reserve)
		if not k.gone and #k.members > 0 then
			local wing = entry.field.wings[k.wing]
			if wing.broken then
				local replacement
				for w, other in entry.field.wings do
					if not other.broken then replacement = w; break end
				end
				if not replacement then table.insert(entry.reserve,k); break end
				k.wing = replacement
			end
			deficit -= #k.members
			k.reserve = nil
			Field.file(entry.field,k.wing,k)
		end
	end
end
-- Rebuild each wing once. Merged regiments move by their endpoints, so
-- withdrawing never needs a pass over sleeping soldiers.
local function regroup(m)
	m.returning = {}
	for _, side in m.sides do
		for _, e in side do
			local army = e.field
			local wings = {}
			for w, wing in army.wings do
				wing.reached, wing.farSince, wing.broken = nil,nil,nil
				wings[w] = {files={}, melee={}, ranged={}}
			end
			local function collect(w,k)
				if k and not k.broken and not k.gone and #k.members > 0 then
					local wing = wings[w]
					table.insert(if k.ranged then wing.ranged else wing.melee,k)
				end
			end
			for _, file in army.files do
				file.x, file.z = file.clashX, e.start.Z
				local r = file.regiment
				if r and not r.gone then
					if r.routed then r.routed,r.start = false,Blocks.strength(r) end
					r.returnX1 = r.returnX1 or file.x
					r.returnX2, r.returnZ = file.x, file.z
					continue
				end
				file.regiment = nil
				table.insert(wings[file.wing].files,file)
				collect(file.wing,file.front)
				file.front = nil
			end
			for _, file in army.files do
				for _, list in {file.queue,file.shooters} do
					for _, k in list do collect(file.wing,k) end
					table.clear(list)
				end
			end
			for _, k in e.broken do
				if not k.gone and #k.members > 0 then
					k.broken,k.started = nil,Blocks.strength(k)
					if #wings[k.wing].files > 0 then collect(k.wing,k)
					else Field.file(army,k.wing,k) end
				end
			end
			table.clear(e.broken)
			for _, list in army.sorties do
				for _, k in list do
					if not k.gone and #k.members > 0 then
						local at = army.wings[k.wing].at
						k.tx,k.tz,k.fx,k.fz = at.X,at.Z,army.fx,army.fz
						table.insert(m.returning,k)
					end
				end
			end
			for _, wing in wings do
				local n = #wing.files
				local i = 0
				for _, list in {wing.melee,wing.ranged} do
					for _, k in list do
						if n == 0 then continue end
						local file = wing.files[i%n+1]
						local p = open(file.x,file.z-army.fz*(i//n)*e.step)
						if not file.front then file.front = k
						else table.insert(if k.ranged then file.shooters else file.queue,k) end
						i += 1
						k.homeX,k.homeZ = p.X,p.Z
						k.tx,k.tz,k.fx,k.fz = p.X,p.Z,army.fx,army.fz
						k.s,k.ts,k.air,k.target,k.pri = 0,nil,false,nil,nil
						k.vx,k.vz,k.fighting = 0,0,false
						table.insert(m.returning,k)
					end
				end
			end
			e.general.post = e.generalHome
		end
	end
	m.lastReturn = os.clock()
end

-- March at formation speed, increasing it only when needed to make dawn.
local function marchFraction(distance,speed,dt,remaining)
	if distance<=0.001 or dt>=remaining then return 1 end
	return math.min(1,math.max(dt/remaining,speed*dt/distance))
end

local function withdraw(m,now)
	local dt, remaining = now-m.lastReturn, m.untilAt-m.lastReturn
	if dt<=0 and remaining>0 then return end
	local a = if now >= m.untilAt then 1 else (now-m.lastReturn)/(m.untilAt-m.lastReturn)
	m.lastReturn = now
	local function move(x,to)
		return if a == 1 then to else x+(to-x)*a
	end
	local kept = 0
	for _, k in m.returning do
		if k.gone then continue end
		local dx,dz = k.tx-k.cx,k.tz-k.cz
		local d = math.sqrt(dx*dx+dz*dz)
		local fraction = marchFraction(d,k.speed,dt,remaining)
		k.fighting,k.marchDelay,k.route = false,nil,nil
		if fraction<1 then
			k.returningHome,k.marching = true,true
			k.fx,k.fz = dx/d,dz/d
			k.vx,k.vz = dx*fraction/dt,dz*fraction/dt
			k.cx,k.cz = k.cx+dx*fraction,k.cz+dz*fraction
			kept+=1
			m.returning[kept]=k
		else
			k.cx,k.cz = k.tx,k.tz
			k.fx,k.fz = k.army.fx,k.army.fz
			k.vx,k.vz,k.returningHome,k.marching = 0,0,nil,false
		end
		if Bugs.spatial then Bugs.spatial.moved(k,k.cx,k.cz) end
		if k.hasLive then
			for _, b in k.members do
				if b.live then b.s,b.x,b.z = 0,Bugs.place(k,b.rank) end
			end
		end
	end
	for i=kept+1,#m.returning do m.returning[i]=nil end
	for _, r in Bugs.regiments do
		if r.returnX1 and not r.gone then
			local dx1,dx2 = r.returnX1-r.x1,r.returnX2-r.x2
			local dz1,dz2 = r.returnZ-r.z1,r.returnZ-r.z2
			local d = math.sqrt(math.max(dx1*dx1+dz1*dz1,dx2*dx2+dz2*dz2))
			local fraction = marchFraction(d,r.speed,dt,remaining)
			r.fighting = false
			if fraction<1 then
				r.vx,r.vz = (dx1+dx2)*fraction/(2*dt),(dz1+dz2)*fraction/(2*dt)
				r.x1,r.x2 = r.x1+dx1*fraction,r.x2+dx2*fraction
				r.z1,r.z2 = r.z1+dz1*fraction,r.z2+dz2*fraction
			else
				r.x1,r.x2,r.z1,r.z2 = r.returnX1,r.returnX2,r.returnZ,r.returnZ
				r.vx,r.vz,r.returnX1,r.returnX2,r.returnZ = 0,0,nil,nil,nil
			end
		end
	end
	local function recall(b,p)
		if b.hp > 0 then b.s,b.x,b.z = 0,move(b.x,p.X),move(b.z,p.Z) end
	end
	for _, side in m.sides do
		for _, e in side do
			recall(e.general,e.generalHome)
			for _, slot in e.shellrazers do
				recall(slot.turtle.b,slot.home)
				if a == 1 then slot.turtle.fx,slot.turtle.fz = -e.field.fz,0 end
			end
		end
	end
	if a == 1 then m.returning = nil end
end

local function generalMarkers(m)
	for _, e in m.sides[1] or {} do
		if e.general.hp > 0 then
			local pos = Bugs.posOf(e.general)
			e.marker.Position = Vector3.new(pos.X,Surfaces.ground(pos.X,pos.Z)+5,pos.Z)
		end
		e.prompt.Enabled = m.phase == "Deployment" and e.general.hp > 0
	end
end
local function run(m)
	local map = workspace:WaitForChild("Map")
	local g = map:WaitForChild("Ground")
	-- Keep the original file count. One empty frontage separates adjacent armies.
	local sector, depth = g.Size.X, g.Size.Z
	if m.grand then sector, depth = C.grand.width / C.widthMultiplier, C.grand.depth end
	local files = math.max(3, math.floor(sector / Field.PITCH) - 1)
	local frontage = files * Field.PITCH - F.gap
	local byArmy = {}
	for side, faction in {ALLY,"Enemy"} do
		local who = if side == 1 then Sides.ours else Sides.theirs
		local sign = if side == 1 then 1 else -1
		for i = 1,C.armies do
			local x = g.Position.X + (i-2)*2*frontage
			local e = muster(m,faction,who,i,x,g.Position.Z+sign*depth*.065,-sign,sector,depth,files)
			if not e then return end
			table.insert(m.sides[side],e)
			byArmy[e.field] = e
			if side == 1 then
				local p=Instance.new("Part")
				p.Name=names[i].." General"; p.Size=Vector3.new(6,6,6); p.Transparency=1
				p.Anchored=true; p.CanCollide=false; p.CanQuery=false; p.CanTouch=false; p.Parent=m.folder
				local prompt=Instance.new("ProximityPrompt")
				prompt.ActionText="Discuss battle plan"; prompt.ObjectText=p.Name; prompt.MaxActivationDistance=30
				prompt.RequiresLineOfSight=false; prompt.Enabled=false; prompt.Parent=p
				e.marker,e.prompt=p,prompt
				prompt.Triggered:Connect(function(plr)
					if match==m and m.phase=="Deployment" and e.general.hp>0 and plr:GetAttribute("Mode") and plr:GetAttribute("Mode")~="ProvingGrounds" and plr:GetAttribute("Mode")~="Revelation" then
						m.consulted[plr]=true
						remote:FireClient(plr,names[i],e.tactic.name,e.tactic.order)
					end
				end)
			end
		end
	end
	if match~=m then return end
	m.ready=true
	phase(m,"Deployment",C.deployment)
	while match==m do
		local now = os.clock()
		if m.phase=="Battle" then
			-- Resolve pending fights before the last casualty report of the day.
			if now >= m.untilAt then
				Bugs.combatPaused = true
				Blocks.pauseCombat()
			end
			countSurvivors(byArmy)
			local wave = now >= m.nextReserve and now < m.untilAt
			if wave then m.nextReserve = now + C.reinforcementInterval end
			for si, side in m.sides do
				local left=0
				for _,e in side do
					local active,reserve=e.deployed,e.waiting
					left+=active+reserve
					if wave and active < e.active then
						local size = e.field.blockSize
						local limit = math.max(1,math.floor(e.active*C.reinforcementShare/size))*size
						reinforce(e, math.min(limit,e.active-active))
					end
				end
				m.left[si]=left
				ReplicatedStorage:SetAttribute(if si==1 then "ClashAlliedDead" else "ClashEnemyDead",m.armySize*C.armies-left)
			end
			if m.left[1]==0 or m.left[2]==0 then
				local won=m.left[2]==0 and m.left[1]>0
				local onEnd=m.onEnd
				Clash.stop(); onEnd(won); return
			end
		end
		if m.phase=="Night" then withdraw(m,now) end
		if now>=m.untilAt then
			if m.phase=="Deployment" then phase(m,"Battle",C.dayLength)
			elseif m.phase=="Battle" then
				phase(m,"Night",C.nightLength)
				regroup(m)
			else m.day+=1; phase(m,"Deployment",C.deployment) end
		end
		generalMarkers(m)
		task.wait(if m.phase=="Night" then .2 else 1)
	end
end

function Clash.start(ctx)
	Clash.stop()
	local folder=Instance.new("Folder"); folder.Name="Clash"; folder.Parent=workspace
	local armySize = if ctx.grand then C.grand.armySize else C.armySize
	local m={grand=ctx.grand,armySize=armySize,blockSize=if ctx.grand then C.grand.blockSize else F.size,folder=folder,sides={{},{}},left={armySize*C.armies,armySize*C.armies},day=1,onEnd=ctx.onEnd,consulted={}}
	match=m
	ReplicatedStorage:SetAttribute("ClashAlliedDead",0)
	ReplicatedStorage:SetAttribute("ClashEnemyDead",0)
	ReplicatedStorage:SetAttribute("ClashDayStarted",0)
	phase(m,"Muster",0)
	for _,p in Players:GetPlayers() do p:SetAttribute("ClashWing","Centre") end
	task.spawn(run,m)
end
function Clash.stop()
	if match then match.folder:Destroy(); match=nil end
	Bugs.combatPaused=false
	for _,attr in {"ClashAlliedDead","ClashEnemyDead","ClashPhase","ClashPhaseEnd","ClashDay","ClashDayStarted"} do ReplicatedStorage:SetAttribute(attr,nil) end
	Lighting.ClockTime=16.5
end
function Clash.running() return match~=nil end
function Clash.ready() return match~=nil and match.ready end
function Clash.status(label: string)
	local m=match
	return string.format("%s | CLASH | Day %d | %s %d - %d %s | %s%s",label,m.day,Sides.ours.name,m.left[1],m.left[2],Sides.theirs.name,m.phase,if m.phase=="Muster" then "" else string.format(" %d:%02d",math.ceil(math.max(0,m.untilAt-os.clock()))//60,math.ceil(math.max(0,m.untilAt-os.clock()))%60))
end
-- Where a side's AI heroes come in (1 ours, 2 theirs): by its centre general.
function Clash.base(side: number): Vector3?
	local m = match
	return if m and m.ready then m.sides[side][2].generalHome else nil
end
function Clash.arrival(plr)
	local m=match
	if not m or not m.ready then return nil end
	local wing=table.find(names,plr:GetAttribute("ClashWing")) or 2
	local e=m.sides[1][wing]
	return Bugs.posOf(e.general),e.marker.Position
end
remote.OnServerEvent:Connect(function(plr,wing)
	local m=match
	if not m or m.phase~="Deployment" or not m.consulted[plr] or not plr:GetAttribute("Mode") then return end
	local i=table.find(names,wing)
	if not i or m.sides[1][i].general.hp<=0 then return end
	plr:SetAttribute("ClashWing",wing)
	m.consulted[plr]=nil
	local e=m.sides[1][i]
	local root=plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
	if root and e.general.hp>0 then
		local at=Bugs.posOf(e.general)+Vector3.new(0,0,12)
		local p=open(at.X,at.Z)
		root.CFrame=CFrame.new(p.X,Surfaces.ground(p.X,p.Z)+3,p.Z)
		Turtles.reassign(plr,p)
		Wing.move(plr,p)
		for _,b in Bugs.list do
			if b.owner==plr and b.hp>0 and not b.running then
				b.x,b.z=p.X+math.random(-8,8),p.Z+math.random(-8,8)
				b.s=0; b.rally=nil; b.exact=false; b.march=nil
			end
		end
	end
end)
return Clash
