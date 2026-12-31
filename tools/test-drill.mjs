import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const state=await LuauState.createAsync()
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8')
const gear=read('shared/Gear').replaceAll('\r','').split('Gear.classes = {')[1].split('-- on: the part it goes over')[0]
// the modelled guns, as Gear.luau adds them
const guns=`Gear.weapons={} do local Guns=(function() ${read('shared/Guns')}\nend)() local script,CFrame={Parent={}},{} local function require() return Guns end\n${read('shared/Gear').split('-- The modelled guns')[1].split('\n').slice(1).join('\n').split('-- Whether a unit')[0]} end`
const heroes=read('shared/Heroes').split('local Heroes = {}')[1].split('local templates =')[0]
const drill=read('server/Drill').split('local Drill={}')[1].split('return Drill\n')[0].replace(/return Drill\s*$/,'')
const camp=read('shared/DrillCamp').replace(/^local origin=.*$/m,'local origin=surfaceMock.DrillOrigin')
const rooms=read('server/Session').split('remote("TourRoom").OnServerEvent:Connect(')[1].split('end)')[0]
await state.loadstring(`
local Config={Platoon={size=20}}
local Keywords={check=function() end}
local Color3={fromRGB=function() return {} end}
local script={Parent={}}
local Session={}
local function require() return {byId={ant=true,bee=true,flea=true,spider=true,rodent=true},byName={["Ant Gunner"]={}},forget=function() end,endMode=function(p) p.ended=true end} end
local Progression={of=function() return {} end}
local Gear={} function Gear.ranged(w) for _,n in w or {} do if Gear.tags[n] and Gear.tags[n].category=="Ranged" then return true end end return false end
Gear.classes = {${gear}
${guns}
Gear.HANDS={}
local SpiderLord=(function() local CFrame,Vector3={},{new=function() end} local function require() return Gear end ${read('shared/SpiderLord')}
end)()
local Heroes={}
${heroes}
local Vector3={new=vector.create,yAxis=vector.create(0,1,0),zero=vector.create(0,0,0)}
local surfaceMock={DrillOrigin=vector.create(3000,256,1500)}
local oldRequire=require
local Camp=(function() ${camp}
end)()
local function require(id) if id=="range" then return surfaceMock end if id=="camp" then return Camp end return oldRequire(id) end
local function blank() end
local Instance={new=function() return {Destroy=blank,Clone=function(self) return table.clone(self) end,ClearAllChildren=blank} end}
local CFrame={new=function() return 1 end,Angles=function() return 1 end}
local Enum={Material={Grass=1}}
local task={spawn=blank,wait=blank}
local RS={Shared={Config="range",Surfaces="range",DrillCamp="camp"}}
local now=0
local os={clock=function() return now end}
local Studio=true
local Players={PlayerRemoving={Connect=blank}}
local TS={TeleportInitFailed={Connect=blank}}
local send
local event={OnServerEvent={Connect=function(_,f) send=f end},FireClient=blank}
local workspace={FindFirstChild=blank}
local Bugs={removeOwner=blank,spawn=function() return {} end}
local root={SetNetworkOwner=blank,CFrame=7,Size=99}
local HttpService={JSONEncode=function(_,t) return t.right end}
local Body={ROOT_Y=2,swing=blank,dress=blank,spawn=function(p,hero)
 root={SetNetworkOwner=function(self,owner) self.owner=owner end,CFrame=7,Size=99}
 p.Character={PrimaryPart=root,HumanoidRootPart=root,FindFirstChild=blank,Humanoid={WalkSpeed=16,Health=hero.hp},hero=hero}
 p.Character.HeroBody={SetAttribute=p.SetAttribute}
 return p.Character,p.Character.Humanoid
end}
local HeroBody=Body
function Heroes.buildModel() error("Q rebuilt the moving ant") end
${read('server/HeroBody').match(/local function mount\([\s\S]*?(?=function HeroBody.dress)/)[0]}
local Drill={}
${drill.replace('(aim-from).Unit','vector.normalize(aim-from)').replace('(target-from):Dot(ray)','vector.dot(target-from,ray)').replace(/\((from\+ray\*d-target|root.Position-target)\)\.Magnitude/g,'vector.magnitude($1)')}
local visit=${rooms}end
for _,id in Heroes.starters do
 local p={SetAttribute=function(self,k,v) self[k]=v end,GetAttribute=function(self,k) return self[k] end}
 local h=Heroes.byId[id]
 assert(#h.abilities==5 and Heroes.unlocked(h))
 assert((h.gun~=nil)~=(h.secondary.gun~=nil))
 root.CFrame=7
 Drill.start(p)
 root.Position=Camp.at(Camp.spawn,3)
 send(p,"move") assert(p.DrillStage=="move","the lane first")
 root.Position=Camp.at(Camp.lane,3)
 send(p,"move") send(p,"look")
 assert(p.DrillStage=="fire")
 local function shoot(at) for i=1,12 do Drill.strike(p,root,at) end end
 shoot(target) assert(p.DrillStage=="fire","only at the range")
 root.Position=Camp.at(Camp.range,3)
 shoot(target)
 assert(p.DrillStage=="reload")
 local char=p.Character
 local rig=char.HeroBody
 assert(char.hero==Heroes.drillGunner and char.Humanoid.Health==26)
 char.Humanoid.Health=13
 send(p,"reload") send(p,"switch") assert(p.DrillStage=="switch","the yard first")
 root.Position=Camp.at(Camp.yard,3)
 send(p,"switch") send(p,"sprint")
 assert(Heroes.active(p)==Heroes.drillSword and rig.Gun==false)
 assert(rig.Held=="Sword")
 send(p,"switch")
 assert(p.DrillSword and char.Humanoid.Health==13 and char==p.Character and root.Size==99 and root.CFrame==7)
 assert(p.DrillStage=="stab")
 root.Position=Camp.at(Camp.yard,3) shoot(target)
 assert(p.DrillStabs==0,"too far from a dummy")
 root.Position=Camp.at(Camp.dummies[13],3)
 Drill.strike(p,root,target) Drill.strike(p,root,target)
 assert(p.DrillStage=="stab" and p.DrillStabs==2)
 Drill.strike(p,root,target)
 assert(p.DrillStage=="sprint")
 p.Character.Humanoid.WalkSpeed=25
 send(p,"sprint") assert(p.DrillStage=="sprint","the lane's end first")
 root.Position=Camp.at(Camp.finish,3)
 send(p,"sprint") now+=1 send(p,"switch")
 assert(Heroes.active(p)==Heroes.drillGunner and rig.Gun and char.Humanoid.WalkSpeed==25 and char.Humanoid.Health==13)
 assert(rig.Held=="Gun")
 for i=1,20 do
  root.CFrame=i*3
  now+=.3
  send(p,"switch")
  assert(char.HeroBody==rig and rig.Gun==(i%2==0) and root.CFrame==i*3 and char.Humanoid.WalkSpeed==25)
 end
 root.Position=Camp.at(Camp.range,3)
 shoot(root.Position+Vector3.new(90,0,0))
 assert(p.DrillStage=="miss")
 send(p,"reload") shoot(target)
 send(p,"pickup")
 assert(p.DrillStage=="collect")
 root.Position=target
 send(p,"pickup") send(p,"choose","fake")
 assert(p.DrillStage=="arrival")
 p.Secondary=true p.Ammo="RELOADING"
 send(p,"choose",id) send(p,"duel")
 assert(p.DrillStage=="handoff" and p.Character~=char and root.Anchored)
 assert(p.Character.hero==h and p.Character.Humanoid.Health==h.hp and p.Character.Humanoid.WalkSpeed==16)
 assert(not p.Secondary and not p.Ammo and not p.DrillSword and Heroes.active(p)==h)
 assert(Drill.strike(p,root,target))
 send(p,"ready",char)
 assert(p.DrillStage=="handoff" and root.Anchored)
 send(p,"ready",p.Character)
 assert(not root.Anchored and root.owner==p and not Drill.strike(p,root,target))
 assert(p.DrillStage=="duel" and p.Hero==id)
 send(p,"finish") assert(not p.ended)
 p.DrillHits=3 p.DrillSkills=30 send(p,"depart")
 assert(p.DrillStage=="duel")
 p.DrillSkills=31 send(p,"depart") send(p,"finish")
 assert(p.Tour and p.ended)
 p.InHub=true
 for _,i in {1,2,2,3,4,1,5} do visit(p,i) end
 assert(p.TourRooms==30)
 visit(p,1) assert(p.TourRooms==31)
 Drill.stop(p)
 assert(p.Hero==id and p.DrillStage==nil)
end
`, 'Drill tests',true)()
console.log('Passed all five starters, missed magazine, range, sprint, duel and tour gates')
state.destroy()
