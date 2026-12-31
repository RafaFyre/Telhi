-- The hiveliners' guns: where they stand, what they shoot at, and which shells the CIWS shoot down. The server runs it
-- (MegaMap.luau) and sends each shot once, with its whole story; the clients draw it (HiveBattle.luau). No parts here.
--   Capital    the big twin guns, 70% of a hive's guns: they only shoot at enemy hives
--   Broadside  the other 30%: they shell the ground
--   CIWS       rapid guns besides those: they shoot at nothing but Capital shells coming at their own hive, and blow them up in the air
-- shortcut: no hull or soldier takes damage yet; a shell that gets through only explodes. Damage comes with sinking (docs/revelation-plan.md).
local HiveGuns = {}

HiveGuns.SCALE = 0.75 -- a hive's size against the numbers it's laid out in, here and in HivelinerModel.luau; MegaLayout.HULL is the result
local SCALE = HiveGuns.SCALE
local R, SIDES = 1080 * SCALE, 24 -- HivelinerModel's plates round it: side 0 is the bottom, 12 the top
-- every: seconds between a gun's shots. speed: its shells', studs a second. range: studs.
HiveGuns.KINDS = {
	Capital = { every = 9, speed = 2500, range = 30000 },
	Broadside = { every = 7, speed = 1800, range = 8000 },
	CIWS = { range = 4000 },
}
HiveGuns.AIM = 1.2 -- seconds a shot is known before it's fired: the gun turns, and the news gets to every client
HiveGuns.BURST = 1 -- seconds a CIWS fires at a shell
HiveGuns.KILL = 0.7 -- how likely a burst is to blow its shell up

HiveGuns.MOUNTS = {}
local function row(kind: string, sides: { number }, zs: { number })
	for _, i in sides do
		for _, z in zs do
			-- up is away from the hull, -z its nose
			table.insert(HiveGuns.MOUNTS, { kind = kind, cf = CFrame.Angles(0, 0, i * 2 * math.pi / SIDES) * CFrame.new(0, -R, z * SCALE) * CFrame.Angles(0, 0, math.pi) })
		end
	end
end
row("Capital", { 6, 18 }, { -2400, -1000, 400, 1500 })
row("Capital", { 8, 16 }, { -1800, -200, 1300 })
row("Broadside", { 4, 20 }, { -2000, -100, 1500 })
row("CIWS", { 3, 9, 15, 21 }, { -3050, 300, 1700 })

-- The way from a mount to a point, in the mount's frame.
local function toward(hull: CFrame, mount, point: Vector3): Vector3
	return (hull * mount.cf):Inverse() * point
end

-- Can it point there without shooting through its own hull?
function HiveGuns.bears(hull: CFrame, mount, point: Vector3): boolean
	local v = toward(hull, mount, point)
	return v.Y > -0.03 * v.Magnitude
end

-- Its turn and tilt to point there.
function HiveGuns.aim(hull: CFrame, mount, point: Vector3): (number, number)
	local v = toward(hull, mount, point)
	return math.atan2(-v.X, -v.Z), math.max(0, math.atan2(v.Y, math.sqrt(v.X * v.X + v.Z * v.Z)))
end

-- Where a shell is, k (0 to 1) of the way: a shallow arc, if not said how high.
function HiveGuns.path(from: Vector3, to: Vector3, k: number, arc: number?): Vector3
	return from + (to - from) * k + Vector3.new(0, (to - from).Magnitude * (arc or 0.16) * k * (1 - k), 0)
end

