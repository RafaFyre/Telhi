// A heavy bombardment as HiveBattle draws it: what's in sight is where and as big as the clock says, burnt-out fire isn't touched again,
// and nothing is left behind. Counts what is set on parts a frame. node tools/test-hive-shots.mjs [old src folder: only prints its counts]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const old=process.argv[2],film=fs.readFileSync(new URL('film-hero.mjs',import.meta.url),'utf8').replaceAll('\r',''),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const read=f=>fs.readFileSync(old?old+'/'+f:new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
try{ await state.loadstring(`
local CHECK=${!old}
local Vector3,CFrame,Vector2,Color3
${stand}
Color3={fromRGB=function() return 0 end}
local sets,bulk,parts=0,0,{}
local Instance={new=function(what) local at={} local p=setmetatable({},{__index=function(_,k) return if k=="Destroy" then function() parts[at]=nil end elseif k=="Shape" then {Name=at.Shape} else at[k] end,
 __newindex=function(_,k,v) if k=="Shape" then at.Shape=v return end at[k]=v if k=="CFrame" or k=="Size" or k=="Transparency" then sets+=1 end end}) parts[at]=what=="Part" and p or nil return p end}
local Enum={PartType={Block="Block",Ball="Ball"},SurfaceType={},Material={},BulkMoveMode={}}
local workspace={CurrentCamera={CFrame=CFrame.new(0,0,0)},GetServerTimeNow=function() return 0 end,BulkMoveTo=function(_,ps,cfs) bulk+=#ps for i,p in ps do local n=sets p.CFrame=cfs[i] sets=n end end} -- (looking along -z)
local game={GetService=function() return {Shared={HiveGuns="HiveGuns"},WaitForChild=function() return {OnClientEvent={Connect=function() end}} end} end}
local script={Parent={HivelinerModel="HivelinerModel",Soundscape="Soundscape"}}
local function require(k) if k=="HiveGuns" then return (function(script) ${read('shared/HiveGuns.luau')} end)(script) end return {play=function() end} end
local H=(function() ${read('client/HiveBattle.luau')}
end)()
local seed=3 local function r(a,b) seed=seed*48271%2147483647 return a+(b-a)*seed/2147483647 end
local eye,fallen,frames,most=Vector3.new(0,0,0),{},0,0 sets=0
for n=1,60*20 do local now=n/60
 for _=1,if n%60<42 then 1 else 0 do -- 42 shells a second, from five big forts, all round the camera
  local from,to=Vector3.new(r(-5000,5000),60,r(-5000,5000)),Vector3.new(r(-5000,5000),0,r(-5000,5000)) local size=r(45,150)
  H.blast(from,30,now,eye,"cannon") H.shell(from,to,now,now+3,size,.4) fallen[#fallen+1]={at=to,size=size,t=now+3}
 end
 H.step(now,eye,{}) frames+=1
 local live=0 for at in parts do if at.Transparency<1 then live+=1 end end most=math.max(most,live)
 if CHECK and n%7==0 then for _,b in fallen do local t=now-b.t if t>.55 and t<1.55 and b.at.Z<-200 then -- its smoke, in front
  local k=t/1.6 local want=b.size*(.3+.6*math.sqrt(k)) local got=nil
  for at in parts do if at.Transparency<1 and math.abs(at.CFrame.X-b.at.X)<1e-6 and math.abs(at.CFrame.Z-b.at.Z)<1e-6 then got=got or at assert(got==at,"its fire is still there") end end
  assert(got and math.abs(got.Size.X-want)<b.size*.02 and math.abs(got.CFrame.Y-40*k)<1,"a blast in sight isn't what the clock says") end end end
end
print(string.format("%s: at most %d shells, fires and smokes at once; %.0f properties set a frame, %.0f parts moved together",CHECK and "new" or "old",most,sets/frames,bulk/frames))
H.clear() local left=0 for _ in parts do left+=1 end print(left.." parts left after the battle") if CHECK then assert(left==0) end
`,'shots',true)() }finally{ state.destroy() }
