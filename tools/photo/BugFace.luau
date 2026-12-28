-- The game's faces, except that nobody blinks in the photo.
local BugFace = table.clone(require(script.Parent.RealFace))
local new = BugFace.new
function BugFace.new(...)
	local f = new(...)
	if f then
		f.blinkAt = math.huge
	end
	return f
end
return BugFace
