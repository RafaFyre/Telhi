// Nav's search queue: no long searches into walled-off ground, none twice for nothing, and a walking goal doesn't start one over.
// node tools/test-nav.mjs [old src/server folder: only prints its numbers]
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
const { LuauState } = await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const old = process.argv[2];
const src = readFileSync(old ? old + "/Nav.luau" : new URL("../src/server/Nav.luau", import.meta.url), "utf8").replaceAll("\r", "");
const nav = src.slice(src.indexOf("local Nav = {}"), src.indexOf("-- Every solid part"));
const state = await LuauState.createAsync();
try {
	await state.loadstring(`--!optimize 2
local CHECK = ${!old}
local Vector3 = { new = function(x, y, z) return { X = x or 0, Y = y or 0, Z = z or 0 } end }
local task = { wait = function() end }
local now, reads = 0, 0 local os = { clock = function() reads += 1 now += .0001 return now end }
${nav}
local boxes = {}
local function wall(x, z, w, d) table.insert(boxes, { cf = { X = x, Z = z, RightVector = { X = 1, Z = 0 }, LookVector = { X = 0, Z = -1 } }, size = Vector3.new(w, 10, d) }) end
wall(0, 100, 100, 4) wall(0, 0, 100, 4) wall(-50, 50, 4, 104) wall(50, 50, 4, 104) -- a yard with no gate
wall(0, -300, 1900, 4) -- and a long wall
Nav.build(boxes, -1000, -1000, 1000, 1000)
local function spent(ax, az, bx, bz)
	Nav.tick()
	local p = Nav.path(ax, az, bx, bz)
	return p, BUDGET - budget
end
local p, n = spent(400, 50, 0, 50)
print("into a yard with no gate:", p ~= nil, n, "cells")
assert(not p) if CHECK then assert(n == 0, "known before searching") end
p, n = spent(0, 50, 400, 50) assert(not p)
p = spent(-30, 50, 30, 50) assert(p, "inside the yard they find each other")
p = spent(400, 50, -400, 50) assert(p, "and outside it")
Nav.add({ { cf = { X = 300, Z = 50, RightVector = { X = 1, Z = 0 }, LookVector = { X = 0, Z = -1 } }, size = Vector3.new(4, 10, 40) } })
p = spent(280, 50, 320, 50) assert(p, "round a new tower")
-- A way past the budget: once, and not again until the grid changes.
budget = BUDGET
local first = spent(0, -310, 0, 40 - 330) local _, again = spent(0, -310, 0, -290)
print("a way too long to find, asked again:", first ~= nil, again, "cells")
if CHECK then assert(first or again == 0, "it ends the same way") end
Nav.add({}) _, again = spent(0, -310, 0, -290) if not first then assert(again > 1000, "a changed grid is searched afresh") end
-- A formation after a goal that walks a stud a tick, on a map where the search takes many slices.
local k = { tx = -400, tz = -290, cx = -400, cz = -310, nav = {} }
Nav.build(boxes, -1000, -1000, 1000, 1000) Nav.tick()
now = 0
local ticks = 0
repeat
	ticks += 1
	k.tx += .4
	Nav.tick()
	Nav.along(k.nav, k.cx, k.cz, k.tx, k.tz, 0, k)
	for _ = 1, 4 do Nav.processPending() end
until k.nav.pts or k.nav.failed or ticks >= 300
print("after a walking goal:", k.nav.pts ~= nil, ticks, "ticks")
if CHECK then assert(ticks < 30, "a creeping goal doesn't start the search over") end
print("Nav queue ok")
`, "nav", true)();
} finally { state.destroy(); }
