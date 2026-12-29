import {readFileSync} from 'node:fs'
import {basename} from 'node:path'
import {pathToFileURL} from 'node:url'

// Studio emits absolute throttle counts. Track changes between consecutive
// client reports, including a pop just before a report and nested pushes.
export function profile(log) {
  let previous, cursor, depth=0, blocked=0
  const rows=[]
  for(const line of log.split(/\r?\n/)){
    const [utc,seconds]=line.split(',',2)
    const t=Number(seconds)
    if(!Number.isFinite(t)) continue
    const event=line.match(/RenderSchedulerState\] (?:Pushing|Popping) throttle render state \(count (\d+)\)/)
    const sample=line.match(/CreatorOutput\] CPROF fps (\d+) worst (\d+)ms .*?frame p95 ([\d.]+)ms p99 ([\d.]+)ms/)
    if(line.includes('PSMStartPlaySolo (waypoint #0')){previous=cursor=undefined;blocked=0}
    if(!event&&!sample) continue
    if(cursor!==undefined && depth>0) blocked+=Math.max(0,t-cursor)
    cursor=t
    if(event){depth=Number(event[1]);continue}
    const status=previous===undefined?'first':blocked>0?'throttled':'unthrottled'
    rows.push({utc:utc.slice(11,23),fps:+sample[1],p95:+sample[3],p99:+sample[4],worst:+sample[2],
      throttleMs:previous===undefined?null:Math.round(blocked*1000),status})
    previous=t
    blocked=0
  }
  return rows
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href){
  for(const file of process.argv.slice(2)){
    console.log(basename(file))
    console.table(profile(readFileSync(file,'utf8')))
  }
}
