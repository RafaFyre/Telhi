// Executions: the real Defense.luau and Execute.luau. A worn-down or parried enemy staggers; one beside a player dies to his button, once, and heals him.
// npm install --no-save luau-web@1.5.1 && node tools/test-executions.mjs
import {createRequire} from 'node:module'
import fs from 'node:fs'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const bugs=read('server/Bugs'),cut=(a,b)=>{const i=bugs.indexOf(a),j=bugs.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return bugs.slice(i,j+b.length)}
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Defense','server/Execute','server/HeroBody','server/Main.server','client/BugAnim.client','client/BugView','client/Execution','client/HeroArm','client/Hero.client','client/ShiftLock.client','shared/Executions'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local clock,later=100,{}
local os={clock=function() return clock end}
local math=setmetatable({random=function(n) return if n then 1 else .5 end},{__index=math}) -- (no criticals)
local task={spawn=function() end,defer=function() end,delay=function(t,f) table.insert(later,{clock+t,f}) end}
local function pass(t) local till=clock+t while true do local i for k,l in later do if l[1]<=till and (not i or l[1]<later[i][1]) then i=k end end if not i then break end local l=table.remove(later,i) clock=math.max(clock,l[1]) l[2]() end clock=till end
local V={} local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__index=function(s,k) return if k=="Magnitude" then math.sqrt(s.X^2+s.Y^2+s.Z^2) else nil end
local Vector3={new=vec,yAxis=vec(0,1),zAxis=vec(0,0,1)} local Vector2={new=function(x,y) return vec(x,y) end}
local typeof=function(x) return if type(x)=="table" and x.p then "Instance" else type(x) end
local function thing(t) t.p,t.a=true,{} function t:SetAttribute(k,v) self.a[k]=v end function t:GetAttribute(k) return self.a[k] end function t:Destroy() self.gone=true end return t end
local shields={} local Instance={new=function() local s=thing({}) table.insert(shields,s) return s end}
local hum=thing({Health=50,MaxHealth=100,WalkSpeed=16})
local root=thing({Position=vec(0,3,0),Size=vec(2,2,2),CFrame={UpVector=vec(0,1,0)},Parent=true})
local char={FindFirstChildOfClass=function() return hum end,FindFirstChild=function() return root end} hum.Parent=char
local plr=thing({Character=char,Parent=true}) plr.a.Mode="Clash"
local said={} local remotes={}
local function remote(name) if not remotes[name] then remotes[name]={FireClient=function(_,_,m) table.insert(said,m) end,FireAllClients=function(_,m) table.insert(said,m) end,OnServerEvent={Connect=function(_,f) remotes[name].hear=f end}} end return remotes[name] end
local Shared={Config={AllyFaction="Ally",AttackWindup=.2,Hero={cooldown=.6}},Rules="Rules",Executions="Executions"}
local service={GetPlayerFromCharacter=function() return plr end,Shared=Shared,AddItem=function() end}
local game={GetService=function() return service end} local workspace={}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local mods={} local played
local function require(m) if type(m)=="table" then return m end return assert(mods[m],m) end
mods.Remote=remote mods.HeroBody={parry=function() end,execute=function(_,n) played=n end}
mods.Rules=(function() ${read('shared/Rules')} end)()
mods.Executions={REACH=5,of=function() return {"impale"} end,list={impale={beats={.3,1.4},throw=5,move={back=1.8,time=2.2}}}}
mods.Armory={hero=function() return {} end}
local kills=0 mods.Progress={kill=function() kills+=1 end}
local Defense=(function() ${read('server/Defense')} end)() mods.Defense=Defense
local Rules=mods.Rules
local Bugs={byId={},knock=function() end,posOf=function(b) return b.at end} mods.Bugs=Bugs
${cut('function Bugs.hit(','\nend\n')}
${cut('local function stagger(','\nend\n')} Bugs.stagger=stagger
;(function() ${read('server/Execute')} end)()
local ids=0
local function bug(hp,t) ids+=1 local b={id=ids,hp=hp,live=true,stats={hp=hp,light=0,heavy=0,mass=2},radius=1,at=vec(0,2,-4),faction="Foe"} for k,v in t or {} do b[k]=v end Bugs.byId[ids]=b return b end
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
local had=kills pass(1.3) assert(up.hp==30 and hum.Health==50,"not dead yet") pass(.2) assert(up.hp<=0 and up.killed and kills==had+1 and hum.Health==60,"dead, counted, and he's healed a tenth")
pass(.5) assert(shields[1].gone and not Defense.stunned(plr) and hum.WalkSpeed==16,"free again")
local tough=bug(90) Defense.open(tough) press(tough) pass(2) assert(hum.Health==85,"a tough one gives a quarter") Defense.open(bug(90)) press(Bugs.byId[ids]) pass(2) assert(hum.Health==100,"never past full")
-- he dies mid-blow: it gets up
local left=bug(30) Defense.open(left) press(left) hum.Health=0 pass(2) assert(left.hp==30 and not left.spared and not left.stun and hum.Health==0,"no kill, no healing") hum.Health=50
-- a parry says it was one
remotes.Defense.hear(plr,"Block") local took,parried=Defense.absorb(hum,5,stagger) assert(took and parried,"parried")
pass(3) took,parried=Defense.absorb(hum,5,stagger) assert(took and not parried,"only blocked")
return "Passed: worn-down and parried enemies stagger; the button kills one, once, and heals"
`,'executions',true)())
state.destroy()
