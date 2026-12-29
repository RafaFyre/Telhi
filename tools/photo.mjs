// Far-view frames photographed in Studio, so they look as the units do in game (tools/render-frames.py draws its own in Blender).
// 1. node tools/photo.mjs build ["Ant Gunner,Queensguard"]   makes TelhiPhoto.rbxl, a scene that poses those units (none named: the black ants' army)
// 2. Open it in Studio and press Play. Other windows may cover it, but don't minimize it.
// 3. node tools/photo.mjs shoot   watches that window (it needs ffmpeg 8 or later) till it has every page, then writes assets/sprites/frames/<Unit>/<team>_<view>_<walk|attack>_<0-3>.png (no enemy ones if they'd look the same),
//    card.txt (its row for CARDS in BugView.luau, as "Unit <its name>") and one sheet to look at, assets/sprites/sheets/<Unit>.png
// 4. node tools/photo.mjs stage   copies them all to assets/sprites/upload-units, named as BugFrames.luau keys them, for Studio's Bulk Import
// tools/test-photo.mjs checks it all without Studio.
import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import {execFileSync, spawn} from 'node:child_process'

const ROOT = path.join(import.meta.dirname, '..'), LIST = path.join(ROOT, 'tools/photo/List.json')
const ARMY = 'Ant Warrior,Ant Gunner,Queensguard,Beetle Warrior,War Snail,Ant Captain,Ant Major,Ant Engineer'
const VIEWS = ['front', 'left', 'back', 'right'], TEAMS = ['ally', 'enemy'], SIZE = 256
const BLOCKS = 50, MARGIN = 1.04

// --- reading a page off Studio's window (its strip: tools/photo/Layout.luau). A screen is {data, w, h}, four bytes a pixel: blue, green, red, nothing
const magenta = ({data, w}, x, y) => { const i = (y * w + x) * 4; return data[i] > 215 && data[i + 1] < 45 && data[i + 2] > 215 }

export function find(s) {
	for (let y = 2; y < s.h; y += 6) for (let x = 0; x < s.w; x++) {
		if (!magenta(s, x, y)) continue
		let end = s.w - 1
		while (!magenta(s, end, y)) end--
		const wide = end + 1 - x, block = wide / BLOCKS
		if (wide < 200) break
		const bits = []
		for (let i = 1; i < BLOCKS - 1; i++) bits.push(s.data[(y * s.w + Math.floor(x + (i + 0.5) * block)) * 4 + 1] > 127 ? 1 : 0)
		let sum = 0, at = 0
		bits.slice(0, 38).forEach((b, i) => { if (b) sum += (i + 1) ** 2 + 7 })
		const take = n => bits.slice(at, at += n).reduce((v, b) => v * 2 + b, 0)
		const p = {warm: take(1), white: take(1), broken: take(1), unit: take(6), enemy: take(1), view: take(2), size: take(13) / 64, lift: take(13) / 64 - 64}
		if (take(8) !== sum % 251 || take(2) !== 1) break
		let top = y
		while (top < s.h && magenta(s, x + Math.floor(block / 2), top)) top++
		const c = Math.round(wide / 4)
		return top + 2 * c <= s.h ? {...p, x, y: top, c, key: bits.join('')} : null
	}
	return null
}

const cut = (s, p) => { // the eight pictures, as one
	const out = Buffer.alloc(p.c * 4 * p.c * 2 * 4)
	for (let y = 0; y < 2 * p.c; y++) s.data.copy(out, y * p.c * 16, ((p.y + y) * s.w + p.x) * 4, ((p.y + y) * s.w + p.x + 4 * p.c) * 4)
	return out
}
const same = (a, b) => { // still loading, or half drawn, if not
	if (a.length !== b.length) return false
	for (let i = 0; i < a.length; i += 28) for (let k = 0; k < 3; k++) if (Math.abs(a[i + k] - b[i + k]) > 3) return false
	return true
}

