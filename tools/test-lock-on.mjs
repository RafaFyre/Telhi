// Lock-on (client/LockOn.luau, HeroArm.face): picks the enemy nearest the crosshair that's in sight, keeps it through a new record,
// leads it so a shot meets it, lets go when it dies, and the camera brings it under the crosshair, on the ground and on a wall.
// npm install --no-save luau-web@1.5.1 && node tools/test-lock-on.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const state=await LuauState.createAsync()
for(const f of ['LockOn','HeroArm','BugView','Hero.client','ShiftLock.client'])state.loadstring(read(`src/client/${f}.luau`),f,true) // compiles
console.log((await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
CFrame.fromOrientation=function(x,y,z) return CFrame.Angles(0,y,0)*CFrame.Angles(x,0,0)*CFrame.Angles(0,0,z) end
CM.ToOrientation=function(c) return math.asin(math.clamp(-c.ZVector.Y,-1,1)),math.atan2(c.ZVector.X,c.ZVector.Z),0 end
local RaycastParams={new=function() return {} end}
local Enum={CameraType={Custom=1}}
local wall
local workspace={CurrentCamera={FieldOfView=70,ViewportSize=Vector2.new(1600,900),CameraType=1,CFrame=CFrame.new()},FindFirstChild=function() end,GetChildren=function() return {} end,Spherecast=function() end}
function workspace:Raycast(from,off) return if wall and off.X>0 then {Position=from+off*.3} else nil end
local clock=0
local os={clock=function() return clock end}
local BugView,liveBySlot={bugs={}},{}
function BugView.position(v) return v.pos end
${cut(read('src/client/BugView.luau'),'function BugView.current(v)','function BugView.look(v)')}
function BugView.look() return {radius=2} end
local game={GetService=function() return {Shared={Surfaces=2},LocalPlayer={GetAttribute=function() return nil end,GetNetworkPing=function() return .08 end}} end}
local script={Parent={BugView=1}}
local pile
local function require(m) return if m==2 then {pileOn=function() return pile end} else BugView end
local LockOn=(function()
${read('src/client/LockOn.luau')}
end)()
local root={Position=vec(),CFrame=CFrame.new()}
local far,near={id=-300,slot=5,layout={id=1},pos=vec(3,60,-100)},{id=2,pos=vec(14,60,-100)}
BugView.bugs={[-300]=far,[2]=near,[3]={id=3,ally=true,pos=vec(0,60,-100)},[4]={id=4,pos=vec(0,-60,100)}}
local way=vec(0,60,-100).Unit
local function pick() LockOn.clear() LockOn.toggle(vec(),way,root) return LockOn.step(vec(),0) end
assert(pick()==far.pos,"the one nearest the crosshair, not a friend")
LockOn.toggle(vec(),way,root) assert(not LockOn.step(vec(),0) and not LockOn.lead(vec(),100),"pressed again: lets go")
wall=true assert(pick()==nil,"nobody behind a wall") wall=nil pile=vec(1,20,-30) assert(pick()==nil,"nor behind a pile of the dead") pile=nil
BugView.bugs[-300]=nil assert(pick()==near.pos) BugView.bugs[2]=nil assert(pick()==nil,"nobody near the crosshair") BugView.bugs[2],BugView.bugs[-300]=near,far
-- flies straight by at a Fighter's pace; its record changes on the way
pick()
local v,DT=vec(138,0,0),1/60
local live={id=9,pos=far.pos}
for i=1,60 do clock+=DT
 if i==30 then live.pos=far.pos+vec(4) BugView.bugs[-300]=nil BugView.bugs[9]=live liveBySlot[1]={[5]=9} end
 local b=if i<30 then far else live b.pos=b.pos+v*DT assert(LockOn.step(vec(),DT)==b.pos,"holds on")
end
local aim=LockOn.lead(vec(),400)
local t=aim.Magnitude/400 -- how long the shot flies; it left .08+.1 behind what's drawn
assert((aim-(live.pos+v*(t+.18))).Magnitude<1,"meets it: "..(aim-(live.pos+v*(t+.18))).Magnitude)
assert((LockOn.lead(vec(),math.huge)-(live.pos+v*.18)).Magnitude<.5,"no flight, only the delay")
BugView.bugs[9]=nil assert(LockOn.step(vec(),DT)==nil and LockOn.lead(vec(),200)==nil,"dead: lets go")
BugView.bugs[2]=near pick() near.pos=vec(0,601,0) assert(LockOn.step(vec(),DT)==nil,"got away")
-- the camera, turned as ShiftLock does each frame
local HeroArm=(function()
${read('src/client/HeroArm.luau')}
end)()
local char={FindFirstChild=function() end}
local cam=workspace.CurrentCamera -- (targets within the 80 degrees up or down it can turn)
for _,up in {vec(0,1,0),vec(1,0,0)} do for _,y in {.3,.5} do for _,at in {vec(30,40,-60),vec(-40,5,60),vec(20,-10,70)} do
 HeroArm.reset() cam.CFrame=HeroArm.frame(char,root) HeroArm.tip(DT)
 if up.X==1 then HeroArm.up(up) end
 for i=1,240 do HeroArm.before() HeroArm.face(root,at,y,DT) cam.CFrame=HeroArm.frame(char,root,HeroArm.tip(DT)) end
 local q=cam.CFrame:PointToObjectSpace(at) local tan=math.tan(math.rad(35))
 local x,down=q.X/(-q.Z*tan),.5-q.Y/(-q.Z*2*tan)
 assert(q.Z<0 and math.abs(x)<.01 and math.abs(down-y)<.01,"under the crosshair "..x.." "..down.." for "..y)
end end end
return "Passed: locks on, leads and lets go"
`,'lock',true)())[0])
state.destroy()
