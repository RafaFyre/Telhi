// One RemoteEvent to a name, however many server scripts ask for it: node tools/test-remote.mjs
import {LuauState} from 'luau-web'
import fs from 'node:fs'
const state=await LuauState.createAsync()
state.loadstring(`
local made={}
local storage={FindFirstChild=function(_,n) for _,r in made do if r.Name==n then return r end end return nil end}
local game={GetService=function() return storage end}
local Instance={new=function() local r={} table.insert(made,r) return r end}
local remote=(function() ${fs.readFileSync(new URL('../src/server/Remote.luau',import.meta.url),'utf8')}
end)()
local a=remote("JoinResult")
assert(a.Parent==storage and remote("JoinResult")==a,"Cities and Session share JoinResult")
assert(remote("JoinCity")~=a and #made==2,"other names get their own")
`,'Remote',true)()
console.log('Passed: one remote to a name')
