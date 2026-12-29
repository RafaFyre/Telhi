// Runs Soundscape and BattleNoise on made-up blocks: their start-up self-checks, which band a sound falls in, and a fight heard from four distances.
// npm install --no-save luau-web@1.5.1 && node tools/test-soundscape.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const heroes=read('shared/Heroes').split('-- The back banner')[0]+'\nreturn Heroes'
const noise=read('client/BattleNoise.client').replace('while true do\n\ttask.wait(STEP)','return function()').replace('spots, steps = {}, 0','spots, steps = {}, 0\n')
const state=await LuauState.createAsync()
try{
 await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end,__mul=function() return any end,__add=function() return any end,__sub=function() return any end,__unm=function() return any end,__div=function() return any end})
local function vec(x,y,z)
 local v={X=x or 0,Y=y or 0,Z=z or 0} v.Magnitude=math.sqrt(v.X^2+v.Y^2+v.Z^2)
 return setmetatable(v,{__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end})
end
local timestamp=os.clock
local clock=0
local os={clock=function() return clock end}
local made={}
local Instance={new=function(class)
 local o={ClassName=class,kids={},Playing=false}
 function o.Play(s) s.Playing=true end
 function o.GetChildren(s) return s.kids end
 table.insert(made,o)
 return setmetatable({},{__index=o,__newindex=function(t,k,v) o[k]=v if k=="Parent" and type(v)=="table" and rawget(getmetatable(v) or {},"__index") and v.kids then table.insert(v.kids,t) end end})
end}
local function sounds(from) local n={} for i=from,#made do if made[i].ClassName=="Sound" then table.insert(n,made[i]) end end return n end
local workspace={CurrentCamera={CFrame={Position=vec(0,0,0)}},Terrain={}}
local Color3,CFrame=any,any
local Enum={RollOffMode={Linear="Linear"},EasingStyle=any}
local TweenInfo={new=function(t) return {Time=t} end}
local task={delay=function() end}
local faded=0
local game={GetService=function(_,s)
 if s=="ReplicatedStorage" then return {Shared={Gear="Gear",Heroes="Heroes",BugNet="BugNet",Surfaces="Surfaces"}} end
 if s=="TweenService" then return {Create=function() return {Play=function() faded+=1 end} end} end
 return {AddItem=function() end}
end}
local mods={Surfaces={ground=function() return 0 end},BugNet={STATE={fighting=2},kinds={{weapons={right="Sword"}},{ranged=true,weapons={right="Gun"}},{ranged=true,weapons={right="Bomb"},lob=true},{ranged=true,bolt=true,weapons={}}}},BugView={blocks={},regiments={}}}
do
 local Vector3={new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,zero=vector.zero,one=vector.one,xAxis=vector.create(1,0,0),yAxis=vector.create(0,1,0),zAxis=vector.create(0,0,1)}
 local Enum=any
 local script={Parent=setmetatable({Models=any},{__index=function(_,k) return k end})}
 local function require(k) return if k=="Guns" then mods.Guns else mods[k] or any end
 mods.Guns=(function() ${read('shared/Guns')}
 end)()
 mods.Gear=(function() ${read('shared/Gear')}
 end)()
 mods.SpiderLord=(function() ${read('shared/SpiderLord')}
 end)()
 mods.Heroes=(function() ${heroes}
 end)()
end
local Vector3={new=vec,one=vec(1,1,1)}
local script={Parent={Soundscape="Soundscape",BugView="BugView"}}
local function require(k) return mods[k] end
mods.Soundscape=(function() ${read('client/Soundscape')}
end)()
local S=mods.Soundscape

-- One-shots: the band by distance, silence past a kind's last, and the gap.
local function heard(kind,d,own)
 local from=#made+1
 S.play(kind,vec(d,0,0),own)
 local s=sounds(from)[1]
 return s and s.SoundGroup.Name
