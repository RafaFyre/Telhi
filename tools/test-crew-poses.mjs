import fs from 'node:fs'
import {LuauState} from 'luau-web'
const src=fs.readFileSync(new URL('../src/client/ShellrazerCrew.luau',import.meta.url),'utf8')
const state=await LuauState.createAsync()
try {
state.loadstring(src,'crew',true)
const pose=src.slice(src.indexOf('-- Resolve pivots'),src.indexOf('return {model=model,pose=pose}'))
await state.loadstring(`
-- Planar rigid transforms in the YZ plane of the crew's X-axis hinges.
local mt={}
local function frame(y,z,a) return setmetatable({y=y,z=z,a=a},mt) end
function mt.__mul(p,q)
 local c,s=math.cos(p.a),math.sin(p.a)
 return frame(p.y+c*q.y-s*q.z,p.z+s*q.y+c*q.z,p.a+q.a)
end
local function C(p) return frame(p,0,0) end
local calls=0
local function A(a) calls+=1 return frame(0,0,a) end
local model,parent={},{}
local parts,joints={}, {arm=3,leg=-1}
for i=1,40 do
 local cf=frame(i/8,i/3,i/6)
 parts[i]={cf=cf,initial=cf,p=i,key=if i<=20 then "arm" else "leg",leg=i>20,side=if i%2==0 then 1 else -1}
end
parts[41]={cf=C(4),initial=C(4),key=false,p=41}
${pose}
for i=1,100 do
 local step=if i<50 then 0 else math.sin(i)
 local reach=if i<25 then 1.2 else math.cos(i)
 local at=frame(i,1,i/10)
 local n=0
 calls=0
 pose(at,step,reach,function(k,actual)
  n+=1
  assert(k==n)
  local item=parts[k]
  local expected=item.initial
  local joint=joints[item.key]
  if joint then
   local angle=if item.leg then step*item.side else reach-step*item.side*.65
   expected=C(joint)*frame(0,0,angle)*C(-joint)*expected
  end
  expected=at*expected
  for _,axis in {"y","z","a"} do assert(math.abs(expected[axis]-actual[axis])<1e-9) end
 end)
 assert(n==41 and calls<=4)
 if i>1 and i<25 then assert(calls==0) end
end
`,'deck poses',true)()
console.log('Passed 4100 crew transforms, moving deck, static pose and joint reuse')
} finally {state.destroy()}
