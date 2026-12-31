// A hero's creeps past its guard follow it in blocks, which can be numbers (server/Wing.luau).
// npm install --no-save luau-web@1.5.1 && node tools/test-escort.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const section=(src,a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const bugs=read('server/Bugs')
const state=await LuauState.createAsync()
try{
 console.log(...await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local V={}
V.__index=function(v,k) if k=="Magnitude" then return math.sqrt(v.X^2+v.Y^2+v.Z^2) elseif k=="Unit" then return v/v.Magnitude end return V[k] end
local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end
V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,b) return vec(a.X*b,a.Y*b,a.Z*b) end
V.__div=function(a,b) return vec(a.X/b,a.Y/b,a.Z/b) end
local Vector3={new=vec,zero=vec(),one=vec(1,1,1)}
local typeof=function(v) return if type(v)=="table" and v.isPlayer then "Instance" else type(v) end
local clock=0
local os={clock=function() return clock end}
local task={spawn=function() end,wait=function() end}
local function card()
 local c={at={}}
 function c.SetAttribute(_,k,v) c.at[k]=v end
 function c.Destroy() c.gone=true end
 return c
end
local Instance={new=card}
local players={}
local Config={AllyFaction="Telhi",Stash={radius=6},General={heroWorth=20},Platoon={spacing=3.5,size=200},
 Bands={liveCap=2500},Creep={follow=12,guard=100,guardShare=0.5},Field={size=200,files=20,spacing=5,gap=6,big=200,huge=2000,join=300,lineGap=12,formTime=8,contact=3}}
local mods={}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local shared=setmetatable({},{__index=function(_,k) return k end})
local game={GetService=function(_,s) return if s=="ReplicatedStorage" then {Shared=shared} else {GetPlayers=function() return players end} end}
local function require(id) return mods[id] end
mods.Config=Config
mods.Traits={mark=function(k,line) k.line,k.ranged=line,line=="ranged" end}
mods.Field={heroCover=function() return 1e9 end}
mods.BattleSound=any
local F=Config.Field
local ALLY="Telhi"
local Bugs={sideOf=function() return "Telhi" end,list={},blocks={},regiments={},aiHeroes={},stash={pos=vec()},heroList={}}
mods.Bugs=Bugs
${section(bugs,'local function heroOwned(','function Bugs.setFort')}
${section(bugs,'function Bugs.join(','-- Where a block')}
${section(bugs,'function Bugs.countOwned()','-- Numbers member')}
${section(bugs,'function Bugs.removeOwner(','function Bugs.clear')}
function Bugs.seat() end
function Bugs.heroes() return Bugs.heroList end
function Bugs.spawn(_,stats,at,owner,slot,rally)
 local b={stats=stats,hp=stats.hp,x=at.X,z=at.Z,owner=owner,slot=slot,rally=rally,live=true,faction=ALLY}
 table.insert(Bugs.list,b)
 return b
end
local id=0
function Bugs.newBlock(faction,at,fx,fz,forming)
 id+=1
 local k={id=id,faction=faction,members={},cx=at.X,cz=at.Z,tx=at.X,tz=at.Z,fx=fx,fz=fz,forming=forming,since=clock,started=0}
 table.insert(Bugs.blocks,k)
 return k
end
mods.Follow=(function() ${read('server/Follow')} end)()
mods.Mass=(function() ${read('server/Mass')} end)()
local Wing=(function() ${read('server/Wing')} end)()

local plr={isPlayer=true,Parent=true,attrs={}}
function plr.GetAttribute(_,k) return plr.attrs[k] end
function plr.FindFirstChild() return {} end
players[1]=plr
local root={Position=vec(0,3,0),CFrame={LookVector=vec(0,0,-1)}}
Bugs.heroList[1]={owner=plr,root=root,hero={command=100}}
local melee,ranged={hp=10,traits={line="melee"}},{hp=10,traits={line="ranged"}}
local muster=vec(0,0,40)
for slot=1,1000 do
 local b=Wing.creep(plr,if slot%2==0 then melee else ranged,vec(),slot,vec(1,0,1))
 if b.owner~=plr then Wing.muster(b.owner,b,muster,0,-1) end
end
local army=Wing.armies[plr]
local counts=Bugs.countOwned()
assert(counts[plr]==100 and counts[army]==900 and Wing.count(plr)==900,"100 stay his guard, the rest are in blocks")
for _,k in Bugs.blocks do assert(not k.owned and k.hasOwner,"his blocks may be numbers") end
for i=2,12 do players[i]=plr end
assert(Wing.guard()==100,"twelve players keep the whole guard")
for i=13,64 do players[i]=plr end
assert(Wing.guard()*64<=1250 and Wing.guard()>=10,"64 guards take at most half the live cap")
for i=64,2,-1 do players[i]=nil end

clock=20
Wing.think()
local function units() local n,front=0,-math.huge for _,k in army.blocks do n+=#k.members front=math.max(front,-k.tz) end return n,front end
local n,front=units()
assert(n==900 and #army.blocks==6,"they take the field in full blocks and what's left of each kind")
assert(front<0,"behind the hero, who looks down -z")
for _,k in army.blocks do assert(k.fx==0 and k.fz==-1,"facing his way") end
local lead={}
for _,k in army.blocks do lead[k.ranged==true]=math.max(lead[k.ranged==true] or -math.huge,-k.tz) end
assert(lead[false]>=lead[true],"shooters behind")
local places={}
for _,k in army.blocks do places[k.tx..","..k.tz]=true end
local many=0 for _ in places do many+=1 end
assert(many==6,"no two on one spot")
root.Position=vec(0,3,-500)
Wing.think()
assert(select(2,units())>400,"drawn after him")
plr.attrs.FollowPlace="back"
Wing.think()
for _,k in army.blocks do assert(-k.tz>500,"the hero at the back: they're all in front") end
plr.attrs.FollowPlace=nil

-- An enemy at him draws blocks, even one he could handle alone.
table.insert(Bugs.blocks,{id=999,faction="Enemy",members={{stats={hp=25,traits={}},hp=25}},cx=30,cz=-500})
Wing.think()
local met=0
for _,k in army.blocks do if math.abs(k.tx-30)<12 and math.abs(k.tz+500)<12 then met+=1 end end
assert(met==1,"one block meets it")
table.remove(Bugs.blocks)

-- Rally, and back.
Wing.flag(plr,vec(300,0,300)) Wing.order(plr,vec(300,0,300)) Wing.think()
local near=0
for _,k in army.blocks do if (vec(k.tx,0,k.tz)-vec(300,0,300)).Magnitude<600 then near+=1 end end
assert(near==6,"Rally sends them all")
Wing.flag(plr,nil) Wing.order(plr,nil) Wing.think()
assert(select(2,units())>400,"Follow brings them back")

-- The flag alone: only the new ones go.
Wing.flag(plr,vec(800,0,800))
for slot=1001,1200 do local b=Wing.creep(plr,melee,vec(),slot) Wing.muster(b.owner,b,muster,0,-1) end
clock+=20
Wing.think()
local at=0
for _,k in army.blocks do if k.tx==800 and k.tz==800 then at+=#k.members end end
assert(at==200,"the new block to the flag, the rest with him: "..at)
local cards=0
for u,c in army.cards do assert(c.at.Unit==u.id and c.at.Blocks) cards+=1 end
assert(cards==#army.blocks,"a card each")

-- Numbers die with their hero's leaving too. A king's army doesn't.
for _,k in army.blocks do for _,m in k.members do m.live=false end end
local kept={} for _,b in Bugs.list do if b.live then table.insert(kept,b) end end Bugs.list=kept
Bugs.removeOwner(plr)
for _,k in army.blocks do assert(k.dirty) for _,m in k.members do assert(m.hp==0) end end
for _,b in Bugs.list do assert(b.hp==0) end
Bugs.blocks,Bugs.list={},{}
for _,k in army.blocks do k.gone=true end
Wing.think()
assert(Wing.armies[plr]==nil,"and the army goes")
Bugs.heroList[1].hero.army=5000
local king=Wing.raise(plr,{army=5000},melee,vec(),muster,0,-1)
Bugs.removeOwner(plr)
assert(king.hp==10 and not king.owner.escort,"a king's stays")
return "Passed: 1,000 creeps are 100 live and 900 in blocks that follow, fight, rally and leave"
`,'escort',true)())
}finally{state.destroy()}
