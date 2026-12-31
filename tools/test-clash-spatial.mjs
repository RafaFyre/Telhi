import {readFileSync} from "node:fs";
import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state=await LuauState.createAsync();
const read=n=>readFileSync(new URL("../src/server/"+n+".luau",import.meta.url),"utf8");
const slice=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<i)throw Error(a);return s.slice(i,j)};
const bugs=read("Bugs"), blocks=read("Blocks");
try{
state.loadstring(read("LaneWorker.server"),"LaneWorker",true);
for(const name of ["Bugs","Blocks","Field","WarTurtle","Tactics","FormationIndex","Director","Clash","Prof.server","Abilities"])
    state.loadstring(read(name),name,true);
const test=`
do
 local Field={}
 ${slice(read("Field"),"function Field.grid","-- Targets (docs/band-plan.md")}
 math.randomseed(318)
 for _,pitch in {300,1100} do
  local heroes={{x=-50,z=0},{x=50,z=0}}
  for i=3,32 do heroes[i]={x=math.random(-1500,1500),z=math.random(-1500,1500)} end
  local cells,cache=Field.grid(heroes,pitch),{}
  for i=0,4000 do
   local x,z=math.random(-1800,1800),math.random(-1800,1800)
   if i%4==0 then x,z=(i%29-14)*pitch/8,0 end
   local a,d,t=Field.nearestIn(cells,pitch,x,z)
   local b,e,u=Field.nearestIn(cells,pitch,x,z,cache)
   assert(a==b and d==e and t==u,"nearest hero or tie changed")
  end
 end
end
do
 local SIGHT,PITCH,ALLY=40,51,"A"
 local Config,F={Clash={heroNear=25}},{contact=3,files=10,spacing=5}
 ${slice(read("Field"),"local REACH = 80","-- A loose bug's target")}
 ${slice(read("LaneWorker.server"),"local function lanes","actor:BindToMessageParallel")}
 math.randomseed(819)
 local rows={}
 for i=-10,10 do rows[i]={low=-10,high=10} end
 for i=1,1000 do
  PITCH=if i%4<2 then 101 else 51
  local x,z=math.random(-160,160),math.random(-160,160)
  local k={cx=x,cz=z,fx=0,fz=i%2*2-1,faction="B",ranged=i%3==0,
   members={{stats={range=62,ranged=i%3==0}}}}
  local cells={}
  for j=1,30 do
   indexBlock(cells,{cx=x+math.random(-115,115),cz=z+math.random(-115,115),
    faction="A",gone=j%11==0,flies=j%7==0,members={{stats={damage=j%4,attackCooldown=1}}}})
  end
  -- A nonempty hero grid outside sight forces the general search.
  local reference=pickTarget(k,cells,{[99999999]={}}, {},nil,rows,true)
  assert(pickTarget(k,cells,nil,{},nil,rows,true)==reference,"target mismatch "..i)
  if not k.ranged then
   local data=buffer.create(31*24)
   local entries={k}
   buffer.writef64(data,0,x)
   buffer.writef64(data,8,z)
   buffer.writeu8(data,20,2)
   buffer.writei8(data,21,k.fz)
   for _,cell in cells do
    for _,e in cell do
     if e.flies or e.gone then continue end
     local p=#entries*24
     buffer.writef64(data,p,e.cx)
     buffer.writef64(data,p+8,e.cz)
     buffer.writeu32(data,p+16,#entries)
     buffer.writeu8(data,p+20,1)
     table.insert(entries,e)
    end
   end
   local packed=buffer.create(#entries*24)
   buffer.copy(packed,0,data,0,buffer.len(packed))
   local id=buffer.readu32(lanes(packed,2,F.contact,PITCH/2),0)
   assert(entries[id]==reference,"parallel lane mismatch "..i)
  end
 end
end
local Index=(function()
${read("FormationIndex")}
end)()
do
 local all={}
 for i=1,90 do all[i]={id=i,cx=i,cz=0,faction=if i%2==0 then "A" else "B"} end
 local spatial=Index.new(all)
 spatial.engage(all[42],all[13])
 spatial.engage(all[42],all[9])
 local list=spatial.contacts(all)
 assert(#list==3 and list[1]==all[9] and list[2]==all[13] and list[3]==all[42])
 spatial.drop(all[13])
 spatial.transfer(all[9],"A")
 list=spatial.contacts(all)
 assert(#list==2 and list[1]==all[9] and list[2]==all[42])
 for i=14,50 do spatial.engage(all[i],all[9]) end
 assert(spatial.contacts(all)==all)
end
local a,b,c={cx=-1,cz=0,faction="A"},{cx=5000,cz=0,faction="B"},{cx=5001,cz=0,faction="B"}
local index=Index.new({a,b,c})
local heroes={{x=0,z=0,i=1}}
assert(#index.detail(heroes,1100,{})==3)
assert(#index.detail(heroes,1100,{})==0)
heroes[1].x=5000
assert(#index.detail(heroes,1100,{})==3)
b.cx=-200;index.update(b)
assert(#index.query(-200,0,1,{})==1)
assert(#index.detail(heroes,1100,{})==1)
b.cx=5000;index.update(b)
assert(index.fine.B[(5000//40)*100003][1]==b)
b.gone=true;index.drop(b)
assert(#index.query(5000,0,1,{})==1)
index.transfer(c,"A")
assert(index.fine.A[(5000//40)*100003][1]==c and #index.motion==3)
do
 local formations = {}
 math.randomseed(301)
 for i=1,500 do
  formations[i]={members={1},faction=i%2,cx=math.random(-8000,8000),cz=math.random(-8000,8000)}
 end
 local grid=Index.new(formations)
 for i=1,250 do
  local x,z=math.random(-8000,8000),math.random(-8000,8000)
  local best,d=nil,math.huge
  for _,k in formations do
   local distance=(x-k.cx)^2+(z-k.cz)^2
   if k.faction~=i%2 and distance<d then best,d=k,distance end
  end
  local found,d2=grid.closest(i%2,x,z)
  assert(found==best and d2==d)
 end
end
local Color3={fromRGB=function() end}
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
local Surfaces={ground=function() return 0 end}
local Field,Bugs={},{HIGH=5000,list={},blocks={},regiments={}}
local F={size=20,big=200,spacing=5,files=10,lineGap=12}
local Fx={puff=function() end}
local Defense={strike=function(hit,_,...) return hit(...) end,bullet=function() return 1 end}
local Rules={stagger=function() return 0 end}
local BugNet={bears={[2]=true}}
local ALLY="A"
local nextRegimentId=0
function Bugs.newBlock(f,pos)
 local k={members={},cx=pos.X,cz=pos.Z,faction=f}
 table.insert(Bugs.blocks,k)
 return k
end
function Bugs.join(k,m) table.insert(k.members,m);m.block=k;m.rank=#k.members end
function Bugs.hit(m,d) m.hp-=d end
function Field.file() end
${slice(bugs,"local function regimentSlot","-- The same, as high")}
${slice(bugs,"local SHAKE_SHELL","-- A shot of")}
local Nav={free=function(x,z) return x,z end}
${slice(blocks,"local function wingFiles","-- A split appends")}
for _,size in {20,100} do
 for _,sign in {-1,1} do
  Bugs.regiments,Bugs.blocks={},{}
  local army={files={},wings={{}},fx=0,fz=sign,faction="B",blockSize=size,rowDepth=size/2}
  local original={}
  for j=1,3 do
   local file={x=-sign*j*51,z=j*4,wing=1}
   table.insert(army.files,file)
   for row=1,12 do
    local k=Bugs.newBlock("B",Vector3.new(file.x,0,file.z))
    for i=1,size do
     local m={hp=i+30,y=1,stats={hp=200,speed=5},radius=1,kind=if i==5 and row%5==0 then 2 else 1}
     Bugs.join(k,m); original[m]=m.hp
    end
   end
  end
  merge(army,1,army.files,Bugs.blocks)
  local r=Bugs.regiments[1]
  assert(r.count==size*36)
  local aim=Bugs.posOf(r.members[size*22+9])
  local hits=0
  for m,hp in original do
   local p=Bugs.posOf(m)
   if (p.X-aim.X)^2+(p.Z-aim.Z)^2<=12^2 then original[m]=hp-7;hits+=1 end
  end
  assert(hits>1 and hits<30)
  impact({shell=0,damage=7,splash=11},"A",aim,aim,nil,false)
  for m,hp in original do assert(m.hp==hp,"blast mismatch") end
  original[r.members[1]]=nil;r.members[1].hp=0
  split(r)
  for _,k in Bugs.blocks do
   for _,m in k.members do
    assert(original[m]==m.hp and m.block==k and m.regiment==nil)
    original[m]=nil
   end
  end
  assert(next(original)==nil)
 end
end
do
 local _G, goneBlocks = {},{}
 local rev=1
 local Nav={revision=function() return rev end, blocked=function() return false end, open=function() return true end}
 local Climb={climbs=function() return false end}
 local function move()
  local dt=.1
  ${slice(bugs,"-- Blocks: drop the fallen",bugs.includes("-- End formation movement") ? "-- End formation movement" : "updateMarch(now)")}
 end
 Bugs.blocks,Bugs.blockById={},{}
 local army={clash=true}
 for i=1,100 do
  local k={id=i,army=army,s=0,faction="A",cx=i,cz=0,tx=i,tz=0,members={},dirty=true}
  for j=1,20 do Bugs.join(k,{kind=1,hp=10,stats={speed=10,traits={}}}) end
  Bugs.blocks[i],Bugs.blockById[i]=k,k
 end
 local grid=Index.new(Bugs.blocks)
 Bugs.spatial=grid
 Bugs.combatPaused=true
 move()
 assert(#grid.motion==0)
 Bugs.combatPaused=false
 move()
 assert(#grid.motion==0)
 local k=Bugs.blocks[7]
 k.tx=500;grid.wake(k);grid.wake(k)
 assert(#grid.motion==1)
 move()
 assert(k.cx>7 and #grid.motion==1)
 rev+=1
 move()
 assert(#grid.motion==1 and #Bugs.blocks==100)
 local dead=Bugs.blocks[3]
 grid.wake(dead)
 dead.members={}
 move()
 assert(#Bugs.blocks==99 and dead.gone and not grid.parked[dead] and #grid.motion==1)
 k.band,k.heroD=6,math.huge
 Bugs.movePhase=0
 move()
 local x=k.cx
 assert(k.sleepClock and #grid.motion==0)
 move()
 move()
 assert(k.cx==x)
 move()
 assert(math.abs(k.cx-x-k.speed*.3)<1e-6)
 move()
 grid.wake(k)
 assert(math.abs(k.marchDelay-.1)<1e-6 and #grid.motion==1)
 -- Run real field orders and formation movement with a late general.
 local F={contact=2,engage=20}
 local enemy
 local function nearest(_,_,x)
  if enemy then return 2,x,enemy end
  return math.huge
 end
 Nav.clear=Nav.open
 ${slice(read("Field"),"local THINK =", "local SIGHT =")}
 local other={clash=true}
 assert(beginOrders(other,0) and not beginOrders(other,5.999) and beginOrders(other,6))
 local ordinary={}
 assert(beginOrders(ordinary,0) and beginOrders(ordinary,1))
 ${slice(read("Field"),"local function advance(army,", "-- Blocks behind a file")}
 army.fx,army.fz,army.pace=0,1,.82
 army.wings={{at={X=0},goal={X=0,Z=500}}}
 local front=Bugs.blocks[9]
 local file={wing=1,clashX=front.cx}
 local orders=0
 for frame=1,130 do
  if frame~=61 and beginOrders(army,(frame-1)/10) then
   orders+=1
   advance(army,file,front,{}, {}, {},nil)
   grid.wake(front)
  end
  local z0=front.cz
  move()
  assert(math.abs(front.cz-z0-front.speed*.82*.1)<1e-6,"interrupted march at "..frame)
 end
 assert(orders==3)
 enemy=front.cz+2
 assert(beginOrders(army,19))
 advance(army,file,front,{}, {}, {},nil)
 move()
 assert(front.cz==enemy-2 and front.vz==0,"failed to stop at contact")
end
do
 local _G, goneBlocks, stepCount, captures = {}, {}, 0, 0
 local function tick() end
 local Nav={tick=tick,revision=function() return 1 end,shortObstacles=function() return {} end}
 local Routes,Climb,leadRetinues={tick=tick},{tick=tick},tick
 local function finishStep() captures+=1 end
 ${slice(bugs,"local function moveFormations(", "-- Build the hit grid only")}
 ${slice(bugs,"function Bugs.step(", "-- Shots (Config.Enemies")}
 local army={clash=true}
 Bugs.blocks={}
 for i=1,4200 do
  Bugs.blocks[i]={id=i,army=army,s=0,faction="A",cx=i,cz=0,tx=i,tz=0,speed=10,members={{hp=10}}}
 end
 local grid=Index.new(Bugs.blocks)
 Bugs.spatial=grid
 local resume=Bugs.step(.1,1,true)
 assert(resume and captures==0)
 local k=Bugs.blocks[1]
 assert(grid.parked[k])
 k.tx+=20
 grid.wake(k)
 assert(resume() and captures==1 and #grid.motion==1 and grid.motion[1]==k)
 assert(k.cx==1,"new order received retroactive movement")
 Bugs.step(.1,1.1,true)
 assert(k.cx==2 and captures==2)
 for _,b in Bugs.blocks do grid.wake(b) end
 resume=Bugs.step(.1,1.2,true)
 Bugs.spatial=Index.new({})
 assert(resume and not resume() and captures==2,"old tick escaped into new battle")
end
do
 local clock, moves, captures = 0,0,0
 local os={clock=function() return clock end}
 local Bugs={list=table.create(600,true)}
 local stepCount=0
 local function tick() end
 local Nav,Routes,Climb,leadRetinues={tick=tick},{tick=tick},{tick=tick},tick
 local function moveFormations(dt) moves+=1 clock+=0.006 end
 local busy=true
 local function finishStep(dt,now,started,pause)
  assert(dt==0.1 and now==42 and math.abs(clock-started-0.006)<0.00001)
  if pause and busy then coroutine.yield(true) end
  captures+=1
 end
 ${slice(bugs,"function Bugs.step(", "-- Shots (Config.Enemies")}
 local resume=Bugs.step(.1,42,true)
 assert(resume and captures==0 and moves==1)
 clock+=.02
 assert(resume() and captures==1 and moves==1)
 assert(not Bugs.step(.1,42,false) and captures==2)
 resume=Bugs.step(.1,42,true)
 Bugs.spatial={}
 assert(not resume() and captures==2)
 busy,Bugs.spatial=false,nil
 assert(not Bugs.step(.1,42,true) and captures==3,"a quick tick is done in one frame")
end
return "Passed motion batching, cancellation, parking, order wake, terrain, cleanup, index movement, hero teleport, idle, removal, precise blasts, both facings and HP/identity through split"
`;
console.log(...await state.loadstring(test,"Clash spatial tests",true)());
}finally{state.destroy()}
