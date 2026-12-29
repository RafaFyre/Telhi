import fs from 'node:fs'
import {execFileSync} from 'node:child_process'
const dir = '.studio-load'
const project = JSON.parse(fs.readFileSync('default.project.json', 'utf8'))
for (const side of ['server', 'client']) {
  fs.cpSync('src/'+side, dir+'/'+side, {recursive:true})
}
function patch(file, edits) {
  let source = fs.readFileSync(dir+'/'+file,'utf8')
  for (const [marker, replacement] of edits) {
    if (source.split(marker).length !== 2) throw Error('Check marker '+marker)
    source = source.replace(marker, replacement)
  }
  fs.writeFileSync(dir+'/'+file, source)
}
const close = process.argv.includes('--close')
const battle = close || process.argv.includes('--battle')
if (battle || process.argv.includes('--contact')) patch('server/Stress.luau',[['local SWARM_GAP = 300','local SWARM_GAP = 6']])
if (battle) {
  patch('server/Stress.luau',[
    ['local rng = Random.new()', 'local rng = Random.new(12345)'],
    ['side(Config.AllyFaction, allies,', 'ReplicatedStorage:SetAttribute("ProfileFront", Bugs.stash.pos + Vector3.new(0,0,-63))\n\tside(Config.AllyFaction, allies,']
  ])
  // Keep both fronts in block combat throughout the camera test.
  patch('server/Blocks.luau',[['now - wing.farSince >= B.regimentAfter','now - wing.farSince >= 120']])
}
if (close) {
  patch('server/Stress.luau',[['Vector3.new(0,0,-63))', 'Vector3.new(268,0,-63))\n\tReplicatedStorage:SetAttribute("ProfileClose", true)']])
  // A camera isn't a hero. Supply a distance reference only in the detail grid.
  patch('server/Blocks.luau',[['local heroes = Field.heroes(true)',`local heroes = Field.heroes(true)
    local eye=ReplicatedStorage:GetAttribute("ProfileFront")
    if eye and ReplicatedStorage:GetAttribute("StressTest") then
      table.insert(heroes,{x=eye.X,z=eye.Z,i=#heroes+1})
    end`]])
  patch('client/BugAnim.client.luau',[
    ['local p0 = now -- PROF','local p0 = now -- PROF\n local posed,visible=0,0'],
    ['local base = if a.root then a.root.CFrame * a.bodyRest',`if staged then
        posed+=1
        local _,inside=cam:WorldToViewportPoint(position)
        if inside then visible+=1 end
      end
      local base = if a.root then a.root.CFrame * a.bodyRest`],
    ['Web.step(os.clock())',`Web.step(os.clock())
      BugView.profilePosed,BugView.profileVisible,BugView.profileParts=posed,visible,#parts
      local submitted=os.clock()`],
    ['if _G.cprofAdd then _G.cprofAdd("BugAnim",', 'if _G.cprofAdd then _G.cprofAdd("AnimSubmit",os.clock()-submitted) end\n if _G.cprofAdd then _G.cprofAdd("BugAnim",']
  ])
}
const server = project.tree.ServerScriptService
const client = project.tree.StarterPlayer.StarterPlayerScripts
server.Server.$path = dir+'/server'
client.Client.$path = dir+'/client'
server.Load = {$path:'tests/studio/Load.server.luau'}
if (process.env.TELHI_NAV_BASELINE) {
  server.OldNav = {$path:process.env.TELHI_NAV_BASELINE}
  server.Routes = {$path:'tests/studio/Routes.server.luau'}
}
client.Load = {$path:'tests/studio/Load.client.luau'}
fs.writeFileSync('TelhiLocalLoad.project.json',JSON.stringify(project,null,2))
execFileSync('rojo',['build','TelhiLocalLoad.project.json','-o',process.env.TELHI_STUDIO_OUTPUT || 'TelhiStudioLoad2.rbxl'],{stdio:'inherit'})
