// The ants' armor (set 1, and set 3 on the Ant Major): Gear.luau's own dress() puts each piece on the part that carries it, on every ant model, and swaps his feet for the boots.
// npm install --no-save luau-web@1.5.1 && node tools/test-clothes.mjs ["another folder with Ant Clothes.rbxmx and Ant Armor 3.rbxmx"]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const at=f=>new URL('../src/shared/'+f,import.meta.url),read=f=>fs.readFileSync(f,'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
// An .rbxmx as nested Luau tables: name, whether it's a part, where, its kids
function tree(xml){
	const top={kids:[]},stack=[top]
	for(const t of xml.matchAll(/<Item class="(\w+)"[^>]*>|<\/Item>|<string name="Name">([^<]*)<|<CoordinateFrame name="CFrame">\s*<X>([^<]+)<\/X>\s*<Y>([^<]+)<\/Y>\s*<Z>([^<]+)</g)){
		const it=stack.at(-1)
		if(t[1]){const k={part:/Part$/.test(t[1]),kids:[]};it.kids.push(k);stack.push(k)}
		else if(t[0]==='</Item>')stack.pop()
		else if(t[2]!==undefined)it.name??=t[2]
		else it.at??=[t[3],t[4],t[5]]
	}
	return top.kids[0]
}
const lua=t=>`node(${JSON.stringify(t.name)},${t.part},v(${t.at??'0,0,0'}),{${t.kids.map(lua)}})`
const ANTS={'Ant':['Ant Clothes',14],'Ant Banner Bearer':['Ant Clothes',14],'Ant Major':['Ant Armor 3',12]} // who wears which suit, and in how many pieces, boots aside
const suits=['Ant Clothes','Ant Armor 3'].map(n=>`["${n}"]=${lua(tree(read(process.argv[2]?`${process.argv[2]}/${n}.rbxmx`:at(`Models/Bugs/${n}.rbxmx`))))}`)
const gear=read(at('Gear.luau')),state=await LuauState.createAsync()
for(const f of ['Gear','Units','Heroes'])state.loadstring(read(at(f+'.luau')),f,true) // compiles
console.log(await state.loadstring(`
local V V={__sub=function(a,b) return setmetatable({x=a.x-b.x,y=a.y-b.y,z=a.z-b.z},V) end,__index=function(s,k) return k=="Magnitude" and math.sqrt(s.x^2+s.y^2+s.z^2) or nil end}
local function v(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
local N={} N.__index=function(s,k) if k=="Parent" then return rawget(s,"up") end if N[k] then return N[k] end for _,c in rawget(s,"kids") do if c.Name==k then return c end end return nil end
N.__newindex=function(s,k,p) if k=="Parent" then rawset(s,"up",p) table.insert(p.kids,s) else rawset(s,k,p) end end
local function node(name,part,at,kids) local n=setmetatable({Name=name,part=part,Position=at,kids=kids},N) for _,c in kids do rawset(c,"up",n) end return n end
function N:IsA() return self.part end
function N:GetChildren() return table.clone(self.kids) end
function N:GetDescendants() local out={} local function go(n) for _,c in n.kids do table.insert(out,c) go(c) end end go(self) return out end
function N:FindFirstChild(k) for _,c in self.kids do if c.Name==k then return c end end return nil end
function N:Clone() return node(self.Name,self.part,self.Position,{}) end
function N:Destroy() table.remove(self.up.kids,table.find(self.up.kids,self)) end
local suits={${suits}}
local script={Parent={Models={Bugs=suits}}}
local function wear(p,parent) p.Parent=parent end
${cut(gear,'local function dress(','-- Gives a model its unit')}
local total=0
for name,of in {${Object.entries(ANTS).map(([n,[suit,worn]])=>`[${JSON.stringify(n)}]={suit="${suit}",worn=${worn},build=function() return ${lua(tree(read(at(`Models/Bugs/${n}.rbxmx`))))} end}`)}} do
 for _,hat in {false,true} do
  local m=of.build() m.Name=name
  local pieces=#suits[of.suit]:FindFirstChild(name).kids
  local function count(k) local n=0 for _,p in m:GetDescendants() do if p.Name==k then n+=1 end end return n end
  assert(count("Foot")==4)
  dress(m,of.suit,hat)
  total+=pieces
  if pieces==of.worn+2 then
   assert(count("Armor")==(if hat then of.worn-1 else of.worn) and count("Foot")==2, name..": every piece once, boots for feet")
   local bare=0
   for _,p in m:GetDescendants() do
    if p.IsA(p) and table.find({"Body","Head","Leg","Shin","Arm","Forearm","WeaponArm","WeaponForearm","FlagArm","FlagForearm"},p.Name) then
     local n=0 for _,c in p.kids do if c.Name=="Armor" then n+=1 end end
     local small=name=="Ant Major" and p.Name=="Forearm" and n==0 -- his small arms' are bare
     bare+=if small then 1 else 0
     assert(small or n==(if hat and p.Name=="Head" then 0 else 1), name..": one piece on each "..p.Name)
    elseif p.Name=="Foot" then assert(p.up.Name~="Shin") end
   end
   assert(bare==(if name=="Ant Major" then 2 else 0))
  end
 end
end
return "Passed: "..(if total>0 then "every ant is dressed, "..total/2 .." pieces" else "nothing to wear yet: no piece is uploaded, and the ants stay as they were")
`)())
