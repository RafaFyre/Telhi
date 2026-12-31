// The outpost's stages come up at 0, 25 and 75% built (Structures.site), its files compile, and its solid boxes (Blueprints.luau) fit the model.
// It stands on a foundation where the ground slopes, and its guns shoot, for either side, and can be knocked out and repaired.
// npm install --no-save luau-web@1.5.1 && node tools/test-outpost.mjs
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['server/Structures','server/Missions','server/Director','server/Bugs','server/Field','shared/Units','client/Flag','client/Wind.client','shared/Blueprints','shared/Config'])await state.loadstring(read(f+'.luau'),f,true)

const src=read('server/Structures.luau'),from=src.indexOf('function Structures.site('),to=src.indexOf('-- Stands a structure at a plot')
assert(from>0&&to>from)
const out=await (await state.loadstring(`
local Vector3={new=function(x,y,z) return vector.create(x,y,z) end}
local Blueprints={footing=function() return 2,0 end}
local Structures,log={},{}
${src.match(/^local STAGES = .*$/m)[0]}
local function outpostModel(stage,at) table.insert(log,"+"..stage.."@"..at.y) return {Destroy=function() table.insert(log,"-"..stage) end} end
${src.slice(from,to).replaceAll('at.X','at.x').replaceAll('at.Z','at.z')}
local show=Structures.site(vector.create(5,0,6),nil,nil)
for _,p in {0,0.1,0.249,0.25,0.5,0.749,0.75,0.99} do table.insert(log,tostring(p)) show(p) end
table.insert(log,"nil") show(nil) show(nil)
return table.concat(log," ")`,'site',true))()
assert.equal(String([out].flat()[0]),'0 +Worksite@2 0.1 0.249 0.25 -Worksite +Frame@2 0.5 0.749 0.75 -Frame +Partial@2 0.99 nil -Partial')

const xml=read('shared/Models/Outpost.rbxmx'),names=['Outpost','Worksite','Frame','Partial']
const at=names.map(n=>xml.lastIndexOf(`<Item class="Model"><Properties><string name="Name">${n}</string>`))
assert(at.every((v,i)=>v>0&&(!i||v>at[i-1])),'a Model of each stage')
const solid=s=>[...s.matchAll(/<Item class="(?:Part|WedgePart)">.*?<\/Item>/gs)].filter(m=>m[0].includes('"CanCollide">true'))
assert.equal(solid(xml.slice(at[1])).length,0,'engineers walk about in the unfinished ones')
const boxes=solid(xml.slice(at[0],at[1])).map(([p])=>{
 const n=t=>+p.match(new RegExp(`<${t}>(.*?)</${t}>`))[1],size=p.match(/name="size"><X>(.*?)<\/X><Y>(.*?)<\/Y><Z>(.*?)<\/Z>/).slice(1).map(Number)
 return [0,1,2].map(i=>{const h=size.reduce((a,s,j)=>a+Math.abs(n(`R${i}${j}`))*s/2,0),c=n('XYZ'[i]);return [c-h,c+h]})})
