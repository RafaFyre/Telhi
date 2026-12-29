-- The Lobby Beasts that aren't turtles: animals under the Adult Shellrazer's towers (Shellrazer.build's beast). Tarantula.luau
-- and Hog.luau hold their bodies and walks. A new animal needs a module like theirs, meshes, and a line in each table here.
local bodies = { require(script.Parent.Tarantula), require(script.Parent.Hog) }

local Beasts = { kinds = {}, bodies = {}, bounds = {} } -- name -> its key in bounds; name -> its module; key -> piece -> its middle and size
for _, body in bodies do
	for name, key in body.kinds do
		Beasts.kinds[name], Beasts.bodies[name] = key, body
	end
end
for _, set in { require(script.Parent.TarantulaBounds), require(script.Parent.HogBounds) } do
	for key, pieces in set do
		Beasts.bounds[key] = pieces
	end
end
return Beasts
