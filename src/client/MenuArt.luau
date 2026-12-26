-- The main menu's image ids, keyed by file name. Drawn by tools/ui-parts.js. To fill: Bulk Import assets/ui/upload-menu/*.png
-- in Studio's Asset Manager, insert the imported images so each becomes a Decal named after its file, select those Decals,
-- and run this in the command bar:
--   local t = {} for _, d in game.Selection:Get() do if d:IsA("Decal") then table.insert(t, `\t["{d.Name}"] = "{d.Texture}",`) end end table.sort(t) print("\n" .. table.concat(t, "\n"))
-- then paste the printed lines between the braces below. Until then boards are plain steel and the machinery is unseen.
local ART: { [string]: string } = {
	["billboard-rough-border-rectangle-small"] = "rbxassetid://110088822598824",
	["billboard-square-small"] = "rbxassetid://137172772426890",
	["claw-2-base-short"] = "rbxassetid://107651355263627",
	["claw-2-digit-left"] = "rbxassetid://71832346872925",
	["claw-2-digit-right"] = "rbxassetid://77855745867033",
	["gear-heavy-small"] = "rbxassetid://110116240654146",
	["girder"] = "rbxassetid://126145001195762",
	["menu-board-1"] = "rbxassetid://90299760331454",
	["menu-board-2"] = "rbxassetid://116596447112589",
	["menu-board-3"] = "rbxassetid://110810258681782",
	["menu-board-4"] = "rbxassetid://137241168291799",
	["menu-board-5"] = "rbxassetid://89649861135130",
	["menu-title"] = "rbxassetid://132748905942970",
	["pole"] = "rbxassetid://94280674261314",
	["screw-phillips"] = "rbxassetid://90915022278407",
	["steel-cable-thick"] = "rbxassetid://94359758767256",
	["steel-cable-very-thick"] = "rbxassetid://116723521712038",
}
return ART
