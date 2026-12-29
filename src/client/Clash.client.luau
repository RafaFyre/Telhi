-- Clash's day announcement and general consultation (server-authoritative assignment).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Ui)
local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("ClashGeneral")
local gui=Instance.new("ScreenGui")
gui.Name="ClashHud"; gui.ResetOnSpawn=false; gui.IgnoreGuiInset=true; gui.DisplayOrder=45
gui.Parent=player:WaitForChild("PlayerGui")
local function label(parent,text,size,pos,font)
	local l=Instance.new("TextLabel"); l.BackgroundTransparency=1; l.Size=size; l.Position=pos
	l.Text=text; l.TextColor3=Ui.WHITE; l.TextStrokeTransparency=.5
	l.TextScaled=true; l.TextWrapped=true; l.Font=font or Enum.Font.BuilderSans; l.Parent=parent
	return l
end
local title=label(gui,"",UDim2.fromScale(.92,.1),UDim2.fromScale(.04,.40),Enum.Font.BuilderSansBold)
local dayLabel=label(gui,"",UDim2.fromScale(.6,.045),UDim2.fromScale(.2,.51),Enum.Font.BuilderSansMedium)
for _,l in {title,dayLabel} do l.TextTransparency=1; l.TextStrokeTransparency=1 end
local shown,serial=0,0
local function battleMode()
	local mode=player:GetAttribute("Mode")
	return mode and mode~="ProvingGrounds" and mode~="Revelation" and ReplicatedStorage:GetAttribute("BattleType")=="Clash"
end
local timer=label(gui,"",UDim2.fromScale(.42,.048),UDim2.fromScale(.29,.025),Enum.Font.BuilderSansBold)
timer.Name="DeploymentCountdown"
timer.Visible=false
local limit=Instance.new("UITextSizeConstraint")
limit.MaxTextSize=32
limit.Parent=timer
local bar=Instance.new("Frame")
bar.Name="BattleCountdown"
bar.AnchorPoint=Vector2.new(.5,0)
bar.Position=UDim2.fromScale(.5,.025)
bar.Size=UDim2.new(.36,0,0,20)
bar.BackgroundColor3=Ui.INK
bar.BorderSizePixel=0
bar.Visible=false
bar.Parent=gui
local barEdge=Instance.new("UIStroke");barEdge.Color=Ui.STEEL;barEdge.Parent=bar
local fill=Instance.new("Frame")
fill.BorderSizePixel=0
fill.BackgroundColor3=Color3.fromRGB(160,104,44)
fill.Parent=bar
local timeText=label(bar,"",UDim2.new(1,0,1,-2),UDim2.fromOffset(0,1),Enum.Font.BuilderSansBold)
timeText.ZIndex=2
task.spawn(function()
	while gui.Parent do
		local deadline=ReplicatedStorage:GetAttribute("ClashPhaseEnd")
		local phase=ReplicatedStorage:GetAttribute("ClashPhase")
		local active=battleMode()==true and deadline~=nil
		timer.Visible=active and phase=="Deployment"
		bar.Visible=active and not player:GetAttribute("MapOpen") and phase=="Battle"
		if bar.Visible then
			local remaining=math.max(0,deadline-workspace:GetServerTimeNow())
			local seconds=math.ceil(remaining)
			fill.Size=UDim2.fromScale(math.min(1,remaining/Config.Clash.dayLength),1)
			timeText.Text=string.format("%02d:%02d",seconds//60,seconds%60)
		end
		if timer.Visible then
			local left=math.max(0,math.ceil(deadline-workspace:GetServerTimeNow()))
			timer.Text=string.format("Deployment  %d:%02d",left//60,left%60)
		end
		task.wait(.1)
	end
end)

local function hide()
	serial+=1
	for _,l in {title,dayLabel} do l.TextTransparency=1;l.TextStrokeTransparency=1 end
end
local function announcement(n)
	serial+=1
	local token=serial
	-- Arrival dialogue has priority over the banner; late joins get the current day's title once.
	task.spawn(function()
		while token==serial and battleMode() do
			local char=player.Character
			local hum=char and char:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health>0 and player:GetAttribute("ArrivalComplete") and not player:GetAttribute("Arriving") and not player:GetAttribute("Talking") then break end
			task.wait(.15)
		end
		if token~=serial or not battleMode() then return end
		shown=n
		title.Text=string.upper("The battle for "..(ReplicatedStorage:GetAttribute("BattlePlace") or "the outskirts"))
		dayLabel.Text="DAY "..n
		for _,l in {title,dayLabel} do TweenService:Create(l,TweenInfo.new(1),{TextTransparency=0,TextStrokeTransparency=.45}):Play() end
		task.wait(Config.Clash.titleLength-1)
		if token~=serial then return end
		for _,l in {title,dayLabel} do TweenService:Create(l,TweenInfo.new(1),{TextTransparency=1,TextStrokeTransparency=1}):Play() end
	end)
end
local queued=0
local function update()
	if not battleMode() then shown,queued=0,0;hide();return end
	local n=ReplicatedStorage:GetAttribute("ClashDayStarted") or 0
	if n==0 then shown,queued=0,0;hide();return end
	if n~=shown and n~=queued then queued=n;announcement(n) end
end
for _,attr in {"ClashDayStarted","BattleType"} do ReplicatedStorage:GetAttributeChangedSignal(attr):Connect(update) end
player:GetAttributeChangedSignal("Mode"):Connect(update)
update()

local panel=Ui.plate(gui,UDim2.fromScale(.42,.33),UDim2.fromScale(.29,.34),false)
panel.Visible=false
local heading=label(panel,"",UDim2.fromScale(.84,.16),UDim2.fromScale(.08,.08),Enum.Font.BuilderSansBold)
local plan=label(panel,"",UDim2.fromScale(.9,.42),UDim2.fromScale(.05,.24))
panel:GetPropertyChangedSignal("Visible"):Connect(function()
	player:SetAttribute("ClashConsulting",panel.Visible)
end)
for i,wing in {"Left","Centre","Right"} do
	Ui.button(panel,wing,UDim2.fromScale(.28,.19),UDim2.fromScale(.05+(i-1)*.31,.71),Ui.WHITE,function() remote:FireServer(wing);panel.Visible=false end).Name=wing
end
local close=Instance.new("TextButton");close.Text="×";close.TextScaled=true;close.Size=UDim2.fromScale(.06,.15);close.Position=UDim2.fromScale(.92,.04);close.BackgroundTransparency=1;close.Font=Ui.FONT;close.TextColor3=Ui.WHITE;close.Parent=panel
close.Activated:Connect(function() panel.Visible=false end)
remote.OnClientEvent:Connect(function(wing,tactic,order)
	if not battleMode() then return end
	heading.Text=string.upper(wing.." wing — "..tactic);plan.Text=order.."\nChoose your assignment:";panel.Visible=true
end)
ReplicatedStorage:GetAttributeChangedSignal("ClashPhase"):Connect(function() if ReplicatedStorage:GetAttribute("ClashPhase")~="Deployment" then panel.Visible=false end end)
player:GetAttributeChangedSignal("Mode"):Connect(function() if not battleMode() then panel.Visible=false end end)
