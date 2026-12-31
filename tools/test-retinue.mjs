// A miniboss's own block: him between two flagbearers, never in the ranks; it keeps by its host, outlives it, and falls with him; far off, both flags are drawn, bigger.
// Kept as numbers he fights as himself, not as three flagbearers (Blocks.think).
// npm install --no-save luau-web@1.5.1 && node tools/test-retinue.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs'),view=read('client/BugView'),blocks=read('server/Blocks')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Clash','client/BugView','shared/BugNet','shared/Units'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local F={spacing=5,files=20}
local V={} local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end end
V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,n) return vec(a.X*n,a.Y*n,a.Z*n) end V.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
local Vector3={new=vec,yAxis=vec(0,1,0)}
local clock,stepCount=0,0 local os={clock=function() return clock end}
local ALLY="Telhi" local BugNet={RETINUE=3} local Traits={mark=function(k,l) k.line=l end}
local flag,king={name="Flag",speed=12},{name="King",speed=10,flank="Flag"} local Units={byName={Flag=flag}}
local function heroOwned(o) return o~=nil and o.hero~=nil end
local Bugs={blocks={},regiments={}} local id=0
function Bugs.newBlock(f,p,fx,fz) id+=1 local k={id=id,faction=f,cx=p.X,cz=p.Z,fx=fx,fz=fz,members={}} table.insert(Bugs.blocks,k) return k end
function Bugs.spawnNumber(f,s,k,o) local b={stats=s,hp=10,faction=f,owner=o} Bugs.join(k,b) return b end
${cut(bugs,'function Bugs.join(block, bug)',"-- Where a block's rank-th place is (files across")}
local function lead(n) for _=1,n or 8 do stepCount+=1 leadRetinues() end end
local army={wings={{at=vec(0,0,500)}},fx=0,fz=-1}
local host=Bugs.newBlock("Enemy",vec(100,0,200),0,-1) host.army=army
for i=1,5 do Bugs.spawnNumber("Enemy",if i==3 then king else flag,host) end
local k=Bugs.blocks[2]
assert(#host.members==4 and #k.members==3 and k.members[2].stats==king and k.members[1].stats==flag and k.members[3].stats==flag,"out of the ranks, between two flags")
assert(not k.army and math.abs(k.cx-100)<=30 and k.cz==202.5,"behind its host's first rank")
host.vx,host.vz=0,-9 lead() assert(k.speed==9 and k.tz==202.5-27 and math.abs(k.tx-k.cx)<1e-9,"at its host's pace")
host.cz=150 lead() assert(k.speed==13.5,"faster when it's left behind") k.cz=100 lead() assert(k.speed==4.5,"slower when it's out in front")
local r={faction="Enemy",army=army,x1=50,z1=140,x2=350,z2=140,vx=0,vz=0} table.insert(Bugs.regiments,r) table.insert(Bugs.blocks,{faction="Enemy",army={},members={1},cx=k.cx,cz=k.cz,fx=0,fz=1})
host.gone=true lead() assert(k.host==r and k.tz==142.5 and k.tx>=50 and k.tx<=350 and k.speed==9,"on with the regiment that took its host in, not with another army")
r.gone=true Bugs.stash={pos=vec(7,0,8)} clock=6 lead() assert(k.tx==7 and k.tz==8,"the last of them: on to the stash")
army.routed=true lead() for _,m in k.members do assert(m.retreat==army.wings[1].at) end
k.boss.hp=0 k.boss.killed=true lead() for _,m in k.members do assert(m.hp==0 and m.killed,"the flags fall with him") end assert(k.dirty)
k.gone=true lead() assert(#retinues==0)
-- one who was on the field with his bearers already
local h2=Bugs.newBlock("Enemy",vec(0,0,0),0,1) h2.forming=true
local a,b={stats=flag,hp=4,live=true},{stats=flag,hp=0} local boss={stats=king,hp=9,live=true,flank={a,b}} a.lead,a.side=boss,-1
Bugs.join(h2,boss) local m=boss.block assert(#h2.members==0 and m.retinue and m.members[1]==a and not a.side and not a.lead and m.members[3]~=b and m.members[3].hp==10,"the bearer he has left, and a new one")
local mine={stats=king,hp=9,owner={hero=1}} Bugs.join(h2,mine) assert(mine.block==h2,"a player's stays among his creeps")
-- far off
local parts,cframes={},{} local camCF={Position=vec(0,0,0)}
local M={} local function at(p) return setmetatable({Position=p,LookVector=vec(0,0,-1)},M) end M.__mul=function(a,v) return a.Position+v end
local turn=setmetatable({},{__add=function(_,p) return p end})
BugNet.bears={[2]=true} BugNet.leads={[1]=true} local looks={{},{y=1,card={size=10,lift=3,flag={size=6}}}}
local taken=0 local function takeFlip(v) taken+=1 v.flip,v.flag={},{} end local function dropFlip(v) taken-=1 v.flip=nil end
local function showCell() end local function flagFrame(_,_,p) return p end
${cut(view,'local GROW_FROM',"-- Draws c's flagbearers among its rows,")}
local c={id=1,kind=1,kind2=2,alive=3,ally=true,flags={}}
drawRetinue(c,at(vec(0,0,-100)),turn,0) assert(taken==2 and c.flags[1].flip.Size.X==10 and c.flags[1].cardBase.X==-5 and c.flags[2].cardBase.X==5,"their own size, one at each side")
drawRetinue(c,at(vec(0,0,-1000)),turn,0) assert(taken==2 and c.flags[2].flip.Size.X==40 and c.flags[2].flag.Size.X==24 and c.flags[2].cardBase.X==20,"four times that at 1000 studs")
drawRetinue(c,at(vec(0,0,-9000)),turn,0) assert(c.flags[1].flip.Size.X==50,"and no more than five")
c.alive=2 drawRetinue(c,at(vec(0,0,-100)),turn,0) assert(taken==1 and c.flags[1].flip.Size.X==10) c.alive=1 c.kind2=0 drawRetinue(c,at(vec(0,0,-100)),turn,0) assert(taken==0,"none once he's alone")
return "Passed: a miniboss and his flags are a block of their own, near and far"
`,'retinue',true)())
console.log(await state.loadstring(`
${cut(read('shared/Rules'),'local Rules = {}','-- Squared distance')}
local B,F={hitShare=0.6},{files=10,spacing=5} local THINK,CONTACT,LANCHESTER_CAP=0.5,11,600
local Blocks,_G,Traits,Mounds={},{},{exposed=function() return 1 end},{fallen=function() end}
local flag,king={hp=45,damage=1,ap=0,light=0,heavy=0,attackCooldown=1},{hp=1500,damage=60,ap=0,light=0,heavy=0,attackCooldown=1}
local man={hp=20,damage=4,ap=0,light=0,heavy=0,attackCooldown=1}
local function block(id,z,...) local k={id=id,s=0,cx=0,cz=z,band=6,dirty=false,members={}} for i,s in {...} do k.members[i]={stats=s,hp=s.hp,kind=1,block=k} end return k end
local k=block(1,0,flag,king,flag) k.retinue,k.boss,k.host=true,k.members[2],{x1=0}
local foe=block(2,5,table.unpack(table.create(40,man))) k.target,foe.target=foe,k
local Bugs={blocks={k,foe},volleys={}}
${cut(blocks,'-- Event queue:','local function wingFiles')}
local function think(pass,now)
${cut(blocks,'-- Fights of blocks kept','-- Regiments: wings far')}end
scan() finish()
return #heap end
for i=1,4 do assert(think(i,i/2)==0,"never by the count") end
local a,b,c=table.unpack(k.members)
assert(a.hp==0 and b.hp==1500-35 and c.hp==45,"ten men a second: one flag, then him, "..b.hp)
local left=0 for _,m in foe.members do left+=m.hp end
assert(left==800-120,"he strikes for himself, "..left)
${cut(blocks,'local function enemyNear','local function stepRegiments')}
k.faction,foe.faction="A","B"
assert(not enemyNear(nil,1,"B",0,0),"no regiment splits for him while his own answers for him") k.host.gone=true
assert(enemyNear(nil,1,"B",0,0),"but for him alone")
return "Passed: as numbers he fights as himself"
`,'retinue numbers',true)())
state.destroy()
