-- 6 seconds of scheduled server work. Time is simulated, CPU time measured.
-- Ground formations on 75 parallel fronts. Observers stay outside wake range.
local contactPeak, casualtyPeak = 0, 0
local _G = {profAdd=function(name, seconds)
	if name == "Blocks.contact" then contactPeak=math.max(contactPeak, seconds) end
	if name == "Blocks.casualties" then casualtyPeak=math.max(casualtyPeak, seconds) end
end}
local B = {edges={{50,60},{120,140},{300,330},{1000,1100}},liveCap=2500,wakeRate=150,hitShare=0.6}
local F = {size=20,files=10,spacing=5,contact=3}
local Config = {Bands=B,Clash={heroNear=25,routLoss=0.25}}
local Bugs = {blocks={},list={},volleys={},blockById={}}
local ALLY, EMPTY, SIGHT, PITCH = "A", {}, 40, 51
local flightTime = 0
local Flight = (function()
    local os = {clock=function() return flightTime end}
    local warn = error
    -- INSERT_FLIGHT
end)()
local Traits = {}
-- INSERT_TRAITS
local Mounds = {fallen=function() end}
local Climb = {climbs=function() return false end}
local Routes, airTurn, goneBlocks = {}, {}, {}
local observers, heroes = {}, {}
for i=1,12 do
	local x = (i-6.5)*400
	heroes[i]={i=i,x=x,z=-180,root={Parent=true},strength=50,worth=5}
	observers[i]={blocks={},cursors={},x=x,z=250}
end
local Field = {heroes=function() return heroes end}
-- INSERT_RULES
-- INSERT_NET
-- Compare shared and independent encodes, including equal-length lists
-- with different ordering and changing offsets from a preceding section.
do
	local cache, full, short = {}, {}, {}
	for id=1,40 do
		local r={id=id,flag=0,alive=10,kind=1,kind2=0,x=id,z=-id,vx=2,vz=0,facing=0,state=0}
		if id<=20 then table.insert(full,r) else table.insert(short,r) end
	end
	local p={blocks=full,moved=short}
	local function check()
		assert(buffer.tostring(BugNet.pack(p,cache))==buffer.tostring(BugNet.pack(p)), "shared packet mismatch")
	end
	check()
	p.dead={2,3,4}
	check()
	full[19],full[20]=full[20],full[19]
	check()
	short[1],short[2]=short[2],short[1]
	check()
	table.insert(short,table.remove(full))
	check()
	cache={}
	full[1].alive=5
	check()
end
-- INSERT_GRID
local THINK = 1
-- INSERT_AI
local function makeCombat()
	local Blocks = {}
	local CONTACT, NEAR, FAR, LANCHESTER_CAP, THINK = 11,300,1100,600,0.5
	-- INSERT_BANDS
	local function classify(slice)
		-- INSERT_CLASSIFY
	end
	local function fight(pass,now,farCells,splitDeadline)
		-- INSERT_COMBAT
	end
	return classify,fight,deal,cutTo,strength
end
local classify,fight,deal,cutTo,strengthOf=makeCombat()
local function move(splitMotion)
	local dt = 0.1
	Nav.tick()
	-- INSERT_MOVE
