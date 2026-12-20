-- Keyframed attacks (Kett): the hero's model holds an idle pose and swings through poses saved in Studio
-- (src/shared/Poses/<name>.luau, made by tools/build-beetle.py and tools/export-ant-captain.js) on the timeline in Heroes.luau (hero.poses):
--   0 .. windup     from wherever each part was into the windup pose (eased)
--   windup .. mid   the swing's first half;  mid .. finish  its second half (the branch's hitbox is live from mid)
--   finish .. hold  held at the end;  hold .. back  eased back into idle, never at once
-- BugAnim plays it on every client; Main.server sweeps the weapon's hitbox through the same poses.
local PoseSwing = {}

function PoseSwing.smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local smooth = PoseSwing.smooth

-- A row may hold more poses: a timing with a prefix (the Ant Captain's slam) reads <prefix>windup, <prefix>mid and
-- <prefix>finish instead.
export type Row = { name: string, idle: CFrame, windup: CFrame, mid: CFrame, finish: CFrame, [string]: any }
export type Timing = { name: string, windup: number, mid: number, finish: number, hold: number, back: number, prefix: string? }

-- The pose rows (one per part) for `timing`, with positions multiplied by `scale` (the hero's).
function PoseSwing.rows(timing: Timing, scale: number): { Row }
	local out = {}
	local function s(cf: CFrame): CFrame
		return CFrame.new(cf.Position * scale) * cf.Rotation
	end
	for _, r in require(script.Parent.Poses[timing.name]) :: { Row } do
		local row = {}
		for k, v in r do
			row[k] = if typeof(v) == "CFrame" then s(v) else v
		end
		table.insert(out, row)
	end
	return out
end

-- Where one part sits t seconds into a swing (in the Body's space), and how much that overrides its own animation
-- (1 = all, 0 = none). `from`: where it was when the swing began.
function PoseSwing.at(row: Row, t: number, timing: Timing, from: CFrame): (CFrame, number)
	local p = timing.prefix or ""
	local windup, mid, finish = row[p .. "windup"] :: CFrame, row[p .. "mid"] :: CFrame, row[p .. "finish"] :: CFrame
	if t < 0 or t >= timing.back then
		return row.idle, 0
	elseif t < timing.windup then
		return from:Lerp(windup, smooth(t / timing.windup)), 1
	elseif t < timing.mid then
		return windup:Lerp(mid, (t - timing.windup) / (timing.mid - timing.windup)), 1
	elseif t < timing.finish then
		return mid:Lerp(finish, (t - timing.mid) / (timing.finish - timing.mid)), 1
	elseif t < timing.hold then
		return finish, 1
	end
	return finish, 1 - smooth((t - timing.hold) / (timing.back - timing.hold))
end

-- Distance from p to the segment a-b, measured flat (ignoring height): the branch swings above small bugs, so
-- its hitbox reaches down to the ground. shortcut: no height check; add one if it should miss flying bugs.
function PoseSwing.flatDistance(p: Vector3, a: Vector3, b: Vector3): number
	local p2, a2, b2 = Vector2.new(p.X, p.Z), Vector2.new(a.X, a.Z), Vector2.new(b.X, b.Z)
	local ab = b2 - a2
	local k = if ab.Magnitude > 1e-6 then math.clamp((p2 - a2):Dot(ab) / ab:Dot(ab), 0, 1) else 0
	return (p2 - (a2 + ab * k)).Magnitude
end

do -- self-check
	local row: Row = { name = "x", idle = CFrame.new(0, 0, 0), windup = CFrame.new(1, 0, 0), mid = CFrame.new(2, 0, 0), finish = CFrame.new(3, 0, 0) }
	local tm: Timing = { name = "x", windup = 0.2, mid = 0.3, finish = 0.4, hold = 0.5, back = 1 }
	local function x(t: number, from: CFrame?): (number, number)
		local cf, w = PoseSwing.at(row, t, tm, from or row.idle)
		return cf.X, w
	end
	local x0, w0 = x(0, CFrame.new(-5, 0, 0))
	local xm = x(0.3)
	local xh, wh = x(0.45)
	local _, wb = x(1)
	assert(x0 == -5 and w0 == 1 and math.abs(xm - 2) < 1e-6 and xh == 3 and wh == 1 and wb == 0, "PoseSwing.at keyframes")
	assert(select(2, x(0.75)) > 0 and select(2, x(0.75)) < 1, "PoseSwing.at eases back to idle")
	row.slammid = CFrame.new(9, 0, 0)
	local slam = table.clone(tm)
	slam.prefix = "slam"
	row.slamwindup, row.slamfinish = row.slammid, row.slammid
	assert(PoseSwing.at(row, 0.3, slam, row.idle).X == 9, "PoseSwing.at reads a prefix's poses")
	assert(PoseSwing.flatDistance(Vector3.new(1, 9, 2), Vector3.zero, Vector3.new(4, 0, 0)) == 2, "flatDistance beside")
	assert(PoseSwing.flatDistance(Vector3.new(7, 0, 0), Vector3.zero, Vector3.new(4, 0, 0)) == 3, "flatDistance past the end")
end

return PoseSwing
