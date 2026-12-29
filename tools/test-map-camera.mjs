// Checks the map camera's moves: a zoom holds the ground under the pointer, the whole map fits, the focus stays on it, any frame rate.
// npm install --no-save luau-web@1.5.1 && node tools/test-map-camera.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const state=await LuauState.createAsync()
state.loadstring(read('src/client/MapCamera.client.luau'),'MapCamera',true) // it compiles
await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local MapPan=(function()
${read('src/client/MapPan.luau')}
end)()
local function near(a,b,e) return math.abs(a.X-b.X)<e and math.abs(a.Z-b.Z)<e end
for _,map in {{2400,2400},{15360,12800},{60000,52000}} do
 local far=MapPan.far(map[1],map[2],70,16/9)
 assert(2*far*math.tan(math.rad(35))>map[2] and 2*far*math.tan(math.rad(35))*16/9>map[1],"the whole map fits")
 local rng=1
 for i=1,300 do
  rng=(rng*48271)%2147483647 local r=rng/2147483647
  local yaw,pitch=r*6,math.rad(40+r*45)
  local goal={focus=vec(500*r,0,-300*r),dist=60+r*2000,yaw=yaw,pitch=pitch}
  local shown=table.clone(goal)
  local back=MapPan.back(yaw,pitch)
  -- a pointer anywhere on the screen: a direction in front of the camera
  local cam=CFrame.lookAt(goal.focus+back*goal.dist,goal.focus)
  local dir=cam:VectorToWorldSpace(vec((r*7%2-1)*1.2,(r*13%2-1)*.69,-1)).Unit
  local u=MapPan.under(back,dir)
  assert(math.abs(u.Y)<1e-6,"on the ground")
  local held=goal.focus+u*goal.dist
  MapPan.zoom(goal,if i%2==0 then .3 else 4,u,far)
  assert(goal.dist>=MapPan.NEAR and goal.dist<=far,"zoom limits")
  for _=1,20 do
   MapPan.ease(shown,goal,1/60)
   assert(near(shown.focus+u*shown.dist,held,1e-3),"the ground slips under the pointer")
  end
 end
 local v={focus=vec(1e6,3,-1e6)} MapPan.keep(v,vec(100,0,50),map[1],map[2])
 assert(v.focus.X==100+map[1]/2 and v.focus.Z==50-map[2]/2,"stays on the map")
end
local function after(n) local s,g={focus=vec(0,0,0),dist=100,yaw=0,pitch=1},{focus=vec(900,0,0),dist=5000,yaw=2,pitch=1.2} for _=1,n do MapPan.ease(s,g,.5/n) end return s end
assert(math.abs(after(15).dist-after(120).dist)<1e-3,"the same at 30 and 240 fps")
local g={yaw=0,pitch=1} MapPan.turn(g,0,9) assert(g.pitch<math.pi/2) MapPan.turn(g,0,-9) assert(g.pitch>math.rad(35))
`,'test',true)()
console.log('Passed: the map camera holds the ground under the pointer and stays on maps up to 60,000 studs')
