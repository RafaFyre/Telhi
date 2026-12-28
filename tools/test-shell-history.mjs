import fs from 'node:fs'
import {LuauState} from 'luau-web'
const src=fs.readFileSync(new URL('../src/client/WarTurtles.client.luau',import.meta.url),'utf8')
const state=await LuauState.createAsync()
try {
const push=src.slice(src.indexOf('local function push('),src.indexOf('local pending='))
const pose=src.slice(src.indexOf('local function poseAt'),src.indexOf('-- The turtle under'))
await state.loadstring(`
local Vector3={new=vector.create}
local mt={__mul=function(a,b) return {pos=a.pos,yaw=b.yaw} end}
local CFrame={new=function(p)return setmetatable({pos=p},mt)end,Angles=function(_,y)return {yaw=y} end}
${push}
${pose.replace('a.at:Lerp(b.at, k)','vector.lerp(a.at,b.at,k)')}
local ring={}
for i=1,100 do
 push(ring,i,{1,"test",i,0,0,if i%2==0 then 3 else -3})
 assert(#ring==math.min(i,10))
 for j=0,24 do
  local t=i+1-j/2
  local p=poseAt(ring,t)
  local x=math.clamp(t,math.max(1,i-9),i)
  assert(p.pos.X==x)
  if x%1~=0 then assert(math.abs(math.abs(p.yaw)-math.pi)<1e-6) end
 end
end
`,'history',true)()
console.log('Passed 2500 Shellrazer history samples and heading wrap')
} finally {state.destroy()}
