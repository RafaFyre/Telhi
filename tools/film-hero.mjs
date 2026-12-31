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
// Or: --model <model.rbxmx> <seconds> <out.json> [studs a second] [loadout] [leap, web or fly]: any bug's model standing still, or walking after a second of that and stopping a second and a half before the end, where each of its parts is 30 times a second, for a film of it. loadout: one of SpiderLord.luau's, in his hands ("" for none). leap: it leaps once, 24 studs on and 12 up, as the server would move it. web: it shoots a web from each wrist in turn, then from all six, at a spot 25 studs ahead.
const MODEL=process.argv[2]==='--model'&&process.argv.slice(3)
// Or: --crew "Dragonfly Gunship" <seconds> <out.json>: (any other unit just stands there in its gear) a dragonfly with its crew in a fight, as Dogfight.luau flies it, for tools/film-dragonfly-crew.py.
const CREW=process.argv[2]==='--crew'&&process.argv.slice(3)
const [,,OUT,ONLY]=MODEL||CREW?[]:process.argv

// --- the game's files as Luau: every shared module, and every model as nested tables
const nums=(s,tag)=>{const m=s.match(new RegExp(`name="${tag}">([\\s\\S]*?)</`+(tag==='CFrame'?'CoordinateFrame':'Vector3')+'>'));return m&&[...m[1].matchAll(/>([^<>\s]+)</g)].map(x=>+x[1])}
function tree(xml){
	const top={kids:[]},stack=[top]
	for(const t of xml.matchAll(/<Item class="(\w+)"[^>]*>|<\/Item>|<Properties>([\s\S]*?)<\/Properties>/g)){
		if(t[1]){const k={class:t[1],kids:[]};stack.at(-1).kids.push(k);stack.push(k)}
		else if(t[0]==='</Item>')stack.pop()
		else{
			const it=stack.at(-1),p=t[2],one=(re)=>(p.match(re)||[])[1]
			it.name=one(/<string name="Name">([^<]*)</);it.id=one(/name="MeshId"><url>([^<]*)</);it.cf=nums(p,'CFrame');it.size=nums(p,'size');it.scale=nums(p,'Scale')
			it.color=one(/name="Color3uint8">(\d+)/);it.shape=one(/name="shape">(\d+)/);it.mesh=one(/name="MeshType">(\d+)/);it.value=one(/<string name="Value">([^<]*)</);const n=one(/<double name="Value">([^<]*)</);if(n!==undefined)it.value=+n
			it.clear=one(/name="Transparency">([^<]*)/)
		}
	}
	return top.kids[0]
}
const node=t=>`N(${JSON.stringify(t.class)},${JSON.stringify(t.name)},{${[t.cf&&`cf={${t.cf}}`,t.size&&`size={${t.size}}`,t.scale&&`scale={${t.scale}}`,t.color&&`color=${(+t.color)&0xffffff}`,t.shape&&`shape=${t.shape}`,t.mesh&&`mesh=${t.mesh}`,(MODEL||CREW)&&t.id&&`id=${JSON.stringify(t.id)}`,t.value!==undefined&&`value=${JSON.stringify(t.value)}`,t.clear&&`clear=${+t.clear}`].filter(Boolean)}},{${t.kids.map(node)}})`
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
const held=read(path.join(SRC,'client/Execution.luau')).match(/function Execution\.held[\s\S]*?\nend\n/)[0]
const camera=read(path.join(SRC,'client/HeroSelect.luau')).match(/function HeroSelect\.faceCamera[\s\S]*?\nend\n/)[0]
const MODELS=path.join(import.meta.dirname,'..','assets/models')
const rodents=ONLY&&!ONLY.split(',').includes('rodents')?[]:['axe-mouse/Axe Mouse',...['Berserker','Swordsman','Mauler'].map(n=>`rabbit-${n.toLowerCase()}/game/Rabbit ${n}`),'../../src/shared/Models/Bugs/Axe Rat'].map(f=>node(tree(read(path.join(MODELS,f+'.rbxmx')))))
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
 if k=="Parent" then if p.gone and v then error("The Parent property of "..p.Name.." is locked, new parent "..v.p.Name) end if p.Parent then local i=table.find(p.Parent.kids,s) if i then table.remove(p.Parent.kids,i) end end p.Parent=v if v then table.insert(v.kids,s) if v.sig.ChildAdded then v.sig.ChildAdded.fire(s) end end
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
function IM:Clone() local function go(n) local c=make(n.p.ClassName) for k,v in n.p do if k~="Parent" and k~="gone" then c.p[k]=v end end for k,v in n.at do c.at[k]=v end for _,o in n.kids do go(o).Parent=c end return c end return go(self) end
function IM:Destroy() self.Parent=nil self.p.gone=true for _,c in table.clone(self.kids) do c:Destroy() end end IM.Remove=IM.Destroy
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
 if d.mesh then i.p.MeshType=Enum.MeshType[MESHES[d.mesh] or "Brick"] end if d.value then i.p.Value=d.value end if d.clear then i.p.Transparency=d.clear end if d.source then i.p.source=d.source end i.p.id=d.id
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
 local script={Parent={BugFace=function() return seen.bugface end,Soundscape=function() return any end,Cape=function() return {NAMES={}} end,Flag=function() return seen.flag end,MuzzleFlash=function() return function() end end,BugView=function() return BugView end}}
