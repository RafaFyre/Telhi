// What a battle's start leans on: AI heroes come one at a time, turrets pick the nearest foe without sorting them all,
// and hills are painted voxel for voxel as the plain formula says though most rows are shared.
import {readFileSync} from "node:fs";
import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state=await LuauState.createAsync();
const read=p=>readFileSync(new URL("../src/"+p+".luau",import.meta.url),"utf8").replaceAll("\r","");
function cut(s,a,b){
    const i=s.indexOf(a),j=s.indexOf(b,i);
    if(i<0||j<=i) throw Error("Missing "+a);
    return s.slice(i,j);
}
const vectors=`local V={} V.__index=function(v,k) if k=="Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end return V[k] end
local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end
V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,b) if type(a)=="number" then a,b=b,a end return vec(a.X*b,a.Y*b,a.Z*b) end
V.__div=function(a,b) return vec(a.X/b,a.Y/b,a.Z/b) end
local Vector3={new=vec,zero=vec(),yAxis=vec(0,1,0),one=vec(1,1,1)}
`;
try {
await state.loadstring(`
local list,thought,rounds={},{},0
local PATHS,searched=4,0
local ALLY,FOE="Telhi","Enemy" local foes,fought={},nil
local Surfaces={aloft=false} local Bugs={home={pos=0},combatPaused=false,aiHeroes=list,foeHeroes=foes,targets=function() return {} end}
local attrs={} local ReplicatedStorage={GetAttribute=function(_,k) return attrs[k] end}
local ready=false local Clash,Carnage={ready=function() return ready end},{running=function() return false end}
local function listOf(f) return if f==ALLY then list else foes end local function frontOf() end
local Config={Onslaught={heroes=12},Pvp={team=6,battles={"Clash","Carnage"}}}
local Players={GetPlayers=function() return {1} end}
local _G={}
local function scanEnemies() return {},nil end
local function think(ai) thought[ai]=(thought[ai] or 0)+1 end
local function add(f,pvp) table.insert(listOf(f),{faction=f,pvp=pvp}) end
local function remove(ai) local l=listOf(ai.faction) table.remove(l,table.find(l,ai)) end
local AiHeroes={}
local brain
local task={spawn=function(f) brain=coroutine.create(f) coroutine.resume(brain) end,wait=function(t) coroutine.yield(t) end}
${cut(read("server/AiHeroes"),"-- How many AI heroes each side","return AiHeroes")}
local on=true
local seats=coroutine.create(function() AiHeroes.run(nil,function() return on end) end)
for i=1,11 do
    local _,wait=coroutine.resume(seats)
    assert(#list==i and wait<1,"one AI hero at a time")
end
local _,wait=coroutine.resume(seats)
assert(#list==11 and wait==2)
for _=1,3 do coroutine.resume(brain) end
for _,ai in list do assert(thought[ai]==3,"every hero thinks each round") end
on=false coroutine.resume(seats) assert(#list==0)
-- PVP: six a side with the one player in his seat, once the field is laid out; never in Onslaught; and back to twelve on our side after
on,attrs.Pvp,attrs.BattleType=true,true,"Clash" coroutine.resume(seats) assert(#list==0 and #foes==0,"no field to stand on yet")
ready=true for _=1,14 do coroutine.resume(seats) end assert(#list==5 and #foes==6,"six a side")
for _,ai in list do thought[ai]=nil end coroutine.resume(brain) for _,l in {list,foes} do for _,ai in l do assert(thought[ai]==1 and ai.pvp,"both sides think") end end
attrs.BattleType="Onslaught" for _=1,14 do coroutine.resume(seats) end assert(#list==11 and #foes==0 and not list[1].pvp,"Onslaught stays PVE")
`,"heroes",true)();
await state.loadstring(vectors+`
local clock,seed=100,7
local os={clock=function() return clock end}
local function rnd() seed=(seed*1103515245+12345)%2147483648 return seed/2147483648 end
local ALLY,clash="Ally",false
local CFrame={lookAt=function(a) return setmetatable({},{__mul=function() return a end}) end}
local Surfaces={clear=function() return true end,projectileCover=function() return false end}
local Bugs={blocks={},list={},regiments={}}
function Bugs.aimOf(b) return vec(b.x,3,b.z) end
local gun={range=150,cooldown=.1,shellSpeed=300}
local turrets={{hp=1,ready=0,at=vec(0,10,0),stats=gun,head={PivotTo=function() end}},{hp=0,ready=0,at=vec(),stats=gun}}
for i=1,60 do Bugs.list[i]={hp=1,faction="Enemy",stats={}} end
local shots=0
function Bugs.shoot(_,_,_,_,target)
    shots+=1
    local best,d=nil,150^2
    for _,b in Bugs.list do if b.x^2+b.z^2<d then best,d=b,b.x^2+b.z^2 end end
    assert(target==best,"a turret fires at the nearest")
end
${cut(read("server/Structures"),"local TRIES = 5","-- Where a structure of")}
for i=1,40 do
    for _,b in Bugs.list do b.x,b.z=rnd()*400-200,rnd()*400-200 end
    clock+=1
    fire() fire()
    assert(shots==i,"once a cooldown, and never one that's down")
end
`,"turrets",true)();
await state.loadstring(vectors+`
local SIDE=512
local waits=0
local task={wait=function() waits+=1 end}
local Enum={Material=setmetatable({},{__index=function(t,k) t[k]=k return k end}),PartType={Cylinder="C"},RaycastFilterType={Include=1}}
local Color3={fromRGB=function() return 0 end}
local RaycastParams={new=function() return {} end}
local Region3={new=function(a) return a end}
local H,painted
local cells,roads=0,0
local terrain={SetMaterialColor=function() end,Clear=function() painted=false end}
function terrain:WriteVoxels(from,res,m,f)
    painted=true
    for i=1,#f do for j=1,#f[i] do for k=1,#f[i][j] do
        local x,foot,z=from.X+(i-.5)*res,from.Y+(j-1)*res,from.Z+(k-.5)*res
        local full=math.clamp((H(x,z)-foot)/res,0,1)
        assert(math.abs(f[i][j][k]-full)<1e-9,"a voxel's fill")
        assert(m[i][j][k]==(if full==0 then "Air" elseif math.abs(x-20)<=7 then "Cobblestone" else "Grass"),"a voxel's material")
        cells+=1
        if m[i][j][k]=="Cobblestone" then roads+=1 end
    end end end
end
local ground={Name="Ground",Material="Grass",Size=vec(SIDE,2,SIDE),Position=vec(),IsA=function() return true end}
local road={Name="Road",Material="Cobblestone",Size=vec(12,1,SIDE*2),Position=vec(20,0,0),IsA=function(_,c) return c=="BasePart" end,
    CFrame={PointToObjectSpace=function(_,p) return p-vec(20,0,0) end}}
local workspace={Terrain=terrain}
function workspace:Raycast(o) return if painted then {Position=vec(o.X,H(o.X,o.Z),o.Z)} else nil end
${cut(read("shared/Hills"),"local Hills = {}","do -- self-check")}
local text=Hills.write(32,SIDE/32+1,SIDE/32+1,function(x,z) return 12+10*math.sin(x/90)*math.cos(z/70) end)
local map={GetDescendants=function() return {ground,road} end,FindFirstChild=function(_,n) return if n=="Hills" then {Value=text} else ground end}
H=Hills.of(map)
local _,worst,missed=Hills.paint(map)
assert(worst<1e-6 and missed==0 and cells>2*(SIDE/4)^2 and roads>0)
`,"hills",true)();
await state.loadstring(`
-- the horizon: a batch of parts a frame, the last built first, each back where it was; at once when another battle's takes its place
local function box(name,n) local b={Name=name,kids={}} function b:GetChildren() return table.clone(b.kids) end
 function b:FindFirstChild(k) for _,c in b.kids do if c.Name==k then return c end end return nil end function b:IsA() return false end
 for i=1,n do b.kids[i]={Name=i,box=b,IsA=function() return true end} end return b end
local frames,most,came=0,0,0 local live=nil
local function put(p,to) local t=table.find(p.box.kids,p) if t then table.remove(p.box.kids,t) end if to then assert(to==p.box) table.insert(to.kids,p) came+=1 end end
local building=1 local workspace={} local task={wait=function() frames+=1 most,came=math.max(most,came),0 if live then live() end end}
${cut(read("client/BattleBackground.client"),"local BATCH =","local resetSky").replaceAll("p.Parent = nil","put(p)").replace("held[i][1].Parent = held[i][2]","put(held[i][1],held[i][2])")}
local m,h=box("m",1000),box("Horizon",300) table.insert(m.kids,h)
show(m,1) assert(m.Parent==workspace and #m.kids==1001 and #h.kids==300 and most<=BATCH and frames>=1300//BATCH,"all of it, a batch a frame")
frames=0 live=function() building=2 end show(m,1) assert(frames==1 and #m.kids==1001 and #h.kids==300,"overtaken: whole at once")
`,"horizon",true)();
await state.loadstring(`
-- the hub leaves the world a few milliseconds a frame, children before what holds them
local now,frames,most,gone=0,0,0,0 local os={clock=function() return now end} local total=0
local task={wait=function() frames+=1 most=math.max(most,gone) gone=0 end,spawn=function(f) f() end}
local model={} local list={} for i=1,5000 do local n=i list[n]={Destroy=function() assert(total==5000-n,"children first") total+=1 gone+=1 now+=.00002 end} end
function model:GetDescendants() return list end function model:Destroy() assert(total==5000) self.done=true end
local leaving=nil
${cut(read("client/Hub"),"\t\tleaving = model","\t\tafter()")}
assert(model.done and leaving==nil and most<=151 and frames>=33,"the hub goes in slices")
`,"hub",true)();
console.log("Battle start: heroes one at a time, nearest targets, voxels as before");
} finally { state.destroy(); }
