// The M map's zoom and pan: the pointer's spot holds still through a zoom, the ground's camera and the markers agree, and out is the whole map.
// npm install --no-save luau-web@1.5.1 && node tools/test-battle-map.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const map=read('src/client/BattleMap.client.luau'),film=read('tools/film-hero.mjs')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const state=await LuauState.createAsync()
for(const f of ['BattleMap','ShiftLock','Hero','Strategic'])state.loadstring(read(`src/client/${f}.client.luau`),f,true) // compiles
console.log(...await state.loadstring(`
local Vector3,CFrame,Vector2
${cut(film,'local V={} local function vec','local K={} Color3=')}
Vector2={new=function(x,y) return {X=x,Y=y} end}
local UDim2={fromScale=function(x,y) return {x=x,y=y} end}
local SHRINK,FOV,layer=0.01,20,{}
${cut(map,'-- The whole map: its centre','-- Markers of each kind')}
center,half=vec(300,0,-200),1200
ground={cam={},pivot=vec(50,0,70)}
local function shown(x,z) -- where a marker is in the view, and where the ground's camera sees the same spot
 local g={} place(g,x,z)
 local mx,my=layer.Position.x+g.Position.x*layer.Size.x,layer.Position.y+g.Position.y*layer.Size.y
 local p=ground.cam.CFrame:PointToObjectSpace(ground.pivot:Lerp(vec(x,0,z),SHRINK))
 local t=2*math.tan(math.rad(FOV/2))*-p.Z
 assert(math.abs(mx-(.5+p.X/t))<1e-4 and math.abs(my-(.5-p.Y/t))<1e-4,"the marker is on its spot of ground")
 return mx,my
end
aim() local x,y=shown(300,-200) assert(math.abs(x-.5)<1e-6 and math.abs(y-.5)<1e-6)
local at=Vector2.new(.3,-.2) local wx,wz=300+.3*2400,-200-.2*2400
for _=1,5 do zoomBy(1.25,at) local x,y=shown(wx,wz) assert(math.abs(x-.8)<1e-6 and math.abs(y-.3)<1e-6,"it zooms in on the pointer") end
for _=1,30 do zoomBy(1.25,at) end assert(zoom==half/CLOSEST,"no nearer than CLOSEST")
look(9,-9) assert(focus.X==1 and focus.Y==0,"it stays on the map")
for _=1,30 do zoomBy(.8,at) end assert(zoom==1 and focus.X==.5 and focus.Y==.5,"out is the whole map")
half=100 zoomBy(3,at) assert(zoom==1,"a map smaller than the nearest zoom doesn't")
return "Passed: the map zooms on the pointer, and markers and ground move as one"
`,'map',true)())
state.destroy()
