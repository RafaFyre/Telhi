// Runs the elevators' own scripts (Lift, Lifts, Elevator.client) on the elevators of the Huge fort as the game gets them, turned and hung up as on the
// mega map: a hero calls and rides each to every stop, stays on its floor, and no door is open but where the car stands. Compiles the vault door's and MegaMap's scripts.
// npm install --no-save luau-web@1.5.1 && node tools/test-lifts.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const at=f=>new URL('../'+f,import.meta.url),read=f=>fs.readFileSync(at(f),'utf8').replaceAll('\r','')
const xml=read(['src/server/HugeFort.rbxmx','assets/models/huge-fort/HugeFort-game.rbxmx'].find(f=>fs.existsSync(at(f))))
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
// the elevators' models, as Luau: { Name, parts... }
const num=(s,t)=>+s.match(new RegExp(`<${t}>([^<]+)<`))[1]
const lifts=[]
for(const m of xml.matchAll(/<Item class="Model"><Properties><string name="Name">([^<]*[Ee]levator[^<]*)<\/string>/g)){
 const root={name:m[1],kids:[]},open=[root]
 const items=/<Item class="(\w+)">|<\/Item>/g
 items.lastIndex=m.index+5
 for(let i;open.length&&(i=items.exec(xml));){
  if(!i[1]){open.pop();continue}
  const p=xml.slice(i.index,xml.indexOf('</Properties>',i.index)),k={name:p.match(/name="Name">([^<]*)</)[1],kids:[]}
  open.at(-1).kids.push(k);open.push(k)
  if(!i[1].endsWith('Part'))continue
  const cf=p.match(/<CoordinateFrame.*?<\/CoordinateFrame>/s)[0],size=p.match(/<Vector3 name="size">.*?<\/Vector3>/s)[0]
  k.cf=['X','Y','Z',...[0,1,2].flatMap(a=>[0,1,2].map(b=>`R${a}${b}`))].map(t=>num(cf,t));k.size=['X','Y','Z'].map(t=>num(size,t));k.solid=p.includes('"CanCollide">true')
 }
 lifts.push(root)
}
const lua=k=>`make(${JSON.stringify(k.name)},${k.cf?`CFrame.new(${k.cf})`:'nil'},${k.cf?`Vector3.new(${k.size})`:'nil'},${!!k.solid},{${k.kids.map(lua).join(',')}})`
const state=await LuauState.createAsync()
for(const f of ['src/server/MegaMap.luau','src/client/VaultDoor.client.luau','src/client/ShiftLock.client.luau'])state.loadstring(read(f),f,true)
const module=f=>`(function()\n${read(f)}\nend)()`
const [said]=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local rawtypeof=typeof
local typeof=function(v) return if type(v)=="table" and rawget(v,"kids") then "Instance" else rawtypeof(v) end
local FORT=CFrame.new(-3000,6000,-19000)*CFrame.Angles(0,math.pi,0)
local now=0
local function signal() local s={list={}} function s:Connect(f) table.insert(s.list,f) end function s:fire(...) for _,f in s.list do f(...) end end return s end
local I={}
I.__index=function(self,k) if k=="Position" then return self.CFrame.Position end return I[k] end
I.__newindex=function(self,k,v) rawset(self,k,v) end
function I:GetChildren() return self.kids end
function I:FindFirstChild(n) for _,k in self.kids do if k.Name==n then return k end end return nil end
function I:WaitForChild(n) return self:FindFirstChild(n) end
function I:GetDescendants() local out={} local function go(m) for _,k in m.kids do table.insert(out,k) go(k) end end go(self) return out end
function I:IsA(c) return c=="BasePart" and self.Size~=nil end
function I:IsDescendantOf() return true end
function I:GetAttribute(k) return self.attrs[k] end
function I:SetAttribute(k,v) self.attrs[k]=v end
function I:Destroy() end
local function make(name,cf,size,solid,kids) return setmetatable({Name=name,CFrame=cf and FORT*cf,Size=size,CanCollide=solid,kids=kids,attrs={}},I) end
local lifts={${lifts.map(lua).join(',\n')}}
local root=make("HumanoidRootPart",CFrame.new(0,0,0),Vector3.new(2,2,1),true,{})
local player=make("me",nil,nil,false,{make("PlayerGui",nil,nil,false,{})})
player.Character=make("Hero",nil,nil,false,{root})
local pre,toServer=signal(),signal()
local remote={OnServerEvent=toServer,FireServer=function(_,...) toServer:fire(player,...) end}
local Lift=${module('src/shared/Lift.luau')}
local buttons={}
local Ui=setmetatable({plate=function() return {} end,button=function(_,text,_,_,_,f) buttons[text]=f end},{__index=function() return 0 end})
local services={CollectionService={HasTag=function(_,m) return table.find(lifts,m)~=nil end,GetTagged=function() return lifts end,GetInstanceAddedSignal=signal,GetInstanceRemovedSignal=signal},
 ReplicatedStorage={Shared={Lift=Lift},WaitForChild=function() return remote end},RunService={PreSimulation=pre},Players={LocalPlayer=player}}
