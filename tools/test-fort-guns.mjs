// Fires the forts' guns with the game's own scripts (FortGuns, MegaMap's fortFire, FortGuns.client), 300,000 soldiers a side at each front in the last
// sector. The guns' meshes stand where the scripts take them to be, every shot is in its gun's arc, no shell goes through its own fort, barrels point the way
// their shells go, a gun never turns past its arc. They shoot at troops, war beasts, heroes, hiveliners and captured forts, and only at the other side's; a
// fort whose sector falls changes sides, and a gun that's hit is silent for a while.
// npm install --no-save luau-web@1.5.1 && node tools/test-fort-guns.mjs [large|medium|medium2] [draft]   (draft: before the meshes have their IDs; medium2: with the other walls)
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const medium=process.argv.find(a=>/^medium2?$/.test(a)),version=medium&&['Corner towers','Towers on corners'][medium==='medium2'?1:0]
const kind=medium?'medium':process.argv.includes('large')?'large':'huge',Kind=kind[0].toUpperCase()+kind.slice(1)
const xml=medium?'':read(process.argv.includes('draft')?`assets/models/${kind==='large'?'large-fort-star':'huge-fort'}/${Kind}Fort-game.rbxmx`:`src/server/${Kind}Fort.rbxmx`)
const KEYS=['X','Y','Z',...[0,1,2].flatMap(a=>[0,1,2].map(b=>`R${a}${b}`))]
const parts={},walls=[]
for(const it of xml.split('<Item class="').slice(1)){
 const name=it.match(/name="Name">([^<]*)</)?.[1],frame=it.match(/<CoordinateFrame.*?<\/CoordinateFrame>/s)?.[0];if(!frame)continue
 const cf=KEYS.map(t=>+frame.match(new RegExp(`<${t}>([^<]+)<`))[1]),size=['X','Y','Z'].map(t=>+it.match(/<Vector3 name="size">.*?<\/Vector3>/s)[0].match(new RegExp(`<${t}>([^<]+)<`))[1])
 if(/^(House|Guns)\d+$/.test(name))parts[name]={cf,mesh:it.match(/MeshId"><url>([^<]*)/)[1]}
 if(name==='Hit'&&it.includes('"CanCollide">true'))walls.push([...cf,...size,/name="shape">2/.test(it)?1:0])
}
let heads=[]
if(medium){
 const {load}=await import('./medium-guns.mjs'),all=[load('assets/models/fortress/Fortress.rbxmx'),load(`src/shared/Models/Walls/GlassView outskirts/${version}.rbxmx`,true)]
 for(const l of all)for(const b of l.boxes)if((b.solid||b.seen)&&b.up?.name!=='Head'&&b.name!=='FortRoom')walls.push([...b.p,...b.r.flat(),...b.half.map(v=>v*2),b.round?1:0])
 heads=all.flatMap(l=>l.heads)
}
const n=medium?heads.length:Object.keys(parts).length/2
if(!n)throw Error('no guns in this file: their meshes have no IDs yet? (try: draft)')
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const mod=f=>`(function()\n${read(f)}\nend)()`
const mega=read('src/server/MegaMap.luau'),i0=mega.indexOf("-- What the forts' guns could shoot at"),fortFire=mega.slice(i0,mega.indexOf('-- The hives fight for as long',i0)),mount=mega.slice(mega.indexOf('local function mount('),mega.indexOf('-- The medium forts: the Onslaught'))
const state=await LuauState.createAsync()
for(const f of ['src/server/MegaMap.luau','src/client/HiveBattle.luau','src/client/FortGuns.client.luau'])state.loadstring(read(f),f,true)
const said=(await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local BLOCKS local MegaArmy={BEAST=6000,fliers=function() return {} end,flak=function() end,blast=function(side,at,r,_,_,most) for _,b in BLOCKS do if b.side==side and math.abs(b.x-at.X)<520+r and math.abs(b.z-at.Z)<160+r then b.men=math.max(0,b.men-most) end end end} -- (the soldiers themselves: test-mega-army.mjs)
local script={Parent=setmetatable({},{__index=function(_,k) return k end})} local mods={} local function require(k) return assert(mods[k],k) end
mods.MegaLayout=${mod('src/shared/MegaLayout.luau')} mods.March=${mod('src/shared/March.luau')} mods.HugeGuns=${mod('src/shared/HugeGuns.luau')} mods.LargeGuns=${mod('src/shared/LargeGuns.luau')} mods.MediumGuns=${mod('src/shared/MediumGuns.luau')}
local Layout,March=mods.MegaLayout,mods.March local FortGuns=${mod('src/shared/FortGuns.luau')} local HiveGuns=${mod('src/shared/HiveGuns.luau')} local Rules=${mod('src/shared/Rules.luau')}
local seed=1 local function random(a) seed=seed*48271%2147483647 local r=seed/2147483647 return if a then 1+math.floor(r*a) else r end
local PARTS={${Object.entries(parts).map(([k,v])=>`${k}=CFrame.new(${v.cf})`).join(',')}}
local KIND="${kind}" local GUNS="${version??kind}" local LIVE=if KIND=="medium" then 3 else 4 local MINE=FortGuns.FORTS[GUNS] local MOUNTS,MIDDLES=MINE.MOUNTS,MINE.MIDDLES
for k,v in FortGuns.FORTS.huge.MIDDLES do assert((v-FortGuns.FORTS.large.MIDDLES[k]).Magnitude<1e-3,"both forts share the guns' meshes: "..k) end
local Y=6000 local layout=Layout.new(7) local f for _,k in layout.forts do if k.kind==KIND and k.front==2 and (KIND~="medium" or k.sector==3) then f=k end end
local at=CFrame.new(f.x,Y,f.z)*CFrame.Angles(0,math.pi,0)
assert(#MOUNTS==${n},"as many guns in the file as in the list")
local function same(a,b,why) assert((a.Position-b.Position).Magnitude<.05 and (a.LookVector-b.LookVector).Magnitude<.002 and (a.UpVector-b.UpVector).Magnitude<.002,why) end
local function meshes(m,y,p,kick,barrel) local h,g,z=FortGuns.pose(at,m,y,p,kick,barrel) if not MIDDLES then return h,g,z,g end return h*CFrame.new(MIDDLES[m.kind.."House"]*m.s),g*CFrame.new(MIDDLES[m.kind.."Guns"..m.guns]*m.s),z,g end
local ITEMS={} for k,v in PARTS do table.insert(ITEMS,{Name=k,CFrame=at*v,Parent=1,aim=true}) end
${mount}
for _,ps in {${heads.map(h=>`{${h.parts.map(p=>`{Name=${JSON.stringify(p.name)},CFrame=at*CFrame.new(${[...p.p,...p.r.flat()]})}`).join(',')}}`).join(',')}} do local head={GetChildren=function() return ps end,FindFirstChild=function(_,n) for _,p in ps do p.Position=p.CFrame.Position if p.Name==n then p.aim=true return p end end end} assert(mount(head,at,MOUNTS,1),"a gun that isn't in the list") for _,p in ps do table.insert(ITEMS,p) end end
for i,m in MOUNTS do assert(m.lo<=m.hi and (m.shape or FortGuns.KINDS[m.kind]).side[m.guns]) local h,g=meshes(m,0,m.up,0,1) if not MIDDLES then local ends=0 for _,p in ITEMS do if p.aim and p.Name=="House"..i then same(h,p.CFrame,"house "..i) ends+=10 elseif p.Name=="Guns"..i then for b=1,m.guns do local _,_,z=FortGuns.pose(at,m,0,0,0,b) if (p.CFrame.Position-z).Magnitude<.3*m.s then ends+=1 end end end end assert(ends==10+m.guns,"gun "..i.."'s barrels end elsewhere: "..ends) continue end same(h,at*PARTS["House"..i],"house "..i) same(g,at*PARTS["Guns"..i],"barrels "..i) end
local walls={${walls.map(w=>`{${w.map(v=>+v.toFixed(3)).join(',')}}`).join(',')}}
for i,w in walls do walls[i]={inv=CFrame.new(table.unpack(w,1,12)):Inverse(),x=w[13]/2,y=w[14]/2,z=w[15]/2,round=w[16]==1,p=Vector3.new(w[1],w[2],w[3]),r=Vector3.new(w[13],w[14],w[15]).Magnitude/2} end
local function struck(p,near) for _,w in near do local d=p-w.p if d:Dot(d)<w.r*w.r then local q=w.inv*p if math.abs(q.X)<w.x-.5 and (w.round and q.Y*q.Y+q.Z*q.Z<(w.y-.5)^2 or not w.round and math.abs(q.Y)<w.y-.5 and math.abs(q.Z)<w.z-.5) then return w end end end end
-- the client
local tick0=0 local handler,frame local moved={} local shells,flashes=0,0
local client do
 local folder={GetChildren=function() return ITEMS end} local fort={Parent=1,FindFirstChild=function(_,n) return n=="Guns" and folder or nil end,GetAttribute=function(_,n) return if n=="At" then at else GUNS end}
 local workspace={FindFirstChild=function() return {FindFirstChild=function() return fort end} end,GetServerTimeNow=function() return tick0 end,CurrentCamera={CFrame=CFrame.new(0,Y,0)},BulkMoveTo=function(_,ps,cfs) for i,p in ps do if p.aim then moved[p.Name]=cfs[i] end end end}
 local game={GetService=function(_,n) return n=="ReplicatedStorage" and {Shared={FortGuns=FortGuns},WaitForChild=function() return {OnClientEvent={Connect=function(_,h) handler=h end}} end} or {PreRender={Connect=function(_,h) frame=h end}} end}
 local last={} local HB={blast=function(p) flashes+=1 last.p=p end,shell=function(from,to,fire,arrive,size,arc) shells+=1 assert((from-last.p).Magnitude<1e-6 and arrive>fire and arc>0) end}
 local script={Parent={HiveBattle=HB}} local require=function(m) return m end local Enum={BulkMoveMode={}}
 ;(function()
${read('src/client/FortGuns.client.luau')}
 end)() end
-- the battle
local math=setmetatable({random=random},{__index=math})
local Config={Flags={ally="blue",enemy="red"}} local HeroBody={} local MegaMap={} local Enum={RaycastFilterType={}} local RaycastParams={new=function() return {} end}
local wall=nil local workspace={Raycast=function() return wall end} local task={defer=function(g,...) g(...) end}
local hurt={} function HeroBody.hurt(h,d) hurt[h]=(hurt[h] or 0)+d end
local HEROES={} function MegaMap.heroes() return HEROES end function MegaMap.aboard() return false end
local function hullOf(l,t) return Layout.hull(l.attacks,l.post,l.post,1)+Vector3.new(0,Y,0) end
${fortFire}
local function world(live)
 local army=March.new(layout,live,{attack={300,300,300},defend={300,300,300}}) for _,b in army.blocks do b.army,b.x,b.z,b.there=true,b.home[1],b.home[2],true if b.beast then b.men=MegaArmy.BEAST end end BLOCKS=army.blocks
 local m={layout=layout,live=live,army=army,forts={},looked=0,turn=0,drill=0,hull={},dropped={},liners={},model=1}
 for i,p in Layout.posts(live) do m.liners[i]={post=p,attacks=i<=5} end
 for i,k in layout.forts do if k.kind~="light" then local c=CFrame.new(k.x,Y,k.z)*CFrame.Angles(0,math.pi,0)
  local guns=if k.kind=="medium" then (if k==f then GUNS elseif i%2==0 then "Corner towers" else "Towers on corners") else k.kind
  table.insert(m.forts,{name=tostring(i),kind=k.kind,guns=guns,front=k.front,sector=k.sector,side="defend",at=c,banners={{Color="red"}},shells={},foes={},battery=FortGuns.new(guns,c,random,0)}) end end
 local mine for _,k in m.forts do if k.kind==KIND and k.front==f.front and k.sector==f.sector then mine=k end end
 return m,mine
end
local function men(m,side,beast) local n=0 for _,b in m.army.blocks do if b.side==side and (beast or b.front==f.front) and (b.beast~=nil)==beast then n+=b.men end end return n end -- (beasts: of every front: they may stand out of this one fort's reach)
local function hero(side,x,z) local r={Position=Vector3.new(x,Y+Layout.height(layout,x,z)+3,z)} local h={side=side,root=r,hum={},hero={lightArmor=1,heavyArmor=0,toughness=1}} table.insert(HEROES,h) return h end
local shots,fired,first,cost,worst={},{},nil,0,0
local function run(m,mine,from,to,seen)
 for t=from,to,.2 do
  local c=os.clock() local v=fortFire(m,t) c=os.clock()-c cost+=c worst=math.max(worst,c)
  for _,e in m.forts do for _,s in e.shells do if not seen[s.s] then seen[s.s]=true local w=s.foe local key=if w.hive then "hive" elseif w.fort then "fort" else (function() for _,h in HEROES do if h.hum==w.key then return "hero" end end return if type(w.key)=="table" and w.key.beast or w.key and w.key.GetAttribute then "beast" else "troop" end)()
   assert(s.side~=e.side,"it shoots at its own side") seen[s.side..key]=(seen[s.side..key] or 0)+1 if e==mine then first=first or t fired[s.s[1]]=true table.insert(shots,{s.s,key}) end end end end
  if mine then for _,k in v do if k[1]==mine.name then tick0=t handler(k[1],k[2]) end end for q=0,1 do tick0=t+q*.1 frame() end end
 end
end
local m,mine=world({LIVE,LIVE,LIVE})
local a0,d0,b0=men(m,"attack",false),men(m,"defend",false)+men(m,"defend",true),men(m,"attack",true)
local foes={} local half=Layout.FORTS[KIND].X/2 for _,d in {150,400,700,1100,1500} do d+=half table.insert(foes,hero("attack",f.x+d,f.z+d)) end local friend=hero("defend",f.x+half+405,f.z+half+400)
local gone=false local drop={GetAttribute=function(_,k) return if k=="Start" then 0 elseif k=="Ground" then Vector3.new(f.x-1500,Y,f.z+1500) else nil end,SetAttribute=function() end,Destroy=function() gone=true end} table.insert(m.dropped,drop)
frame() local one={} run(m,mine,0,240,one)
local count=0 for _ in fired do count+=1 end
for _,k in {"troop","beast","hero","hive"} do assert((one["attack"..k] or 0)>0,"nobody shoots at the attackers' "..k) end
assert((one.defendfort or 0)>0 and (one.attackfort or 0)>0,"the forts of sector 3, captured, and those behind them don't fight")
local felled,beasts=a0-men(m,"attack",false),b0-men(m,"attack",true) assert(felled>0 and beasts>0 and men(m,"defend",false)+men(m,"defend",true)==d0,"it shelled its own, or nobody")
local hits_=0 for _,h in foes do hits_+=if hurt[h.hum] then 1 else 0 end assert(hits_>=4,"heroes hurt: "..hits_) assert(not hurt[friend.hum],"a friend was hurt")
assert(count>#MOUNTS*.4,"few guns ever fire: "..count) assert(shells>#shots*.8 and shells<=#shots and flashes==shells,"the clients see each: "..shells.." of "..#shots)
hurt={} wall=1 run(m,nil,240.2,260,{}) assert(not next(hurt),"hurt through a wall") wall=nil
-- front 2 falls: its forts change hands, and duel with those of the front beside it
HEROES={} local m2,mine2=world({LIVE,LIVE+1,LIVE}) d0=men(m2,"defend",false) a0=men(m2,"attack",false) local def=hero("defend",f.x+900,f.z+900) hero("attack",f.x+910,f.z+900) hurt={}
local two={} run(m2,nil,0,150,two) assert(mine2.side=="attack" and mine2.banners[1].Color=="blue","it changed hands")
assert((two.attackfort or 0)>0 and (two.defendfort or 0)>0,"forts of two sides don't fight") assert(two.defendhero and hurt[def.hum] and not hurt[HEROES[2].hum],"a captured fort's guns are the attackers'")
local quiet=0 for _,k in m2.forts do if k.battery then for _ in k.battery.out do quiet+=1 end end end assert(quiet>0,"no gun was ever silenced")
-- where they go
local off,hits,checked=0,0,0 local by={}
local function fly(g,spot,arc,why) -- its shell against the walls heroes bump into
 local y,p=FortGuns.aim(at,g,spot,arc) local _,_,z,b=meshes(g,y,p,0,1)
 local out=(HiveGuns.path(z,spot,.001,arc)-z).Unit off=math.max(off,math.deg(math.acos(math.clamp(out:Dot(b.LookVector),-1,1))))
 local long=(spot-z).Magnitude checked+=1 by[why]=by[why] or {0,0} by[why][2]+=1
 local from,to=at:Inverse()*z,at:Inverse()*spot local ux,uz=to.X-from.X,to.Z-from.Z local l=(ux*ux+uz*uz)^.5 ux/=l uz/=l
 local near={} for _,w in walls do local dx,dz=w.p.X-from.X,w.p.Z-from.Z if math.abs(dx*uz-dz*ux)<w.r and dx*ux+dz*uz>-w.r then table.insert(near,w) end end -- those under its way
 for d=0,long,6 do local q=at:Inverse()*HiveGuns.path(z,spot,d/long,arc) if math.max(math.abs(q.X),math.abs(q.Z))>700 then return end if struck(q,near) then hits+=1 by[why][1]+=1 return end end
end
local some={} for _,e in shots do local s,g=e[1],MOUNTS[e[1][1]] local y,p=FortGuns.aim(at,g,s[2],s[5]) assert(y>=g.lo and y<=g.hi and s[4]>s[3],"past its arc") some[e[2]]=some[e[2]] or {} table.insert(some[e[2]],e) end
for why,l in some do for i=1,#l,math.ceil(#l/90) do fly(MOUNTS[l[i][1][1]],l[i][1][2],l[i][1][5],why) end end
local edge=Layout.FORTS[KIND].X/2*1.42 local reach=0 -- and all round, for every gun, far and near
for i,g in MOUNTS do local any=false for a=0,350,30 do for _,e in {{2000,.4,"all round"},{edge+400,.8,"near"},{edge+200,1.2,"near"}} do local spot=Vector3.new(at.X+math.sin(math.rad(a))*e[1],Y,at.Z+math.cos(math.rad(a))*e[1]) if FortGuns.bears(at,g,spot,e[2]) then any=true fly(g,spot,e[2],e[3]) end end end if any then reach+=1 end end
local told={} for k,v in by do table.insert(told,k.." "..v[1].."/"..v[2]) end table.sort(told)
assert(off<6,"barrels point "..off.." degrees off their shells")
assert(hits<=checked*.015,"shells hit their own fort: "..table.concat(told,", ")) for _,v in by do assert(v[1]<=math.max(1,v[2]*.05),"shells hit their own fort: "..table.concat(told,", ")) end
for i,g in MOUNTS do local cf=moved["House"..i] if cf then local r=(FortGuns.frame(at,g).Rotation:Inverse()*cf).LookVector local y=math.atan2(-r.X,-r.Z) assert(y>=g.lo-.01 and y<=g.hi+.01 or y+2*math.pi<=g.hi+.01 or y-2*math.pi>=g.lo-.01,"gun "..i.." turned through a wall") end end
m.army=nil m.liners={} m.dropped={} HEROES={} m.drill=400 local drill={} run(m,nil,340.2,398,drill) assert(drill.attacktroop>100,"/mega fire")
local function list(s,side) local o={} for _,k in {"troop","beast","hero","hive","fort"} do table.insert(o,k.." "..(s[side..k] or 0)) end return table.concat(o,", ") end
return {#shots,count,first,felled,beasts,gone and "fell" or "stands",hits_,off,table.concat(told,", "),reach,cost/2341*1000,worst*1000,drill.attacktroop,list(one,"attack"),list(two,"attack"),list(two,"defend"),quiet}
`,'test',true)())[0]
const v=[...(said.values?.()??Object.values(said))]
console.log(`Passed: ${n} guns in the ${kind} fort's file, ${v[9]} can reach something; ${v[0]} shots by ${v[1]} of them in 240 s, the first at ${(+v[2]).toFixed(1)} s
  all forts' shots at the attackers: ${v[13]}; ${Math.round(v[3])} soldiers felled, ${Math.round(v[4])} off their beasts, the dropped Shellrazer ${v[5]}, ${v[6]} of 5 heroes hit
  once front 2 has fallen: at the attackers ${v[14]}; at the defenders ${v[15]}; ${v[16]} guns silenced
  barrels ${(+v[7]).toFixed(1)} degrees off at most; shells that touch their own fort: ${v[8]}; all forts ${(+v[10]).toFixed(1)} ms a step, ${(+v[11]).toFixed(0)} at worst; /mega fire: ${v[12]} shots`)
