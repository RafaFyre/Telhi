-- The game's faces, except that in the photo nobody blinks, looks about or changes his mood from one frame to the next.
local BugFace = table.clone(require(script.Parent.RealFace))
local new = BugFace.new
function BugFace.new(...)
	local f = new(...)
	if f then
		f.blinkAt, f.lookAt = math.huge, math.huge
		f.idle, f.idleUntil = "neutral", math.huge
	end
	return f
end
return BugFace
