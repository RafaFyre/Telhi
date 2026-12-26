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
const timed = (name, call) => [call, 'do local started = os.clock()\n'+call+'\nif _G.cprofAdd then _G.cprofAdd("'+name+'",os.clock()-started) end end']
patch('client/BugView.luau', [
  timed('layout','\t\tlayoutBlocks(now)'),
  timed('tiers','\t\tsortTiers()'),
  timed('bulk','workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)'),
  timed('meshes','\tupdateMeshes(now)')
])
if (process.argv.includes('--contact')) patch('server/Stress.luau',[['local SWARM_GAP = 300','local SWARM_GAP = 6']])
const server = project.tree.ServerScriptService
const client = project.tree.StarterPlayer.StarterPlayerScripts
server.Server.$path = dir+'/server'
client.Client.$path = dir+'/client'
server.Load = {$path:'tests/studio/Load.server.luau'}
client.Load = {$path:'tests/studio/Load.client.luau'}
fs.writeFileSync('TelhiLocalLoad.project.json',JSON.stringify(project,null,2))
execFileSync('rojo',['build','TelhiLocalLoad.project.json','-o',process.env.TELHI_STUDIO_OUTPUT || 'TelhiStudioLoad2.rbxl'],{stdio:'inherit'})