-- hulls: { attacks, cf = (time) -> CFrame }. random: () -> 0 to 1. ground: (x, z) -> its height, or nil off the map.
function HiveGuns.new(hulls, random: () -> number, ground: (number, number) -> number?, start: number)
	local due, busy = {}, {} -- by hull and mount: when it fires next; the bursts a CIWS has promised, { from, to }
	for h in hulls do
		due[h], busy[h] = {}, {}
		for m, mount in HiveGuns.MOUNTS do
			busy[h][m] = {}
			local every = HiveGuns.KINDS[mount.kind].every
			if every then
				due[h][m] = start + random() * every
			end
		end
	end

	-- The CIWS of hull h that takes on a shell on `path` (time -> where) blown up or missed at `stop`: the nearest free one.
	local function defend(h: number, path: (number) -> Vector3, stop: number, now: number): number?
		local cf, at = hulls[h].cf(stop), path(stop)
		local best, near = nil, HiveGuns.KINDS.CIWS.range
		for m, mount in HiveGuns.MOUNTS do
			if mount.kind == "CIWS" then
				local d = (at - (cf * mount.cf).Position).Magnitude
				if d < near and HiveGuns.bears(cf, mount, at) then
					local free = true
					for i = #busy[h][m], 1, -1 do
						local b = busy[h][m][i]
						if b[2] < now then
							table.remove(busy[h][m], i)
						elseif b[1] < stop and b[2] > stop - HiveGuns.BURST then
							free = false
						end
					end
					if free then
						best, near = m, d
					end
				end
			end
		end
		if best then
			table.insert(busy[h][best], { stop - HiveGuns.BURST, stop })
		end
		return best
	end

	-- One shot: { hull, mount, target (a hull, or 0 for the ground), spot (in the target's frame, or the world's), fire, arrive,
	-- by (the CIWS of the target that shoots at it, or 0), stop (when its burst ends), killed }.
	local function shoot(h: number, m: number, now: number)
		local mount = HiveGuns.MOUNTS[m]
		local kind = HiveGuns.KINDS[mount.kind]
		local fire = now + HiveGuns.AIM
		local hull = hulls[h].cf(fire)
		local from = (hull * mount.cf).Position
		if mount.kind == "Broadside" then
			for _ = 1, 6 do
				local a, d = random() * 2 * math.pi, 1500 + random() * 5500
				local x, z = from.X + math.cos(a) * d, from.Z + math.sin(a) * d
				local y = ground(x, z)
				local spot = y and Vector3.new(x, y, z)
				if spot and (spot - from).Magnitude < kind.range and HiveGuns.bears(hull, mount, spot) then
					return { h, m, 0, spot, fire, fire + (spot - from).Magnitude / kind.speed, 0, 0, false }
				end
			end
			return nil
		end
		-- an enemy hive it can point at, near ones first
		local target, best = nil, 0
		for t, other in hulls do
			if other.attacks ~= hulls[h].attacks then
				local at = other.cf(fire).Position
				local d = (at - from).Magnitude
				local score = random() / d
				if d < kind.range and score > best and HiveGuns.bears(hull, mount, at) then
					target, best = t, score
				end
			end
		end
		if not target then
			return nil
		end
		-- a spot on the side that faces the gun
		local other = hulls[target].cf(fire)
		local v = other:Inverse() * from
		local a = math.atan2(v.Y, v.X) + (random() - 0.5) * 1.4
		local spot = Vector3.new(math.cos(a) * R, math.sin(a) * R, (random() - 0.5) * 5600 * SCALE)
		local arrive = fire + (other * spot - from).Magnitude / kind.speed
		local stop = arrive - 0.25 - random() * 0.6
		local by = defend(target, function(t)
			return HiveGuns.path(from, hulls[target].cf(t) * spot, (t - fire) / (arrive - fire))
		end, stop, now)
		return { h, m, target, spot, fire, arrive, by or 0, stop, by ~= nil and random() < HiveGuns.KILL }
	end

	-- The shots decided since last time.
	return function(now: number)
		local shots = {}
		for h, list in due do
			for m, t in list do
				if now >= t then
					list[m] = now + HiveGuns.KINDS[HiveGuns.MOUNTS[m].kind].every * (0.85 + 0.3 * random())
					local shot = shoot(h, m, now)
					if shot then
						table.insert(shots, shot)
					end
				end
			end
		end
		return shots
	end
end

return HiveGuns
