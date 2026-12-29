local R=game:GetService("RunService")
if not R:IsStudio() then return end
local V=require(script.Parent:WaitForChild("Client"):WaitForChild("BugView"))
local RS=game:GetService("ReplicatedStorage")
local surfaces=require(RS.Shared.Surfaces)
local gui=game.Players.LocalPlayer:WaitForChild("PlayerGui")
local original
R:BindToRenderStep("ProfileBattle",Enum.RenderPriority.Last.Value+10,function()
 local front=RS:GetAttribute("ProfileFront")
 if not front then return end
 local menu=gui:FindFirstChild("MainMenu")
 local camera=workspace.CurrentCamera
 if not RS:GetAttribute("StressTest") then
  if original then
   camera.CameraType,camera.CFrame,camera.Focus=original.kind,original.cf,original.focus
   if menu and original.menu then menu.Enabled=true end
   original=nil
  end
  return
 end
 original=original or {kind=camera.CameraType,cf=camera.CFrame,focus=camera.Focus}
 if menu and menu.Enabled then original.menu=true; menu.Enabled=false end
 camera.CameraType=Enum.CameraType.Scriptable
 if RS:GetAttribute("ProfileClose") then
  front=Vector3.new(front.X,surfaces.ground(front.X,front.Z)+3,front.Z)
  camera.CFrame=CFrame.lookAt(front+Vector3.new(-12,3,7),front)
 else
  camera.CFrame=CFrame.lookAt(front+Vector3.new(40,125,116),front)
 end
 camera.Focus=CFrame.new(front)
end)
local t,bytes,n,worst=os.clock(),0,0,0
R.PreRender:Connect(function(dt)
 n+=1
 worst=math.max(worst,dt)
 local now=os.clock()
 if now-t>=5 then
  if RS:GetAttribute("StressTest") then
   if RS:GetAttribute("ProfileFront") then
    local rows,visible,blocks=0,0,0
    for _,b in V.blocks do
     if #b.rows>0 then blocks+=1 end
     for _,row in b.rows do
      rows+=1
      local _,inside=workspace.CurrentCamera:WorldToViewportPoint(row.part.Position)
      if inside then visible+=1 end
     end
    end
    print("BATTLEVIEW rows",rows,"in viewport",visible,"blocks drawn",blocks)
    if V.profilePosed then print("RIGVIEW posed",V.profilePosed,"in viewport",V.profileVisible,"parts",V.profileParts) end
   end
   print(string.format("TELHILOAD client fps %.1f worst %.1fms KBps %.1f rigs %d flips %d",n/(now-t),1000*worst,(V.bytes-bytes)/1024/(now-t),V.rigs,V.flips))
  end
  t,bytes,n,worst=now,V.bytes,0,0
 end
end)

