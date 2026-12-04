-- The copies: things wearing someone's avatar. They knock like people, walk around the house
-- like people, follow whoever is alone, and when their time is up they take someone.
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local State = require(script.Parent.State)
local House = require(script.Parent.House)

local Copies = {}

-- wired up by Main
Copies.onTake = nil :: ((Player, Model?) -> ())?
Copies.attachGrab = nil :: ((Model) -> ())?
Copies.onRemove = nil :: ((Model) -> ())?

local ANIM = {
	idle = "rbxassetid://507766666",
	walk = "rbxassetid://507777826",
}
local AGENT = { AgentRadius = 1.6, AgentHeight = 5.5, AgentCanJump = false, WaypointSpacing = 4 }

local nodes: { BasePart } = {}
local night = 1
local nextCopyAt = math.huge
local nextReplaceAt = math.huge
local running = false

type Rec = {
	model: Model,
	hum: Humanoid,
	root: BasePart,
	victim: Player,
	state: string,
	t0: number,
	deadline: number,
	nextKnock: number,
	waitUntil: number,
	goal: Vector3?,
	waypoints: { any }?,
	wp: number,
	token: number,
	lastPos: Vector3,
	lastMove: number,
	repathAt: number,
	target: Player?,
	followUntil: number,
	alone: { [Player]: number },
}

-- ------------------------------------------------------------------ helpers

local function misspell(name: string): string
	local cps = {}
	for _, c in utf8.codes(name) do
		table.insert(cps, c)
	end
	local n = #cps
	if n < 3 then
		table.insert(cps, cps[n] or 65)
	else
		local i = math.random(2, n - 1)
		if cps[i] == cps[i + 1] then
			table.remove(cps, i)
		else
			cps[i], cps[i + 1] = cps[i + 1], cps[i]
		end
	end
	return utf8.char(table.unpack(cps))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function rootOf(p: Player): BasePart?
	return State.root(p)
end

local function setPath(rec: Rec, goal: Vector3)
	rec.goal = goal
	rec.waypoints = nil
	rec.token += 1
	local token = rec.token
	local from = rec.root.Position
	task.spawn(function()
		local path = PathfindingService:CreatePath(AGENT)
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		if token ~= rec.token then
			return
		end
		if ok and path.Status == Enum.PathStatus.Success then
			rec.waypoints = path:GetWaypoints()
			rec.wp = 2
		else
			rec.waypoints = { { Position = goal } }
			rec.wp = 1
		end
		rec.lastMove = os.clock()
	end)
end

-- walks along the current path; returns true when it has arrived
local function stepPath(rec: Rec): boolean
	local wps = rec.waypoints
	if not wps then
		return false
	end
	local wp = wps[rec.wp]
	if not wp then
		return true
	end
	local pos = rec.root.Position
	if flat(wp.Position - pos).Magnitude < 2.4 then
		rec.wp += 1
		wp = wps[rec.wp]
		if not wp then
			rec.hum:MoveTo(pos)
			return true
		end
	end
	rec.hum:MoveTo(wp.Position)
	-- stuck? try again from here
	if (pos - rec.lastPos).Magnitude > 0.6 then
		rec.lastPos = pos
		rec.lastMove = os.clock()
	elseif os.clock() - rec.lastMove > 2.2 and rec.goal then
		rec.lastMove = os.clock()
		setPath(rec, rec.goal)
	end
	return false
end

local function stop(rec: Rec)
	rec.token += 1
	rec.waypoints = nil
	rec.goal = nil
	rec.hum:MoveTo(rec.root.Position)
end

local function animate(model: Model, hum: Humanoid)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	local function load(id: string): AnimationTrack
		local a = Instance.new("Animation")
		a.AnimationId = id
		a.Parent = model
		return (animator :: Animator):LoadAnimation(a)
	end
	local ok, idle, walk = pcall(function()
		return load(ANIM.idle), load(ANIM.walk)
	end)
	if not ok then
		return
	end
	idle.Looped = true
	walk.Looped = true
	idle:Play()
	hum.Running:Connect(function(speed)
		if speed > 0.6 then
			if not walk.IsPlaying then
				walk:Play(0.15)
			end
			walk:AdjustSpeed(speed / 14)
		elseif walk.IsPlaying then
			walk:Stop(0.2)
		end
	end)
end

local function humanoidDescription(victim: Player): HumanoidDescription
	local d = State.descriptions[victim.UserId]
	if d then
		return d:Clone()
	end
	local ok, got = pcall(function()
		return Players:GetHumanoidDescriptionFromUserIdAsync(math.max(victim.UserId, 1))
	end)
	if ok and got then
		return got
	end
	return Instance.new("HumanoidDescription")