${anim}
end)()
-- server/HeroBody's mount, and what holding a weapon sets
local PreRender=render[1]
local function dress(hero)
 local char=make("Model") char.Name="Char" local root=make("Part") root.Name="HumanoidRootPart" root.CFrame=CFrame.new(0,3,0) root.Parent=char local hum=make("Humanoid") hum.Parent=char
 local own=Heroes.byId[hero.id] local drawn=table.clone(hero) drawn.weapons,drawn.holds=own.weapons,own.holds
 local m=Heroes.buildModel(drawn) root.Size=vec(m.Body.Size.X,2,m.Body.Size.Z)
 for _,p in m:GetDescendants() do if p:IsA("BasePart") then local w=make("WeldConstraint") w.Parent=p end end
 m.Name="HeroBody" m:SetAttribute("Hero",hero.id)
 m:SetAttribute("Held",if hero.weapons==own.weapons then nil else hero.kit or Http:JSONEncode(hero.weapons)) m:SetAttribute("Resting",hero.resting) m:SetAttribute("Gun",hero.gun~=nil) m:SetAttribute("Weapon",hero.weapon)
 m.Parent=char Players.LocalPlayer.p.Character=char char.Parent=workspace
 Players.LocalPlayer:SetAttribute("Mode","ProvingGrounds") Players.LocalPlayer:SetAttribute("TrialHero",hero.id)
 Players.LocalPlayer.CharacterAdded.fire(char)
 return char,hum,m
