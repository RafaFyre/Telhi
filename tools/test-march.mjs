// Checks Revelation's marching armies and the generals' orders (src/shared/March.luau, Orders.luau): as many come out as the card says,
// out of both ends, in time, without a jump, round the forts, and each order's troops go where it says.
// npm install --no-save luau-web@1.5.1 && node tools/test-march.mjs [part]
// part: 1 to 5, the marches of one state of the fronts, or 6, the orders; they can run side by side. All of them if left out.
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=(f,deps='')=>`(function() ${deps}\n${read(f).replace('require(script.Parent.MegaLayout)','L')}\nend)()`
const [last,cost]=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local typeof=function(v) return if type(v)=="table" and v.X and v.Magnitude then "Vector3" else type(v) end
local L=${mod('src/shared/MegaLayout.luau')}
local M=${mod('src/shared/March.luau')}
local O=${mod('src/shared/Orders.luau')}
local Council=${mod('src/shared/Council.luau')}
local layout=L.new(7) local worst=0 local PART=${Number(process.argv[2])||0}
local function inFort(p) for _,f in layout.forts do local h=L.FORTS[f.kind].X/2 if math.abs(p.X-f.x)<h and math.abs(p.Z-f.z)<h then return f.kind end end end
local function apart(army,t,why) -- none stands in another of its line, or of its order
 local cells={} for _,b in army.blocks do if not b.beast then local cf,_,moving=M.at(army,b,t) if cf and not moving then local p=cf.Position
  local o=(b.order or 0)*1e9 local k=o+math.floor(p.X/125)*1000+math.floor(p.Z/125) for dx=-1,1 do for dz=-1,1 do for _,q in cells[k+dx*1000+dz] or {} do
   assert(math.abs(p.X-q.X)>=100 or math.abs(p.Z-q.Z)>=100,why..": two blocks in one place") end end end cells[k]=cells[k] or {} table.insert(cells[k],p) end end end end
local function smooth(army,t0,t1,step,why) -- no jumps, not through a fort
 for i,b in army.blocks do if i%23==0 or b.beast then local last for t=t0+i%7*.1,t1,step do local cf=M.at(army,b,t) if cf then local p=cf.Position
  assert(p.X==p.X and p.Y>-1,why..": nowhere")
  if last and not (b.leg.fall) then local d=((p-last)*Vector3.new(1,0,1)).Magnitude assert(d<=M.SPEED*step*2.6,why..": a jump of "..d) end
  if not b.leg.fall then local f=inFort(p) assert(not f or f=="light",why..": through a fort "..tostring(f)) end
  last=p end end end end end
