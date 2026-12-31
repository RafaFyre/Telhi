import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const state=await LuauState.createAsync()
const read=name=>fs.readFileSync(new URL('../src/'+name+'.luau',import.meta.url),'utf8')
for(const name of ['server/Bugs','server/Flight','server/Blocks','server/Fx','client/FxView.client','shared/Units','shared/Heroes','shared/Surfaces'])state.loadstring(read(name),name,true)
const suite=`
local clock=1
local os={clock=function() return clock end}
local warn=error
local V={}
V.__index=V
local function v(x,y,z) return setmetatable({X=x,Y=y or 0,Z=z or 0},V) end
function V.__add(a,b) return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
function V.__sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function V.__mul(a,n) return v(a.X*n,a.Y*n,a.Z*n) end
function V:Dot(b) return self.X*b.X+self.Y*b.Y+self.Z*b.Z end
function V:Lerp(b,t) return self+(b-self)*t end
V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a:Dot(a)) end return V[k] end
local Flight=(function()
${read('server/Flight')}
end)()
local function bug(x,team) return {faction=team or 2,pos=v(x),live=true,hp=5,radius=1} end
local target,other,friend=bug(20),bug(10),bug(5,1)
local heroes={}
local Bugs={list={target,friend},heroes=function() return heroes end,aimOf=function(o)return o.pos end}
local hits={}
local function impact(s,f,a,b,h) table.insert(hits,h or false) end
local function step(dt,cover)
 clock+=dt
 Flight.step(clock,Bugs,impact,cover or function()end,2)
end
local function shot()
 Flight.clear()
 table.clear(hits)
 Flight.launch({},1,v(0),v(20),target,true,0.4)
end
shot() step(.1) assert(#hits==0) step(.31) assert(hits[1]==target,'stationary')
shot() step(.1) target.pos=v(20,5) step(.31) assert(hits[1]==false,'jump')
target.pos=v(20)
table.insert(Bugs.list,other)
shot() step(.41) assert(hits[1]==other,'interception')
shot() step(.41,function()return v(4)end) assert(hits[1]==false,'cover')
Flight.clear()
table.clear(hits)
other.stats={light=1,heavy=0}
local stopped=0
Flight.launch({piercing=true,damage=10,ap=4},1,v(0),v(20),target,true,.4,42,function(point,id) stopped=id end)
step(.21) step(.05) step(.16)
assert(#hits==2 and hits[1]==other and hits[2]==target and stopped==42,"pierce once and stop")
Flight.clear()
table.clear(hits)
other.stats.heavy=4
Flight.launch({piercing=true,damage=10,ap=4},1,v(0),v(20),target,true,.4)
step(.41)
assert(#hits==1 and hits[1]==other,"heavy armor")
do
 local line,man={},{root={Position=v(4),Size=v(2,2,2)},hum={Health=20}}
 for i=1,8 do line[i]=bug(4+i*4) line[i].stats={light=9,heavy=9} end
 local old=Bugs.list
 Bugs.list,heroes=line,{man}
 local function pierce(splash)
  Flight.clear() table.clear(hits) stopped=0
  Flight.launch({pierces=7,splash=splash,damage=10,ap=1},1,v(0),v(60),line[1],true,.6,42,function(_,id) stopped=id end)
  for i=1,7 do heroes={{root=man.root,hum=man.hum}} step(.1) end
 end
 pierce() assert(#hits==7 and hits[1].hum==man.hum and hits[7]==line[6] and stopped==42,"through seven, the hero once")
 pierce(3) assert(#hits==1 and stopped==42,"a bursting round stops at the first")
 line[2].stats.static=true
 pierce() assert(#hits==3 and hits[3]==line[2] and stopped==42,"a building stops it")
 Bugs.list,heroes=old,{}
end
other.pos=v(10,0,-5)
shot() step(.1) other.pos=v(10,0,5) step(.2) assert(hits[1]==other,'crossing')
other.hp=0
local h={root={Position=v(8),Size=v(2,2,2)},hum={Health=20}}
heroes={h}
shot() step(.4) assert(hits[1]==h,'hero interception')
shot() step(.05) h.root.Position=v(8,0,8) step(.36) assert(hits[1]==target,'sidestep')
shot() Flight.clear() step(.5) assert(#hits==0,'reset')
local k,t={cx=0,cz=0},{cx=30,cz=0,members={1,2,3,4},fx=1,fz=0}
local dealt=0
local function volley() Flight.volley(k,t,{shellSpeed=60},10,function(_,n)dealt+=n end,2,5) end
volley() step(.2) assert(dealt==0) t.cx=40 step(.31) assert(dealt==0)
volley() t.cx=45 step(.8) assert(dealt==5,'partial volley')
volley() step(.8) assert(dealt==15,'full volley')
Flight.clear()
heroes={}
Bugs.list={}
for i=1,2500 do Bugs.list[i]=bug(500+i) end
local crossing=bug(12)
crossing.pos=v(12,0,-24)
table.insert(Bugs.list,crossing)
shot() step(.1)
for _,o in Bugs.list do assert(not o.flightPos,"unreachable body indexed") end
crossing.pos=v(12,0,8)
step(.2)
assert(hits[1]==crossing,"outside sample must survive to next sweep")
return 'Flight tests passed, 2501 out-of-range entries skipped and crossing preserved'
`
try{console.log(await state.loadstring(suite,'flight',true)())}finally{state.destroy()}
