// The Conclave's turtles are tarantulas (server/Turtles.luau): deliveries, and the attackers' that stand at their camps.
// NODE_PATH can point at an existing luau-web installation.
import fs from 'node:fs';
import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')));
const read=p=>fs.readFileSync(new URL('../src/'+p,import.meta.url),'utf8');
const turtle=read('shared/Config.luau').match(/Turtle = (\{ every = [^}]+\})/)[1];
const state=await LuauState.createAsync();
try{
 console.log(...await state.loadstring(String.raw`
local clock,sleep=0,0
local os={clock=function() return clock end}
local task={wait=function(n) clock+=n or .02 return n end,delay=function() end,spawn=function(f,...) f(...) end}
local Vector3={new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,zero=vector.zero}
local CFrame={new=function(...) return {...} end}
local kids={}
local folder={ClearAllChildren=function() table.clear(kids) end}
local Instance={new=function(class)
 if class=="Folder" then return folder end
 return setmetatable({at={},SetAttribute=function(s,k,v) s.at[k]=v end},{__newindex=function(s,k,v) rawset(s,k,v) if k=="Parent" and v==folder then table.insert(kids,s) end end})
end}
local ground={CFrame={Z=0},Size={Z=2000}}
local workspace={GetServerTimeNow=function() return clock end,FindFirstChild=function() return {FindFirstChild=function() return ground end} end}
local Config={Turtle=${turtle},Stash={radius=10},Platoon={muster=5},Warband={load=100}}
local spawned={}
local mods={Config=Config,TurtleModel={RAMP={}},ShellrazerSpec=(function() ${read('shared/ShellrazerSpec.luau')} end)(),
 Bugs={stash={pos=Vector3.zero},spawn=function(_,stats,at) local b={hp=1,x=at.X,z=at.Z,stats=stats} table.insert(spawned,b) return b end},
 Nav={free=function(x,z) return x,z end},Sides={ours={},theirs={}}}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local require=function(k) return mods[k] end
mods.TurtleRun=(function() ${read('shared/TurtleRun.luau').replace('a:Lerp(joint,','vector.lerp(a,joint,').replace('joint:Lerp(b,','vector.lerp(joint,b,')} end)()
local game={GetService=function() return {Shared=setmetatable({},{__index=function(_,k) return k end})} end}
local Turtles=(function() ${read('server/Turtles.luau')} end)()
local Run=mods.TurtleRun

local beasts={"Tarantula Morning","Tarantula Night"}
local function deliver() -- one delivery; who brought it and how many
 local n,took=0,0
 task.spawn(function()
  Turtles.send(Vector3.new(0,0,0),nil,nil)
 end)
 return kids[#kids].at.Beast
end
local raised=0
local waits={}
local h={fortress=function() return false end,board=function() return {} end,wanted=function() return 1 end,
 allot=function(n) local out={} for i=1,n do out[i]={} end return out end,
 raise=function() raised+=1 return {hp=1,x=0,z=0} end,arrive=function() end}
-- run never returns: it is left once two deliveries are out.
local function run()
 raised=0
 local n=0
 h.wanted=function() n+=1 if n>2 then error("enough",0) end return 1e9 end
 local ok,why=pcall(Turtles.run,h)
 assert(not ok and why=="enough",why)
 return raised/2
end
assert(run()==Config.Turtle.load and kids[1].at.Beast==nil,"everyone else keeps the turtles")
Turtles.cancel()
mods.Sides.ours.beasts=beasts
assert(run()==Run.BEAST.load,"a tarantula brings more")
assert(#kids==2 and kids[1].at.Beast~=kids[2].at.Beast and table.find(beasts,kids[1].at.Beast),"they take turns")
assert(math.abs(Run.BEAST.load/Run.BEAST.every-Config.Turtle.load/Config.Turtle.every)<.05,"as many troops a second as the turtles")
Turtles.cancel()

local camp=Vector3.new(300,0,-900)
local d=Turtles.standBeast(beasts[1],camp)
assert(#kids==1 and kids[1].at.Beast==beasts[1] and kids[1].at.Size==2)
local landed
Turtles.pour(d,{},function(b) landed=b end)
local b=spawned[1]
assert(b.hover>150,"off its deck")
local last=b.hover
for _=1,400 do clock+=.1 Turtles.tick(clock) if b.hover then assert(b.hover<=last+.001,"down, never up") last=b.hover end if landed then break end end
assert(landed==b and math.abs(b.z-camp.Z)<1 and math.abs(b.x-camp.X)<12,"it lands at the camp")
-- a dragonfly doesn't walk down: it's off at once, from the top, wherever it stood
local up
Turtles.pour(d,{flight="orbit"},function(b) up=b end)
local p=spawned[2] local x,z,h=p.x,p.z,p.hover
clock+=.1 Turtles.tick(clock)
assert(up==p and p.x==x and p.z==z and p.hover==h and h>150 and not p.stun,"it flies off the top of the ramp")
return "Conclave turtles: deliveries by turns, camps and ramps passed"
`,'Conclave turtles',true)());
}finally{state.destroy()}
