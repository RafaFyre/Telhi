// Checks the photo scene (tools/photo.mjs) without Studio: Layout.luau's strip and strides, then made-up screens cut back into the bug that was drawn on them.
// npm install --no-save luau-web@1.5.1 && node tools/test-photo.mjs
import assert from 'node:assert'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import {find, matte, collector, frames, save} from './photo.mjs'
const {LuauState} = await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read = f => fs.readFileSync(path.join(import.meta.dirname, 'photo', f), 'utf8').replaceAll('\r', '')

const state = await LuauState.createAsync()
const run = async src => { const r = await state.loadstring(src, 'photo', true)(); return Array.isArray(r) ? r[0] : r }
const luau = `local V={} V.__index=function(s,k) return V[k] end
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.Dot=function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end V.Lerp=function(a,b,k) return vec(a.X+(b.X-a.X)*k,a.Y+(b.Y-a.Y)*k,a.Z+(b.Z-a.Z)*k) end
local Layout=(function() ${read('Layout.luau')} end)()
`
// a stride of 0.7 s, at an uneven 60 frames a second, with a head that nods twice in it and eyes that wander at their own pace
const stride = JSON.parse(await run(luau + `local shots,t={},0 for i=1,200 do t+=1/60+(i%3-1)*.003 local a=t/.7*2*math.pi
 shots[i]={t=t,at={vec(0,0,math.sin(a)),vec(0,0,-math.sin(a)),vec(0,.3*math.sin(2*a),0),vec(.3*math.sin(t*2.3),0,0)}} end
 local p,s=Layout.stride(shots) return "["..s..","..shots[p[1]].t..","..shots[p[2]].t..","..shots[p[3]].t..","..shots[p[4]].t.."]"`))
assert(Math.abs(stride[0] - 0.7) < 0.03, 'the stride is 0.7 s: ' + stride)
for (let i = 1; i < 4; i++) assert(Math.abs(stride[i + 1] - stride[i] - 0.175) < 0.03, 'a quarter of it apart: ' + stride)
assert(Math.abs(Math.sin(stride[1] / 0.7 * 2 * Math.PI)) > 0.95, 'the first with its legs apart')

// Screens of the page Layout lays out: a red block 2 studs wide and 3 tall, half see-through at its left edge, a stud right of the middle and up
const W = 1920, H = 1080, vx = 1300, vy = 760, ox = 300, oy = 120
const grid = JSON.parse(await run(luau + `local x,y,c=Layout.grid(${vx},${vy}) return "["..x..","..y..","..c.."]"`)), [gx, gy, c] = grid
assert(gx >= 0 && gx + 4 * c <= vx && gy + 2 * c <= vy && c % 25 === 0, 'the pictures fit: ' + grid)
const SIZE = 8, LIFT = -0.5
async function screen(page) {
	const bits = await run(luau + `local s="" for _,b in Layout.bits({warm=${page.warm},white=${page.white},broken=false,unit=${page.unit},enemy=${page.enemy},view=${page.view},size=${SIZE},lift=${LIFT}}) do s..=if b then "1" else "0" end return s`)
	const data = Buffer.alloc(W * H * 4, 60), px = (x, y, r, g, b) => data.set([b, g, r, 255], ((oy + y) * W + ox + x) * 4)
	const back = page.white ? 250 : 5, block = 4 * c / 50
	for (let i = 0; i < 50; i++) for (let y = gy - 16; y < gy; y++) for (let x = 0; x < block; x++) {
		const b = bits[i - 1]
		px(gx + i * block + x, y, ...(b === undefined ? [255, 0, 255] : b === '1' ? [255, 255, 255] : [0, 0, 0]))
	}
	for (let y = 0; y < 2 * c; y++) for (let x = 0; x < 4 * c; x++) {
		const u = ((x % c + 0.5) / c - 0.5) * SIZE, v = (0.5 - (y % c + 0.5) / c) * SIZE
		const a = u > 0 && u < 2 && v > -0.5 && v < 2.5 ? (u < 0.2 ? 0.5 : 1) : 0
		px(gx + x, gy + y, ...[200, 40, page.enemy ? 90 : 20].map(k => Math.round(k * a + back * (1 - a))))
	}
	return {data, w: W, h: H}
}
const pages = []
for (const enemy of [false, true]) for (let view = 0; view < 4; view++) for (const white of [false, true]) pages.push({warm: true, white, unit: 0, enemy, view})
const screens = await Promise.all(pages.map(screen)), first = find(screens[3])
assert.deepEqual([first.white, first.unit, first.enemy, first.view, first.size, first.lift, first.x, first.y, first.c], [1, 0, 0, 1, SIZE, LIFT, ox + gx, oy + gy, c])
assert.equal(find({data: Buffer.alloc(W * H * 4, 128), w: W, h: H}), null, 'no scene, no page')
const spoilt = {...screens[0], data: Buffer.from(screens[0].data)}
for (let y = gy - 16; y < gy; y++) spoilt.data.fill(255, ((oy + y) * W + ox + gx + 4 * c / 50 * 6) * 4, ((oy + y) * W + ox + gx + 4 * c / 50 * 9) * 4)
assert.equal(find(spoilt), null, 'a covered strip is no page')

