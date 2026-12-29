// Walks a hero up a wall, onto its roof, and down again, with the real surfaces, stepping and camera arm: the camera swings
// over without a jump, forward is always up, and it climbs as fast as it walks.
// npm install --no-save luau-web@1.5.1 && node tools/test-hero-climb.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const state=await LuauState.createAsync()
console.log((await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
CFrame.fromOrientation=function(x,y,z) return CFrame.Angles(0,y,0)*CFrame.Angles(x,0,0)*CFrame.Angles(0,0,z) end
CM.ToOrientation=function(c) return 0,math.atan2(c.ZVector.X,c.ZVector.Z),0 end
C.__eq=function(a,b) return a.Position==b.Position and a.XVector==b.XVector and a.YVector==b.YVector and a.ZVector==b.ZVector end
local typeof=function(v) return if getmetatable(v)==V then "Vector3" else type(v) end
local Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,n) return k.."."..n end}) end})
local RaycastParams={new=function() return {} end}
local BOX={cf=CFrame.new(0,8,0),size=vec(20,16,20)} -- the home it climbs; its near wall is at z = 10
local workspace={CurrentCamera={FieldOfView=70,ViewportSize=Vector2.new(1600,900),CameraType="CameraType.Custom",CFrame=CFrame.fromOrientation(math.rad(-20),0,0)},Terrain={}}
function workspace:FindFirstChild() return nil end
function workspace:Spherecast() return nil end
function workspace:Raycast(o,d) -- the home's near wall and roof, and the ground
 local best
 local function plane(p,n) local s=d:Dot(n) if s<0 then local t=(p-o):Dot(n)/s local at=o+d*t if t>=0 and t<=1 and (n.Y==0 and at.Y>0 and at.Y<16 and math.abs(at.X)<10 or n.Y==1 and (p.Y==0 or math.abs(at.X)<10 and math.abs(at.Z)<10)) and not (best and best.t<t) then best={t=t,Position=at,Normal=n} end end end
 plane(vec(0,0,10),vec(0,0,1)) plane(vec(0,16,0),vec(0,1,0)) plane(vec(),vec(0,1,0))
 return best
end
local loaded={}
loaded.Hills={} loaded.Config={Clash={widthMultiplier=1}} loaded.Keywords={climbs=function() return true end} loaded.Heroes={active=function() end}
local shared=setmetatable({},{__index=function(_,k) return k end})
local script={Parent=shared}
local move,keys=vec(),{GetMoveVector=function() return nil end}
keys.GetMoveVector=function() return move end
local step
local attrs={Mode="Onslaught"}
local player={GetAttribute=function(_,k) return attrs[k] end}
player.WaitForChild=function() return {WaitForChild=function() return "Controls" end} end
loaded.Controls={GetControls=function() return keys end}
local services={Players={LocalPlayer=player},ReplicatedStorage={Shared=shared,WaitForChild=function() return {FireServer=function() end} end},RunService={Stepped={Connect=function(_,f) step=f end}}}
local game={GetService=function(_,s) return services[s] end}
local function require(id) return loaded[id] end
local Instance={new=function() return {Destroy=function(s) s.gone=true end} end}
loaded.Surfaces=(function()
${read('src/shared/Surfaces.luau')}
end)()
loaded.Climb=(function()
${read('src/shared/Climb.luau')}
end)()
loaded.HeroArm=(function()
${read('src/client/HeroArm.luau')}
end)()
local Surfaces,HeroArm=loaded.Surfaces,loaded.HeroArm
Surfaces.build({BOX},{cf=CFrame.new(0,-.5,0),size=vec(120,1,120)},true,nil)
local made={}
Instance.new=function(c) local i={Destroy=function() made[c]=nil end} made[c]=i return i end
local rootProps={CFrame=CFrame.new(0,3,20),Size=vec(2,2,2)}
local root=setmetatable({},{__index=function(_,k) if k=="Position" then return rootProps.CFrame.Position end return rootProps[k] end,__newindex=rootProps})
local hum={Health=100,WalkSpeed=16,AutoRotate=false,GetAttribute=function() end,ChangeState=function() end}
local body={GetAttribute=function(_,k) return if k=="Height" then 5 else 0 end}
local char={Parent=workspace,SetAttribute=function(_,k,v) attrs[k]=v end,FindFirstChildOfClass=function() return hum end,FindFirstChild=function(_,n) return if n=="HeroBody" then body else root end}
player.Character=char
;(function()
${read('src/client/HeroClimb.client.luau')}
end)()
local cam,DT=workspace.CurrentCamera,1/60
local spun,slid,climbed,seconds=0,0,0,0
local function frame(first)
 local shown,was=cam.CFrame,root.Position
 HeroArm.before()
 local look=cam.CFrame.LookVector
 if not made.AlignPosition then -- on foot: Roblox's controls and camera only know upright
  local f=vec(look.X,0,look.Z).Unit
  rootProps.CFrame=CFrame.lookAt(root.Position+(f*-move.Z+f:Cross(vec(0,1,0))*move.X)*hum.WalkSpeed*DT,root.Position+f*1000)
 end
 cam.CFrame=CFrame.lookAt(vec(),look)
 cam.CFrame=HeroArm.frame(char,root,HeroArm.tip(DT))
 if not first then
  local _,a=(shown.Rotation:Inverse()*cam.CFrame.Rotation):ToAxisAngle()
  spun,slid=math.max(spun,math.abs(a)),math.max(slid,(cam.CFrame.Position-shown.Position).Magnitude)
 end
 step(0,DT)
 if made.AlignPosition then rootProps.CFrame=made.AlignOrientation.CFrame.Rotation+made.AlignPosition.Position end