const kinds=read('shared/Blueprints.luau'),mine=kinds.slice(kinds.indexOf('\toutpost = {'),kinds.indexOf('\n}\n',kinds.indexOf('\toutpost = {')))
const v=[...mine.matchAll(/Vector3\.new\((.*?)\)/g)].map(m=>m[1].split(',').map(Number)),prints=[]
for(let i=0;i<v.length;i+=2)prints.push(v[i].map((c,k)=>[c-v[i+1][k]/2,c+v[i+1][k]/2]))
assert.equal(prints.length,9)
for(const b of prints)assert(boxes.some(m=>[0,2].every(k=>Math.abs((b[k][0]+b[k][1]-m[k][0]-m[k][1])/2)<0.6&&Math.abs((b[k][1]-b[k][0])-(m[k][1]-m[k][0]))<3)),'a box with nothing solid in the model: '+b)
// and every solid part of the model meets a box
for(const m of boxes)assert(prints.some(b=>[0,1,2].every(k=>m[k][0]<b[k][1]&&b[k][0]<m[k][1])),'solid outside the boxes: '+m)
const span=(l,k)=>[Math.min(...l.map(b=>b[k][0])),Math.max(...l.map(b=>b[k][1]))]
for(const k of [0,1,2])span(boxes,k).forEach((e,i)=>assert(Math.abs(e-span(prints,k)[i])<2.2,`axis ${k}: ${span(boxes,k)} / ${span(prints,k)}`))
// the foundation reaches from over the highest ground under it to under the lowest
const vec=`
local V={} V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) elseif k=="Unit" then local m=a.Magnitude return V.new(a.X/m,a.Y/m,a.Z/m) end return V[k] end
function V.new(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__add=function(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__mul=function(a,s) return V.new(a.X*s,a.Y*s,a.Z*s) end
V.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
function V.Dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end function V.Cross(a,b) return V.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
local Vector3=V
`
await (await state.loadstring(vec+`
local CFrame={new=function(x,y,z) if y then return V.new(x,y,z) end return x end}
local slope,added=0,{}
local ground=function(x,z) return 10+x*slope end
local Surfaces={ground=function(x,z) return ground(x,z)+3 end,rise=function() return 3 end,trim=function() end,add=function(b) table.insert(added,b) end}
local script,require={Parent={}},function() return Surfaces end
local Blueprints=(function() ${read('shared/Blueprints.luau')} end)()
local y,depth=Blueprints.footing(0,0) assert(y==10 and depth==0,"level ground: straight on it, the dead aside")
assert(#Blueprints.boxes("outpost",0,y,0,0)==9)
for _,s in {0.03,0.1,-0.4} do
 slope=s local half=Blueprints.FOUNDATION.X/2*math.abs(s)
 y,depth=Blueprints.footing(0,0)
 assert(y>=10+half+1 and y<10+half+2.01 and y-depth<=10-half and y-depth>10-half-1.01,"from the top of the slope to its foot")
 local b=Blueprints.boxes("outpost",0,y,0,depth)
 assert(#b==10 and b[10].cf.Y+depth/2==y and b[10].size.Y==depth)
end
Blueprints.apply("outpost:0:10:0:0;outpost:5:-12:-6:8;") assert(#added==2 and #added[1]==9 and #added[2]==10 and added[2][10].cf.Y==-16,"both sides read the foundation from the Built list")
`,'foundation',true))()
const print=[...kinds.matchAll(/FOUNDATION = Vector3.new\((.*?)\)/g)][0][1].split(',').map(Number),off=+kinds.match(/local OFF = ([\d.]+)/)[1]
assert(span(boxes,0).every(e=>Math.abs(e)<print[0]/2)&&span(boxes,2).every(e=>Math.abs(e-off)<print[2]/2),'all of it stands on the foundation')

// the guns: man(), tend() and fire(), on the model's own Turrets and the real boxes
const model=xml.slice(at[0],at[1]),guns=model.split('<Item class="Model"><Properties><string name="Name">Turret</string>').slice(1).map(t=>{
 const head=t.slice(t.indexOf('Name">Head<')).split('<Item class="Model">')[0]
 return [...head.matchAll(/<Item class="Part">.*?<\/Item>/gs)].map(([p])=>{const n=t=>+p.match(new RegExp(`<${t}>(.*?)</${t}>`))[1]
  return `part("${p.match(/Name">([^<]*)/)[1]}",V.new(${[...'XYZ'].map(n)}),V.new(${[n('R00'),n('R10'),n('R20')]}),${p.match(/name="size"><X>(.*?)</)[1]})`})})