// The bug alone, from the same picture on black and on white: what it lets through is how much lighter white makes it. Red, green, blue, alpha
export function matte(black, white) {
	const out = Buffer.alloc(black.length), lo = [0, 1, 2].map(k => black[k]), hi = [0, 1, 2].map(k => white[k]) // (a corner is bare backdrop)
	if (hi.some((v, k) => v - lo[k] < 150)) throw Error('The backdrop should be black, then white; it is ' + lo + ' and ' + hi)
	for (let i = 0; i < out.length; i += 4) {
		let through = 0
		for (let k = 0; k < 3; k++) through += (white[i + k] - black[i + k]) / (hi[k] - lo[k]) / 3
		const a = 1 - Math.min(1, Math.max(0, through))
		if (a < 0.02) continue
		for (let k = 0; k < 3; k++) out[i + 2 - k] = Math.min(255, Math.max(0, Math.round((black[i + k] - (1 - a) * lo[k]) / a)))
		out[i + 3] = a > 0.98 ? 255 : Math.round(a * 255)
	}
	return out
}

// Watches screens until every page of `count` units is in: gives back shots[unit][team][view] = {c, size, lift, rgba}
export function collector(count, say = () => {}) {
	const got = {}, shots = [], total = count * 16
	let last = null, warned = false
	return {
		shots, get left() { return total - Object.keys(got).length },
		see(s) {
			const p = find(s)
			if (!p || !p.warm || p.unit >= count) { last = null; return }
			const id = [p.unit, p.enemy, p.view, p.white].join()
			if (got[id]) { last = null; return }
			const pic = cut(s, p)
			if (last && last.key === p.key && same(last.pic, pic)) {
				if (p.broken && !warned) { warned = true; say('Careful: something did not load. Studio\'s Output says what.') }
				got[id] = pic
				const [black, white] = [0, 1].map(w => got[[p.unit, p.enemy, p.view, w].join()])
				if (black && white && black.length === white.length) {
					((shots[p.unit] ??= [])[p.enemy] ??= [])[p.view] = {c: p.c, size: p.size, lift: p.lift, rgba: matte(black, white)}
					got[[p.unit, p.enemy, p.view, 0].join()] = got[[p.unit, p.enemy, p.view, 1].join()] = true
				} else if (black && white) { delete got[id]; throw Error('Studio\'s window changed size halfway. Run it again and leave the window be.') }
				say(`${total - this.left} of ${total} pages`)
			}
			last = {key: p.key, pic}
		},
	}
}

// --- one scale and one middle for all of a unit's pictures, tight round it; each SIZE pixels across
export function frames(teams) {
	let low = 1, high = -1, wide = 0
	const {c, size, lift} = teams[0][0]
	for (const shot of teams.flat()) for (let y = 0; y < 2 * c; y++) for (let x = 0; x < 4 * c; x++) {
		if (shot.rgba[(y * 4 * c + x) * 4 + 3] < 12) continue
		const u = (x % c + 0.5) / c - 0.5, v = 0.5 - (y % c + 0.5) / c
		if (Math.max(Math.abs(u), Math.abs(v)) > 0.5 - 1.5 / c) throw Error('It runs off its picture')
		low = Math.min(low, v); high = Math.max(high, v); wide = Math.max(wide, Math.abs(u))
	}
	if (high < low) throw Error('Nothing in the pictures')
	const across = Math.max(high - low, 2 * wide) * MARGIN, mid = (low + high) / 2, pics = {}, N = 3
	teams.forEach((views, t) => views.forEach((shot, v) => {
		for (let cell = 0; cell < 8; cell++) {
			const out = Buffer.alloc(SIZE * SIZE * 4), ox = cell % 4 * c, oy = (cell >> 2) * c
			const from = (x, y) => (x < 0 || y < 0 || x >= c || y >= c) ? -1 : ((oy + y) * 4 * c + ox + x) * 4
			for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) {
				let r = 0, g = 0, b = 0, a = 0
				for (let j = 0; j < N * N; j++) {
					const px = (((x + (j % N + 0.5) / N) / SIZE - 0.5) * across + 0.5) * c - 0.5
					const py = (0.5 - mid - (0.5 - (y + (Math.floor(j / N) + 0.5) / N) / SIZE) * across) * c - 0.5
					const x0 = Math.floor(px), y0 = Math.floor(py), fx = px - x0, fy = py - y0
					for (let k = 0; k < 4; k++) {
						const i = from(x0 + (k & 1), y0 + (k >> 1))
						if (i < 0) continue
						const w = (k & 1 ? fx : 1 - fx) * (k >> 1 ? fy : 1 - fy) * shot.rgba[i + 3]
						r += shot.rgba[i] * w; g += shot.rgba[i + 1] * w; b += shot.rgba[i + 2] * w; a += w
					}
				}
				const i = (y * SIZE + x) * 4
				if (a / N / N >= 0.5) { out[i] = Math.round(r / a); out[i + 1] = Math.round(g / a); out[i + 2] = Math.round(b / a); out[i + 3] = Math.round(a / N / N) }
			}
			pics[`${TEAMS[t]}_${VIEWS[v]}_${cell < 4 ? 'walk' : 'attack'}_${cell % 4}`] = bleed(out)
		}
	}))
	return {pics, size: across * size, lift: lift + mid * size / Math.cos(Math.PI / 6)}
}

