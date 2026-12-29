// Runs the drawing of Revelation's armies (client/HiveArmies.luau) on a stand-in for Roblox: what's near is rows of soldiers and real beasts,
// what's far is flat blocks, marks show for one side only, strikes fire, and nothing is left behind.
// npm install --no-save luau-web@1.5.1 && node tools/test-hive-armies.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=f=>`(function()\n${read(f)}\nend)()`
const [stood,shells]=await state.loadstring(`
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
local names={"Bearer","Ant","Shooter"} local line={} for i,n in names do line[i]={name=n,ranged=n=="Shooter"} end
local crowds,shells,rigsMade={},0,0
local mods={BugNet={kindOf={Bearer=1,Ant=2,Shooter=3},STATE={marching=1,holding=4}},Config={Flags={ally=Color3.fromRGB(40,90,220),enemy=Color3.fromRGB(190,30,30)}},
 Sides={byId={ant={line=line},redant={line=line}},pick=function(_,l) assert(#l>0) return l[#l] end},
 TurtleModel={fortress=function() rigsMade+=1 local m=Instance.new("Model") local p=Instance.new("Part") p.Parent=m return m,{},{parts={p},pose=function(base,out,t,d,moving) assert(d==d and (moving==0 or moving==1)) out[1]=base end} end},
 BugView={crowds=crowds},HiveBattle={shell=function(a,b,t0,t1,s) assert(t1>t0 and a.Y>5990 and b.Y>=6000 and s>0) shells+=1 end},Ui={YELLOW=Color3.fromRGB(255,220,60),text=function(p) local t=Instance.new("TextLabel") t.Parent=p return t end}}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})} local Shared=script.Parent
local function require(k) return mods[k] end
local game={GetService=function(_,s) return if s=="Players" then {LocalPlayer=player} else {Shared=Shared} end}
local typeof=type
mods.MegaLayout=${mod('src/shared/MegaLayout.luau')}
mods.March=${mod('src/shared/March.luau')}
mods.Orders=${mod('src/shared/Orders.luau')}
mods.Fight=${mod('src/shared/Fight.luau')}
local H=${mod('src/client/HiveArmies.luau')}
local L,M=mods.MegaLayout,mods.March
local folder=workspace.kids[1] local empty=alive
local map=Instance.new("Model") map.at={Seed=7,Ground=6000} local c=Instance.new("Configuration") c.Name="March"
c.at={attack=Vector3.new(400,300,300),defend=Vector3.new(500,200,200),live=Vector3.new(1,1,1),start=100} c.Parent=map
local hulls={} for i,p in L.posts({1,1,1}) do hulls[i]={cf=L.hull(i<=5,p,p,1)+Vector3.new(0,6000,0)} end
local events=0 local function event(e) events+=1 local x=Instance.new("Configuration") x.Name=tostring(events) x.at=e x.Parent=c end
local now=100 local eye=Vector3.new(-13500,6060,24300)
local function run(seconds,step) for _=1,seconds//step do now+=step H.step(map,now,eye,hulls,false) end end
player.at.Revelation="attack" run(70,1) run(60,.2)
local n,rich,real=0,0,0 for k in crowds do if k.count>0 then n+=1 assert(k.count==1000 and k.cf and k.kind) rich+=if k.most==10 then 1 else 0 end end
assert(n>12 and n<=48+16 and rich==12,"near blocks as soldiers: "..n.." "..rich) assert(rigsMade>=1 and rigsMade<=9,"real beasts "..rigsMade)
eye=Vector3.new(-20000,9000,24000) event{kind="order",id=1,order="bombard",share=.3,side="attack",front=1,x=-20000,z=18500,t=now,ends=now+180,by="A"} event{kind="order",id=2,order="artillery",share=0,side="attack",front=1,x=-20000,z=17000,t=now,ends=now+20,by="A"}
event{kind="order",id=3,order="bomb",share=0,side="defend",front=1,x=-20000,z=20000,t=now,ends=now+20,by="B"} run(25,.2) assert(shells>70 and shells<100,"two strikes: "..shells)
local marks=0 for _,k in folder.kids do if k:FindFirstChild("BillboardGui") or (k.kids[1] and k.kids[1].ClassName=="BillboardGui") then marks+=1 end end assert(marks==2,"only your side's orders are marked: "..marks)
event{kind="end",id=2,t=now} event{kind="end",id=3,t=now} run(130,.2) assert(shells>160,"the ring bombards: "..shells)
event{kind="push",live=Vector3.new(2,1,1),delay=60,t=now} run(200,.2) for k in crowds do assert(k.count==0,"soldiers drawn with nobody near") crowds[k]=nil end
event{kind="end",id=1,t=now} run(120,.2)
local out={} for _,k in folder.kids do if k.ClassName=="Part" then local p,s=k.CFrame.Position,k.Size assert(p.X==p.X and p.Y>5990) table.insert(out,"x") end end assert(#out>1700,"everyone out: "..#out)
-- the server's word on who fights, how many are left and who fell
local men={} for i=1,2000 do men[i]="Z" end men[1]="A" men[40]="m" c.at.men=table.concat(men) event{kind="fight",dead="1,2,3,40",seen="",t=now} run(4,.2)
local n=0 for _,k in folder.kids do if k.ClassName=="Part" then n+=1 end end assert(n<#out,"the fallen still stand")
c.Parent=nil H.step(map,now,eye,hulls,false) assert(#folder.kids==0,"left behind: "..#folder.kids) c:Destroy() assert(alive<=empty+1,"kept: "..alive-empty)
return #out,shells
`,'test',true)()
console.log(`Passed: the armies are drawn near and far, their orders marked and their strikes fired; ${stood} parts standing, ${shells} shells`)
