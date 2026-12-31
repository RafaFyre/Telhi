// The bodies killed bugs leave (client/Corpses.luau), on the real models: cut in half or smashed, every part ends up in one piece, on the ground;
// with gore off a body is whole and there's no blood; the furthest go first, and a cleared battle leaves none.
// Those that fall on each other lie in a heap, and mounds are filled with more. The server's meshes (server/CorpseBake.luau) are the size and shape of
// the parts they're fused from, and lie where those would; what's taken away is used again.
// npm install --no-save luau-web@1.5.1 && node tools/test-corpses.mjs
import fs from 'node:fs'
import path from 'node:path'
import {spawn} from 'node:child_process'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
// Two halves, run at once: "bake", the models and the server's meshes, and "lay", the client's bodies.
const HALF=process.argv[2]
if(!HALF){const codes=await Promise.all(['bake','lay'].map(h=>new Promise(done=>spawn(process.execPath,[import.meta.filename,h],{stdio:'inherit'}).on('close',done))));process.exit(codes.some(c=>c)?1:0)}
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const SRC=path.join(import.meta.dirname,'../src'),read=f=>fs.readFileSync(f,'utf8').replaceAll('\r','')
// film-hero.mjs's stand-in for Roblox: how it reads the models, and its Luau down to the game's own modules
const film=read(path.join(import.meta.dirname,'film-hero.mjs'))
const cut=(a,b)=>{const i=film.indexOf(a),j=film.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return film.slice(i,j)}
const js=cut('const nums=','const state=')+cut('const mods=','const face=')
const {shared,mods}=new Function('fs','path','SRC','read','MODEL','CREW',js+'return {shared,mods}')(fs,path,SRC,read,true)
const world=new Function('shared','mods','return `'+cut('\nlocal clock=100','local Heroes=require(Shared.Heroes)')+'`')(shared,mods)
const client=f=>`(function() ${read(path.join(SRC,'client',f+'.luau'))} end)()`
const state=await LuauState.createAsync()
try{console.log(await state.loadstring(world+`
local Units,Config=require(Shared.Units),require(Shared.Config)
local Random={new=function(s) return {NextNumber=function(_,a,b) s=(s*16807+11)%2147483647 return a+(b-a)*(s/2147483647) end} end}
local beat RunService.p.Heartbeat={Connect=function(_,f) beat=f end}
local drops=0 function IM:Emit(n) drops+=n end make("Terrain").Parent=workspace workspace:FindFirstChild("Terrain") for _,c in workspace.kids do if c.p.ClassName=="Terrain" then c.Name="Terrain" end end
local player=Players.LocalPlayer player:SetAttribute("Gore",true) player:SetAttribute("NearbyDetail",30)
local kinds={} for _,u in Units.list do if not u.girth and not u.static then table.insert(kinds,u) end end
local function model(k) return Units.build(kinds[k]) end
local bodyOf={} local BugView={look=function(v) if not v.body and not bodyOf[v.kind] then bodyOf[v.kind]=model(v.kind).Body end local b=v.body or bodyOf[v.kind] return {stats=kinds[v.kind],tilt=b.CFrame.Rotation,radius=2} end,dead=model,tint=function(q,k,ally) q.Color=if ally then Color3.new(0,0,1) else Color3.new(1,0,0) end,fallen=function() end,blocks={}}
local raised={} local heap,Surfaces=0,{moundTurn=0,moundChanged={},MOUND=12,corner=function(i,j) return (i+4096)*8192+j+4096 end,heaps=function() return raised end,look=function() return Color3.new(.4,.5,.3),"Grass" end}
Shared.Surfaces.p.source=#sources+1 sources[#sources+1]=function() Surfaces.below=function() end Surfaces.ground=function() return heap end Surfaces.rise=function() return heap end Surfaces.clear=function() return true end Surfaces.stand=function(_,x,z,h) return vec(x,heap+h,z) end Surfaces.frame=function(_,x,z,h) return CFrame.new(x,heap+h,z) end return Surfaces end
local Shapes=require(Shared.CorpseShapes) local BodyNet=require(Shared.BodyNet)
for _,m in Shared:GetDescendants() do if m.p.ClassName=="MeshPart" then m.p.MeshId=m.p.id or "mesh" m.p.TextureID="" elseif m.p.ClassName=="SpecialMesh" then m.p.Offset=vec() m.p.MeshId=m.p.id or "mesh" elseif m.p.Shape=="Enum.Block" then m.p.Shape=Enum.PartType.Block end end
do local was=Instance.new Instance.new=function(c,up) local i=was(c,up) if c=="SpecialMesh" then i.p.Offset=vec() end if i.p.Shape=="Enum.Block" then i.p.Shape=Enum.PartType.Block end return i end end
local Gore=${client('Gore')}
local comes local script={Parent={BugView=function() return BugView end,Gore=function() return Gore end}}
local asks,asking=0,make("RemoteEvent") asking.Name="Bodies" asking.Parent=RS function IM:FireServer() asks+=1 end
local room,slow,threads,made=false,false,{},nil local ClientAsset={} local clientWarnings={}
local Corpses=(function() local warn=function(t) table.insert(clientWarnings,t) end local AssetStand=setmetatable({},{__index=ClientAsset}) local was=game local game={GetService=function(_,n) return if n=="AssetService" then AssetStand else was:GetService(n) end} local Content={fromObject=function(m) return {mesh=m} end}
 local task=setmetatable({spawn=function(f,...) local co=coroutine.create(f) table.insert(threads,co) assert(coroutine.resume(co,...)) end},{__index=task})
 return ${client('Corpses').replace('task.spawn(function()\n\tlocal bank','comes=function(f) for _,k in f:GetChildren() do came(k) end end\ntask.spawn(function() if true then return end\n\tlocal bank').replace(/return Corpses(?=\s+end\)\(\)$)/,'Corpses.held=function() local live,cold,spares=0,0,0 for _,s in squares do for _ in s.bodies do live+=1 end if s.cold then cold+=buffer.len(s.cold)//COLD end end for _,f in spare do spares+=#f end return live,cold,spares end return Corpses')} end)()
local folder=workspace:FindFirstChild("Corpses") assert(asks==1,"asks for the bodies there are")
local clones=0 do local was=IM.Clone IM.Clone=function(s) if s.p.ClassName=="Part" or s.p.ClassName=="MeshPart" then clones+=1 end return was(s) end end
local notes={} local bulk=0 do local was=workspace.p.BulkMoveTo workspace.p.BulkMoveTo=function(...) bulk+=1 return was(...) end end
local function bringIn(f) comes(f) end
local function count(n) local k=0 for _,c in folder.kids do if n==nil or c.p.ClassName==n or c.p.Name==n then k+=1 end end return k end
local function run(t) for _=1,math.ceil(t*60) do clock+=1/60 local now=threads threads={} for _,co in now do if coroutine.status(co)=="suspended" then assert(coroutine.resume(co)) if coroutine.status(co)=="suspended" then table.insert(threads,co) end end end beat() end end

local HALF="${HALF}"
-- every model, both ways
local cutInTwo,dropped=0,0
for k,u in if HALF=="bake" then kinds else {} do for _,how in {"cleave","smash"} do
 local m=model(k) local before=0 for _,q in m:GetDescendants() do if q:IsA("BasePart") and q.Transparency<1 then before+=1 end end
 local pieces,own=Shapes.split(m,how) local seen,n={},0
 for _,piece in pieces do for _,p in piece do assert(not seen[p.part],u.name..": a part in two pieces") seen[p.part]=true n+=1 assert(p.size.X==p.size.X and p.size.Magnitude>0) end end
 if how=="cleave" then
  assert(own==2 and #pieces[1]>1 and #pieces[2]>1,u.name.." isn't in two halves") assert(n>=before+3,u.name..": its Body isn't cut, or a part is lost") cutInTwo+=1
 else -- each limb and the head whole, the trunk in two; nothing lying about on its own
  local torn=0 for _,q in model(k):GetDescendants() do if q:IsA("BasePart") and q.Transparency<1 and table.find({"Head","Leg","Arm","WeaponArm","FlagArm"},q.Name) then torn+=1 end end
  assert(own==torn+2 and n>=before+torn+2,u.name..": "..#pieces.." pieces of "..torn.." limbs, "..n.." parts of "..before)
  for i,piece in pieces do if i>own then break end local has={} for _,p in piece do has[p.part.Name]=true if p.part.Name=="Eye" and p.part.Parent.Name=="Head" then has.Look=true end end assert(#piece>1,u.name..": a piece of nothing but "..piece[1].part.Name)
   assert(not has.Look or has.Head,u.name..": an eye off its head") assert(not has.Shin or has.Leg,u.name..": a shin off its leg") assert(not has.Forearm or has.Arm,u.name..": a forearm off its arm") end
 end
 -- what it held is a piece of its own, and nothing else is
 for i,piece in pieces do for _,p in piece do local arms,at=false,p.part while at~=m do arms=arms or at.Name=="Weapon" or at.Name=="Shield" at=at.Parent end assert(arms==(i>own),u.name..": "..p.part.Name..(if arms then " still in its hand" else " dropped")) if arms then dropped+=1 end end end
 for _,q in m:GetDescendants() do if q:IsA("BasePart") and q.Transparency<1 then assert(seen[q],u.name..": "..q.Name.." is in no piece, so it'd be left where the model was made") end end
end end


-- how many bodies are laid, and whether whole or by few parts: what's near enough has its Body
local way=vec(0,0,-1) local at=vec(0,2,0)
local function bodies() local n=0 for _,q in folder.kids do if q.p.Name~="Pool" then n+=1 end end return n end
local function find(name) local out={} for _,q in folder.kids do if q.p.Name==name then table.insert(out,q) end end return out end
local function look(x,y,z) workspace.CurrentCamera.CFrame=CFrame.new(x,y,z) end
local function turn(to) heap=to Surfaces.moundTurn+=2 end
look(0,5,10)
local a,b=CFrame.new(0,5,0),CFrame.new(3,1,0) assert((Corpses.arc(a,b,1,0).Position-a.Position).Magnitude<1e-6 and Corpses.arc(a,b,1,1)==b and Corpses.arc(a,b,1,.5).Y>5,"thrown up, and lands")

-- one falls, part by part while its meshes haven't come: thrown, then at rest on the ground, its middle there, its pupils pale, in one part of blood
for _,how in {"","cleave","smash"} do
 assert(Corpses.add(at,1,1,true,how,way,how~="")) assert(bodies()>0,"there at once, not a frame later") local from=folder.kids[1].CFrame run(1.5)
 assert(#find("Pool")==(if how=="" then 1 else #find("Pool")) and bodies()>0) assert(folder.kids[1].CFrame~=from,"it fell")
 if how=="" then assert(math.abs(find("Body")[1].CFrame.Y)<.01,"its middle on the ground") local pale=0 for _,q in folder.kids do if q.p.Name:find("Pupil") then pale+=1 assert(q.Color.R>.85 and q.Color.R<.98) end end assert(pale==2,"both of them, not "..pale) end
 local n=#folder.kids local still=folder.kids[1].CFrame run(.3) assert(folder.kids[1].CFrame==still and #folder.kids==n,"at rest")
 Corpses.clear() assert(#folder.kids==0,"cleared")
end
assert(HALF=="lay" or dropped>500,"hardly a weapon: "..dropped)

-- the server's side: Roblox's meshes, each upload a box that's off its own middle
local yields=0 local step={} local bakes,reads,refused=0,0,nil
local function editable()
 local m={v={},n={},u={},c={},f={},gone=false} local function add(t) return function(_,x) assert(not m.gone) table.insert(t,x) return #t end end
 m.AddVertex,m.AddNormal,m.AddUV,m.AddColor=add(m.v),add(m.n),add(m.u),add(m.c)
 m.AddTriangle=function(_,x,y,z) assert(m.v[x] and m.v[y] and m.v[z]) table.insert(m.f,{x,y,z}) return #m.f end
 m.SetFaceNormals=function(_,f,t) for _,k in t do assert(m.n[k],"no such normal") end m.f[f].n=t end m.SetFaceUVs=function(_,f,t) for _,k in t do assert(m.u[k],"no such uv") end end m.SetFaceColors=function(_,f,t) for _,k in t do assert(m.c[k],"no such colour") end m.f[f].c=t end
 local function ids(t) return function() local o={} for i in t do table.insert(o,i) end return o end end
 m.GetVertices,m.GetFaces=ids(m.v),ids(m.f) m.GetPosition=function(_,i) return m.v[i] end m.GetNormal=function(_,i) return m.n[i] end m.GetUV=function(_,i) return m.u[i] end m.GetColor=function(_,i) return m.c[i] end
 m.GetFaceVertices=function(_,f) return m.f[f] end m.GetFaceNormals=function(_,f) return m.f[f].n end m.GetFaceUVs=function(_,f) return m.f[f].u end m.GetFaceColors=function(_,f) return m.f[f].c end
 m.BatchAdd=function(_,what,list,alphas) what=what:match("%w+$") if what=="Color" then assert(#alphas==#list) end local add=({Vertex=m.AddVertex,Normal=m.AddNormal,Color=m.AddColor})[what] local ids={} for i,x in list do ids[i]=if add then add(m,x) else m:AddTriangle(x[1],x[2],x[3]) end return ids end
 m.BatchSetFaceAttributes=function(_,fs,t) assert(#fs==#t) local n=if m.seen then "c" else "n" m.seen=not m.seen for i,f in fs do for _,k in t[i] do assert(m[n][k],"no such "..n) end m.f[f][n]=t[i] end end m.RemoveUnused=function() end
 m.Destroy=function() m.gone=true end return m end
local function box() local m=editable() for x=0,1 do for y=0,1 do for z=0,1 do table.insert(m.v,vec(5+x*2,y*3-1,z*4)) end end end
 m.n={vec(1),vec(-1),vec(0,1),vec(0,-1),vec(0,0,1),vec(0,0,-1)} m.u={Vector2.new(0,0)} m.c={Color3.new(1,1,1)}
 for i,q in {{5,7,8,6},{1,2,4,3},{3,4,8,7},{1,5,6,2},{2,6,8,4},{1,3,7,5}} do table.insert(m.f,{q[1],q[2],q[3],q[4],n={i,i,i,i},u={1,1,1,1},c={1,1,1,1}}) end return m end
local pictured,bare=0,0 for _,m in Shared:GetDescendants() do if m.p.ClassName=="SurfaceAppearance" and not m.p.ColorMapContent then m.p.ColorMapContent={} bare+=1 end end assert(bare>0,"no skin without a picture to try")
local Asset={CreateEditableImageAsync=function(_,c) assert(c.uri and c.uri~="" and c.uri~="nil","Failed to load texture "..tostring(c.uri)) pictured+=1 local b=buffer.create(8*8*4) buffer.fill(b,0,200) return {Size=Vector2.new(8,8),ReadPixelsBuffer=function() return b end,Destroy=function() end} end,CreateEditableMesh=function() return editable() end,
 CreateEditableMeshAsync=function(_,c) reads+=1 if refused then error(refused) end return box() end,
 CreateDataModelContentAsync=function(_,c) assert(#c.mesh.f>0,"an empty mesh") return Enum.CreateContentResult.Success,c end,
 CreateMeshPartAsync=function(_,c) bakes+=1 local low,high=vec(1,1,1)*9e9,vec(1,1,1)*-9e9 for _,p in c.mesh.v do low,high=low:Min(p),high:Max(p) end
  assert((low+high).Magnitude<1e-3,"round its own middle") local q=make("MeshPart") q.Size=high-low q.p.made={v=table.clone(c.mesh.v),n=table.clone(c.mesh.n),f=table.clone(c.mesh.f),c=table.clone(c.mesh.c)} q.p.MeshId="made" return q end}
do local was=K.__index K.__index=function(s,k) if k=="ToHex" then return function(c) return string.format("%02x%02x%02x",math.round(c.R*255),math.round(c.G*255),math.round(c.B*255)) end end return was(s,k) end end
-- (the client's: as the server's, but there may be no room, and it may take some frames)
ClientAsset.CreateEditableMesh=function() return if room then editable() else nil end ClientAsset.CreateDataModelContentAsync=function(_,c) if slow then for _=1,5 do coroutine.yield() end end return Asset:CreateDataModelContentAsync(c) end ClientAsset.CreateMeshPartAsync=function(_,c) return Asset:CreateMeshPartAsync(c) end
local warnings={} local warn=function(t) table.insert(warnings,t) end
local spawned={} local busy=0
local function server(kindsNow)
 local script={Parent={}} local Content={fromUri=function(u) return {uri=u} end,fromObject=function(m) return {mesh=m} end}
 local task={spawn=function(f,...) local co=coroutine.create(f) table.insert(spawned,co) assert(coroutine.resume(co,...)) end,wait=function() coroutine.yield() end}
 local os={clock=function() busy+=.0001 return busy end}
 local was=game local game={GetService=function(_,n) return if n=="AssetService" then Asset elseif n=="ReplicatedStorage" then RS else was:GetService(n) end}
 local real=require local function require(m) if m==Shared.BugNet then return {kinds=kindsNow} end return real(m) end
 return (function() ${read(path.join(SRC,'server/CorpseBake.luau'))} end)() end
local function work() local n=0 while true do local any=false for _,co in spawned do if coroutine.status(co)=="suspended" then any=true n+=1 local ok,why=coroutine.resume(co) assert(ok,why) end end if not any then break end end table.clear(spawned) return n end
local function box8(cf,s,low,high) for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do local p=cf*vec(s.X*x/2,s.Y*y/2,s.Z*z/2) low,high=low:Min(p),high:Max(p) end end end return low,high end
local fewest,most,sum,partsWere,far=99,0,0,0,0 local bank local allMade=0
if HALF=="bake" then
local Bake=server(kinds) bank=RS:FindFirstChild("CorpseMeshes") assert(bank)
Bake.want(1) Bake.want(1) assert(#bank.kids==0,"not in the middle of a spawn") local frames=work() assert(#warnings==0,warnings[1]) assert(frames>3,"a bit a frame, not "..frames) assert(#bank.kids==2,"near and far: "..#bank.kids)
for k in kinds do Bake.want(k) end work() assert(#warnings==0,warnings[1]) assert(#bank.kids==#kinds*2,"every kind: "..#bank.kids) allMade=bakes
do local few,n=server(kinds),0 few.want(1) few.gore("smash") few.gore("cleave") few.gore("") for k in kinds do if k%4==1 then few.want(k) n+=1 end end work() assert(#warnings==0,warnings[1]) local b=RS.kids[#RS.kids] assert(#b.kids==n*6+1,"a kind of every four each way, and the blood: "..#b.kids)
 for _,f in table.clone(b.kids) do if bank:FindFirstChild(f.p.Name) then f:Destroy() else f.Parent=bank end end b:Destroy() end

-- each is the size and shape of what it's made from, right way out
for k,u in kinds do for _,how in {"","cleave","smash"} do for _,tier in {"near","far"} do
 local f=bank:FindFirstChild(k.." "..how.." "..tier) if not f then assert(how~="" and k%4~=1) continue end local pieces=Shapes.pieces(model(k),how,if tier=="near" then "full" else "far") assert(f:GetAttribute("Count")==#f:GetDescendants() and f:GetAttribute("Own")==pieces.own and #f.kids==#pieces)
 local n=0
 for i,piece in ipairs(pieces) do local low,high=vec(1,1,1)*9e9,vec(1,1,1)*-9e9 local l2,h2=low,high local balls,skip=false,false
  for _,p in piece.parts do if how=="" then partsWere+=if tier=="near" then 1 else 0 end local sm=p.part:FindFirstChildOfClass("SpecialMesh") skip=skip or sm and sm.MeshType==Enum.MeshType.FileMesh if sm or p.part.Shape~=nil and p.part.p.ClassName=="Part" and p.part.Shape~=Enum.PartType.Block then balls=true end low,high=box8(p.cf,if sm then p.part.Size*sm.Scale else p.part.Size,low,high) end
  local from=f:FindFirstChild(tostring(i)) assert((from:GetAttribute("Main").Position-piece.main.cf.Position).Magnitude<1e-6)
  for _,q in from.kids do n+=1 assert(q.p.made,u.name..": not fused") assert(q.Anchored and not q.CanCollide and not q.CanQuery) for _,p in q.p.made.v do p=q:GetAttribute("At")*p l2,h2=l2:Min(p),h2:Max(p) end end
  if skip then continue end local slack=if balls then math.huge else 2e-3 assert((l2-low).X>-2e-3 and (l2-low).Y>-2e-3 and (l2-low).Z>-2e-3 and (high-h2).X>-2e-3 and (high-h2).Y>-2e-3 and (high-h2).Z>-2e-3,u.name..": sticks out of its parts") assert((l2-low).Magnitude<slack and (high-h2).Magnitude<slack,u.name..": smaller than its parts")
 end
 if how=="" then if tier=="near" then fewest,most,sum=math.min(fewest,n),math.max(most,n),sum+n else far+=n end end
end end end
local checked=0 for _,f in bank.kids do for _,q in f:GetDescendants() do local g=q.p.made if g and checked<40000 then for _,t in g.f do local a,b,c=g.v[t[1]],g.v[t[2]],g.v[t[3]] local out=(b-a):Cross(c-a) if out.Magnitude>1e-7 then checked+=1 assert(out.Unit:Dot(g.n[t.n[1]])>0,q:GetFullName().." is inside out") end end end end end
for _,f in table.clone(bank.kids) do f:Destroy() end bank:Destroy()

-- a mesh that may not be read: that kind is laid part by part, with one warning, and nothing stops
refused="no permission" local Again=server(kinds) Again.want(1) Again.want(2) work() assert(#warnings==1,"told once, not "..#warnings) bank=RS:FindFirstChild("CorpseMeshes") assert(#bank.kids==4,"but they come") refused=nil bank:Destroy()
return string.format("Passed: %d kinds in half, smashed and whole; fused into %d to %d meshes near (%.1f, from %.0f parts) and %.1f far, %d meshes made in all",#kinds,fewest,most,sum/#kinds,partsWere/#kinds,far/#kinds,allMade)
end

-- the client, given them: the same bodies in the same places, in far fewer parts, near and far
local function extent() local low,high=vec(1,1,1)*9e9,vec(1,1,1)*-9e9 for _,q in folder.kids do if q.p.Name~="Pool" then if q.p.made then for _,p in q.p.made.v do p=q.CFrame*p low,high=low:Min(p),high:Max(p) end else low,high=box8(q.CFrame,q.Size,low,high) end end end return low,high end
-- (a kind all of boxes, so that the two can be measured alike)
local boxy for k,u in kinds do local all=true for _,q in model(k):GetDescendants() do if q.p.ClassName=="Part" or q.p.ClassName=="SpecialMesh" then all=false end end if all and not boxy and u.weapons and next(u.weapons) then boxy=k end end assert(boxy)
look(0,5,10) for i=1,3 do Corpses.add(vec(i*9,2,0),i,boxy,true,"",way,false) end run(2) local n0,low,high=bodies(),extent()
local Third=server(kinds) for k=1,12 do Third.want(k) end Third.want(boxy) Third.gore("cleave") work() bank=RS:FindFirstChild("CorpseMeshes") bringIn(bank) run(1)
local n1,l2,h2=bodies(),extent() assert(n1<n0/4,"fused: "..n0.." to "..n1) assert((low-l2).Magnitude<.02 and (high-h2).Magnitude<.02,"but where and as big as they were: "..(low-l2).Magnitude.." "..(high-h2).Magnitude)
look(0,5,2000) run(1) local n2=bodies() assert(n2>=3 and n2<=n1,"far ones are fewer parts yet") look(0,5,10) run(1) assert(bodies()==n1)
local made=clones for i=1,20 do look(0,5,if i%2==0 then 10 else 2000) run(.6) end assert(clones==made,"none is made again for a camera that comes and goes, not "..clones-made) Corpses.clear() assert(#folder.kids==0)
-- thousands: every one of them is drawn, however far, and they cost nothing at rest
local function many(n) for i=1,n do Corpses.add(vec((i%70)*6-200,2,(i//70)*6-60),i,1+i%12,true,"",vec(),false,nil,0,true) if i%50==0 then run(.05) end end run(4) end
many(2000) local bloods=#find("Pool") assert(bloods==2000,"all 2000: "..bloods) local laidParts=bodies() run(1) local moves=bulk run(3) assert(bulk==moves,"nothing moves at rest")
made=clones local seen=#folder.kids for i=1,600 do look(-100+i/60*20,5,0) run(1/60) end local walked=clones-made Corpses.clear() assert(#folder.kids==0)

-- a team's colours are its own, whichever fused part they're used for next
local banner for k in kinds do if #model(k):GetDescendants()>0 then for _,q in model(k):GetDescendants() do if q.p.Name=="Banner" or q.p.Name=="TeamBand" then banner=banner or k end end end end assert(banner)
look(0,5,10) for _,ally in {true,false,true} do Corpses.add(at,1,banner,ally,"",way,false) run(1.5) local n=0 for _,name in {"Banner","TeamBand"} do for _,q in find(name) do n+=1 assert((q.Color.B==1)==ally,"the wrong team's") end end assert(n>0) Corpses.clear() end

-- half buried in what's there: a pile that rises leaves them, hides them when it's deep, and lets none hang when it's gone
local function middle() local y=-9 for _,c in folder.kids do if c.p.Name~="Pool" then y=math.max(y,c.CFrame.Y) end end return y end
Corpses.add(at,1,1,true,"",way,false) run(1.5) local y=middle() turn(1) run(1) assert(middle()==y,"it isn't lifted") Corpses.add(at,2,1,true,"",way,false) run(1.5) assert(#find("Pool")==1,"no blood up on a pile") assert(middle()>y+.5,"one that falls now lies on top")
turn(5) run(1) assert(#folder.kids==0,"deep in it") turn(2) Corpses.add(at,1,1,true,"",way,false) run(1.5) turn(0) run(1) assert(middle()<1.5,"nor does any hang in the air: "..middle()) Corpses.clear()
Corpses.add(at,1,1,true,"",way,false) run(1.5) local one=middle() for i=2,3 do Corpses.add(at,i,1,true,"",way,false) run(1.5) end assert(middle()<one+.6,"two hold up none") Corpses.add(at,4,1,true,"",way,false) run(1.5) assert(math.abs(middle()-one-1.2)<.6,"heaped: "..one.." to "..middle()) Corpses.clear()

-- blood is one part however it fell, and goes with the setting; the bodies stay, whole
Corpses.add(at,1,1,true,"cleave",way,false) run(1) local had=drops assert(had>0 and #find("Pool")==1) local cutUp=bodies()
player:SetAttribute("Gore",false) run(1) assert(#find("Pool")==0 and bodies()>0 and bodies()<cutUp+1,"whole, and clean") Corpses.add(at,2,1,true,"smash",way,true) run(1) assert(drops==had,"no spray either") player:SetAttribute("Gore",true) run(1) assert(#find("Pool")==2,"back on") Corpses.clear()

-- piles where only numbers died: covered with who fights there; gone with the battle
look(0,5,10) player:SetAttribute("NearbyDetail",150) local M=Surfaces.MOUND raised={[Surfaces.corner(0,0)]=3} Surfaces.moundTurn+=2 run(1) assert(#folder.kids==0,"nobody to cover it with")
local each=0 for _,p in (bank:FindFirstChild("1  near")):GetDescendants() do if p:IsA("BasePart") then each+=1 end end local eachFar=0 for _,p in (bank:FindFirstChild("1  far")):GetDescendants() do if p:IsA("BasePart") then eachFar+=1 end end
BugView.blocks[1]={kind=1,ally=true,alive=9} run(2) assert(bodies()==8*each and #find("Pool")==0,"8 about a corner: "..bodies())
look(0,60,900) run(1) assert(bodies()==8*eachFar,"seen from afar") look(0,5,0)
for i=-6,6 do for j=-6,6 do raised[Surfaces.corner(i,j)]=3 Surfaces.moundChanged[Surfaces.corner(i,j)]=true end end Surfaces.moundTurn+=1 run(6) assert(bodies()==169*8*each,"every pile is covered: "..bodies()/each)
for i=1,20 do Corpses.add(vec(i,2,30),i,1,true,"",way,false) end run(2) assert(bodies()==(169*8+20)*each,"none goes for one that fell since")
raised={} Surfaces.moundTurn+=2 run(1) assert(bodies()==20*each,"a pile that's gone keeps none") workspace.Bugs:SetAttribute("Cleared",2) assert(#folder.kids==0,"none left") table.clear(BugView.blocks) player:SetAttribute("NearbyDetail",30)

-- far ones are merged: every one of them is in a mesh, where it lay, with its blood and its team's colours
do local BLOOD=Shapes.BLOOD
 local function merged() local n,blood,triangles,corners,low,high=0,0,0,0,vec(1,1,1)*9e9,vec(1,1,1)*-9e9 for _,q in find("Merged") do n+=1 triangles+=#q.p.made.f for i,c in q.p.made.c do if c==BLOOD then blood+=1 end end for _,v in q.p.made.v do corners+=1 v=q.CFrame*v low,high=low:Min(v),high:Max(v) end end return n,blood/8,triangles,low,high,corners end
 local function put(from,to,z) for i=from,to do Corpses.add(vec(i%12*1.9,2,(z or 0)+i//12*1.9),i,1+i%12,i%2==0,"",way,false,nil,0,true) end end
 assert(#clientWarnings==1 and clientWarnings[1]:find("no room"),"told once that there's no room: "..#clientWarnings) assert(#find("Merged")==0)
 look(0,5,2000) put(1,60) run(.5) local lowWas,highWas=extent() local loose=bodies() assert(#find("Pool")==60 and loose>=60)
 room=true run(40) local n,blood,triangles,low,high,corners=merged() assert(n>=1 and n<=4,"a few meshes: "..n) assert(blood==60,"each of the 60 has its blood in them: "..blood) assert(bodies()==n and #find("Pool")==0,"and nothing by itself: "..bodies())
 assert(triangles/60<160,"few triangles: "..triangles/60) assert((lowWas-low).Magnitude<1.5 and (highWas-high).Magnitude<1.5,"where they lay: "..(lowWas-low).Magnitude.." "..(highWas-high).Magnitude) notes.each=string.format("%.0f triangles and %.0f corners",triangles/60,corners/60)
 local before=bakes run(20) assert(bakes==before,"made once") for i,q in find("Merged") do for _,f in q.p.made.f do local v=q.p.made.v local out=(v[f[2]]-v[f[1]]):Cross(v[f[3]]-v[f[1]]) if out.Magnitude>1e-6 and q.p.made.c[f.c[1]]==BLOOD then assert(out.Y>0,"blood faces up") end end end
 -- near: laid one by one, the mesh put away; far again: the same mesh, at once
 look(0,5,10) run(3) assert(#find("Merged")==0 and #find("Pool")==60 and bodies()>60) look(0,5,2000) run(1) local m,b=merged() assert(m==n and b==60 and #find("Pool")==0 and bodies()==m and bakes==before,"the same meshes again")
 -- those that fall later join them, though they're few, and each isn't made again for every one
 put(61,66) run(1) assert(#find("Pool")==6) run(12) m,b=merged() assert(b==66 and #find("Pool")==0,"66: "..b)
 before=bakes put(67,72,300) run(1) assert(#find("Pool")==6) Corpses.add(vec(0,2,900),1,1,true,"",way,false,nil,0,true) run(15) assert(#find("Pool")==1,"one by itself isn't worth a mesh") assert(bakes<=before+2) m,b=merged() assert(b==72)
 -- blood turned off, and on
 player:SetAttribute("Gore",false) run(12) m,b=merged() assert(b==0 and #find("Pool")==0,"no blood: "..b) player:SetAttribute("Gore",true) run(12) m,b=merged() assert(b==72 and #find("Pool")==1)
 -- a pile that's gone: they come down with it
 Corpses.clear() assert(#folder.kids==0,"cleared, the meshes too") turn(1) for i=1,30 do Corpses.add(vec(i%6*2,2,i//6*2),i,1+i%12,true,"",way,false,nil,1,true) end run(3) local _,_,_,up=merged() assert(#find("Merged")==1) turn(0) run(12) local _,_,_,down=merged() assert(#find("Merged")==1 and up.Y-down.Y>.7,"down with it: "..up.Y-down.Y)
 -- deep under others they don't show, and need no mesh made again
 before=bakes turn(9) run(12) assert(bakes==before and #folder.kids==0,"deep") turn(0) Corpses.clear()
 -- cut ones, and each team's colours
 local flagged,flagHow,shows=nil,nil,0 for k in kinds do for _,how in {"","cleave","smash"} do for _,piece in ipairs(Shapes.pieces(model(k),how,"far")) do for _,p in piece.parts do if p.team then if not flagged then flagged,flagHow=k,how end shows+=1 end end end end end assert(flagged,"no kind shows its team far off") notes.shows=shows Third.want(flagged) Third.gore(flagHow) work() bringIn(bank)
 for _,ally in {true,false} do for i=1,8 do Corpses.add(vec(i*2,2,0),i,flagged,ally,flagHow,way,false,nil,0,true) end run(15) local other=Color3.new(0,0,1) local blue=0 for _,q in find("Merged") do for _,c in q.p.made.c do if c==other then blue+=1 end end end assert((blue>0)==ally,"the wrong team's: "..blue) Corpses.clear() end
 if bank:FindFirstChild("1 cleave far") then for i=1,24 do Corpses.add(vec(i%5*2,2,i//5*2),i,1,true,"cleave",way,false,nil,0,true) end run(4) assert(#find("Merged")>=1 and bodies()==#find("Merged")) Corpses.clear() end
 -- at rest a while they're only bytes, and all comes back as it was: near ones laid where they lay, others falling on them, piles over them, clean, or cleared
 local function near() look(0,5,10) run(3) local out={} for _,q in folder.kids do local c=q.CFrame table.insert(out,string.format("%s %d %d %d %d",q.p.Name,math.round(c.X*50),math.round(c.Y*50),math.round(c.Z*50),math.round(c.XVector.X*50))) end table.sort(out) return table.concat(out,";") end
 put(1,60) run(12) local was=near() look(0,5,2000) run(1) local live,cold=Corpses.held() assert(live==60 and cold==0) run(30) live,cold=Corpses.held() assert(live==0 and cold==60,"at rest: "..live.." and "..cold) before=bakes assert(#find("Merged")>0) run(5) assert(bakes==before)
 assert(near()==was,"thawed, the very same") live,cold=Corpses.held() assert(live==60 and cold==0) look(0,5,2000) run(30) live,cold=Corpses.held() assert(cold==60) assert(bakes==before,"and no mesh made again for it")
 local _,_,_,_,had=merged() for i=101,104 do Corpses.add(vec(1.9,2,1.9),i,1,true,"",way,false,nil,0,true) end live,cold=Corpses.held() assert(live>=5,"awake") run(12) local _,_,_,_,has=merged() m,b=merged() assert(b==64 and has.Y>had.Y+.5,"heaped on those that were frozen: "..had.Y.." "..has.Y)
 run(30) live,cold=Corpses.held() assert(live==0 and cold==64) player:SetAttribute("Gore",false) run(12) m,b=merged() assert(b==0) player:SetAttribute("Gore",true) run(12) m,b=merged() assert(b==64) run(30) live,cold=Corpses.held() assert(cold==64)
 raised[Surfaces.corner(1,0)]=1 Surfaces.moundChanged={[Surfaces.corner(1,0)]=true} Surfaces.moundTurn+=1 run(1) live,cold=Corpses.held() assert(live==0 and cold==64,"a pile that moves none of them wakes none: "..live) raised={} Surfaces.moundChanged={}
 before=bakes turn(9) run(3) live,cold=Corpses.held() assert(live==0 and cold==0 and #folder.kids==0 and bakes==before,"deep") turn(0) put(1,60) run(45) live,cold=Corpses.held() assert(cold==60) Corpses.clear() live,cold=Corpses.held() assert(#folder.kids==0 and live==0 and cold==0,"cleared")
 -- those that cover piles, too: none doubled, none lost
 raised={[Surfaces.corner(0,0)]=3,[Surfaces.corner(2,1)]=3} BugView.blocks[1]={kind=1,ally=true,alive=9} Surfaces.moundTurn+=2 run(50) live,cold=Corpses.held() assert(live+cold==16 and cold>0,"fills frozen: "..live.." "..cold) -- (a few across a square's edge are too few for a mesh)
  Surfaces.moundTurn+=2 run(2) live,cold=Corpses.held() assert(live+cold==16,"still 8 a corner: "..live+cold)
 raised={} Surfaces.moundTurn+=2 run(2) live,cold=Corpses.held() assert(live+cold==0 and #folder.kids==0,"gone with the pile") table.clear(BugView.blocks) Corpses.clear()
 -- cleared, or come near, while one's being made
 slow=true put(1,40) for _=1,90 do run(1/60) if #threads>0 then break end end assert(#threads>0,"none being made") Corpses.clear() run(1) assert(#folder.kids==0,"nothing's left behind")
 put(1,40) for _=1,200 do run(1/60) if #threads>0 then break end end look(0,5,10) run(2) assert(#find("Pool")==40 and #find("Merged")==0) look(0,5,2000) run(12) m,b=merged() assert(b==40 and #find("Pool")==0) slow=false
 -- no room for a mesh any more: what's wrong in one is laid by itself, none is lost
 room=false player:SetAttribute("Gore",false) run(12) assert(#find("Merged")==0 and bodies()>=40,"laid by themselves") player:SetAttribute("Gore",true) run(3) assert(#find("Pool")==40) Corpses.clear() room=true run(31)
 -- a page of old ones, told in one frame: their blood waits its turn too
 put(1,300) assert(#folder.kids<=152,"too many at once: "..#folder.kids) run(.2) assert(#find("Pool")==300,"but all have it: "..#find("Pool")) Corpses.clear()
 -- thousands, falling as fast as they do: few parts, each body put in a mesh only a few times
 before=0 local spares local putIn=0 local was=ClientAsset.CreateMeshPartAsync ClientAsset.CreateMeshPartAsync=function(s,c) for _,k in c.mesh.c do if k==BLOOD then putIn+=1/8 end end return was(s,c) end
 for i=1,2000 do Corpses.add(vec(i*37%140-70,2,i*53%120-60),i,1+i%12,true,"",way,false,nil,0,true) if i%1==0 then run(1/60) end end run(15) m,b=merged() notes.many=string.format("2000 far bodies are %d parts, each put in a mesh %.1f times",#folder.kids,putIn/2000) assert(b+#find("Pool")==2000,"every one of 2000: "..b+#find("Pool")) assert(#folder.kids<200,"few parts: "..#folder.kids) assert(putIn/2000<5,"too often: "..putIn/2000)
 _,_,spares=Corpses.held() assert(spares<=1000,"spare parts: "..spares) run(30) live,cold=Corpses.held() assert(live+cold==2000 and cold>1900,"nearly all at rest: "..cold) notes.many..=string.format(", %d of them frozen, %d spare parts kept",cold,spares)
 Corpses.clear() assert(#folder.kids==0) ClientAsset.CreateMeshPartAsync=was room=false look(0,5,10) end

-- told in a few bytes each: what's read is what was written
do local b=buffer.create(BodyNet.SIZE*2) for _,gore in {"","cleave","smash"} do for _,way in {vec(),vec(1),vec(-.6,0,.8),vec(0,0,-1)} do for _,yes in {true,false} do BodyNet.write(b,1,vec(-1234.5,5000.25,.5),65535,255,yes,gore,way,not yes,2.5)
 local p,id,kind,ally,g,w,finished,born=BodyNet.read(b,1) assert((p-vec(-1234.5,5000.25,.5)).Magnitude<1e-3 and id==65535 and kind==255 and ally==yes and g==gore and (w-way).Magnitude<1e-3 and finished==not yes and born==2.5) end end end end

-- the server keeps every body, and tells one who comes later of them all: the same, in the same places
local step,sent={},{} local plrs={"a"} local gored={}
local ServerFx=(function() local script={Parent={Remote=1,CorpseBake={gore=function(how) gored[how]=true end}}} local config,surfaces=Config,Surfaces
 local remotes={} local function require(x) if x==1 then return function(n) local r={FireClient=function(_,p,e) sent[p]=sent[p] or {} for _,o in e do table.insert(sent[p],table.clone(o)) end end,OnServerEvent={Connect=function(_,g) remotes[n]=g step.ask=g end}} return r end end return x end
 local Instance={new=function() return {} end}
 local game={GetService=function(_,n) return if n=="RunService" then {Heartbeat={Connect=function(_,g) step.beat=g end}} elseif n=="Players" then {GetPlayers=function() return plrs end,PlayerRemoving={Connect=function() end}} else {Shared={Config=config,Surfaces=surfaces,BodyNet=BodyNet}} end}
 ${read(path.join(SRC,'server/Fx.luau'))} end)()
local function told(p) local n=0 for _,e in sent[p] or {} do if e[1]=="fell" or e[1]=="dead" then n+=buffer.len(e[2])//BodyNet.SIZE end end return n end
local ClientFx=(function() local Fx={puff=function() end,bury=Corpses.bury} local FAR=700 ${read(path.join(SRC,'client/FxView.client.luau')).match(/\nfunction Fx\.fell[\s\S]*?\nfunction Fx\.dead[\s\S]*?\nend\n/)[0]} return Fx end)()
local function hear(p) for _,e in sent[p] or {} do if ClientFx[e[1]] then ClientFx[e[1]](table.unpack(e,2)) end end sent[p]=nil end
local function seen() local out={} for _,q in folder.kids do local c=q.CFrame table.insert(out,string.format("%.2f %.2f %.2f %.3f",c.X,c.Y,c.Z,c.XVector.X)) end table.sort(out) return table.concat(out,";") end
ServerFx.focusOf.a=vec(0,0,-3000) look(0,5,5000) local before=drops
for i=1,1700 do ServerFx.die({id=i,kind=1+i%3,faction=Config.AllyFaction,gore=if i%9==0 then "cleave" else nil,way=if i%2==0 then vec() else vec(1,0,0),stats={}},vec(i//4*4,2,0)) if i==850 then ServerFx.die({id=1,kind=1,faction=1,color=Color3.new(),stats={static=true}},vec()) end end
assert(gored.cleave) step.beat() assert(told("a")==1700,"all 1700, one message: "..told("a")) hear("a") run(3) assert(#find("Pool")==1700,"however far off: "..#find("Pool")) local first=seen()
Corpses.bury() table.insert(plrs,"b") step.ask("b") step.beat() assert(told("b")==300 and sent.b[1][1]=="bury","a page at a time") for _=1,6 do step.beat() end assert(told("b")==1700,"one who comes later is told of them all, not "..told("b"))
before=drops hear("b") run(3) assert(seen()==first,"and sees the very same") assert(drops==before,"with no spray") Corpses.add(vec(3,2,9),3,1,true,"",way,false,3,0) run(1) assert(#find("Pool")==1700,"none twice")
-- with the limit on, for slow machines: the furthest go
Config.Corpses.limit=true run(1) assert(#find("Pool")<700,"the furthest went") Config.Corpses.limit=false
ServerFx.bury() step.beat() hear("a") assert(#folder.kids==0,"the battle's cleared") step.ask("b") clock+=3 sent.b=nil step.beat() assert(told("b")==0,"and the server has none")
return string.format("Passed: 2000 mixed bodies are %d parts, and walking past them for 10 s makes %d; heaped, covered, packed, no limit; merged: %s a body, %s; %d team marks show far off",laidParts,walked,notes.each,notes.many,notes.shows)
`,'corpses',true)())}finally{state.destroy()}
