-- Server-only baking eliminates the client EditableMesh memory allocation limit.
-- The client loader waits for the completed static bank in ReplicatedStorage.
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
require(shared:WaitForChild("ShellrazerMeshes"))
