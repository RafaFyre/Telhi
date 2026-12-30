-- The light version of a body, for the merged ones far off (client Corpses.luau): a mesh of many can't share its shape as copies of a part do, so each has
-- few triangles, with its pictures' colours in its corners. The server makes them (CorpseBake.luau) and sends each as text, in an attribute of its folder.
local Light = {}

local MOST = 120 -- triangles a body, about
local FINEST = 7 -- cells along each side of a part's box, at most
Light.TEAM = { Banner = "Banner", TeamBand = "TeamBd" } -- what stands for the colour of a part in its team's (six letters, as a colour has)
Light.PARTS = { Banner = "Banner", TeamBd = "TeamBand" }

-- One part with only as many corners as a grid of k cells a side has, each the outermost that was in its cell, so it stays as big as it was.
-- p: { v (corners), t (three of them a triangle), c (each triangle corner's colour), team }.
local function thinned(p, k: number, breathe: () -> ())
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, v in p.v do
		low, high = low:Min(v), high:Max(v)
	end
	local middle, size = (low + high) / 2, (high - low):Max(Vector3.one * 1e-4)
	local out, of, by, best = { v = {}, c = {}, t = {}, team = p.team }, {}, {}, {}
	for i, v in p.v do
		local at = (v - low) / size * k
		local cell = (math.min(at.X // 1, k - 1) * k + math.min(at.Y // 1, k - 1)) * k + math.min(at.Z // 1, k - 1)
		local n, far = by[cell], ((v - middle) / size).Magnitude
		if not n then
			n = #out.v + 1
			by[cell], best[n], out.v[n] = n, far, v
		elseif far > best[n] then
			best[n], out.v[n] = far, v
		end
		of[i] = n
		breathe()
	end
	local sums, seen = {}, {}
	for i, v in p.t do
		local n, c = of[v], p.c[i]
		local s = sums[n] or { 0, 0, 0, 0 }
		sums[n] = s
		s[1] += c.R
		s[2] += c.G
		s[3] += c.B
		s[4] += 1
	end
	for i = 1, #p.t, 3 do
		local a, b, c = of[p.t[i]], of[p.t[i + 1]], of[p.t[i + 2]]
		if a ~= b and b ~= c and a ~= c then
			while a > b or a > c do -- (from its lowest, so that the same one is known again)
				a, b, c = b, c, a
			end
			local key = (a * 1024 + b) * 1024 + c
			if not seen[key] then
				seen[key] = true
				table.insert(out.t, a)
				table.insert(out.t, b)
				table.insert(out.t, c)
			end
		end
		breathe()
	end
	for n in out.v do
		local s = sums[n]
		out.c[n] = if s then Color3.new(s[1] / s[4], s[2] / s[4], s[3] / s[4]) else Color3.new()
	end
	return out
end

-- Thins the parts of a whole body, in place, to about MOST triangles between them: the biggest keep the most.
function Light.thin(parts: { any }, breathe: () -> ())
	local order, now, k, total = {}, {}, {}, 0
	for i, p in parts do
		local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, v in p.v do
			low, high = low:Min(v), high:Max(v)
		end
		p.big = (high - low).Magnitude
		order[i], k[i], now[i] = i, 2, thinned(p, 2, breathe)
		total += #now[i].t // 3
	end
	table.sort(order, function(a, b)
		return parts[a].big > parts[b].big
	end)
	local more = true
	while more do
		more = false
		for _, i in order do
			if k[i] and k[i] < FINEST then
				local finer = thinned(parts[i], k[i] + 1, breathe)
				local with = total + (#finer.t - #now[i].t) // 3
				if with <= MOST then
					k[i] += 1
					now[i], total, more = finer, with, true
				else
					k[i] = nil
				end
			end
		end
	end
	for i in parts do
		parts[i] = now[i]
	end
end

-- As text: pieces of parts, "low x,y,z;size x,y,z;corners;triangles", a corner being its place in that box and its colour, all in hex.
function Light.write(pieces: { { any } }): string
	local out = {}
	for _, parts in pieces do
		local texts = {}
		for _, p in parts do
			local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
			for _, v in p.v do
				low, high = low:Min(v), high:Max(v)
			end
			local size = (high - low):Max(Vector3.one * 1e-4)
			local corners, triangles, place = {}, {}, {}
			for i, n in p.t do
				if not place[n] then -- (a corner in no triangle is left out)
					table.insert(corners, n)
					place[n] = #corners
				end
				triangles[i] = string.format("%03x", place[n])
			end
			for i, n in corners do
				local at, c = (p.v[n] - low) / size * 255, p.c[n]
				corners[i] = string.format("%02x%02x%02x", math.round(at.X), math.round(at.Y), math.round(at.Z))
					.. (p.team or string.format("%02x%02x%02x", math.round(c.R * 255), math.round(c.G * 255), math.round(c.B * 255)))
			end
			table.insert(texts, string.format("%.3f,%.3f,%.3f;%.3f,%.3f,%.3f;", low.X, low.Y, low.Z, size.X, size.Y, size.Z) .. table.concat(corners) .. ";" .. table.concat(triangles))
		end
		table.insert(out, table.concat(texts, "|"))
	end
	return table.concat(out, "/")
end

-- And back: for each piece { v, n (each corner's normal), c (its colour, or the name of a part in its team's), t }.
function Light.read(text: string): { any }
	local pieces = {}
	for _, one in text:split("/") do
		local g = { v = {}, n = {}, c = {}, t = {} }
		for _, part in if one == "" then {} else one:split("|") do
			local s = part:split(";")
			local l, d, first = s[1]:split(","), s[2]:split(","), #g.v
			local low, size = Vector3.new(tonumber(l[1]), tonumber(l[2]), tonumber(l[3])), Vector3.new(tonumber(d[1]), tonumber(d[2]), tonumber(d[3]))
			for i = 1, #s[3], 12 do
				local function byte(k: number): number
					return tonumber(s[3]:sub(i + k, i + k + 1), 16) :: number
				end
				table.insert(g.v, low + size * Vector3.new(byte(0), byte(2), byte(4)) / 255)
				local name = Light.PARTS[s[3]:sub(i + 6, i + 11)]
				table.insert(g.c, name or Color3.fromRGB(byte(6), byte(8), byte(10)))
				table.insert(g.n, Vector3.zero)
			end
			for i = 1, #s[4], 9 do
				local a, b, c = first + tonumber(s[4]:sub(i, i + 2), 16) :: number, first + tonumber(s[4]:sub(i + 3, i + 5), 16) :: number, first + tonumber(s[4]:sub(i + 6, i + 8), 16) :: number
				local out = (g.v[b] - g.v[a]):Cross(g.v[c] - g.v[a])
				for _, k in { a, b, c } do
					table.insert(g.t, k)
					g.n[k] += out
				end
			end
		end
		for i, n in g.n do
			g.n[i] = if n.Magnitude > 1e-9 then n.Unit else Vector3.yAxis
		end
		table.insert(pieces, g)
	end
	return pieces
end

return Light