const watch = collector(1), cold = await screen({...pages[0], warm: false})
watch.see(cold); watch.see(cold)
assert.equal(watch.left, 16, 'the first time round is only for loading')
watch.see(screens[0]); watch.see(screens[1])
assert.equal(watch.left, 16, 'a page counts once it holds still')
for (const s of screens) { watch.see(s); watch.see(s) }
assert.equal(watch.left, 0)
const {pics, size, lift} = frames(watch.shots[0])
assert.equal(Object.keys(pics).length, 64)
assert(Math.abs(size - 4 * 1.04) < 0.06, 'twice its reach to the right, the wider way: ' + size)
assert(Math.abs(lift - (LIFT + 1 / Math.cos(Math.PI / 6))) < 0.03, 'its middle is a stud up on the screen: ' + lift)
const at = (p, x, y) => [...p.subarray((y * 256 + x) * 4, (y * 256 + x) * 4 + 4)]
const near = (a, b) => assert(a.every((v, i) => Math.abs(v - b[i]) <= 3), a + ' should be ' + b)
near(at(pics.ally_front_walk_0, 200, 128), [200, 40, 20, 255])
near(at(pics.enemy_back_attack_3, 200, 128), [200, 40, 90, 255])
near(at(pics.ally_left_walk_1, 134, 128), [200, 40, 20, 128])
near(at(pics.ally_left_walk_1, 124, 128), [200, 40, 20, 0]) // the rim, in its color
assert.equal(at(pics.ally_front_walk_0, 40, 128)[3], 0)
assert.throws(() => matte(screens[0].data, screens[0].data), /backdrop/)

// The game draws a unit with its own photos once all of them are uploaded, and as before till then
const view = fs.readFileSync(path.join(import.meta.dirname, '../src/client/BugView.luau'), 'utf8').replaceAll('\r', '')
const block = view.slice(view.indexOf('local function framesOf('), view.indexOf('-- Per kind: model,')).replace(/^type Card.*$/m, 'type Card = any')
const drawn = await run(`local FRAMES,COLS,VIEWS={},4,{"front","left","back","right"} local ATTACK=0
 local templates={WaitForChild=function() return {WaitForChild=function() return {Position={Y=0}} end} end}
 ${block}
 local function fill(base) for _,t in {"ally","enemy"} do for _,v in VIEWS do for _,a in {"walk","attack"} do for n=0,3 do local k=base.."_"..t.."_"..v.."_"..a.."_"..n FRAMES[k]=k end end end end end
 fill("Ant_Major") local major={name="Ant Major",model="Ant Major"}
 local f,c=drawnAs(major,0) assert(f.ally[1]=="Ant_Major_ally_front_walk_0" and c==CARDS["Ant Major"])
 fill("Unit_Ant_Major") f,c=drawnAs(major,0) assert(f.enemy[32]=="Unit_Ant_Major_enemy_right_attack_3" and c==CARDS["Unit Ant Major"])
 FRAMES.Unit_Ant_Major_ally_back_walk_2=nil FRAMES.Unit_Ant_Major_enemy_back_walk_2=nil f=drawnAs(major,0) assert(f.ally[1]=="Ant_Major_ally_front_walk_0")
 local red=drawnAs({name="Red Ant Major",model="Ant Major",look={frames="Red "}},0) assert(red.ally[1]=="Ant_Major_ally_front_walk_0") return "ok"`)
assert.equal(drawn, 'ok')
// and every unit has all its photos uploaded, or none yet: with some missing it would quietly show its old frames
const ids = fs.readFileSync(path.join(import.meta.dirname, '../src/client/BugFrames.luau'), 'utf8')
for (const [, unit] of view.matchAll(/\["(Unit [^"]+)"\] = \{ size/g)) {
	const count = team => ids.match(new RegExp(`\\["${unit.replaceAll(' ', '_')}_${team}_(front|back|left|right)_(walk|attack)_[0-3]"\\] = "rbxassetid://\\d+"`, 'g'))?.length ?? 0
	const n = count('ally'), foes = count('enemy') // (none for the enemy: he shares the ally's)
	assert((n === 32 && (foes === 32 || foes === 0)) || n + foes === 0, `${unit}: ${n} ally and ${foes} enemy pictures have ids, of 32 each`)
	console.log(`${unit}: ${n ? 'its own frames' : 'no frames of its own yet'}`)
}

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'photo-'))
save('Red Block', watch.shots[0], dir)
assert.equal(fs.readdirSync(path.join(dir, 'frames/Red_Block')).length, 65)
const alike = structuredClone(watch.shots[0])
alike[1] = alike[0]
for (const s of alike.flat()) s.rgba = Buffer.from(s.rgba)
save('Red Block', alike, dir)
assert.equal(fs.readdirSync(path.join(dir, 'frames/Red_Block')).length, 33, 'the enemy shares the ally\'s when they look the same')
fs.rmSync(dir, {recursive: true})
console.log('Passed: the strip, the strides, the cutting out and the cards')
