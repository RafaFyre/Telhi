-- TEMPORARY profiler (memory hunt): every 20 s, Roblox's own memory count by kind, and how many instances each part of the game holds. Delete after.
local Stats = game:GetService("Stats")
return function(who: string)
	task.spawn(function()
		while true do
			local tags = {}
			for _, tag in Enum.DeveloperMemoryTag:GetEnumItems() do
				local ok, mb = pcall(Stats.GetMemoryUsageMbForTag, Stats, tag)
				if ok and mb >= 3 then
					table.insert(tags, { tag.Name, mb })
				end
			end
			table.sort(tags, function(a, b) return a[2] > b[2] end)
			for i, t in tags do tags[i] = string.format("%s %.0f", t[1], t[2]) end
			local counts, all = {}, 0
			for _, top in { workspace, game:GetService("ReplicatedStorage"), game:GetService("Players"), game:GetService("SoundService"), game:GetService("Lighting") } do
				for _, c in top:GetChildren() do
					local n = #c:GetDescendants()
					all += n + 1
					local key = `{top.Name}.{c.Name}`
					counts[key] = (counts[key] or 0) + n + 1
				end
			end
			local kinds, bank = {}, game:GetService("ReplicatedStorage"):FindFirstChild("CorpseMeshes")
			for _, d in if bank then bank:GetDescendants() else {} do
				kinds[d.ClassName] = (kinds[d.ClassName] or 0) + 1
			end
			if bank and who == "server" then print("MEMKIND", "triangles read and kept", _G.bakeTris or 0, "ramps", (function() local n, f = 0, workspace:FindFirstChild("Mounds", true) if f then n = #f:GetChildren() end return n end)(), #bank:GetChildren(), game:GetService("HttpService"):JSONEncode(kinds)) end
			local rows = {}
			for k, n in counts do
				if n >= 300 then table.insert(rows, { k, n }) end
			end
			table.sort(rows, function(a, b) return a[2] > b[2] end)
			for i, r in rows do rows[i] = r[1] .. " " .. r[2] end
			print(string.format("MEMPROF %s total %.0fMB lua %.0fMB instances %d found %d | %s | %s", who, Stats:GetTotalMemoryUsageMb(), gcinfo() / 1024, Stats.InstanceCount, all, table.concat(tags, ", "), table.concat(rows, ", ", 1, math.min(14, #rows))))
			task.wait(20)
		end
	end)
end
