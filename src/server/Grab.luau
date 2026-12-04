-- Grabbing someone, carrying them, struggling free, and throwing them out of the front door.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local State = require(script.Parent.State)
local House = require(script.Parent.House)
local Copies = require(script.Parent.Copies)

local Grab = {}

-- carried body lies across the grabber's shoulders
local CARRY = CFrame.new(0.4, 1.9, 0.6) * CFrame.Angles(0, math.pi / 2, math.pi / 2)

type Carry = {
	model: Model,
	root: BasePart,
	weld: WeldConstraint,
	player: Player?,
	presses: number,
	breakAt: number,
	nextNoise: number,
	saved: { [BasePart]: { any } },
}

local carries: { [Player]: Carry } = {}
local carriedBy: { [Model]: Player } = {}
local lastPress: { [Player]: number } = {}

local function hum(model: Model): Humanoid?
	return model:FindFirstChildOfClass("Humanoid")
end

function Grab.isCarried(model: Model): boolean
	return carriedBy[model] ~= nil
end

function Grab.release(grabber: Player, how: string, place: CFrame?)
	local c = carries[grabber]
	if not c then
		return
	end
	carries[grabber] = nil
	carriedBy[c.model] = nil
	c.weld:Destroy()
	for part, saved in c.saved do
		if part.Parent then
			part.CollisionGroup = saved[1]
			part.Massless = saved[2]
		end
	end
	local th = hum(c.model)
	if th then
		th.PlatformStand = false
	end
	local groot = State.root(grabber)
	if c.model.Parent then
		local where = place
		if not where and groot then
			where = groot.CFrame * CFrame.new(0, 0, -3.5)
		end
		if where then
			c.model:PivotTo(where)
			c.root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	grabber:SetAttribute("Carrying", false)
	local gh = State.humanoid(grabber)
	if gh then
		gh.WalkSpeed = Config.WALK_SPEED
	end
	if c.player then
		c.player:SetAttribute("Carried", false)
	else
		Copies.setCarried(c.model, false)
	end
	if how == "broke" then
		State.sfx("thud", groot, 1)
		if gh then
			gh.WalkSpeed = 0
			task.delay(1.3, function()
				if gh.Parent and not grabber:GetAttribute("Carrying") then
					gh.WalkSpeed = Config.WALK_SPEED
				end
			end)
		end
		State.notice(grabber, "h_broke_free")
		if c.player then
			State.notice(c.player, "h_you_broke_free")
		end
	end
end

-- whoever is holding this model lets go (used when a model is removed or someone leaves)
function Grab.releaseModel(model: Model)
	local g = carriedBy[model]
	if g then
		Grab.release(g, "drop")
	end
end

function Grab.releasePlayer(p: Player)
	if carries[p] then
		Grab.release(p, "drop")
	end
	if p.Character then
		Grab.releaseModel(p.Character)
	end
end

function Grab.tryGrab(player: Player, model: Model)
	if State.get("Phase") ~= "Night" then
		return
	end
	if State.life(player) ~= "Inside" or carries[player] or player:GetAttribute("Carried") then
		return
	end
	if carriedBy[model] or model == player.Character then
		return
	end
	local groot = State.root(player)
	local troot = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local th = hum(model)
	if not groot or not troot or not th or th.Health <= 0 then
		return
	end
	if (groot.Position - troot.Position).Magnitude > 10 then
		return
	end
	local tp = Players:GetPlayerFromCharacter(model)
	if tp then
		if State.life(tp) ~= "Inside" or carries[tp] then
			return
		end
	else
		local rec = Copies.byModel(model)
		if not rec or rec.state == "Gone" or rec.state == "Taking" or rec.state == "Knock" then
			return
		end
		Copies.setCarried(model, true)
	end
	local saved = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			saved[d] = { d.CollisionGroup, d.Massless }
			d.CollisionGroup = "Carried"
			d.Massless = true
		end
	end
	th.PlatformStand = true
	troot.CFrame = groot.CFrame * CARRY
	local w = Instance.new("WeldConstraint")
	w.Name = "CarryWeld"
	w.Part0 = groot
	w.Part1 = troot
	w.Parent = groot
	local now = os.clock()
	carries[player] = {
		model = model,
		root = troot,
		weld = w,
		player = tp,
		presses = 0,
		breakAt = tp and math.huge or now + Config.COPY_BREAK_FREE[1] + math.random() * (Config.COPY_BREAK_FREE[2] - Config.COPY_BREAK_FREE[1]),
		nextNoise = now + 1.5,
		saved = saved,
	}
	carriedBy[model] = player
	player:SetAttribute("Carrying", true)
	if tp then
		tp:SetAttribute("Carried", true)
	end
	local gh = State.humanoid(player)
	if gh then
		gh.WalkSpeed = Config.CARRY_SPEED
	end
	State.sfx("grab", groot, 1)
end

function Grab.throwOut(player: Player)
	local c = carries[player]
	if not c or State.life(player) ~= "Inside" then
		return
	end
	local groot = State.root(player)
	if not groot or (groot.Position - State.insideSpot().Position).Magnitude > 12 then
		return
	end
	if not House.openDoor(2.4) then
		return
	end
	task.wait(0.6)
	if carries[player] ~= c then
		return
	end
	local model = c.model
	local out = State.outsideSpot() * CFrame.new(math.random(-15, 15) / 10, 0.8, 3.5)
	Grab.release(player, "thrown", out)
	State.sfx("thud", out.Position, 1)
	local tp = c.player
	if tp then
		State.setLife(tp, "Outside")
		pcall(function()
			c.root.AssemblyLinearVelocity = Vector3.new(0, 12, 26)
		end)
		State.notice(tp, "h_outside")
		State.notice(State.humans("Inside"), "h_thrown_human")
		House.broadcastCount()
	else
		Copies.reveal(model, out * CFrame.new(0, -3, 0))
		State.notice(nil, "h_thrown_copy")
	end
end

function Grab.attach(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or root:FindFirstChild("GrabPrompt") then
		return
	end
	local p = Instance.new("ProximityPrompt")
	p.Name = "GrabPrompt"
	p.ActionText = "p_grab"
	p.ObjectText = ""
	p:SetAttribute("LabelKey", "p_grab")
	p.HoldDuration = 0.45
	p.MaxActivationDistance = 8
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	p.Parent = root
	p.Triggered:Connect(function(player)
		Grab.tryGrab(player, model)
	end)
end

-- copies fight to get loose; people mash a button
function Grab.update()
	local now = os.clock()
	for grabber, c in carries do
		if not c.model.Parent or not grabber.Parent or not State.root(grabber) then
			Grab.release(grabber, "drop")
		elseif not c.player then
			if now >= c.nextNoise then
				c.nextNoise = now + 1.2 + math.random()
				State.sfx("breath", c.root, 0.7, 0.9 + math.random() * 0.3)
			end
			if now >= c.breakAt then
				Grab.release(grabber, "broke")
			end
		end
	end
end

function Grab.init()
	Net.get("Struggle").OnServerEvent:Connect(function(p)
		if not p:GetAttribute("Carried") or not p.Character then
			return
		end
		local now = os.clock()
		if now - (lastPress[p] or 0) < 0.06 then
			return
		end
		lastPress[p] = now
		local g = carriedBy[p.Character]
		local c = g and carries[g]
		if not c then
			p:SetAttribute("Carried", false)
			return
		end
		c.presses += 1
		if c.presses >= Config.STRUGGLE_PRESSES then
			Grab.release(g :: Player, "broke")
		end
	end)
	House.onThrowPrompt = Grab.throwOut
end

return Grab
