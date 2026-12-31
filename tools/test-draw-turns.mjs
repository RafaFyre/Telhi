// Distant sprites take turns (BugView's frame loop): fewer are moved a frame, but every one keeps up, camera turning or not.
// npm install --no-save luau-web@1.5.1 && node tools/test-draw-turns.mjs [an older BugView.luau: prints its counts, checks nothing]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const old=process.argv[2]
const src=fs.readFileSync(old??new URL('../src/client/BugView.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const state=await LuauState.createAsync()
try {
console.log(...await state.loadstring(`
local CHECK=${!old}
local mt={} mt.__index=mt
local function V(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
mt.__sub=function(a,b) return V(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
function mt.__eq(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
function mt.Dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function facing(t) return {RightVector=V(math.cos(t),0,math.sin(t)),UpVector=V(0,1,0),look=V(math.sin(t),0,-math.cos(t))} end
${cut('local function refreshFacing','-- Where a card')}
local FLIP_RATE,focalPixels=1/15,800
local BugView,sprites,parts,cframes={},{},{},{}
local camCF,camRot,distantRot,flipAt,flipLook,sorted
local function showCell() end
local function flagFrame() end
local shown,longest={},{}
local clock,still,worst,speed=0,nil,0,8
local function flipFrame(v,p,r) shown[v]=clock worst=math.max(worst,(function() local a=r.RightVector-camRot.RightVector return math.sqrt(a:Dot(a)) end)()) return {p} end
function BugView.position(v,now) return V(v.x+now*speed,0,v.z) end
local function frame(dt,now)
 table.clear(parts) table.clear(cframes)
${cut('	local look = camCF.LookVector','	local rigs = 0')}
${cut('	local flips = 0\n','	BugView.flips = flips')}
 return #parts
end
-- 300 ranks in a block at 60 studs (about 53 pixels), 300 at 300 studs and 300 live bugs there (11 pixels)
local id=0
for group=1,3 do for i=1,300 do id+=1
 sprites[{id=id,kind=1,spriteSize=4,dot={},layout=if group<3 then {} else nil,x=i%30-15,z=if group==1 then -60 else -300,near=group==1}]=true end end
local function play(dt,turnRate)
 table.clear(shown) table.clear(longest)
 flipAt,flipLook,distantRot=0,V(0,0,-1),nil
 local moved,frames=0,math.floor(2/dt)
 for i=1,frames do
  clock=i*dt
  camRot=facing(clock*turnRate) if turnRate==0 then still=still or camRot camRot=still end
  camCF={Position=V(0,0,0),LookVector=camRot.look} distantRot=distantRot or camRot
  local before=table.clone(shown)
  moved+=frame(dt,clock)
  for v in sprites do longest[v]=math.max(longest[v] or 0,clock-(before[v] or clock)) end
 end
 if CHECK and speed>0 then for v in sprites do
  assert(shown[v],"every sprite is placed")
  assert(longest[v]<=(if v.near then 1/30 else 1/15)+0.02,"none falls behind") end end
 return math.floor(moved/frames)
end
local results={play(1/60,0),"turning",play(1/60,.6),"at 30 fps",play(1/30,0)}
if CHECK then assert(worst<=.06,"a facing is never far off") end
speed=0 table.insert(results,"standing still, turning") table.insert(results,play(1/60,.6))
return "moved a frame of 900:","still camera",table.unpack(results)
`,'draw',true)())
} finally {state.destroy()}