end
frame(true)
-- hold forward: over the ground, up the wall
move=vec(0,0,-1)
local function height() return root.Position.Y end
for _=1,90 do frame() if attrs.Climbing then break end end
assert(attrs.Climbing,"walking into the wall gets on it")
for _=1,20 do frame() end
local y=height() for _=1,20 do frame() end
assert(math.abs((height()-y)/(20*DT)-16)<.2,"climbs at walking speed, not "..(height()-y)/(20*DT))
assert(cam.CFrame.UpVector.Z>.8 and cam.CFrame.LookVector.Y>.8,"the wall is the camera's floor, and it looks up it")
assert(root.CFrame.UpVector.Z>.99 and root.CFrame.LookVector.Y>.99,"so is it the hero's")
-- a mouse turn on the wall, then back down to the ground, facing the wall
move=vec() for _=1,30 do frame() end
local rest=cam.CFrame for _=1,30 do frame() end
assert((cam.CFrame.Position-rest.Position).Magnitude<1e-3 and cam.CFrame.LookVector:Dot(rest.LookVector)>.99999,"standing on a wall, the camera is still")
move=vec(1,0,0) local x=root.Position.X y=height() for _=1,20 do frame() end
assert(root.Position.X-x>5 and math.abs(height()-y)<.01,"right is right")
move=vec(0,0,1) for _=1,90 do frame() if not attrs.Climbing then break end end
assert(not attrs.Climbing and math.abs(height()-3)<.01 and root.Position.Z>11,"back is down, to the ground, clear of the wall")
move=vec() for _=1,60 do frame() end
assert(cam.CFrame.UpVector.Y>.9 and math.abs(cam.CFrame.RightVector.Y)<1e-6 and cam.CFrame.LookVector.Z<-.9,"the camera is upright again, looking the way it did")
-- up again and over the top
move=vec(0,0,-1) local wall=false
for _=1,150 do frame() wall=wall or attrs.Climbing if wall and not attrs.Climbing then break end end
assert(wall and not attrs.Climbing and math.abs(height()-19)<.01 and root.Position.Z<9.1,"up onto the roof")
for _=1,30 do frame() end
assert(not attrs.Climbing and root.Position.Z<4,"and on over it")
assert(cam.CFrame.UpVector.Y>.9 and math.abs(cam.CFrame.RightVector.Y)<.01,"upright on the roof")
assert(spun<math.rad(16) and slid<2,"no jumps: "..math.deg(spun).." degrees, "..slid.." studs in a frame")
return ("Passed: up, along, down and over a wall; the camera turned at most %.1f degrees and moved %.2f studs a frame"):format(math.deg(spun),slid)
`,'climb',true)())[0])
state.destroy()
