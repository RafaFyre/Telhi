// The live-bug step (Bugs.luau's finishStep) with about 2,500 bugs in a melee: what it costs, and a checksum of every bug's place, HP and attacks.
// npm install --no-save luau-web@1.5.1 && node tools/bench-live.mjs [an older Bugs.luau: fails unless both fight the same battle]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const nav=read('server/Nav'),climb=read('shared/Climb'),traits=read('shared/Traits'),keywords=read('shared/Keywords')
const battle=(bugs,ticks,fort=false,split=false,surfaces=read('shared/Surfaces'))=>`local FORT,SPLIT=${fort},${split}
local clock=100 local real=os.clock local os={clock=function() return clock end}
local Vector3={new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,yAxis=vector.create(0,1,0),zero=vector.zero}
local typeof=function(v) return type(v) end local _G={}
local F={files=20,spacing=5,size=200,leash=10,heroHits=3} local ALLY="Telhi"
local Config={Creep={leash=40,follow=12},Platoon={spacing=5},AttackWindup=.4,Turtle={run=2}}
local Surfaces={GROUND="Ground",ROOF="Roof",WIRE="Wire",list={}}
${cut(surfaces,'function Surfaces.height(','-- World point p, as high')}
${cut(surfaces,'function Surfaces.over(','-- The world point on s')}
local solidsOf={} local function solidIn() return false end
${cut(surfaces,'local HIDES','-- The highest roof').replace('d.Magnitude','vector.magnitude(d)')}
function Surfaces.below() return nil,0,0,-math.huge end function Surfaces.touching() return true end
function Surfaces.place(_,cx,cz,fx,fz,rank,files,sp) local r,c=(rank-1)//files,(rank-1)%files local a=(c-(files-1)/2)*sp return 0,cx-fz*a-fx*r*sp,cz+fx*a-fz*r*sp end
do local n=64 local h=buffer.create(n*n*4) for j=0,n-1 do for i=0,n-1 do buffer.writef32(h,(j*n+i)*4,3*math.sin(i*.7)*math.cos(j*.5)) end end
 Surfaces.list[1]={kind="Ground",square=true,x0=-768,z0=-768,nu=n,nv=n,cu=24,cv=24,w=1536,d=1536,heights=h,cf={Y=0}} end
local Hills
${cut(nav,'local Nav = {}','-- Every solid part')}
W,H,ox,oz=384,384,-768,-768 grid=buffer.create(W*H) changes=1
for _,b in {{-60,20},{70,-25},{150,10}} do for x=0,3 do for z=0,3 do buffer.writeu8(grid,((b[2]-oz)//4+z)*W+(b[1]-ox)//4+x,1) end end end
function Nav.corner(_,_,_,tx,tz) return tx,tz end function Nav.toStash(_,p) return p end
${cut(read('shared/Rules'),'local Rules = {}','-- Onslaught: the attacking army')}
${cut(read('shared/Rules'),'function Rules.rush','function Rules.selfTest')}
local Traits={LOW=1.5,VULNERABLE=3,CLOUD=12} local SPREAD=8
${cut(traits,'function Traits.drift','-- By keyword.')}
local REACH=6 local Climb={climbs=function(s) return s.climbs==true end,step=function() end,onto=function() return false end}
${cut(climb,'local ends, endsOf','function Climb.step(')}
local Routes={toStash=function() return nil end}
local Follow=(function() ${read('server/Follow').replace(/local Config = require.*\n/,'')} end)()
local BugNet,Units={kindOf={}},{SWAP=1,byName={}} local Dogfight={} local Armory={}
local Defense={warn=function() end} local Fx={puff=function() end,die=function() end} local Mounds={add=function() end,step=function() end}
local ReplicatedStorage={SetAttribute=function() end} local HERO_FEET=3 local GRAVITY=100 local SNARED0
local Bugs={list={},byId={},blocks={},regiments={},aiHeroes={},openBattle=true}
local stepCount,corpses,sleptIds=0,{},{} local function updateMarch() end
function Bugs.capture() end function Bugs.snag() end function Bugs.hit() end function Bugs.knock() end function Bugs.web() end
function Bugs.shoot() end function Bugs.follow() end
-- as much of a CFrame as a fortress's boxes need, turned about Y
local function box(x,y,z,yaw,w,h,d) local c,n=math.cos(yaw),math.sin(yaw) local at,rt,up,bk=vector.create(x,y,z),vector.create(c,0,-n),vector.create(0,1,0),vector.create(n,0,c)
 local cf={X=at.X,Y=at.Y,Z=at.Z,RightVector=rt,UpVector=up,LookVector=-bk}
 function cf:PointToObjectSpace(p) p-=at return vector.create(vector.dot(p,rt),vector.dot(p,up),vector.dot(p,bk)) end
 function cf:PointToWorldSpace(q) return at+rt*q.X+up*q.Y+bk*q.Z end
 return {cf=cf,size=vector.create(w,h,d)} end
${cut(bugs,'function Bugs.setFort(','\ndo\n').replace('(l - q).Magnitude','vector.magnitude(l - q)')}
if FORT then local boxes={} for i=0,66 do boxes[i+1]=box((i%17-8)*22,4+i//17*7,48+(i*7)%5*9,(i*.37)%3,18,8,9) end Bugs.setFort(boxes) end -- as many as the real one's, behind our line
${cut(bugs,'local function rootOf(','-- Kingswrath')}
local people={} function Bugs.heroes() return people end
${cut(bugs,'local function slotOffset(','local Defense = require')}
${cut(bugs,"-- Where a block's rank-th place is (files across",'-- Every regiment member')}
local function regimentSlot() return 0,0 end
${cut(bugs,'function Bugs.posOf(','-- Every living bug:')}
local shots,blows={head=1,tail=0},{head=1,tail=0}
${cut(bugs,'local CLIMB = 24','local function moveFormations(')}
${cut(bugs,bugs.includes('local function placeAll(')?'local function placeAll(':'local function finishStep(','function Bugs.step(').replaceAll('os.clock() - started','real() - started')}
-- The battle. Six blocks a side in the thick of it, a hero's creeps and archers over their heads, foes kept as numbers behind.
local function unit(t) t.traits=t.traits or {} t.speed=t.speed or 12 t.mass=t.mass or 2 t.light,t.heavy=0,0 t.aggro=t.aggro or 45 t.attackCooldown=t.attackCooldown or 1.2 t.ap=0 return t end
local man,ape,bow,wasp,snipe=unit{hp=60,damage=4,range=5},unit{hp=200,damage=9,range=7,mass=8,girth=2,climbs=true},unit{hp=30,damage=5,range=60,ranged=true,aggro=70},
 unit{hp=30,damage=3,range=5,traits={fly=12}},unit{hp=25,damage=12,range=90,ranged=true,aggro=110,traits={focus=true}}
local serial=0
local function bug(faction,s,x,z,live) serial+=1 local b={id=serial,kind=1,x=x,z=z,y=1,s=0,radius=if s==ape then 2.5 else 1.5,faction=faction,stats=s,hp=s.hp,lastAttack=0,attacks=0,live=live,phase=#Bugs.list%2}
 if live then table.insert(Bugs.list,b) Bugs.byId[b.id]=b end return b end
local function block(faction,s,x,z,fz,live,flies) local k={id=#Bugs.blocks+1,faction=faction,members={},cx=x,cz=z,fx=0,fz=fz,s=0,files=20,flies=flies} table.insert(Bugs.blocks,k)
 for i=1,200 do local _,u,v=Bugs.spot(k,i) local b=bug(faction,if i%10==0 then ape else s,u,v,live) b.block,b.rank=k,i k.members[i]=b end return k end
local mine,theirs={},{}
for i=1,6 do local x=(i-3.5)*102 mine[i]=block(ALLY,if i==2 then bow elseif i==5 then snipe elseif i==4 then wasp else man,x,8,-1,true,i==4) theirs[i]=block("Enemy",if i==3 then bow else man,x+20,-8,1,true)
 theirs[i+6]=block("Enemy",man,x,-70,1,false) end
for i=1,12 do local mt={LookVector=vector.create(0,0,-1)} mt.__index=mt mt.__add=function(a) return a end
 local root={Position=vector.create((i-6.5)*45,3,20),Size=vector.create(3,3,2),CFrame=setmetatable({},mt)}
 local hum={Health=100,GetAttribute=function() end} local char={FindFirstChildOfClass=function() return hum end,FindFirstChild=function() return root end}
 local owner={Character=char,hero={}} people[i]={owner=owner,root=root,hum=hum,hero={mass=10}}
 if i<=5 then for j=1,20 do bug(ALLY,if j%4==0 then bow else man,(i-6.5)*45+j,26+j,true).owner=owner end end end
local sum=0 local function mix(n) sum=(sum*31+math.floor(n*1024+.5))%4294967291 end
local costs,most={},#Bugs.list
for tick=1,${ticks} do
 clock+=.1 stepCount+=1
 for i=1,6 do for _,p in {{mine[i],theirs[i]},{theirs[i],mine[i]}} do local k,foe=p[1],p[2]
  k.target=if #foe.members>0 then foe else theirs[i+6]
  if tick%3==0 then k.cz+=k.fz*.4 end -- the lines press on
  if k.dirty then local kept={} for _,m in k.members do if m.hp>0 then table.insert(kept,m) m.rank=#kept end end k.members,k.dirty=kept,false end end end
 for _,p in people do p.root.Position+=vector.create(0,0,if tick%40<20 then -.8 else .8) end
 for i,b in Bugs.list do if not b.block then b.foe=theirs[1+i%6] end if tick%10==1 and i%50==0 then b.foeHero=people[1].root end if tick%17==0 and i%60==0 then b.dodge={x=b.x+5,z=b.z,from=clock,till=clock+.4} end end
 local at=real()
 if SPLIT then local go=coroutine.wrap(finishStep) local more=go(.1,clock,at,true) local first=real()-at -- as Bugs.step: the frame that has the longer part
  if more then at=real() go() end table.insert(costs,math.max(first,real()-at)*1000)
 else finishStep(.1,clock,at) table.insert(costs,(real()-at)*1000) end
 for _,q in {shots,blows} do while q.head<=q.tail do local w=q[q.head] q[q.head]=nil q.head+=1
  if w.isBug and w.target.hp>0 then w.target.hp-=w.dmg if w.target.hp<=0 then w.target.killed=true if w.target.block then w.target.block.dirty=true end end mix(w.target.id) end end end
 for _,b in Bugs.list do mix(b.x) mix(b.z) mix(b.hp) mix(b.attacks) mix(b.hover or 0) end
end
table.sort(costs) local total=0 for _,c in costs do total+=c end
return table.concat({most,#Bugs.list,sum,total/#costs,costs[math.ceil(#costs*.95)]}," ")
`
const run=async(bugs,fort,split,surfaces,ticks=60)=>{const s=await LuauState.createAsync();const [r]=await s.loadstring(battle(bugs,ticks,fort,split,surfaces),'live',true)();s.destroy();return r.split(' ').map(Number)}
const show=(n,[most,left,sum,avg,p95])=>console.log(`${n}: ${most} live, ${left} left, checksum ${sum}, ${avg.toFixed(2)} ms a tick, p95 ${p95.toFixed(2)}`)
const now=read('server/Bugs'),old=process.argv[2]&&fs.readFileSync(process.argv[2],'utf8').replaceAll('\r','')
// the Surfaces.luau of the same copy of src, if it's in one
const its=old&&process.argv[2].replace(/server([\\/])Bugs\.luau$/,'shared$1Surfaces.luau'),ground=its&&its!==process.argv[2]&&fs.existsSync(its)?fs.readFileSync(its,'utf8').replaceAll('\r',''):undefined
for(const fort of [false,true]){
 const name=fort?'by the fortress':'in the open'
 const whole=await run(now,fort),halves=await run(now,fort,true)
 if(halves[2]!==whole[2])throw Error('Over two frames it is another battle')
 show(name+', the longer frame of two',halves)
 if(!old){show(name,whole);continue}
 let a,b;const ms=[[],[]]
 for(let i=0;i<5;i++){a=await run(old,fort,false,ground);b=await run(now,fort);ms[0].push(a[3]);ms[1].push(b[3])} // by turns, so a busy machine slows both
 show(name+', before',a);show(name+', after',b);const mid=l=>l.sort((x,y)=>x-y)[2];console.log(`  median of 5: ${mid(ms[0]).toFixed(2)} to ${mid(ms[1]).toFixed(2)} ms a tick`)
 if(a[2]!==b[2]){console.error('The two fought different battles');process.exitCode=1}
}
