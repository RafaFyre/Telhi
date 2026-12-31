// How long Nav's searches take on a battle-sized map of clumps, and that they find the same ways. node tools/bench-nav.mjs [old src/server folder]
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
const { LuauState } = await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const read = path => readFileSync(path, "utf8").replaceAll("\r", "");
const here = new URL("../src/server/", import.meta.url);
const cut = (s, a, b) => s.slice(s.indexOf(a), s.indexOf(b, s.indexOf(a)));
for (const [name, dir] of [["old", process.argv[2]], ["new", here]].filter(x => x[1])) {
	const nav = cut(read(typeof dir == "string" ? dir + "/Nav.luau" : new URL("Nav.luau", dir)), "local Nav = {}", "-- Every solid part");
	const state = await LuauState.createAsync();
	try {
		await state.loadstring(`--!optimize 2
local Vector3 = { new = function(x, y, z) return { X = x or 0, Y = y or 0, Z = z or 0 } end }
local task = { wait = function() end }
${nav}
local rng = Random and Random.new(7) or nil
math.randomseed(7)
local function r(a, b) return a + math.random() * (b - a) end
local boxes = {}
for _ = 1, 160 do -- clumps of homes, with gaps
	local x, z = r(-1000, 1000), r(-1000, 1000)
	for _ = 1, 12 do
		local a = r(0, 6.283)
		table.insert(boxes, { cf = { X = x + r(-40, 40), Z = z + r(-40, 40), RightVector = { X = math.cos(a), Z = math.sin(a) }, LookVector = { X = math.sin(a), Z = -math.cos(a) } }, size = Vector3.new(r(8, 30), 10, r(8, 30)) })
	end
end
local I = { X = 1, Z = 0 }
local function wall(x, z, w, d) table.insert(boxes, { cf = { X = x, Z = z, RightVector = I, LookVector = { X = 0, Z = -1 } }, size = Vector3.new(w, 10, d) }) end
wall(0, 300, 700, 6) wall(-350, 0, 6, 600) wall(350, 0, 6, 600) wall(-200, -300, 300, 6) wall(200, -300, 300, 6) -- a fortress with one gate
Nav.build(boxes, -1034, -1024, 1034, 1024)
local out = {}
for _, far in { 60, 200, 600, 1500 } do
	local jobs = {}
	while #jobs < 60 do
		local x, z, a = r(-1000, 1000), r(-1000, 1000), r(0, 6.283)
		local tx, tz = x + math.cos(a) * far, z + math.sin(a) * far
		if math.abs(tx) < 1000 and math.abs(tz) < 1000 and not Nav.blocked(x, z) and not Nav.blocked(tx, tz) and not Nav.clear(x, z, tx, tz) then
			table.insert(jobs, { x, z, tx, tz })
		end
	end
	local best, sum, none = math.huge, 0, 0
	for round = 1, 3 do
		local t = os.clock()
		sum, none = 0, 0
		for _, j in jobs do
			Nav.tick()
			local p = Nav.path(j[1], j[2], j[3], j[4])
			if p then
				local x, z = j[1], j[2]
				for i = 1, #p, 2 do
					sum += math.sqrt((p[i] - x) ^ 2 + (p[i + 1] - z) ^ 2)
					assert(Nav.clear(x, z, p[i], p[i + 1]), "every leg is clear")
					x, z = p[i], p[i + 1]
				end
			else
				none += 1
			end
		end
		best = math.min(best, os.clock() - t)
	end
	table.insert(out, string.format("%4d studs: %.2f ms a search, %.0f studs in all, %d with no way", far, best / 60 * 1000, sum, none))
end
print("${name}\\n  " .. table.concat(out, "\\n  "))
`, "nav", true)();
	} finally { state.destroy(); }
}