for k,live in {{1,1,1},{2,1,2},{3,3,3},{4,4,3},{4,4,4}} do if PART==0 or PART==k then for c=1,#Council.CARDS,if live[1]==1 then 1 else 3 do
 local split={attack=Council.CARDS[c].split,defend=Council.CARDS[#Council.CARDS+1-c].split}
 local army=M.new(layout,live,split,100) local n,ends={},{}
 for _,b in army.blocks do if not b.beast then n[b.side..b.front]=(n[b.side..b.front] or 0)+1 ends[b.side..b.front..b.e]=true end end
 for side,s in split do for f=1,3 do assert(n[side..f]*M.SOLDIERS==s[f]*1000,"not the card's number") end assert(ends[side.."11"] and ends[side.."21"] and ends[side.."22"] and ends[side.."31"],"an end stays shut") end
 local done=M.done(army) worst=math.max(worst,done-100)
 for _,b in army.blocks do assert(M.at(army,b,b.out-.1)==nil) local cf,_,moving=M.at(army,b,done+1) local p=cf.Position assert(not moving)
  local x,z=L.middle(b.front,live[b.front]) local ahead=(p.Z-z)*(if b.side=="attack" then 1 else -1)
  assert(math.abs(p.X-x)<L.FRONT/2 and ahead>100 and ahead<L.SECTOR/2+1500 and math.abs(p.Z)<L.DEPTH/2,"not at its battlefield "..ahead)
  assert(math.abs(cf.LookVector.X)<.05 and cf.LookVector.Z*(if b.side=="attack" then -1 else 1)>.8,"not facing the enemy "..cf.LookVector.X.." "..cf.LookVector.Y.." "..cf.LookVector.Z)
  local start=M.at(army,b,b.out).Position local post=L.posts(live)[(if b.side=="attack" then 3 else 8)+(if b.front==1 or b.front==2 and b.e==1 then 1 else 2)]
  assert(post.Y==L.HULL.radius and math.abs(start.X-post.X)<L.HULL.length/2 and math.abs(start.Z-post.Z)<L.HULL.radius,"not out of a landed hive") end
 apart(army,done+1,"line")
 if c==1 or c==8 then smooth(army,100,done,.5,"march") end
end end end
assert(worst<Council.ASSAULT*.75,"still marching when the assault ends: "..worst)

-- orders
local split={attack={400,300,300},defend={300,300,300}}
for _,o in O.LIST do if o.share and (PART==0 or PART==6) then
 local army=M.new(layout,{2,2,2},split,0) local t=M.done(army)+5
 local x,z=1200,7000 local sent=M.event(army,{t=t,kind="order",id=1,order=o.id,share=o.share,side="attack",front=2,x=x,z=z})
 assert(sent>=math.floor(300*o.share) and sent<=210,o.id.." sends "..sent)
 local other=M.event(army,{t=t+6,kind="order",id=2,order="hold",share=.9,side="attack",front=2,x=-6000,z=9000}) assert(other+sent<=210,"the AI general keeps some back")
 smooth(army,t-1,t+80,.25,o.id) apart(army,t+200,o.id)
 local near,ranged=0,0 for _,b in army.blocks do if b.order==1 then assert(b.side=="attack" and b.front==2) local cf=M.at(army,b,t+200) local d=((cf.Position-Vector3.new(x,0,z))*Vector3.new(1,0,1)).Magnitude
  assert(d<3100,o.id.." too far off "..d) if o.id=="gap" then assert(math.abs(cf.Position.X-x)>=490,"in the gap") end
  if o.id=="encircle" or o.id=="bombard" then assert(cf.LookVector:Dot((Vector3.new(x,cf.Position.Y,z)-cf.Position).Unit)>.6,"a ring that looks away") end
  if b.arm=="ranged" then ranged+=1 assert(d>950,"ranged at "..d) elseif b.arm then assert(d<1200,"melee at "..d) end near+=1 end end
 assert(near==sent and (o.id~="bombard" or ranged==sent-sent//2),o.id.." "..near.." "..ranged.." "..sent)
 if o.id=="form" then M.event(army,{t=t+200,kind="go",id=1,x=1200,z=4000,fromX=x,fromZ=z}) smooth(army,t+199,t+260,.25,"go") for _,b in army.blocks do if b.order==1 then assert(M.at(army,b,t+300).Position.Z<5500,"no push") end end end
 M.event(army,{t=t+320,kind="end",id=1}) M.event(army,{t=t+320,kind="end",id=2}) apart(army,t+700,"back") for _,b in army.blocks do assert(not b.order) end
end end
-- a push in the middle of the march, with an order standing: the same for one who comes late
local function story() local army=M.new(layout,{1,1,1},{attack={700,100,100},defend={100,100,700}},0)
 M.event(army,{t=70,kind="order",id=1,order="attack",share=.4,side="attack",front=1,x=-20000,z=19000})
 M.event(army,{t=90,kind="push",live={2,1,1},delay=60}) M.event(army,{t=250,kind="end",id=1}) return army end
local a,b=story(),story() smooth(a,251,700,.5,"push") apart(a,900,"push")
for i,x in a.blocks do local p,q=M.at(a,x,300),M.at(b,b.blocks[i],300) assert((p==nil)==(q==nil) and (not p or p.Position==q.Position),"two clients differ") end

-- what a client may ask
local live={2,1,1} local V=Vector3.new
assert(O.check("hold",V(-20000,0,6000),nil,nil,"attack",1,live) and O.check("hold",V(-20000,0,19000),nil,nil,"attack",1,live))
assert(not O.check("hold",V(0,0,6000),nil,nil,"attack",1,live),"another's wing") assert(not O.check("hold",V(-20000,0,-6000),nil,nil,"attack",1,live) and O.check("deep",V(-20000,0,-6000),nil,nil,"attack",1,live) and O.check("bomb",V(-20000,0,-6000),nil,nil,"attack",1,live))
assert(O.check("hold",V(-20000,0,-6000),nil,nil,"defend",1,live) and not O.check("hold",V(-20000,0,19000),nil,nil,"defend",1,live))
for _,bad in {{"nope",V()},{"hold",nil},{"hold",V(0/0,0,0)},{"hold",V(1e9,0,0)},{7,V()},{"form",V(0,0,19000)},{"form",V(0,0,19000),V(0,0,19000),7}} do assert(not O.check(bad[1],bad[2],bad[3],bad[4],"attack",2,live),"a bad order") end
assert(O.check("form",V(0,0,19000),V(0,0,18000),60,"attack",2,live))
assert(O.follows(O.byId.hold,V(),V(300,50,0),false) and not O.follows(O.byId.hold,V(),V(700,0,0),false) and not O.follows(O.byId.gap,V(),V(),false) and O.follows(O.byId.bomb,V(),V(9999),true) and not O.follows(O.byId.bomb,V(),V(),false))
local army=M.new(layout,{1,1,1},split,0) local t0=os.clock() for _,b in army.blocks do M.at(army,b,150) end
return worst,(os.clock()-t0)*1e6/#army.blocks
`,'test',true)()
console.log(`Passed: the armies march out, form up and follow orders; the last stands ${Math.round(last)} s in; ${cost.toFixed(0)} us to place one`)
