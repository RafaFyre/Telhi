// Fungal Incursion: the shared rules' own self-check, then a whole match of the real server module on a flat field.
// npm install --no-save luau-web@1.5.1 && node tools/test-incursion.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['client/DropShip','client/Incursion.client','client/IncursionPanel']) state.loadstring(read(f),f,true) // compiles
await state.loadstring(`
local Vector3=setmetatable({new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,zero=vector.zero,yAxis=vector.create(0,1,0),zAxis=vector.create(0,0,1)},{})
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end,__mul=function() return any end,__add=function() return any end})
local Zone=(function()
${read('shared/Incursion').replaceAll('.Magnitude','').replaceAll(/assert\(\((.*?)\) (<|>) /g,'assert(vector.magnitude($1) $2 ').replaceAll(/assert\((Incursion\.fly\("dragonfly", IN \+ 1\)) < 0\.01 and (Incursion\.fly\("helicopter", IN \+ 1\)) </g,'assert(vector.magnitude($1) < 0.01 and vector.magnitude($2) <')}
end)()
Zone.selfTest()

local clock=0
local os={clock=function() return clock end}
local waiting={}
local task={wait=function(t) table.insert(waiting,{at=clock+(t or 0),co=coroutine.running()}) coroutine.yield() end}
task.spawn=function(f,...) local ok,e=coroutine.resume(coroutine.create(f),...) if not ok then error(e) end end
task.delay=function(t,f) task.spawn(function() task.wait(t) f() end) end
local function run(seconds)
 for _=1,seconds*10 do clock+=0.1 local due=waiting waiting={}
  for _,w in due do if w.at<=clock+1e-6 then local ok,e=coroutine.resume(w.co) if not ok then error(e) end else table.insert(waiting,w) end end end
end
local function signal() local l={} return {Connect=function(_,f) table.insert(l,f) end,Fire=function(_,...) for _,f in l do f(...) end end} end
local Players={list={},PlayerRemoving=signal(),GetPlayers=function(self) return self.list end}
local function class(name) local self={kids={},ClassName=name} self.Destroy=function() self.gone=true end self.SetAttribute=function() end return self end
local Instance={new=class}
local nestModel={Clone=function() local m={PrimaryPart={}} m.GetPivot=function() return Vector3.zero end m.PivotTo=function() end m.Destroy=function() m.gone=true end return m end}
local missions
local Units=setmetatable({byName=setmetatable({},{__index=function(_,n) return {name=n,hp=if n=="Fungal Nest" then 600 else 30,damage=5} end})},{})
local storage={Shared={Incursion=Zone,Rules="Rules",Surfaces={ground=function() return 0 end},Units=Units,Models={Bugs={["Fungal Nest"]=nestModel}}},SetAttribute=function(_,k,v) missions=v end}
local Rules={pick=function(pool,tier) local most for _,z in pool do if z.minWave<=tier then most=z end end return most end}
storage.Shared.Rules=Rules
local game={GetService=function(_,n) return if n=="Players" then Players elseif n=="ReplicatedStorage" then storage else {JSONEncode=function(_,l) return #l end} end}
local workspace={GetServerTimeNow=function() return clock end}
local live,crashes,flights={},0,{}
local ready=signal()
local modules={Abilities={crash=function(_,_,_,at) crashes+=1 assert(at,"lands where it was sent") end},Bugs={spawn=function(f,s,p) assert(f=="Enemy") local b={hp=s.hp,stats=s,x=p.x,z=p.z} table.insert(live,b) return b end},
 Fx={explode=function() end},HeroBody={ROOT_Y=3},Nav={blocked=function() return false end,free=function(x,z) return x,z end,path=function() return {} end},Turtles={edge=function() return -1024 end},
 Remote=function() return {OnServerEvent=ready,FireAllClients=function(_,...) table.insert(flights,{...}) end} end}
local script={Parent=modules}
local CFrame={lookAt=function(a) return a end}
local UDim2={fromOffset=function() end,fromScale=function() end}
local Color3={fromRGB=function() end}
local Enum=any
local Random={new=function() return {NextNumber=function(_,a,b) return if a then a+math.random()*(b-a) else math.random() end} end}
local function warn(...) error("warned: "..tostring((...))) end
local function require(m) return m end
local Match=(function()
${read('server/Incursion').replaceAll('match = nil :: any','match = nil')}
end)()

local function player(id)
 local p={UserId=id,mode="Incursion"}
 p.GetAttribute=function(_,k) return if k=="Mode" then p.mode else nil end
 function p.born()
  local char={Parent=workspace} local hum={Health=100,SetAttribute=function() end} local root={Position=Vector3.zero,Parent=char}
  char.FindFirstChildOfClass=function(_,c) return if c=="Humanoid" then hum else nil end
  char.FindFirstChild=function() return root end
  p.Character,p.hum,p.root=char,hum,root
 end
 return p
end
Match.spawn=function(p) p.born() end
local ended
local function start(tier,kind) ended=nil live={} flights={} Match.start(tier,kind,function(r) ended=r end) run(4) assert(Match.ready(),"nests laid") end
local a,b=player(1),player(2)
ready:Fire(a) ready:Fire(b)

-- A push: walks in, clears it, wins.
start(1,"push")
assert(missions==3 and #live==3 and Match.spawnCFrame().z< -500,"three nests, and in from outside")
Players.list={a} a.born() run(3)
assert(#flights==0 and Match.status():find("Lives 5") and Match.status():find("3 / 3"),Match.status())
run(15) assert(#live>20 and #live<=3+27,"the crowd fills up and stops: "..#live)
a.root.Position=Vector3.new(live[5].x+20,0,live[5].z) run(1) assert(live[5].march==a.root.Position,"the dead come for a hero near them")
a.root.Position=Vector3.new(5000,0,0) run(1) assert(live[5].march==live[5].home,"and go home when there's none")
live[4].hp=0 local n=#live run(1) assert(#live==n+1,"a fallen one is replaced")
live[1].hp=0 run(1) assert(missions==2 and not ended) live[2].hp=0 live[3].hp=0 run(1) assert(ended=="won","all nests down wins")
Match.stop() Players.list={}

-- A drop at tier 9: both on one bird, each landing with a crash; a life each, then nobody left.
start(9,"drop") Players.list={a,b} a.born() b.born() run(3.5)
assert(#flights==1 and flights[1][2]=="bird" and #flights[1][3]==1 and #flights[1][3][1].riders==2,"they share a bird")
run(10) assert(crashes==2,"two landings")
a.hum.Health=0 assert(Match.respawn(a)) a.born() a.hum.Health=0 b.hum.Health=0 assert(Match.respawn(b)) b.born() run(1) assert(not ended)
b.hum.Health=0 assert(not Match.respawn(b)) run(1) assert(ended=="fallen","no lives and nobody up loses")
-- The next match puts those still here back on their feet.
Match.stop() start(9,"drop") assert(a.hum.Health==100 and b.hum.Health==100)
run(4) a.hum.Health=0 Match.stop() Players.list={}

-- Time runs out.
start(2,"push") Players.list={a} a.born() run(3) run(Zone.TIME) assert(ended=="time")
`,'incursion test',true)()
state.destroy()
console.log('Passed: tiers, nests, flights, a push won, a drop lost, out of time, screens compile')
