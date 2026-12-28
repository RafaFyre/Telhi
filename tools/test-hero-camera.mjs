// Checks where HeroArm puts heroes on the screen: second quarter from the left, three fifths of the height, also with a wall behind.
// npm install --no-save luau-web@1.5.1 && node tools/test-hero-camera.mjs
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
local RaycastParams={new=function() return {} end}
local wall,unseen
local wide=0
local workspace={CurrentCamera={FieldOfView=70}}
function workspace:Spherecast(_,_,arm,p)
 if unseen and not table.find(p.FilterDescendantsInstances,unseen) then return {Instance=unseen,Distance=.1} end
 return if wall and wall<arm.Magnitude then {Instance={Transparency=0},Distance=wall} else nil
end
local HeroArm=(function()
${read('src/client/HeroArm.luau')}
end)()
local seen=0
for _,aspect in {16/9,4/3,21/9} do for _,h in {3.7,5.2,8.8,10.7} do for _,yaw in {0,1,-2.5} do
 workspace.CurrentCamera.ViewportSize=Vector2.new(1000*aspect,1000)
 local char={FindFirstChild=function() return {GetAttribute=function(_,k) return if k=="Height" then h else wide end} end}
 local root={CFrame=CFrame.new(20,3,-7)*CFrame.Angles(0,yaw,0)}
 local function at(cam,y) local q=cam:PointToObjectSpace(vec(20,y,-7)) local t=math.tan(math.rad(35)) return .5+q.X/(-q.Z*2*t*aspect),.5-q.Y/(-q.Z*2*t) end
 wall,unseen=nil,{Transparency=1}
 local cam=HeroArm.frame(char,root)
 local x,top=at(cam,h) local _,foot=at(cam,0)
 assert(x>.3 and x<.45,"across "..x) assert(foot-top>.54 and foot-top<.66,"tall "..foot-top) assert(top>.12 and foot<.88,"in the middle "..top.." "..foot)
 assert(cam.Position.Y>h/2 and cam.LookVector.Y<0 and cam.LookVector:Dot(root.CFrame.LookVector)>.9,"behind and above")
 -- turned right round it: as far off, and its middle in the same place
 local mid=vec(20,h/2,-7) local mx,my=at(cam,h/2)
 for _,turn in {CFrame.Angles(0,2,0),CFrame.fromOrientation(-1.2,-1,0),CFrame.fromOrientation(.5,3,0)} do
  local c=HeroArm.frame(char,root,turn) local a,b=at(c,h/2)
  assert(math.abs(a-mx)<1e-6 and math.abs(b-my)<1e-6 and math.abs((c.Position-mid).Magnitude-(cam.Position-mid).Magnitude)<1e-6,"orbits")
 end
 wall=2 local c=HeroArm.frame(char,root) local a,b=at(c,h/2)
 assert(math.abs((c.Position-mid).Magnitude-2)<1e-6 and math.abs(a-mx)<1e-6 and math.abs(b-my)<1e-6,"against a wall")
 seen+=1
end end end
-- a wide one (Kett) stays in its quarter
for _,aspect in {16/9,4/3,21/9} do
 wall,unseen,wide=nil,nil,6.4 workspace.CurrentCamera.ViewportSize=Vector2.new(1000*aspect,1000)
 local char={FindFirstChild=function() return {GetAttribute=function(_,k) return if k=="Height" then 5.7 else wide end} end}
 local cam=HeroArm.frame(char,{CFrame=CFrame.new(0,3,0)})
 local function at(x) local q=cam:PointToObjectSpace(vec(x,2.85,0)) return .5+q.X/(-q.Z*2*math.tan(math.rad(35))*aspect) end
 assert(at(-3.2)>.24 and at(3.2)<.51 and at(3.2)-at(-3.2)<.251,"wide "..at(-3.2).." "..at(3.2))
end
return "Passed: "..seen.." views of heroes are framed as they should be"
`,'camera',true)())[0])
state.destroy()
