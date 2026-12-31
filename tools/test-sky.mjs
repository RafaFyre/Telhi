// A Revelation's air battle (server/MegaArmy.luau, Shared/SkyArmy.luau, client/SkyView.client.luau): over every front never fewer than 10,000 dragonflies, who are
// the game's own blocks, fight and fall and are replaced, meet nobody on the ground, move over with the sector, and are gone with the assault; and as many are drawn.
// A hero in the air meets the game's own dragonflies: live, crewed, each side its own, at the height they fight at; they hit him and he them, flak too; and they go
// back to their swarms.
// npm install --no-save luau-web@1.5.1 && node tools/test-sky.mjs
import fs from 'node:fs'
import {stand} from './battle-stand.mjs'
const view=fs.readFileSync(new URL('../src/client/SkyView.client.luau',import.meta.url),'utf8').replaceAll('\r','').replaceAll('`','\\`').replaceAll('${','\\${')
console.log('Passed: '+(await stand(`
local Bugs,MA,L,M,S,SA=req("Bugs"),req("MegaArmy"),req("MegaLayout"),req("March"),req("Surfaces"),req("SkyArmy") local BugNet=req("BugNet")
Bugs.stash={pos=Vector3.new(0,0,0),radius=20,hp=1000,part=new("Part")} Bugs.home=Bugs.stash
local list={{id=70000,x=-24500.4,z=24000,facing=3,men=200,kind=7,attacks=true,fights=false,out=1025},{id=5,x=1,z=-2,facing=0,men=3,kind=255,attacks=false,fights=true,out=0}}
local back=SA.unpack(SA.pack(list)) assert(#back==2 and back[1].id==70000%65536 and back[1].x==-24500 and back[1].z==24000 and math.abs(back[1].facing-3)<.02 and back[1].men==200 and back[1].attacks and back[1].out==1025 and not back[1].fights and back[2].kind==255 and back[2].z==-2 and back[2].fights and not back[2].attacks,"the packet")
local p=new("Player","p") p.attributes.Revelation="attack" p.Parent=game:GetService("Players") table.insert(players,p)
local army=M.new(L.new(7),{1,1,1},{attack={30,30,30},defend={30,30,30}}) MA.open(army,6000,7,false)
local least,made,fell=math.huge,0,0 local first={} local swarms
for i=1,60 do run(1) MA.step(army,now(),{}) local n={0,0,0} local x0=L.WIDTH
 for _,k in Bugs.blocks do if k.army and k.army.sky and #k.members>0 then local f=math.round((k.cx-SA.field(0))/12000) for _,m in k.members do if m.hp>0 then n[f]+=1 end end assert(math.abs(k.cx-SA.field(f))<5000 and math.abs(k.cz)<2500,"it strays: "..k.cx-SA.field(f).." "..k.cz) assert(BugNet.kinds[BugNet.kindOf[k.members[1].stats.name]].riders,"a dragonfly") if not first[k.id] then first[k.id]=true made+=1 end elseif k.army and not k.army.sky then assert(math.abs(k.cx)<x0,"an army of the ground is up there") end end
 for f=1,3 do least=math.min(least,n[f]) end swarms=SA.unpack(packets[p].SkyArmy) end
assert(least>=SA.LEAST,"never fewer than 10,000 over a front: "..least) assert(made>190,"they fall and are replaced: "..made)
local seen={0,0,0} for _,s in swarms do local f=math.round(s.x/L.FRONT)+2 seen[f]+=s.men assert(math.abs(s.x-(f-2)*L.FRONT)<5500 and math.abs(s.z-select(2,L.middle(f,1)))<7500,"shown over its front") end for f=1,3 do assert(seen[f]>=SA.LEAST,"told of: "..seen[f]) end
-- drawn: as many dragonflies as there are, over the front you're at
local got,step local parts=0 local cam={CFrame=CFrame.lookAt(Vector3.new(0,10000,select(2,L.middle(2,1))+4800),Vector3.new(0,10500,0))}
local function label() local l={} l.Clone=function() return label() end return l end
local cards={} local BV={card=function() local c={SurfaceGui={Sprite=label()}} c.Destroy=function() c.gone=true end cards[#cards+1]=c return c end,flying=function(kind,ally,yaw,dx,dz,col) assert(col>=0 and col<4) return "photo"..col,32 end}
local where={} local ws=setmetatable({children={},GetServerTimeNow=function() return workspace:GetServerTimeNow() end,CurrentCamera=cam,BulkMoveTo=function(_,ps,cs) for i,q in ps do where[q]=cs[i] end end,FindFirstChild=function() return {GetAttribute=function() return 6000 end} end},{})
local rs={WaitForChild=function() return {OnClientEvent={Connect=function(_,f) got=f end}} end}
local real,G=req,game;(function(script,workspace,game) local function require(m) return if m.n=="BugView" then BV else real(m.n) end
${view} end)({Parent=setmetatable({},{__index=function(_,k) return {n=k} end})},ws,{GetService=function(_,n) if n=="RunService" then return {RenderStepped={Connect=function(_,f) step=f end}} end return setmetatable({WaitForChild=rs.WaitForChild,Shared=setmetatable({},{__index=function(_,k) return {n=k} end})},{}) end})
got(packets[p].SkyArmy) for _=1,140 do clock+=1/60 step() end
assert(#cards*20>=SA.LEAST,"drawn: "..#cards*20) local lo,hi=math.huge,0 for _,cf in where do if cf.Y>0 then lo,hi=math.min(lo,cf.Y),math.max(hi,cf.Y) end end assert(lo>7000 and hi<14500,"between the hives: "..lo.." "..hi)
clock+=5 step() for _,c in cards do assert(c.gone,"gone when it's over") end
-- a hero flies up into it
do local sky={attack={},defend={}} local now0=workspace:GetServerTimeNow() local best,at=0,nil
 -- (where the two sides are nearest each other)
 local function spot() local best,at=math.huge,nil local ours=MA.fliers("attack") for _,o in MA.fliers("defend") do for _,q in ours do local d=(o.p-q.p).Magnitude if d<best then best=d at=o.p:Lerp(q.p,.5) end end end return at end
 local h,hum,root=body(spot(),1e6) p.Character=h h.PrimaryPart=root p.hero=req("Heroes").list[1] p.attributes.Mode="Revelation" local AF=req("AirFight")
 local function swarmed() local n=0 for _,k in Bugs.blocks do if k.army and k.army.sky then for _,m in k.members do if m.hp>0 then n+=1 end end end end return n end
 local function real() local n={Ally=0,Enemy=0} for _,b in Bugs.list do if b.sky and b.hp>0 then assert(b.live and not b.block and b.stats.riders and b.stats.flight,"a real dragonfly") assert((b.stats.name:sub(1,4)=="Red ")==(b.faction~=req("Config").AllyFaction),"the defenders' are red: "..b.stats.name) local y=Bugs.posOf(b).Y assert(y>7000 and y<15000,"up there: "..y) n[if b.faction==req("Config").AllyFaction then "Ally" else "Enemy"]+=1 end end return n end
 local most,low={Ally=0,Enemy=0},math.huge local shot=0 local shoot=Bugs.shoot Bugs.shoot=function(s,f,a,b2,t,...) if a.Y>7000 and t and (t.root or t.sky) then shot+=1 end return shoot(s,f,a,b2,t,...) end
 local tall=0 for i=1,40 do run(1) root.Position=spot():Lerp(root.Position,.98) MA.step(army,now(),{}) local n=real() for k,v in n do most[k]=math.max(most[k],v) end
  local raw=packets[p].BugSnapshot if raw then for _,r in BugNet.unpack(raw).live do if r.h>1000 then tall+=1 assert(r.block==0 and r.slot==0) end end end
  for _,k in Bugs.blocks do assert(not (k.foe and k.foe.sky),"the ground goes for them") end end
 assert(most.Ally>=20 and most.Enemy>=20 and most.Ally<=80 and most.Enemy<=80,"real ones of both sides: "..most.Ally.." "..most.Enemy) assert(tall>0,"told of at their height") assert(shot>50,"they shoot: "..shot) assert(hum.Health<1e6,"they hit him")
 local prey for _,b in Bugs.list do if b.sky and b.hp>0 and b.faction~=req("Config").AllyFaction then prey=b end end assert(prey,"none left") local hp=prey.hp assert(table.find(Bugs.targets(p),prey),"in his reach") Bugs.hit(prey,40,9,root.Position,8) assert(prey.hp<hp,"he hits them")
 for _,b in Bugs.list do if b.sky and b.hp>0 then prey=b end end hp=prey.hp MA.flak(if prey.faction==req("Config").AllyFaction then "attack" else "defend",Bugs.posOf(prey),50,35,2,0) assert(prey.hp<hp,"so does flak")
 local mark for _,e in MA.fliers("defend") do if e.swarm then mark=e end end local function up(k) local n=0 for _,m in k.members do if m.hp>0 then n+=1 end end return n end local was=up(mark.swarm) MA.flak("defend",mark.p,50,35,2,4,mark.swarm) assert(up(mark.swarm)==was-4,"and those far off")
 local before,n=swarmed(),real() root.Position=Vector3.new(0,6003,0) MA.step(army,now(),{}) local after=real() assert(after.Ally+after.Enemy==0 and swarmed()>=before+n.Ally+n.Enemy-200,"back to their swarms") Bugs.shoot=shoot
 print(string.format("  up there: at most %d and %d real dragonflies round him, %d shots in 40 s, he lost %d hp",most.Ally,most.Enemy,shot,1e6-hum.Health)) end
army.live={2,1,1} for _=1,40 do MA.step(army,now(),{}) end local z,n=0,0 for _,s in SA.unpack(packets[p].SkyArmy) do if s.x<-10000 then z+=s.z n+=1 end end assert(math.abs(z/n-select(2,L.middle(1,2)))<1500,"it moves over with the sector")
MA.close() run(1) assert(#Bugs.blocks==0 and #req("Field").armies==0 and not S.aloft,"gone")
return string.format("the air battle: never under %d over a front, %d swarms in a minute, %d cards of twenty drawn over one; a tick took %.1f ms",least,made,#cards,spent.sum/spent.n*1000)`,'sky'))[0])
process.exit()