end
-- Exercise actual compaction and fallback paths before the timed scenario.
do
	local fast, slow = {speed=10,traits={}}, {speed=5,traits={}}
	local k = {id=1,dirty=true,members={},cx=0,cz=0,tx=0,tz=0,s=0}
	Bugs.blocks[1] = k
	for i=1,10 do
		k.members[i]={stats=fast,hp=10,kind=1,block=k}
	end
	move()
	local original, fourth = k.members, k.members[4]
	deal(k,5)
	deal(k,15)
	deal(k,10)
	local count,first=strengthOf(k)
	assert(count==7 and first==fourth)
	local copy=table.clone(k)
	cutTo(copy,7)
	assert(copy.members[4].hp==10)
	move()
	assert(#k.members==7 and k.members[1]==fourth and k.speed==9)
	if k.uniform then assert(original==k.members) end
	for i,m in k.members do assert(m.rank==i) end
	cutTo(k,5)
	k.members[8]={stats=slow,hp=10,kind=2,block=k}
	k.dirty=true -- a join invalidates a pending prefix removal
	move()
	assert(#k.members==6 and k.speed==4.5 and not k.uniform)
	BugNet.bears[2]=true
	deal(k,10)
	move()
	assert(k.members[5]==k.bearer and k.bearer.kind==2)
	BugNet.bears[2]=nil
	k.members[2].live=true
	k.dirty=true
	k.tx=10
	move()
	assert(k.hasLive and k.marching and k.cx>0)
	local ranked=k.members
	move()
	if Bugs.movePhase then assert(ranked==k.members, "unchanged live ranks rebuilt") end
	local victim=k.members[2]
	deal(k,20)
	move()
	assert(victim.killed and #k.members==3)
	cutTo(k,0)
	move()
	assert(k.gone and #Bugs.blocks==0)
	table.clear(goneBlocks)
end
if Bugs.movePhase then
	local k={id=3, members={{hp=10}}, marching=true,band=5,heroD=600,s=0,cx=0,cz=0,tx=100,tz=0,speed=10}
	Bugs.blocks={k}
	Bugs.movePhase=0
	move()
	move()
	assert(k.cx==0 and k.marchDelay==0.2)
	move()
	assert(math.abs(k.cx-3)<0.00001 and not k.marchDelay)
	move()
	k.fighting=true
	move()
	assert(math.abs(k.cx-5)<0.00001 and not k.marchDelay)
	local original={{id=9,members={},cx=0,cz=0,s=0},k}
	Bugs.blocks=original
	move()
	assert(#original==2 and original[2]==k and #Bugs.blocks==1 and Bugs.blocks[1]==k)
	Bugs.blocks={}
	table.clear(goneBlocks)
end
-- Run the actual server capture, recipient filtering, and packet encoder.
-- Only the Roblox player service, clocks and final network write are simulated.
local bytes, records, checksum, deliveries = 0,0,0,0
local frame, maxDelay, skipped = 0,0,0
local empty = BugNet.empty
function BugNet.empty(packet)
	local result = empty(packet)
	if result then skipped+=1 end
	return result
end
local stepCount, tickTime = 0,0
local sentTo, focusOf, budgetOf, corpses = {}, {}, {}, {}
local Players = {GetPlayers=function() return observers end}
local workspace = {GetServerTimeNow=function() return tickTime end}
local snapshot = {}
local D = {pc=200}
local function shareBudget() end
Bugs.regiments, Bugs.goneRegiments = {}, {}
for _,player in observers do
	player.Parent=true
	focusOf[player]={X=player.x,Z=player.z}
end
function snapshot:FireClient(player,buf)
	local time = buffer.readf64(buf,0)
	assert(time == tickTime and (not player.last or time>player.last))
	maxDelay=math.max(maxDelay,frame-stepCount*6)
	player.last=time
	deliveries+=1
	local count=buffer.readu16(buf,12)
	count+=buffer.readu16(buf,14+count*BugNet.BLOCK)
	assert(count<=300)
	records+=count
	bytes+=buffer.len(buf)
	if VERIFY then
		for offset=0,buffer.len(buf)-1 do
			checksum=(checksum*31+buffer.readu8(buf,offset))%2147483647
		end
	end
end
-- INSERT_REPLICATION
Nav.build({{cf={X=0,Z=0,RightVector={X=1,Z=0},LookVector={X=0,Z=-1}},size={X=120,Z=4}}},-2700,-240,2700,2300)
local types = {}
for i=1,4 do
	types[i]={hp=30,damage=12+i,ap=1,light=1,heavy=0,attackCooldown=1,range=60,ranged=i==4,speed=10,traits={}}
end
-- Keep the old regression fixture alongside real 200-member ranks.
local ranks, formations = 20, 15000
local banner = {kind=5,hp=45,damage=7,ap=1,light=2,heavy=0,attackCooldown=1,range=3.5,speed=12,traits={}}
local armies={{clash=true,blockSize=200},{clash=true,blockSize=200}}
local function newBug(faction,stats)
	return {stats=stats,kind=stats.kind,live=false,faction=faction}
end
-- INSERT_MUSTER

if POPULATION > 0 then
	if BANNERS then BugNet.bears[5] = true end
	ranks, formations = 200, POPULATION//200
	F.size,F.files,PITCH = ranks,20,101
	for kind,stats in types do
		stats.kind=kind
	end
end
for i=1,formations do
	local j = (i-1)//2
	local side = if i%2==1 then 1 else -1
	local x, z = (j%100-50)*PITCH, (j//100)*(if ranks==200 then 60 else 28)
	local kind = (j+j//7)%4+1
	local stats = types[kind]
	local k = {id=i,s=0,army={clash=true},faction=if side==1 then ALLY else "B",cx=x,cz=z-9*side,tx=x,tz=z-4*side,
		fx=0,fz=side,speed=9,ranged=stats.ranged,members={},dirty=true}
	if ranks==200 then
		k.army=armies[if side==1 then 1 else 2]
		if Bugs.muster then
			Bugs.muster(k,stats,if BANNERS then banner else nil,ranks)
		else
			for rank=1,ranks do Bugs.spawnNumber(k.faction,if BANNERS and rank==F.files//2 then banner else stats,k) end
		end
	else
		for rank=1,ranks do
			k.members[rank]={rank=rank,block=k,kind=kind,hp=30,stats=stats}
		end
	end
	Bugs.blocks[i]=k
	Bugs.blockById[i]=k
end
-- Populate ranks and trait summaries with the real formation pass. Restore
-- starting coordinates so neither variant gets a movement head start.
for _, k in Bugs.blocks do
	k.goal = k.tz
	k.tz = k.cz
end
move()
Bugs.buckets = {[0]={},{},{},{},{}}
for _, k in Bugs.blocks do table.insert(Bugs.buckets[k.id%5], k) end
for _, k in Bugs.blocks do k.tz, k.goal = k.goal, nil end
local frames, phases, ticks = {}, {}, {}
local worker, peak, worst, current = nil, 0, nil, {}
local function measure(name,fn,...)
	local start=os.clock()
	local result=fn(...)
	local ms=(os.clock()-start)*1000
	local p=phases[name] or {total=0,peak=0,n=0}
	p.total+=ms
	p.peak=math.max(p.peak,ms)
	p.n+=1
	phases[name]=p
	current[name]=ms
	return result
end
local function resumeAI()
	assert(coroutine.resume(worker))
end
local pass, completedBands = 0, 0
local Blocks = {}
local function schedule()
	local THINK = 0.5
	-- INSERT_SCHEDULE
end
function Blocks.assignBands(slice)
	local grid = if SPLIT then classify(slice) else measure("bands",classify)
	completedBands += 1
	return grid
end
function Blocks.think(grid,splitDeadline)
	pass+=1
	if SPLIT then
		assert(grid and not current.bands, "combat must follow detail assignment on a separate frame")
	else
		grid=Blocks.assignBands()
	end
	local finish=measure("combat",fight,pass,frame/60,grid,splitDeadline)
	if finish then
		local deadline=frame
		local function resume()
			assert(frame==deadline+1,"late combat batch")
			deadline=frame
			finish=measure("resolve",finish)
			if finish then return resume end
		end
		return resume
	end
end
schedule()
local passes, contacts, nextPass = 0,0,1
local motionWorker
local function resumeMovement()
	local ok,err = coroutine.resume(motionWorker,true)
	assert(ok,err)
	if coroutine.status(motionWorker)=="dead" then motionWorker=nil end
end
local function advanceMovement()
	measure("move",resumeMovement)
	if not motionWorker then
		if DEFER then measure("capture",Bugs.capture,{}) else measure("send",Bugs.send,{}) end
	end
end
for index=1,SECONDS*60+8 do
	frame=index
	current={}
	local start=os.clock()
	flightTime = frame/60
	measure("flight",Flight.step,flightTime,Bugs,nil,nil,ALLY)
	if motionWorker then advanceMovement() end
	if frame <= SECONDS*60 and frame>=nextPass and (not worker or coroutine.status(worker)=="dead") then
		worker=coroutine.create(function() Field.target(coroutine.yield) end)
		nextPass=frame+60
		passes+=1
	end
	if coroutine.status(worker)~="dead" then measure("target",resumeAI) end
	local moving=frame%6==0
	if DEFER and moving and pending then measure("forced",Bugs.send,true) end
	local busy=Blocks.advance(1/60,moving)
	if DEFER and not moving and not busy and pending then measure("send",Bugs.send,false) end
	if moving then
		stepCount,tickTime=frame/6,frame/60
		assert(not motionWorker)
		motionWorker=coroutine.create(move)
		advanceMovement()
	else
		measure("nav",Nav.processPending)
	end
	local ms=(os.clock()-start)*1000
	frames[frame]=ms
	if frame%6==0 then table.insert(ticks,ms) end
	if ms>peak then peak,worst=ms,current end
	-- Track peak engagement outside timing. A slow initial target pass can
	-- still be incomplete at the one-second mark.
	if current.combat or current.resolve then
		local count=0
		for _,k in Bugs.blocks do if k.fighting then count+=1 end end
		contacts=math.max(contacts,count)
	end
end
-- Stop producing ticks, but keep timing delivery of the last snapshot.
-- Use the same forced drain deadline as the next movement tick.
if DEFER and pending then
	while pending and frame < stepCount*6+6 do
		frame += 1
		local force = frame == stepCount*6+6
		measure(if force then "forced" else "send",Bugs.send,force)
	end
end
assert(maxDelay<=6, "late client snapshot")
if coroutine.status(worker)~="dead" then passes-=1 end
local alive=0
for _,k in Bugs.blocks do
	alive+=#k.members
	if POPULATION>0 then
		for i,m in k.members do assert(m.rank==i and m.block==k,"rank or owner drift") end
	end
end
assert((not DEFER or not pending) and deliveries+skipped==(SECONDS*10+1)*#observers, "missing client packets: "..deliveries)
assert(pass==SECONDS*2 and completedBands==pass, "missing combat or band pass")
assert(contacts>formations*2/3, "low peak engagement: "..contacts)
assert(alive<formations*ranks and bytes>0, "expected casualties and packed snapshots")
table.sort(frames)
table.sort(ticks)
local lines={string.format("passes %d contact %d survivors %d records %d bytes %d",passes,contacts,alive,records,bytes),
	string.format("frame p95 %.2f tick p50 %.2f p95 %.2f peak %.2f",frames[math.ceil(#frames*0.95)],ticks[math.ceil(#ticks*0.5)],ticks[math.ceil(#ticks*0.95)],peak)}
for name,p in phases do
	table.insert(lines,string.format("%s avg %.2f peak %.2f on worst %.2f total %.1f",name,p.total/p.n,p.peak,worst[name] or 0,p.total))
end
table.insert(lines,string.format("contact batch peak %.2f ms, casualty peak %.2f ms",contactPeak*1000,casualtyPeak*1000))
table.insert(lines, string.format("deliveries %d empty %d max delay %d frames",deliveries,skipped,maxDelay))
if VERIFY then table.insert(lines, "packet checksum "..checksum) end
-- Cross both hysteresis thresholds between assignment and combat.
if SPLIT then
	local assign, resolve = makeCombat()
	local k={cx=heroes[1].x,cz=heroes[1].z+301,band=5,speed=10,members={{hp=1}}}
	Bugs.blocks={k}
	local grid=assign()
	assert(k.band==5)
	k.cz-=2
	resolve(1,1,grid)
	assert(k.band==4, "enter direct combat after moving")
	k.cz=heroes[1].z+329
	grid=assign()
	assert(k.band==4)
	k.cz+=2
	resolve(2,1.5,grid)
	assert(k.band==5, "exit direct combat after moving")
end
-- Compare both roster paths to the original two-grid order, including
-- a tie where the fine grid visits hero 2 first and the coarse grid visits 1.
if SPLIT then
	local original = heroes
	for _, count in {2, 16, 17, 32} do
		heroes = {{x=450,z=0,i=1},{x=150,z=0,i=2}}
		for i=3,count do heroes[i]={x=5000+i,z=0,i=i} end
		local fine, coarse = Field.grid(heroes,300), Field.grid(heroes,1100)
		Bugs.blocks={}
		local expected={}
		for prev=2,6 do
			for _, z in {0,299,300,329,330,999,1000,1099,1100,5000} do
				local x = if z==0 then 300 else 450
				local h,d = Field.nearestIn(fine,300,x,z)
				if d>300 then h,d=Field.nearestIn(coarse,1100,x,z) end
				local band=6
				for j,edge in B.edges do
					if d<edge[if prev<=j+1 then 2 else 1] then band=j+1 break end
				end
				table.insert(expected,{if h then h.i else 1,d,band})
				table.insert(Bugs.blocks,{cx=x,cz=z,members={{hp=1}},band=prev,speed=0})
			end
		end
		classify()
		for j,k in Bugs.blocks do
			local e=expected[j]
			assert(k.nearHero==e[1] and k.heroD==e[2] and k.band==e[3], "hero or band changed")
		end
	end
	heroes=original
end
if DEFER then
	-- Exercise forced delivery when the next heartbeat is another movement
	-- tick, including a departure and live state that changes before packing.
	local player, leaving = {Parent=true}, {Parent=true}
	observers={player,leaving}
	focusOf[player],focusOf[leaving]={X=0,Z=0},{X=0,Z=0}
	local b={id=12,s=0,x=1,z=2,hp=30,stats=types[1],attacks=2,kind=1,ownerIndex=1}
	local k={id=5,cx=4,cz=6,fx=0,fz=1,vx=1,vz=2,s=0,members={b},uniform=true}
	local reg={id=7,x1=1,x2=2,z1=3,z2=4,vx=0,vz=0,count=120}
	Bugs.blocks,Bugs.list,Bugs.regiments={k},{b},{reg}
	Bugs.volleys={{x=1,z=2,from=5,at=10,shells=6,kind=1}}
	Bugs.goneRegiments={32}
	goneBlocks={{id=45}}
	stepCount,tickTime=200,20
	local result=nil
	function snapshot:FireClient(plr,buf)
		assert(not result and plr==player)
		result=BugNet.unpack(buf)
	end
	Bugs.buckets[0]={k}
	Bugs.capture({33})
	leaving.Parent=nil
	b.x,b.hp,b.id=1000,0,99
	k.cx,k.fz,k.members=1000,-1,{}
	reg.count=5
	Bugs.volleys[1]={x=0,z=0,from=4,at=1,shells=1,kind=1}
	Bugs.send(true)
	Bugs.send(true)
	assert(result.time==20 and result.dead[1]==33 and result.goneB[1]==45 and result.goneR[1]==32)
	assert(result.live[1].id==12 and result.live[1].x==1 and result.live[1].hp==1)
	assert(result.blocks[1].x==4 and result.blocks[1].alive==1 and result.blocks[1].facing==0)
	assert(result.regiments[1].count==120 and result.volleys[1].shells==6 and Bugs.volleys[1].shells==1)
	-- Switch to solo, then shrink the live list. Reused slots must reflect only the new tick.
	observers={player}
	Bugs.buckets[0]={}
	Bugs.regiments={}
	b.x,b.hp=1,30
	Bugs.list={b,table.clone(b)}
	Bugs.list[2].id=100
	result=nil
	Bugs.capture({})
	Bugs.send(true)
	assert(#result.live==2 and result.live[1].id==99 and result.live[2].id==100)
	Bugs.list={Bugs.list[2]}
	result=nil
	Bugs.capture({})
	Bugs.send(true)
	assert(#result.live==1 and result.live[1].id==100)
end
-- Focused identity checks after the timed run. Exercise seat changes,
-- prefix casualties, bearer death and fallback after a non-prefix edit.
if POPULATION>0 and BANNERS and Bugs.muster then
	Bugs.spatial=nil
	local k={id=1,army=armies[1],s=0,cx=900,cz=900,tx=900,tz=900,fx=0,fz=1,faction=ALLY}
	Bugs.blocks={k}
	Bugs.muster(k,types[1],banner,ranks)
	local flag=k.bearer
	assert(flag and flag.rank==10)
	-- Direct hits and heals can override the default before a volley.
	local probe=table.clone(k)
	Bugs.muster(probe,types[1],banner,ranks)
	probe.members[1].hp=7.5
	probe.members[2].hp=39
	deal(probe,15.25)
	assert(probe.members[1].hp==0 and probe.members[2].hp==31.25)
	deal(probe,31.25+7*30+4.5)
	assert(probe.bearer.hp==40.5 and probe.members[11].hp==30)
	assert(flag.hp==45 and k.members[1].hp==30)
	local other=k.members[23]
	k.seat=20
	deal(k,90)
	move()
	assert(k.members[20]==flag and k.members[7]==other and other.rank==7)
	deal(k,60)
	move()
	assert(flag.rank==20 and k.members[20]==flag and #k.members==195)
	for i,m in k.members do assert(m.rank==i) end
	cutTo(k,170)
	move()
	assert(not k.bearer and flag.hp==0 and k.uniform and #k.members==170)
	k.members[12].hp=0
	k.dirty=true
	move()
	assert(#k.members==169 and not k.rankOffset)
	for i,m in k.members do assert(m.rank==i and m.hp>0) end
end
return table.concat(lines,"\n")