// The see-through pixels next to it take its color, or it gets a dark rim when Roblox shrinks the picture.
function bleed(p) {
	let edge = []
	const done = new Uint8Array(SIZE * SIZE)
	for (let i = 0; i < done.length; i++) if (p[i * 4 + 3]) { done[i] = 1; edge.push(i) }
	for (let pass = 0; pass < 12; pass++) {
		const next = []
		for (const i of edge) for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
			const x = i % SIZE + dx, y = Math.floor(i / SIZE) + dy, j = y * SIZE + x
			if (x < 0 || y < 0 || x >= SIZE || y >= SIZE || done[j]) continue
			p.copy(p, j * 4, i * 4, i * 4 + 3); done[j] = 1; next.push(j)
		}
		edge = next
	}
	return p
}

export function png(w, h, rgba) {
	const raw = Buffer.alloc(h * (w * 4 + 1))
	for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4)
	const chunk = (type, data) => {
		const b = Buffer.alloc(12 + data.length)
		b.writeUInt32BE(data.length); b.write(type, 4); data.copy(b, 8); b.writeUInt32BE(zlib.crc32(b.subarray(4, 8 + data.length)), 8 + data.length)
		return b
	}
	const head = Buffer.alloc(13)
	head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head.set([8, 6, 0, 0, 0], 8)
	return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))])
}

export function save(name, teams, dir = path.join(ROOT, 'assets/sprites')) {
	const {pics, size, lift} = frames(teams), out = path.join(dir, 'frames', name.replaceAll(' ', '_'))
	const card = `["${name}"] = { size = ${size.toFixed(2)}, lift = ${lift.toFixed(2)} },`
	// Nothing on it in its team's color: the ally's pictures do for both (framesOf in BugView.luau)
	let differ = 0
	for (const [k, p] of Object.entries(pics)) if (k.startsWith('ally')) for (let i = 0, q = pics[k.replace('ally', 'enemy')]; i < p.length; i += 4) if (p[i + 3] === 255 && q[i + 3] === 255 && Math.max(...[0, 1, 2].map(c => Math.abs(p[i + c] - q[i + c]))) > 40) differ++
	if (differ < 100) for (const k of Object.keys(pics)) if (k.startsWith('enemy')) delete pics[k]
	fs.rmSync(out, {recursive: true, force: true}) // (a set from before)
	fs.mkdirSync(out, {recursive: true}); fs.mkdirSync(path.join(dir, 'sheets'), {recursive: true})
	for (const [k, p] of Object.entries(pics)) fs.writeFileSync(path.join(out, k + '.png'), png(SIZE, SIZE, p))
	fs.writeFileSync(path.join(out, 'card.txt'), card + '\n')
	const w = 8 * SIZE, h = Object.keys(pics).length / 8 * SIZE, sheet = Buffer.alloc(w * h * 4) // a row for each team's view, on grey
	Object.values(pics).forEach((p, n) => {
		for (let i = 0; i < SIZE * SIZE; i++) {
			const o = ((Math.floor(n / 8) * SIZE + Math.floor(i / SIZE)) * w + n % 8 * SIZE + i % SIZE) * 4, a = p[i * 4 + 3] / 255
			for (let k = 0; k < 3; k++) sheet[o + k] = Math.round(p[i * 4 + k] * a + 150 * (1 - a))
			sheet[o + 3] = 255
		}
	})
	fs.writeFileSync(path.join(dir, 'sheets', name.replaceAll(' ', '_') + '.png'), png(w, h, sheet))
	return card
}