local game={GetService=function(_,n) return services[n] end}
local script={Parent={Remote=function() return remote end,Ui=Ui}}
local require=function(m) return m end
local workspace={CurrentCamera={ViewportSize=Vector2.new(1280,720)},GetServerTimeNow=function() return now end,BulkMoveTo=function(_,ps,cfs) for i,p in ps do p.CFrame=cfs[i] end end}
local any=setmetatable({},{__index=function(t) return t end})
local Enum=any
local UDim2={new=function() end,fromOffset=function() end,fromScale=function() end}
local prompts={}
local Instance={new=function(c) if c=="ProximityPrompt" then local p={Triggered=signal()} table.insert(prompts,p) return p end return {Destroy=function() end} end}
local sleeping={}
local task={spawn=function(f,...) local co=coroutine.create(f) assert(coroutine.resume(co,...)) end,wait=function(s) table.insert(sleeping,{coroutine.running(),now+(s or 0)}) coroutine.yield() end}
local each -- each step's check
local function run(seconds) for _=1,math.ceil(seconds*60) do
 now+=1/60
 for i=#sleeping,1,-1 do local s=sleeping[i] if s[2]<=now then table.remove(sleeping,i) assert(coroutine.resume(s[1])) end end
 pre:fire(1/60) if each then each() end
end end
${module('src/server/Lifts.luau')}
;(function()
${read('src/client/Elevator.client.luau')}
end)()
run(1.5)
assert(#lifts==4,"four elevators")
local UP=3 -- a hero's middle over the floor
local rides=0
for _,l in lifts do
 local stops=Lift.stops(l) local car=l:FindFirstChild("Car") local floor=car:FindFirstChild("Car floor") local bottom=stops[1]
 local function top() return floor.Position.Y+.25 end
 local function door(s) return s.model:FindFirstChild("Elevator door left"),s.model:FindFirstChild("Elevator door right") end
 local a,b=door(bottom) local across=(b.Position-a.Position).Unit
 local function width(p) return math.abs(p.CFrame:VectorToObjectSpace(across):Dot(p.Size)) end
 local function gap(s) local a,b=door(s) return (b.Position-a.Position):Dot(across)-width(a)/2-width(b)/2 end
 local out=((a.Position+b.Position)/2-floor.Position)*Vector3.new(1,0,1)
 assert(math.abs(top()-6000.5-bottom.height)<.01,"the car's floor isn't at its lowest stop")
 assert(gap(bottom)>8.9,"a door too narrow for an Ant Major: "..gap(bottom))
 local rider=nil -- where in the car
 each=function()
  local opens=0
  for _,s in stops do local a,b=door(s) local g=gap(s)
   assert(g>-.01 and (g<.1 or not (a.CanCollide or b.CanCollide)) and (g>.001 or a.CanCollide and b.CanCollide),"a door is solid when it's shut, and only then: "..s.name.." "..g.." "..tostring(a.CanCollide)..tostring(b.CanCollide)..width(a).." "..now)
   if g>.1 then opens+=1 assert(math.abs(top()-.5-6000-s.height)<.01,"open where the car isn't: "..s.name) end end
  assert(opens<=1)
  if rider then local d=root.Position-floor.Position
   assert(math.abs(root.Position.Y-top()-UP)<.01,"the rider left the floor")
   assert(math.abs(d:Dot(across))<4.7 and d:Dot(out.Unit)<rider+.01,"the rider is in the wall") end
 end
 -- from outside at the top: too far off nothing comes; at its button it does
 local last=stops[#stops]
 root.CFrame=CFrame.new(last.model:FindFirstChild("Call button").Position+out.Unit*60)
 remote:FireServer(l,last.height) assert(l:GetAttribute("To")==nil,"called from afar")
 root.CFrame=CFrame.new(last.model:FindFirstChild("Call button").Position+out.Unit*4)
 remote:FireServer(l,820.5) assert(l:GetAttribute("To")==nil,"no such stop")
 for _,p in prompts do if p.Parent==last.model:FindFirstChild("Call button") then assert(p.Enabled) p.Triggered:fire() end end
 run(Lift.time(bottom.height,last.height)+3.2) assert(gap(last)>8.9 and gap(bottom)<.01,"it came to the top")
 -- rides to every stop, from the top down and back to the bottom, standing now in the middle, now on the sill
 local function ride(s,sill)
  root.CFrame=CFrame.new(floor.Position.X,top()+UP,floor.Position.Z)+out.Unit*(if sill then 5.5 else 0) rider=if sill then 5.5 else 0
  local panel for _,p in prompts do if p.Parent==car:FindFirstChild("Car buttons") then panel=p end end
  assert(panel.Enabled) local from=l:GetAttribute("To") panel.Triggered:fire()
  if #stops>2 then assert(player:GetAttribute("ElevatorOpen")) buttons[s.name:sub(1,1)..s.name:sub(2):lower()]() assert(not player:GetAttribute("ElevatorOpen")) end
  run(Lift.time(from,s.height)+3.2) rides+=1
  assert(l:GetAttribute("To")==s.height and gap(s)>8.9 and math.abs(root.Position.Y-UP-6000.5-s.height)<.01,"didn't get to "..s.name)
  if sill then assert((root.Position-floor.Position):Dot(out.Unit)<3.7,"left between the doors") end
  rider=nil
 end
 for i=#stops-1,1,-1 do ride(stops[i],i%2==0) end
 ride(last,true)
 -- two calls: one after the other, neither lost
 if #stops>2 then root.CFrame=CFrame.new(floor.Position+Vector3.new(0,-500,0)) for _,i in {3,5} do remote:FireServer(l,stops[i].height) end -- (a hero in its shaft may send it anywhere)
  run(1) assert(l:GetAttribute("To")==stops[3].height) run(Lift.time(last.height,stops[3].height)+Lift.time(stops[3].height,stops[5].height)+6.2) assert(gap(stops[5])>8.9,"the second call was lost") end
 -- a list left open closes when its reader walks off
 each=nil
end
return rides
`,'lifts',true)()
console.log(`Passed: the ${lifts.length} elevators of the Huge fort come when called and carry a hero on their floor to every stop, ${said} rides; no door is open but where the car stands`)
