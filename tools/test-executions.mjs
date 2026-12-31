// Executions: the real Defense.luau and Execute.luau. A worn-down or parried enemy staggers; one beside a player dies to his button, once, and heals him.
// npm install --no-save luau-web@1.5.1 && node tools/test-executions.mjs
import {createRequire} from 'node:module'
import fs from 'node:fs'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const bugs=read('server/Bugs'),cut=(a,b)=>{const i=bugs.indexOf(a),j=bugs.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return bugs.slice(i,j+b.length)}
const heroBody=read('server/HeroBody')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Defense','server/Execute','server/HeroBody','server/Main.server','client/BugAnim.client','client/BugView','client/Execution','client/HeroArm','client/Hero.client','client/ShiftLock.client','shared/Executions'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local clock,later=100,{}
local os={clock=function() return clock end}
local math=setmetatable({random=function(n) return if n then 1 else .5 end},{__index=math}) -- (no criticals)
local threads={} -- a thread waiting is resumed by pass()
local task={spawn=function(f,...) if threads.on then coroutine.wrap(f)(...) end end,wait=function(t) local co=coroutine.running() table.insert(later,{clock+t,function() local ok,e=coroutine.resume(co) if not ok then error(e) end end}) coroutine.yield() end,defer=function() end,delay=function(t,f,...) local a={...} table.insert(later,{clock+t,function() f(unpack(a)) end}) end}
local function pass(t) local till=clock+t while true do local i for k,l in later do if l[1]<=till and (not i or l[1]<later[i][1]) then i=k end end if not i then break end local l=table.remove(later,i) clock=math.max(clock,l[1]) l[2]() end clock=till end
local V={} local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__mul=function(a,b) return if type(b)=="number" then vec(a.X*b,a.Y*b,a.Z*b) else vec(a.X*b.X,a.Y*b.Y,a.Z*b.Z) end V.__index=function(s,k) if k=="Unit" then return s*(1/s.Magnitude) end return if k=="Magnitude" then math.sqrt(s.X^2+s.Y^2+s.Z^2) else nil end
local Vector3={new=vec,yAxis=vec(0,1),zAxis=vec(0,0,1)} local Vector2={new=function(x,y) return vec(x,y) end}
local typeof=function(x) return if type(x)=="table" and x.p then "Instance" else type(x) end
local function thing(t) t.p,t.a=true,{} function t:SetAttribute(k,v) self.a[k]=v end function t:GetAttribute(k) return self.a[k] end function t:Destroy() self.gone=true end return t end
local shields={} local Instance={new=function() local s=thing({}) table.insert(shields,s) return s end}
local hum=thing({Health=50,MaxHealth=100,WalkSpeed=16})
local root=thing({Position=vec(0,3,0),Size=vec(2,2,2),CFrame={UpVector=vec(0,1,0),LookVector=vec(0,0,1)},Parent=true})
local char={FindFirstChildOfClass=function() return hum end,FindFirstChild=function() return root end} hum.Parent=char
local plr=thing({Character=char,Parent=true}) plr.a.Mode="Clash"
local said={} local remotes={} local opened
local CFrame={lookAt=function(a,b) return {Position=a,LookVector=(b-a).Unit,UpVector=vec(0,1,0)} end} local TweenInfo={new=function() end}
local function remote(name) if not remotes[name] then remotes[name]={FireClient=function(_,_,m,x) table.insert(said,m) if m=="Open" then opened=x end end,FireAllClients=function(_,m) table.insert(said,m) end,OnServerEvent={Connect=function(_,f) remotes[name].hear=f end}} end return remotes[name] end
local Shared={Config={AllyFaction="Ally",AttackWindup=.2,Hero={cooldown=.6}},Rules="Rules",Executions="Executions",Units="Units"}
local service={GetPlayers=function() return {plr} end,Create=function(_,r,_,to) return {Play=function() r.CFrame,r.Position=to.CFrame,to.CFrame.Position end} end,GetPlayerFromCharacter=function() return plr end,Shared=Shared,AddItem=function() end}
local game={GetService=function() return service end} local air=false local workspace={GetServerTimeNow=function() return clock end,Raycast=function(_,p) return if air then nil else {Position=vec(p.X,0,p.Z)} end}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local mods={} local played
local function require(m) if type(m)=="table" then return m end return assert(mods[m],m) end
mods.Remote=remote local HeroBody={ROOT_Y=3,aboard=function() return false end,parry=function() end,execute=function(_,n) played=n end} mods.HeroBody=HeroBody
mods.Units={byName={["Enemy Hero"]={hero=true}}}
do local floorRays local Surfaces={pileOn=function() end} ${heroBody.slice(heroBody.indexOf('local function floorOf'),heroBody.indexOf('local filtered'))} ${heroBody.slice(heroBody.indexOf('-- Down: a hero'),heroBody.lastIndexOf('return HeroBody'))} end
mods.Rules=(function() ${read('shared/Rules')} end)()
mods.Executions={REACH=5,GAP=.2,of=function() return {"impale"} end,list={impale={beats={.3,1.4},throw=5,gore="cleave",move={back=1.8,time=2.2}}}}
mods.Armory={hero=function() return {} end}
local kills=0 mods.Progress={kill=function() kills+=1 end}
local Defense=(function() ${read('server/Defense')} end)() mods.Defense=Defense
local Rules=mods.Rules
local Bugs={sideOf=function() return "Ally" end,byId={},knock=function() end,posOf=function(b) return b.at end} mods.Bugs=Bugs
${cut('function Bugs.hit(','\nend\n')}
${cut('local function stagger(','\nend\n')} Bugs.stagger=stagger Bugs.countered=function() return false end
local asTired=function(_,h) return h end ${cut('function Bugs.hurt(','\nend\n')}
local Execute=(function() ${read('server/Execute')} end)()
local ids=0
local function bug(hp,t) ids+=1 local b={id=ids,hp=hp,live=true,x=0,z=-4,s=0,stats={hp=hp,light=0,heavy=0,mass=2},radius=1,at=vec(0,2,-4),faction="Foe"} for k,v in t or {} do b[k]=v end Bugs.byId[ids]=b return b end
local function strike(b,n) return Defense.strike(Bugs.hit,plr,b,n,0) end
local press=function(b) remotes.Execute.hear(plr,b.id) end
-- worn down
local b=bug(30) strike(b,15) assert(not b.open and b.hp==15,"half gone: on its feet")
strike(b,6) assert(b.open>clock and b.stun>=b.open and b.hp==9,"a third left: staggered") strike(b,6) assert(b.hp==9,"the same burst spares it")
pass(1) strike(b,99) assert(b.hp<=0,"hit again, it dies")
local small,big=bug(30),bug(90) strike(small,99) assert(small.hp<=0 and not small.open,"a small one dies of a big enough blow")
strike(big,200) assert(big.hp==1 and big.open,"a tough one staggers first") pass(1) strike(big,200) assert(big.hp<=0,"but once")
-- the button
local far=bug(30,{at=vec(0,2,-30)}) Defense.open(far) press(far) assert(not played,"too far")
local up=bug(30) press(up) assert(not played,"not staggered")
local mate=bug(30,{faction="Ally"}) Defense.open(mate) press(mate) assert(not played,"not ours")
Defense.open(up) press(up) assert(played=="impale" and #shields==1 and Defense.stunned(plr) and hum.WalkSpeed==0,"it plays, and he's safe and rooted")
Bugs.hit(up,99,0) assert(up.hp==30,"nobody else can take it") played=nil local other=bug(30) Defense.open(other) press(other) assert(not played,"one at a time")
local had=kills pass(1.3) assert(up.hp==30 and hum.Health==50,"not dead yet") pass(.2) assert(up.hp<=0 and up.killed and up.gore=="cleave" and up.finished and up.way.Z==-1 and kills==had+1 and hum.Health==60,"dead, counted, and he's healed a tenth")
pass(.5) assert(shields[1].gone and not Defense.stunned(plr) and hum.WalkSpeed==16,"free again")
local tough=bug(90) Defense.open(tough) press(tough) pass(2) assert(hum.Health==85,"a tough one gives a quarter") Defense.open(bug(90)) press(Bugs.byId[ids]) pass(2) assert(hum.Health==100,"never past full")
-- he dies mid-blow: it gets up
local left=bug(30) Defense.open(left) press(left) hum.Health=0 pass(2) assert(left.hp==30 and not left.spared and not left.stun and hum.Health==0,"no kill, no healing") hum.Health=50
-- a parry says it was one
remotes.Defense.hear(plr,"Block") local took,parried=Defense.absorb(hum,5,stagger) assert(took and parried,"parried")
pass(3) took,parried=Defense.absorb(hum,5,stagger) assert(took and not parried,"only blocked")
remotes.Defense.hear(plr,"Release")
-- only in a block's first 0.3 s, and a miss costs a second
local function tap() remotes.Defense.hear(plr,"Block") remotes.Defense.hear(plr,"Release") end local function parries() local _,y=Defense.absorb(hum,5,stagger) return y end
pass(3) tap() pass(.25) assert(parries(),"in time") tap() assert(parries(),"a parry costs no wait")
tap() pass(.35) assert(not parries(),"too late") pass(.9) tap() assert(not parries(),"too soon after a miss") pass(.1) tap() assert(parries(),"ready again")
-- and leaves whoever struck unable to strike for a second: a tough creep (a small one staggers)
local shots,Fx,canHit={},{},nil
${cut('local function land(','\nend\n')}
local function blow(b) land({b=b,s=b.stats,target={hum=hum,root=root,hero={lightArmor=0,heavyArmor=0,toughness=1}},dmg=5}) end
char.FindFirstChildOfClass=function(_,k) return if k=="Humanoid" then hum else nil end function hum:TakeDamage(d) self.Health-=d end
local brute=bug(90) brute.stats.range=9 brute.stats.ap=0 hum.Health=50 pass(3)
remotes.Defense.hear(plr,"Block") blow(brute) assert(brute.noMelee==clock+1 and not brute.open and hum.Health==50,"parried") remotes.Defense.hear(plr,"Release")
pass(.9) blow(brute) assert(hum.Health==50,"a blow already on its way comes to nothing") pass(.2) blow(brute) assert(hum.Health==45,"then it strikes again") hum.Health=50
-- and a hero, by turns: each parry gives the other the opening
local h2=thing({Health=50,MaxHealth=100,WalkSpeed=16}) local c2={FindFirstChildOfClass=function() return h2 end,FindFirstChild=function() return root end} h2.Parent=c2 local r2={Parent=c2}
root.Parent=char pass(3)
local function duel(c,vic,from) plr.Character=c remotes.Defense.hear(plr,"Block") remotes.Defense.hear(plr,"Release") said={} local g={hp=30,worn=true,stats={hp=30,light=0,heavy=0},guise={hum=vic,hero={lightArmor=0,heavyArmor=0,toughness=1}}} assert(Defense.blow(from,Defense.strike(Bugs.hit,plr,g,5,0))==0) return table.find(said,"PARRIED") end
assert(duel(char,hum,r2) and Defense.disarmed(h2) and not Defense.disarmed(hum),"he's parried") pass(.5) assert(duel(c2,h2,root) and Defense.disarmed(hum),"disarmed, he still parries the counter") pass(.6) assert(not Defense.disarmed(h2) and Defense.disarmed(hum),"now it's his turn") pass(.5) assert(not Defense.disarmed(hum),"a second, no more")
plr.Character=char root.Parent=true hum.Health=100
-- heroes: at 0 health one goes down, and is finished by hand
threads.on=true
local function hero(hp,at) local r=thing({Position=at,Size=vec(2,2,2),CFrame={LookVector=vec(0,0,1),UpVector=vec(0,1,0)},Parent=true}) local h=thing({Health=hp,MaxHealth=100,WalkSpeed=16})
 local c=thing({PrimaryPart=r}) h.Parent=c function c:FindFirstChildOfClass(k) return if k=="Humanoid" then h else nil end function h:TakeDamage(d) self.Health-=d end return h,c,r end
local sided="Foe" Bugs.sideOf=function(o) return if o==plr then "Ally" else sided end
local up,at=vec(0,3,0),vec(0,3,-5) char.PrimaryPart,root.Position=root,up hum.Health=50 char.FindFirstChildOfClass=function(_,k) return if k=="Humanoid" then hum else nil end
Bugs.combatPaused=false pass(5)
local function foe(p) local h,c,r=hero(30,p or at) local g={hp=30,faction="Foe",stats=mods.Units.byName["Enemy Hero"],guise={hum=h,root=r}} Bugs.targets=function() return {g} end return h,c,r,g end
local h,c,r,g=foe() h.a.Flying=true air=true had=kills
assert(HeroBody.hurt(h,10)==10 and h.Health==20 and not HeroBody.out(h),"hurt") assert(HeroBody.hurt(h,99)==99 and h.Health==1 and h.a.Downed=="Falling" and not h.a.Flying and h.WalkSpeed==0,"0 health: he falls out of the sky")
Defense.mark(plr,g,99) assert(kills==had,"not dead yet") pass(1) remotes.Execute.hear(plr,c) assert(h.a.Downed=="Falling" and not opened,"not while he falls")
air=false pass(.2) assert(h.a.Downed=="Open" and r.Anchored and opened==c,"landed: his enemies are told") assert(HeroBody.hurt(h,99)==0 and h.Health==1,"nothing else hurts him")
assert(HeroBody.pounce(h) and h.Health==1,"creeps wait their turn") played=nil remotes.Execute.hear(plr,c) assert(played=="impale" and h.a.Downed=="impale","executed")
pass(1.3) assert(h.Health==1) pass(.2) assert(h.Health==0 and kills==had+1 and hum.Health==75,"dead, counted once, and his killer healed a quarter") pass(9) assert(kills==had+1 and h.a.Downed=="impale")
h,c,r,g=foe() HeroBody.hurt(h,99) Defense.mark(plr,g,99) pass(.2) pass(5.8) assert(h.Health==1) pass(.3) assert(h.Health==0 and h.a.Downed=="Dead" and kills==had+2,"nobody came: he bleeds out, the kill his who brought him down")
h=foe() HeroBody.hurt(h,99) pass(2.3) assert(HeroBody.pounce(h) and h.Health==0,"a creep finishes him") pass(9)
h,c=foe() Bugs.targets=function() return {} end HeroBody.hurt(h,99) pass(.2) played=nil remotes.Execute.hear(plr,c) assert(not played,"not a friend") pass(9)
h,c=foe(vec(0,3,-30)) HeroBody.hurt(h,99) pass(.2) remotes.Execute.hear(plr,c) assert(not played,"too far") pass(9)
-- an AI hero does it to a player's
local bot,botChar,botRoot=hero(40,vec(0,3,-6)) hum.a.Downed=nil assert(not Execute.hero({},botChar,{},hum),"he's on his feet")
char.p=nil HeroBody.hurt(hum,999) pass(.2) assert(Defense.stunned(plr) and Execute.hero({},botChar,{},hum) and math.abs(botRoot.Position.Z+2.2)<1e-6,"it steps up to him") assert(not Execute.hero({},botChar,{},hum),"only one of them")
pass(2) assert(hum.Health==0 and bot.Health==65,"and finishes him")
return "Passed: a hero at 0 health falls, lies open, and dies to an execution, a creep or time; worn-down and parried enemies stagger; a parried hero or tough creep can't strike for a second; the button kills one, once, and heals"
`,'executions',true)())
state.destroy()