// ---
function build(names) {
	const list = (names || ARMY).split(',').map(n => n.trim()), units = fs.readFileSync(path.join(ROOT, 'src/shared/Units.luau'), 'utf8')
	for (const n of list) if (n !== 'Ant General' && !units.includes(`name = "${n.replace(/^Red /, '')}"`)) throw Error('No such unit: ' + n)
	if (list.length > 64) throw Error('64 units at most')
	fs.writeFileSync(LIST, JSON.stringify(list) + '\n')
	execFileSync('rojo', ['build', 'tools/photo/photo.project.json', '-o', 'TelhiPhoto.rbxl'], {cwd: ROOT, stdio: 'inherit'})
	console.log(`${list.length} units. Open TelhiPhoto.rbxl in Studio, press Play, then run: node tools/photo.mjs shoot`)
}

function stage() {
	const from = path.join(ROOT, 'assets/sprites/frames'), to = path.join(ROOT, 'assets/sprites/upload-units')
	fs.mkdirSync(to, {recursive: true})
	let n = 0
	for (const unit of fs.readdirSync(from)) if (fs.existsSync(path.join(from, unit, 'card.txt'))) // (the others are render-frames.py's)
		for (const f of fs.readdirSync(path.join(from, unit))) if (f.endsWith('.png')) { fs.copyFileSync(path.join(from, unit, f), path.join(to, `Unit_${unit}_${f}`)); n++ }
	console.log(n + ' pictures in assets/sprites/upload-units')
}

function shoot() {
	const list = JSON.parse(fs.readFileSync(LIST, 'utf8'))
	const c = collector(list.length, t => console.log(t))
	const ff = spawn('ffmpeg', ['-loglevel', 'info', '-f', 'lavfi', '-i', "gfxcapture=window_title='TelhiPhoto':capture_cursor=0,fps=10,hwdownload,format=bgra", '-f', 'rawvideo', '-pix_fmt', 'bgra', '-'], {stdio: ['ignore', 'pipe', 'pipe']})
	let w = 0, h = 0, log = '', parts = [], have = 0, seen = Date.now(), stopped = false
	const stop = (msg, code) => { if (stopped) return; stopped = true; clearInterval(watch); ff.kill(); console.log(msg); process.exitCode = code }
	const watch = setInterval(() => { if (Date.now() - seen > 120000) stop(`Nothing new for two minutes, with ${c.left} pages to go. Is the photo scene playing, and not minimized?`, 1) }, 1000)
	ff.on('error', e => stop('ffmpeg did not start: ' + e.message, 1))
	ff.on('exit', code => { if (!stopped) stop('ffmpeg stopped (' + code + '):\n' + log.slice(-600), 1) })
	ff.stderr.on('data', d => { log = (log + d).slice(-8000); const m = !w && log.match(/Video:.*?, (\d+)x(\d+)/); if (m) { w = +m[1]; h = +m[2] } })
	ff.stdout.on('data', d => {
		if (stopped) return
		parts.push(d); have += d.length
		if (!w || have < w * h * 4) return
		const all = Buffer.concat(parts), size = w * h * 4, whole = Math.floor(all.length / size)
		parts = [all.subarray(whole * size)]; have = all.length - whole * size
		try {
			for (let i = 0; i < whole && c.left; i++) {
				const before = c.left
				c.see({data: all.subarray(i * size, (i + 1) * size), w, h})
				if (c.left < before) seen = Date.now()
			}
			if (c.left) return
			stop('That is all of them. Cutting them out...', 0)
			for (const [i, name] of list.entries()) try { console.log(save(name, c.shots[i])) } catch (e) { process.exitCode = 1; console.log(name + ': ' + e.message) }
			console.log('Done: assets/sprites/frames, and a sheet of each in assets/sprites/sheets. You can stop Studio.')
		} catch (e) { stop(e.message, 1); process.exitCode = 1; console.log(e.message) }
	})
	console.log('Watching Studio\'s window...')
}

if (path.resolve(process.argv[1] ?? '') === import.meta.filename) {
	const [, , what, names] = process.argv
	if (what === 'build') build(names)
	else if (what === 'shoot') shoot()
	else if (what === 'stage') stage()
	else console.log('node tools/photo.mjs build ["Unit,Unit"]   then   node tools/photo.mjs shoot')
}
