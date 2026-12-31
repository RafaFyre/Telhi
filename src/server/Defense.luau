local Players = game:GetService("Players")
local remote = require(script.Parent.Remote)("Defense")
local HeroBody = require(script.Parent.HeroBody)
local execute = require(script.Parent.Remote)("Execute")
local Rules = require(game:GetService("ReplicatedStorage").Shared.Rules)
local Progress = require(script.Parent.Progress)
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

-- Staggers `b`, open to an execution (Execute.luau) for OPEN seconds. For the first GRACE of them nothing hurts it, so the
-- rest of the blow, or of a burst, doesn't kill it before anyone can.
Defense.TOUGH = 60 -- full health from which an enemy is a tough one
local OPEN, GRACE, WORN = 4, 0.6, 1/3 -- WORN: the share of its health a player has to wear it down to
function Defense.open(b)
	local now=os.clock()
	b.open,b.spared,b.stun=now+OPEN,now+GRACE,math.max(b.stun or 0,now+OPEN)
	execute:FireAllClients("Open",b.id,OPEN)
end

-- A parried attacker can't strike with melee for LOCK seconds, long enough to strike back at; they can still block, dodge and parry that.
-- On the Humanoid, in server time, so the player's own client holds its swings too (Hero.client).
Defense.LOCK = 1
function Defense.disarmed(h)
	return workspace:GetServerTimeNow()<(h:GetAttribute("NoMelee") or 0)
end
-- A hero's melee blow: passes on what it dealt, and disarms the one whose root it came from if it was parried.
function Defense.blow(root,dealt,parried)
	local h=parried and root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if h then
		h:SetAttribute("NoMelee",workspace:GetServerTimeNow()+Defense.LOCK)
		local p=Players:GetPlayerFromCharacter(root.Parent)
		if p then remote:FireClient(p,"PARRIED",Defense.LOCK) end
	end
	return dealt
end

-- Puts a hero's guard down.
function Defense.lower(h)
	state(h).guard=false
	h:SetAttribute("Guarding",false)
end

-- A block parries for its first PARRY seconds. If nothing struck in them, no block parries again for MISS seconds.
local PARRY, MISS = 0.3, 1
remote.OnServerEvent:Connect(function(p,key,dir)
	local c = p.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local root = c and c:FindFirstChild("HumanoidRootPart")
	if not h or not root or h.Health <= 0 then return end
	local s = state(h)
	if key=="Release" then
		Defense.lower(h)
		return
	end
	if not p:GetAttribute("Mode") or Defense.stunned(p) then return end
	local now=os.clock()
	if key=="Block" and not s.guard then
		s.guard=true
		h:SetAttribute("Guarding",true)
		if now>=s.ready then
			s.parry=now+PARRY
			s.ready=s.parry+MISS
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

-- How much of a shot's posture damage, and of its stun on a bug (Bugs, impact), counts: a tenth for a bullet, unless it's a Heavy Bullet; all of it for shells, bombs and lightning.
function Defense.bullet(s)
	return if s.heavyBullet or s.lob or s.bolt or (s.splash or 0)>0 then 1 else 0.1
end

-- Whether it took the hit, and whether that was a parry.
-- posture (optional): the share of the usual posture damage a blocked hit does (Defense.bullet).
function Defense.absorb(h,damage,stagger,posture)
	local s=states[h]
	local now=os.clock()
	if not s or now<s.broken or damage<=0 or h:GetAttribute("Downed") then return false end
	local p=h.Parent and Players:GetPlayerFromCharacter(h.Parent)
	if not p then return false end
	if now<=s.parry then
		s.parry,s.ready=0,0
		poise(h,s,s.poise-25)
		HeroBody.parry(h.Parent)
		remote:FireClient(p,"PARRY")
		return true,true
	elseif now<=s.dodge then
		s.dodge=0
		if s.spent then stacks(h,s,math.min(5,s.stacks+1)) end
		poise(h,s,s.poise-25)
		remote:FireClient(p,"PERFECT DODGE")
	elseif s.guard then
		poise(h,s,s.poise+math.max(20,100*damage/h.MaxHealth)*(posture or 1))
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

function Defense.strike(hit,p,b,damage,ap,from,heft,gore)
	if p and not b.training and b.hp>0 then
		if math.random()<0.1 then
			damage*=2
			remote:FireClient(p,"CRITICAL")
		end
		-- Worn down, it staggers, once. A tough one does even if the blow would have killed it.
		local dealt=Rules.damage(damage,ap,b.stats.light,b.stats.heavy)
		if b.live and not b.worn and not b.stats.girth and os.clock()>=(b.spared or 0) and b.hp-dealt<=b.stats.hp*WORN and (b.hp>dealt or b.stats.hp>=Defense.TOUGH) then
			b.worn,b.hp=true,math.max(b.hp,dealt+1)
			dealt=Defense.mark(p,b,hit(b,damage,ap,from,heft,gore))
			if b.hp>0 and dealt>0 then Defense.open(b) end
			return dealt
		end
	end
	return Defense.mark(p,b,hit(b,damage,ap,from,heft,gore))
end

-- Tells player `p` that they hit `b` for `dealt`, or killed it (and passes on whether it was parried), once a frame however many one blow strikes: DefenseHud's hitmarker.
local marks = {}
function Defense.mark(p,b,dealt,parried)
	if p and dealt>0 then
		if b.guise then HeroBody.credit(b.guise.hum,function() Defense.mark(p,{hp=0,stats=b.stats},1) end) end -- a hero dies later (HeroBody.hurt)
		if b.hp<=0 and b.hp+dealt>0 then Progress.kill(p,b) end -- not a hit on one already dead this tick
		if not marks[p] then
			task.defer(function()
				local kind=marks[p]
				marks[p]=nil
				if p.Parent then remote:FireClient(p,kind) end
			end)
		end
		marks[p]=if b.hp<=0 or marks[p]=="Kill" then "Kill" else "Hit"
	end
	return dealt,parried
end
return Defense
