-- A RemoteEvent named `name` in ReplicatedStorage, where the clients look for it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

return function(name: string): RemoteEvent
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end