end
local function run(t) while t>1e-9 do local dt=math.min(t,1/60) clock+=dt PreRender(dt) t-=dt end end
local out={}
${CREW?`do
 math.randomseed(4)
 local Dogfight=(function() ${read(path.join(SRC,'server/Dogfight.luau'))} end)()
 local function bump(m,k) m.Body:SetAttribute(k,(m.Body:GetAttribute(k) or 0)+1) end
 local Units=require(Shared.Units) local u=Units.byName[${JSON.stringify(CREW[0])}] local m=Units.build(u) local body=m.Body local lift=body.Position.Y local at=body.CFrame local rest=at.Rotation -- (some lean)
 local list={} local welds={} for _,p in m:GetDescendants() do if p:IsA("BasePart") then table.insert(list,p) if p~=body then local w=make("Weld") w.C0=at:ToObjectSpace(p.CFrame) w.Part1=p w.Parent=p table.insert(welds,w) end end end
 m.Parent=workspace.Bugs
 local b={id=1,x=8,z=if u.flight=="orbit" then 40 else 62} local foe=vec(0,1.5,0) local high,yaw,shotAt,tailAt=if u.riders then 12 else 0,0,0,0
 local frames,shots,first={},{},1 b.hover=high local px,pz=b.x,b.z local left=false
 for f=1,${+CREW[1]*30} do local t=f/30 local fired=false
  for _=1,2 do local dt=1/60
   if u.flight and u.flight~="hauls" then
    local gx,gz,h=Dogfight.step(b,u,foe.X,foe.Z,dt) local d=math.sqrt((gx-b.x)^2+(gz-b.z)^2) if d>.3 then local k=math.min(1,u.speed*dt/d) b.x+=(gx-b.x)*k b.z+=(gz-b.z)*k end
    b.hover+=math.clamp((h or 12)-b.hover,-24*dt,24*dt)
   elseif u.riders then -- the Dropship: in, down along the ground, its troops off, and up again
    if t<2 then b.z-=22*dt elseif t<5.5 then b.hover=math.max(0,b.hover-Dogfight.SINK*dt) if b.hover>=1 then b.z-=22*Dogfight.throttle(-Dogfight.SINK,b.hover)*dt end else b.hover=math.min(12,b.hover+24*dt) b.z-=22*dt end
    if t>3.8 and not left then left=true bump(m,"Attack") end
   end
   local mx,mz=b.x-px,b.z-pz px,pz=b.x,b.z local to=if u.flight=="orbit" then math.atan2(foe.Z-b.z,b.x-foe.X) elseif mx*mx+mz*mz>1e-6 then math.atan2(-mx,-mz) else yaw
   if f==1 then yaw=to end local by=(to-yaw+math.pi)%(2*math.pi)-math.pi yaw+=math.clamp(by,-3.5*dt,3.5*dt)
   at=CFrame.new(b.x,lift+b.hover,b.z)*CFrame.Angles(0,yaw,0)*rest body:SetAttribute("Aloft",b.hover>1) body.CFrame=at workspace.CurrentCamera.CFrame=CFrame.lookAt(at.Position+vec(0,3,-14),at.Position) run(dt)
  end
  local dx,dz=foe.X-b.x,foe.Z-b.z local d=math.sqrt(dx*dx+dz*dz)
  if u.flight and d<u.range and t-shotAt>=u.attackCooldown and Dogfight.bears(b,u,dx,dz) then shotAt=t body:SetAttribute("AimAt",foe) bump(m,"Attack")
   if u.racks then local on,across=vec(b.hx,0,b.hz),vec(-b.hz,0,b.hx) for i=1,u.racks do local side=across*(if i%2==1 then 1 else -1) local from=at.Position+side*1.9+vec(0,-.4,0)+on*(i*.1*u.speed) local spot=vec(b.x+dx,.3,b.z+dz)+on*((i-(u.racks+1)/2)*2.5)+side*3 table.insert(shots,{t+(i-1)*.1,from,spot,1}) end
   else local tip=BugView.muzzle(m) if tip then table.insert(shots,{t,tip,foe+vec(math.random()*5-2.5,-1,math.random()*5-2.5),0}) end end end
  if u.tail and d<u.tail.range and t-tailAt>=u.tail.every and Dogfight.behind(b,dx,dz) then tailAt=t body:SetAttribute("TailAt",foe) bump(m,"Tail") local tip=BugView.muzzle(m,true) if tip then table.insert(shots,{t,tip,foe+vec(math.random()*5-2.5,-1,math.random()*5-2.5),0}) end end
  for _,w in welds do if w.Parent then w.Part1.CFrame=(w.Part0 or body).CFrame*w.C0 end end
  local rows={} for _,p in list do local n={p.CFrame:GetComponents()} for i,x in n do assert(x==x,p.Name.." is nowhere") n[i]=string.format("%.4f",x) end table.insert(n,if p.Transparency>=1 or p.LocalTransparencyModifier==1 then 0 else 1) table.insert(rows,"["..table.concat(n,",").."]") end table.insert(frames,"["..table.concat(rows,",").."]")
 end
 local parts={} for _,p in list do local s,mesh=p.Size,p:FindFirstChildOfClass("SpecialMesh") if mesh then s*=mesh.Scale end local up=p.Parent
  table.insert(parts,string.format('{"name":"%s","up":"%s","id":"%s","kind":"%s","size":[%.4f,%.4f,%.4f],"color":[%d,%d,%d]}',p.Name,up.Name,p.id or "",if p.p.ClassName=="MeshPart" then "mesh" elseif mesh or p.Shape=="PartType.Ball" then "ball" elseif p.Shape=="PartType.Cylinder" then "rod" else "box",s.X,s.Y,s.Z,p.Color.R*255,p.Color.G*255,p.Color.B*255)) end
 local fired={} for _,s in shots do table.insert(fired,string.format("[%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%d]",s[1],s[2].X,s[2].Y,s[2].Z,s[3].X,s[3].Y,s[3].Z,s[4])) end
 return '{"parts":['..table.concat(parts,",")..'],"shots":['..table.concat(fired,",")..'],"frames":['..table.concat(frames,",").."]}"
end`:''}
${MODEL?`do
 math.randomseed(4)
 local m=${node(tree(read(MODEL[0])))} local body=m.Body local at=body.CFrame
${MODEL[4]?` local Lord=require(Shared.SpiderLord) local l=Lord.loadouts[${JSON.stringify(MODEL[4])}] local build=l and Lord.build -- (or the name of a unit: its gear)
 if not l then l=require(Shared.Units).byName[${JSON.stringify(MODEL[4])}] build=l.build if l.sidearm then l.weapons=table.clone(l.weapons) for _,h in l.sidearm.hands do l.weapons[h]=l.sidearm.weapon end end end
 Gear.equip(m,l.weapons,nil,l.holds,build)`:''}
 local list,welds={},{} for _,armed in {false,true} do for _,p in m:GetDescendants() do if p:IsA("BasePart") and (p.Name=="Weapon" or p.Name=="Pump")==armed then table.insert(list,p) if p~=body then local w=make("Weld") w.C0=at:ToObjectSpace(p.CFrame) w.Part1=p w.Parent=p table.insert(welds,w) end end end end
 m.Parent=workspace.Bugs
 local frames,webs,hands,hand={},{},{},0
 -- armed: first he uses each weapon in turn, his guns, then his blades
 local cues,start={},30
${MODEL[4]?` for _,gun in {true,false} do for hand,w in l.weapons do if (Gear.holds[l.holds and l.holds[hand] or Gear.weapons[w].hold].ranged==true)==gun then cues[start]={gun=gun} start+=if gun then 42 else 48 end end end`:''}
 local leap=${MODEL[5]==='leap'?'require(Shared.Walk).gaits[m.Walk.Value].leap':'nil'} local from,t0=at,start/30
${MODEL[5]==='web'?' for i,hand in {"webRight","webLeft","webRightMid","webLeftMid","webRightLow","webLeftLow","webAll"} do cues[start]={web=hand.." "..i,hand=i-1} start+=36 end start-=36 body:SetAttribute("WebAt",(at*CFrame.new(0,0,-25)).Position*vec(1,0,1)+vec(0,4.2,0))':''}
 local last=start-30+${+MODEL[1]*30}
 for f=1,last do
  hand=cues[f] and cues[f].hand or hand table.insert(hands,hand)
  if cues[f] and cues[f].web then body:SetAttribute("Move",cues[f].web) elseif cues[f] and cues[f].gun and l.sidearm then BugView.muzzle(m,true) elseif cues[f] then m:SetAttribute("Gun",cues[f].gun) body:SetAttribute("Attack",f) end
  local speed=if f>start and f<=last-45 then ${+MODEL[3]||0} else 0
  if ${MODEL[5]==='fly'} then -- up, hangs there, off in a turn to his left and one to his right, and down again
   for i=1,2 do local t=(f+i/2)/30 local function ramp(a,b) local k=math.clamp((t-a)/(b-a),0,1) return k*k*(3-2*k) end
    speed=20*(ramp(4.5,6)-ramp(9,10.5)) local yaw=0.9*(ramp(5.5,6)-ramp(7,7.5))-0.9*(ramp(7.5,8)-ramp(9,9.5))
    at=at*CFrame.Angles(0,yaw/60,0)*CFrame.new(0,0,-speed/60) at=at.Rotation+vec(at.Position.X,from.Position.Y+7*(ramp(1,2.8)-ramp(11,13)),at.Position.Z)
    body:SetAttribute("Aloft",at.Position.Y-from.Position.Y>1) body.CFrame=at workspace.CurrentCamera.CFrame=CFrame.lookAt(at.Position+vec(0,3,-14),at.Position) run(1/60) end speed=0
  else
  if leap and f==start then body:SetAttribute("Move","leap 1") end
  for i=1,2 do at*=CFrame.new(0,0,-speed/60) if leap then local k=math.clamp((f/30+i/60-t0-leap.crouch)/leap.time,0,1) at=from*CFrame.new(0,48*k*(1-k),-24*k) end body.CFrame=at workspace.CurrentCamera.CFrame=CFrame.lookAt(at.Position+vec(0,3,-14),at.Position) run(1/60) end end -- (out of the camera's sight, BugAnim wouldn't pose it)
  for _,w in welds do if w.Parent then w.Part1.CFrame=body.CFrame*w.C0 end end
  local rows={} for _,p in list do local n={p.CFrame:GetComponents()} for _,x in {p.Size.X,p.Size.Y,p.Size.Z,p.Transparency} do table.insert(n,x) end
   for i,x in n do assert(x==x,p.Name.." is nowhere") n[i]=string.format("%.5f",x) end table.insert(rows,"["..table.concat(n,",").."]") end
  table.insert(frames,"["..table.concat(rows,",").."]")
  local web={} for _,p in if workspace:FindFirstChild("Webs") then workspace.Webs:GetChildren() else {} do local n={p.CFrame:GetComponents()} for _,x in {p.Size.X,p.Size.Y,p.Size.Z,p.Transparency} do table.insert(n,x) end for i,x in n do assert(x==x,"a web is nowhere") n[i]=string.format("%.4f",x) end table.insert(web,"["..table.concat(n,",").."]") end
  table.insert(webs,"["..table.concat(web,",").."]")
 end
 local names={} for _,p in list do table.insert(names,'"'..p.Name..'"') end
 local ids={} for _,p in list do table.insert(ids,'"'..(if p.Name=="Weapon" or p.Name=="Pump" then p.id or tostring(p.Shape) else "")..'"') end
 return '{"names":['..table.concat(names,",")..'],"ids":['..table.concat(ids,",")..'],"hands":['..table.concat(hands,",")..'],"webs":['..table.concat(webs,",")..'],"frames":['..table.concat(frames,",").."]}"
end`:''}
math.randomseed(4) -- (the same breathing every time)
local misses={}
local function shoot(label,m)
 local rows={}
 for _,p in m:GetDescendants() do if p:IsA("BasePart") and p.Transparency<1 and p.LocalTransparencyModifier~=1 and p.Name~="Banner" and p.Name~="Mark" and not (p.Name=="Armor" and p.p.ClassName=="MeshPart") then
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
local checked,tips,killed=0,0,0
-- Executions (Executions.luau), with an Ant Warrior where the enemy is (client/Execution.luau's held): each blow reaches it, he ends as he began.
local Executions=require(Shared.Executions) local Units0=require(Shared.Units)
local held=(function() local Execution={} local ROOT_Y=3 ${held} return Execution.held end)()
local victim=Units0.build(Units0.byName["Ant Warrior"]) local vb=victim.Body local ext=vb.Size
local vlook={y=vb.Position.Y,tilt=vb.CFrame.Rotation,radius=math.max(ext.X,ext.Z)/2,stats=Units0.byName["Ant Warrior"]}
local vparts={} for _,p in victim:GetDescendants() do if p:IsA("BasePart") then vparts[p]=vb.CFrame:ToObjectSpace(p.CFrame) end end
local function execute(h,hero,char,m,rest)
 for _,name in Executions.of(hero) do
  local ex=Executions.list[name] local root=char.HumanoidRootPart
  m.Body:SetAttribute("Execute",name.." "..tostring(clock)) victim.Parent=m local t=0
  local function to(at) run(at-t) t=at local cf=held(ex,t,vlook,root,m:GetAttribute("Height") or 4) for p,at in vparts do p.CFrame=cf*at end end
  local last=ex.beats[#ex.beats]
  local at={.15} for i,b in ex.beats do table.insert(at,b) if ex.beats[i+1] and ex.beats[i+1]-b>.3 then table.insert(at,b+(ex.beats[i+1]-b)*.45) table.insert(at,b+(ex.beats[i+1]-b)*.8) end end table.insert(at,last+.1) table.insert(at,ex.move.back)
  for _,x in at do to(x) shoot(h.id.." "..tostring(hero.weapon).." "..name.."|"..x,m)
   if table.find(ex.beats,x) and not (ex.shots and x>ex.beats[1]) then
    local near=1e9 for p in rest do near=math.min(near,(p.Position-vb.Position).Magnitude) end
    for _,p in m:GetDescendants() do if p.Name=="Weapon" and p:IsA("BasePart") and not p:IsDescendantOf(victim) then local q=p.CFrame:PointToObjectSpace(vb.Position) local s=p.Size/2 near=math.min(near,vec(math.max(0,math.abs(q.X)-s.X),math.max(0,math.abs(q.Y)-s.Y),math.max(0,math.abs(q.Z)-s.Z)).Magnitude) end end
    if near>vlook.radius+1.2 then table.insert(misses,h.id.." "..tostring(hero.weapon).." "..name.." @"..x..": "..string.format("%.2f",near)) end
   end
  end
  victim.Parent=nil run(1.5)
  for p,q in rest do assert((p.Position-q).Magnitude<(if h.build then .7 else .35),h.id.."'s hands come back down after "..name) end
  killed+=1
 end
end
for _,h in Heroes.list do
 if ${ids?`table.find({${ids.map(i=>JSON.stringify(i))}},h.id)`:'true'} then
 local kits={h,h.secondary}
 if h.holds then for _,name in Heroes.choices(h,"Melee") do local e=Heroes.equip(h,{Melee=name}) if e~=h then table.insert(kits,e) end end end -- one with holds of its own: every weapon he can be given
 if h.kits then for _,name in require(Shared.SpiderLord).order do local k=h.kits[name] if k~=h then table.insert(kits,k) table.insert(kits,k.secondary) end end end -- (Zil's sets)
 for _,hero in kits do
  local char,hum,m=dress(hero)
  run(1) shoot(h.id.." "..tostring(hero.weapon).."|rest",m)
  local rest={} -- his hands (or bare forearms), and where they rest
  for _,p in m:GetDescendants() do if (p.Name=="Forearm" or p.Name=="WeaponForearm") and p:IsA("BasePart") then local q=p:FindFirstChild("Hand") or p rest[q]=q.Position end end
  if h.holds and not h.build and hero.weapon~=h.arsenal.Melee and not hero.gun then -- (the only one so far is "haul")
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
  if h.kits and hero==h then -- his bite: mandibles open, armed hands shut on what's in front of him, and all of it back where it was
   local tipL,tipR=m:FindFirstChild("Left Mandible Tip",true),m:FindFirstChild("Right Mandible Tip",true) local body=m.Body local function way() return (tipR.Position-tipL.Position).Magnitude end
   local was=way()
   body:SetAttribute("Move","bite "..clock) run(.14) shoot(h.id.." bite|open",m) assert(way()>was+.4,"his mandibles open")
   run(.3) shoot(h.id.." bite|held",m) local near=0 for p,at in rest do if p.Position.Z<at.Z-.5 or math.abs(p.Position.X)<math.abs(at.X)-.5 then near+=1 end end assert(near>=4,"his upper arms hold it: "..near)
   run(.12) shoot(h.id.." bite|bitten",m) run(1.5) assert(math.abs(way()-was)<.05,"and shut")
  end
  execute(h,hero,char,m,rest)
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
   assert(near==0 and tip.Z<m.Body.Position.Z-1 and (front==1e9 or h.build or tip.Z<front+.15),h.id.."'s "..tostring(hero.weapon).." shoots from "..tip.Z..", its front is at "..front)
   tips+=1
  end
  if h.flight and hero.gun and hero.weapon~="Fireball" then -- flying and firing: he doesn't run on air, and the server's late aim (Aim) doesn't move his own gun
   local root=char.HumanoidRootPart local home=root.CFrame
   local function shake() -- how far his body moves about, once he's up
    local lo,hi=1e9,-1e9
    for i=1,120 do
     root.CFrame+=vec(0,0,-h.flight.speed/60)
     if i%8==0 then bump(m,"Attack") end
     run(1/60)
     if i>60 then
      local y=root.CFrame:PointToObjectSpace(m.Body.Position).Y lo,hi=math.min(lo,y),math.max(hi,y)
     end
    end
    return hi-lo
   end
   m.Body:SetAttribute("OwnAim",.2) hum:SetAttribute("Flying",true)
   local body=shake()
   hum:SetAttribute("Flying",nil) local ran=shake()
   assert(body<ran/3,h.id.." runs on air: "..body.." "..ran)
   local function aimed(by) m.Body:SetAttribute("Aim",by) run(2*math.pi/2.2) return root.CFrame:PointToObjectSpace(BugView.muzzle(m)).Y end
   run(1) assert(math.abs(aimed(.2)-aimed(-.8))<.1,h.id.."'s gun follows the server's aim, not his own")
   m.Body:SetAttribute("OwnAim",nil) m.Body:SetAttribute("Aim",0) root.CFrame=home run(1)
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
 if u.weapons and not u.static and not u.riders and ${ids?`(${ids.includes('creeps')} or table.find({${ids.map(i=>JSON.stringify(i))}},who))`:'true'} then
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
  local sleeve=group and group:FindFirstChild("Sleeve",true) if sleeve and sleeve.Parent.Name~="WeaponForearm" then sleeve=sleeve.Parent.Parent:FindFirstChild("WeaponForearm") sleeve=sleeve and sleeve:FindFirstChild("Sleeve") end
  local worn=sleeve and sleeve.Parent.CFrame:PointToObjectSpace(sleeve.Position)
  local function sleeved() if sleeve then assert((sleeve.Parent.CFrame:PointToObjectSpace(sleeve.Position)-worn).Magnitude<.02,who.."'s sleeve leaves his forearm") end end
  local other -- a hand on the gun beside the one that holds it: it stays there
  for _,g in m:GetChildren() do if g:GetAttribute("Support") then other=g:FindFirstChild("Forearm") end end
  assert((other~=nil)==(u.holds~=nil and (u.holds.shoot=="brace" or u.holds.shoot=="cradle" or u.holds.shoot=="heft" or u.holds.shoot=="hip" or u.holds.swing=="wield")),who.."'s other hand")
  assert(not u.sidearm or not u.ranged,who.." is no shooter for his sidearm")
  if u.sidearm then -- its other gun kicks when it fires, by itself, and comes back
   local arm=({left="LeftArm",leftLow="LeftLowerArm",rightLow="RightLowerArm"})[u.sidearm.hands[1]] local gun
   for _,p in m:FindFirstChild(arm):GetDescendants() do if p.Name=="Weapon" and p:IsA("BasePart") then gun=p end end
   go(1) local rest=gun.Position BugView.muzzle(m,true) go(.03) local shot=gun.Position go(3)
   assert((shot-rest).Magnitude>.04 and shot.Z>rest.Z and (gun.Position-rest).Magnitude<.15,who.."'s sidearm kicks back, then settles: "..(shot-rest).Magnitude.." "..(gun.Position-rest).Magnitude)
  end
  local function gap() for _,p in group:GetDescendants() do if p.Name=="Weapon" then return p.CFrame:PointToObjectSpace(if other:FindFirstChild("Joint") and not other:FindFirstChild("Hand") then Gear.palm(other,other.CFrame) else other.CFrame*vec(0,-other.Size.Y/2,0)) end end end
  local grip=other and gap()
  local function gripped() if other then assert((gap()-grip).Magnitude<.14,who.."'s other hand leaves his gun: "..(gap()-grip).Magnitude) end end
  if u.weapons.right then
   held={} for _,p in group:GetDescendants() do if p.Name=="Weapon" and p:IsA("BasePart") then table.insert(held,p) end end
   assert(#held>0,who.." holds nothing")
   local rest=tip()
   bump(m,"Attack")
   if u.ranged then
    go(.19) shoot(who.."|aim",m) local before=tip() gripped() go(.03) shoot(who.."|shot",m) gripped() sleeved()
    if u.weapons.right~="Bomb" then assert(math.abs(before-rest)<.1 and tip()<before-.03,who.."'s gun kicks as the shot leaves: "..rest.." "..before.." "..tip()) end
   else
    local hits=Swings.list[u.weapons.right]
    for i=1,3 do -- a combo, as fast as it can strike
     go(.6) shoot(who.."|windup",m) local wound=tip() go(.4) shoot(who.."|hit",m) local hit=tip() sleeved()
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
  if u.swap then -- its other weapon (BugView says so by Held): that one alone in hand, used its own way, by the same arms; and back
   go(2) local other,arms=Units.byName[u.swap.to],{}
   for _,p in m:GetDescendants() do if p:IsA("BasePart") and p.Name~="Weapon" then arms[p]=true end end
   local function armed() local n=0 for _,p in m:GetDescendants() do if p:IsA("BasePart") then if p.Name=="Weapon" then n+=1 else assert(arms[p],who.." got a new "..p.Name) end end end return n end
   local before,rest=armed(),tip()
   m:SetAttribute("Held",other.name) go(1)
   assert(armed()>0 and m:GetAttribute("Weapon")==other.weapons.right,who.." takes his other weapon")
   for _,p in held do assert(not p:IsDescendantOf(m),who.." puts the first away") end
   shoot(who.."|other",m) bump(m,"Attack") go(.6) shoot(who.."|other windup",m) go(.4) shoot(who.."|other hit",m) go(3)
   m:SetAttribute("Held",u.name) go(2) shoot(who.."|back",m)
   assert(armed()==before and m:GetAttribute("Weapon")==u.weapons.right and math.abs(tip()-rest)<.3+.2*math.abs(rest),who.." takes the first again: "..rest.." "..tip())
  end
  creeps+=1 m:Destroy()
 end
end
local Crew=require(Shared.DragonflyCrew)
local flown={} for _,u in Units.list do if u.riders then table.insert(flown,u.name) end end
for _,name in flown do -- each crew sits in its seats, feet and hands where they belong; the guns turn after what they're shot at, clear of the wings and of each other
 if ${ids?`(${ids.includes('creeps')} or table.find({${ids.map(i=>JSON.stringify(i))}},"creep "..name))`:'true'} then
 local u=Units.byName[name] local crew=Crew.of[u.model] local m=Units.build(u) local body=m.Body local at=body.CFrame local ants=m.Riders:GetChildren()
 local function hands(ant) local out={} for _,p in ant:GetDescendants() do if p.Name=="Palm" or p.Name=="Hand" or p.Name=="Forearm" or p.Name=="WeaponForearm" then for _,h in {p.Position,p.CFrame*vec(0,-p.Size.Y*.32,0)} do table.insert(out,h) end end end return out end
 local function off(ant,to) local near=1e9 for _,h in hands(ant) do near=math.min(near,(h-to).Magnitude) end return near end
 for i,s in crew.seats do local ant=ants[i] local feet=0
  if s.seat then for _,p in ant:GetDescendants() do if p.Name=="Shin" then local a,b=Gear.ends(p,p.CFrame,body["Seat "..s.seat].WorldPosition) local to=body["Ankle "..s.seat].WorldPosition feet+=1 assert((b-to*vec(math.sign(b.X),1,1)).Magnitude<.12,name.."'s rider "..i.." misses its stirrup: "..(b-to*vec(math.sign(b.X),1,1)).Magnitude) end end assert(feet==2,"two legs") end
  local place=at*CFrame.new(if s.seat then body["Seat "..s.seat].Position else s.at)*CFrame.Angles(0,s.face or 0,0)
  for hand,to in {right=if s.grip then body.Grip.WorldPosition else s.right and place*s.right,left=s.left and place*s.left} do assert(off(ant,to)<.32,name.."'s rider "..i.."'s "..hand.." hand is "..off(ant,to).." short") end end
 for _,p in m:GetDescendants() do if p:IsA("BasePart") and p~=body then local w=make("Weld") w.C0=at:ToObjectSpace(p.CFrame) w.Part1=p w.Parent=p end end
 m.Parent=workspace.Bugs
 local loose=0 for _,p in m:GetDescendants() do if p.p.ClassName=="Weld" then loose+=1 end end assert(loose==0,name..": every part is posed, "..loose.." aren't")
 local function go(t,f) while t>1e-9 do body.CFrame=at run(math.min(t,1/60)) t-=1/60 if f then f() end end end
 go(1) shoot("creep "..name.."|stands",m)
 local wings,guns={},m.Guns:GetChildren() for _,w in m:GetDescendants() do if w.Name=="Wing" and w:IsA("BasePart") and w:FindFirstChild("Joint") then table.insert(wings,w) end end
 local outline=if u.model:find("Fighter") or u.model:find("Dropship") then {{0,-.24,.24},{1.6,-.4,.66},{3.6,-.58,1.07},{5.6,-.78,.94},{7.6,-1.02,.18},{9,-1.2,-1.14}} else {{0,-.26,.26},{4.5,-.78,.68},{9,-1.12,.96}} -- (tools/build-dragonfly.py's OUTLINE)
 local function inside(q,w) local o=w.CFrame:PointToObjectSpace(q) local x,z=w.Joint.Position.X-o.X,w.Joint.Position.Z-o.Z if math.abs(o.Y)>.12 or x<0 then return false end
  for i=2,#outline do local a,b=outline[i-1],outline[i] if x<=b[1] then local t=(x-a[1])/(b[1]-a[1]) return z>a[2]+(b[2]-a[2])*t and z<a[3]+(b[3]-a[3])*t end end return false end
 local function clear() -- no gun is in a wing (a sheet over its whole box) or in an ant that isn't firing it; no wing is in an ant's head or chest
  for _,g in guns do for _,p in g:GetChildren() do for z=-10,10 do local q=p.CFrame*vec(0,0,p.Size.Z/2*z/10)
   for _,w in wings do assert(not inside(q,w),name.."'s "..w.Parent.Name.." hits its "..g.Name.." at "..z.." "..tostring(body.CFrame:PointToObjectSpace(q).X).." "..tostring(body.CFrame:PointToObjectSpace(q).Z)) end
   for k,ant in ants do if k~=g:GetAttribute("By") then for _,o in ant:GetDescendants() do if o:IsA("BasePart") and (o.Name=="Body" or o.Name=="Head") then assert((o.CFrame:PointToObjectSpace(q)/(o.Size/2)).Magnitude>1.05,name.."'s "..g.Name.." is in rider "..k) end end end end end end end
  for k,ant in ants do for _,o in ant:GetDescendants() do if o:IsA("BasePart") and (o.Name=="Body" or o.Name=="Head") then for _,w in wings do for y=-4,4 do assert(not inside(o.CFrame*vec(0,o.Size.Y*y/10,0),w),name.."'s wing hits rider "..k.."'s "..o.Name) end end end end end end
 at+=vec(0,12,0) body:SetAttribute("Aloft",true) go(1.5) shoot("creep "..name.."|flies",m)
 local mains={} for _,g in guns do if g.Name=="Gun" then table.insert(mains,g) end end
 local tips={}
 for n=1,4 do -- at what it fights, below and to the side its gun is on
  local aim=at*(if u.flight=="orbit" then vec(-25,-12,if n%2==0 then 2 else -2) else vec(0,-12,-40)) body:SetAttribute("AimAt",aim) bump(m,"Attack")
  body:SetAttribute("TailAt",at*vec(if n%2==0 then 12 else -12,-12,30)) bump(m,"Tail") go(.6,clear)
  local tip=BugView.muzzle(m) assert((tip~=nil)==(#mains>0),name.." shoots from a gun, if it has one")
  if tip then table.insert(tips,body.CFrame:PointToObjectSpace(tip)) local way=1e9 for _,g in mains do local p=g:GetChildren()[1] way=math.min(way,math.acos(math.clamp(p.CFrame.LookVector:Dot((aim-p.Position).Unit),-1,1))) end assert(way<(if u.flight=="runs" then .45 else .25),name.."'s gun points at its enemy: "..way.." off") end
  local rear=BugView.muzzle(m,true) assert((rear~=nil)==(u.tail~=nil),"a rear gun, or none") if rear then assert(body.CFrame:PointToObjectSpace(rear).Z>3,name.."'s rear gun points back") end
  if n==1 then shoot("creep "..name.."|shoots",m) end end
 if #mains==2 then assert(math.sign(tips[1].X)~=math.sign(tips[2].X),name.."'s two guns take turns") end
 if u.flight=="orbit" then assert(tips[1].X<-3,"the minigun is on his left") end
 local bench=0 for _,ant in ants do if ant:GetAttribute("Bench") then bench+=1 for _,p in ant:GetDescendants() do if p:IsA("BasePart") then assert(p.LocalTransparencyModifier==1,"he has set his troops down") end end end end assert(bench==(if u.model=="Dragonfly Dropship" then 4 else 0),"four on the benches")
 body:SetAttribute("Attack",0) go(1.2) for i=1,8 do body.CFrame=at at*=CFrame.new(0,0,-.3) run(1/60) clear() end shoot("creep "..name.."|flies on",m)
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
-- rodents' faces (BugFace), on the models with the brows apart: the ones in the game keep theirs still until those are uploaded
for _,m in {${rodents}} do
 local who=m.Name local body=m.Body local at=body.CFrame
 for _,p in m:GetDescendants() do if p:IsA("BasePart") and p~=body then local w=make("Weld") w.C0=at:ToObjectSpace(p.CFrame) w.Part1=p w.Parent=p end end
 m.Parent=workspace.Bugs
 local function step() body.CFrame=at run(1/60) for _,w in m:GetDescendants() do if w.p.ClassName=="Weld" then w.Part1.CFrame=body.CFrame*w.C0 end end end -- (what is still welded follows the Body)
 local brows,lids={},{} for _,p in m:GetDescendants() do if p.Name=="Brow" then brows[if p.Position.X>0 then 1 else -1]=p elseif p.Name:find("Eyelid") and not p.Name:find("Lower") then table.insert(lids,p) end end
 assert(brows[1] and brows[-1] and #lids==2,who.." has two brows and two upper lids")
 local head=m:FindFirstChild("Head",true) local still=head.CFrame local function on(p) return still*head.CFrame:Inverse()*p.CFrame end -- where it is with his head held still
 local rest={} for k,p in brows do rest[k]=on(p) end
 local function wear(name) body:SetAttribute("Face",name) for _=1,60 do step() end
  local dip,up,shown=0,0,0
  for k,p in brows do local now=on(p) local axis,turn=(now*rest[k]:Inverse()).Rotation:ToAxisAngle() dip+=turn*axis:Dot((still.Position-rest[k].Position).Unit)*k/2 up+=(now.Position-rest[k].Position).Y/2 assert((now.Position-rest[k].Position).Magnitude<.35,who.."'s brow leaves his face: "..name) end
  for _=1,20 do step() local n=0 for _,p in lids do if p.Transparency<1 then n+=1 end end shown=if _==1 then n else math.min(shown,n) end -- (at its least: a blink shows them too)
  return dip,up,shown end
 local calm,low,open=wear("neutral") local angry,_,half=wear("scowl") local sad=wear("frown") local _,high=wear("smile") local _,_,tight=wear("squint")
 assert(angry>calm+.2 and sad<calm-.2,who.."'s brows dip in anger and lift in sorrow: "..sad.." "..calm.." "..angry)
 assert(high>low+.02,who.."'s brows rise as he smiles") assert(open==0 and half==2 and tight==2,who.."'s lids stay open, or come halfway: "..open.." "..half.." "..tight)
 m:Destroy()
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
return table.concat(out,"\\n").."\\nPassed: "..checked.." heroes' weapons block, parry and come back to rest; "..tips.." guns shoot from their tips; "..faces.." headshots stay on the face; "..creeps.." creeps strike as heroes do; "..killed.." executions, short of the enemy: "..#misses.." "..table.concat(misses,", ")
`
const [text]=await state.loadstring(lua,'film',true)()
state.destroy()
if(MODEL||CREW){fs.writeFileSync((MODEL||CREW)[2],text);process.exit()}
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
