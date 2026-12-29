// Run the district builders with lightweight geometry stubs (same luau-web as test-clash).
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')));
const read=name=>readFileSync(new URL('../src/'+name+'.luau',import.meta.url),'utf8');
const state=await LuauState.createAsync();
try {
await state.loadstring(`
local game={ReplicatedStorage={Shared={}}}
local Vector3={new=vector.create}
local Color3={fromRGB=vector.create}
local Enum={Material=setmetatable({},{__index=function(_,k) return {Name=k} end})}
local frame={__mul=function(a,b) return a end}
local function cf() return setmetatable({},frame) end
local CFrame={new=cf,lookAt=cf,Angles=cf}
local parts={}
local Instance={new=function(kind)
 local t={SetAttribute=function(self,k,v) self[k]=v end,GetAttribute=function(self,k) return self[k] end}
 if kind=="Part" then table.insert(parts,t) end
 return t
end}
local script={Parent={FungalGround={has=function() return false end}}}
local function require(m) return m end
local build=(function()
${read('server/District')}
end)()
local dress=(function()
${read('client/DistrictScenery').replaceAll('(a-b).Magnitude','vector.magnitude(a-b)').replaceAll('a:Lerp(b,u)','(a+(b-a)*u)')}
end)()
for _,row in {{"rustspires",10240,2048,12},{"cinderveil",15360,12800,0}} do
 local id,w,d,count=unpack(row)
 local map=Instance.new("Model")
 map.Ground={Material=Enum.Material.Grass}
 map.ClashGround={GetChildren=function() return {} end}
 function map:FindFirstChild() return nil end
 parts={}
 build(map,id,w,d)
 assert(#parts==count and map.DistrictId==id)
 for _,p in parts do
  local edge=math.abs(p.Position.X)+p.Size.X/2
  assert(edge<w/2 and math.abs(p.Position.Z)+p.Size.Z/2<d/2)
  assert(edge<w*.3 and math.abs(p.Position.X)-p.Size.X/2>w*.1)
 end
 dress({},id,w,d)
 assert(#parts>count)
 for i,p in parts do
  assert(p.Anchored and p.Parent and p.Material)
  assert(vector.min(p.Size,vector.create(2048,2048,2048))==p.Size)
  if i>count then assert(p.CanCollide==false and p.CanQuery==false) end
 end
 print(id,count,"solids",#parts-count,"decorations")
end
`,'District checks',true)();
} finally {state.destroy()}

