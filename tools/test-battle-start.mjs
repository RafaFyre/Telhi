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
local Bugs={home={pos=0},combatPaused=false}
local Config={Onslaught={heroes=12}}
local Players={GetPlayers=function() return {1} end}
local _G={}
local function scanEnemies() return {},nil end
local function think(ai) thought[ai]=(thought[ai] or 0)+1 end
local function add() table.insert(list,{}) end
local function remove(ai) table.remove(list,table.find(list,ai)) end
local AiHeroes={}
local brain
local task={spawn=function(f) brain=coroutine.create(f) coroutine.resume(brain) end,wait=function(t) coroutine.yield(t) end}
${cut(read("server/AiHeroes"),"function AiHeroes.run","return AiHeroes")}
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
console.log("Battle start: heroes one at a time, nearest targets, voxels as before");
} finally { state.destroy(); }
