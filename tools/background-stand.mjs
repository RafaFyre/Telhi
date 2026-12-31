// Runs the background system (Background.luau, MegaBackground.luau) outside Roblox, with the real world map and hive cities, and hands
// back every part it makes. For test-mega-background.mjs.
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
export const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>s.slice(s.indexOf(a),s.indexOf(b))
export const compile=async f=>(await LuauState.createAsync()).loadstring(read(f),f,true)

const locations=[],terrain=[],stack=[]
for(const m of read('src/shared/Models/Maps/WorldMap.rbxmx').matchAll(/<Item class="(\w+)"|<\/Item>|<string name="Name">([^<]*)<|<Vector3 name="size">([^]*?)<\/Vector3>|<CoordinateFrame name="CFrame">([^]*?)<\/CoordinateFrame>|name="Color3uint8">(\d+)|name="shape">(\d)/g)){
 const nums=s=>s.match(/>[^<\s]+</g).map(t=>t.slice(1,-1)).join()
 if(m[1]) stack.push({c:'0',shape:1})
 else if(m[0]=='</Item>'){const o=stack.pop();if(o.s)(stack.at(-1).n=='Terrain'?terrain:locations).push(`{"${stack.at(-1).n}","${o.n}",CFrame.new(${o.f}),vec(${o.s}),${o.c&0xffffff},${o.shape}}`)}
 else if(m[2]!==undefined) stack.at(-1).n=m[2]
 else if(m[3]) stack.at(-1).s=nums(m[3])
 else if(m[4]) stack.at(-1).f=nums(m[4])
 else if(m[5]) stack.at(-1).c=m[5]
 else stack.at(-1).shape=m[6]
}
const kinds=[...read('src/shared/WorldMap.luau').matchAll(/id = "(\w+)".*kind = "(\w+)"/g)].map(m=>`{id="${m[1]}",kind="${m[2]}"}`)

