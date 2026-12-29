// Weapon changes: every starter keeps its body, legs and its own arms; the arms' pose changes and only the weapon comes and goes.
// npm install --no-save luau-web@1.5.1 && node tools/test-hold.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const anim=read('client/BugAnim.client'),body=read('server/HeroBody')
const gear=read('shared/Gear').replaceAll('\r','').split('Gear.classes = {')[1].split('-- on: the part it goes over')[0]
// the modelled guns, as Gear.luau adds them
const guns=`Gear.weapons={} do local Guns=(function() ${read('shared/Guns')}\nend)() local script,CFrame={Parent={}},{} local function require() return Guns end\n${read('shared/Gear').split('-- The modelled guns')[1].split('\n').slice(1).join('\n').split('-- Whether a unit')[0]} end`
const heroes=read('shared/Heroes').split('local Heroes = {}')[1].split('local templates =')[0]
const state=await LuauState.createAsync()
for(const f of ['client/BugAnim.client','server/HeroBody','server/Abilities','server/ProvingGrounds'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local Config={Platoon={size=20}}
local Keywords={check=function() end}
local Color3={fromRGB=function() return {} end}
local script={Parent={}}
local function require() return {byId={ant=true,bee=true,flea=true,spider=true,rodent=true}} end
local Gear Gear={ranged=function(w) for _,n in w or {} do if Gear.tags[n] and Gear.tags[n].category=="Ranged" then return true end end return false end}
Gear.classes = {${gear}
${guns}
Gear.HANDS={}
local SpiderLord=(function() local CFrame,Vector3={},{new=function() end} local function require() return Gear end ${read('shared/SpiderLord')}
end)()
local Heroes={}
${heroes}
local json={}
local HttpService={JSONEncode=function(_,t) local k="" for h,w in t do k..=h.."="..w end json[k]=t return k end,JSONDecode=function(_,k) return json[k] end}
local Instance={new=function() return {} end}
local built=0
local function model(id)
 local m={at={},id=id,Name=id}
 function m:GetAttribute(k) return self.at[k] end
 function m:SetAttribute(k,v) local was=self.at[k] self.at[k]=v if k=="Held" and was~=v and self.changed then self.changed() end end
 function m:GetAttributeChangedSignal() return {Connect=function(_,f) self.changed=f end} end
 function m:Destroy() self.gone=true end
 function m:IsA() return false end
 return m
end
function Heroes.buildModel(h) built+=1 local m=model(h.id) m.weapons=h.weapons return m end
local anims={}
${cut(anim,'local GRIP = ','local smooth =')}
local HeroBody={}
${cut(body,'function HeroBody.hold','function HeroBody.dress')}
-- Turnless frames: enough to see that an arm's hand follows its new pose.
local V V={__add=function(a,b) return setmetatable({x=a.x+b.x},V) end,__sub=function(a,b) return setmetatable({x=a.x-b.x},V) end,__index=function(s,k) if k=="Magnitude" then return math.abs(s.x) end end}
local F F={__mul=function(a,b) return setmetatable({x=a.x+b.x},F) end}
F.__index=function(s,k) if k=="Rotation" then return s elseif k=="Inverse" then return function() return setmetatable({x=-s.x},F) end elseif k=="ToObjectSpace" then return function(_,o) return setmetatable({x=o.x-s.x},F) end end end
local function at(x) return setmetatable({x=x},F) end
local function part(parent) return {Name="Part",FindFirstChild=function() end,Size=1,Parent=parent,CFrame=at(0),IsA=function() return true end,IsDescendantOf=function(self,p) return self.Parent==p end} end
-- Bent by bend: the hand sits 1 past the forearm; the weapon is the model's own.
local function limb(kind,m,shoulder,bend,armed)
 local upper,lower=part(m),part(m)
 local extras={{part=part(lower),rest=at(3+bend)}}
 if armed then table.insert(extras,{part=part(m),rest=at(9)}) end
 return {kind=kind,pivot=setmetatable({x=shoulder},V),upper={part=upper,rest=at(1+bend)},lower={part=lower,rest=at(2+bend)},extras=extras,riders={{part=part(upper),rest=at(1.5+bend)}}}
end
local function track(m,root)
 local hero=Heroes.byId[m.at.Hero]
 local body={CFrame=at(0)}
 local a={chains={limb("leg",m,0,0),limb("weapon",m,5,if root then 0 else 10,true),limb("arm",m,-5,0)},posed={1},timing=hero.poses,grips={},gun=hero.gun~=nil,walk={}}
 anims[m]=a
 if not root then return end
${cut(anim,'	a.grip = gripOf(a)\n','\nend\n\nlocal folder = workspace')}
end
for _,id in Heroes.starters do
 local h=Heroes.byId[id]
 for _,first in {h,h.secondary} do -- spawned with either in hand
  anims,built={},0
  local m=model(id) m.at.Hero=id
  local char={HeroBody=m}
  HeroBody.hold(char,first)
  track(m,true)
  local a=anims[m]
  local own,arms={},0
  local weapons={}
  for i=1,6 do
   for _,now in {h,h.secondary} do
    a.swingAt=5
    HeroBody.hold(char,now)
    assert(not m.gone and anims[m]==a and m.at.Gun==(now.gun~=nil) and a.gun==(now.gun~=nil),id.." gun")
    assert(a.timing==now.poses and (#a.posed>0)==(now==h),id.." swing")
    local seen,armed=0,0
    for _,c in a.chains do
     for _,s in {c.upper,c.lower,c.riders[1]} do
      if i==1 and now==h then own[s.part]=true else assert(own[s.part],id.." got a new limb") end
      assert(s.part.Parent~=nil) seen+=1
     end
     for _,s in c.extras do
      if s.part.Parent==c.lower.part then assert(s.rest.x==c.lower.rest.x+1,id.." hand left its arm")
      else armed+=1 weapons[s.part]=true assert(s.part.Parent==m,id.." weapon not in hand") end
     end
     if c.kind=="weapon" then assert(c.upper.rest.x==(if now==h then 1 else 11) and c.riders[1].rest.x==c.upper.rest.x+.5,id.." pose") end
    end
    assert(seen==9 and armed==1 and #a.chains==3)
    local out=0
    for p in weapons do if p.Parent==m then out+=1 end end
    assert(out==1,id.." one weapon at a time")
   end
  end
  assert(built==1,"measured once, then kept")
  local n=0 for _ in anims do n+=1 end assert(n==1)
 end
end
-- A part beside the Weapon goes with it (the Pillbug's barrel), but not a bug's own head and abdomen (the Captain's Ant group).
do
 local function group(...) local has={} for _,n in {...} do has[n]=true end return {Name="Group",IsA=function(_,c) return c=="Model" end,FindFirstChild=function(_,n) return has[n] end} end
 local m={}
 local function carried(name,up) local part={Parent=up}
${cut(anim,'		local up = part.Parent\n','		local kind = UPPER')}
  return inWeapon end
 local ant=group("Head","Abdomen","Weapon")
 assert(not carried("Head",ant) and not carried("Abdomen",ant),"the Captain's head goes away with his hammer")
 assert(carried("Top Barrel",group("Weapon","Top Barrel")),"the Pillbug's barrel stays with its gun")
end
return "Passed: five starters change weapons with the same body and arms"
`,'hold',true)())
state.destroy()
