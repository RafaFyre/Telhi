// npm install --no-save luau-web@1.5.1 && node tools/test-render.mjs
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
const { LuauState } = await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state = await LuauState.createAsync();
const read = path => readFileSync(new URL("../" + path, import.meta.url), "utf8").replaceAll("\r", "");
function section(src, start, stop) {
    const a = src.indexOf(start), b = src.indexOf(stop, a);
    if (a < 0 || b < 0) throw Error("Missing section " + start);
    return src.slice(a, b);
}
const view = read("src/client/BugView.luau");
const anim = read("src/client/BugAnim.client.luau");
const test = `
local function keyed(chains,head)
    local gait,a=true,{chains=chains}
    local m={FindFirstChild=function() return head end}
    ${section(anim,"local foot = nil","-- The knees and elbows")}
        return true
    end
    return false
end
local part={Name="Foot",IsA=function(_,kind) return kind=="BasePart" end}
local leg={kind="leg",lower=true,extras={{part=part}}}
local missing={kind="leg",lower=true,extras={}}
assert(keyed({leg,leg},part))
assert(not keyed({missing},part) and not keyed({leg,missing},part))
assert(not keyed({},part) and not keyed({leg},{IsA=function() return false end}))
assert(keyed({leg},nil)) -- the Stickbug has no Head

do -- hero select's faces: those scrolled out of sight aren't posed, the rest every other frame
 local posed,time={},{}
 local function frame(anims,dt)
  for m,a in anims do
${section(anim,"\t\tlocal dt = dt\n\t\tif a.list then","\t\t-- (A hero's Body is placed here")}
   posed[m]=(posed[m] or 0)+1
   time[m]=(time[m] or 0)+dt
  end
 end
 local list={AbsolutePosition={Y=100},AbsoluteSize={Y=300}}
 local function face(y) return {Parent={AbsolutePosition={Y=y},AbsoluteSize={Y=90}},GetAttribute=function() return true end} end
 local seen,edge,above,below=face(150),face(20),face(10),face(400)
 local anims={[seen]={list=list},[edge]={list=list},[above]={list=list},[below]={list=list}}
 for i=1,60 do frame(anims,1/60) end
 assert(posed[seen]==30 and posed[edge]==30 and math.abs(time[seen]-1)<0.001)
 assert(not posed[above] and not posed[below])
 for i=1,30 do frame(anims,1/30) end
 assert(posed[seen]==60) -- a slow device poses them each frame
end
local workspace = {CurrentCamera={CFrame={Position={X=0,Y=0,Z=0}}}}
local BugView = {blocks={},regiments={}}
local STALE_BLOCK, MESH_NEAR, meshCap = 35,330,0
local RIGS, FLIPS, detailScale, focalPixels = 30,800,1,800
local NEW_ROWS, newRows = 40, 0
local F={files=10,spacing=5}
${section(view,"local distantIds, farSlot","local function dropBlock")}
local liveBySlot = {}
local function blockXZ(b,now) return b.x+b.vx*(now-b.at),b.z+b.vz*(now-b.at) end
local function placeOf(b,slot,now)
    if b.s==0 then return blockXZ(b,now) end
    return b.x,0
end
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
local Surfaces={ground=function() return 0 end}
local allInView={PointToObjectSpace=function() return {X=0,Y=0,Z=-10} end}
local camCF=allInView -- till the frustum checks
local function meshFrame(b)
    return {Position=b.point},{Magnitude=40}
end
local regimentFrame = meshFrame
-- This harness counts draws without creating Roblox row parts.
local function trackRows() end
local seen, draws = {},0
local function drawRows(b)
    assert(BugView.blocks[b.id]==b or BugView.regiments[b.id]==b)
    seen[b.id]=true
    draws+=1
end
local os = {clock=function() return 0 end}
${section(view,"local closeIds","-- Whether p is on screen")}
${section(view,"local meshAt, farAt","-- Heartbeat, so")}
for id=1,15000 do
    BugView.blocks[id]={id=id,x=500,z=0,vx=0,vz=0,alive=20,synth={},at=0,s=0,members=false,rows={},flags={}}
    setFar(id,true)
    locate(id,BugView.blocks[id])
end
BugView.regiments[15001]={id=15001,count=10,kind=1,at=0}
for frame=1,19 do
    layoutBlocks(frame)
    draws=0
    local id = distantIds[frame]
    BugView.blocks[id]=table.clone(BugView.blocks[id])
    updateMeshes(frame)
    assert(draws<=800)
end
for id=1,15001 do assert(seen[id],tostring(id)) end
BugView.blocks[1].x=120
BugView.blocks[2].x=10
meshCap=20
-- Use occupied live slots to avoid constructing synthetic art.
liveBySlot[2]=table.create(20,true)
layoutBlocks(20)
assert(BugView.blocks[2].members and not BugView.blocks[1].members)
assert(#closeIds==1 and #distantIds==14998)
-- Simulate a slow device and check that the cursor resumes after a budget break.
local clock=0
os.clock=function() clock+=0.005 return clock end
draws=0
updateMeshes(20)
assert(draws==9 and cursor==9) -- one close block plus eight distant ones
local removed=pendingBlocks[9]
BugView.blocks[removed]=nil
draws=0
updateMeshes(20.01)
assert(draws==7 and cursor==17)
meshCap=40
liveBySlot[1]=table.create(20,true)
layoutBlocks(21)
assert(#closeIds==0 and BugView.blocks[1].members and BugView.blocks[2].members)
-- At overview scale only the nearest formation gets individual cards.
RIGS,FLIPS,focalPixels=0,20,80
layoutBlocks(21.1)
assert(#closeIds==1 and closeIds[1]==1 and BugView.blocks[2].members)
RIGS,FLIPS,focalPixels=30,800,800
layoutBlocks(21.2)
assert(#closeIds==0 and BugView.blocks[1].members)
workspace.CurrentCamera.CFrame.Position.Y=600
RIGS,FLIPS=0,20
layoutBlocks(21.3)
assert(#closeIds==1 and closeIds[1]==1 and BugView.blocks[2].members)
workspace.CurrentCamera.CFrame.Position.Y=0
RIGS,FLIPS=30,800
layoutBlocks(21.4)
camCF={PointToObjectSpace=function(_,p) return p end}
farTanX,farTanY=1,1
local sample={at=22,id=30001,alive=20,members=false,rows={},flags={},point={X=0,Y=0,Z=500}}
BugView.blocks[sample.id]=sample
draws=0
drawBlock(sample.id,22,false)
assert(draws==0)
sample.point={X=0,Y=0,Z=-500}
drawBlock(sample.id,22,false)
assert(draws==1)
sample.point.X=900
drawBlock(sample.id,22,false)
assert(draws==1)
-- A block near the camera but behind it takes no individual models.
camCF={PointToObjectSpace=function() return {X=0,Y=0,Z=500} end}
layoutBlocks(22)
assert(#closeIds==0 and not BugView.blocks[1].members and not BugView.blocks[2].members and farSlot[1] and farSlot[2])
camCF=allInView
layoutBlocks(22)
assert(BugView.blocks[1].members and BugView.blocks[2].members)
-- Six armies of 5,000 ranks. Check the spatial shortlist against an exhaustive layout.
table.clear(BugView.blocks)
table.clear(regions)
table.clear(regionOf)
table.clear(farSlot)
table.clear(distantIds)
table.clear(previousClose)
meshCap=0
for id=1,30000 do
    local b={id=id,x=((id-1)%300-150)*50,z=((id-1)//300-50)*50,
        vx=id%21,vz=0,at=0,s=0,members=false,alive=100,synth={},rows={},flags={}}
    BugView.blocks[id]=b
    setFar(id,true)
    locate(id,b)
end
for step,x in {0,6100,-6200,300,7500} do
    local now=step*6
    workspace.CurrentCamera.CFrame.Position.X=x
    layoutBlocks(now)
    local gaze=BugView.gazeBlocks(workspace.CurrentCamera.CFrame.Position,200,now)
    local visited=0
    for _ in checkIds do visited+=1 end
    assert(visited<5000)
    print("Layout checks",visited,"of 30000")
    for id,b in BugView.blocks do
        local px,pz=blockXZ(b,now)
        local near=(px-x)^2+pz^2<MESH_NEAR^2
        if (px-x)^2+pz^2<200^2 then assert(gaze[id]) end
        assert((distances[id]~=nil)==near)
        assert((farSlot[id]==nil)==near)
        if not near then assert(distantIds[farSlot[id]]==id) end
    end
    assert(#closeIds+#distantIds==30000)
    local b=BugView.blocks[1]
    b.x,b.z,b.at=x,0,now
    locate(1,b)
end
locate(1,nil)
setFar(1,false)
assert(not regionOf[1] and not farSlot[1])
return "Passed gait, sweep, budget, removal, replacement, regiment, frustum and nearest-member tests"
`;
try {
    state.loadstring(view,"BugView",true);
    state.loadstring(anim,"BugAnim",true);
    console.log(...await state.loadstring("local dropRows=function() end\nlocal BugNet={bears={},leads={}}\n"+test,"render",true)());
} finally {
    state.destroy();
}
