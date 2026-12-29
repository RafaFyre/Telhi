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
local Nav={blocked=function() return wall end,free=function(x,z) return x,z end}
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
Bugs.follow(d) assert(d.high==0 and d.leadGoal==nil and d.attacks==0,"down it comes")
wall=true Bugs.follow(d) assert(not d.high and d.leadGoal.X<0,"but not onto a roof or a wall, and it waits on the far side of the Gunship") wall=false
local before=#all for _=1,30 do d.hover=math.max(0,d.hover-2.4) Bugs.follow(d) clock+=.1 gun.lastAttack=clock end
assert(#all==before+4 and d.attacks==1,"four troops, once: "..#all-before)
for i=before+1,#all do assert(all[i].lead==gun and all[i].faction=="us") Bugs.follow(all[i]) assert(all[i].leadGoal,"who fight on by the Gunship") end
assert(not d.high and d.leadGoal,"and up again")
-- kept as numbers and back: the same Dropship, as hurt and as empty
d.hp=100 gun.live=false Bugs.follow(d) assert(d.hp==0 and not d.killed,"it goes with its Gunship, not killed")
gun.live=true Bugs.accompany(gun) assert(gun.ship~=d and gun.ship.hp==100 and gun.ship.attacks==1,"and comes back the same")
d=gun.ship d.killed=true d.hp=0 Bugs.accompany(gun) assert(gun.ship==d,"shot down, it's gone for good")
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
b.stats.flight="dives" assert(Dogfight.bears(b,b.stats,3,-4) and not Dogfight.bears(b,b.stats,0,-30),"and bombs fall on what's under him")
-- the step's own lines: only a dart moves a flyer aside
local function goalOf(b,now,wings) local goal,over="orders",true
 ${cut(bugs,'		local d = b.dodge\n','		local high = b.high')} return goal,dart end
b.s=0 b.dodge={x=9,z=0,up=3,from=100,till=101,air=true} local g,dart=goalOf(b,100.5,20) assert(g.X==9 and dart,"it darts") g,dart=goalOf(b,102,20) assert(g=="orders" and not dart,"and is back")
b.dodge={x=9,z=0,from=100,till=101} assert(goalOf(b,100.5,20)=="orders","shells on the ground it ignores")
return "Passed: the Dropship comes, unloads and goes with its Gunship; it dodges; six bombs to both sides; each gun fires where it bears"
`,'dragonflies',true)())
state.destroy()
