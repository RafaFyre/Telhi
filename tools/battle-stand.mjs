// The real combat code (Bugs, Blocks, Field, Flight, Nav, Clash and all of src/shared) running together outside Roblox, on a stand-in engine with its own clock.
// stand(test, name) runs `test`, Luau that has: req(name) (a module, real unless it's in FAKE), run(seconds, each) (the server's loop: Main.server.luau's
// Heartbeat, 20 a second; SEED=n for other luck), now(), cpu() (real seconds), part(), body(at, hp), players, packets (what Bugs.send sent, by player).
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const film=read('tools/film-hero.mjs'),vectors=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
export async function stand(test,name){
 const state=await LuauState.createAsync()
 try{
  const mods=[]
  for(const dir of ['shared','server'])for(const f of fs.readdirSync(new URL('../src/'+dir,import.meta.url)))if(/^[A-Za-z]+\.luau$/.test(f))
   mods.push(`sources[${JSON.stringify(f.slice(0,-5))}]=sources[${JSON.stringify(f.slice(0,-5))}] or function(script) ${read(`src/${dir}/${f}`).replace(/^export type/gm,'type')}\nend`)
  const source=`
local Vector3,CFrame,Vector2
${vectors}
do local lookAlong=CFrame.lookAt CFrame.lookAt=function(a,b,up) if (a-b).Magnitude<1e-9 then return CFrame.new(a) end return lookAlong(a,b,up) end
C.__eq=function(a,b) return a.Position==b.Position and a.XVector==b.XVector and a.YVector==b.YVector and a.ZVector==b.ZVector end
Vector3.FromNormalId=function() return Vector3.yAxis end end
local realOs,time0=os,1000 local clock=time0 local function cpu() return realOs.clock() end
local os=setmetatable({clock=function() return clock end,time=function() return clock//1 end},{__index=realOs})
local type0=type
local typeof=function(v) if type0(v)=="table" then if v.IsA and rawget(v,"attributes") then return "Instance" elseif getmetatable(v)==V then return "Vector3" elseif getmetatable(v)==C then return "CFrame" end end return type0(v) end
-- whatever isn't modelled: takes any call and is itself
local U U=setmetatable({},{__index=function() return U end,__newindex=function() end,__call=function() return U end,__iter=function() return function() end end,__len=function() return 0 end,
 __mul=function() return U end,__add=function() return U end,__sub=function() return U end,__div=function() return U end,__unm=function() return U end})
local Color3={fromRGB=function(r,g,b) return {R=r/255,G=g/255,B=b/255,Lerp=function(s) return s end,ToHSV=function() return 0,0,0 end} end} Color3.new=function(r,g,b) return Color3.fromRGB((r or 0)*255,(g or 0)*255,(b or 0)*255) end Color3.fromHSV=Color3.new Color3.fromHex=function() return Color3.new() end
local any={__index=function(t,k) local v=setmetatable({Name=k},getmetatable(t)) rawset(t,k,v) return v end} local Enum=setmetatable({},any)
local UDim2,UDim,NumberRange,NumberSequence,ColorSequence,NumberSequenceKeypoint,ColorSequenceKeypoint,TweenInfo,Font,BrickColor,PhysicalProperties,Region3,Rect,SharedTable=U,U,U,U,U,U,U,U,U,U,U,U,U,U
local RaycastParams={new=function() return {} end} local OverlapParams=RaycastParams
local Random={new=function(s) s=((s or 7)//1*7919+17)%2147483647 if s<=0 then s=5 end local r={} local function n() s=s*48271%2147483647 return s/2147483647 end
 function r:NextNumber(a,b) return if a then a+(b-a)*n() else n() end function r:NextInteger(a,b) return a+math.floor(n()*(b-a+1)) end function r:Clone() return Random.new(s) end function r:Shuffle() end return r end}
local chance=Random.new(${+(process.env.SEED||1)}) local math=setmetatable({random=function(a,b) if not a then return chance:NextNumber() elseif b then return chance:NextInteger(a,b) else return chance:NextInteger(1,a) end end},{__index=math})
local function signal() local s={on={}} function s:Connect(f) table.insert(s.on,f) return {Disconnect=function() end} end s.Once=s.Connect function s:Fire(...) for _,f in s.on do f(...) end end function s:Wait() return coroutine.yield(0) end return s end
-- instances
local I={} local function new(class,name) return setmetatable({attributes={},children={},signals={},ClassName=class,Name=name or class},I) end
local M={GetAttribute=function(s,k) return s.attributes[k] end,SetAttribute=function(s,k,v) s.attributes[k]=v end,GetAttributes=function(s) return s.attributes end,GetChildren=function(s) return table.clone(s.children) end,
 FindFirstChild=function(s,n) for _,c in s.children do if c.Name==n then return c end end return nil end,IsA=function(s,c) return s.ClassName==c or c=="BasePart" and s.ClassName=="Part" or c=="Instance" end,
 FindFirstChildOfClass=function(s,n) for _,c in s.children do if c.ClassName==n then return c end end return nil end,GetTagged=function() return {} end,HasTag=function() return false end,AddTag=function() end,
 Destroy=function(s) s.Parent=nil end,ClearAllChildren=function(s) for _,c in table.clone(s.children) do c.Parent=nil end end,IsDescendantOf=function(s,o) while s do if s==o then return true end s=s.Parent end return false end,
 GetDescendants=function(s) local o={} local function f(c) for _,d in c.children do table.insert(o,d) f(d) end end f(s) return o end,Clone=function(s) return new(s.ClassName,s.Name) end,
 GetAttributeChangedSignal=function() return signal() end,GetPropertyChangedSignal=function() return signal() end,GetPivot=function(s) return s.PrimaryPart.CFrame end,Raycast=function() return nil end}
M.WaitForChild=function(s,n) return M.FindFirstChild(s,n) or new("Folder",n) end M.FindFirstChildWhichIsA=M.FindFirstChildOfClass
local packets={} M.FireClient=function(s,p,x) packets[p]=packets[p] or {} packets[p][s.Name]=x end
for _,k in {"FireAllClients","AddItem","Play","SetNetworkOwner","MoveTo","PivotTo","ScaleTo"} do M[k]=function() end end
I.__index=function(s,k) if M[k] then return M[k] elseif k=="Parent" then return rawget(s,"parent") elseif k=="Position" then local c=rawget(s,"CFrame") return c and c.Position or Vector3.zero elseif k=="CFrame" then return CFrame.identity elseif k=="Size" then return Vector3.one elseif k=="AssemblyLinearVelocity" then return Vector3.zero end
 local sig=s.signals[k] if sig then return sig end if string.match(k,"^On") or string.match(k,"ed$") or string.match(k,"ing$") or k=="Heartbeat" then sig=signal() s.signals[k]=sig return sig end return M.FindFirstChild(s,k) end
I.__newindex=function(s,k,v) if k=="Parent" then local p=rawget(s,"parent") if p then local i=table.find(p.children,s) if i then table.remove(p.children,i) end end rawset(s,"parent",v) if v then table.insert(v.children,s) end elseif k=="Position" then rawset(s,"CFrame",CFrame.new(v)) else rawset(s,k,v) end end
local Instance={new=function(c,p) local i=new(c) if p then i.Parent=p end return i end}
local players={} local services={} local game={CreatorId=0,PlaceId=0,JobId="",GetService=function(_,n) if not services[n] then services[n]=new(n,n) end return services[n] end}
local ReplicatedStorage=game:GetService("ReplicatedStorage") local workspace=new("Workspace","Workspace") workspace.Terrain=U workspace.GetServerTimeNow=function() return clock end workspace.Raycast=function() return nil end
game:GetService("Players").GetPlayers=function() return players end game:GetService("Players").GetPlayerFromCharacter=function(_,c) for _,p in players do if p.Character==c then return p end end return nil end game:GetService("Players").GetPlayerByUserId=function() return nil end
local rs=game:GetService("RunService") rs.IsClient=function() return false end rs.IsServer=function() return true end rs.IsStudio=function() return true end rs.IsRunning=function() return true end
game:GetService("HttpService").JSONEncode=function() return "" end game:GetService("TweenService").Create=function() return U end
-- threads, on the stand's clock
local waits={} local function resume(co,...) local r=table.pack(coroutine.resume(co,...)) if not r[1] then error(debug.traceback(co,tostring(r[2])),0) end if coroutine.status(co)~="dead" then table.insert(waits,{co=co,at=clock+math.max(r[2] or 0,.001),from=clock}) end end
local task={wait=function(t) return coroutine.yield(t or 0) end,spawn=function(f,...) if f==error then error((...),0) end local co=if type0(f)=="thread" then f else coroutine.create(f) resume(co,...) return co end,cancel=function() end}
task.delay=function(t,f,...) local a=table.pack(...) table.insert(waits,{co=coroutine.create(function() f(table.unpack(a,1,a.n)) end),at=clock+math.max(t,0)}) end task.defer=function(f,...) task.delay(0,f,...) end task.desynchronize=function() end task.synchronize=task.desynchronize
local function threads() local due={} for i=#waits,1,-1 do if waits[i].at<=clock then table.insert(due,table.remove(waits,i)) end end table.sort(due,function(a,b) return a.at<b.at end) for _,w in due do resume(w.co,w.from and clock-w.from) end end
-- modules
local sources,loaded={},{} local names={} names.__index=function(t,k) if k=="FindFirstChild" or k=="WaitForChild" then return function(_,n) return t[n] end elseif k=="GetChildren" then return function() return {} end elseif k=="IsA" then return nil elseif k=="GetAttribute" then return function() return nil end end return setmetatable({module=k,Name=k},names) end
rawset(ReplicatedStorage,"Shared",setmetatable({module="Shared"},names))
local function mock(m) loaded[m[1]]=m[2] end
local function body(at,hp,name) local c=new("Model",name or "Body") local h,r=new("Humanoid"),new("Part","HumanoidRootPart") h.Health,h.MaxHealth,h.TakeDamage=hp,hp,function(s,d) s.Health=math.max(0,s.Health-d) end r.Size,r.CFrame=Vector3.new(2,2,1),CFrame.new(at) h.Parent,r.Parent=c,c c.PrimaryPart=r c.Parent=workspace return c,h,r end
local FAKE={
 HeroBody={ROOT_Y=3,opened=function() end,hurt=function(h,d) h:TakeDamage(d) return d end,out=function(h) return h.Health<=0 end,pounce=function() end,swing=function() end,aboard=function() return false end,credit=function() end},
 Defense={open=function() end,projectile=function() return false end,bullet=function() return 1 end,absorb=function() return false end,disarmed=function() return false end,stunned=function() return false end,blow=function(_,d) return d end,mark=function(_,_,d) return d end,warn=function() end,strike=function(f,_,...) return f(...) end},
 Armory={hero=function(p) return p.hero end,run=function() end,personal=function() return nil end},
 Remote=function(n) return new("RemoteEvent",n) end}
for _,k in {"Fx","Score","AntAudio","BattleSound","Turtles","Cities","Progress"} do FAKE[k]=U end
FAKE.CorpseBake={asked=0} FAKE.CorpseBake.want=function() FAKE.CorpseBake.asked+=1 end
local req local function require(m) return req(m.module or error("require of an instance")) end
req=function(n) if FAKE[n] then return FAKE[n] end if loaded[n]==nil then local f=assert(sources[n],"no module "..tostring(n)) loaded[n]=f(setmetatable({module=n,Name=n,Parent=setmetatable({},names)},names)) if n=="Units" then loaded.Units.build=function(u) -- a box for every model
  local k=(u.mass/2)^(1/3) local m,b=new("Model",u.name),new("Part","Body") b.Size,b.Color,b.Parent=Vector3.new(2*k,2.5*k,2*k),Color3.new(),m return m end end end return loaded[n] end
local _G={} local function warn(...) error("warned: "..table.concat({tostring((...))}," "),0) end
${mods.join('\n')}

local acc,pending=0,nil local spent={n=0,sum=0,worst=0}
local function run(seconds,each) local Bugs,Blocks,Nav=req("Bugs"),req("Blocks"),req("Nav") for _=1,math.ceil(seconds*20-1e-6) do clock+=.05 local c=cpu() threads()
 local dt=.05 acc+=dt if pending then local p=pending pending=nil if p() and loaded.WarTurtle then req("WarTurtle").tick(.1,clock) end end
 local moving=acc>=.1-1e-9 if moving then Bugs.send(true) end local busy=Blocks.advance(dt,moving) if not moving and not busy then Bugs.send(false) end if not moving then Nav.processPending() end
 if moving then acc=0 pending=Bugs.step(.1,clock,true) if not pending and loaded.WarTurtle then req("WarTurtle").tick(.1,clock) end end
 rs.Heartbeat:Fire(dt) c=cpu()-c spent.n+=1 spent.sum+=c spent.worst=math.max(spent.worst,c) if each then each(clock) end end end
local function now() return clock end
return (function() ${test}\nend)()
`
  try{ return await state.loadstring(source,name,true)() }
  catch(e){ // say which file and line it was
   const lines=source.split('\n'),at=n=>{let i=n;while(i>0&&!/^sources\[/.test(lines[i-1]))i--;return i>0?`${lines[i-1].match(/"(\w+)"/)[1]}:${n-i+1}`:`line ${n}`}
   const text=String(e.message).replace(/\[string "[^"]*"\]:(\d+)/g,(_,n)=>`${at(+n)} (${lines[n-1].trim().slice(0,160)})`);throw Error(text) }
 }finally{state.destroy()}
}
