// Walks a hero up a wall, onto its roof, and down again, then up a war beast's leg to its deck as it walks and turns, with the real surfaces, stepping and camera arm: the camera swings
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
local deck,beast -- the beast's floor and its body, once there is one
function workspace:Raycast(o,d,params) -- the home's near wall and roof, and the ground
 if params and params.RespectCanCollide then
  if not deck then return nil end
  local top=deck.CFrame.Position.Y+deck.Size.Y/2 local l=deck.CFrame:PointToObjectSpace(o)
  if o.Y<top or o.Y+d.Y>top or math.abs(l.X)>deck.Size.X/2 or math.abs(l.Z)>deck.Size.Z/2 then return nil end
  return {Position=vec(o.X,top,o.Z),Normal=vec(0,1,0),Instance=deck}
 end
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
loaded.Scale=(function()
${read('src/shared/Scale.luau')}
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
local turned,slidMost=spun,slid
-- a beast out on the ground, walking and turning: into its leg, up, over the belly's edge and onto the deck on its back
local Scale=loaded.Scale
local function piece(group,cf,half,round) return {group=group,cf=cf,rest=cf,half=half,round=round} end
local hide={piece("leg",CFrame.new(6,6,0),vec(2,7,2)),piece("body",CFrame.new(0,15,0),vec(10,5,14),true),piece("body",CFrame.new(0,19,0),vec(6,1,8))}
local base=CFrame.new(200,0,0) local rig={unit=5,hide=hide,motions={}} beast={rig=rig,base=setmetatable({},{__index=function(_,k) return if k=="Position" then base.Position else base end}),model={}}
local swing=0 local function pose() rig.motions.body=base rig.motions.leg=base*CFrame.new(0,0,math.sin(swing)*2) if deck then deck.CFrame=base*CFrame.new(0,19,0) end end
deck={Name="Deck",Size=vec(12,2,16),CFrame=base} pose() Scale.beasts[1]=beast
local function walk() swing+=DT*3 base=base*CFrame.Angles(0,DT*.3,0)*CFrame.new(0,0,-DT*6) pose() frame() end
cam.CFrame=CFrame.fromOrientation(0,math.rad(90),0) HeroArm.reset() rootProps.CFrame=CFrame.new(212,3,0)*CFrame.Angles(0,math.rad(90),0) hum.FloorMaterial="Grass" rootProps.AssemblyLinearVelocity=vec()
move=vec(0,0,-1) for _=1,60 do frame() if attrs.Climbing then break end end
assert(attrs.Climbing and height()<6,"walking into its leg gets on it")
for _=1,20 do walk() end
-- standing still on the leg he is carried with it
move=vec() local on=rig.motions.leg:PointToObjectSpace(root.Position) for _=1,30 do walk() end local since=base.Position for _=1,120 do walk() end
assert(attrs.Climbing and (base.Position-since).Magnitude>8 and (rig.motions.leg:PointToObjectSpace(root.Position)-on).Magnitude<2,"carried with the leg: "..(rig.motions.leg:PointToObjectSpace(root.Position)-on).Magnitude)
move=vec(0,0,-1) local up=false
for _=1,600 do walk() assert(height()>=.99,"never under the ground") if not attrs.Climbing then up=true break end end
assert(up and math.abs(height()-23)<.05,"onto the deck, upright: "..height()) assert(math.abs(root.CFrame.UpVector.Y-1)<1e-6)
move=vec() for _=1,10 do frame() end assert(not attrs.Climbing,"and he walks there")
-- from a leg, a jump throws him off, and a beast that's gone lets go of him
for _,gone in {false,true} do
 HeroArm.reset() cam.CFrame=CFrame.lookAt(vec(),-base.RightVector) rootProps.CFrame=CFrame.new((base*CFrame.new(12,3,0)).Position) move=vec(0,0,-1) for _=1,60 do frame() if attrs.Climbing then break end end
 assert(attrs.Climbing,"on again") for _=1,10 do frame() end
 if gone then Scale.beasts[1]=nil else hum.Jump=true end frame() assert(not attrs.Climbing) if not gone then assert(rootProps.AssemblyLinearVelocity.Magnitude>5) end
end
return ("Passed: a beast's leg to its deck as it walks; up, along, down and over a wall; the camera turned at most %.1f degrees and moved %.2f studs a frame"):format(math.deg(turned),slidMost)
`,'climb',true)())[0])
state.destroy()
