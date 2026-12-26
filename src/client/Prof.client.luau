-- TEMPORARY profiler (lag hunt): client fps, worst frame and instance counts per workspace folder every 5 s. Delete after.
local RunService = game:GetService("RunService")
local frames, worst = 0, 0
local samples = table.create(360)
local acc, peak, start = {}, {}, os.clock()
_G.cprofAdd = function(name: string, t: number)
	peak[name] = math.max(peak[name] or 0, t)
	acc[name] = (acc[name] or 0) + t
end
RunService.PreRender:Connect(function(dt)
	frames += 1
	samples[frames] = dt
	worst = math.max(worst, dt)
end)
while true do
	task.wait(5)
	local now = os.clock()
	local elapsed = now - start
	start = now
	local rows = {}
	-- Counting walks every instance in the workspace, a hitch of its own: only with the attribute ProfDeep (server Prof).
	for _, c in if game:GetService("ReplicatedStorage"):GetAttribute("ProfDeep") then workspace:GetChildren() else {} do
		local n = #c:GetDescendants()
		if n > 200 then
			table.insert(rows, { c.Name, n })
		end
	end
	table.sort(rows, function(a, b)
		return a[2] > b[2]
	end)
	local out = {}
	for i = 1, math.min(8, #rows) do
		table.insert(out, rows[i][1] .. " " .. rows[i][2])
	end
	for k, v in acc do
		table.insert(out, 1, string.format("%s %.1fms/s peak %.1fms", k, v / elapsed * 1000, peak[k] * 1000))
	end
	if frames>0 then
		table.sort(samples)
		table.insert(out,1,string.format("frame p95 %.2fms p99 %.2fms",
			samples[math.ceil(frames*.95)]*1000,samples[math.ceil(frames*.99)]*1000))
	end
	table.clear(samples)
	table.clear(acc)
	table.clear(peak)
	print(string.format("CPROF fps %.0f worst %.0fms mem %dMB | %s", frames / elapsed, worst * 1000, gcinfo() // 1024, table.concat(out, " | ")))
	frames, worst = 0, 0
end
