// The Shellrazers' places as WarTurtle.luau sends them and WarTurtles.client.luau reads them: every row comes back, for one who was there and one who
// came late, and the bytes sent. node tools/test-turtle-places.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const cut=(f,a,b)=>{const s=fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r',''),i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('not in '+f+': '+a);return s.slice(i,j)}
const state=await LuauState.createAsync()
try{ await state.loadstring(`
local ALLY,now,sent="us",0,nil local Surfaces={ground=function(x) return x/10 end} local workspace={GetServerTimeNow=function() return now end}
local turtles,told={},false local remote={FireAllClients=function(_,...) sent={...} end}
${cut('server/WarTurtle.luau','local carded, cardsAt','local actions={}')}
local function client() ${cut('client/WarTurtles.client.luau','local cards = {}','-- Keep only the newest sample')} return rowsOf end
for i=1,24 do turtles[i]={b={id=i*7,stats={name="Elder Shellrazer",hp=9000},x=i*301.7,z=-i*99.3,hp=9000-i,faction=if i%2==0 then "us" else "them"},fx=math.sin(i),fz=math.cos(i),code=string.rep(tostring(i%9),24),owner=if i==3 then 123456789 else nil} end
local first,late=client(),nil local new,old=0,0
local function size(v) return if type(v)=="number" then 9 elseif type(v)=="string" then #v+2 elseif type(v)=="buffer" then buffer.len(v)+3 elseif type(v)=="table" then (function() local n=2 for _,e in v do n+=size(e) end return n end)() else 1 end
for tick=1,40 do now=tick/10
 if tick==17 then turtles[3].boarding=true elseif tick==20 then table.remove(turtles,5) end
 for _,t in turtles do t.b.x+=1.3 end
 sent=nil tell() new+=size(sent[2])+size(sent[3])
 local rows=first(sent[2],sent[3]) assert(#rows==#turtles,"one is missing at "..tick)
 for i,t in turtles do local r,b=rows[i],t.b local want={b.id,b.stats.name,b.x,b.x/10,b.z,math.atan2(-t.fx,-t.fz),b.hp/9000,t.code,t.boarding or false,t.owner or false,b.faction=="us"} old+=size(want)
  for k,v in want do assert(r[k]==v or type(v)=="number" and math.abs(r[k]-v)<.001,"row "..k.." of "..b.id) end end
 if tick==13 then late=client() end if late then local n=#late(sent[2],sent[3]) assert(n==#turtles or tick<22,"whoever comes late sees them within a second") end
end
turtles={} tell() assert(#first(sent[2],sent[3])==0) sent=nil tell() assert(not sent,"nothing more to say")
print(string.format("Passed: 24 Shellrazers, %.1f KB a second to each player as rows, %.1f KB now",old/4/1024,new/4/1024))
`,'places',true)() }finally{ state.destroy() }
