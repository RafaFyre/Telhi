-- Ability and passive icon image ids, keyed by the ability's `art` in Heroes.luau, else its name. Drawn by
-- tools/ability-icons.js. To fill: Bulk Import assets/icons/*.png in Studio's Asset Manager, insert the imported images
-- so each becomes a Decal named after its file, select those Decals, and run this in the command bar:
--   local t = {} for _, d in game.Selection:Get() do if d:IsA("Decal") then table.insert(t, `\t["{d.Name}"] = "{d.Texture}",`) end end table.sort(t) print("\n" .. table.concat(t, "\n"))
-- then paste the printed lines between the braces below. One that's missing shows its emoji (AbilityText) instead.
local ART: { [string]: string } = {
}
return ART
