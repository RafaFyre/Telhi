-- Reads a save, trying again when Roblox's storage fails for a moment. Yields. Returns ok, saved, as pcall does; when it
-- still failed, never write over that save. Studio tries once: without API access every read fails there.
local RunService = game:GetService("RunService")
local SaveKey = require(script.Parent.SaveKey)

local TRIES = 4

return function(store: any, prefix: string, userId: number): (boolean, any)
	local tries = if RunService:IsStudio() then 1 else TRIES
	local key = SaveKey(prefix, userId)
	for try = 1, tries do
		local ok, saved = pcall(store.GetAsync, store, key)
		if ok or try == tries then
			return ok, saved
		end
		task.wait(2 ^ (try - 1)) -- 1, 2, then 4 seconds
	end
	error("unreachable")
end
