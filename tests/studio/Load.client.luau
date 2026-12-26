local R=game:GetService("RunService")
if not R:IsStudio() then return end
local V=require(script.Parent:WaitForChild("Client"):WaitForChild("BugView"))
local RS=game:GetService("ReplicatedStorage")
local t,bytes,n,worst=os.clock(),0,0,0
R.PreRender:Connect(function(dt)
 n+=1
 worst=math.max(worst,dt)
 local now=os.clock()
 if now-t>=5 then
  if RS:GetAttribute("StressTest") then
   print(string.format("TELHILOAD client fps %.1f worst %.1fms KBps %.1f rigs %d flips %d",n/(now-t),1000*worst,(V.bytes-bytes)/1024/(now-t),V.rigs,V.flips))
  end
  t,bytes,n,worst=now,V.bytes,0,0
 end
end)