assert.equal(guns.length,4)
await (await state.loadstring(vec+`
local CF={} CF.__index=CF
CF.__mul=function(c,v) return c.Position+c.XVector*v.X+c.u*v.Y+c.LookVector*-v.Z end
function CF.PointToObjectSpace(c,p) local d=p-c.Position return V.new(d:Dot(c.XVector),d:Dot(c.u),-d:Dot(c.LookVector)) end
local function look(p,way) way=way.Unit local r=way:Cross(V.new(0,1,0)).Unit return setmetatable({Position=p,XVector=r,u=r:Cross(way),LookVector=way},CF) end
local CFrame={lookAt=function(a,b) return look(a,b-a) end}
local Color3={fromRGB=function() return 0 end}
local Item={} Item.__index=Item
function Item:GetChildren() return self.kids end
function Item:FindFirstChild(n) for _,k in self.kids do if k.Name==n then return k end end return nil end
function Item:GetPivot() return self.WorldPivot end function Item:PivotTo(c) self.WorldPivot=c end
local function group(name,kids) return setmetatable({Name=name,kids=kids},Item) end
local function part(name,p,x,long) return {Name=name,Position=p,Size=V.new(long,1,1),CFrame=setmetatable({Position=p,XVector=x,u=V.new(0,1,0),LookVector=V.new(0,0,1)},CF)} end
local function outpost() return group("Outpost",{${guns.map(g=>`group("Turret",{group("Head",{${g.join(',')}})})`).join(',')}}) end
local boxes={${prints.map(b=>'{'+b.flat()+'}').join(',')}}
local function blocked(a,b,from,to) local d=b-a local n=d.Magnitude for t=from,n-to,0.5 do local p=a+d*(t/n) for _,s in boxes do if p.X>=s[1] and p.X<=s[2] and p.Y>=s[3] and p.Y<=s[4] and p.Z>=s[5] and p.Z<=s[6] then return true end end end return false end
local Surfaces={below=function() return nil end,clear=function(a,b) return not blocked(a,b,0.5,0.5) end,projectileCover=function(a,b) return blocked(a,b,0,0) or nil end}
local clock=0 local os={clock=function() return clock end}
local ALLY,clash,bare="Telhi",false,true
local Config={Field={files=20}}
local Units={byName={["Outpost Gun"]={hp=600,static=true}}}
local shots,booms,heroes={},0,{}
local Fx={explode=function() booms+=1 end}
local Bugs={list={},blocks={},regiments={},heroes=function() return heroes end}
function Bugs.posOf(b) return V.new(b.x,b.y,b.z) end Bugs.aimOf=Bugs.posOf
function Bugs.spawn(faction,stats,p) local b={faction=faction,stats=stats,x=p.X,y=3,z=p.Z} table.insert(Bugs.list,b) return b end
function Bugs.hit(b,n) b.hp-=n if b.hp<=0 then b.killed=true end end
function Bugs.shoot(s,side,from,aim,target,isBug,by,round) table.insert(shots,{side=side,from=from,target=target,isBug=isBug,by=by,round=round}) end
local turrets={}
${src.match(/^local NEST = .*$/m)[0]}
${src.slice(src.indexOf("-- An outpost's gun as something to hit"),src.indexOf('-- Where a structure of'))}
local function run(seconds) shots={} for _=1,seconds/0.25 do clock+=0.25 tend() fire() end return #shots end
local m=outpost() man(m,"Telhi")
assert(#turrets==4 and #turrets[1].muzzles==2,"four twin guns")
for _,t in turrets do assert(math.abs(Bugs.posOf(t.bug).Y-t.at.Y)<1e-6 and t.muzzles[1].Z<-3 and math.abs(t.muzzles[1].X)<1 and t.muzzles[1].X*t.muzzles[2].X<0,"its barrels point ahead, side by side") end
assert(run(2)==0,"nobody to shoot at")
local foe={hp=1e9,faction="Enemy",stats={},x=0,y=2,z=0} table.insert(Bugs.list,foe)
for a=0,345,15 do for _,far in {60,100,140} do foe.x,foe.z=math.sin(math.rad(a))*far,math.cos(math.rad(a))*far assert(run(1)>0,"a gun bears on "..a.." at "..far) assert(shots[1].side=="Telhi" and shots[1].isBug) end end
foe.x,foe.z=100,60 run(1)
local fired=nil for _,t in turrets do if t.shots>0 and t.at.X>0 and t.at.Z>0 then fired=t end end
local builds,clear=0,Surfaces.clear Surfaces.clear=function(a,b) builds+=1 return clear(a,b) end
run(1) assert(#shots>=4 and builds<=2*4*5*3,"it looks for a target twice a second, not at every shot") Surfaces.clear=clear
run(1) run(1) local rounds={} for _,s in shots do if s.by==fired.head then table.insert(rounds,s.round) end end
assert(#rounds>=4 and rounds[2]==rounds[1]+1,"its shots are counted, for one in three to be seen")
foe.hp=0 run(1) foe.hp=1e9 run(1) assert(shots[1].round==0,"the first after a pause is seen")
Bugs.hit(fired.bug,600) tend() assert(booms==1 and fired.head.Parent==nil and fired.hp==0,"knocked out") local n=fired.shots run(2) assert(fired.shots==n,"a wreck is silent")
local other for _,t in turrets do if t~=fired then other=t end end
other.bug.hp=250 tend() other.bug.hp=0 tend() assert(other.bug.hp==250 and other.hp==1,"cleared off the field, it's back as it was")
foe.hp=0
crew(m,"Enemy") assert(fired.bug.hp==600 and fired.head.Parent==fired.mount and fired.bug.faction=="Enemy","repaired for whoever takes it")
heroes={{mode="Onslaught",root={Parent=true,Position=V.new(100,3,60)},hum={Health=100,GetAttribute=function() return nil end}}}
assert(run(1)>0 and shots[1].side=="Enemy" and shots[1].target==heroes[1] and not shots[1].isBug,"theirs shoot at our heroes")
heroes[1].hum.Health=0 heroes[1].mode="ProvingGrounds" assert(run(1)==0,"nor at a dead one, held or not") heroes={}
Bugs.blocks={{faction="Telhi",cx=22,cz=18,members={{hp=0,x=22,y=2,z=18,stats={damage=7,attackCooldown=1}}}}} for i=2,100 do Bugs.blocks[1].members[i]=Bugs.blocks[1].members[1] end
run(60) assert(fired.bug==nil,"troops round it wear it down") assert(other.at.X>0 or other.bug.hp==600,"not those on its far side")
local left=turrets[1].bug disarm(m) assert(#turrets==0 and (not left or left.hp==0),"its guns go with it")
`,'guns',true))()
// of a machine gun's shots one in three is sent, and all of them fly
const bugs=read('server/Bugs.luau'),shoot=bugs.slice(bugs.indexOf('Bugs.BURST = '),bugs.indexOf('\nend\n',bugs.indexOf('function Bugs.shoot('))+5)
await (await state.loadstring(vec+`
local Color3={fromRGB=function() return 0 end}
local Bugs,Defense,flown,seen,plain={},{},0,0,0
local Fx={burst=function(_,_,_,_,_,rounds) assert(rounds==3) seen+=1 return seen end,tracer=function() plain+=1 return 1 end}
local Flight={launch=function(_,_,_,_,_,_,_,tracer) flown+=1 end}
${shoot}
local gun={range=155,shellSpeed=340}
for i=0,8 do Bugs.shoot(gun,"Telhi",V.new(0,0,0),V.new(50,0,0),nil,false,nil,i) end
assert(flown==9 and seen==3 and plain==0,"one in three")
Bugs.shoot(gun,"Telhi",V.new(0,0,0),V.new(50,0,0),nil,false) assert(flown==10 and plain==1,"any other gun's are all seen")
`,'burst',true))()
// each client turns an outpost's gun to its shots (FxView), if it's near
const fx=read('client/FxView.client.luau')
await state.loadstring(fx,'FxView',true)
await (await state.loadstring(vec+`
local CFrame={lookAt=function(a,b) return {Position=a,LookVector=(b-a).Unit} end}
local eye=V.new(0,0,0) local workspace={CurrentCamera={CFrame={Position=eye}}} local BugView={bugs={}}
${fx.match(/^local TURNS = .*$/m)[0]}
${fx.slice(fx.indexOf('local function gunTip('),fx.indexOf('local flights={}'))}
local head={Name="Head",turns=0,at=CFrame.lookAt(V.new(10,0,0),V.new(10,0,9))}
function head:GetPivot() return self.at end function head:PivotTo(c) self.at=c self.turns+=1 end
local from=V.new(11,0,0)
assert(gunTip(from,head,V.new(111,0,0))==from and head.turns==1 and head.at.LookVector.X>0.99 and head.at.Position.X==10,"it turns where it stands")
gunTip(from,head,V.new(111,0,0.1)) assert(head.turns==1,"not for next to nothing")
workspace.CurrentCamera.CFrame.Position=V.new(0,0,900) gunTip(from,head,V.new(11,0,90)) assert(head.turns==1,"nor far off")
assert(gunTip(from,nil,V.new(1,0,0))==from,"nor one this client doesn't have")
`,'turns',true))()
console.log('outpost: guns, foundation, stages, files and boxes pass')
