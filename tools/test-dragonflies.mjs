// The four dragonflies on the server, from the real code: how they fly (Dogfight.luau, with its own checks), the Gunship's dodge, its Dropship coming, following,
// setting its troops down and going, the Dive Bomber's bombs to both sides, and the rear gun and the main one each firing where they bear.
// npm install --no-save luau-web@1.5.1 && node tools/test-dragonflies.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Dogfight','server/Fx','server/Main.server','client/BugView','client/BugAnim.client','client/FxView.client','shared/Units','shared/Sides','shared/Dragonfly','shared/DragonflyCrew'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local clock=100
local os={clock=function() return clock end}
local later={} local task={delay=function(t,f) table.insert(later,{clock+t,f}) end}
local V={} V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end end
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__mul=function(a,n) return vec(a.X*n,a.Y*n,a.Z*n) end
local Vector3={new=vec,zero=vec(0,0,0)}
local CLEAR=3
local wall=false
local Nav={blocked=function() return wall end,free=function(x,z) return x,z end,clear=function() return not wall end}
local function xyzOf(o) return o.x,o.hover or 0,o.z end
local ship={name="Dragonfly Dropship",model="Dragonfly Dropship",hp=380,riders={"Pilot","A","B","C","D"}}
local Units={byName={["Dragonfly Dropship"]=ship}} for _,n in {"A","B","C","D"} do Units.byName[n]={name=n,hp=30} end
local DragonflyCrew={of={["Dragonfly Dropship"]={seats={{seat=1},{at=vec(2,0,-1)},{at=vec(2,0,1)},{at=vec(-2,0,-1)},{at=vec(-2,0,1)}}}}}
local Dogfight=(function() ${read('server/Dogfight')} end)()
local all,shots,Bugs={},{},{}
function Bugs.spawn(faction,stats,p) local b={id=#all+1,faction=faction,stats=stats,hp=stats.hp,x=p.X,z=p.Z,live=true,attacks=0,lastAttack=0} table.insert(all,b) return b end
function Bugs.aimOf(b) return vec(b.x,b.hover or 0,b.z) end
function Bugs.shoot(s,faction,from,aim,target,isBug,by) table.insert(shots,{s=s,from=from,aim=aim,by=by,at=clock}) end
${cut(bugs,"-- A shot is on its way to a flyer that dodges","-- The band 2 budget")}
-- the Gunship comes with one Dropship
local gun=Bugs.spawn("us",{name="Dragonfly Gunship",hp=340,with="Dragonfly Dropship",dodges=3},vec(0,0,0)) gun.hover=12
Bugs.accompany(gun) local d=gun.ship assert(d.stats==ship and d.lead==gun and d.hover==12 and d.faction=="us","its Dropship comes with it")
Bugs.follow(d) assert(d.leadGoal and not d.high and d.attacks==0,"and keeps by it, troops aboard")
-- it fights: the Dropship keeps on the far side, comes down, lets four off, and goes up again
gun.near={x=30,z=0,hover=0} gun.lastAttack=clock d.x=-10
wall=true Bugs.follow(d) assert(d.high==Dogfight.LOW and d.leadGoal.X<0,"with no open ground ahead it circles on, on its own side of the enemy") wall=false
d.hx,d.hz=1,0 Bugs.follow(d) assert(d.high==Dogfight.LOW,"nor does it land toward the enemy") d.hover=120 d.hx=-1 Bugs.follow(d) assert(d.high==Dogfight.LOW,"nor from high up") d.hover=12
Bugs.follow(d) assert(d.high==0 and d.leadGoal==nil and d.attacks==0,"down it comes")
local before=#all for _=1,30 do d.hover=math.max(0,d.hover-.8) Bugs.follow(d) clock+=.1 gun.lastAttack=clock end
assert(#all==before+4 and d.attacks==1,"four troops, once: "..#all-before)
for i=before+1,#all do assert(all[i].lead==gun and all[i].faction=="us") Bugs.follow(all[i]) assert(all[i].leadGoal,"who fight on by the Gunship") end
assert(not d.high and d.leadGoal,"and up again")
-- kept as numbers and back: the same Dropship, as hurt and as empty
d.hp=100 gun.live=false Bugs.follow(d) assert(d.hp==0 and not d.killed,"it goes with its Gunship, not killed")
gun.live=true Bugs.accompany(gun) assert(gun.ship~=d and gun.ship.hp==100 and gun.ship.attacks==1,"and comes back the same")
d=gun.ship d.killed=true d.hp=0 Bugs.accompany(gun) assert(gun.ship==d,"shot down, it's gone for good")
-- nowhere to land: in the end it comes down anyway, but lets nobody off on a wall
do local g=Bugs.spawn("us",gun.stats,vec(0,0,0)) Bugs.accompany(g) local e=g.ship e.hover=0 g.near={x=30,z=0,hover=0} wall=true
 for _=1,120 do g.lastAttack=clock Bugs.follow(e) clock+=.1 end assert(e.high==0 and e.attacks==0,"it lost patience") wall=false Bugs.follow(e) assert(e.attacks==1,"and unloads once it's over open ground") end
-- the Gunship falls: its Dropship flies home
local g2=Bugs.spawn("us",gun.stats,vec(5,0,5)) Bugs.accompany(g2) Bugs.follow(g2.ship) g2.ship.x=60 g2.hp=0 Bugs.follow(g2.ship) assert(g2.ship.retreat.X==5 and g2.ship.lead==nil,"home")
-- dodging: aside or up, out of the shot's way, once in a while, and only in the air
local gone,up=0,0
for i=1,40 do gun.dodgeAt=nil Bugs.sidestep(gun,vec(gun.x,0,gun.z-40),vec(gun.x,12,gun.z)) local o=gun.dodge
 assert(o.air and math.abs(o.z-gun.z)<1e-6,"across the shot, not along it") local off=math.sqrt((o.x-gun.x)^2+o.up^2) assert(off>5.9 and off<9.1,"far enough: "..off) gone=math.max(gone,o.x-gun.x) up=math.max(up,o.up) end
assert(gone>7 and up>4,"every way")
local o=gun.dodge Bugs.sidestep(gun,vec(0,0,-40),vec(0,12,0)) assert(gun.dodge==o,"not again at once")
gun.dodgeAt,gun.dodge,gun.hover=nil,nil,0 Bugs.sidestep(gun,vec(0,0,-40),vec(0,12,0)) assert(not gun.dodge,"nor on the ground")
-- the bombs: three to each side, in a row along his way
local b=Bugs.spawn("us",{name="b",hp=1,racks=6,shellSpeed=40,drop=true,lob=true},vec(0,0,0)) b.hx,b.hz,b.hover=0,-1,9
shots={} Bugs.fire(b,{pos=vec(0,0,-5)},false) for _,l in later do l[2]() end
assert(#shots==6,"six bombs") local right,left=0,0 for _,s in shots do assert(math.sign(s.from.X)==math.sign(s.aim.X) and math.abs(s.from.X)>1.5,"off the racks") if s.aim.X>0 then right+=1 else left+=1 end end assert(right==3 and left==3,"to both sides")
assert(shots[1].aim.Z>shots[6].aim.Z,"the first falls first")
-- which gun bears
b.stats.flight="runs" assert(Dogfight.bears(b,b.stats,0,-30) and not Dogfight.bears(b,b.stats,0,30) and not Dogfight.bears(b,b.stats,20,-20),"the harness guns shoot ahead")
assert(Dogfight.behind(b,5,30) and not Dogfight.behind(b,0,-30),"the rear gun behind")
b.stats.flight="orbit" assert(Dogfight.bears(b,b.stats,-30,0) and not Dogfight.bears(b,b.stats,30,0) and not Dogfight.bears(b,b.stats,0,-30),"the minigun on his left")
b.stats.flight="dives" assert(Dogfight.bears(b,b.stats,3,-4) and not Dogfight.bears(b,b.stats,0,-30),"and bombs fall on what's under him")
-- the step's own lines: only a dart moves a flyer aside
local function goalOf(b,now,wings) local goal,over="orders",true
 ${cut(bugs,'		local d = b.dodge\n','		local high = b.high')} return goal,dart end
b.s=0 b.dodge={x=9,z=0,up=3,from=100,till=101,air=true} local g,dart=goalOf(b,100.5,20) assert(g.X==9 and dart,"it darts") g,dart=goalOf(b,102,20) assert(g=="orders" and not dart,"and is back")
b.dodge={x=9,z=0,from=100,till=101} assert(goalOf(b,100.5,20)=="orders","shells on the ground it ignores")
-- the step's own flying, tick by tick: only ever forward, turning no faster than it can
do
 local CLIMB,DIVE,LOOK,DART,BREAK=24,8,8,2.5,3 local stepCount=0
 local Traits={drift=function() return 0,0,0 end,LOW=1.5} local F={size=200} local Surfaces={ground=function() return 0 end} local function topAt() return 0 end
 ${cut(bugs,'local function flyAt(','-- Hitbox: never step inside')}
 function Bugs.posOf(o) return vec(o.x,0,o.z) end function Bugs.aloft(o) return (o.hover or 0)>=CLEAR end
 local function tick(b,best,goal,turn)
  local s,k,now,dt,over,bestIsBug,wings,px,py,pz=b.stats,nil,clock,.1,false,best~=nil,120,b.x,b.hover,b.z b.phase=0 stepCount+=1
  local bx,bz=if best then best.x-b.x else 0,if best then best.z-b.z else 0
  ${cut(bugs,'		local d = b.dodge\n','		local shut = ')}
  clock+=dt if not goal then return throttle,true end
  local x,z=goal.X-b.x,goal.Z-b.z local d=math.sqrt(x*x+z*z) assert(d>30,"it never stops in the air") x/=d z/=d
  assert(not b.wx or x*b.wx+z*b.wz>=math.cos(turn*.1)-1e-6,"nor turns on the spot") b.wx,b.wz=x,z
  local pace=s.speed*(if dart then DART else 1)*throttle*dt b.x+=x*pace b.z+=z*pace return throttle,false
 end
 -- a Dropship's whole trip
 clock=1000 local gs={name="Dragonfly Gunship",hp=340,with="Dragonfly Dropship",dodges=3,flight="orbit",range=480,speed=66,traits={fly=120,soars=true}}
 ship.flight,ship.range,ship.speed,ship.traits="hauls",0,66,{fly=120,soars=true}
 local g=Bugs.spawn("us",gs,vec(0,0,0)) g.hover=120 Bugs.accompany(g) local e=g.ship local foe={x=60,z=0,hp=9,hover=0,stats={traits={}}}
 local down,took,ran=0,nil,0
 for i=1,900 do
  g.near=foe g.lastAttack=clock tick(g,foe,nil,1.4) Bugs.follow(e)
  local x,z=e.x,e.z local _,still=tick(e,nil,e.leadGoal,1.4) clock-=.1 -- (both in one tick)
  if e.high==0 and not still then ran+=math.sqrt((e.x-x)^2+(e.z-z)^2) end
  if still then down+=1 took=i end
 end
 assert(e.attacks==1 and down>=14 and down<=17 and took<400,"it lands once, for its second and a half: "..down) assert(ran>12 and ran<45,"down along the ground: "..ran)
 assert(e.hover>119 and e.x<foe.x,"and up again") local off=math.sqrt((g.x-60)^2+g.z^2) assert(off>75 and off<115,"while the Gunship circles: "..off)
 -- a dodge is a hard turn, and told to hold, it circles there
 Bugs.sidestep(g,vec(60,0,0),vec(g.x,12,g.z)) g.s=0 assert(g.dodge) for _=1,8 do tick(g,foe,nil,1.4*BREAK) end assert(not g.dodge)
 g.hold=true for _=1,300 do tick(g,foe,vec(-50,0,0),1.4) end off=math.sqrt((g.x+50)^2+g.z^2) assert(off>40 and off<110,"it holds round its spot: "..off)
 -- each kind gets its weapon on a soldier on the ground, again and again, and flies high in between
 for flight,c in {dives={90,18,2},runs={138,500,2.4}} do
  local p=Bugs.spawn("us",{name=flight,hp=1,flight=flight,range=c[2],speed=c[1],traits={fly=120,soars=true}},vec(-300,0,40)) p.hover=120
  local passes,was,top=0,false,0
  for _=1,900 do tick(p,foe,nil,c[3]) local x,z=foe.x-p.x,foe.z-p.z
   local on=math.sqrt(x*x+z*z+p.hover^2)<=c[2] and Dogfight.bears(p,p.stats,x,z) passes+=if on and not was then 1 else 0 was=on top=math.max(top,p.hover) end
  assert(passes>=6 and top>150,flight..": "..passes.." passes in 90 seconds, up to "..top)
 end
 -- off a turtle's ramp: straight to where its troop gathers, near enough to count as there (Turtles.tick)
 do local p=Bugs.spawn("us",{name="t",hp=1,flight="runs",range=500,speed=138,traits={fly=120,soars=true}},vec(0,0,0)) p.hover,p.running=18,true
  local there=false for _=1,60 do tick(p,nil,vec(30,0,-400),2.4) assert(math.abs(p.x*400+p.z*30)<400,"straight") if (p.x-30)^2+(p.z+400)^2<8100 then there=true break end end
  assert(there and p.hover>110,"there, and up") end
 -- and on its way home it passes near enough to go
 g.hold,g.retreat=nil,vec(200,0,100) local near=false for _=1,300 do tick(g,nil,g.retreat,1.4) near=near or (g.x-200)^2+(g.z-100)^2<8100 end assert(near,"home")
end
do -- a block goes by its first member's numbers, so that's never a dragonfly
 local plane,a,c={rank=1,stats={flight="runs"}},{rank=2,stats={}},{rank=3,stats={}} local live={plane,a,c}
 ${cut(bugs,"			if #live > 1 and live[1].stats.flight","			if bearer then")}
 assert(live[1]==a and live[2]==plane and a.rank==1 and plane.rank==2 and live[3]==c)
end
return "Passed: they fly on and round like planes; the Dropship comes, unloads and goes with its Gunship; it dodges; six bombs to both sides; each gun fires where it bears"
`,'dragonflies',true)())
state.destroy()
