// Exercise the real Clash director with an in-memory Roblox/formation harness.
// NODE_PATH can point at an existing luau-web installation.
import fs from 'node:fs';
import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')));
const read=p=>fs.readFileSync(new URL('../'+p,import.meta.url),'utf8');
const cfg=read('src/shared/Config.luau');
const script=read('src/server/Clash.luau');
const extract=(name,begin,end)=>{
 const s=read('src/server/'+name+'.luau');
 const a=s.indexOf(begin),b=s.indexOf(end,a);
 if(a<0||b<a)throw Error(begin);
 return s.slice(a,b);
};
const test=String.raw`
do
 local Rules=(function()
 ${read('src/shared/Rules.luau')}
 end)()
 local F={files=10}
 local LANCHESTER_CAP=600
 ${extract('Blocks','local durations = {}','-- Only recycle')}
 assert(clashRate({}, {},20,1)==.5)
 assert(clashRate({files=4},{},200,1)==.2)
 assert(clashRate({}, {ranged=true},100,1)==1)
 assert(clashRate({}, {},6,1)==1)
 local m=matchup(16,16,.1,.1,15,15)
 local a,b=Rules.lanchester(16,16,.1,.1,m.duration)
 assert(math.round(a)==15 and math.round(b)==15)
 assert(matchup(16,16,.1,.1,12,12).duration>m.duration)
 assert(matchup(16,16,.1,.1).duration>matchup(16,16,.1,.1,12,12).duration)
end
local clock=0
local os={clock=function() return clock end}
local V={};V.__index=V
function V.__add(a,b) return setmetatable({X=a.X+b.X,Y=a.Y+b.Y,Z=a.Z+b.Z},V) end
local Vector3={new=function(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end}
do
 ${extract('Field','local function swapFront','-- Keeps a file')}
 local front={army={clash=true},started=20,members=table.create(16,1)}
 local fresh={started=20,members=table.create(19,1)}
 local file={front=front,queue={{started=20,members=table.create(15,1)},fresh}}
 relieve(file);assert(file.front==front)
 table.remove(front.members)
 relieve(file);assert(file.front==fresh and file.queue[2]==front)
end
do
 local LENGTH=360
 local function elder(f,x)
  return {name="Elder Shellrazer",armyGoal=Vector3.new(0,0,0),fx=1,fz=0,b={hp=1,faction=f,x=x,z=0,stats={speed=15}}}
 end
 local t,enemy=elder("A",0),elder("B",2000)
 local turtles={t,enemy}
 local k={army={clash=true},cx=150,cz=-20,members={1}}
 local flank={army=k.army,cx=150,cz=350,members={1}}
 local queries,searches=0,0
 local Surfaces={aloft=false} local Bugs={regiments={},spatial={
  query=function() queries+=1;return {k,flank} end,
  closest=function() searches+=1;return k,150^2+20^2 end}}
 local function steer(_,x,z) return x,z end
 ${extract('WarTurtle','local function relative','local function sideOf')}
 ${extract('WarTurtle','local function broadside','-- One tick')}
 ${extract('WarTurtle','local function clearPath','-- Kills every enemy creep')}
 enemy.reserveRange=1600
 think(nil)
 assert(not t.rival and t.way.X==150 and searches==1 and queries==1)
 assert(Bugs.shellOrders[k].Z < -100 and not Bugs.shellOrders[flank])
 enemy.reserveRange=nil
 think(nil)
 assert(t.rival==enemy.b and t.way.X==600 and searches==1)
 enemy.b.x=190
 think(nil)
 assert(t.way.Z~=0 and searches==1)
 enemy.reserveRange=1600
 think(nil)
 assert(not t.rival and searches==2)
end
do
 local Config={Clash={routLoss=.25}}
 local THINK,B,Field=.5,{splitAt=1000},{nearestIn=function() return nil,math.huge end}
 local r={army={clash=true,wings={{}}},wing=1,count=15,start=20,speed=20,x1=-5,x2=5,z1=0,z2=0,
  goal=Vector3.new(0,0,100),home=Vector3.new(0,0,-10)}
 local Bugs={regiments={r},blocks={}}
 ${extract('Blocks','local function stepRegiments','function Blocks.assignBands')}
 stepRegiments(1,{})
 assert(r.routed and r.z1==-10 and r.army.wings[1].broken)
 stepRegiments(2,{})
 assert(not r.gone and r.count==15 and Bugs.regiments[1]==r)
end
local function event() return {Connect=function() end} end
local function obj(name)
 local o={Name=name,Destroyed=false,Triggered=event(),attrs={}}
 function o:SetAttribute(k,v) self.attrs[k]=v end
 function o:GetAttribute(k) return self.attrs[k] end
 function o:Destroy() self.Destroyed=true end
 return o
end
local command,trigger
local Instance={new=function(name)
 local o=obj(name)
 if name=="TextChatCommand" then
  command=o
  o.Triggered={Connect=function(_,fn) trigger=fn end}
 end
 return o
end}
local ground={Position=Vector3.new(0,0,0),Size=Vector3.new(2048,2,2048)}
local map=obj('Map');map:SetAttribute('BattleWidth',10240)
function map:WaitForChild() return ground end
local workspace={WaitForChild=function() return map end,GetServerTimeNow=function() return clock end}
local cfg=(function()
 local script={Parent={Units={unit=function(u) return u end,list={}}}}
 local function require(m) return m end
 local Vector2={new=Vector3.new}
 local Color3={new=Vector3.new,fromRGB=Vector3.new}
 __CONFIG__
end)()
assert(cfg.Clash.widthMultiplier==5 and not cfg.Clash.tickets and not cfg.Clash.missions)
do
 local Config=cfg
 local map=obj("Map")
 local ground=obj("Ground")
 ground.Size=Vector3.new(2048,1,2048)
 local CFrame={new=function() return 1 end}
 ground.CFrame=1
 function ground:IsA(t) return t=="BasePart" end
 local stash,tower,fort=obj("FoodStash"),obj("Tower1"),obj("FortressBase")
 local pad=obj("HeroSpawn")
 pad.IsA=ground.IsA
 pad.Position, pad.Size, pad.CFrame=Vector3.new(0,0,0),Vector3.new(10,2,10),1
 local children={ground,stash,tower,fort,pad}
 for _,o in children do o.Parent=map end
 local ext
 local Instance={new=function(t) local o=obj(t);if t=="Folder" then ext=o end;return o end}
 function map:GetChildren() return children end
 function map:FindFirstChild(n)
  if n=="ClashGround" and ext and not ext.Destroyed then return ext end
  for _,o in children do if o.Parent==map and o.Name==n then return o end end
 end
 local Enum={Material={Basalt="Basalt"},RaycastFilterType={Include=1}}
 local RaycastParams={new=function() return {} end}
 local task={wait=coroutine.yield}
 local workspace={FindFirstChild=function() return map end,Terrain={
  GetMaterialColor=function() return "original" end,SetMaterialColor=function() end,Clear=function() end}}
 function workspace:Raycast() return {Position=Vector3.new(0,22,0)} end
 local Hills={}
 local BYTE=35
 ${read('src/shared/Hills.luau').split('function Hills.cinderveil')[1].split('-- The same for a map')[0].replace(/^/,'function Hills.cinderveil')}
 local painted=false
 ${read('src/shared/Hills.luau').slice(read('src/shared/Hills.luau').indexOf('function Hills.fitTerrain'),read('src/shared/Hills.luau').indexOf('-- Paints a map'))}
 function Hills.paint(_,grand)
  assert(not painted,"duplicate terrain paint")
  painted=grand
  coroutine.yield()
 end
 local function buildDistrict(m,id) m:SetAttribute("DistrictId",id) end
 local Fungal={has=function(id) return id=="fungal" end,hills=function() return "2048 2 2 ####" end}
 ground.Transparency,ground.CanCollide,ground.CanQuery=0,true,true
 local ReplicatedStorage={Shared={Models={FindFirstChild=function() return nil end}}}
 local World={}
 function World.refresh(_,s) assert(s==stash); World.loading=nil end
 __WIDTH__
 local function enter() World.setClashWidth(true,true,"cinderveil") end
 local a,b=coroutine.create(enter),coroutine.create(enter)
 assert(coroutine.resume(a))
 assert(coroutine.resume(b))
 assert(coroutine.status(b)=="suspended")
 assert(coroutine.resume(a))
 assert(coroutine.resume(b))
 assert(coroutine.status(b)=="dead" and pad.Position.Y==21)
 assert(painted and not ground.CanCollide and not ground.CanQuery and ground.Transparency==1)
 local data=originalFloor.generated.Value
 assert(#data<200000)
 local sample=Hills.read(data,Vector3.new(0,0,0))
 local first=true
 local fitted,mean,worst,missed=Hills.fitTerrain(data,Vector3.new(0,0,0),function(x,z)
  if first then first=false; return nil end
  return sample(x,z)+1.5
 end,function() end)
 assert(missed==0 and math.abs(mean-1.5)<0.01)
 local adjusted=Hills.read(fitted,Vector3.new(0,0,0))
 for _,x in {-6144,0,6144} do
  for _,z in {-1664,0,1664} do assert(adjusted(x,z)==sample(x,z)+1.5) end
 end
 for _,cx in {-6100,0,6100} do
  local lo,hi=100,-1
  for z=-6000,6000,32 do
   local y=sample(cx,z)
   lo,hi=math.min(lo,y),math.max(hi,y)
  end
  assert(hi-lo>15 and lo>=0 and hi<=45)
 end
 assert(map:GetAttribute("BattleWidth")==15360 and map:GetAttribute("BattleDepth")==12800)
 for _,enabled in {true,false,true,false} do
  World.setClashWidth(enabled)
  assert(not originalFloor and ground.Transparency==0 and ground.CanCollide and ground.CanQuery)
  assert(map:GetAttribute("BattleWidth")== (if enabled then 10240 else 2048))
  for _,o in {stash,tower,fort} do assert((o.Parent==map)==not enabled) end
 end
 -- Carnage: the fortress and towers go, the stash stays, whatever was there before; and they come back after.
 for _,before in {false,true} do
  World.setClashWidth(before)
  World.setClashWidth(false,false,nil,true)
  assert(stash.Parent==map and tower.Parent==nil and fort.Parent==nil and not map:FindFirstChild("ClashGround"))
  World.setClashWidth(before)
  for _,o in {stash,tower,fort} do assert((o.Parent==map)==not before) end
 end
 World.setClashWidth(false)
 -- A Fungal Incursion's own ground: the fortress, towers and stash go, whatever was there before, and come back after.
 for _,before in {false,true} do
  World.setClashWidth(before)
  painted=false
  local go=coroutine.create(function() World.setClashWidth(false,false,"fungal") end)
  while coroutine.status(go)~="dead" do assert(coroutine.resume(go)) end
  assert(originalFloor and originalFloor.generated.Value=="2048 2 2 ####" and ground.Transparency==1)
  assert(not map:FindFirstChild("ClashGround"))
  for _,o in {stash,tower,fort} do assert(o.Parent==nil) end
  assert(ground.Parent==map and pad.Parent==map)
  World.setClashWidth(false)
  assert(not originalFloor and ground.Transparency==0)
  for _,o in {stash,tower,fort} do assert(o.Parent==map) end
 end
end
local melee={ranged=false,traits={line='melee'}}
local ranged={ranged=true,traits={line='ranged'}}
local banner={model="Ant Banner Bearer",per=cfg.Field.big}
local boss={model="Super Major",per=cfg.Field.huge,keywords={'Miniboss'},speed=11,hp=1,traits={line='shock'}}
local who={name='Faction',general={},line={melee,ranged,banner,boss},beasts=BEASTS and {'Tarantula Morning','Tarantula Night'} or nil}
local bugs={blocks={},regiments={}}
local spawned,retinues,led=0,0,{}
function bugs.spawn(f,s,p) return {faction=f,stats=s,pos=p,x=p.X,z=p.Z,hp=3000} end
function bugs.posOf(b) return b.pos end
function bugs.newBlock(f,p,fx,fz) local k={faction=f,cx=p.X,cz=p.Z,speed=12,members={}};table.insert(bugs.blocks,k);return k end
do
 local Bugs,F=bugs,cfg.Field
 local BugNet,Climb={bears={[2]=true}},{climbs=function()return false end}
 local function newBug(f,s) return {stats=s,hp=1,faction=f,live=false,kind=if s==banner then 2 else 1} end
 melee.speed,ranged.speed,banner.speed,banner.traits=10,11,9,{}
 melee.hp,ranged.hp,banner.hp=1,1,1
 __SPAWN__
 function Bugs.retinue(k,s) assert(s==boss and #k.members>0) retinues+=1 led[k]=true end
 local muster=Bugs.muster
 function Bugs.muster(k,s,flag,n)
  muster(k,s,flag,n)
  assert(#k.members==n and k.uniform==(not flag) and k.dirty==false)
  assert(k.speed==math.min(s.speed,if flag then flag.speed else s.speed)*.9)
  for i,m in k.members do
   assert(m.army==k.army and m.block==k and m.rank==i and m.muster)
   assert(m.stats==(if flag and i==F.files//2 then flag else s))
   spawned+=1
  end
 end
end
local field={PITCH=51,armies={}}
function field.army(f,g,fx,fz,plan)
 local a={fx=fx,fz=fz,sorties={},files={},wings=plan,faction=f}
 for w,p in plan do for i=1,p.files do table.insert(a.files,{x=p.at.X-fz*(i-(p.files+1)/2)*51,wing=w,queue={},shooters={}}) end end
 table.insert(field.armies,a);return a
end
function field.file(a,w,k) table.insert(a.files[1].queue,k) end
local elders={}
local modules={Config=cfg,Sides={ours=who,theirs=who,pick=function(_,p) return p[1] end},Traits={mark=function(k,line) k.ranged=line=='ranged' end},Surfaces={ground=function() return 0 end},Bugs=bugs,Field=field,Nav={free=function(x,z) return x,z end},WarTurtle={armyShellrazer=function(f,p,_,_,name,elder) p.name=name; p.elder=elder; p.b=bugs.spawn(f,{},p);table.insert(elders,p) return p end},Blocks={pauseCombat=function() end,strength=function(k) return #k.members end},Remote=function() return {OnServerEvent=event(),FireClient=function() end} end}
local attrs=obj('replicated');attrs.Shared=modules
local game={CreatorId=1,GetService=function(_,n) if n=='ReplicatedStorage' then return attrs elseif n=='Players' then return {GetPlayers=function() return {} end,GetPlayerByUserId=function(_,id) return {UserId=id} end} elseif n=="RunService" then return {IsStudio=function() return false end} else return {} end end}
local script={Parent=modules}
local function require(m) return m end
local Random={new=function() return {NextNumber=function() return .3 end} end}
local thread
local task={spawn=function(f,...) thread=coroutine.create(f);assert(coroutine.resume(thread,...)) end,wait=function() coroutine.yield() end}
local Clash=(function()
__CLASH__
end)()
local result=nil
Clash.start({grand=GRAND,onEnd=function(won) result=won end})
local function resume() local ok,e=coroutine.resume(thread);assert(ok,tostring(e)) end
while not Clash.ready() do resume() end
assert(retinues==#bugs.blocks*200//2000,'a miniboss to 2000, in a block of his own: '..retinues)
if GRAND then
 assert(#field.armies==6 and #bugs.blocks==15000)
 assert(#elders==60)
 for wing=1,6 do
  local adults=0
  for i=1,10 do
   local name=elders[(wing-1)*10+i].name
   local e=elders[(wing-1)*10+i]
   if BEASTS then
    assert(name==({"Tarantula Morning","Tarantula Night"})[(i+(wing-1)%3+1)%2+1],"the two take turns")
    if not e.elder then adults+=1 end
   elseif name=="Adult Shellrazer" then adults+=1 assert(not e.elder) else assert(name=="Elder Shellrazer" and e.elder) end
  end
  assert(adults==(if wing%3==2 then 6 else 7))
 end
 for i,p in elders do
 if #elders==6 then assert(p.name=="Elder Shellrazer") end
  assert(math.abs(p.X)+180<7680 and math.abs(p.Z)+180<6400)
  if (i-1)%30~=0 then assert(p.X-elders[i-1].X>360 and p.Z==elders[i-1].Z) end
  if i>30 then
   local opposite=elders[i-30]
   assert(p.X==opposite.X and p.Z==-opposite.Z and p.b.faction~=opposite.b.faction)
  end
 end
 local total,reserves=0,0
 for _,k in bugs.blocks do
  assert(#k.members==200 and math.abs(k.cx)+23<7680 and math.abs(k.cz)+45<6400)
  for i,b in k.members do
   assert(b.block==k and b.rank==i and b.army==k.army and b.hp==1)
  end
  total+=#k.members
  if k.reserve then reserves+=#k.members end
 end
 assert(total==3000000 and reserves==1500000)
 local first=bugs.blocks[1].members
 first[1].hp=0
 assert(first[2].hp==1)
 table.clear(first)
 clock=60;resume();clock=61;resume();assert(bugs.blocks[1251].reserve);clock=90;resume()
 assert(not bugs.blocks[1251].reserve and #bugs.blocks==15000 and Clash.status(''):find('1499800'))
 for _,p in elders do assert(p.reserveRange==1600) end
 return "Cinderveil: 20 adults and 10 elders per side, 3M individual members, map bounds and reserve transfer passed"
end
assert(#field.armies==6 and spawned==300000 and spawned==cfg.Clash.armySize*6 and #elders==6,'six full armies and elders')
assert(attrs:GetAttribute("UpgradeOpen")==false)
for i,p in elders do
 if #elders==6 then assert(p.name=="Elder Shellrazer") end
 local sign=if i<=3 then 1 else -1
 for _,k in bugs.blocks do
  if k.army==field.armies[i] then assert(sign*(p.Z-k.cz)>=100,"elder must clear reserves") end
 end
 assert(math.abs(p.Z)<ground.Size.Z/2-80)
end
for _,base in {1,4} do
 local prev
 for i=base,base+2 do
  local files=field.armies[i].files
  assert(#files==39)
  local lo,hi=math.huge,-math.huge
  for _,file in files do lo=math.min(lo,file.x-22.5);hi=math.max(hi,file.x+22.5) end
  assert(lo>=-5120 and hi<=5120)
  if prev then assert(lo-prev==hi-lo,"gap must equal one army frontage") end
  prev=hi
 end
end
local counts={Telhi=0,Enemy=0};local reserve=0
for _,k in bugs.blocks do counts[k.faction]+=#k.members;if k.reserve then reserve+=#k.members end end
assert(counts.Telhi==150000 and counts.Enemy==150000 and reserve==150000,'exact force and reserves')
assert(attrs:GetAttribute('ClashPhase')=='Deployment' and bugs.combatPaused)
clock=60;resume();assert(attrs:GetAttribute('ClashPhase')=='Battle' and not bugs.combatPaused and attrs:GetAttribute('ClashDayStarted')==1)
for _,e in elders do assert(e.reserveRange==1600) end
local flags,reserveFlags,minis,inFront=0,0,0,0
for _,k in bugs.blocks do
 local n=0
 for _,b in k.members do if b.stats==banner then n+=1 end end
 for _,b in k.members do assert(b.stats~=boss,'a miniboss is never in the ranks') end
 assert(n<=1)
 if led[k] then assert(not k.ranged,'he goes with a melee block') minis+=1 if not k.reserve then inFront+=1 end end
 flags+=n
 if k.reserve then reserveFlags+=n end
end
assert(minis==150 and inFront>=70,'one miniboss to every 2000 troops, half of them on the field from the start')
assert(flags==1500 and reserveFlags==750)
assert(command.PrimaryAlias=="/engage")
trigger({UserId=2})
for _,e in elders do assert(e.reserveRange==1600) end
if EARLY then
 trigger({UserId=1},"/engage allied")
 for i,e in elders do assert((e.reserveRange==nil)==(i<=3)) end
 trigger({UserId=1})
 for _,e in elders do assert(e.reserveRange==nil) end
end
local lost=bugs.blocks[1];table.clear(lost.members)
clock=61;resume();assert(bugs.blocks[126].reserve);clock=90;resume();local after=0
for _,k in bugs.blocks do if k.reserve then after+=#k.members end end
assert(after==reserve-200 and spawned==300000 and Clash.status(''):find('149800'),'transfer existing troops only')
assert(not bugs.blocks[126].reserve and bugs.blocks[127].reserve,'nearest reserve goes first')
table.clear(bugs.blocks[2].members)
bugs.regiments={{army=lost.army,count=200}}
clock=120;resume()
assert(bugs.blocks[127].reserve,'live regiment covers deficit')
bugs.regiments[1].gone=true
table.clear(bugs.blocks[127].members)
table.clear(bugs.blocks[251].members)
clock=150;resume()
assert(not bugs.blocks[128].reserve and not bugs.blocks[376].reserve,'skip dead reserves and refill both armies independently')
assert(bugs.blocks[129].reserve and bugs.blocks[377].reserve,'no excess transfers')
local routed=bugs.blocks[4]
local survivor=routed.members[1]
routed.cz=0
for i=200,152,-1 do table.remove(routed.members) end
clock=151;resume();assert(not routed.broken)
table.remove(routed.members)
clock=152;resume()
assert(routed.broken and routed.tz==routed.homeZ and routed.members[1]==survivor)
local front=bugs.blocks[3]
local home=front.cz
front.speed=math.abs(home)/120
front.cz=0
clock=660;resume();assert(attrs:GetAttribute('ClashPhase')=='Night' and bugs.combatPaused)
assert(attrs:GetAttribute("ClashAlliedDead")==850 and attrs:GetAttribute("ClashEnemyDead")==0)
clock=720;resume();assert(front.cz==home/2)
clock=780;resume();assert(front.cz==home and front.tz==home and not front.marching)
assert(attrs:GetAttribute("ClashAlliedDead")==850)
assert(attrs:GetAttribute('ClashPhase')=='Deployment' and attrs:GetAttribute('ClashDay')==2)
assert(not routed.broken and routed.started==150 and routed.members[1]==survivor)
clock=840;resume();assert(attrs:GetAttribute('ClashPhase')=='Battle' and attrs:GetAttribute('ClashDayStarted')==2)
assert(spawned==300000,'no reinforcements overnight')
for _,e in elders do assert(e.reserveRange==(if EARLY then nil else 1600)) end
clock=1440;resume()
clock=1560;resume()
for _,e in elders do assert(e.reserveRange==(if EARLY then nil else 1600)) end
clock=1620;resume()
assert(attrs:GetAttribute('ClashDayStarted')==3 and attrs:GetAttribute('ClashPhaseEnd')==2220)
for _,e in elders do assert(e.reserveRange==nil,'release at day 3 battle') end
for _,k in bugs.blocks do if k.faction=='Enemy' then table.clear(k.members) end end
clock=1621;resume()
assert(result==true and not Clash.running() and spawned==300000,'no hidden troops or replacements')
return 'Clash: 300000 deployed, 150000 physical reserves, no respawns, elders, day cycle and victory passed'
`.replace('__WIDTH__',()=>read('src/server/World.luau').split('local siegeScenery = {}')[1].split('return World')[0].replace(/^/,'local siegeScenery = {}\n')).replace('__SPAWN__',()=>read('src/server/Bugs.luau').split('local nextBlockId')[0].split('function Bugs.spawnNumber').map((v,i)=>i?'function Bugs.spawnNumber'+v:'').join('')).replace('__CONFIG__',cfg).replace('__CLASH__',()=>script);
const state=await LuauState.createAsync();
try{for(const early of [false,true]) console.log(early?'Early engagement':'Default',...await state.loadstring('local EARLY='+early+'\n'+test,'Clash battle flow',true)());console.log(...await state.loadstring('local GRAND=true\n'+test,'Cinderveil',true)());console.log('Conclave:',...await state.loadstring('local GRAND,BEASTS=true,true\n'+test,'Conclave at Cinderveil',true)());}finally{state.destroy()}

