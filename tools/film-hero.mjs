// Films heroes blocking, parrying and swinging: the real BugAnim on the real models (Heroes.buildModel), in a small stand-in for
// Roblox, and checks that a guard is where it should be and that their headshots stay on their faces. Mesh parts are drawn as rounded blobs of their size, painted armor not at all.
// And creeps: they strike with the same moves, landing when the server's blows do. (Their ids are "creep Bee Guard", or "creeps" for all of them.)
// npm install --no-save luau-web@1.5.1 && node tools/film-hero.mjs [folder for the pictures] [hero ids, comma-separated]
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const SRC=path.join(import.meta.dirname,'..','src'),read=f=>fs.readFileSync(f,'utf8').replaceAll('\r','')
const [,,OUT,ONLY]=process.argv

// --- the game's files as Luau: every shared module, and every model as nested tables
const nums=(s,tag)=>{const m=s.match(new RegExp(`name="${tag}">([\\s\\S]*?)</`+(tag==='CFrame'?'CoordinateFrame':'Vector3')+'>'));return m&&[...m[1].matchAll(/>([^<>\s]+)</g)].map(x=>+x[1])}
function tree(xml){
	const top={kids:[]},stack=[top]
	for(const t of xml.matchAll(/<Item class="(\w+)"[^>]*>|<\/Item>|<Properties>([\s\S]*?)<\/Properties>/g)){
		if(t[1]){const k={class:t[1],kids:[]};stack.at(-1).kids.push(k);stack.push(k)}
		else if(t[0]==='</Item>')stack.pop()
		else{
			const it=stack.at(-1),p=t[2],one=(re)=>(p.match(re)||[])[1]
			it.name=one(/<string name="Name">([^<]*)</);it.cf=nums(p,'CFrame');it.size=nums(p,'size');it.scale=nums(p,'Scale')
			it.color=one(/name="Color3uint8">(\d+)/);it.shape=one(/name="shape">(\d+)/);it.mesh=one(/name="MeshType">(\d+)/);it.value=one(/<string name="Value">([^<]*)</)
			it.clear=one(/name="Transparency">([^<]*)/)
		}
	}
	return top.kids[0]
}
const node=t=>`N(${JSON.stringify(t.class)},${JSON.stringify(t.name)},{${[t.cf&&`cf={${t.cf}}`,t.size&&`size={${t.size}}`,t.scale&&`scale={${t.scale}}`,t.color&&`color=${(+t.color)&0xffffff}`,t.shape&&`shape=${t.shape}`,t.mesh&&`mesh=${t.mesh}`,t.value!==undefined&&`value=${JSON.stringify(t.value)}`,t.clear&&`clear=${+t.clear}`].filter(Boolean)}},{${t.kids.map(node)}})`
const state=await LuauState.createAsync()
const mods=[]
const folder=(dir,name)=>`N("Folder",${JSON.stringify(name)},{},{${fs.readdirSync(dir,{withFileTypes:true}).map(e=>{
	const f=path.join(dir,e.name)
	if(e.isDirectory())return folder(f,e.name)
	if(e.name.endsWith('.rbxmx')){const t=tree(read(f));t.name=e.name.slice(0,-6);return node(t)}
	if(e.name.endsWith('.luau')){mods.push(read(f));return `N("ModuleScript",${JSON.stringify(e.name.slice(0,-5))},{source=${mods.length}},{})`}
	return 'nil'
}).filter(x=>x!=='nil')}})`
const shared=folder(path.join(SRC,'shared'),'Shared')
const face=read(path.join(SRC,'client/BugFace.luau')),flag=read(path.join(SRC,'client/Flag.luau')),anim=read(path.join(SRC,'client/BugAnim.client.luau'))
const camera=read(path.join(SRC,'client/HeroSelect.luau')).match(/function HeroSelect\.faceCamera[\s\S]*?\nend\n/)[0]
const ids=ONLY?ONLY.split(','):null

