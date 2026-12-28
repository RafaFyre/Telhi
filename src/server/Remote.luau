-- The RemoteEvent named `name` in ReplicatedStorage, where the clients look for it. Made once, however many scripts ask:
-- with two of a name, a client listens to one and never hears the other.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

return function(name: string): RemoteEvent
	local r = ReplicatedStorage:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = ReplicatedStorage
	end
	return r
end