end

-- ------------------------------------------------------------------ spawn / remove

function Copies.spawn(victim: Player, cf: CFrame, state: string): Rec?
	local desc = humanoidDescription(victim)
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		warn("[SKIN] could not build a copy:", model)
		return nil
	end
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	if not hum or not root then
		model:Destroy()
		return nil
	end
	local old = model:FindFirstChild("Animate")
	if old then
		old:Destroy()
	end
	local tell = State.get("Tell")
	model.Name = victim.Name
	hum.DisplayName = tell == "name" and misspell(victim.DisplayName) or victim.DisplayName
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.NameDisplayDistance = 60
	hum.WalkSpeed = Config.WALK_SPEED
	hum.UseJumpPower = true
	hum.JumpPower = 0
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	if tell == "tall" then
		pcall(function()
			model:ScaleTo(1.08)
		end)
	end
	if tell == "shadow" then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.CastShadow = false
			end
		end
	end
	-- what the client needs to draw tonight's tell (footsteps, stare, flicker)
	model:SetAttribute("Quiet", tell == "silent")
	model:SetAttribute("Stare", tell == "stare")
	model:SetAttribute("Flicker", tell == "flicker")
	model:PivotTo(cf)
	model.Parent = Workspace
	pcall(function()
		root:SetNetworkOwner(nil)
	end)
	animate(model, hum)
	local now = os.clock()
	local rec: Rec = {
		model = model,
		hum = hum,
		root = root,
		victim = victim,
		state = state,
		t0 = now,
		deadline = now + Config.COPY_DEADLINE[night],
		nextKnock = now + 1.5,
		waitUntil = now + math.random(10, 30) / 10,
		goal = nil,
		waypoints = nil,
		wp = 1,
		token = 0,
		lastPos = root.Position,
		lastMove = now,
		repathAt = 0,
		target = nil,
		followUntil = 0,
		alone = {},
	}
	State.copies[model] = rec
	if Copies.attachGrab then
		Copies.attachGrab(model)
	end
	return rec
end

local function remove(rec: Rec)
	if State.copies[rec.model] == nil then
		return
	end
	State.copies[rec.model] = nil
	rec.state = "Gone"
	rec.token += 1
	if Copies.onRemove then
		Copies.onRemove(rec.model)
	end
	rec.model:Destroy()
end

local function feet(rec: Rec): CFrame
	local cf = rec.root.CFrame
	return CFrame.new(cf.Position - Vector3.new(0, rec.hum.HipHeight + rec.root.Size.Y / 2, 0)) * cf.Rotation
end

-- thrown out of the door: it stops pretending
function Copies.reveal(model: Model, at: CFrame?)
	local rec = State.copies[model]
	if not rec then
		return
	end
	local cf = at or feet(rec)
	Net.get("Scare"):FireAllClients("reveal", cf)
	State.sfx("reveal", cf.Position, 1)
	task.delay(0.9, function()
		State.sfx("groan", cf.Position, 1)
	end)
	remove(rec)
end

function Copies.clearAll(reveal: boolean)
	local list = {}
	for _, rec in State.copies do
		table.insert(list, rec)
	end
	for _, rec in list do
		if reveal and rec.root.Parent then
			Net.get("Scare"):FireAllClients("reveal", feet(rec))
		end
		remove(rec)
	end
	if reveal and #list > 0 then
		State.sfx("reveal", nil, 0.8)
	end
end

function Copies.byModel(model: Model): Rec?
	return State.copies[model]
end

function Copies.setCarried(model: Model, carried: boolean)
	local rec = State.copies[model]
	if not rec or rec.state == "Gone" then
		return
	end
	if carried then
		stop(rec)
		rec.state = "Carried"
	else
		rec.state = "Wander"
		rec.waitUntil = os.clock() + 0.8
	end
end

function Copies.take(rec: Rec, victim: Player)
	if rec.state == "Gone" or rec.state == "Taking" then
		return
	end
	rec.state = "Taking"
	stop(rec)
	if Copies.onTake then
		Copies.onTake(victim, rec.model)
	end
	task.delay(1.2, function()
		remove(rec)
	end)
end

-- ------------------------------------------------------------------ choosing who to copy

