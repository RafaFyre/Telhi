// Player ranks on screen: the real Rank.luau and Promotion.client.luau on a stand-in for Roblox's GUI.
// node tools/test-ranks.mjs
import {LuauState} from 'luau-web'
import fs from 'node:fs'
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r\n','\n')
const state=await LuauState.createAsync()
try{
state.loadstring(read('client/Menu.client'),'Menu',true) // compiles
state.loadstring(read('client/MenuRig'),'MenuRig',true)
const [ok]=await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local UDim2={new=function(...) return {...} end,fromScale=function(x,y) return {x,y} end}
local Vector2,Color3,Enum,TweenInfo=any,{fromRGB=function(r,g,b) return {r,g,b} end},any,any
local Instance={}
function Instance.new(class)
 local p={kids={},ClassName=class}
 local self={}
 function p.FindFirstChild(_,n) return Instance.new("UIStroke") end
 function p.Destroy() table.remove(p.Parent.kids,table.find(p.Parent.kids,self)) end
 return setmetatable(self,{__index=p,__newindex=function(_,k,v) p[k]=v if k=="Parent" and v.kids then table.insert(v.kids,self) end end})
end
local changed,bxp={},nil
local gui=Instance.new("PlayerGui")
local player={WaitForChild=function() return gui end,GetAttribute=function() return bxp end,
 GetAttributeChangedSignal=function() return {Connect=function(_,f) table.insert(changed,f) end} end}
local function earn(n) bxp=n for _,f in changed do f() end end
local later={} local task={delay=function(_,f) table.insert(later,f) end}
local plays=0
local services={Players={LocalPlayer=player},ReplicatedStorage={Shared={Progression="Progression"}},GuiService={ReducedMotionEnabled=false},
 SoundService={PlayLocalSound=function() plays+=1 end},TweenService=any,HttpService=any}
local game={GetService=function(_,n) return services[n] end}
local mods={WeaponUpgrades={apply=function() end}}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local function require(n) return assert(mods[n],n) end
mods.Progression=(function() ${read('shared/Progression')}
end)()
local function make(class) return function(parent,a,b,c) local i=Instance.new(class) if class=="text" then i.Text=a i.Size=b else i.Size=a end i.Parent=parent return i end end
mods.Ui={plate=make("plate"),text=make("text")}
mods.Rank=(function() ${read('client/Rank')}
end)()
local panel=Instance.new("Frame") mods.Rank.fill(panel)
;(function() ${read('client/Promotion.client')}
end)()
local cards=gui.kids[1].kids
local board=panel.kids[1]
local name,track,progress=board.kids[1],board.kids[2],board.kids[3]
earn(120)
assert(#cards==0,"loading a save isn't a promotion")
assert(name.Text=="2   RECRUIT II",name.Text)
assert(progress.Text=="70 / 100 Prestige to rank 3" and math.abs(track.kids[1].Size[1]-.7)<1e-9,progress.Text)
earn(149) assert(#cards==0,"not yet")
earn(150) assert(#cards==1 and plays==1 and cards[1].kids[3].Text=="RECRUIT III","promoted")
earn(151) assert(#cards==1 and plays==1,"once")
local P=mods.Progression
earn(P.rankAt(8)) assert(#cards==1 and cards[1].kids[3].Text=="PRIVATE III","several ranks at once show the last, in place of the card before")
later[1]() assert(#cards==1,"the old card's timer leaves the new one") later[2]() assert(#cards==0,"then it goes")
earn(P.rankAt(50)+999) assert(progress.Text=="Top rank" and track.kids[1].Size[1]==1 and name.Text=="50   GENERAL V","the top")
for rank=1,50 do
 local _,i,grade=P.title(rank) local f=Instance.new("Frame") local badge=mods.Rank.insignia(f,{},{},rank)
 assert(if i<=5 then #badge.kids==grade*2 else select(2,string.gsub(badge.kids[1].Text,"★",""))==grade,"a mark per grade")
end
return true
`,'Ranks test',true)()
if(!ok)throw Error('failed')
console.log('Rank tests passed: 50 ranks and insignia, progress to the next, one card per promotion, none on loading')
}finally{state.destroy()}
