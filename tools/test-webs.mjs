// The Conclave's webs: a web sniper's shot holds whoever it hits, but not for good; a webber's web on the ground slows enemies in it; a machinegunner's
// loader keeps by him and goes with him. The real code out of Bugs.luau, on a clock of its own.
// npm install --no-save luau-web@1.5.1 && node tools/test-webs.mjs
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import fs from 'node:fs'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Fx','client/FxView.client','shared/Units','shared/Gear','shared/Sides'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local clock=100
local os={clock=function() return clock end}
local V={} V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end end
V.__sub=function(a,b) return setmetatable({X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z},V) end
local Vector3={new=function(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end}
local Web,ALLY,CLEAR,HIT,F={STUN=2.5},"Telhi",3,8,{files=5,spacing=3}
local SHAKE_SHELL,CRATER_SHELL,DODGE,DIRT=5,8,.5,1
local hits,Bugs,nets={},{HIGH=5000,list={},blocks={},regimentRows=function() end,counters={},openBattle=true},0
local function cellKey(x,z) return x*4096+z end
local Fx={net=function() nets+=1 end,puff=function() end}
local Defense={strike=function(hit,_,o,d) hit(o,d) end,bullet=function() return 1 end,absorb=function() return false end}
local Rules={stagger=function() return 0 end,damage=function(d) return d end}
local people={} function Bugs.heroes() return people end
function Bugs.hit(o,d) o.hp-=d end
function Bugs.aimOf(o) return Vector3.new(o.px,2,o.pz) end
function Bugs.posOf(o) return Vector3.new(o.px,0,o.pz) end
local HeroBody={out=function(h) return h.Health<=0 end,hurt=function(h,d) h:TakeDamage(d) return d end}
${cut(bugs,'local SNARED','\n')}
${cut(bugs,'local function stagger(hum','\nBugs.stagger').replace(/task\.delay\([\s\S]*?\n\tend\)/,'')}
${cut(bugs,'local unstuck =','-- A lobbed shell is on its way')}
local function bug(id,x,faction) local o={id=id,hp=100,live=true,px=x,pz=0,x=x,z=0,s=0,radius=1,faction=faction or "Telhi",stats={traits={},mass=2}}
 table.insert(Bugs.list,o) local c=cellKey(x//HIT,0) hits[c]=hits[c] or {} table.insert(hits[c],o) return o end
local function hero(x) local h={Health=100,WalkSpeed=16,a={BaseWalk=16}} function h:GetAttribute(n) return self.a[n] end function h:SetAttribute(n,v) self.a[n]=v end function h:TakeDamage(d) self.Health-=d end
 local root={Position=Vector3.new(x,3,0),Size=Vector3.new(2,2,1)} h.Parent={PrimaryPart=root} root.Parent=h.Parent local p={hum=h,root=root,hit=1,hero={toughness=1,mass=3}} table.insert(people,p) return p end
local from=Vector3.new(0,2,90)
-- stuck
local shot={damage=4,ap=4,shell=1.5,stick=true}
local a=bug(1,40) local function hit() impact(shot,"Enemy",from,Bugs.aimOf(a),a,true,true) end
hit() assert(a.stun==clock+2.5 and a.hp==96 and nets==1,"webbed to the spot")
clock+=1 hit() assert(a.stun==clock+1.5 and nets==1,"the next one only hurts") clock+=4 hit() assert(a.stun<clock,"and he has time to get away")
clock+=3 hit() assert(a.stun==clock+2.5,"then he can be caught again")
local d=bug(2,60) d.stats.static=true impact(shot,"Enemy",from,Bugs.aimOf(d),d,true,true) assert(not d.stun,"not a dummy")
local h=hero(200) impact(shot,"Enemy",from,h.root.Position,h,false,true) assert(h.hum.WalkSpeed==0 and h.hum.a.StunUntil==clock+2.5,"a hero too")
-- slowed
local ball={damage=5,ap=3,shell=4,splash=7,lob=true,snare=8} table.clear(Bugs.list) table.clear(hits) table.clear(people)
local foe,friend,far,flyer=bug(3,3),bug(4,-3,"Enemy"),bug(5,20),bug(6,2) flyer.hover=12
local block,distant={cx=4,cz=0,faction="Telhi",members={}},{cx=90,cz=0,faction="Telhi",members={}} Bugs.blocks={block,distant}
h=hero(1) impact(ball,"Enemy",from,Vector3.new(0,.3,0)) Bugs.snag(clock)
assert(foe.snared>clock and not friend.snared and not far.snared and not flyer.snared,"enemies on the ground in it")
assert(block.snared>clock and not distant.snared,"a block whose front is in it")
assert(math.abs(h.hum.WalkSpeed-16*SNARED)<1e-9,"a hero")
h.hum.a.StunUntil=clock+.05 h.hum.WalkSpeed=0 Bugs.snag(clock) assert(h.hum.WalkSpeed==0,"who stays stuck if he's stuck") clock+=.1 Bugs.snag(clock) assert(h.hum.WalkSpeed>0)
h.root.Position=Vector3.new(30,3,0) clock+=.5 Bugs.snag(clock) assert(h.hum.WalkSpeed==16,"and is himself again outside") assert(foe.snared>clock)
clock+=8 Bugs.snag(clock) assert(foe.snared<clock and #snares==0,"it's gone in the end")
table.clear(people) h=hero(1) impact(ball,ALLY,from,Vector3.new(0,.3,0)) clock+=.1 Bugs.snag(clock) assert(h.hum.WalkSpeed==16 and friend.snared>clock and not (foe.snared>clock),"our own webs are the enemy's trouble")
-- the machinegun team
local Units,Nav,DragonflyCrew={byName={["Spider Loader"]={}}},{},{}
function Bugs.spawn(f,s,p) return {faction=f,stats=s,hp=30,live=true,id=9,radius=1,x=p.X,z=p.Z} end
${cut(bugs,'function Bugs.accompany(b)','-- A bug\'s shot at what')}
local g={hp=45,live=true,radius=1,x=0,z=0,faction="Enemy",stats={with="Spider Loader"}}
Bugs.accompany(g) local l=g.ship assert(l.lead==g) Bugs.follow(l) assert((l.leadGoal.X^2+l.leadGoal.Z^2)^.5<=3.01,"at his side")
g.live=false Bugs.follow(l) assert(l.hp==0,"back to numbers with him") g.live=true Bugs.accompany(g) assert(g.ship~=l and g.ship.hp==30,"and back as he was") l=g.ship
g.hp=0 Bugs.follow(l) assert(l.hp>0 and not l.lead,"he fights on without him")
-- a miniboss's flagbearers
Units.byName.Flag={}
local boss={hp=900,live=true,radius=3,x=10,z=0,faction="Enemy",stats={flank="Flag"}} Bugs.accompany(boss)
local a,b=boss.flank[1],boss.flank[2] assert(#boss.flank==2 and not boss.ship) Bugs.follow(a) Bugs.follow(b)
assert(a.leadGoal.X==5 and b.leadGoal.X==15,"one at each side")
Bugs.accompany(boss) assert(boss.flank[1]==a and boss.flank[2]==b,"never more than two")
a.hp=0 a.killed=true b.hp=12 boss.live=false Bugs.follow(b) assert(b.hp==0 and not b.killed,"back to numbers with him")
boss.live=true Bugs.accompany(boss) assert(boss.flank[1]==a and boss.flank[2]~=b and boss.flank[2].hp==12,"back as he was, the dead one gone for good")
b=boss.flank[2] boss.hp=0 boss.killed=true Bugs.follow(b) assert(b.hp==0 and b.killed,"their flags fall with him")
return "Passed: webs hold, but not for good; webs on the ground slow; the loader keeps by his gunner"
`,'webs',true)())
state.destroy()
