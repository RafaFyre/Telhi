// Where Revelation's armies are to stand (src/shared/March.luau) and what a general may ask (Orders.luau): the card's numbers, lines clear of each other and of
// the forts, gaps that close, and each order's divisions where it says. npm install --no-save luau-web@1.5.1 && node tools/test-march.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=f=>`(function() \n${read(f).replace('require(script.Parent.MegaLayout)','L')}\nend)()`
await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local typeof=function(v) return if type(v)=="table" and v.X and v.Magnitude then "Vector3" else type(v) end
local L=${mod('src/shared/MegaLayout.luau')} local M=${mod('src/shared/March.luau')} local O=${mod('src/shared/Orders.luau')} local Council=${mod('src/shared/Council.luau')}
local layout=L.new(7)
local function slot(b) return if b.order then b.spot else b.home end
local function clear(army,why) local cells={} for _,b in army.blocks do if not b.dead then local s=slot(b)
 if b.beast then continue end
 for _,f in layout.forts do local h=L.FORTS[f.kind].X/2 assert(b.order or math.abs(s[1]-f.x)>=h+520 or math.abs(s[2]-f.z)>=h,why..": in a fort") end
 if b.order then continue end local k=s[1]..":"..s[2] assert(not cells[k],why..": two in one place") cells[k]=true end end end
for _,live in {{1,1,1},{2,1,2},{3,3,3},{4,4,3},{5,5,4}} do for c=1,#Council.CARDS do
 local split={attack=Council.CARDS[c].split,defend=Council.CARDS[#Council.CARDS+1-c].split} local army=M.new(layout,live,split) local left=M.left(army)
 for side,s in split do for f=1,3 do assert(left[side][f]==s[f]*1000,"not the card's number") end end clear(army,"line")
 for _,b in army.blocks do local x,z=L.middle(b.front,math.min(4,live[b.front])) local ahead=(b.home[2]-z)*(if b.side=="attack" then 1 else -1) assert(math.abs(b.home[1]-x)<L.FRONT/2 and ahead>=150 and ahead<L.SECTOR/2+2500,"not at its battlefield "..ahead) end
end end
-- one falls: its place in the first rank is filled, from behind
local split={attack={400,300,300},defend={300,300,300}} local army=M.new(layout,{2,2,2},split) for _,b in army.blocks do b.x,b.z=b.home[1],b.home[2] end
local _,mz=L.middle(2,2) local function first() local n=0 for _,b in army.blocks do if b.side=="attack" and b.front==2 and not b.dead and not b.beast and math.abs(b.home[2]-mz)<=151 then n+=1 end end return n end local was=first() assert(was>=5)
for _,b in army.blocks do if b.side=="attack" and b.front==2 and not b.beast and math.abs(b.home[2]-mz)<=151 then b.dead=true break end end assert(first()==was-1) M.draw(army,"attack",2) assert(first()==was,"the gap stays")
for _,o in O.LIST do if o.share then
 local army=M.new(layout,{2,2,2},split) local x,z=1200,7000 local sent=M.event(army,{t=5,kind="order",id=1,order=o.id,share=o.share,side="attack",front=2,x=x,z=z})
 assert(sent==math.floor(30*o.share+.5) and sent>0,o.id.." sends "..sent) local other=M.event(army,{t=6,kind="order",id=2,order="hold",share=.9,side="attack",front=2,x=-6000,z=9000}) assert(other+sent<=21,"the AI general keeps some back") clear(army,o.id)
 local near,shoot=0,0 for _,b in army.blocks do if b.order==1 then near+=1 assert(b.side=="attack" and b.front==2) local d=((b.spot[1]-x)^2+(b.spot[2]-z)^2)^.5 assert(d<3100,o.id.." too far off "..d) if o.id=="gap" then assert(math.abs(b.spot[1]-x)>=900,"in the gap") end if b.shoots then shoot+=1 assert(d>1500) end end end
 assert(near==sent and (shoot>0)==(o.id=="bombard"))
 if o.id=="form" then M.event(army,{t=9,kind="go",id=1,x=1200,z=4000,fromX=x,fromZ=z}) for _,b in army.blocks do if b.order==1 then assert(b.spot[2]<5500,"no push") end end end
 M.event(army,{t=9,kind="end",id=1}) M.event(army,{t=9,kind="end",id=2}) clear(army,"back") for _,b in army.blocks do assert(not b.order) end end end
do local army=M.new(layout,{1,1,1},split) M.event(army,{t=300,kind="push",live={2,1,1},delay=60}) local _,z2=L.middle(1,2) for _,b in army.blocks do if b.front==1 then assert(b.waits==360 and math.abs(b.home[2]-z2)<4000,"not at the next sector") else assert(not b.waits) end end end
-- what a client may ask
local live={2,1,1} local V=Vector3.new
assert(O.check("hold",V(-20000,0,6000),nil,nil,"attack",1,live) and O.check("hold",V(-20000,0,19000),nil,nil,"attack",1,live))
assert(not O.check("hold",V(0,0,6000),nil,nil,"attack",1,live),"another's wing") assert(not O.check("hold",V(-20000,0,-6000),nil,nil,"attack",1,live) and O.check("deep",V(-20000,0,-6000),nil,nil,"attack",1,live) and O.check("bomb",V(-20000,0,-6000),nil,nil,"attack",1,live))
assert(O.check("hold",V(-20000,0,-6000),nil,nil,"defend",1,live) and not O.check("hold",V(-20000,0,19000),nil,nil,"defend",1,live))
for _,bad in {{"nope",V()},{"hold",nil},{"hold",V(0/0,0,0)},{"hold",V(1e9,0,0)},{7,V()},{"form",V(0,0,19000)},{"form",V(0,0,19000),V(0,0,19000),7}} do assert(not O.check(bad[1],bad[2],bad[3],bad[4],"attack",2,live),"a bad order") end
assert(O.check("form",V(0,0,19000),V(0,0,18000),60,"attack",2,live))
assert(O.follows(O.byId.hold,V(),V(300,50,0),false) and not O.follows(O.byId.hold,V(),V(700,0,0),false) and not O.follows(O.byId.gap,V(),V(),false) and O.follows(O.byId.bomb,V(),V(9999),true) and not O.follows(O.byId.bomb,V(),V(),false))
`,'test',true)()
console.log('Passed: every card fills its lines, clear of forts and of each other; gaps close; orders send who they should')
