-- The noise of battle (Sounds/War cuts): where blocks or regiments fight hand to hand there's a spot of fighting, with one
-- battle loop per band (Soundscape) however many are in it, crossfading as you come nearer, and a clash the moment its
-- lines meet. Regiments of shooters crackle from afar.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local BugView = require(script.Parent.BugView)
local Soundscape = require(script.Parent.Soundscape)

local LOOPS = { -- by band
	"rbxassetid://94624861935770", -- rome_battle_loop_1: up close
	"rbxassetid://79066170799978", -- rome_battle_loop_2: a crowd
	"rbxassetid://83197993186219", -- rome_battle_loop_3
	"rbxassetid://79066170799978",
}
-- Paste the asset IDs from Studio's Asset Manager, as "rbxassetid://123". One left empty is skipped.
local CLASH_SHORT = "" -- rome_clash_1: another part of the line meets, with fighting already near it
local CLASH_LONG = "" -- rome_clash_2: two armies meet

local SPOT = 60 -- studs: fights this close to a spot are part of it
local NEAR = 300 -- studs within which a clash is the same battle's
local LINGER = 6 -- seconds a spot outlasts its last fight, so a lull or a fresh block stepping up is no new clash
local MOST = 8 -- spots heard at once, the nearest
local BATTLE_VOLUME, CLASH_VOLUME = 0.8, 1.2
local FADE = TweenInfo.new(1.5, Enum.EasingStyle.Linear)
local STEP, TRACK = 0.1, 5 -- seconds between volume steps; steps between looking for fights
local REACH = Soundscape.BANDS[#Soundscape.BANDS].to

-- Puts each fight { x, z } in its nearest spot, or a new one, and moves every spot to the middle of its fights.
-- Returns the spots still going, the ones that ended, and the new ones.
local function track(spots, fights, now: number)
	if #spots == 0 and #fights == 0 then return spots, spots, spots end
	local fresh = {}
	-- Centers stay fixed until all fights are assigned. Preserve the original
	-- last-in-list tie break even when candidates occupy different cells.
	local grid = {}
	local function index(s, order)
		local x, z = s.x // SPOT, s.z // SPOT
		local row = grid[x]
		if not row then row = {} grid[x] = row end
		local bucket = row[z]
		if not bucket then bucket = {} row[z] = bucket end
		s.order = order
		table.insert(bucket, s)
	end
	local function nearby(k, radius, any)
		local best, bestD = nil, radius * radius
		for x = (k.x - radius) // SPOT, (k.x + radius) // SPOT do
			local row = grid[x]
			if not row then continue end
			for z = (k.z - radius) // SPOT, (k.z + radius) // SPOT do
				local bucket = row[z]
				if not bucket then continue end
				for _, s in bucket do
					local d = (s.x - k.x)^2 + (s.z - k.z)^2
					if d <= bestD then
						if any then return s end
						if d < bestD or not best or s.order > best.order then
							best, bestD = s, d
						end
					end
				end
			end
		end
		return best
	end
	for i, s in spots do
		s.n, s.sx, s.sz = 0, 0, 0
		index(s, i)
	end
	for _, k in fights do
		local best = nearby(k, SPOT, false)
		if not best then
			best = { x = k.x, z = k.z, n = 0, sx = 0, sz = 0, first = not nearby(k, NEAR, true) }
			table.insert(spots, best)
			index(best, #spots)
			table.insert(fresh, best)
		end
		best.n += 1
		best.sx += k.x
		best.sz += k.z
		best.last = now
	end
	local going, over = {}, {}
	for _, s in spots do
		if s.n > 0 then
			s.x, s.z = s.sx / s.n, s.sz / s.n
		end
		table.insert(if now - s.last > LINGER then over else going, s)
	end
	return going, over, fresh
end

local function hush(spot)
	local part = spot.part
	if part then
		spot.part, spot.loops = nil, nil
		for _, s in part:GetChildren() do
			TweenService:Create(s, FADE, { Volume = 0 }):Play()
		end
		Debris:AddItem(part, FADE.Time)
	end
end

local function place(x: number, z: number): Vector3
	return Vector3.new(x, Surfaces.ground(x, z) + 3, z)
end

-- Everyone fighting within earshot of `eye`, hand to hand. Far off, shooters' fire is heard here too: nearer, their shots
-- are (BugView).
local fights = {}
local function fightsNear(eye: Vector3)
	local count = 0
	local function add(r, x: number, z: number, volleys: boolean)
		local stats = BugNet.kinds[r.kind]
		if not stats or (x - eye.X) ^ 2 + (z - eye.Z) ^ 2 > REACH * REACH then
			return
		end
		if not stats.ranged then
			count += 1
			local point = fights[count]
			if point then
				point.x, point.z = x, z
			else
				fights[count] = { x = x, z = z }
			end
		elseif volleys then
			local shot = Soundscape.shotOf(stats)
			if shot then
				Soundscape.play(shot, place(x, z))
			end
		end
	end
	for _, b in BugView.blocks do
		if b.state == BugNet.STATE.fighting then add(b, b.x, b.z, false) end
	end
	for _, r in BugView.regiments do -- where its line comes nearest you
		if r.state ~= BugNet.STATE.fighting then continue end
		local dx, dz = r.x2 - r.x1, r.z2 - r.z1
		local along = math.clamp(((eye.X - r.x1) * dx + (eye.Z - r.z1) * dz) / math.max(1, dx * dx + dz * dz), 0, 1)
		add(r, r.x1 + dx * along, r.z1 + dz * along, true)
	end
	for i = #fights, count + 1, -1 do fights[i] = nil end
	return fights
end

local function start(spot)
	local p = Instance.new("Part")
	p.Name = "Battle"
	p.Size, p.Transparency = Vector3.one, 1
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Position = place(spot.x, spot.z)
	p.Parent = workspace
	spot.part, spot.loops = p, {}
	for i, id in LOOPS do
		local s = Soundscape.sound(p, id, 0, i, REACH)
		s.Looped = true
		s.TimePosition = math.random() * 6 -- so two spots with the same loop don't play in step
		spot.loops[i] = s
	end
end

-- Self-check (runs on client start).
do
	local list, over, fresh = track({}, { { x = 0, z = 0 }, { x = 20, z = 0 }, { x = 200, z = 0 }, { x = 900, z = 0 } }, 0)
	assert(#list == 3 and #fresh == 3 and #over == 0, "battle noise: one spot for fights side by side")
	assert(list[1].x == 10 and list[1].first and not list[2].first and list[3].first, "battle noise: the long clash is for a new battle")
	list, over, fresh = track(list, { { x = 5, z = 0 } }, LINGER)
	assert(#list == 3 and #fresh == 0, "battle noise: a lull is no new clash")
	list, over = track(list, { { x = 5, z = 0 } }, LINGER + 1)
	assert(#list == 1 and #over == 2, "battle noise: a spot ends once its fights have")
end

local spots, steps = {}, 0
while true do
	task.wait(STEP)
	local eye = workspace.CurrentCamera.CFrame.Position
	if steps % TRACK == 0 then
		local over, fresh
		spots, over, fresh = track(spots, fightsNear(eye), os.clock())
		for _, s in over do
			hush(s)
		end
		for _, s in spots do
			s.distance2 = (s.x - eye.X)^2 + (s.z - eye.Z)^2
		end
		table.sort(spots, function(a, b)
			return a.distance2 < b.distance2
		end)
		for i, s in spots do
			if i > MOST then
				hush(s)
				continue
			end
			if s.part then
				s.part.Position = place(s.x, s.z)
				continue
			end
			start(s)
			local clash = if s.first then CLASH_LONG else CLASH_SHORT
			if clash ~= "" and table.find(fresh, s) then -- not when a camera comes up to a fight already going
				local d = (eye - s.part.Position).Magnitude
				for i in LOOPS do
					local share = Soundscape.share(i, d)
					if share > 0 then
						Soundscape.sound(s.part, clash, CLASH_VOLUME * share, i, REACH):Play()
					end
				end
			end
		end
	end
	steps += 1
	for i, s in spots do
		if i > MOST then break end
		if not s.part then
			continue
		end
		local d = (eye - s.part.Position).Magnitude
		for i, loop in s.loops do
			local want = BATTLE_VOLUME * Soundscape.share(i, d)
			if want ~= loop.Volume then loop.Volume += (want - loop.Volume) * 0.15 end
			local on = want > 0 or loop.Volume > 0.01
			if on ~= loop.Playing then
				loop.Playing = on -- a band you can't hear costs nothing
			end
		end
	end
end
