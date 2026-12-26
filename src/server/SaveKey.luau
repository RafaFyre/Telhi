-- Every save key goes through here. Studio and the published game share the same saves.
return function(prefix: string, userId: number): string
	return prefix .. userId
end
