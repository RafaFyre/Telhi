// Hero swings: the real arm code (BugAnim) played on each weapon's moves (Swings.luau), left and right handed. As a swing
// connects, the weapon is out straight ahead with the arm joined up, and it goes the way its trail does.
// npm install --no-save luau-web@1.5.1 && node tools/test-swings.mjs [folder to write a picture of each swing to]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const anim=read('client/BugAnim.client')
const gear='local Gear={}\nGear.classes = {'+read('shared/Gear').split('Gear.classes = {')[1].split('-- on: the part it goes over')[0]+'\nreturn Gear'
const state=await LuauState.createAsync()
for(const f of ['client/BugAnim.client','client/Hero.client','server/Main.server','server/AiHeroes','server/Abilities','shared/Swings'])state.loadstring(read(f),f,true) // compiles
const out=await state.loadstring(`
local typeof=type
local Color3={fromRGB=function() return {} end}
local V V={__add=function(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end,__sub=function(a,b) return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end,__unm=function(a) return a*-1 end,
 __mul=function(a,b) if type(a)=="number" then a,b=b,a end if type(b)=="number" then return Vector3.new(a.X*b,a.Y*b,a.Z*b) end return Vector3.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z) end,__div=function(a,b) return a*(1/b) end}
Vector3={new=function(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end}
local M={Dot=function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end,Cross=function(a,b) return Vector3.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end,Lerp=function(a,b,k) return a+(b-a)*k end}
V.__index=function(s,k) if k=="Magnitude" then return math.sqrt(s:Dot(s)) elseif k=="Unit" then return s/s.Magnitude end return M[k] end
Vector3.zero,Vector3.xAxis,Vector3.yAxis,Vector3.zAxis,Vector3.one=Vector3.new(),Vector3.new(1),Vector3.new(0,1),Vector3.new(0,0,1),Vector3.new(1,1,1)
-- a CFrame: its place and its three axes
local C={} CFrame={} local function frame(p,x,y,z) return setmetatable({Position=p,XVector=x,YVector=y,ZVector=z},C) end
local X,Y,Z=Vector3.xAxis,Vector3.yAxis,Vector3.zAxis
local function rot(c,v) return c.XVector*v.X+c.YVector*v.Y+c.ZVector*v.Z end
C.__mul=function(a,b) if getmetatable(b)==V then return a.Position+rot(a,b) end return frame(a.Position+rot(a,b.Position),rot(a,b.XVector),rot(a,b.YVector),rot(a,b.ZVector)) end
C.__add=function(a,v) return frame(a.Position+v,a.XVector,a.YVector,a.ZVector) end
C.__index=function(s,k)
 if k=="Rotation" then return frame(Vector3.zero,s.XVector,s.YVector,s.ZVector)
 elseif k=="VectorToWorldSpace" then return rot
 elseif k=="Inverse" then return function(c) local x,y,z=c.XVector,c.YVector,c.ZVector local r=frame(Vector3.zero,Vector3.new(x.X,y.X,z.X),Vector3.new(x.Y,y.Y,z.Y),Vector3.new(x.Z,y.Z,z.Z)) return r+rot(r,c.Position*-1) end end end
CFrame.new=function(x,y,z) return frame(if type(x)=="table" then x else Vector3.new(x,y,z),X,Y,Z) end
CFrame.identity=CFrame.new()
CFrame.fromAxisAngle=function(u,t) u=u.Unit local c,s=math.cos(t),math.sin(t) local function r(v) return v*c+u:Cross(v)*s+u*(u:Dot(v)*(1-c)) end return frame(Vector3.zero,r(X),r(Y),r(Z)) end
CFrame.fromRotationBetweenVectors=function(a,b) local u=a:Cross(b) if u.Magnitude<1e-9 then return CFrame.identity end return CFrame.fromAxisAngle(u,math.atan2(u.Magnitude,a:Dot(b))) end
local v=CFrame.fromRotationBetweenVectors(X,Z)*X assert((v-Z).Magnitude<1e-9)

local script={Parent={Walk="Walk",Mace="Mace",Gear="Gear",Config="Config"}}
local Config={AttackWindup=0.2,Hero={cooldown=0.6}}
local loaded={Config=Config}
local function require(n) return loaded[n] end
loaded.Walk=(function() ${read('shared/Walk')} end)()
loaded.Mace=(function() ${read('shared/Mace')} end)()
loaded.Gear=(function() ${gear} end)()
local Swings=(function() ${read('shared/Swings')} end)()
local Mace=loaded.Mace
local smooth=function(x) x=math.clamp(x,0,1) return x*x*(3-2*x) end
${cut(anim,'-- The turn that takes one direction to another.\n','local GRIP =')}
${cut(anim,'local MACE_POLE','\n')}
local function ends(s,_) return s.at,s.tip end
-- the arm t seconds into a swing: its shoulder, elbow, hand and the weapon's tip
local function play(c,mace,at,grip)
 local a,now,cf,pose,held,level={swingAt=0,mace=mace},at,CFrame.new(),nil,0,CFrame.identity
 local blow,cocked=Mace.at(mace.move,at),smooth(at/mace.move.cock)
 local swung=mace.arms~=nil
 local upperCF,lowerCF=CFrame.identity,CFrame.identity
${cut(anim,'			local maceCF, slide = nil, Vector3.zero','			local side = math.sign(c.pivot.X)\n			local to =')}
 assert(maceCF,"the arm swings")
 local hand=lowerCF*c.tip
 assert((lowerCF*c.elbow-upperCF*c.elbow).Magnitude<1e-6 and (upperCF*c.pivot-c.pivot).Magnitude<1e-6 and (maceCF*c.tip-hand).Magnitude<1e-6,"the arm stays joined")
 return {c.pivot,upperCF*c.elbow,hand,if c.point then maceCF*(c.tip+c.point*1.7) else hand}
end
local paths,n={},0
for name,s in Swings.list do
 for i,move in s.moves or {} do
  for _,side in {1,-1} do
   local p=Vector3.new(.5*side,2.4,0) local e=p+Vector3.new(.4*side,-.85,-.2).Unit*.55 local h=e+Vector3.new(.2*side,-.1,-1).Unit*.65
   local c={kind="weapon",pivot=p,elbow=e,tip=h,upper={},lower={at=e,tip=h},point=if name=="Sword" then Vector3.new(0,.95,-.3).Unit else nil}
   local function at(t) return play(c,{move=move,arms={[c]=true}},t) end
   local tip=at(math.max(s.hit,.05))[4]-p
   assert(-tip.Z>.9*tip.Magnitude,name.." points ahead as it connects")
   if s.arc and s.arc>0 then assert((at(s.hit-.03)[4].X-at(s.hit+.03)[4].X)*move.side*side>0,name.." goes with its trail") end
   for k=0,10 do local r=at(move.time*k/10.01) table.insert(paths,name..i..(if side>0 then "R" else "L")) for _,q in r do table.insert(paths,q.X) table.insert(paths,q.Y) table.insert(paths,q.Z) end end
   n+=1
  end
 end
end
return "Passed: "..n.." swings, right and left handed",table.concat(paths,",")
`,'swings',true)()
console.log(out[0])
if(process.argv[2]){ // each swing from above (it faces up) and from its right (it faces right), windup light to follow-through dark
 const rows=out[1].split(','),by={}
 for(let i=0;i<rows.length;i+=13)(by[rows[i]]??=[]).push(rows.slice(i+1,i+13).map(Number))
 let svg='',y=0
 for(const [name,fs_] of Object.entries(by)){
  svg+=`<text x="5" y="${y+15}">${name}</text>`
  fs_.forEach((f,k)=>{const p=[0,3,6,9].map(j=>f.slice(j,j+3)),c=`hsl(${220-k*22},80%,45%)`
   for(const g of [p.map(q=>[130+q[0]*32,y+115+q[2]*32]),p.map(q=>[320-q[2]*32,y+150-q[1]*32])])svg+=`<polyline points="${g.slice(0,3)}" fill="none" stroke="${c}" stroke-width="3"/><polyline points="${g.slice(2)}" fill="none" stroke="${c}"/>`})
  y+=165}
 fs.writeFileSync(process.argv[2]+'/swings.svg',`<svg xmlns="http://www.w3.org/2000/svg" width="460" height="${y}"><rect width="100%" height="100%" fill="white"/>${svg}</svg>`)
}
state.destroy()
