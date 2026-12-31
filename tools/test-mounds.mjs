// Mounds of the dead (server/Mounds.luau, shared/MoundFloor.luau, shared/Surfaces.luau's raise): the wedges heroes walk on lie exactly where bugs stand, on flat
// ground and on a slope; lower by a wall, none through a thin one or by the stash; no map is made differently for them; they're capped, and cleared with the battle.
// npm install --no-save luau-web@1.5.1 && node tools/test-mounds.mjs
import fs from 'node:fs'
import path from 'node:path'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const SRC=path.join(import.meta.dirname,'../src'),read=f=>fs.readFileSync(f,'utf8').replaceAll('\r','')
// film-hero.mjs's stand-in for Roblox, as test-corpses.mjs borrows it
const film=read(path.join(import.meta.dirname,'film-hero.mjs'))
const cut=(a,b)=>{const i=film.indexOf(a),j=film.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return film.slice(i,j)}
const js=cut('const nums=','const state=')+cut('const mods=','const face=')
const {shared,mods}=new Function('fs','path','SRC','read','MODEL','CREW',js+'return {shared,mods}')(fs,path,SRC,read)
const world=new Function('shared','mods','return `'+cut('\nlocal clock=100','local Heroes=require(Shared.Heroes)')+'`')(shared,mods)
const state=await LuauState.createAsync()
try{console.log(await state.loadstring(world+`
RaycastParams={new=function() return {} end} workspace.Terrain=make("Terrain") workspace.Raycast=function() end
C.__eq=function(a,b) return a.Position==b.Position and a.XVector==b.XVector and a.YVector==b.YVector end
local Surfaces=(function() local script={Parent={Hills={},Config={Clash={widthMultiplier=1},Field={files=20,spacing=5}}}} local function require(x) return x end ${read(path.join(SRC,'shared/Surfaces.luau'))} end)()
local Config={Field={files=20,spacing=5},Corpses={limit=false}} local walls=function() return false end local root={Position=vec(0,3,0)} local people={{Character={PrimaryPart=root}}} local M=Surfaces.MOUND
local Mounds=(function()
 local game={GetService=function(_,n) return if n=="Players" then {GetPlayers=function() return people end} else {Shared={Surfaces=Surfaces,Config=Config}} end} local script={Parent={Nav={blocked=function(x,z) return walls(x,z) end}}} local function require(x) return x end
 ${read(path.join(SRC,'server/Mounds.luau'))} end)()
local Floor=(function() local script={Parent={Surfaces=Surfaces}} local function require(x) return x end ${read(path.join(SRC,'shared/MoundFloor.luau'))} end)()
local map=make("Model") map.Name="Map" map.Parent=workspace local ground=make("Part") ground.Name="Ground" ground.Color=Color3.new(.4,.5,.3) ground.Material="Grass" ground.Parent=map
local stash=make("Part") stash.Name="FoodStash" stash.Size=vec(8,4,8) stash.CFrame=CFrame.new(80,2,80) stash.Parent=map
local ant={s=0,stats={mass=2}}
-- every tile the map was given, as one text (Surfaces.raise)
local function sent() local all={} for name,text in map:GetAttributes() do if name:match("^Mound_%d+$") and text~="" then table.insert(all,text) end end table.sort(all) return table.concat(all,";") end
local now=0 local function look() now+=1.1 Mounds.step(now) end
local function die(x,z,n) for _=1,n do Mounds.add(ant,vec(x,0,z)) end end
local near,reach={vec()},100 local function wedges() Floor.step(near,reach) local f=map:FindFirstChild("Mounds") return if f then f.kids else {} end
local function level(slope) local g={cf=CFrame.new(0,-.5,0),size=vec(400,1,400)} Surfaces.build({},g,not slope,slope) end
-- whether a wedge has p in it: right at the back, sloping down to its front
local function inside(p) for _,w in wedges() do local q,s=w.CFrame:PointToObjectSpace(p),w.Size if math.abs(q.X)<=s.X/2+1e-3 and math.abs(q.Y)<=s.Y/2+1e-3 and math.abs(q.Z)<=s.Z/2+1e-3 and q.Y/s.Y<=q.Z/s.Z+1e-3 then return true end end return false end

for _,slope in {false,function(x,z) return x*.2+z*.1 end} do
 level(slope) local sum=Surfaces.sum() local bare=Surfaces.ground(M,M)
 die(M,M,7) look() assert(Surfaces.ground(M,M)==bare and #wedges()==0,"a few bodies are no heap")
 die(M,M,1) look() assert(math.abs(Surfaces.ground(M,M)-bare-.5)<1e-4 and #wedges()==16,"the 8th raises it half a stud, in four squares")
 for _,w in wedges() do assert(w.Transparency==1 and w.CanCollide~=false,"stood on, not seen") end
 die(M,M,500) die(2*M,M,20) die(-M,-2*M,30) look() assert(Surfaces.ground(2*M,2*M)-(if slope then slope(2*M,2*M) else 0)<2.01,"two studs a look, so no hero ends up in it") for _=1,6 do look() end assert(math.abs(Surfaces.ground(M,M)-bare-3)<1e-4,"a low corner's no peak") assert(math.abs(Surfaces.ground(2*M,2*M)-(if slope then slope(2*M,2*M) else 0)-5)<1e-3,"five studs at most")
 assert(not Surfaces.clear(vec(0,Surfaces.ground(0,2*M)+1,2*M),vec(4*M,Surfaces.ground(4*M,2*M)+1,2*M)),"which stops a shot through it") if not slope then assert(Surfaces.clear(vec(0,Surfaces.ground(0,2*M)+2.5,2*M),vec(4*M,Surfaces.ground(4*M,2*M)+2.5,2*M)),"but not a turret's") end
 local n=0
 for x=-23.3,35.9,.83 do for z=-35.03,23.9,.79 do
  local y=Surfaces.ground(x,z) local up=y-(if slope then x*.2+z*.1 else 0)
  if up>.1 then n+=1 assert(inside(vec(x,y-.03,z)) and not inside(vec(x,y+.3,z)),"the wedges aren't where bugs stand at "..x..", "..z)
   local f=Surfaces.frame(0,x,z,0) assert(f.UpVector.Y>(if slope then .5 else .64),"a gentle side, "..f.UpVector.Y) assert(math.abs(f.Position.Y-y)<1e-4 and math.abs(Surfaces.stand(0,x,z,0).Y-y)<1e-4) end
 end end
 assert(n>200,"only "..n.." tried") assert(Surfaces.sum()==sum,"no surface changed")
 for _,w in wedges() do assert(not Surfaces.solid(w),"no wall to Nav or Surfaces") end
 -- a client, from the attribute alone
 local text,had=sent(),Surfaces.ground(12,9) Surfaces.raise("") assert(Surfaces.ground(12,9)~=had) Surfaces.raise(text) assert(Surfaces.ground(12,9)==had,"a client's mounds are the server's")
 Mounds.clear() assert(#wedges()==0 and sent()=="" and Surfaces.ground(M,M)==bare,"gone with the battle")
end

-- on hills that curve between the corners, bugs stand on the wedges or on the hill, whichever shows
local function hill(x,z) return 3*math.sin(x/9)+2*math.cos(z/7) end level(hill) die(2*M,2*M,99) die(3*M,2*M,20) die(-2*M,0,60) look() local on,off=0,0
for x=-30.07,30,.9 do for z=-15.04,30,.87 do local y,b=Surfaces.ground(x,z),Surfaces.ground(x,z)-Surfaces.rise(x,z) assert(math.abs(y-Surfaces.frame(0,x,z,0).Position.Y)<1e-4)
 if y>b+.1 then on+=1 assert(inside(vec(x,y-.03,z)) and not inside(vec(x,y+.03,z)),"in the air over a hill at "..x..", "..z) else off+=1 assert(not inside(vec(x,y+.13,z)),"under a wedge at "..x..", "..z) end end end assert(on>200 and off>200) Mounds.clear()
assert(map:FindFirstChild("Mounds").ModelStreamingMode==Enum.ModelStreamingMode.Persistent,"never streamed out")

-- a change tells where: heights read anywhere else still hold, also between two changes (Bugs.luau and BugView.luau keep theirs)
level(false) Surfaces.raise("-3 -3 12;4 4 6") local was={} for x=-80,80,5 do for z=-80,80,5 do was[x*1000+z]=Surfaces.ground(x,z) end end
Surfaces.raise("-3 -3 1;4 4 6;5 0 3") local n,out,told=0,0,0
for x=-80,80,5 do for z=-80,80,5 do local held=not Surfaces.moundMoved(x,z) if held then out+=1 else told+=1 end if Surfaces.ground(x,z)~=was[x*1000+z] then n+=1 assert(not held,"changed where it wasn't told") end end end
assert(n>5 and out>200 and told<n*4,n.." changed, "..out.." elsewhere, "..told.." told of") Surfaces.raise("")

level(false)
walls=function(x,z) return x>=37 and x<=40 end
die(36,0,99) die(84,84,99) die(200,0,99) look() assert(#wedges()==0,"none through a thin wall, on the stash or over the map's edge")
Mounds.add({s=3,stats={mass=2}},vec()) for _=1,99 do Mounds.add({s=3,stats={mass=2}},vec()) Mounds.add({s=0,stats={mass=1000,static=true}},vec()) end look() assert(#wedges()==0,"nor for the dead on a roof, or a turtle")
Mounds.clear()
-- against a thick one a pile rises too, but no higher than a turret fires over
walls=function(x,z) return x>=38 and x<=60 end die(36,0,99) die(42,0,99) die(24,0,99) for _=1,4 do look() end
assert(Surfaces.ground(36,0)==2.5 and Surfaces.ground(42,0)==2.5 and Surfaces.ground(24,0)==5,"solid up to the wall: "..Surfaces.ground(36,0)..", "..Surfaces.ground(42,0)..", "..Surfaces.ground(24,0))
walls=function() return false end Mounds.clear()
-- a block kept as numbers: its dead lie along its front rank, all of them, in one go
local function high() local k=0 for _ in sent():gmatch("%d+ %-?%d+ (%x+)") do k+=#_ end return k end
local block={cx=0,cz=60,fx=0,fz=1,s=0,members={}} for i=1,200 do block.members[i]=ant end
Mounds.fallen(block,150) for _=1,6 do look() end
local n=high() assert(n>=5,"a routed block leaves a line of mounds, not "..n)
for i,j,run in sent():gmatch("(%-?%d+) (%-?%d+) (%x+)") do assert(tonumber(j)>=9 and tonumber(j)+#run-1<=11 and math.abs(tonumber(i))*M<=60,"along its front rank") end
Mounds.clear() block.s=4 Mounds.fallen(block,150) look() assert(high()==0,"but not up on a roof") Mounds.clear()
Mounds.fallen({x1=-150,z1=-60,x2=150,z2=-60,members=block.members},900) for _=1,4 do look() end assert(high()>=12,"a regiment too: "..high()) Mounds.clear()

-- heaps all over: every one of them rises, a few at a time, wherever the players are, and stays
local g={cf=CFrame.new(0,-.5,0),size=vec(4000,1,4000)} Surfaces.build({},g,true) local all=0
for i=-30,30 do for j=-25,25 do all+=1 die(i*M,j*M,30) end end look() assert(high()==60,"a few at a time, not "..high())
for _=1,4*math.ceil(all/60)+2 do look() end assert(high()>=all-16,"all "..all.." of them but the stash's, not "..high()) all=high()
root.Position=vec(1500,3,0) for _=1,5 do look() end assert(high()==all,"and they stay") local parts=#wedges()
local text=sent() for _=1,5 do look() end assert(sent()==text,"at rest")
-- a pile that grows sends its own tile, and no more; a client that hears only that has the same ground
local had=table.clone(map:GetAttributes()) die(200*M,2*M,30) look() local tiles,letters=0,0 for name,text in map:GetAttributes() do if had[name]~=text then tiles+=1 letters+=#text end end assert(tiles==1 and letters<12,"one small tile, not "..tiles.." of "..letters)
do local all=table.clone(Surfaces.heaps()) Surfaces.raise("") for name,text in map:GetAttributes() do local tile=tonumber(name:match("^Mound_(%d+)$")) if tile then Surfaces.raise(text,{[tile]=true}) end end for k,h in all do assert(Surfaces.heaps()[k]==h) end for k in Surfaces.heaps() do assert(all[k]) end end
-- only round heroes: a few, wherever they are, moved along with them; and a ray that finds no wedge finds the pile
near,reach={vec(-60,0,3)},36 local few=#wedges() assert(few<=4*13*13 and few>4*100,"round one hero: "..few) local made=0 do local was=Instance.new Instance.new=function(c,...) if c=="WedgePart" then made+=1 end return was(c,...) end end
for x=-60,60 do near={vec(x,0,3)} local n=#wedges() assert(n<=few+4*13) local y=Surfaces.ground(x+.3,3.2) if Surfaces.rise(x+.3,3.2)>.1 then assert(inside(vec(x+.3,y-.03,3.2)),"nothing under him at "..x) end end assert(made<=4*13*2,"moved along, not made: "..made)
near={} assert(#wedges()==0,"nobody, nothing") near={vec()} reach=100
for i=0,40 do local x,z=-70+i*3.3,-20+i*1.7 local top=Surfaces.ground(x,z) local p,up=Surfaces.pileOn(vec(x,200,z),vec(x,0,z)) if top>.05 then assert(p and math.abs(p.Y-top)<.04 and up.Y>.5,"a ray down finds its top: "..tostring(p).." "..top) else assert(not p) end assert(not Surfaces.pileOn(vec(x,200,z),vec(x,top,z)),"not twice") end
do local p=Surfaces.pileOn(vec(-400,20,0),vec(-160,0,0)) assert(p and p.X<-165 and p.Y>.5,"aslant, its near side: "..tostring(p)) end
Mounds.clear() look() assert(#wedges()==0) assert(not Surfaces.pileOn(vec(0,200,0),vec()))
-- with the limit on: only those nearest to him, wherever he goes
Config.Corpses.limit=true root.Position=vec(-150,3,0) for i=-30,30 do for j=-25,25 do die(i*M,j*M,30) end end for _=1,40 do look() end
assert(high()==600,"600 corners at most, not "..high()) assert(Surfaces.ground(-144,0)>=3 and Surfaces.ground(144,0)==0,"the nearest to him")
root.Position=vec(150,3,0) for _=1,60 do look() end assert(high()==600 and Surfaces.ground(144,0)>=3 and Surfaces.ground(-144,0)==0,"and they follow him")
return "Passed: wedges and bugs agree on flat ground and a slope; none by walls or the stash; blocks' dead count; no limit ("..all.." corners, "..parts.." wedges in reach, 4 a square if every square had them: "..(all*4).." and more, round one hero "..few..", "..#text.." characters sent); cleared"
`,'mounds',true)())}finally{state.destroy()}