// body: Luau that may use Background, MegaBackground (nil if there's none), camera, and dump(model): prints its parts as JSON lines.
export async function run(body,{background='src/client/Background.luau'}={}){
 const film=read('tools/film-hero.mjs'),mega='src/client/MegaBackground.luau'
 const source=fs.existsSync(background)?fs.readFileSync(background,'utf8').replaceAll('\r',''):read(background)
 const state=await LuauState.createAsync()
 return state.loadstring(`
${cut(film,'local V={} local function vec','local any any=')}
CM.ToOrientation=function(c) return 0,math.atan2(c.ZVector.X,c.ZVector.Z),0 end
local Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,n) return k.."."..n end}) end})
local Random={new=function(n) local r=math.floor(n)*7919%2147483646+1 local function f() r=r*48271%2147483647 return r/2147483647 end
 return {NextNumber=function(_,a,b) return if a then a+f()*(b-a) else f() end,NextInteger=function(_,a,b) return a+math.floor(f()*(b-a+1)) end} end}
local I={} local Instance
I.__index=function(o,k) if k=="Shape" then return "PartType.Block" elseif k=="Position" then return rawget(o,"CFrame").Position end return I[k] or I.FindFirstChild(o,k) end
I.__newindex=function(o,k,v)
 if k=="Parent" then local was=rawget(o,"up") if was then was.kids[o]=nil end rawset(o,"up",v) if v then v.n+=1 v.kids[o]=v.n end else rawset(o,k,v) end end
function I:GetChildren() local l={} for c in self.kids do table.insert(l,c) end table.sort(l,function(a,b) return self.kids[a]<self.kids[b] end) return l end
function I:GetDescendants() local l={} for _,c in self:GetChildren() do table.insert(l,c) for _,d in c:GetDescendants() do table.insert(l,d) end end return l end
function I:IsA(c) return self.ClassName==c or c=="BasePart" and self.ClassName=="Part" end
function I:FindFirstChild(n) for c in rawget(self,"kids") do if rawget(c,"Name")==n then return c end end return nil end
function I:FindFirstChildOfClass(n) for c in self.kids do if c.ClassName==n then return c end end return nil end
function I:SetAttribute(k,v) self.at[k]=v end function I:GetAttribute(k) return self.at[k] end
function I:Destroy() self.Parent=nil end
function I:Clone() local c=Instance.new(self.ClassName) for k,v in self do if k~="up" and k~="kids" and k~="at" and k~="n" then rawset(c,k,v) end end for k,v in self.at do c.at[k]=v end for _,d in self:GetChildren() do d:Clone().Parent=c end return c end
function I:GetPivot() return rawget(self,"WorldPivot") or CFrame.identity end
function I:PivotTo(at) local by=at*self:GetPivot():Inverse() for _,p in self:GetDescendants() do if p:IsA("BasePart") then p.CFrame=by*p.CFrame end end self.WorldPivot=at end
function I:ScaleTo(k) for _,p in self:GetDescendants() do if p:IsA("BasePart") then p.Size*=k p.CFrame=p.CFrame.Rotation+p.CFrame.Position*k end end self.scaled=k end
function I:GetScale() return rawget(self,"scaled") or 1 end
function I:GetBoundingBox() local a,b=vec(1e9,1e9,1e9),vec(-1e9,-1e9,-1e9) for _,p in self:GetDescendants() do if p:IsA("BasePart") then a,b=a:Min(p.Position-p.Size/2),b:Max(p.Position+p.Size/2) end end return CFrame.new((a+b)/2),b-a end
Instance={new=function(c) return setmetatable({ClassName=c,kids={},at={},n=0},I) end}
local template=Instance.new("Model") for _,n in {"Terrain","Locations"} do local f=Instance.new("Folder") f.Name=n f.Parent=template end
for k,list in {{${terrain}},{${locations}}} do for _,q in list do
 local home=template[k==1 and "Terrain" or "Locations"]
 if k==2 then local m=home:FindFirstChild(q[1]) if not m then m=Instance.new("Model") m.Name=q[1] m.Parent=home end home=m end
 local p=Instance.new("Part") p.Name,p.CFrame,p.Size=q[2],q[3],q[4] p.Color=Color3.fromRGB(q[5]//65536,q[5]//256%256,q[5]%256) if q[6]==0 then p.Shape="PartType.Ball" end p.Parent=home
end end
local clock=0 local os={clock=function() return clock end}
local camera={CFrame=CFrame.new()} local moves=0
local workspace={CurrentCamera=camera,BulkMoveTo=function(_,ps,cs) for i,p in ps do p.CFrame=cs[i] end moves+=#ps end}
local ReplicatedStorage={Shared={Models={Maps={WorldMap=template}},ClumpGenerator="Generator"}} local game={GetService=function() return ReplicatedStorage end}
local modules={} local script={Parent={Background="Background",WorldMapView="WorldMapView",MegaBackground="MegaBackground",HiveCity="HiveCity"}} local function require(n) return modules[n] end
modules.Generator=(function()
${read('plugins/ClumpTool/Generator.luau').split('for seed = 1, 3 do -- self-check')[0]}
return Generator end)()
modules.WorldMapView=(function() local WorldMapView,WorldMap={},{list={${kinds}}}
${cut(read('src/client/WorldMapView.luau'),'local CITY_SIZE','-- The 3D map with a clickable')}
return WorldMapView end)()
modules.Background=(function()
${source}
end)()
modules.HiveCity=(function()
${read('src/client/HiveCity.luau')}
end)()
modules.MegaBackground=(function()
${fs.existsSync(new URL('../'+mega,import.meta.url))?read(mega):''}
end)()
local Background,MegaBackground,HiveCity=modules.Background,modules.MegaBackground,modules.HiveCity
local function size(p) local mesh=p:FindFirstChildOfClass("SpecialMesh") return if mesh then p.Size*mesh.Scale else p.Size end
local function kind(p) local mesh=p:FindFirstChildOfClass("SpecialMesh") return if mesh then mesh.MeshType else p.Shape end
local function dump(m) for _,p in m:GetDescendants() do if p.ClassName=="Part" then local c,s=p.CFrame,size(p)
 print(string.format('{"k":"%s","p":[%g,%g,%g],"x":[%g,%g,%g],"y":[%g,%g,%g],"z":[%g,%g,%g],"s":[%g,%g,%g],"c":[%g,%g,%g],"t":%g,"n":"%s"}',tostring(kind(p)),c.X,c.Y,c.Z,c.XVector.X,c.XVector.Y,c.XVector.Z,c.YVector.X,c.YVector.Y,c.YVector.Z,c.ZVector.X,c.ZVector.Y,c.ZVector.Z,s.X,s.Y,s.Z,p.Color.R,p.Color.G,p.Color.B,rawget(p,"Transparency") or 0,rawget(p,"Material")=="Material.Neon" and "neon" or rawget(p,"MaterialVariant") or "")) end end end
${body}`,'background',true)()
}