const lines=[]
const lua=`
local clock=100
local os={clock=function() return clock end,time=os.time,date=os.date}
local V={} local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end
Vector3={new=vec} local VM
V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__unm=function(a) return vec(-a.X,-a.Y,-a.Z) end
V.__mul=function(a,b) if type(a)=="number" then a,b=b,a end if type(b)=="number" then return vec(a.X*b,a.Y*b,a.Z*b) end return vec(a.X*b.X,a.Y*b.Y,a.Z*b.Z) end
V.__div=function(a,b) if type(b)=="number" then return vec(a.X/b,a.Y/b,a.Z/b) end return vec(a.X/b.X,a.Y/b.Y,a.Z/b.Z) end V.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
VM={Dot=function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end,Cross=function(a,b) return vec(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end,Lerp=function(a,b,k) return a+(b-a)*k end,Max=function(a,b) return vec(math.max(a.X,b.X),math.max(a.Y,b.Y),math.max(a.Z,b.Z)) end,Min=function(a,b) return vec(math.min(a.X,b.X),math.min(a.Y,b.Y),math.min(a.Z,b.Z)) end}
V.__index=function(s,k) if k=="Magnitude" then return math.sqrt(VM.Dot(s,s)) elseif k=="Unit" then return s/s.Magnitude end return VM[k] end
Vector3.zero,Vector3.one,Vector3.xAxis,Vector3.yAxis,Vector3.zAxis=vec(),vec(1,1,1),vec(1),vec(0,1),vec(0,0,1)
local v2={} Vector2={new=function(x,y) return setmetatable({X=x or 0,Y=y or 0},v2) end} v2.__add=function(a,b) return Vector2.new(a.X+b.X,a.Y+b.Y) end v2.__sub=function(a,b) return Vector2.new(a.X-b.X,a.Y-b.Y) end v2.__mul=function(a,b) return Vector2.new(a.X*b,a.Y*b) end v2.__div=function(a,b) return Vector2.new(a.X/b,a.Y/b) end
v2.__index=function(s,k) if k=="Dot" then return function(a,b) return a.X*b.X+a.Y*b.Y end elseif k=="Magnitude" then return math.sqrt(s.X^2+s.Y^2) elseif k=="Unit" then return s*(1/s.Magnitude) elseif k=="Lerp" then return function(a,b,t) return a+(b-a)*t end end end Vector2.zero,Vector2.one=Vector2.new(),Vector2.new(1,1)
local C={} CFrame={} local function frame(p,x,y,z) return setmetatable({Position=p,XVector=x,YVector=y,ZVector=z},C) end
local X,Y,Z,O=Vector3.xAxis,Vector3.yAxis,Vector3.zAxis,Vector3.zero
local function rot(c,v) return c.XVector*v.X+c.YVector*v.Y+c.ZVector*v.Z end
local function unrot(c,v) return vec(c.XVector:Dot(v),c.YVector:Dot(v),c.ZVector:Dot(v)) end
C.__mul=function(a,b) if getmetatable(b)==V then return a.Position+rot(a,b) end return frame(a.Position+rot(a,b.Position),rot(a,b.XVector),rot(a,b.YVector),rot(a,b.ZVector)) end
C.__add=function(a,v) return frame(a.Position+v,a.XVector,a.YVector,a.ZVector) end C.__sub=function(a,v) return a+(-v) end
local CM={VectorToWorldSpace=rot,PointToWorldSpace=function(c,p) return c*p end,VectorToObjectSpace=unrot,PointToObjectSpace=function(c,p) return unrot(c,p-c.Position) end,
 Inverse=function(c) local x,y,z=c.XVector,c.YVector,c.ZVector local r=frame(O,vec(x.X,y.X,z.X),vec(x.Y,y.Y,z.Y),vec(x.Z,y.Z,z.Z)) return r+rot(r,-c.Position) end,ToWorldSpace=function(a,b) return a*b end,Orthonormalize=function(c) return c end,
 GetComponents=function(c) local p,x,y,z=c.Position,c.XVector,c.YVector,c.ZVector return p.X,p.Y,p.Z,x.X,y.X,z.X,x.Y,y.Y,z.Y,x.Z,y.Z,z.Z end}
CM.ToObjectSpace=function(a,b) return a:Inverse()*b end
CM.ToAxisAngle=function(c) local a=vec(c.YVector.Z-c.ZVector.Y,c.ZVector.X-c.XVector.Z,c.XVector.Y-c.YVector.X) local s=a.Magnitude/2 local co=(c.XVector.X+c.YVector.Y+c.ZVector.Z-1)/2 if s<1e-7 then if co>0 then return X,0 end return (if c.XVector.X>-.5 then X elseif c.YVector.Y>-.5 then Y else Z),math.pi end return a.Unit,math.atan2(s,co) end
CM.Lerp=function(a,b,k) local ax,an=CM.ToAxisAngle(a.Rotation:Inverse()*b.Rotation) return (a.Rotation*CFrame.fromAxisAngle(ax,an*k))+a.Position:Lerp(b.Position,k) end
C.__index=function(s,k) if k=="Rotation" then return frame(O,s.XVector,s.YVector,s.ZVector) elseif k=="LookVector" then return -s.ZVector elseif k=="RightVector" then return s.XVector elseif k=="UpVector" then return s.YVector elseif k=="X" or k=="Y" or k=="Z" then return s.Position[k] end return CM[k] end
CFrame.new=function(x,y,z,a,b,c,d,e,f,g,h,i) if a then return frame(vec(x,y,z),vec(a,d,g),vec(b,e,h),vec(c,f,i)) end return frame(if type(x)=="table" then x else vec(x,y,z),X,Y,Z) end
CFrame.identity=CFrame.new()
CFrame.fromAxisAngle=function(u,t) u=u.Unit local c,s=math.cos(t),math.sin(t) local function r(v) return v*c+u:Cross(v)*s+u*(u:Dot(v)*(1-c)) end return frame(O,r(X),r(Y),r(Z)) end
CFrame.Angles=function(x,y,z) return CFrame.fromAxisAngle(X,x)*CFrame.fromAxisAngle(Y,y)*CFrame.fromAxisAngle(Z,z) end CFrame.fromEulerAnglesXYZ=CFrame.Angles
CFrame.fromMatrix=function(p,x,y,z) return frame(p,x,y,z or x:Cross(y).Unit) end
CFrame.lookAt=function(a,b,up) local z=(a-b).Unit local x=(up or Y):Cross(z) x=if x.Magnitude<1e-6 then X else x.Unit return frame(a,x,z:Cross(x),z) end CFrame.lookAlong=function(a,d,up) return CFrame.lookAt(a,a+d,up) end
CFrame.fromRotationBetweenVectors=function(a,b) local u=a:Cross(b) if u.Magnitude<1e-9 then return CFrame.identity end return CFrame.fromAxisAngle(u,math.atan2(u.Magnitude,a:Dot(b))) end
local K={} Color3={new=function(r,g,b) return setmetatable({R=r or 0,G=g or 0,B=b or 0},K) end} K.__index=function(s,k) if k=="Lerp" then return function(a,b,t) return Color3.new(a.R+(b.R-a.R)*t,a.G+(b.G-a.G)*t,a.B+(b.B-a.B)*t) end end end K.__eq=function(a,b) return a.R==b.R and a.G==b.G and a.B==b.B end
Color3.fromRGB=function(r,g,b) return Color3.new(r/255,g/255,b/255) end Color3.fromHSV=function() return Color3.new() end
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local ColorSequence,NumberSequence,NumberRange,UDim2,UDim,TweenInfo,Random,BrickColor,Rect,Font=any,any,any,any,any,any,any,any,any,any
local enums={} local Enum=setmetatable({},{__index=function(_,k) enums[k]=enums[k] or setmetatable({},{__index=function(t,n) local e=k.."."..n rawset(t,n,e) return e end}) return enums[k] end})
local function typeof(x) local m=getmetatable(x) return if m==V then "Vector3" elseif m==C then "CFrame" elseif m==K then "Color3" elseif m==v2 then "Vector2" elseif type(x)=="table" and rawget(x,"p") then "Instance" else type(x) end
local task={spawn=function(f,...) if type(f)=="function" then coroutine.wrap(f)(...) end end,defer=function() end,delay=function() end,wait=function() coroutine.yield() end,cancel=function() end}
-- instances
local I,IM={},{} local PARTS={Part=true,MeshPart=true,WedgePart=true}
local function signal() local s={} s.Connect=function(_,f) table.insert(s,f) return {Disconnect=function() local i=table.find(s,f) if i then table.remove(s,i) end end} end s.Once=s.Connect s.Wait=function() coroutine.yield() end s.fire=function(...) for i=1,#s do task.spawn(s[i],...) end end return s end
local function make(class) local i=setmetatable({p={ClassName=class,Name=class},kids={},at={},sig={}},I) if PARTS[class] then i.p.CFrame,i.p.Size,i.p.Color,i.p.Transparency,i.p.Shape=CFrame.new(),vec(1,1,1),Color3.new(.6,.6,.6),0,"Enum.Block" elseif class=="Attachment" then i.p.CFrame=CFrame.new() elseif class=="SpecialMesh" then i.p.Scale=vec(1,1,1) end return i end
local Instance={new=function(c,up) local i=make(c) if up then i.Parent=up end return i end}
I.__index=function(s,k)
 local p=rawget(s,"p") if IM[k] then return IM[k] end
 if k=="Position" and p.CFrame then return p.CFrame.Position elseif k=="Orientation" then return O
 elseif k=="WorldPosition" then return (p.Parent.CFrame*p.CFrame).Position elseif k=="WorldCFrame" then return p.Parent.CFrame*p.CFrame
 elseif k=="AssemblyLinearVelocity" then return O end
 if p[k]~=nil then return p[k] end
 for _,c in rawget(s,"kids") do if c.p.Name==k then return c end end
 if k=="Destroying" or k=="AncestryChanged" or k=="ChildAdded" or k=="ChildRemoved" or k=="CharacterAdded" or k=="PlayerAdded" or k=="Changed" then s.sig[k]=s.sig[k] or signal() return s.sig[k] end
 return nil end
I.__newindex=function(s,k,v) local p=rawget(s,"p")
 if k=="Parent" then if p.Parent then local i=table.find(p.Parent.kids,s) if i then table.remove(p.Parent.kids,i) end end p.Parent=v if v then table.insert(v.kids,s) if v.sig.ChildAdded then v.sig.ChildAdded.fire(s) end end
 elseif k=="Position" then p.CFrame=p.CFrame.Rotation+v else p[k]=v end end
I.__eq=function(a,b) return rawequal(a,b) end
function IM:IsA(c) local k=self.p.ClassName return k==c or c=="BasePart" and PARTS[k]==true or c=="PVInstance" and (PARTS[k] or k=="Model") or c=="JointInstance" and k=="Weld" or c=="Instance" end
function IM:GetChildren() return table.clone(self.kids) end
function IM:GetDescendants() local out={} local function go(n) for _,c in n.kids do table.insert(out,c) go(c) end end go(self) return out end
function IM:FindFirstChild(k,deep) for _,c in self.kids do if c.p.Name==k then return c end end if deep then for _,c in self:GetDescendants() do if c.p.Name==k then return c end end end return nil end
function IM:WaitForChild(k) return assert(self:FindFirstChild(k),"no "..k.." in "..self.p.Name) end
function IM:FindFirstChildOfClass(k) for _,c in self.kids do if c.p.ClassName==k then return c end end return nil end
function IM:FindFirstChildWhichIsA(k) for _,c in self.kids do if c:IsA(k) then return c end end return nil end
function IM:FindFirstAncestorOfClass() return nil end
function IM:IsDescendantOf(o) local u=self.p.Parent while u do if rawequal(u,o) then return true end u=u.p.Parent end return false end
function IM:GetFullName() local n,u=self.p.Name,self.p.Parent while u do n=u.p.Name.."."..n u=u.p.Parent end return n end
function IM:Clone() local function go(n) local c=make(n.p.ClassName) for k,v in n.p do if k~="Parent" then c.p[k]=v end end for k,v in n.at do c.at[k]=v end for _,o in n.kids do go(o).Parent=c end return c end return go(self) end
function IM:Destroy() self.Parent=nil for _,c in table.clone(self.kids) do c:Destroy() end end IM.Remove=IM.Destroy
function IM:ClearAllChildren() for _,c in table.clone(self.kids) do c:Destroy() end end
function IM:GetAttribute(k) return self.at[k] end function IM:GetAttributes() return self.at end
function IM:GetAttributeChangedSignal(k) local n="@"..k self.sig[n]=self.sig[n] or signal() return self.sig[n] end
function IM:GetPropertyChangedSignal(k) return self:GetAttributeChangedSignal("."..k) end
function IM:SetAttribute(k,v) if self.at[k]==v then return end self.at[k]=v local s=self.sig["@"..k] if s then s.fire() end end
function IM:Play() end function IM:Stop() end function IM:GetScale() return self.p.scaled or 1 end
function IM:GetPivot() local q=self.p.PrimaryPart return if q then q.CFrame elseif self.p.CFrame then self.p.CFrame else CFrame.new() end
function IM:PivotTo(to) local by=to*self:GetPivot():Inverse() for _,p in self:GetDescendants() do if p:IsA("BasePart") then p.CFrame=by*p.CFrame end end end
function IM:ScaleTo(k) local by=k/self:GetScale() local at=self:GetPivot().Position for _,p in self:GetDescendants() do if p:IsA("BasePart") then p.Size*=by p.CFrame=p.CFrame.Rotation+(at+(p.Position-at)*by) elseif p.p.ClassName=="Attachment" then p.CFrame=p.CFrame.Rotation+p.CFrame.Position*by end end self.p.scaled=k end
local SHAPES,MESHES={[0]="Ball",[1]="Block",[2]="Cylinder",[3]="Wedge"},{[3]="Sphere",[6]="Brick",[5]="FileMesh"}
local function N(class,name,d,kids)
 local i=make(class) i.p.Name=name
 if d.cf then i.p.CFrame=CFrame.new(unpack(d.cf)) end if d.size then i.p.Size=vec(unpack(d.size)) end if d.scale and class=="SpecialMesh" then i.p.Scale=vec(unpack(d.scale)) end
 if d.color then i.p.Color=Color3.fromRGB(d.color//65536,d.color//256%256,d.color%256) end if d.shape then i.p.Shape=Enum.PartType[SHAPES[d.shape] or "Block"] end
 if d.mesh then i.p.MeshType=Enum.MeshType[MESHES[d.mesh] or "Brick"] end if d.value then i.p.Value=d.value end if d.clear then i.p.Transparency=d.clear end if d.source then i.p.source=d.source end
 for _,c in kids do c.Parent=i end return i end
local workspace=make("Workspace") workspace.CurrentCamera={CFrame=CFrame.lookAt(vec(0,6,-14),vec(0,3,0)),FieldOfView=70,ViewportSize=Vector2.new(800,600)}
workspace.p.BulkMoveTo=function(_,parts,cfs) for i,p in parts do p.CFrame=cfs[i] end end workspace.p.GetServerTimeNow=function() return clock end
N("Folder","Bugs",{},{}).Parent=workspace
local Shared=${shared}
local Players=make("Players") Players.p.LocalPlayer=make("Player") Players.p.GetPlayers=function() return {Players.LocalPlayer} end Players.p.GetPlayerFromCharacter=function(_,c) return if c==Players.LocalPlayer.Character then Players.LocalPlayer else nil end
local render={} local RunService=make("RunService") RunService.p.PreRender={Connect=function(_,f) table.insert(render,f) end,Wait=function() coroutine.yield() end} RunService.p.IsServer=function() return false end RunService.p.IsClient=function() return true end RunService.p.IsStudio=function() return false end RunService.p.Heartbeat=signal()
local json={} local Http={JSONEncode=function(_,t) local k="" for h,w in t do k..=h.."="..w end json[k]=t return k end,JSONDecode=function(_,k) return json[k] end}
local onShow=signal() local Tags={GetInstanceAddedSignal=function(_,t) return if t=="BugShow" then onShow else signal() end,GetInstanceRemovedSignal=signal,GetTagged=function() return {} end}
local RS=make("ReplicatedStorage") Shared.Parent=RS
local game={GetService=function(_,s) return if s=="Players" then Players elseif s=="ReplicatedStorage" then RS elseif s=="RunService" then RunService elseif s=="HttpService" then Http elseif s=="CollectionService" then Tags else any end,Workspace=workspace}
local sources,loaded={},{}
local function require(m) if type(m)=="function" then return m() end if loaded[m]==nil then loaded[m]=sources[m.p.source](m) end return loaded[m] end
${mods.map((s,i)=>`sources[${i+1}]=function(script)\n${s}\nend`).join('\n')}
local Heroes=require(Shared.Heroes) local Swings=require(Shared.Swings) local Gear=require(Shared.Gear)
local HttpService,ReplicatedStorage=Http,RS
local BugView={bugs={},blocks={},gazeBlocks=function() return pairs({}) end}
local seen={bugface=(function() local script={Parent=RS} ${face.replaceAll('require(script.Parent.BugView)','BugView')}
end)(),flag=(function() ${flag}
end)()}
;(function()
 local script={Parent={BugFace=function() return seen.bugface end,Soundscape=function() return any end,Flag=function() return seen.flag end,MuzzleFlash=function() return function() end end,BugView=function() return BugView end}}
${anim}
end)()
-- server/HeroBody's mount, and what holding a weapon sets
local PreRender=render[1]
local function dress(hero)
 local char=make("Model") char.Name="Char" local root=make("Part") root.Name="HumanoidRootPart" root.CFrame=CFrame.new(0,3,0) root.Parent=char local hum=make("Humanoid") hum.Parent=char
 local own=Heroes.byId[hero.id] local drawn=table.clone(hero) drawn.weapons=own.weapons
 local m=Heroes.buildModel(drawn) root.Size=vec(m.Body.Size.X,2,m.Body.Size.Z)
 for _,p in m:GetDescendants() do if p:IsA("BasePart") then local w=make("WeldConstraint") w.Parent=p end end
 m.Name="HeroBody" m:SetAttribute("Hero",hero.id)
 m:SetAttribute("Held",if hero.weapons==own.weapons then nil else Http:JSONEncode(hero.weapons)) m:SetAttribute("Gun",hero.gun~=nil) m:SetAttribute("Weapon",hero.weapon)
 m.Parent=char Players.LocalPlayer.p.Character=char char.Parent=workspace
 Players.LocalPlayer:SetAttribute("Mode","ProvingGrounds") Players.LocalPlayer:SetAttribute("TrialHero",hero.id)
 Players.LocalPlayer.CharacterAdded.fire(char)
 return char,hum,m
end
local function run(t) while t>1e-9 do local dt=math.min(t,1/60) clock+=dt PreRender(dt) t-=dt end end
local out={}
local function shoot(label,m)
 local rows={}
 for _,p in m:GetDescendants() do if p:IsA("BasePart") and p.Transparency<1 and p.Name~="Banner" and p.Name~="Mark" and not (p.Name=="Armor" and p.p.ClassName=="MeshPart") then
  local s,mesh=p.Size,p:FindFirstChildOfClass("SpecialMesh")
  if mesh then s*=mesh.Scale end
  local kind=if mesh and mesh.MeshType=="MeshType.Sphere" or mesh and mesh.MeshType=="MeshType.FileMesh" or p.Shape=="PartType.Ball" or p.p.ClassName=="MeshPart" then 1 elseif p.Shape=="PartType.Cylinder" then 2 else 0
  local n={p.CFrame:GetComponents()} for _,x in {s.X,s.Y,s.Z,p.Color.R*255,p.Color.G*255,p.Color.B*255,kind} do table.insert(n,x) end
  for i,x in n do assert(x==x,label..": "..p.Name.." is nowhere") n[i]=string.format("%.3f",x) end
  table.insert(rows,table.concat(n,","))
 end end
 table.insert(out,label.."|"..table.concat(rows,";"))
end
local function bump(m,k) m.Body:SetAttribute(k,(m.Body:GetAttribute(k) or 0)+1) end
local checked,tips=0,0
for _,h in Heroes.list do
 if ${ids?`table.find({${ids.map(i=>JSON.stringify(i))}},h.id)`:'true'} then
 local kits={h,h.secondary}
 if h.holds then for _,name in Heroes.choices(h,"Melee") do local e=Heroes.equip(h,{Melee=name}) if e~=h then table.insert(kits,e) end end end -- one with holds of its own: every weapon he can be given
 for _,hero in kits do
  local char,hum,m=dress(hero)
  run(1) shoot(h.id.." "..tostring(hero.weapon).."|rest",m)
  local rest={} -- his hands (or bare forearms), and where they rest
  for _,p in m:GetDescendants() do if (p.Name=="Forearm" or p.Name=="WeaponForearm") and p:IsA("BasePart") then local q=p:FindFirstChild("Hand") or p rest[q]=q.Position end end
  if h.holds and hero.weapon~=h.arsenal.Melee and not hero.gun then -- (the only one so far is "haul")
   local hand,over for _,p in rest do if hand==nil or p.X>hand.X then hand=p end end
   for _,p in m:GetDescendants() do if p.Name=="Weapon" and p:IsA("BasePart") and p.Position.Z>hand.Z and p.Position.Y>hand.Y then -- (not his shield's)
    over=true
    for _,b in {m.Body,m:FindFirstChild("Head",true)} do assert((b.CFrame:PointToObjectSpace(p.Position)/(b.Size/2)).Magnitude>1,h.id.."'s "..hero.weapon.." is inside him") end
   end end
   assert(over,h.id.."'s "..hero.weapon.." is not over his shoulder")
  end
  hum:SetAttribute("Guarding",true) run(.6) shoot(h.id.." "..tostring(hero.weapon).."|guard",m)
  local shield=m:FindFirstChild("Targe",true)
  if shield then
   assert(shield.CFrame.ZVector.Z>.95 and shield.Position.Z<m.Body.Position.Z-.4 and math.abs(shield.Position.X)<.4,h.id.."'s shield is not in front of him")
  elseif hero.weapons and hero.weapons.left and Gear.holds[Gear.weapons[hero.weapons.left].hold].shield then
   local like,big -- the shield itself: the part shaped as its biggest one, thin the way it faces (its size is his arms', and it may hang from the model)
   for _,p in Gear.model(hero.weapons.left):GetDescendants() do if p:IsA("BasePart") and (not like or p.Size.Magnitude>like.Size.Magnitude) then like=p end end
   for _,p in m:GetDescendants() do if p.Name=="Weapon" and p:IsA("BasePart") and (p.Size.Unit-like.Size.Unit).Magnitude<1e-3 then big=p end end
   local s=big.Size local thin=if s.X<=s.Y and s.X<=s.Z then big.CFrame.XVector elseif s.Y<=s.Z then big.CFrame.YVector else big.CFrame.ZVector
   assert(math.abs(thin.Z)>.95 and big.Position.Z<m.Body.Position.Z-.4 and math.abs(big.Position.X)<m.Body.Size.X/2+.1,h.id.."'s shield is not in front of him: "..tostring(thin.Z).." "..big.Position.X.." "..big.Position.Z)
  else
   local up=0
   for p,at in rest do if p.Position.Z<m.Body.Position.Z and (p.Position-at).Magnitude>.1 then up+=1 end end
   assert(up>=2,h.id.." puts "..up.." hands up")
  end
  bump(m,"Parry")
  for _,t in {.05,.06,.05,.07} do run(t) shoot(h.id.." "..tostring(hero.weapon).."|parry",m) end
  run(1)
  hum:SetAttribute("Guarding",false) run(1) shoot(h.id.." "..tostring(hero.weapon).."|after",m)
  for p,at in rest do assert((p.Position-at).Magnitude<.35,h.id.."'s hands come back down") end
  if hero~=h.secondary and Swings.list[hero.weapon] and Swings.list[hero.weapon].moves then bump(m,"Attack") local hit=Swings.list[hero.weapon].hit run(hit-.05) shoot(h.id.." "..hero.weapon.."|windup",m) run(.05) shoot(h.id.." "..hero.weapon.."|hit",m) run(.06) shoot(h.id.." "..hero.weapon.."|end",m) end
  -- his shots start at the front of the gun in his hands, wherever he first aims it
  if hero.gun and hero.weapon~="Fireball" then
   m.Body:SetAttribute("Aim",.6) run(1) local up=BugView.muzzle(m) m.Body:SetAttribute("Aim",0) run(1)
   local tip,front,near=BugView.muzzle(m),1e9,1e9
   assert(tip and up and up.Y>tip.Y,h.id.."'s "..tostring(hero.weapon).." has no tip, or it doesn't follow his aim")
   for _,p in m:GetDescendants() do if p:IsA("BasePart") and p.Name~="Armor" and p.Transparency<1 then
    local q=p.CFrame:PointToObjectSpace(tip) local s=p.Size/2
    local out=vec(math.max(0,math.abs(q.X)-s.X),math.max(0,math.abs(q.Y)-s.Y),math.max(0,math.abs(q.Z)-s.Z)).Magnitude
    if out<.02 then near=0 end
    if p.Name=="Weapon" then for _,x in {-1,1} do for _,y in {-1,1} do for _,z in {-1,1} do front=math.min(front,(p.CFrame*vec(s.X*x,s.Y*y,s.Z*z)).Z) end end end end
   end end
   assert(near==0 and tip.Z<m.Body.Position.Z-1 and (front==1e9 or tip.Z<front+.15),h.id.."'s "..tostring(hero.weapon).." shoots from "..tip.Z..", its front is at "..front)
   tips+=1
  end
  checked+=1
  char:Destroy()
 end end
end
-- creeps, as BugView draws them: every part welded to the Body, which it puts back each frame
local creeps=0
local Units=require(Shared.Units)
for _,u in Units.list do
 local who="creep "..u.name
 if u.weapons and not u.static and ${ids?`(${ids.includes('creeps')} or table.find({${ids.map(i=>JSON.stringify(i))}},who))`:'true'} then
  local m=Units.build(u) local body=m.Body local at=body.CFrame
  for _,p in m:GetDescendants() do if p:IsA("BasePart") and p~=body then local w=make("Weld") w.C0=at:ToObjectSpace(p.CFrame) w.Part1=p w.Parent=p end end
  m.Parent=workspace.Bugs
  local function go(t) while t>1e-9 do local dt=math.min(t,1/60) body.CFrame=at run(dt) for _,p in m:GetDescendants() do if p.p.ClassName=="Weld" and p.Part1 then p.Part1.CFrame=body.CFrame*p.C0 end end t-=dt end end
  local held -- what it strikes with: its right hand's weapon, or that hand
  local group=m:FindFirstChild("RightArm")
  local function tip() -- how far ahead of the Body's middle that reaches
   local far=1e9
   for _,p in held do for _,x in {-1,1} do for _,y in {-1,1} do for _,z in {-1,1} do far=math.min(far,(p.CFrame*vec(p.Size.X/2*x,p.Size.Y/2*y,p.Size.Z/2*z)).Z) end end end end
   return at.Position.Z-far
  end
  go(1) shoot(who.."|rest",m)
  local other -- a hand on the gun beside the one that holds it: it stays there
  for _,g in m:GetChildren() do if g:GetAttribute("Support") then other=g:FindFirstChild("Forearm") end end
  assert((other~=nil)==(u.holds~=nil and u.holds.shoot=="brace"),who.."'s other hand")
  local function gap() for _,p in group:GetDescendants() do if p.Name=="Weapon" then return p.CFrame:PointToObjectSpace(other.CFrame*vec(0,-other.Size.Y/2,0)) end end end
  local grip=other and gap()
  local function gripped() if other then assert((gap()-grip).Magnitude<.12,who.."'s other hand leaves his gun: "..(gap()-grip).Magnitude) end end
  if u.weapons.right then
   held={} for _,p in group:GetDescendants() do if p.Name=="Weapon" and p:IsA("BasePart") then table.insert(held,p) end end
   assert(#held>0,who.." holds nothing")
   local rest=tip()
   bump(m,"Attack")
   if u.ranged then
    go(.19) shoot(who.."|aim",m) local before=tip() gripped() go(.03) shoot(who.."|shot",m) gripped()
    if u.weapons.right~="Bomb" then assert(math.abs(before-rest)<.1 and tip()<before-.03,who.."'s gun kicks as the shot leaves: "..rest.." "..before.." "..tip()) end
   else
    local hits=Swings.list[u.weapons.right]
    for i=1,3 do -- a combo, as fast as it can strike
     go(.6) shoot(who.."|windup",m) local wound=tip() go(.4) shoot(who.."|hit",m) local hit=tip()
     assert(hit>wound and hit>body.Size.Z/2,who.."'s blow "..i.." lands out in front on time: "..wound.." "..hit)
     go(math.max(1,u.attackCooldown)-1+.1) shoot(who.."|after",m)
     if i<3 then bump(m,"Attack") end
    end
    assert(hits,who.." has no swing")
   end
   go(3) shoot(who.."|rest again",m)
   assert(math.abs(tip()-rest)<.1+.2*math.abs(rest),who.." comes back to rest: "..rest.." "..tip())
  else
   bump(m,"Attack") go(.6) shoot(who.."|windup",m) go(.4) shoot(who.."|hit",m) go(3)
  end
  creeps+=1 m:Destroy()
 end
end
do -- the War Snail's headbutt: its head draws back, then lands out in front as the server's blow does, eyes and all
 local m=Units.build(Units.byName["War Snail"]) local body=m.Body local at=body.CFrame m.Parent=workspace.Bugs
 local head,eye for _,p in m:GetDescendants() do if p.Name=="Slime" and (not head or p.Position.Z<head.Position.Z) then head=p elseif p.Name=="Eye" then eye=p end end
 local function go(t) while t>1e-9 do local dt=math.min(t,1/60) body.CFrame=at run(dt) t-=dt end end
 go(1) local rest,on=head.Position.Z,head.CFrame:PointToObjectSpace(eye.Position)
 bump(m,"Attack") go(.75) assert(head.Position.Z>rest+.3,"the snail draws back: "..rest.." "..head.Position.Z)
 go(.25) assert(head.Position.Z<rest-.6,"the snail's headbutt lands at 1 s: "..rest.." "..head.Position.Z)
 assert((head.CFrame:PointToObjectSpace(eye.Position)-on).Magnitude<.05,"the snail's eyes stay on its head")
 go(3) assert(math.abs(head.Position.Z-rest)<.02,"the snail comes back to rest") m:Destroy()
end
-- headshots (HeroSelect.headshot): the eyes stay in the picture, facing it, all through the idle
local HeroSelect={}
${camera}
local faces=0
local function headshot(who,label)
 local m=Heroes.buildModel(who) m:SetAttribute("Still",true) m.Parent=make("ViewportFrame")
 local at=HeroSelect.faceCamera(m) onShow.fire(m)
 local eyes={} for _,p in (m:FindFirstChild("Head",true) or m):GetDescendants() do if p.Name=="Eye" then table.insert(eyes,p) end end
 for _=1,60 do
  run(.1)
  for _,p in eyes do
   local q=at:PointToObjectSpace(p.Position) local edge=-q.Z*math.tan(math.rad(20)) -- (Ui.viewport sees 40 degrees)
   assert(q.Z<0 and math.max(math.abs(q.X),math.abs(q.Y))+p.Size.X/2<edge*.9,label.."'s eyes leave the headshot")
   assert(p.CFrame.LookVector.Z<-.6,label.." turns away from the headshot")
  end
 end
 faces+=1 m:Destroy()
end
for _,h in Heroes.list do if ${ids?`table.find({${ids.map(i=>JSON.stringify(i))}},h.id)`:'true'} then headshot(h,h.id) end end
local Config=require(Shared.Config)
headshot(Config.General,"the General") for k,g in Config.Generals do headshot(g,"the General of "..k) end
return table.concat(out,"\\n").."\\nPassed: "..checked.." heroes' weapons block, parry and come back to rest; "..tips.." guns shoot from their tips; "..faces.." headshots stay on the face; "..creeps.." creeps strike as heroes do"
`
const [text]=await state.loadstring(lua,'film',true)()
state.destroy()
const rows=text.split('\n');console.log(rows.pop())
if(OUT){
	// --- draws each hero's shots side by side: from ahead on top, from his left side below
	const S=260,H=S*2
	const sheets=new Map();for(const r of rows){const [who,what,data]=r.split('|');if(!sheets.has(who))sheets.set(who,[]);sheets.get(who).push([what,data.split(';').map(x=>x.split(',').map(Number))])}
	fs.mkdirSync(OUT,{recursive:true})
	const crc=b=>{let c=~0;for(const x of b){c^=x;for(let k=0;k<8;k++)c=c>>>1^(c&1?0xedb88320:0)}return ~c>>>0}
	for(const [who,shots] of sheets){
		const W=S*shots.length,img=Buffer.alloc(W*H*3,232)
		const all=shots[0][1];let lo=9,hi=-9;for(const p of all){lo=Math.min(lo,p[1]);hi=Math.max(hi,p[1])}
		const mid=(Math.max(lo,-0.5)+Math.min(hi,11))/2,zoom=S/Math.min(14,Math.max(4.6,(hi-lo)*1.25))
		shots.forEach(([,parts],n)=>[0.45,Math.PI/2].forEach((yaw,v)=>{
			const depth=new Float32Array(S*S).fill(1e9),c=Math.cos(yaw),s=Math.sin(yaw)
			const look=(x,y,z)=>{x=-x;z=-z;return [x*c+z*s,y,-x*s+z*c]} // from ahead: his right on our left
			for(const p of parts){
				const R=[look(p[3],p[6],p[9]),look(p[4],p[7],p[10]),look(p[5],p[8],p[11])],o=look(p[0],p[1]-mid,p[2]),h=[p[12]/2,p[13]/2,p[14]/2],kind=p[18]
				const ex=Math.hypot(...R.map((r,i)=>r[0]*h[i]))*1.8,ey=Math.hypot(...R.map((r,i)=>r[1]*h[i]))*1.8
				for(let py=Math.max(0,Math.floor(S/2-(o[1]+ey)*zoom));py<Math.min(S,S/2-(o[1]-ey)*zoom);py++)for(let px=Math.max(0,Math.floor(S/2+(o[0]-ex)*zoom));px<Math.min(S,S/2+(o[0]+ex)*zoom);px++){
					const dx=(px+.5-S/2)/zoom-o[0],dy=(S/2-py-.5)/zoom-o[1]
					// the ray in the part's own space: q + t*d, along +Z towards us
					const q=R.map((r,i)=>(r[0]*dx+r[1]*dy)/h[i]),d=R.map((r,i)=>r[2]/h[i]);let t,nrm
					if(kind===1){const a=d[0]**2+d[1]**2+d[2]**2,b=q[0]*d[0]+q[1]*d[1]+q[2]*d[2],cc=q[0]**2+q[1]**2+q[2]**2-1,D=b*b-a*cc;if(D<0)continue;t=(-b+Math.sqrt(D))/a;nrm=q.map((x,i)=>(x+t*d[i])/h[i])}
					else{let far=1e9,near=-1e9,ax=0;for(let i=kind===2?0:0;i<(kind===2?1:3);i++){if(Math.abs(d[i])<1e-9){if(Math.abs(q[i])>1)near=1e10;continue}const a=(1-q[i])/d[i],b=(-1-q[i])/d[i];near=Math.max(near,Math.min(a,b));if(Math.max(a,b)<far){far=Math.max(a,b);ax=i}}
						if(kind===2){const a=d[1]**2+d[2]**2,b=q[1]*d[1]+q[2]*d[2],cc=q[1]**2+q[2]**2-1,D=b*b-a*cc;if(D<0)continue;if(a>1e-12){near=Math.max(near,(-b-Math.sqrt(D))/a);if((-b+Math.sqrt(D))/a<far){far=(-b+Math.sqrt(D))/a;ax=3}}}
						if(near>far)continue;t=far;nrm=ax===3?[0,(q[1]+t*d[1])/h[1],(q[2]+t*d[2])/h[2]]:[0,1,2].map(i=>i===ax?Math.sign(d[i]):0)}
					const z=-(o[2]+t);if(z>=depth[py*S+px])continue;depth[py*S+px]=z
					const w=[0,1,2].map(k=>R[0][k]*nrm[0]+R[1][k]*nrm[1]+R[2][k]*nrm[2]),l=Math.hypot(...w)||1,lit=.45+.55*Math.max(0,(w[0]*.35+w[1]*.7+w[2]*.6)/l)
					const at=((v*S+py)*W+n*S+px)*3;for(let k=0;k<3;k++)img[at+k]=Math.min(255,(p[15+k]*.85+30)*lit)
				}
			}
		}))
		const raw=Buffer.alloc(H*(W*3+1));for(let y=0;y<H;y++)img.copy(raw,y*(W*3+1)+1,y*W*3,(y+1)*W*3)
		const chunk=(t,d)=>{const b=Buffer.concat([Buffer.from(t),d]),n=Buffer.alloc(4),e=Buffer.alloc(4);n.writeUInt32BE(d.length);e.writeUInt32BE(crc(b));return Buffer.concat([n,b,e])}
		const head=Buffer.alloc(13);head.writeUInt32BE(W);head.writeUInt32BE(H,4);head.set([8,2,0,0,0],8)
		fs.writeFileSync(path.join(OUT,who.replace(/\W+/g,'-')+'.png'),Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',head),chunk('IDAT',zlib.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]))
	}
}
