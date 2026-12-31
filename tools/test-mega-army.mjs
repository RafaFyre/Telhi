// Revelation's armies are the game's own soldiers, near and far (server/MegaArmy.luau): the real Bugs, Blocks, Field, Flight and Clash's rosters on the real mega
// map (battle-stand.mjs). field: the card's numbers stand as blocks and regiments, wake before a hero and go back, no man lost or made, and his packets put them
// where they are, 20,000 studs out. far: with nobody near, lines meet, fight and break by themselves, and no one wanders off. moves: orders, a falling sector, a deep strike, shells, beasts, and the
// battle map comes back. sides: heroes of both sides, truce, stun and knock, soldiers with a goal of their own.
// hero: both sides' heroes come out of the hive with their creeps, take command of a block, order it, and give it back.
// npm install --no-save luau-web@1.5.1 && node tools/test-mega-army.mjs [field|far|moves|sides|hero]
import fs from 'node:fs'
import {stand} from './battle-stand.mjs'
const main=fs.readFileSync(new URL('../src/server/Main.server.luau',import.meta.url),'utf8').replaceAll('\r','')
const troops=main.slice(main.indexOf('local function bring('),main.indexOf('local broughtTo'))
const start=`
local Bugs,Blocks,MA=req("Bugs"),req("Blocks"),req("MegaArmy") local L,M,S,BugNet=req("MegaLayout"),req("March"),req("Surfaces"),req("BugNet")
local Heroes=req("Heroes") local ALLY=req("Config").AllyFaction
Bugs.stash={pos=Vector3.new(0,0,0),radius=20,hp=1000,part=new("Part")} Bugs.home=Bugs.stash
local layout=L.new(7) local army local heroes={} local strikes={}
local function begin(truce,side) army=M.new(layout,{1,1,1},{attack={100,100,100},defend={100,100,100}}) MA.open(army,6000,7,truce) run(5) for _,b in army.blocks do b.drops=not side or b.side==side end MA.step(army,now(),strikes) end -- (all in their places at once; test-mega-road.mjs has the march there)
local function hero(side,x,z,hp) local p=new("Player",side) p.attributes.Revelation,p.attributes.Mode,p.hero=side,"Revelation",Heroes.list[1] local c,h,r=body(Vector3.new(x,S.ground(x,z)+3,z),hp or 1e6) p.Character=c p.Parent=game:GetService("Players") table.insert(players,p) local e={side=side,hum=h,root=r,hero=p.hero,p=p} table.insert(heroes,e) return e end
local function step(n) for _=1,n do run(1) MA.step(army,now(),strikes) end end
local function men(side) local n=0 for _,v in M.left(army)[side] do n+=v end return n end
local function live() local n=0 for _,b in Bugs.list do if b.live and not b.guise and not b.stats.girth then n+=1 end end return n end
local function event(e) e.t=now() return M.event(army,e) end
local x,z=L.middle(1,1)
`
const parts={
field:`
begin(true,"attack") assert(math.abs(S.ground(x,z)-6000)<200 and S.aloft,"the mega map is the ground") step(1) assert(men("attack")==300000 and men("defend")==300000,"the card's numbers: "..men("attack"))
step(14) local function regiments() local n,count=0,0 for _,r in Bugs.regiments do if r.faction==ALLY and not r.gone then n+=1 count+=r.count end end return n,count end local n,count=regiments() assert(n==30 and count==300000,"far from everyone each division is a regiment: "..n.." "..count)
local b0 for _,b in army.blocks do if b.side=="attack" and b.front==1 and b.army then b0=b break end end
local h=hero("attack",b0.x,b0.z-60) step(8) n=0 for _,k in Bugs.blocks do if k.army==b0.army and #k.members>0 then n+=1 for _,m in k.members do assert(req("Units").byName[m.stats.name],"the game's own units") end end end assert(n==50,"its fifty blocks before a hero: "..n)
assert(live()>100,"who wake: "..live()) assert(men("attack")==300000 and men("defend")==300000,"nobody lost or made")
ReplicatedStorage:FindFirstChild("BugFocus").OnServerEvent:Fire(h.p,h.root.Position) local seen,regs=0,0
for _=1,40 do run(.1) local raw=packets[h.p] and packets[h.p].BugSnapshot if raw then local p=BugNet.unpack(raw) for _,list in {p.live,p.blocks,p.moved} do for _,r in list do seen+=1 assert((r.x-h.root.Position.X)^2+(r.z-h.root.Position.Z)^2<6100^2,"in its place, not folded back: "..r.x) end end regs+=#p.regiments end end assert(seen>0,"something to draw")
heroes={} table.clear(players) step(14) assert(live()==0 and regiments()==30 and men("attack")==300000,"and back, whole: "..live().." "..#Bugs.regiments.." "..men("attack"))
return string.format("field: 600,000 soldiers are blocks and regiments of the game's own, wake before a hero and go back; a tick took %.1f ms here, at worst %.0f",spent.sum/spent.n*1000,spent.worst*1000)`,
far:`
begin(false) step(200) local a,d=men("attack"),men("defend") assert(a<290000 and d<290000 and a>90000 and d>90000,"they fight by themselves: "..a.." "..d)
for _,b in army.blocks do if not b.dead and b.army then local mx,mz=L.middle(b.front,1) assert(math.abs(b.x-mx)<L.FRONT/2 and math.abs(b.z-mz)<2500,"wandered off to "..b.x..","..b.z) end end
return string.format("far: with no hero there, %d and %d of 300,000 are left after 200 s, all in their own sectors",a,d)`,
moves:`
begin(true) step(2)
local sent=event({kind="order",id=1,order="hold",share=.25,side="attack",front=1,x=x-3000,z=z+3000}) assert(sent==3) step(1) event({kind="end",id=1})
sent=event({kind="order",id=2,order="deep",share=.1,side="attack",front=2,x=0,z=z-2500}) assert(sent==1) step(1) for _,b in army.blocks do if b.order==2 then assert((b.x-b.spot[1])^2+(b.z-b.spot[2])^2<300^2,"it drops there") end end event({kind="end",id=2})
-- a sector falls: everyone marches on, on foot, a hero near or not
local b1 for _,b in army.blocks do if b.side=="attack" and b.front==1 and b.army then b1=b break end end local h=hero("attack",b1.x,b1.z) step(6)
event({kind="push",live={2,1,1},delay=5}) local from={} for _,b in army.blocks do from[b]=b.z end step(60) local _,z2=L.middle(1,2) local on,all=0,0 for _,b in army.blocks do if b.front==1 and b.army and b.side=="attack" then all+=1 local d=from[b]-b.z assert(d<2000,"set down "..d.." on") if d>200 then on+=1 end end end
assert(on>=all-1,"marching on: "..on.." of "..all) for _,k in Bugs.blocks do if k.army==b1.army and k.hasLive then for _,m in k.members do if m.live then assert((m.x-k.cx)^2+(m.z-k.cz)^2<300^2) end end end end
for _,k in Bugs.blocks do local o=k.host if k.retinue and o and not o.gone then local ox,oz=if o.x1 then (o.x1+o.x2)/2 else o.cx,if o.x1 then (o.z1+o.z2)/2 else o.cz assert((k.cx-ox)^2+(k.cz-oz)^2<1500^2,"a miniboss left behind") end end
-- shells: soldiers and numbers, no more than they should
local far for _,b in army.blocks do if b.side=="attack" and b.front==3 and b.army then far=b break end end local before=far.men MA.blast("attack",Vector3.new(far.x,S.ground(far.x,far.z),far.z),60,1e4,6,72) step(1) assert(far.men<before and far.men>=before-90,"a shell on those far off fells "..before-far.men)
before=b1.men MA.blast("attack",h.root.Position,60,1e4,6,72) step(1) assert(b1.men<before,"and on those near")
local n=men("attack") strikes[1]={id=1,order="bomb",side="defend",x=far.x,z=far.z,t=now(),ends=now()+20} step(16) strikes[1]=nil assert(men("attack")<n-300,"so do bombs: "..n-men("attack"))
local beast for _,b in army.blocks do if b.beast and b.side=="attack" then beast=b break end end assert(beast.turtle) beast.turtle.b.hp=0 step(1) assert(beast.dead,"a beast can die")
MA.close() run(1) assert(not S.aloft and #Bugs.list==0 and #Bugs.blocks==0 and #Bugs.regiments==0 and #req("Field").armies==0 and not Bugs.spatial and not Bugs.truce and ReplicatedStorage:GetAttribute("MegaGround")==nil,"all as it was: "..#Bugs.list.." "..#Bugs.blocks)
return "moves: orders, a falling sector, a deep strike, shells and beasts; the battle map comes back"`,
sides:`
begin(false) local a,d=hero("attack",x-20,z),hero("defend",x+20,z)
local guise=Bugs.guise("Enemy",d.hum,d.root,d.hero,true) local mate=Bugs.heroes() assert(#mate==1 and mate[1].owner==a.p,"the attackers' heroes are ours, the defenders' stand on the field")
local function reach(p) local g=0 for _,b in Bugs.targets(p) do if b.guise and b.faction~=Bugs.sideOf(p) then g+=1 end end return g end
assert(reach(a.p)==1 and reach(d.p)==1,"PVP: they can strike each other") Bugs.truce=true assert(reach(a.p)==0 and reach(d.p)==0,"PVP off: they can't") Bugs.truce=false
-- a defender has live soldiers before him too
a.p.attributes.Revelation=nil a.root.Position=Vector3.new(x,-500,z) d.root.Position=Vector3.new(x,S.ground(x,z-460)+3,z-460) step(6) assert(live()>50,"no live soldiers before a defender: "..live())
a.p.attributes.Revelation="attack" a.root.Position=Vector3.new(x-20,S.ground(x-20,z)+3,z) step(1)
-- each side's soldiers go for the other's hero
local U=req("Units").byName local function squad(f,at) for i=1,12 do Bugs.spawn(f,U["Ant Warrior"] or req("Sides").byId.ant.line[1],at+Vector3.new(i-6,0,0)) end end
squad(ALLY,d.root.Position+Vector3.new(0,0,8)) squad("Enemy",a.root.Position+Vector3.new(0,0,-8))
for _=1,8 do run(1) Bugs.embody(guise) end assert(a.hum.Health<1e6 and d.hum.Health<1e6,"soldiers of each side hurt the other's hero: "..a.hum.Health.." "..d.hum.Health)
-- one with a goal of his own (Carnage's reinforcements and others): hurt, killed and thrown like any
local bake=req("CorpseBake") bake.asked=0 local row=U["Ant Warrior"] or req("Sides").byId.ant.line[1] local dummy=table.clone(row) dummy.static=true
Bugs.spawn("Dummy",dummy,Vector3.new(x+600,0,z)) assert(bake.asked==0,"a practice dummy's body is baked") Bugs.spawn("Enemy",row,Vector3.new(x+600,0,z)) assert(bake.asked==1,"a soldier's isn't")
local m=Bugs.spawn("Enemy",U["Ant Warrior"] or req("Sides").byId.ant.line[1],Vector3.new(x+300,0,z)) m.march=Vector3.new(x+300,0,z+200) local hp=m.hp
assert(Bugs.hit(m,1,99,Vector3.new(x+290,0,z),8)>0 and m.hp<hp,"he takes damage") run(1) Bugs.hit(m,1e6,99) assert(m.hp<=0,"and dies")
return "sides: both sides' heroes fight soldiers and each other, truce holds, and soldiers with a goal take damage"`}
parts.hero=`
local Wing,Config,Sides,Mass=req("Wing"),req("Config"),req("Sides"),req("Mass") local rng,rallyOf,flagOf,MegaArmy=Random.new(3),{},{},MA local Revelation,cards,Transport={},{},{}
local Warband={cap=function() return 300 end,next=function() return nil end} local function rootAndHum(p) return p.Character.PrimaryPart,p.Character:FindFirstChildOfClass("Humanoid") end Heroes=table.clone(Heroes) Heroes.active=function(p) return p.hero end
local function creepPools(h) return {all=Sides.byId[h].line} end local function deploy(p,k) cards[p]=#k.members end local function freeSlot(p) local u,s=Bugs.usedSlots(p),1 while u[s] do s+=1 end return s end
${troops}
local function mine(p) local n,x,z=0,0,0 for _,b in Bugs.list do if b.owner==p and b.hp>0 then n+=1 x+=b.x z+=b.z assert(b.faction==Bugs.sideOf(p)) end end local a=Wing.armies[p] local far=0 for _,k in a and a.blocks or {} do if not k.taken then assert(k.faction==Bugs.sideOf(p)) far=math.max(far,((k.cx-p.Character.PrimaryPart.Position.X)^2+(k.cz-p.Character.PrimaryPart.Position.Z)^2)^.5) end end return n,Wing.count(p),x/n,z/n,far end
begin(true) local a,d=hero("attack",x+7000,z+12000),hero("defend",x+7000,z-12000) Bugs.guise("Enemy",d.hum,d.root,d.hero,true)
for _,h in {a,d} do task.spawn(Revelation.troops,h.p,h.side) end step(3)
for _,h in {a,d} do local n,blocks,mx,mz,far=mine(h.p) assert(n==Wing.guard() and n+blocks==300 and cards[h.p]==n,"his creeps: "..n.." "..blocks) assert((mx-h.root.Position.X)^2+(mz-h.root.Position.Z)^2<60^2 and far<200,"round him: "..far) end
-- they come along, and after his death stand by him at the hive again, whole but no more
for _,h in {a,d} do h.root.Position+=Vector3.new(200,0,0) h.root.Position=Vector3.new(h.root.Position.X,S.ground(h.root.Position.X,h.root.Position.Z)+3,h.root.Position.Z) end step(16) for _,h in {a,d} do local _,_,mx,_,far=mine(h.p) assert(math.abs(mx-h.root.Position.X)<60 and far<220,"they follow: "..mx-h.root.Position.X.." "..far) end
local killed=0 for _,b in Bugs.list do if b.owner==a.p and killed<30 then b.hp=0 killed+=1 end end step(1) a.root.Position+=Vector3.new(0,0,-3000) task.spawn(Revelation.troops,a.p,"attack") step(3) local n,blocks,_,mz,far=mine(a.p) assert(n+blocks==300 and math.abs(mz-a.root.Position.Z)<60 and far<200,"back by his side: "..n+blocks.." "..far)
-- a block of the army's under a hero's command, of either side
for _,h in {a,d} do
 local b0 for _,b in army.blocks do if b.side==h.side and b.front==1 and b.army then b0=b break end end h.root.Position=Vector3.new(b0.x,S.ground(b0.x,b0.z)+3,b0.z) step(6)
 local was,left=b0.men,0 local k=assert(MA.take(h.side,h.root.Position,150),"no block near") local size=#k.members assert(k.faction==Bugs.sideOf(h.p) and k.army==nil) Wing.adopt(h.p,k) Wing.hold(k)
 assert(MA.take(h.side,h.root.Position,150)~=k,"taken twice") Wing.think() step(1) local card for _,c in Wing.armies[h.p].cards do if tostring(c:GetAttribute("Blocks"))==tostring(k.id) then card=c end end
 local kx,kz=k.cx,k.cz Wing.command(h.p,k.unit.id,{pos=Vector3.new(kx-90,0,kz+120),fx=0,fz=1}) step(14) assert((k.cx-kx+90)^2+(k.cz-kz-120)^2<40^2,"it goes where he says: "..k.cx-kx.." "..k.cz-kz) assert(#k.members>=size-1 and #k.members<=size,"nobody lost: "..#k.members)
 local own=Wing.count(h.p) assert(own<=300,"it doesn't count as his creeps: "..own)
 h.root.Position+=Vector3.new(0,0,if h.side=="attack" then 9000 else -9000) task.spawn(Revelation.troops,h.p,h.side) step(3) assert((k.cx-kx+90)^2+(k.cz-kz-120)^2<40^2,"it holds when he falls")
 Wing.release(h.p,MA.rejoin) Bugs.removeOwner(h.p) step(2) assert(k.army and k.army.stays and #k.members>=size-1 and not k.taken,"back in the army") local n,c=mine(h.p) assert(n==0 and c==0,"his creeps go when he leaves: "..n.." "..c)
end
return string.format("hero: 300 creeps a hero, both sides; a block taken over, ordered and given back; a tick took %.1f ms, at worst %.0f",spent.sum/spent.n*1000,spent.worst*1000)`
const only=process.argv[2]
if(only)console.log((await stand(start+parts[only],only))[0])
else{const {spawn}=await import('node:child_process'),{fileURLToPath}=await import('node:url')
 const codes=await Promise.all(Object.keys(parts).map(p=>new Promise(r=>spawn(process.execPath,[fileURLToPath(import.meta.url),p],{stdio:'inherit'}).on('exit',r))))
 process.exit(codes.some(c=>c)?1:0)}
process.exit()
