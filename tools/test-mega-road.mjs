// Revelation's armies march (server/MegaArmy.luau): out of their landed hives, down the ramps, along the road to their front, round every fort and cover block;
// nobody is set down anywhere. road: near nobody. seen: with heroes at a ramp's foot and by the road, so that they're blocks and live soldiers.
// push: a sector falls, and they march on to the next. node tools/test-mega-road.mjs [road|seen|push]
import {stand} from './battle-stand.mjs'
const start=`
local Bugs,MA=req("Bugs"),req("MegaArmy") local L,M,S,Nav=req("MegaLayout"),req("March"),req("Surfaces"),req("Nav") local Heroes=req("Heroes")
Bugs.stash={pos=Vector3.new(0,0,0),radius=20,hp=1000,part=new("Part")} Bugs.home=Bugs.stash
local layout=L.new(7) local army local list={}
for front=1,3 do for sector=1,2 do for _,c in L.cover(layout,7,front,sector) do table.insert(list,{cf=CFrame.new(c.x,0,c.z)*CFrame.Angles(0,c.turn,0),size=c.size}) end end end
local forts={} for _,f in layout.forts do table.insert(forts,{cf=CFrame.new(f.x,0,f.z),size=L.FORTS[f.kind],fort=f.kind~="light"}) table.insert(list,forts[#forts]) end
local cells={} for i,b in list do local r=(b.size.X^2+b.size.Z^2)^.5/2 for gx=(b.cf.X-r)//400,(b.cf.X+r)//400 do for gz=(b.cf.Z-r)//400,(b.cf.Z+r)//400 do local k=gx*1000+gz cells[k]=cells[k] or {} table.insert(cells[k],b) end end end
local function inside(x,z) for _,b in cells[x//400*1000+z//400] or {} do local p=b.cf:PointToObjectSpace(Vector3.new(x,0,z)) if math.abs(p.X)<b.size.X/2 and math.abs(p.Z)<b.size.Z/2 then return b end end return nil end
local function begin(n) army=M.new(layout,{1,1,1},{attack=n,defend=n}) MA.open(army,6000,7,true) MA.build("cover",table.move(list,1,#list-#forts,1,{})) MA.build("forts",forts) end
local function hero(side,x,z) local p=new("Player",side) p.attributes.Revelation,p.attributes.Mode,p.hero=side,"Revelation",Heroes.list[1] local c,h,r=body(Vector3.new(x,S.ground(x,z)+3,z),1e6) p.Character=c p.Parent=game:GetService("Players") table.insert(players,p) return p end
local function men(side) local n=0 for _,v in M.left(army)[side] do n+=v end return n end
-- in how many regiments b is, and in how many blocks: its middle is reckoned anew as that changes
local function form(b) local r,k=0,0 for _,q in Bugs.regiments do if q.army==b.army and not q.gone then r+=1 end end for _,q in Bugs.blocks do if q.army==b.army and not q.gone and #q.members>0 then k+=1 end end return r*1000+k end
local function there(side,front) local n,all,aboard=0,0,0 for _,b in army.blocks do if b.side==side and b.front==front and not b.beast and not b.dead then all+=1 if b.there or b.fights or (b.x and math.abs(b.x-L.middle(front,1))<L.FRONT/2 and math.abs(b.z-b.home[2])<1000) then n+=1 elseif not b.army then aboard+=1 end end end return n,all,aboard end
-- nobody jumps: no division, and no block, goes faster than it can run
local was,seen,through={},0,0 local fastest,who,wall0=0,"",""
local function watch() for _,k in Bugs.blocks do if #k.members>0 and not k.gone and not (k.army and k.army.sky) then local o=was[k] if o then local d=((k.cx-o[1])^2+(k.cz-o[2])^2)^.5 if d>fastest then fastest=d who=string.format("%s band %s live %s from %d,%d to %d,%d boss %s line %s",tostring(k.hurry),tostring(k.band),tostring(k.hasLive),o[1],o[2],k.cx,k.cz,tostring(k.retinue~=nil),tostring(k.line)) end end was[k]={k.cx,k.cz} if k.s==0 then seen+=1 local w=inside(k.cx,k.cz) if w then through+=1 wall0=string.format("%s block at %d,%d, in a %dx%d at %d,%d, t %.0f",k.retinue and "a miniboss's" or k.front and "follower" or "a",k.cx,k.cz,w.size.X,w.size.Z,w.cf.X,w.cf.Z,now()).."; "..wall0 end end end end end
local function step(n) for _=1,n do run(1) MA.step(army,now(),{}) watch() end end
`
const end=`string.format("a tick took %.1f ms, at worst %.0f",spent.sum/spent.n*1000,spent.worst*1000)`
const parts={
road:`
begin({100,100,100}) run(3) local n,all,aboard=there("attack",1) assert(all==10 and aboard>0 and aboard<all,"some are on the road and some still aboard: "..aboard)
local pos={} local worst=0 for t=1,535 do step(1) for _,b in army.blocks do if b.x and b.army then local o=pos[b] local q=form(b) if o and o[3]==q then worst=math.max(worst,((b.x-o[1])^2+(b.z-o[2])^2)^.5) end pos[b]={b.x,b.z,q} end end
 if t==75 then local a=there("attack",1) local d=there("defend",1) assert(a>0 and d>0,"the first are in line within a minute: "..a.." "..d) end end
assert(worst<60,"a division jumped "..worst) assert(men("attack")>200000,"the lines meet: "..men("attack"))
for front=1,3 do for _,side in {"attack","defend"} do local n,all,aboard=there(side,front) for _,b in army.blocks do if b.beast and not b.dead then local mx,mz=L.middle(b.front,1) assert(b.x and math.abs(b.x-mx)<L.FRONT/2 and math.abs(b.z-mz)<3500,"a beast is stuck at "..tostring(b.x)..","..tostring(b.z)) end end assert(aboard==0 and n>=all-1,side.." "..front..": "..n.." of "..all.." in line, "..aboard.." aboard") end end
return "road: 60 divisions march out of their hives to their lines; "..${end}`,
seen:`
begin({120,10,10}) local post for i,p in L.posts(army.live) do if i==4 then post=p end end
local foot=Vector3.new(post.X-L.HULL.length/2-L.RAMP,0,post.Z) hero("attack",foot.X+100,foot.Z)
assert(math.abs(S.ground(post.X-1500,post.Z)-6000-30)<2 and S.ground(foot.X-5,foot.Z)-6000<4,"the hive's floor and ramp are ground: "..S.ground(post.X-1500,post.Z)-6000) run(3)
-- (one shoved round a corner grazes it till the wall rule sends him out: 6 studs at most)
local deck,ramp,live,wall=0,0,0,0 for _=1,110 do step(1) if _==60 then local far=nil for _,b in army.blocks do if b.side=="attack" and b.front==1 and b.army and not b.there and b.road and #b.road==2 then far=b end end if far then hero("attack",far.x+far.army.fx*400,far.z+far.army.fz*400) end end
 for _,b in Bugs.list do if b.live and b.hp>0 and not b.stats.girth then live+=1 local y=S.ground(b.x,b.z)-6000 local dx=math.abs(b.x-post.X) if math.abs(b.z-post.Z)<500 and b.x<post.X then if dx<L.HULL.length/2-40 then deck+=1 elseif dx<L.HULL.length/2+L.RAMP then ramp+=1 end end local w=inside(b.x,b.z) if w then local p=w.cf:PointToObjectSpace(Vector3.new(b.x,0,b.z)) if math.min(w.size.X/2-math.abs(p.X),w.size.Z/2-math.abs(p.Z))>6 then wall+=1 end end end end end
assert(ramp>200,live.." live, soldiers come down the ramp: "..ramp.." and out of the hold: "..deck) assert(wall==0,"live soldiers in a wall: "..wall)
assert(through==0,"blocks in a building: "..through.." of "..seen..": "..wall0) assert(fastest<90,"a block jumped "..fastest.." "..who) assert(men("attack")>=130000)
return string.format("seen: %d looks at live soldiers, %d of them on the ramp, none in a wall; %d at blocks, none in a building; ",live,ramp,seen)..${end}`,
push:`
begin({40,40,40}) step(410) local n,all=there("attack",1) assert(n>=all-1,"in line first: "..n.." of "..all)
army.live[1]=1 M.event(army,{kind="push",live={2,1,1},delay=5,t=now()}) local from={} for _,b in army.blocks do if b.front==1 and b.army then from[b]=b.z end end
local pos={} local worst=0 for _=1,120 do step(1) for b in from do if b.army then local o=pos[b] local q=form(b) if o and o[3]==q then worst=math.max(worst,((b.x-o[1])^2+(b.z-o[2])^2)^.5) end pos[b]={b.x,b.z,q} end end end
local moved=0 for b,z in from do if math.abs(b.z-z)>2500 then moved+=1 end end assert(moved>=6,"they march on: "..moved) assert(worst<60,"none is set down: "..worst)
return "push: a sector falls and "..moved.." divisions march on to the next; "..${end}`}
const only=process.argv[2]
if(only)console.log((await stand(start+parts[only],only))[0])
else{const {spawn}=await import('node:child_process'),{fileURLToPath}=await import('node:url')
 const codes=await Promise.all(Object.keys(parts).map(p=>new Promise(r=>spawn(process.execPath,[fileURLToPath(import.meta.url),p],{stdio:'inherit'}).on('exit',r))))
 process.exit(codes.some(c=>c)?1:0)}
process.exit()
