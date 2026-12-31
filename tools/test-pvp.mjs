// PVP's AI heroes: the real guise code (Bugs.luau), the other team's bodies and bugs kept in step (AiHeroes.luau), and a Revelation's teams (Rivals.luau).
// npm install --no-save luau-web@1.5.1 && node tools/test-pvp.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const film=fs.readFileSync(new URL('film-hero.mjs',import.meta.url),'utf8').replaceAll('\r',''),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const state=await LuauState.createAsync()
for(const f of ['server/AiHeroes','server/Rivals','server/Main.server','server/Abilities','client/Menu.client','client/BattleMap.client'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local typeof=function(v) return if type(v)=="table" and v.player then "Instance" else type(v) end
local Vector3,CFrame,Vector2
${stand}
local clock=100 local os={clock=function() return clock end}
local ALLY,HERO_FEET="Telhi",3
local function body(at,hp)
 local h={Health=hp,a={},goes={}} local root={Position=at,Size=Vector3.new(4,4,2),CFrame=CFrame.new(at),SetNetworkOwner=function() end}
 local char={a={},PrimaryPart=root} root.Parent=char
 function h:TakeDamage(d) self.Health=math.max(0,self.Health-d) end function h:GetAttribute(k) return self.a[k] end function h:MoveTo(p) self.goal=p end
 function char:FindFirstChildOfClass() return h end function char:FindFirstChild() return root end function char:SetAttribute(k,v) self.a[k]=v end
 function char:Destroy() self.gone=true root.Parent=nil end
 return char,h,root
end
-- the guise
local Units={byName={["Enemy Hero"]={hero=true}}} local Surfaces={ground=function() return 0 end}
local Rules={damage=function(d) return d end} local blocked=false local Defense={absorb=function() return blocked end}
local function stagger() end local function asTired(_,h) return h end
local HeroBody={hurt=function(h,d) h:TakeDamage(d) return d end,out=function(h) return h.Health<=0 end}
local ids=0 local Bugs={HIGH=5000,list={},aiHeroes={},foeHeroes={},removeOwner=function() end,awaken=function() end,ours={}} local function newBug(f,s) return {id=0,faction=f,stats=s,hp=s.hp} end
function Bugs.spawn(f,s) ids+=1 local b=newBug(f,s) b.id=ids table.insert(Bugs.list,b) return b end function Bugs.heroes() return Bugs.ours end
${cut(read('server/Bugs'),'-- PVP. A hero one','-- Each delay has its own FIFO')}
local kind={name="Kett",hp=100,lightArmor=1,heavyArmor=0,mass=3,speed=16,keywords={},toughness=.5,abilities={},gun={range=60,rate=.5}}
local char,hum,root=body(Vector3.new(10,3,0),100)
local foe=Bugs.guise("Enemy",hum,root,kind,true)
assert(Bugs.list[1]==foe and foe.hp==100 and foe.x==10 and not foe.hover and Units.byName["Enemy Hero"].hp==nil,"on the field as a bug")
assert(Bugs.hurt(foe,40,0)==20 and hum.Health==80 and foe.hp==80,"a hit on the bug is a hit on the hero") blocked=true assert(Bugs.hurt(foe,40,0)==0 and hum.Health==80,"unless he blocks") blocked=false
local ai={faction="Enemy",bug=foe}
${cut(read('server/AiHeroes'),'local function sync(ai)','AiHeroes.sync = sync')}
foe.hp-=5 root.Position=Vector3.new(30,13,0) sync(ai) assert(hum.Health==75 and foe.x==30 and foe.hover==10,"burns reach the hero, the bug goes where he does")
hum.Health=90 sync(ai) assert(foe.hp==90,"healed")
-- whom each side's blows reach
local mine,mineHum,mineRoot=body(Vector3.new(5,3,0),100) Bugs.ours={{hum=mineHum,root=mineRoot,hero=kind},{hum={Health=1},root=mineRoot,hero=kind,mode="Tutorial"}}
assert(Bugs.targets(nil)==Bugs.list and Bugs.targets({})==Bugs.list,"ours: the field")
local t=Bugs.targets(ai) assert(#t==2 and t[2].faction==ALLY and #Bugs.list==1,"theirs: our heroes too, for that blow only, but none in the tutorial") assert(Bugs.targets(ai)[2]==t[2],"the same one on a second look")
Bugs.hurt(t[2],10,0) assert(mineHum.Health==95)
hum.Health=0 sync(ai) assert(foe.hp==0 and not ai.bug,"dead together")
-- a Revelation
local Config={AllyFaction=ALLY,Pvp={revelation=3},Flags={ally=1,enemy=2},Hero={cooldown=1}}
local Heroes={list={kind,{name="Sits",passives={{settle=true}},abilities={}}}} local live={1,1,5}
local Layout={SECTORS=4,FRONTS=3,mayTake=function(l,f) return l[f]<=4 end}
local points={} for f=1,3 do for i=1,3 do local a={Front=f,Index=i,Owner="defend",Take=0,Open=true,At=Vector3.new(f*1000,6000,i*100)} points[#points+1]={Name=f.."-"..i,GetAttribute=function(_,k) return a[k] end,a=a} end end
local MegaMap={live=function() return live end,folder=function() return {GetChildren=function() return table.clone(points) end} end,spawnCFrame=function(side,f) return CFrame.new(f*1000,6000,if side=="attack" then 450 else -450) end}
local built,tags=0,{} local HeroBody={build=function(_,hero,cf) built+=1 assert(hero==kind,"never one who settles") return (body(cf.Position,100)) end,tag=function(_,_,c) tags[c]=(tags[c] or 0)+1 end}
local strikes={} local Abilities={strike=function(o,_,_,at) table.insert(strikes,{o,at}) end,use=function() end,forget=function() end}
local mods={Config=Config,Heroes=Heroes,MegaLayout=Layout,Bugs=Bugs,MegaMap=MegaMap,HeroBody=HeroBody,Abilities=Abilities,Execute={},Surfaces={aloft=true},AiHeroes={sync=sync},Defense={disarmed=function() return false end},Swings={reach=function() return 8 end},Armory={hero=function() return kind end}}
local beat local names=setmetatable({},{__index=function(_,k) return k end}) local script={Parent=names} local game={GetService=function() return {Shared=names,Heartbeat={Connect=function(_,f) beat=f end}} end} local function require(n) return mods[n] end
local task={spawn=function(f,...) f(...) end}
local Rivals=(function() ${read('server/Rivals')} end)()
assert(Rivals.front(3)==1 and Rivals.front(2)==2,"a front that's through sends its heroes on")
local plr={player=true,a={Revelation="attack"}} function plr:GetAttribute(k) return self.a[k] end plr.Character=body(Vector3.new(0,6000,0),100)
local m={pvp=true,phase="council",players={[plr]={side="attack"}},bots={}}
table.clear(Bugs.list) Bugs.ours={} Rivals.match=m assert(#MegaMap.heroes()==0,"nobody before the assault") beat() assert(#Bugs.list==0) m.phase="assault"
for _=1,6 do Rivals.step(m) clock+=.25 end
local n={attack=0,defend=0} for _,b in m.bots do n[b.side]+=1 assert(b.front~=3 and b.Character.a.AiHero) end
assert(n.attack==2 and n.defend==3 and built==5 and tags[1]==2 and tags[2]==3,"full sides, the player's seat his own")
assert(#MegaMap.heroes()==6 and #Bugs.aiHeroes==2 and #Bugs.foeHeroes==3 and #Bugs.targets(plr)==3,"each side's AI heroes stand where the other finds them")
Bugs.truce=true assert(#Bugs.targets(plr)==0,"PVP off: heroes are out of each other's reach") Bugs.truce=false
-- a player who defends stands on the field too, till he leaves
local keeper={player=true,a={Revelation="defend"},GetAttribute=function(s,k) return s.a[k] end} keeper.Character=body(Vector3.new(50,6000,0),100) m.players[keeper]={side="defend"} beat() beat() assert(#Bugs.list==4)
Bugs.hurt(Bugs.list[4],10,0) beat() assert(keeper.Character:FindFirstChildOfClass().Health==95,"and is hurt as one") m.players[keeper]=nil beat() assert(Bugs.list[4].hp==0 and keeper.Character:FindFirstChildOfClass().Health==95,"and leaves unhurt") table.remove(Bugs.list)
assert(Bugs.sideOf(plr)==ALLY) plr.a.Revelation="defend" assert(Bugs.sideOf(plr)=="Enemy") plr.a.Revelation="attack"
for _,b in m.bots do assert(b.Character:FindFirstChildOfClass().goal.Y==6000 and #strikes==0,"off to a point") end
local heroes={} Rivals.stand(m,heroes) assert(#heroes==5 and heroes[1].owner==m.bots[1])
-- two meet
local a,d for _,b in m.bots do if b.side=="attack" then a=b else d=b end end
for i,b in m.bots do b.Character.PrimaryPart.Position=Vector3.new(i*5000,6000,0) end
d.Character.PrimaryPart.Position=a.Character.PrimaryPart.Position+Vector3.new(0,0,30) clock+=1 Rivals.step(m)
assert(#strikes==2 and strikes[1][1].side~=strikes[2][1].side,"they shoot at each other") clock+=.25 Rivals.step(m) assert(#strikes==2,"at the gun's own pace")
-- soldiers in reach: struck at in passing, at the gun's pace
for i,b in m.bots do b.Character.PrimaryPart.Position=Vector3.new(i*5000,6000,0) end table.clear(strikes) clock+=1 local at=a.Character.PrimaryPart.Position local prey={hp=5,radius=1,faction=if a.side=="attack" then "Enemy" else ALLY,stats={},x=at.X,y=6000,z=at.Z+20} table.insert(Bugs.list,prey)
function Bugs.posOf(b) return if b.guise then b.guise.root.Position else Vector3.new(b.x,b.y,b.z) end Bugs.aimOf=Bugs.posOf Rivals.step(m) assert(#strikes==1 and strikes[1][1]==a and a.Character:FindFirstChildOfClass().goal,"one shot, and on to the point") clock+=.25 Rivals.step(m) assert(#strikes==1) prey.hp=0
-- stuck: it goes round
table.clear(strikes) local stuck=m.bots[1] stuck.Character.PrimaryPart.Position=Vector3.new(0,6000,2000) Rivals.step(m) local straight=stuck.goal for _=1,6 do clock+=.25 Rivals.step(m) end
assert(stuck.detour>clock and (stuck.goal-straight).Magnitude>5,"round what's in the way")
-- dead: back in five seconds
local was=a.Character was:FindFirstChildOfClass().Health=0 Rivals.step(m) clock+=4 Rivals.step(m) assert(a.Character==was) clock+=1.1 Rivals.step(m) assert(a.Character~=was and was.gone,"back again")
m.players[{player=true}]={side="defend"} Rivals.step(m) assert(#m.bots==4,"a player takes a seat")
Rivals.clear(m) assert(#m.bots==0 and #Bugs.aiHeroes==0 and #Bugs.foeHeroes==0) for _,b in Bugs.list do assert(b.hp==0 or not b.guise,"no stand is left") end m.pvp=false Rivals.step(m) assert(#m.bots==0 and #MegaMap.heroes()==1,"PVP off: the players alone, whom the armies fight all the same")
return "PVP: heroes of the other team fight, bleed and die as bugs; a Revelation's sides are filled and can strike each other"
`,'pvp',true)())
process.exit()
