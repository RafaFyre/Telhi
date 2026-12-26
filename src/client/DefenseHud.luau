local input=game:GetService("UserInputService")
local remote=game:GetService("ReplicatedStorage"):WaitForChild("Defense")
local player=game:GetService("Players").LocalPlayer

return function(hud)
	local function label(y)
		local l=Instance.new("TextLabel")
		l.Size=UDim2.new(1,0,0,18)
		l.Position=UDim2.fromOffset(0,y)
		l.BackgroundColor3=Color3.fromRGB(12,14,16)
		l.BorderSizePixel=0
		l.TextColor3=Color3.new(1,1,1)
		l.Font=Enum.Font.BuilderSansBold
		l.TextSize=11
		l.Text=""
		l.Parent=hud
		return l
	end
	local track=label(-20)
	local fill=Instance.new("Frame")
	fill.BorderSizePixel=0
	fill.Size=UDim2.fromScale(0,1)
	fill.BackgroundColor3=Color3.fromRGB(160,104,44)
	fill.Parent=track
	local status=label(-20)
	status.BackgroundTransparency=1
	status.ZIndex=3
	local warning=label(-40)
	warning.BackgroundColor3=Color3.fromRGB(153,39,24)
	warning.Text="INCOMING MELEE"
	local result=label(-60)
	result.TextColor3=Color3.fromRGB(235,190,100)
	warning.Visible=false
	result.Visible=false
	local function attach(c)
		local h=c:WaitForChild("Humanoid")
		local function update()
			if c~=player.Character then return end
			local n=h:GetAttribute("Poise") or 0
			fill.Size=UDim2.fromScale(n/100,1)
			status.Text=string.format("%s   POISE %d   V  DODGE %d/5",if h:GetAttribute("Guarding") then "GUARDING" else "G  BLOCK",n,h:GetAttribute("Dodges") or 5)
		end
		for _,attr in {"Guarding","Poise","Dodges"} do
			h:GetAttributeChangedSignal(attr):Connect(update)
		end
		update()
	end
	player.CharacterAdded:Connect(attach)
	if player.Character then task.spawn(attach,player.Character) end
	local expiry={}
	remote.OnClientEvent:Connect(function(message,value)
		local incoming=message=="Incoming"
		local l=if incoming then warning else result
		if not incoming then l.Text=message end
		l.Visible=true
		local token={}
		expiry[l]=token
		task.delay(if incoming then math.max(0,value-workspace:GetServerTimeNow()) else value or 0.75,function()
			if expiry[l]==token then l.Visible=false end
		end)
	end)
	local holding=false
	local function release()
		if holding then holding=false remote:FireServer("Release") end
	end
	input.WindowFocusReleased:Connect(release)
	hud:GetPropertyChangedSignal("Visible"):Connect(function()
		if not hud.Visible then release() end
	end)
	input.InputEnded:Connect(function(i)
		if i.KeyCode==Enum.KeyCode.G then release() end
	end)
	input.InputBegan:Connect(function(i,used)
		if used or not hud.Visible then return end
		if i.KeyCode==Enum.KeyCode.G then
			holding=true
			remote:FireServer("Block")
		elseif i.KeyCode==Enum.KeyCode.V then
			local k=Enum.KeyCode
			local function down(a,b)
				return if input:IsKeyDown(a) or input:IsKeyDown(b) then 1 else 0
			end
			local x=down(k.Right,k.D)-down(k.Left,k.A)
			local z=down(k.Up,k.W)-down(k.Down,k.S)
			local right=workspace.CurrentCamera.CFrame.RightVector*Vector3.new(1,0,1)
			if x==0 and z==0 then z=1 end
			if right.Magnitude>0 then remote:FireServer("Dodge",(right*x+Vector3.yAxis:Cross(right)*z).Unit) end
		end
	end)
end
