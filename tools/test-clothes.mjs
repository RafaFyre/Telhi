// The armor of the ants (set 1, and set 3 on the Ant Major), the bees, the Beetle and the Flea (sets 1 to 3): Gear.luau's own dress() puts each piece on the part that carries it, on every model, and swaps the feet for the boots.
// npm install --no-save luau-web@1.5.1 && node tools/test-clothes.mjs ["another folder with some of the suits' .rbxmx"]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const at=f=>new URL('../src/shared/'+f,import.meta.url),read=f=>fs.readFileSync(f,'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
// An .rbxmx as nested Luau tables: name, whether it's a part, where (a Joint in the world, as the rest), its kids
function tree(xml){
	const top={kids:[]},stack=[top]
	for(const t of xml.matchAll(/<Item class="(\w+)"[^>]*>|<\/Item>|<string name="Name">([^<]*)<|<CoordinateFrame name="CFrame">\s*<X>([^<]+)<\/X>\s*<Y>([^<]+)<\/Y>\s*<Z>([^<]+)<\/Z>((?:\s*<R\d\d>[^<]*<\/R\d\d>)*)/g)){
		const it=stack.at(-1)
		if(t[1]){const k={part:/Part$/.test(t[1]),kids:[]};it.kids.push(k);stack.push(k)}
		else if(t[0]==='</Item>')stack.pop()
		else if(t[2]!==undefined)it.name??=t[2]
		else if(!it.at){
			it.at=[t[3],t[4],t[5]];it.r=[...t[6].matchAll(/>([^<]+)</g)].map(m=>+m[1])
			const on=stack.at(-2)
			if(it.name==='Joint')it.at=on.at.map((v,i)=>+v+[0,1,2].reduce((n,k)=>n+on.r[i*3+k]*it.at[k],0))
		}
	}
	return top.kids[0]
}
const lua=t=>`node(${JSON.stringify(t.name)},${t.part},v(${t.at??'0,0,0'}),{${t.kids.map(lua)}})`
// who wears which suit, in how many pieces, boots aside, and its feet and boots
const BUGS=[['Ant','Ant Clothes',14,4,2],['Ant Banner Bearer','Ant Clothes',14,4,2],['Ant Major','Ant Armor 3',12,4,2],['Ant','Ant Armor 3',12,4,2],
	...[1,2,3].flatMap(n=>[['Bee',`Bug Armor ${n}`,14,2,2],['Bee Banner Bearer',`Bug Armor ${n}`,14,2,2],['Beetle',`Bug Armor ${n}`,14,8,4],['Flea',`Bug Armor ${n}`,14,4,2]])]