local function pickVictim(): Player?
	local pool = {}
	for _, p in Players:GetPlayers() do
		local l = State.life(p)
		if l == "Inside" then
			table.insert(pool, p)
			table.insert(pool, p) -- people inside are copied more often
		elseif l == "Outside" or l == "Taken" then
			table.insert(pool, p)
		end
	end
	if #pool == 0 then
		return nil
	end
	return pool[math.random(1, #pool)]
end

local function doorCF(): CFrame
	local spot = State.outsideSpot()
	local pos = spot.Position + Vector3.new(math.random(-15, 15) / 10, 0.7, math.random(-5, 5) / 10)
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
end

function Copies.spawnAtDoor(): Rec?
	local v = pickVictim()
	if not v then
		return nil
	end
	return Copies.spawn(v, doorCF(), "Knock")
end

function Copies.spawnInside(cf: CFrame?): Rec?
	local v = pickVictim()
	if not v then
		return nil
	end
	if not cf then
		local n = nodes[math.random(1, #nodes)]
		cf = CFrame.new(n.Position + Vector3.new(0, 0.8, 0))
	end
	return Copies.spawn(v, cf :: CFrame, "Wander")
end

-- from night 4: someone alone is put outside, and a copy carries on as them
function Copies.replace(p: Player): boolean
	local r = rootOf(p)
	local char = p.Character
	if not r or not char then
		return false
	end
	local where = r.CFrame
	local yard = CFrame.new(math.random(-14, 14), 3.6, math.random(30, 42)) * CFrame.Angles(0, math.pi, 0)
	char:PivotTo(yard)
	State.setLife(p, "Outside")
	Net.get("Scare"):FireClient(p, "rewind")
	State.notice(p, "h_outside")
	local rec = Copies.spawn(p, where, "Wander")
	if rec then
		rec.waitUntil = os.clock() + 2.5 -- stands still for a moment, like you did
	end
	House.broadcastCount()
	return true
end

-- ------------------------------------------------------------------ the brain

local function nearestInside(pos: Vector3): (Player?, number)
	local best, bd = nil, math.huge
	for _, p in State.humans("Inside") do
		local r = rootOf(p)
		if r and not p:GetAttribute("Carried") then
			local d = (r.Position - pos).Magnitude
			if d < bd then
				best, bd = p, d
			end
		end
	end
	return best, bd
end

local function wanderGoal(_rec: Rec): Vector3
	local humans = State.humans("Inside")
	local roll = math.random()
	if roll < 0.45 and #humans > 0 then
		-- mingle: go to a spot near someone
		local h = humans[math.random(1, #humans)]
		local r = rootOf(h)
		if r then
			local best, bd = nil, math.huge
			for _, n in nodes do
				local d = (n.Position - r.Position).Magnitude
				if d < bd and d > 4 then
					best, bd = n, d
				end
			end
			if best then
				return best.Position
			end
		end
	end
	local n = nodes[math.random(1, #nodes)]
	return n.Position
end

local function insideTick(rec: Rec, dt: number, now: number)
	local pos = rec.root.Position
	local humans = State.humans("Inside")

	-- alone with someone for too long
	for _, p in humans do
		local r = rootOf(p)
		if r and not p:GetAttribute("Carried") then
			local d = (r.Position - pos).Magnitude
			local alone = d < Config.ALONE_RADIUS
			if alone then
				for _, q in humans do
					local rq = q ~= p and rootOf(q)
					if rq and (rq.Position - r.Position).Magnitude < Config.ALONE_OTHERS then
						alone = false
						break
					end
				end
			end
			if alone then
				rec.alone[p] = (rec.alone[p] or 0) + dt
				if rec.alone[p] >= Config.ALONE_TAKE[night] then
					Copies.take(rec, p)
					return
				end
			else
				rec.alone[p] = 0
			end
		end
	end

	if now >= rec.deadline and rec.state ~= "Hunt" then
		rec.state = "Hunt"
		rec.hum.WalkSpeed = Config.HUNT_SPEED
		rec.target = nil
	end

	if rec.state == "Hunt" then
		local t = rec.target
		local tr = t and rootOf(t)
		if not t or not tr or State.life(t) ~= "Inside" then
			local p = nearestInside(pos)
			rec.target = p
			t = p
			tr = p and rootOf(p)
		end
		if not tr then
			rec.state = "Wander"
			rec.hum.WalkSpeed = Config.WALK_SPEED
			return
		end
		if (tr.Position - pos).Magnitude < 3.8 then
			Copies.take(rec, t :: Player)
			return
		end
		if now >= rec.repathAt then
			rec.repathAt = now + 0.9
			setPath(rec, tr.Position)
		end
		stepPath(rec)
		return
	end

	if rec.state == "Follow" then
		local t = rec.target
		local tr = t and rootOf(t)
		if not tr or now > rec.followUntil or State.life(t :: Player) ~= "Inside" then
			rec.state = "Wander"
			stop(rec)
			rec.waitUntil = now + 1
			return
		end
		local d = (tr.Position - pos).Magnitude
		if d > 6.5 then
			if now >= rec.repathAt then
				rec.repathAt = now + 1.2
				setPath(rec, tr.Position)
			end
			stepPath(rec)
		else
			stop(rec)
			-- turn to face them, like a person would
			local look = flat(tr.Position - pos)
			if look.Magnitude > 0.1 then
				rec.root.CFrame = CFrame.lookAt(pos, pos + look)
			end
		end
		return
	end

	-- Wander
	if rec.goal == nil then
		if now < rec.waitUntil then
			return
		end
		local humansNear = State.humans("Inside")
		if #humansNear > 0 and math.random() < 0.3 then
			rec.state = "Follow"
			rec.target = humansNear[math.random(1, #humansNear)]
			rec.followUntil = now + math.random(8, 18)
			rec.repathAt = 0
			return
		end
		setPath(rec, wanderGoal(rec))
		return
	end
	if stepPath(rec) then
		rec.goal = nil
		rec.waypoints = nil
		rec.waitUntil = now + math.random(15, 55) / 10
	end
end

local function tick(rec: Rec, dt: number, now: number)
	if rec.state == "Carried" or rec.state == "Gone" or rec.state == "Taking" then
		return
	end
	if not rec.root.Parent or rec.hum.Health <= 0 then
		remove(rec)
		return
	end
	if rec.state == "Knock" then
		if now >= rec.nextKnock then
			rec.nextKnock = now + 6.5
			State.sfx("knock", State.door():FindFirstChild("Hinge"), 1)
			State.notice(State.humans("Inside"), "h_knock")
		end
		if House.isDoorOpen() then
			rec.state = "Enter"
			setPath(rec, State.insideSpot().Position)
			return
		end
		if now - rec.t0 > Config.KNOCK_WAIT then
			-- nobody let it in. It finds another way.
			local victim = rec.victim
			remove(rec)
			task.delay(math.random(6, 12), function()
				if running and State.get("Phase") == "Night" and victim.Parent then
					local cf = House.breakWindow()
					if cf then
						Copies.spawn(victim, cf, "Wander")
					end
				end
			end)
		end
		return
	end
	if rec.state == "Enter" then
		local arrived = stepPath(rec)
		if arrived or (State.isInside(rec.root.Position) and now - rec.t0 > 4) or now - rec.lastMove > 8 then
			rec.state = "Wander"
			rec.deadline = now + Config.COPY_DEADLINE[night]
			stop(rec)
			rec.waitUntil = now + 1.5
		end
		return
	end
	insideTick(rec, dt, now)
end

-- ------------------------------------------------------------------ night control

function Copies.beginNight(n: number)
	night = n
	running = true
	local now = os.clock()
	nextCopyAt = now + Config.COPY_FIRST[n]
	nextReplaceAt = n >= Config.REPLACE_FROM_NIGHT and now + math.random(Config.REPLACE_INTERVAL[1], Config.REPLACE_INTERVAL[2]) or math.huge
end

function Copies.endNight()
	running = false
	nextCopyAt = math.huge
	nextReplaceAt = math.huge
end

local function knockingCount(): number
	local n = 0
	for _, rec in State.copies do
		if rec.state == "Knock" then
			n += 1
		end
	end
	return n
end

function Copies.update(dt: number)
	local now = os.clock()
	if running then
		if now >= nextCopyAt then
			nextCopyAt = now + Config.COPY_INTERVAL[night] * (0.8 + math.random() * 0.4)
			if State.copyCount() < Config.MAX_COPIES[night] and knockingCount() == 0 and #State.humans() > 0 then
				Copies.spawnAtDoor()
			end
		end
		if now >= nextReplaceAt then
			nextReplaceAt = now + math.random(Config.REPLACE_INTERVAL[1], Config.REPLACE_INTERVAL[2])
			-- someone alone, not carrying or being carried
			local inside = State.humans("Inside")
			if #inside >= 1 and State.copyCount() < Config.MAX_COPIES[night] + 1 then
				for _, p in inside do
					local r = rootOf(p)
					local lonely = r ~= nil and not p:GetAttribute("Carried") and not p:GetAttribute("Carrying")
					if lonely then
						for _, q in inside do
							local rq = q ~= p and rootOf(q)
							if rq and (rq.Position - (r :: BasePart).Position).Magnitude < 26 then
								lonely = false
								break
							end
						end
					end
					if lonely and #inside > 1 then
						Copies.replace(p)
						break
					end
				end
			end
		end
	end
	local list = {}
	for _, rec in State.copies do
		table.insert(list, rec)
	end
	for _, rec in list do
		tick(rec, dt, now)
	end
end

function Copies.init(map: Model)
	for _, n in map:WaitForChild("CopyNodes"):GetChildren() do
		if n:IsA("BasePart") then
			table.insert(nodes, n)
		end
	end
end

return Copies
