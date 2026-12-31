// Runs Carnage.luau on a flat stand-in map with fake troops: the armies' size, the waves, the flags and their outposts, the beast, the score and the win.
// npm install --no-save luau-web@1.5.1 && node tools/test-carnage.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['server/Carnage','server/Director','server/Structures','server/World','server/Nav','server/Session','server/Armory','shared/Armory','client/Armory.client','server/Clash','client/Carnage.client','shared/WarFlag','server/Abilities','client/BattleMap.client','shared/Dialogue','shared/Config'])
 await state.loadstring(read(f+'.luau'),f,true) // compiles
const config=read('shared/Config.luau'),at=config.indexOf('	Carnage = {'),car=config.slice(at,config.indexOf('\n	},\n',at)+4)
const report=await (await state.loadstring(`
local V={} V.__index=function(a,k) return V[k] end
function V.new(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__add=function(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,s) return V.new(a.X*s,a.Y*s,a.Z*s) end V.zAxis=V.new(0,0,1)
local Vector3=V
local Color3={fromRGB=function(r,g,b) return r..","..g..","..b end}
local Enum={Material={}}
local clock=0
local os={clock=function() return clock end}
local thread
local task={spawn=function(f,...) thread=coroutine.create(f) assert(coroutine.resume(thread,...)) end,wait=function(t) coroutine.yield(t or 1/60) end}
local function obj(class) local o={class=class,attrs={},kids={}}
 function o:SetAttribute(k,v) self.attrs[k]=v end function o:GetAttribute(k) return self.attrs[k] end function o:Destroy() self.gone=true end return o end
local flags={}
local Instance={new=function(c) local o=obj(c) table.insert(flags,o) return o end}
local clump={Name="Clump_huge_1",IsA=function() return true end,GetBoundingBox=function() return {Position=V.new(-480,0,-90)} end}
local ground={Position=V.new(0,0,0),Size=V.new(2048,2,2048)}
local workspace={Map={GetChildren=function() return {clump} end,FindFirstChild=function() return ground end},GetServerTimeNow=function() return clock end}
local Random={new=function() return {NextNumber=function() return math.random() end} end}
local Config={AllyFaction="Telhi",Flags={ally="blue",enemy="red"},Field={size=200,files=20,huge=2000,generalSpeed=10},Clash={},
${car}}
local CAR=Config.Carnage
local boss={boss=true,traits={line="melee"}}
local who=function(n,beasts) return {name=n,beasts=beasts,general={name="General"}} end
local Sides={ours=who("A"),theirs=who("B",{"War Boar"}),pick=function(_,pool) return pool[1] end}
local melee,ranged={traits={line="melee"}},{traits={line="ranged"}}
local Clash={roster=function() return {melee={melee},ranged={ranged},banner={per=1000,traits={line="melee"}},bosses={boss}} end}
local Bugs={blocks={},regiments={},list={},spawned=0,heroList={}}
function Bugs.newBlock(f,at,_,_) local k={faction=f,cx=at.X,cz=at.Z,tx=at.X,tz=at.Z,members={},from=at} table.insert(Bugs.blocks,k) return k end
function Bugs.spawnNumber(f,s,k) local b={faction=f,stats=s,hp=1} table.insert(k.members,b) return b end
function Bugs.spawn(f,s,at) return {faction=f,hp=s.hp,at=at} end
function Bugs.posOf(b) return b.at end
function Bugs.heroes() return Bugs.heroList end
local Field={PITCH=101,filed=0,routs=0}
function Field.army(f,g,fx,fz,plan) return {faction=f,general=g,wings=plan,routed=false} end
function Field.file(a,w,k) assert(a.wings[w]) assert(k.army==a) Field.filed+=1 end
function Field.rout(a) a.routed=true Field.routs+=1 for _,k in Bugs.blocks do if k.army==a then k.retreat=true end end end
local claims={}
local Structures={plot=function(_,at) return at.X,at.Z end,claim=function(n,at,ours) claims[n]={at=at,ours=ours} end}
local beasts={}
local WarTurtle={armyShellrazer=function(f,at,fz,goal,name) local t={b={faction=f,hp=1,x=at.X,z=at.Z},name=name} table.insert(beasts,t) return t end}
local mods={Config=Config,Sides=Sides,Surfaces={ground=function() return 0 end},Traits={mark=function(k,l) k.line=l end},Blocks={strength=function(k) return #k.members end},
 Bugs=Bugs,Clash=Clash,Field=Field,Nav={free=function(x,z) return x,z end},Structures=Structures,Turtles={edge=function(s) return s*1024 end},WarTurtle=WarTurtle}
local shared={Shared=setmetatable({},{__index=function(_,k) return k end})}
local game={GetService=function() return shared end}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local require=function(k) return assert(mods[k],k) end
local Carnage=(function()
${read('server/Carnage.luau')}
end)()
local function step(seconds) local till=clock+seconds
 while clock<till and coroutine.status(thread)~="dead" do local ok,t=coroutine.resume(thread) assert(ok,t) clock+=t or 0 end end
local won
Carnage.start(function(w) won=w end)
local m -- the match, by its folder
step(5)
local function tally(f) local n,bosses=0,0 for _,k in Bugs.blocks do if k.faction==f and not k.retreat then n+=#k.members for _,b in k.members do if b.stats==boss then bosses+=1 end end end end return n,bosses end
local n,bosses=tally("Telhi")
assert(n==30000 and tally("Enemy")==30000,"30,000 a side")
assert(bosses==15,"a miniboss to every 2,000")
assert(Field.filed==0,"they wait for the battle to start")
assert(claims["Base 1"].at.X>800 and claims["Base 1"].at.Z>800 and claims["Base 1"].ours,"our base: bottom right")
assert(claims["Base 2"].at.X< -800 and claims["Base 2"].at.Z< -800 and not claims["Base 2"].ours,"theirs: top left")
assert(Bugs.respawn.X>800 and Bugs.respawn.Z>700,"heroes come back by ours")
step(14)
assert(Field.filed>0,"and then fall in")
-- One hero alone takes the clump's flag; the outpost goes up, and it scores a point each 4 s.
for _,k in Bugs.blocks do k.cx,k.cz=5000,5000 end
Bugs.heroList={{mode="Onslaught",root={Position=V.new(-480,0,-90)}}}
step(25)
assert(claims["Point 1"] and claims["Point 1"].ours,"the flag went to the clump, and a hero took it")
local base,taken,other
for _,o in flags do if o.attrs.Ours then if o.Name=="Base" then base=o else taken=o end elseif o.attrs.Letter then other=o end end
assert(base.attrs.Hold==1 and taken.attrs.Hold==1 and other.attrs.Hold==0,"ours fly at the top, and nobody's has no flag up")
assert(Carnage.spawnPoint(base)==Bugs.respawn,"the corner is always there to pick")
assert(Carnage.spawnPoint(taken).X==-480 and taken.attrs.Letter=="A","so is a point we took")
assert(other and not Carnage.spawnPoint(other) and not Carnage.spawnPoint(nil) and not Carnage.spawnPoint("A"),"but nothing else")
Bugs.heroList={}
local text=Carnage.status("x")
step(400)
local ours=tonumber(Carnage.status("x"):match("A (%d+)"))-tonumber(text:match("A (%d+)"))
assert(math.abs(ours-100)<=2,"one flag, 400 s: 100 points, got "..ours)
assert(#beasts==0,"no beast before a wave is due")
-- The enemy, behind, is worn to 19,800: a wave of 10,000 from off the map, and a beast.
local cut=51 for _,k in Bugs.blocks do if cut>0 and k.faction=="Enemy" then table.clear(k.members) k.gone=true cut-=1 end end
assert(tally("Enemy")==19800)
local before=#Bugs.blocks
step(3)
assert(tally("Enemy")==29800 and tally("Telhi")==30000,"one wave, for them alone")
for i=before+1,#Bugs.blocks do assert(Bugs.blocks[i].from.Z< -1024,"from off the map") end
assert(#beasts==1 and beasts[1].name=="War Boar" and beasts[1].b.faction=="Enemy" and beasts[1].b.z< -1024,"the losing side's beast")
-- The side that's ahead gets a wave but no beast, and a fallen commander's army is replaced.
local dead for _,k in Bugs.blocks do if k.faction=="Telhi" then dead=k.army break end end
dead.general.hp=0
step(3)
assert(dead.routed and Field.routs==1,"a dead commander's army routs")
assert(tally("Telhi")==30000 and #beasts==1,"and the next wave makes it up")
step(5000)
assert(won==true,"first to 1,000, or more of it at 30 minutes")
assert(clock<1900,"in time: "..clock)
assert(Carnage.spawnPoint(nil)==Bugs.respawn,"once it's decided, no pick is needed")
Carnage.stop()
assert(not Carnage.running() and Bugs.respawn==nil)
return "ok"
`,'test',true))()
console.log(Array.isArray(report)?report[0]:report)
