// Run the production transition queue with a deterministic clock and mock visuals.
import {readFileSync} from "node:fs";
import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
const {LuauState} = await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state = await LuauState.createAsync();
const src = readFileSync(new URL("../src/client/BugView.luau",import.meta.url),"utf8");
const queue = src.slice(src.indexOf("local transitions ="),src.indexOf("local function sortTiers("));
try {
    const [result] = await state.loadstring(`
local ticks=0
local os={clock=function() ticks+=1 return ticks*.002 end}
local looks={{}}
local a,b,c={id=1,kind=1},{id=2,kind=1},{id=3,kind=1}
local BugView={bugs={a,b,c}}
local function dropDot(v) v.dot=nil end
local function dropRig(v) v.model=nil end
local function dropFlip(v) v.flip=nil end
local function takeDot(v) v.dot=true end
local function makeRig(v) v.model=true end
local function takeFlip(v) v.flip=true end
${queue}
setTier(a,"rig")
setTier(b,"rig")
setTier(c,"flip")
transitions.drain()
assert(a.model and not b.model and not c.flip)
setTier(b,"dot")
BugView.bugs[3]={id=3,kind=1}
setTier(a,"hidden")
transitions.drain()
assert(b.dot and not b.model and a.model)
transitions.drain()
assert(not a.model and not c.flip and not BugView.bugs[3].flip)
transitions.drain()
assert(transitions.last==0)
os.clock=function() return 0 end
for id=4,53 do
    local v={id=id,kind=1}
    BugView.bugs[id]=v
    setTier(v,"flip")
end
transitions.drain()
assert(BugView.bugs[27].flip and not BugView.bugs[28].flip)
transitions.drain()
assert(BugView.bugs[51].flip and not BugView.bugs[52].flip)
transitions.drain()
assert(BugView.bugs[53].flip and transitions.last==0)
return "tier budget, retargeting, removal and ID reuse passed"
`,"tiers",true)();
    console.log(result);
} finally {
    state.destroy();
}
