// Runs the marks and strikes of Revelation's generals (client/HiveArmies.luau) on a stand-in for Roblox: marks show for one side only, a strike
// fires at once, a bombardment once its shooters stand there, and nothing is left behind. (The soldiers are the server's: test-mega-army.mjs.)
// npm install --no-save luau-web@1.5.1 && node tools/test-hive-armies.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=f=>`(function()\n${read(f)}\nend)()`
const [shells]=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local Color3={} Color3.__index=Color3 function Color3.fromRGB(r,g,b) return setmetatable({r=r/255,g=g/255,b=b/255},Color3) end function Color3:Lerp(o,k) return setmetatable({r=self.r+(o.r-self.r)*k,g=self.g+(o.g-self.g)*k,b=self.b+(o.b-self.b)*k},Color3) end
local Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,v) return v end}) end})
local UDim2={fromOffset=function() end,fromScale=function() end}
local Random={new=function(n) local r=math.floor(n)%2147483646+1 local function f() r=r*48271%2147483647 return r/2147483647 end f() return {NextNumber=function() return f() end,NextInteger=function(_,a,b) return a+math.floor(f()*(b-a+.999)) end} end}
local alive=0 local IM={}
function IM:FindFirstChild(n) for _,k in self.kids do if k.Name==n then return k end end end function IM:GetAttribute(k) return self.at[k] end function IM:GetAttributes() return table.clone(self.at) end function IM:SetAttribute(k,v) self.at[k]=v end
function IM:Destroy() if not self.gone then rawset(self,"gone",true) alive-=1 self.Parent=nil for _,k in table.clone(self.kids) do k:Destroy() end end end
local Instance={new=function(c) alive+=1 local p={} return setmetatable({kids={},at={},ClassName=c},{__index=function(_,k) return p[k] or IM[k] end,__newindex=function(s,k,v) if k=="Parent" then if p.Parent then table.remove(p.Parent.kids,table.find(p.Parent.kids,s)) end if v then table.insert(v.kids,s) end end p[k]=v end}) end}
local workspace=Instance.new("Workspace") workspace.BulkMoveTo=function(_,parts,cf) assert(#parts==#cf) for i,p in parts do p.CFrame=cf[i] end end
local player=Instance.new("Player") local body={PrimaryPart={Position=Vector3.new()}} player.Character=body
local shells=0
local mods={Config={Flags={}},TurtleModel={},HiveBattle={shell=function(a,b,t0,t1,s) assert(t1>t0 and a.Y>5990 and b.Y>=6000 and s>0) shells+=1 end},Ui={YELLOW=Color3.fromRGB(255,220,60),text=function(p) local t=Instance.new("TextLabel") t.Parent=p return t end}}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})} local Shared=script.Parent
local function require(k) return mods[k] end
local game={GetService=function(_,s) return if s=="Players" then {LocalPlayer=player} else {Shared=Shared} end}
local typeof=type
mods.MegaLayout=${mod('src/shared/MegaLayout.luau')}
mods.Orders=${mod('src/shared/Orders.luau')}
local H=${mod('src/client/HiveArmies.luau')}
local L=mods.MegaLayout
local folder=workspace.kids[1] local empty=alive
local map=Instance.new("Model") map.at={Seed=7,Ground=6000} local c=Instance.new("Configuration") c.Name="March"
c.at={} c.Parent=map
local hulls={} for i,p in L.posts({1,1,1}) do hulls[i]={cf=L.hull(i<=5,p,p,1)+Vector3.new(0,6000,0)} end
local events=0 local function event(e) events+=1 local x=Instance.new("Configuration") x.Name=tostring(events) x.at=e x.Parent=c end
local now=100 local function run(seconds) for _=1,seconds//.2 do now+=.2 H.step(map,now,hulls) end end
player.at.Revelation="attack"
event{kind="order",id=1,order="bombard",share=.3,side="attack",front=1,x=-20000,z=18500,t=now,ends=now+180,by="A"} event{kind="order",id=2,order="artillery",share=0,side="attack",front=1,x=-20000,z=17000,t=now,ends=now+20,by="A"}
event{kind="order",id=3,order="bomb",share=0,side="defend",front=1,x=-20000,z=20000,t=now,ends=now+20,by="B"} run(25) local two=shells assert(two>70 and two<100,"two strikes: "..two)
local marks=0 for _,k in folder.kids do if k.kids[1] and k.kids[1].ClassName=="BillboardGui" then marks+=1 end end assert(marks==2,"only your side's orders are marked: "..marks)
event{kind="end",id=2,t=now} event{kind="end",id=3,t=now} run(20) assert(shells==two,"the ring isn't there yet, and shoots")
event{kind="ready",id=1,t=now} run(60) assert(shells>two+20,"the ring bombards: "..shells) event{kind="end",id=1,t=now} run(1) assert(#folder.kids==0,"a mark outlives its order")
event{kind="order",id=4,order="capture",share=.2,side="attack",front=2,x=0,z=18500,t=now,ends=now+99,by="A"} run(1) assert(#folder.kids==1)
c.Parent=nil H.step(map,now,hulls) assert(#folder.kids==0,"left behind: "..#folder.kids) c:Destroy() assert(alive<=empty+1,"kept: "..alive-empty)
return shells
`,'test',true)()
console.log(`Passed: orders are marked for their own side, strikes and the ring's bombardment fire: ${shells} shells`)