end
for d,name in {[10]="NextTo",[60]="Near",[200]="Far",[700]="ReallyFar"} do
 clock+=1
 assert(heard("sniper",d)==name,"a gun "..d.." studs off is "..name)
 assert(heard("sniper",d)==nil,"another at once is dropped")
 assert(heard("sniper",d,true)==name,"but never your own")
end
clock+=1
assert(heard("sniper",1200)==nil and heard("melee",60)=="Near" and heard("melee",200)==nil and heard("slam",200)==nil and heard("quake",700)=="ReallyFar","reach")
assert(heard("web",60)=="Near" and heard("web",200)==nil,"a web shot")
S.cast("charge",vec(5,0,0))
local kinds=mods.BugNet.kinds
assert(S.shotOf(kinds[2])=="rifle" and S.shotOf(kinds[3])=="melee" and S.shotOf(kinds[4])==nil and S.shotOf({ranged=true,weapons={right="Heavy MG"}})=="lmg","unit shots")

-- Compare the production spatial lookup with the original exhaustive scan.
do
 local SPOT,NEAR,LINGER=60,300,6
 ${noise.slice(noise.indexOf('local function track'),noise.indexOf('local function hush'))}
 local function reference(fights)
  local spots={}
  for _,k in fights do
   local best,limit,first=nil,3600,true
   for _,s in spots do
    local d=(s.x-k.x)^2+(s.z-k.z)^2
    if d<=90000 then first=false end
    if d<=limit then best,limit=s,d end
   end
   if not best then
    best={x=k.x,z=k.z,n=0,sx=0,sz=0,first=first}
    table.insert(spots,best)
   end
   best.n+=1 best.sx+=k.x best.sz+=k.z
  end
  return spots
 end
 local fights={{x=-60,z=0},{x=60,z=0},{x=0,z=0},{x=360,z=0}}
 for i=1,4000 do table.insert(fights,{x=i*719%2401-1200,z=i*131%1801-900}) end
 local start=timestamp()
 local expected=reference(fights)
 local middle=timestamp()
 local got=track({},fights,0)
 local finish=timestamp()
 assert(#got==#expected)
 for i,s in expected do
  local g=got[i]
  assert(g.n==s.n and g.x==s.sx/s.n and g.z==s.sz/s.n and g.first==s.first)
 end
 print("Battle audio 4004 fights, spots / scan ms / grid ms",#got,(middle-start)*1000,(finish-middle)*1000)
end
-- A fight: one spot, its loudest loop the band's, silent ones not playing; hushed once it's over.
local step=(function() ${noise}
end)()
mods.BugView.blocks[1]={state=2,kind=1,x=0,z=0}
mods.BugView.blocks[2]={state=2,kind=1,x=10,z=0}
mods.BugView.blocks[3]={state=1,kind=1,x=0,z=500}
local from=#made+1
local function at(d) workspace.CurrentCamera.CFrame.Position=vec(5,3,d) for _=1,80 do clock+=.1 step() end end
for d,want in {[10]=1,[70]=2,[210]=3,[700]=4} do
 at(d)
 local list=sounds(from)
 assert(#list==4,"one spot, four loops, not "..#list)
 for i,s in list do
  assert(s.Playing==(i==want) and math.abs(s.Volume-(if i==want then .8 else 0))<.02,"loop "..i.." from "..d.." studs: "..s.Volume)
 end
end
mods.BugView.blocks={}
at(700)
assert(faded==4,"a fight that's over fades out")
from=#made+1
mods.BugView.regiments[1]={state=2,kind=2,x1=-400,z1=0,x2=400,z2=0}
at(600)
local shots=sounds(from)
assert(#shots>5 and #shots<20 and shots[1].SoundGroup.Name=="ReallyFar","a regiment of shooters crackles from afar: "..#shots)
`,'soundscape',true)()
 console.log('Passed: four bands, reach, gaps, unit shots, and a fight crossfading between bands')
}catch(e){console.log(e.message.slice(0,600));process.exitCode=1}finally{state.destroy()}
