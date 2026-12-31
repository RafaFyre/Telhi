// Checks Revelation's capture points: where they stand (MegaLayout.points), how one is taken (Points.luau), and a front fought for on the
// real server code (Capture.luau with March.luau's troops), up to its sector falling; and their drawing (PointsView.luau) runs.
// npm install --no-save luau-web@1.5.1 && node tools/test-capture.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['src/client/Revelation.client.luau','src/server/Session.luau']) state.loadstring(read(f),f,true)
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=f=>`(function()\n${read(f)}\nend)()`
// the part of MegaMap.luau that counts troops, as it is
const mega=read('src/server/MegaMap.luau'),troops=mega.slice(mega.indexOf('function MegaMap.troops()'),mega.indexOf('-- Is a hero standing in one of'))
const [solo]=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local typeof=function(v) return if type(v)=="table" and v.X and v.Magnitude then "Vector3" else type(v) end
local script={Parent=setmetatable({},{__index=function(_,k) return k end})} local mods={} local function require(k) return assert(mods[k],k) end
local IM={} function IM:FindFirstChild(n) for _,k in self.kids do if k.Name==n then return k end end end function IM:WaitForChild(n) return self:FindFirstChild(n) end function IM:GetChildren() return table.clone(self.kids) end
function IM:GetAttribute(k) return self.at[k] end function IM:SetAttribute(k,v) self.at[k]=v end function IM:Destroy() self.Parent=nil end
local Instance={new=function(c) local p={} return setmetatable({kids={},at={},ClassName=c},{__index=function(_,k) return p[k] or IM[k] end,__newindex=function(s,k,v) if k=="Parent" then if p.Parent then table.remove(p.Parent.kids,table.find(p.Parent.kids,s)) end if v then table.insert(v.kids,s) end end p[k]=v end}) end}
local now=0 local workspace=Instance.new("Workspace") workspace.GetServerTimeNow=function() return now end
local player=Instance.new("Player") local pg=Instance.new("PlayerGui") pg.Name="PlayerGui" pg.Parent=player
local game={GetService=function(_,s) return if s=="Players" then {LocalPlayer=player} else {Shared=script.Parent} end}
local L=${mod('src/shared/MegaLayout.luau')} mods.MegaLayout=L
local March=${mod('src/shared/March.luau')} mods.March=March local Layout=L
-- the soldiers themselves are test-mega-army.mjs's: here each division stands where it's told to, whole
local function stand(army) for _,b in army.blocks do local s=b.spot or b.home b.army,b.x,b.z,b.there=true,s[1],s[2],true end return army end
local Points=${mod('src/shared/Points.luau')} mods.Points=Points
mods.Orders=${mod('src/shared/Orders.luau')}
-- places
for seed=1,40 do local layout=L.new(seed) for f=1,3 do for s=1,4 do local pts=L.points(layout,f,s) local x,z=L.middle(f,s) assert(#pts==3)
 for i,p in pts do assert(math.abs(p.X-x)<L.FRONT/2-3500 and p.Z==z and math.abs(p.Y-L.height(layout,p.X,p.Z))<1e-9)
  for _,k in layout.forts do assert((k.x-p.X)^2+(k.z-p.Z)^2>(L.FORTS[k.kind].X*.71+Points.RADIUS)^2,"a point in a fort") end end
 if seed==7 then for _,c in L.cover(layout,7,f,s) do for _,p in pts do assert((c.x-p.X)^2+(c.z-p.Z)^2>150^2,"cover on a point") end end end end end end
-- the rule
local none={attack=0,defend=0} local p=Points.new()
for _=1,100 do assert(not Points.step(p,none,{attack=99,defend=0},1)) end assert(p.take==0,"troops alone take nothing")
local t=0 repeat t+=1 until Points.step(p,{attack=2,defend=0},none,1) assert(t==Points.TIME and p.owner=="attack" and p.take==0,"two heroes: "..t)
p=Points.new() for _=1,20 do Points.step(p,{attack=2,defend=0},none,1) end local had=p.take Points.step(p,{attack=2,defend=2},none,1) assert(p.take==had,"even: it stands still") Points.step(p,{attack=2,defend=3},none,1) assert(p.take<had,"driven back")
for _=1,100 do Points.step(p,none,none,1) end assert(p.take==0,"whole again") Points.step(p,{attack=1,defend=0},{attack=5,defend=15},1) assert(p.take==0,"outnumbered")
-- a front, on the real troops
local layout=L.new(7) local MegaMap={Y=6000} local map={live={1,1,1}} local model=Instance.new("Model") model.Name="MegaMap" model.Parent=workspace
MegaMap.layout=function() return layout end MegaMap.live=function() return map.live end MegaMap.folder=function(n) local f=model:FindFirstChild(n) if not f then f=Instance.new("Folder") f.Name=n f.Parent=model end return f end
MegaMap.event=function(e) e.t=now March.event(map.army,e) stand(map.army) end
${troops}
mods.MegaMap=MegaMap
local C=${mod('src/server/Capture.luau')}
map.army=stand(March.new(layout,map.live,{attack={300,300,400},defend={300,500,200}})) C.open()
local pts=L.points(layout,1,1) local me={side="attack",at=pts[1]+Vector3.new(30,6003,0),owner="me"}
local first,second for s=1,400 do now=s local fallen,taken=C.step(1,{me},{}) assert(#fallen==0) for _,k in taken do assert(k.front==1 and k.side=="attack" and k.by[1]=="me") first=first or s end end
assert(first and first<250,"one hero with even troops takes a point: "..tostring(first))
local folder=model:FindFirstChild("Points") assert(#folder.kids==9)
local a2=folder:FindFirstChild("2A") assert(a2:GetAttribute("attack")>0 and a2:GetAttribute("defend")>a2:GetAttribute("attack"),"the cards' strength: "..a2:GetAttribute("attack").." "..a2:GetAttribute("defend"))
-- on the middle front he's outnumbered, until a general sends troops there
local mid=L.points(layout,2,1) me.at=mid[2]+Vector3.new(0,6003,0) for s=401,460 do now=s C.step(1,{me},{}) end assert(folder:FindFirstChild("2B"):GetAttribute("Take")==0)
local order={id=1,side="attack",front=2,at=mid[2],o={share=.2}} MegaMap.event({kind="order",id=1,order="capture",share=.2,side="attack",front=2,x=mid[2].X,z=mid[2].Z})
local won for s=461,700 do now=s local _,taken=C.step(1,{me},{order}) won=won or taken[1] and s end assert(won,"the order tips it")
-- a sector held whole falls; one ahead waits
local all={} for i=1,3 do for n=1,4 do table.insert(all,{side="attack",at=pts[i]+Vector3.new(n,6003,0),owner=i}) end end
local fell for s=701,900 do now=s local f=C.step(1,all,{}) if f[1] then fell=f[1] break end end assert(fell==1,"the sector falls") C.clear(1) map.live={2,1,1} March.event(map.army,{kind="push",t=now,live=map.live,delay=60}) C.step(1,{},{})
assert(folder:FindFirstChild("1A"):GetAttribute("Open")==false and folder:FindFirstChild("1A"):GetAttribute("Owner")=="defend" and #folder.kids==9,"the next sector's points, shut")
-- drawing
Color3={fromRGB=function(r,g,b) return {r,g,b} end} local any=setmetatable({},{__index=function(_,k) return k end}) Enum=setmetatable({},{__index=function() return any end}) UDim2={fromOffset=function() return 1 end,fromScale=function(x,y) return {x,y} end,new=function() return 1 end}
mods.Config={Flags={ally="ally",enemy="enemy"}} local texts={} mods.Ui={YELLOW=1,WHITE=2,INK=3,RED=4,text=function(p,s) local x=Instance.new("TextLabel") x.Text=s x.Parent=p table.insert(texts,x) return x end}
mods.Wind={fly=function() end}
local V=(function() local Color3,Enum,UDim2=Color3,Enum,UDim2 ${read('src/client/PointsView.luau')} end)()
player.Character={PrimaryPart={Position=mid[2]+Vector3.new(5,6003,0)}} local s={phase="assault",side="attack",live=map.live,front=2} V.step(s) local function says(w) for _,x in texts do if tostring(x.Text):find(w) then return true end end end
local function drawn() local n=0 for _,k in workspace.kids do if k.Name:find("^Point ") then n+=1 end end return n end
assert(drawn()==9 and says("MIDDLE FRONT, sector 1 of 4") and says("B is held"),"what the hero reads") local march=Instance.new("Configuration") march.Name="March" march.at={attackLeft=Vector3.new(1000,211500,0),defendLeft=Vector3.new(0,90000,0)} march.Parent=model V.step(s) assert(says("212k of yours, 90k of theirs"),"who is left") march.Parent=nil player.Character.PrimaryPart.Position=pts[1]+Vector3.new(0,6000,-13000) V.step(s) assert(says("waiting for the other fronts"))
V.step(nil) assert(drawn()==0,"left behind")
return first
`,'test',true)()
console.log(`Passed: points stand clear of forts and cover, are taken by heroes with troops behind them, and sectors fall; one hero alone had his first ${solo} s into the assault`)
