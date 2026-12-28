local Players = game:GetService("Players")
local remote = require(script.Parent.Remote)("Defense")
local HeroBody = require(script.Parent.HeroBody)
local Defense = {}
local states = setmetatable({}, {__mode="k"})
local function state(h)
	if not states[h] then
		states[h] = {poise=0, stacks=5, nextStack=0, parry=0, dodge=0, threat=0, ready=0, dash=0, broken=0}
	end
	return states[h]
end

local function poise(h,s,value)
	s.poise = math.clamp(value,0,100)
	h:SetAttribute("Poise",s.poise)
end

local function stacks(h,s,n)
	s.stacks = n
	h:SetAttribute("Dodges",n)
end

function Defense.stunned(p)
	local h = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	return h and os.clock() < (h:GetAttribute("StunUntil") or 0)
end

function Defense.projectile(h,time)
	if time<=1 and h.Parent and Players:GetPlayerFromCharacter(h.Parent) then
		local s=state(h)
		s.shot=os.clock()+time
	end
end

function Defense.warn(h,at)
	local p = h.Parent and Players:GetPlayerFromCharacter(h.Parent)
	if not p then return end
	state(h).threat = at
	remote:FireClient(p,"Incoming",workspace:GetServerTimeNow()+1)
end

remote.OnServerEvent:Connect(function(p,key,dir)
	local c = p.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart")
	if not h or not root or h.Health <= 0 then return end
	local s = state(h)
	if key=="Release" then
		s.guard=false
		h:SetAttribute("Guarding",false)
		return
	end
	if not p:GetAttribute("Mode") or Defense.stunned(p) then return end
	local now=os.clock()
	if key=="Block" and not s.guard then
		s.guard=true
		h:SetAttribute("Guarding",true)
		if now>=s.ready then
			s.ready=now+1
			s.parry=s.ready
			s.dodge=0
		end
	elseif key=="Dodge" and now>=s.dash and typeof(dir)=="Vector3" and dir.Magnitude<=1.01 then
		local perfect=s.threat>=now or (s.shot or 0)>=now
		if not perfect and s.stacks==0 then return end
		if perfect then s.threat,s.shot=0,0 end
		s.dash=now+0.25
		s.parry=0
		s.dodge=now+1
		s.spent=not perfect
		if not perfect then
			if s.stacks==5 then s.nextStack=now+3 end
			stacks(h,s,s.stacks-1)
		end
		local v=if perfect then root.CFrame.RightVector else dir
		v=Vector3.new(v.X,0,v.Z)
		if v.Magnitude<0.01 then v=-Vector3.zAxis end
		local force=Instance.new("BodyVelocity")
		force.MaxForce=Vector3.new(1,0,1)*root.AssemblyMass*1800
		force.Velocity=v.Unit*(if perfect then 10 else 68)
		force.Parent=root
		game:GetService("Debris"):AddItem(force,0.16)
	end
end)

function Defense.absorb(h,damage,stagger)
	local s=states[h]
	local now=os.clock()
	if not s or now<s.broken or damage<=0 then return false end
	local p=h.Parent and Players:GetPlayerFromCharacter(h.Parent)
	if not p then return false end
	if now<=s.parry then
		s.parry,s.ready=0,0
		poise(h,s,s.poise-25)
		HeroBody.parry(h.Parent)
		remote:FireClient(p,"PARRY")
	elseif now<=s.dodge then
		s.dodge=0
		if s.spent then stacks(h,s,math.min(5,s.stacks+1)) end
		poise(h,s,s.poise-25)
		remote:FireClient(p,"PERFECT DODGE")
	elseif s.guard then
		poise(h,s,s.poise+math.max(20,100*damage/h.MaxHealth))
		if s.poise>=100 then
			s.broken=now+2
			s.guard=false
			h:SetAttribute("Guarding",false)
			stagger(h,2)
			remote:FireClient(p,"GUARD BROKEN",2)
		end
	else
		return false
	end
	return true
end

task.spawn(function()
	while task.wait(0.2) do
		local now=os.clock()
		for h,s in states do
			if not h.Parent or h.Health<=0 then
				states[h]=nil
			else
				if s.poise>0 and now>=s.broken then poise(h,s,s.poise-2) end
				if s.stacks<5 and now>=s.nextStack then
					stacks(h,s,s.stacks+1)
					s.nextStack+=3
				end
			end
		end
	end
end)

function Defense.strike(hit,p,b,damage,ap,from,heft)
	if p and not b.training and b.hp>0 then
		if not b.stats.static and b.hp<=b.stats.hp*0.2 then
			damage,ap=b.hp,math.huge
			remote:FireClient(p,"EXECUTION")
		elseif math.random()<0.1 then
			damage*=2
			remote:FireClient(p,"CRITICAL")
		end
	end
	return Defense.mark(p,b,hit(b,damage,ap,from,heft))
end

-- Tells player `p` that they hit `b` for `dealt`, or killed it, once a frame however many one blow strikes: DefenseHud's hitmarker.
local marks = {}
function Defense.mark(p,b,dealt)
	if p and dealt>0 then
		if not marks[p] then
			task.defer(function()
				local kind=marks[p]
				marks[p]=nil
				if p.Parent then remote:FireClient(p,kind) end
			end)
		end
		marks[p]=if b.hp<=0 or marks[p]=="Kill" then "Kill" else "Hit"
	end
	return dealt
end
return Defense
