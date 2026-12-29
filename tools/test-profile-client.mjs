import test from 'node:test'
import assert from 'node:assert/strict'
import {profile} from './profile-client.mjs'
const frame=t=>`2026-12-29T06:13:04.347Z,${t},0,Info [FLog::CreatorOutput] CPROF fps 14 worst 159ms mem 43MB | frame p95 83.49ms p99 159.12ms`
const event=(t,n,action)=>`2026-12-29T06:13:04.025Z,${t},0,Info [FLog::RenderSchedulerState] ${action} throttle render state (count ${n})`
test('flags partial and nested throttling even after render resumes',()=>{
 const rows=profile([frame(47),frame(52),event(52.788,1,'Pushing'),event(54,2,'Pushing'),frame(57),event(60,1,'Popping'),frame(67.259933),event(72.025993,0,'Popping'),frame(72.347542),frame(77.35)].join('\r\n'))
 assert.deepEqual(rows.map(r=>r.throttleMs),[null,0,4212,10260,4766,0])
 assert.equal(rows[4].status,'throttled')
 assert.equal(rows[4].p95,83.49)
 assert.equal(rows[5].status,'unthrottled')
})
