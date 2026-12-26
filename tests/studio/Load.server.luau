local R = game:GetService("RunService")
if not R:IsStudio() then return end
local S = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")
local Bugs = require(S.Server.Bugs)
local start = os.clock()
repeat task.wait(1) until (Bugs.stash and #game.Players:GetPlayers()>0) or os.clock()-start>90
assert(Bugs.stash, "TELHILOAD no stash")
task.wait(6)
local cap = require(RS.Shared.Config).Bands.liveCap
local peak, over, scheduled, actions, denied, spawns, swaps = #Bugs.list,0,0,0,0,0,0
local function sample()
 peak=math.max(peak,#Bugs.list)
 if #Bugs.list>cap then over+=1 end
end
local wake, spawnBug, sleepNow = Bugs.wake, Bugs.spawn, Bugs.sleepNow
Bugs.wake=function(m,action)
 local ok=wake(m,action)
 if not ok then denied+=1 elseif action then actions+=1 else scheduled+=1 end
 sample()
 return ok
end
Bugs.spawn=function(...)
 local b=spawnBug(...)
 spawns+=1
 sample()
 return b
end
Bugs.sleepNow=function(...)
 swaps+=1
 return sleepNow(...)
end
print("TELHILOAD starting")
S:SetAttribute("Stress",300000)
local t = os.clock()
repeat task.wait(0.2) until RS:GetAttribute("StressTest") or os.clock()-t>45
assert(RS:GetAttribute("StressTest"),"TELHILOAD setup failed")
print("TELHILOAD setup",os.clock()-t,#Bugs.blocks)
local window, frames, worst, zero = os.clock(),0,0,os.clock()
local conn = R.Heartbeat:Connect(function(dt)
 sample()
 frames+=1
 worst=math.max(dt,worst)
 local now=os.clock()
 if now-window>=5 then
  local total,combat=0,0
  for _,k in Bugs.blocks do total+=#k.members if k.fighting then combat+=1 end end
  for _,r in Bugs.regiments do total+=r.count end
  print(string.format("TELHILOAD server %.1fs fps %.1f worst %.1fms troops %d blocks %d fighting %d live %d regiments %d",now-zero,frames/(now-window),worst*1000,total,#Bugs.blocks,combat,#Bugs.list,#Bugs.regiments))
  window,frames,worst=now,0,0
 end
end)
task.wait(65)
conn:Disconnect()
Bugs.wake, Bugs.spawn, Bugs.sleepNow = wake, spawnBug, sleepNow
print(string.format("TELHILOAD population peak %d overSamples %d scheduled %d ability %d denied %d spawns %d immediateSleeps %d",peak,over,scheduled,actions,denied,spawns,swaps))
if #Bugs.blocks > 10000 then
 local before = os.clock()
 local snapshot = Bugs.all()
 print(string.format("TELHILOAD snapshot %d entries %.2fms",#snapshot,(os.clock()-before)*1000))
end
print("TELHILOAD complete")
S:SetAttribute("Stress",0)
