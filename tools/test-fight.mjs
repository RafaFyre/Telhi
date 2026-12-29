// Checks how Revelation's armies fight (src/shared/Fight.luau with March.luau): the lines meet and wear each other down, files close up
// without a jump, the bigger army wins, strikes and ambushes count, and a client that is told who fell has the same army as the server.
// npm install --no-save luau-web@1.5.1 && node tools/test-fight.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=f=>`(function()\n${read(f)}\nend)()`
// the server's own march, events and loop, as they are
const mega=read('src/server/MegaMap.luau'),cut=(a,b)=>{const i=mega.indexOf(a),j=mega.indexOf(b,i);if(i<0||j<0)throw Error('not in MegaMap.luau: '+a);return mega.slice(i,j)}
const server=cut('function MegaMap.event(','-- Every hiveliner to its place')+cut('function MegaMap.march(','-- How many blocks stand where')
const said=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})} local mods={} local function require(k) return assert(mods[k],k) end
mods.MegaLayout=${mod('src/shared/MegaLayout.luau')} mods.March=${mod('src/shared/March.luau')} local L,M=mods.MegaLayout,mods.March
local F=${mod('src/shared/Fight.luau')}
local layout=L.new(7) local seed=1 local function random() seed=seed*48271%2147483647 return seed/2147483647 end
local cost,steps,anew=0,0,0
-- to: seconds; at: time -> events or function(army, strikes)
local function battle(a,d,to,at,dt)
 local army=M.new(layout,{1,1,1},{attack=a,defend=d},0) local client=M.new(layout,{1,1,1},{attack=a,defend=d},0) F.muster(army,random)
 local strikes,first,fell,seen={},nil,0,0 local function event(e) M.event(army,table.clone(e)) M.event(client,table.clone(e)) end
 for t=1,to do
  if at and at[t] then at[t](army,event,strikes,t) end
  local was={} if t%10==0 then for i,b in army.blocks do if not b.dead then was[i]={M.place(b,t)} end end end
  local c=os.clock() local dead,hid=F.step(army,t,1,strikes) cost+=os.clock()-c steps+=1 fell+=#dead seen+=#hid first=first or (#dead>0 and t or nil)
  if #dead+#hid>0 then event{kind="fight",t=t,dead=table.concat(dead,","),seen=table.concat(hid,",")} end
  for i,p in was do local b=army.blocks[i] if not b.dead and p[1] then local x,z=M.place(b,t) assert(math.abs(x-p[1])<1e-6 and math.abs(z-p[2])<1e-6,"a jump when the files close up") end end
 for _,f in F.quiet(army,t) do anew+=1 event{kind="push",t=t,live=army.live,delay=0,front=f} end
 end
 for i,b in army.blocks do local k=client.blocks[i] assert((b.dead==true)==(k.dead==true) and b.leg.start==k.leg.start and b.leg.length==k.leg.length,"client and server differ") end
 return army,F.left(army),first,fell,seen end
local function sum(v) return v[1]+v[2]+v[3] end
local function places(army,t) local at={} for _,b in army.blocks do if not b.dead and not b.beast then assert(b.home) if not b.order then local x,z,still=M.place(b,t) if still then local k=math.round(x)..","..math.round(z) assert(not at[k],"two in one place") at[k]=true end end end end end

local army,left,first=battle({300,300,300},{300,300,300},600) places(army,600)
local a,d=sum(left.attack)/9e5,sum(left.defend)/9e5
assert(first and first<330,"the lines meet late: "..tostring(first)) assert(a>.1 and a<.7 and math.abs(a-d)<.2,"an even battle: "..a.." "..d)
-- everyone alive reads back; the letters are what's left
local men=F.write(army) assert(#men==#army.blocks) for i,b in army.blocks do local l=F.read(men,i) assert((l==0)==(b.dead==true) and l>=0 and l<=1) end
-- seven against one
local _,odd=battle({700,100,100},{100,400,400},600) assert(odd.defend[1]<=15000 and odd.attack[1]>5e5,"the small one still stands: "..odd.defend[1].." "..odd.attack[1])
-- a strike fells those it lands on, of the other side only
local x,z=L.middle(1,1) local function hit(kind) return {[400]=function(_,_,s) s[1]={order=kind,side="attack",x=x,z=z-500} end,[420]=function(_,_,s) s[1]=nil end} end
seed=5 local _,plain=battle({300,100,100},{300,100,100},421) seed=5 local _,shelled=battle({300,100,100},{300,100,100},421,hit("bomb"))
assert(plain.defend[1]-shelled.defend[1]>4000 and plain.attack[1]<=shelled.attack[1],"a strike: "..plain.defend[1].." "..shelled.defend[1])
-- an ambush opens fire and is seen; the wing's order ends and all go home, each to a place of his own
local army,_,_,_,seen=battle({300,300,300},{300,300,300},600,{[380]=function(_,e,_,t) e{kind="order",id=1,t=t,order="hide",share=.1,side="attack",front=1,x=x,z=z-300} e{kind="order",id=2,t=t,order="attack",share=.3,side="defend",front=2,x=0,z=z+200} end,[500]=function(_,e,_,t) e{kind="end",id=1,t=t} e{kind="end",id=2,t=t} end})
assert(seen>0,"nobody left hiding") places(army,600)
-- a sector falls in the middle of it: both lines are at the next one, the fallen stay behind
local army=battle({300,300,300},{300,300,300},600,{[420]=function(_,e,_,t) e{kind="push",t=t,live={2,1,1},delay=60} end}) places(army,600)
local _,z2=L.middle(1,2) for _,b in army.blocks do if b.front==1 and not b.dead and not b.order then local _,z,still=M.place(b,600) if still then assert(math.abs(z-z2)<4000,"left at the old sector") end end end
-- the real loop
do
 local now,loop,ends=0,nil,300 local IM={} function IM:SetAttribute(k,v) assert(v~=nil) self.at[k]=v end function IM:GetAttribute(k) return self.at[k] end function IM:Destroy() self.gone=true end
 local Instance={new=function() return setmetatable({at={}},{__index=IM}) end} local workspace={GetServerTimeNow=function() return now end}
 local task={spawn=function(f) loop=f end,wait=function(s) now+=s if now==ends then error("stop",0) end end}
 local March,Fight,Layout,Orders=M,F,L,${mod('src/shared/Orders.luau')}
 local map={layout=layout,live={1,1,1},model={}} local MegaMap={}
 ${server}
 MegaMap.march({300,300,300},{300,300,300}) MegaMap.event({kind="order",id=1,order="artillery",share=0,side="attack",front=1,x=x,z=z}) assert(map.strikes[1])
 local ok,why=pcall(loop) assert(why=="stop",why) local c=map.march assert(map.events>5 and #c.at.men==#map.army.blocks and c.at.attackLeft.X<3e5 and c.at.attackLeft.X>1e5 and c.at.defendLeft.Z<3e5,"the server's loop")
 MegaMap.event({kind="end",id=1}) assert(not map.strikes[1]) MegaMap.recall() assert(c.gone and not map.army)
end
assert(anew>0,"no front ever drew up anew")
return first,a,d,odd.attack[1],cost/steps*1000
`,'test',true)()
const [first,a,d,odd,ms]=said
console.log(`Passed: first block falls ${first} s in; after 600 s of 300k a front ${Math.round(a*100)}% and ${Math.round(d*100)}% stand; 700k beat 100k with ${Math.round(odd/1000)}k left; ${ms.toFixed(1)} ms a step`)