const other=n=>`${process.argv[2]}/${n}.rbxmx`
const FUR=['Bee Armor 1','Bee Armor 2'] // plates over a bee's own fur: no clothes, no boots
const suits=[...new Set(BUGS.map(b=>b[1]).concat(FUR))].map(n=>`["${n}"]=${lua(tree(read(process.argv[2]&&fs.existsSync(other(n))?other(n):at(`Models/Bugs/${n}.rbxmx`))))}`)
// The team's arm bands: one on a sleeve each side, on every ant, by the name the game colors them by
for(const [who,suit] of BUGS.filter(b=>b[0].startsWith('Ant'))){
	const wears=tree(read(at(`Models/Bugs/${suit}.rbxmx`))).kids.find(k=>k.name===who).kids,on=wears.filter(k=>k.kids.some(b=>b.name==='TeamBand'))
	if(on.length!==2||!on.every(k=>/Arm$/.test(k.name))||on[0].at[0]*on[1].at[0]>=0)throw Error(who+': an arm band on each side')
}
for(const f of ['Heroes.luau','../client/BugView.luau'])if(!read(at(f)).includes('.Name == "TeamBand"'))throw Error(f+' colors the arm bands')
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
local Gear={joint=function(p) local j=p:FindFirstChild("Joint") return if j then j.Position else nil end}
local SHIRT,Enum="shirt",{Material={Fabric="fabric"}}
${cut(gear,'local function dress(','-- Gives a model its unit')}
local total,bare_suits=0,0
for _,of in {${BUGS.map(([n,suit,worn,feet,boots])=>`{name=${JSON.stringify(n)},suit="${suit}",worn=${worn},feet=${feet},boots=${boots},build=function() return ${lua(tree(read(at(`Models/Bugs/${n}.rbxmx`))))} end}`)}} do
 local name=of.name
 for _,hat in {false,true} do
  local m=of.build() m.Name=name
  local pieces=#suits[of.suit]:FindFirstChild(name).kids
  local function count(k) local n=0 for _,p in m:GetDescendants() do if p.Name==k then n+=1 end end return n end
  assert(count("Foot")==of.feet)
  dress(m,if of.suit=="Ant Armor 3" then {of.suit} else {"Ant Clothes",of.suit},hat)
  total+=pieces
  bare_suits+=if pieces==0 then 0.5 else 0
  local fur=count("Mane")+count("Fur")+count("Stripe")
  if string.find(name,"^Bee") and name~="Beetle" then assert(if pieces==0 then fur==25 and m:FindFirstChild("Body").Transparency==nil else fur==0 and m:FindFirstChild("Body").Transparency==1, name..": its fur goes only when it is dressed") end
  if pieces==0 then assert(count("Foot")==of.feet and count("Armor")==0, name..": nothing uploaded, nothing changed") end
  if string.find(name,"^Ant") then assert(count("Abdomen")==0 and (count("Body")==1), name..": his round rear is tucked away") end
  if pieces==of.worn+of.boots then
   assert(count("Armor")==(if hat then of.worn-1 else of.worn) and count("Foot")==of.boots, name..": every piece once, boots for feet")
   local bare=0
   for _,p in m:GetDescendants() do
    if p.IsA(p) and table.find({"Body","Head","Leg","Shin","Arm","Forearm","WeaponArm","WeaponForearm","FlagArm","FlagForearm"},p.Name) then
     local n=0 for _,c in p.kids do if c.Name=="Armor" then n+=1 end end
     local small=of.suit=="Ant Armor 3" and p.Name=="Forearm" and n==0 -- his small arms' are bare
     bare+=if small then 1 else 0
     assert(small or n==(if hat and p.Name=="Head" then 0 else 1), name..": one piece on each "..p.Name)
    elseif p.Name=="Foot" then assert(p.up.Name~="Shin") end
   end
   assert(bare==(if of.suit=="Ant Armor 3" then 2 else 0))
  end
 end
end
for _,of in {${FUR.flatMap(suit=>tree(read(at(`Models/Bugs/${suit}.rbxmx`))).kids.map(k=>`{suit="${suit}",name="${k.name}",build=function() return ${lua(tree(read(at(`Models/Bugs/${k.name}.rbxmx`))))} end}`))}} do
 for _,hat in {false,true} do
  local m=of.build() m.Name=of.name
  local function count(k) local n=0 for _,p in m:GetDescendants() do if p.Name==k then n+=1 end end return n end
  local fur,feet=count("Mane")+count("Fur")+count("Stripe"),count("Foot")
  local pieces=#suits[of.suit]:FindFirstChild(of.name).kids
  dress(m,{of.suit},hat,nil,true)
  local helmet=0 for _,p in suits[of.suit]:FindFirstChild(of.name).kids do if p.Name=="Head" then helmet+=1 end end -- (and its mohawk)
  assert(count("Armor")==pieces-(if hat then helmet else 0),of.name..": every plate of "..of.suit)
  assert(fur>0 and count("Mane")+count("Fur")+count("Stripe")==fur and count("Foot")==feet and m:FindFirstChild("Body").Transparency==nil,of.name..": keeps its fur and feet under "..of.suit)
 end
end
return "Passed: "..(if total>0 then "every bug is dressed, "..total/2 .." pieces, "..bare_suits.." suits waiting for their upload" else "nothing to wear yet: no piece is uploaded, and the ants stay as they were")
`)())
// The armor on a Body swells with it as it breathes (BugAnim), about the Body's middle, and comes back to its own size.
const anim=read(new URL('../src/client/BugAnim.client.luau',import.meta.url))
state.loadstring(anim,'BugAnim',true) // compiles
console.log(await state.loadstring(`
local p,parts,cframes={Size=0},{},{}
local cf=setmetatable({},{__mul=function(_,at) return at end})
local a={worn={{part=p,size=4,rest={Rotation=0,Position=2}}}}
for _,swell in {1.05,1} do
 table.clear(parts) table.clear(cframes)
 ${cut(anim,'for _, w in a.worn do','-- Chest first:')}
 assert(p.Size==4*swell and parts[1]==p and cframes[1]==2*swell)
end
return 'Passed: armor breathes with the body'
`)())
