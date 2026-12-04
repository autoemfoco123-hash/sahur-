-- Being torn in half, seen by everyone else: the Occupant lifts the body, holds it across its
-- two hands like a stick, pulls until it gives, and throws the halves. Blood sprays, runs from
-- both halves and pools on the floor and the walls. All of it is local to each client.
-- Config.GORE = false keeps the grab but the body just vanishes (no blood, nothing torn).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Occupant = require(script.Parent.Occupant)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)

local Gore = {}

local BLOOD = Color3.fromRGB(128, 8, 12)
local BLOOD_DARK = Color3.fromRGB(74, 3, 6)
local FLESH = Color3.fromRGB(166, 56, 64)
local BONE = Color3.fromRGB(226, 214, 188)
local MIST = "rbxasset://textures/particles/smoke_main.dds"

-- where the body's waist sits in the Reach pose (model space, size 1, facing -Z): just under
-- the two hands, so they show gripping the top of the body
local GRIP = Vector3.new(0, 6.0, -7.0)
local REACH_BACK = 7.0

-- the timeline, in seconds
local T_UNFOLD = 0.12
local T_LIFT = 0.3
local T_PULL = 0.45
local T_RIP = 1.3
local T_TEAR_SOUND = T_RIP - 0.5 -- the rip sits 0.5 s into the "tear" clip
local T_FADE = 2.1
local T_GONE = 2.7
local MAX_GAP = 0.9

local BODY_LIFE = 18
local POOL_LIFE = 50
local MAX_POOLS = 140

local folder: Folder
local map: Instance?
local tint: Frame?
local rng = Random.new()
local livePools = 0

-- ------------------------------------------------------------------ small pieces

local function rayParams(): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { map or Workspace.Terrain, Workspace.Terrain }
	return p
end

local function bit(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = 0.18
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function weldTo(root: BasePart, p: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = p
	w.Parent = p
end

-- a cylinder lying between two points
local function span(p: BasePart, a: Vector3, b: Vector3, d: number)
	local len = (b - a).Magnitude
	p.Size = Vector3.new(math.max(len, 0.02), d, d)
	if len > 1e-3 then
		p.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0)
	end
end

local function hideReal(m: Model)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = 1
		elseif d:IsA("Light") or d:IsA("BillboardGui") then
			(d :: any).Enabled = false
		elseif d:IsA("Humanoid") then
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
	end
end

-- ------------------------------------------------------------------ pools and drops

local function pool(pos: Vector3, normal: Vector3, size: number, grow: number)
	if livePools >= MAX_POOLS then
		return
	end
	livePools += 1
	local up = normal.Magnitude > 0.01 and normal.Unit or Vector3.yAxis
	local side = math.abs(up.Y) < 0.9 and Vector3.yAxis or Vector3.xAxis
	local perp = up:Cross(side).Unit
	local other = up:Cross(perp)
	local parts = {}
	local n = size > 1.2 and 4 or (size > 0.6 and 2 or 1)
	for i = 1, n do
		local d = i == 1 and size or size * rng:NextNumber(0.3, 0.65)
		local off = i == 1 and Vector3.zero or (perp * rng:NextNumber(-0.55, 0.55) + other * rng:NextNumber(-0.55, 0.55)) * size
		local p = bit("Pool", Vector3.new(0.04, 0.05, 0.05), i == 1 and BLOOD_DARK or BLOOD, folder)
		p.Shape = Enum.PartType.Cylinder
		p.Reflectance = 0.28
		p.CFrame = CFrame.fromMatrix(pos + off + up * (0.02 + 0.004 * i + rng:NextNumber(0, 0.006)), up, perp)
		TweenService:Create(p, TweenInfo.new(grow, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.04, d, d) }):Play()
		table.insert(parts, p)
	end
	task.delay(POOL_LIFE + rng:NextNumber(0, 6), function()
		for _, p in parts do
			if p.Parent then
				TweenService:Create(p, TweenInfo.new(4), { Transparency = 1 }):Play()
			end
		end
		task.wait(4.2)
		for _, p in parts do
			p:Destroy()
		end
		livePools -= 1
	end)
end

type Drop = { part: BasePart, pos: Vector3, vel: Vector3, t: number, size: number }
local drops: { Drop } = {}
local dropConn: RBXScriptConnection? = nil

local function stepDrops(dt: number)
	local g = Vector3.new(0, -Workspace.Gravity * 0.55, 0)
	local params = rayParams()
	for i = #drops, 1, -1 do
		local d = drops[i]
		d.t += dt
		local nextPos = d.pos + d.vel * dt + g * (0.5 * dt * dt)
		d.vel += g * dt
		local hit = Workspace:Raycast(d.pos, nextPos - d.pos, params)
		if hit or d.t > 3 or not d.part.Parent then
			if hit then
				pool(hit.Position, hit.Normal, d.size * rng:NextNumber(2.4, 5), 0.25)
			end
			d.part:Destroy()
			table.remove(drops, i)
		else
			d.pos = nextPos
			d.part.Position = nextPos
		end
	end
	if #drops == 0 and dropConn then
		dropConn:Disconnect()
		dropConn = nil
	end
end

-- blood flung from `at`: along `dir` (spread a little) or every way upwards
local function spray(at: Vector3, dir: Vector3?, n: number, lo: number, hi: number)
	for _ = 1, n do
		local v: Vector3
		if dir and dir.Magnitude > 0.01 then
			v = (dir.Unit + rng:NextUnitVector() * 0.55).Unit
		else
			local u = rng:NextUnitVector()
			v = Vector3.new(u.X, math.abs(u.Y) * 0.8 + 0.25, u.Z).Unit
		end
		local s = rng:NextNumber(0.14, 0.3)
		local p = bit("Drop", Vector3.one * s, BLOOD, folder)
		p.Shape = Enum.PartType.Ball
		p.Position = at
		table.insert(drops, { part = p, pos = at, vel = v * rng:NextNumber(lo, hi), t = 0, size = s })
	end
	if not dropConn then
		dropConn = RunService.Heartbeat:Connect(stepDrops)
	end
end

-- a red mist coming out of an attachment, pointing along its +Y
local function mist(a: Attachment, spread: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = MIST
	e.Color = ColorSequence.new(Color3.fromRGB(150, 10, 14), Color3.fromRGB(66, 2, 5))
	e.LightEmission = 0
	e.LightInfluence = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.45) })
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.7, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(0.5, 1.1)
	e.Speed = NumberRange.new(4, 11)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Acceleration = Vector3.new(0, -60, 0)
	e.Drag = 0.6
	e.Rotation = NumberRange.new(0, 360)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = a
	return e
end

-- ------------------------------------------------------------------ the body

local LOWER = {
	LowerTorso = true,
	LeftUpperLeg = true,
	LeftLowerLeg = true,
	LeftFoot = true,
	RightUpperLeg = true,
	RightLowerLeg = true,
	RightFoot = true,
	["Left Leg"] = true,
	["Right Leg"] = true,
}

type Body = {
	model: Model,
	upper: BasePart,
	lower: BasePart,
	upperOff: CFrame,
	lowerOff: CFrame,
	waist0: CFrame,
	upperEnd: Vector3, -- the torn ends, in each root's space
	lowerEnd: Vector3,
	width: number,
	depth: number,
}

-- a local copy of the character in its pose of the moment, split at the waist into two
-- pieces that each move as one
local function cloneBody(char: Model): Body?
	local upperName = char:FindFirstChild("UpperTorso") and "UpperTorso" or "Torso"
	if not char:FindFirstChild(upperName) then
		return nil
	end
	local was = char.Archivable
	char.Archivable = true
	local ok, c = pcall(function()
		return char:Clone()
	end)
	char.Archivable = was
	if not ok or not c then
		return nil
	end
	local model = c :: Model
	model.Name = "Torn"
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("ForceField") then
			d:Destroy()
		elseif d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = 0
		end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
		hum.EvaluateStateMachine = false
		hum.PlatformStand = true
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	local upper = model:FindFirstChild(upperName) :: BasePart
	local lower = (model:FindFirstChild("LowerTorso") or model:FindFirstChild("Left Leg")) :: BasePart?
	if not lower then
		model:Destroy()
		return nil
	end
	-- the waist, measured while the joints are still there
	local waistPos: Vector3
	local waist = upper:FindFirstChild("Waist")
	if waist and waist:IsA("Motor6D") and waist.Part0 then
		waistPos = ((waist.Part0 :: BasePart).CFrame * waist.C0).Position:Lerp((upper.CFrame * waist.C1).Position, 0.5)
	else
		waistPos = (upper.CFrame * CFrame.new(0, -upper.Size.Y / 2, 0)).Position
	end
	local hrp = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local waist0 = CFrame.new(waistPos) * (hrp or upper).CFrame.Rotation

	local body, ups, lows = {}, {}, {}
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			if d.Name == "HumanoidRootPart" then
				d:Destroy()
			else
				table.insert(body, d)
				table.insert(LOWER[d.Name] and lows or ups, d)
			end
		end
	end
	-- the rig's own joints go (accessory welds live in the accessories and stay)
	for _, p in body do
		for _, j in p:GetChildren() do
			if j:IsA("JointInstance") or j:IsA("AnimationConstraint") then
				j:Destroy()
			end
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanQuery = false
			d.CanTouch = false
			d.CanCollide = d.Parent == model
			if d.Parent ~= model then
				d.Massless = true
			end
		end
	end
	model.Parent = folder
	for _, p in ups do
		if p ~= upper then
			weldTo(upper, p)
		end
	end
	for _, p in lows do
		if p ~= lower then
			weldTo(lower, p)
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= upper and d ~= lower then
			d.Anchored = false
		end
	end
	return {
		model = model,
		upper = upper,
		lower = lower,
		upperOff = waist0:ToObjectSpace(upper.CFrame),
		lowerOff = waist0:ToObjectSpace(lower.CFrame),
		waist0 = waist0,
		upperEnd = upper.CFrame:PointToObjectSpace(waistPos),
		lowerEnd = lower.CFrame:PointToObjectSpace(waistPos),
		width = upper.Size.X,
		depth = upper.Size.Z,
	}
end

-- both halves around a waist frame `w` (its Y runs from the legs to the head)
local function setPose(b: Body, w: CFrame, gap: number, bend: number)
	b.upper.CFrame = w * CFrame.Angles(0, 0, bend) * CFrame.new(0, gap / 2, 0) * b.upperOff
	b.lower.CFrame = w * CFrame.Angles(0, 0, -bend) * CFrame.new(0, -gap / 2, 0) * b.lowerOff
end

-- the torn end of one half: raw flesh, a bit of spine, loose strings. `out` points away from
-- the half (root space). Returns an attachment on the wound pointing outwards.
local function wound(root: BasePart, at: Vector3, out: Vector3, width: number, depth: number, parent: Instance): Attachment
	local base = root.CFrame * CFrame.new(at)
	local function stick(p: BasePart)
		weldTo(root, p)
		p.Massless = true
		p.Anchored = false
	end
	local cap = bit("Wound", Vector3.new(width * 0.88, 0.5, depth * 0.86), FLESH, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = cap
	cap.CFrame = base
	stick(cap)
	local inner = bit("Wound", Vector3.new(width * 0.62, 0.62, depth * 0.6), BLOOD_DARK, parent)
	local mesh2 = mesh:Clone()
	mesh2.Parent = inner
	inner.CFrame = base * CFrame.new(out * 0.06)
	stick(inner)
	local spine = bit("Spine", Vector3.new(0.6, 0.24, 0.24), BONE, parent)
	spine.Shape = Enum.PartType.Cylinder
	spine.CFrame = root.CFrame * CFrame.new(at + out * 0.28 + Vector3.new(0, 0, depth * 0.22)) * CFrame.Angles(0, 0, math.pi / 2)
	stick(spine)
	for _ = 1, 3 do
		local s = bit("String", Vector3.new(rng:NextNumber(0.5, 1.3), 0.14, 0.14), rng:NextNumber() < 0.5 and BLOOD or FLESH, parent)
		s.Shape = Enum.PartType.Cylinder
		local from = at + Vector3.new(rng:NextNumber(-0.35, 0.35) * width, 0, rng:NextNumber(-0.3, 0.3) * depth)
		local dir = (out + Vector3.new(rng:NextNumber(-0.7, 0.7), 0, rng:NextNumber(-0.7, 0.7))).Unit
		local a = (root.CFrame * CFrame.new(from)).Position
		local b = (root.CFrame * CFrame.new(from + dir * s.Size.X)).Position
		span(s, a, b, s.Size.Y)
		stick(s)
	end
	local att = Instance.new("Attachment")
	-- +Y along `out` (which is always straight up or down the body)
	att.CFrame = CFrame.new(at) * (out.Y < 0 and CFrame.Angles(math.pi, 0, 0) or CFrame.identity)
	att.Parent = root
	return att
end

type Strand = { part: BasePart, a: Vector3, b: Vector3, d: number, snapAt: number }

local function makeStrands(b: Body): { Strand }
	local list = {}
	for i = 1, 8 do
		local spine = i == 1
		local ax = spine and 0 or rng:NextNumber(-0.38, 0.38) * b.width
		local az = spine and b.depth * 0.22 or rng:NextNumber(-0.34, 0.34) * b.depth
		local d = spine and 0.24 or rng:NextNumber(0.08, 0.22)
		local color = spine and BONE or (rng:NextNumber() < 0.55 and BLOOD or FLESH)
		local p = bit("Strand", Vector3.new(0.05, d, d), color, b.model)
		p.Shape = Enum.PartType.Cylinder
		p.Transparency = 1
		table.insert(list, {
			part = p,
			a = b.upperEnd + Vector3.new(ax, 0, az),
			b = b.lowerEnd + Vector3.new(ax + rng:NextNumber(-0.2, 0.2), 0, az + rng:NextNumber(-0.15, 0.15)),
			d = d,
			snapAt = spine and 2 or rng:NextNumber(0.45, 1.1), -- fraction of MAX_GAP
		})
	end
	return list
end

local function stepStrands(b: Body, list: { Strand }, gap: number)
	for i = #list, 1, -1 do
		local s = list[i]
		local pa = b.upper.CFrame * s.a
		local pb = b.lower.CFrame * s.b
		if gap >= s.snapAt * MAX_GAP then
			-- this one gives early
			spray((pa + pb) / 2, (pb - pa):Cross(Vector3.yAxis), 3, 4, 9)
			s.part:Destroy()
			table.remove(list, i)
		else
			local len = (pb - pa).Magnitude
			s.part.Transparency = len < 0.05 and 1 or 0
			span(s.part, pa, pb, s.d * math.clamp(math.sqrt(0.35 / math.max(len, 0.01)), 0.35, 1))
		end
	end
end

local function fadeBody(b: Body)
	task.delay(BODY_LIFE, function()
		local parts = {}
		for _, d in b.model:GetDescendants() do
			if d:IsA("BasePart") or d:IsA("Decal") then
				table.insert(parts, d)
			end
		end
		local t0 = os.clock()
		while os.clock() - t0 < 2 and b.model.Parent do
			local a = (os.clock() - t0) / 2
			for _, p in parts do
				(p :: any).LocalTransparencyModifier = a
			end
			RunService.Heartbeat:Wait()
		end
		b.model:Destroy()
	end)
end

-- ------------------------------------------------------------------ where the Occupant stands

-- it holds the body out in front of itself, facing `prefer`; turn until there is room behind
local function spot(ground: Vector3, prefer: Vector3, size: number): (CFrame, number)
	local params = rayParams()
	local need = REACH_BACK * size + 1.2
	local bestDir, bestClear = prefer, -1
	for i = 0, 7 do
		local ang = (i % 2 == 1 and 1 or -1) * math.ceil(i / 2) * math.pi / 4
		local dir = CFrame.Angles(0, ang, 0) * prefer
		local hit = Workspace:Raycast(ground + Vector3.new(0, 3, 0), -dir * need, params)
		local clear = hit and hit.Distance or need
		if clear >= need then
			bestDir, bestClear = dir, clear
			break
		elseif clear > bestClear then
			bestDir, bestClear = dir, clear
		end
	end
	local s = size
	if bestClear < need then
		s = math.clamp((bestClear - 1.2) / REACH_BACK, 0.55, size)
	end
	local feet = Occupant.ground(ground - bestDir * REACH_BACK * s)
	return CFrame.lookAt(feet, feet + bestDir), s
end

-- ------------------------------------------------------------------ the scene

export type Info = { pos: Vector3, char: Model?, by: Model?, outside: boolean? }

function Gore.tear(info: Info)
	task.spawn(function()
		local cam = Workspace.CurrentCamera
		if (cam.CFrame.Position - info.pos).Magnitude > 260 then
			return
		end
		local gore = Config.GORE ~= false
		local b: Body? = nil
		if info.char and info.char.Parent then
			local ok, res = pcall(cloneBody, info.char)
			b = ok and res or nil
			hideReal(info.char)
		end
		if info.by and info.by.Parent then
			hideReal(info.by)
		end
		Occupant.waitReady(1)

		local ground = Occupant.ground(info.pos)
		local toCam = (cam.CFrame.Position - ground) * Vector3.new(1, 0, 1)
		local prefer = toCam.Magnitude > 0.5 and toCam.Unit or Vector3.new(0, 0, -1)
		local ccf, s = spot(ground, prefer, info.outside and 1.4 or 1)
		local m = Occupant.new("Fold", s, ccf)
		m.Parent = folder

		-- the body lies across its hands, facing whoever is watching, head to one side
		local grip = ccf * (GRIP * s)
		local flip = rng:NextNumber() < 0.5
		local hold = flip and CFrame.fromMatrix(grip, -ccf.UpVector, ccf.RightVector) or CFrame.fromMatrix(grip, ccf.UpVector, -ccf.RightVector)
		local w0 = b and b.waist0 or CFrame.new(ground + Vector3.new(0, 3, 0))

		local lamp = bit("Lamp", Vector3.one * 0.2, BLOOD, folder)
		lamp.Transparency = 1
		lamp.CFrame = CFrame.new(grip + ccf.LookVector * 3)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 60, 45)
		light.Brightness = 1.6
		light.Range = 16 * s
		light.Shadows = true
		light.Parent = lamp
		local headLight: PointLight? = nil
		local head = m:FindFirstChild("Head") or m.PrimaryPart
		if head then
			headLight = Instance.new("PointLight")
			headLight.Color = Color3.fromRGB(255, 90, 70)
			headLight.Brightness = 0.8
			headLight.Range = 9 * s
			headLight.Parent = head
		end

		local near = math.clamp(1 - (cam.CFrame.Position - grip).Magnitude / 70, 0, 1)
		local strands: { Strand }? = nil
		local gushes: { ParticleEmitter } = {}
		local ends: { { part: BasePart, at: Vector3, out: Vector3, landed: boolean } } = {}
		local stage = 0
		local tore = false
		local jitter = CFrame.identity
		local lastJit, lastTwitch, lastDrip = 0, 0, 0
		local t0 = os.clock()
		while true do
			local t = os.clock() - t0
			if t > T_GONE or not m.Parent then
				break
			end
			if stage == 0 and t > T_UNFOLD then
				stage = 1
				Occupant.setPose(m, "Reach")
				Vhs.glitch(0.25 + near * 0.5)
			end
			if not tore and t > T_TEAR_SOUND then
				tore = true
				Sound.play(gore and "tear" or "scream", grip, 1)
			end
			if t - lastTwitch > 0.08 then
				lastTwitch = t
				Occupant.setTilt(m, Vector3.new(rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.3, 0.3)))
			end

			if stage <= 2 then
				-- lifted in three jerks, then held and pulled
				local a = math.floor(math.clamp(t / T_LIFT, 0, 1) * 3 + 1e-4) / 3
				local p = math.clamp((t - T_PULL) / (T_RIP - T_PULL), 0, 1)
				if t - lastJit > 0.06 then
					lastJit = t
					local k = 0.05 + p * 0.07
					jitter = CFrame.new(rng:NextNumber(-k, k), rng:NextNumber(-k, k), rng:NextNumber(-k, k))
						* CFrame.Angles(rng:NextNumber(-k, k), rng:NextNumber(-k, k), rng:NextNumber(-k, k))
				end
				local gap = gore and math.floor(p ^ 1.6 * MAX_GAP / 0.05) * 0.05 or 0
				local bend = p * 0.28
				if b then
					setPose(b, w0:Lerp(hold, a) * jitter, gap, bend)
				end
				if gore and b and stage == 1 and t > T_PULL then
					stage = 2
					strands = makeStrands(b)
					local ua = wound(b.upper, b.upperEnd, Vector3.new(0, -1, 0), b.width, b.depth, b.model)
					local la = wound(b.lower, b.lowerEnd, Vector3.new(0, 1, 0), b.width, b.depth, b.model)
					table.insert(gushes, mist(ua, 26))
					table.insert(gushes, mist(la, 26))
					table.insert(ends, { part = b.upper, at = b.upperEnd, out = Vector3.new(0, -1, 0), landed = false })
					table.insert(ends, { part = b.lower, at = b.lowerEnd, out = Vector3.new(0, 1, 0), landed = false })
					local below = Workspace:Raycast(grip, Vector3.new(0, -30, 0), rayParams())
					if below then
						pool(below.Position, below.Normal, 2.2 * s, 3)
					end
				end
				if b and strands then
					stepStrands(b, strands, gap)
					if t - lastDrip > 0.05 then
						lastDrip = t
						spray(hold.Position + Vector3.new(0, -0.4, 0), Vector3.new(0, -1, 0), 1, 0.5, 3)
						for _, e in gushes do
							e.Rate = 10 + p * 50
						end
					end
				end
			end

			if stage <= 2 and t > T_RIP then
				stage = 3
				local at = (b and b.upper.CFrame * b.upperEnd) or grip
				Vhs.glitch(0.5 + near * 0.5)
				Vhs.shake(0.3 + near)
				if tint and near > 0.3 then
					local f = tint :: Frame
					f.BackgroundTransparency = 1 - near * 0.45
					f.Visible = true
					TweenService:Create(f, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
					task.delay(0.65, function()
						f.Visible = false
					end)
				end
				if b and gore then
					if strands then
						for _, st in strands do
							st.part:Destroy()
						end
						strands = nil
					end
					for _, d in b.model:GetDescendants() do
						if d:IsA("BasePart") then
							d.Anchored = false
						end
					end
					local k = math.sqrt(s)
					local side = hold.UpVector
					b.upper.AssemblyLinearVelocity = (side * rng:NextNumber(12, 16) + Vector3.new(0, rng:NextNumber(10, 14), 0) + ccf.LookVector * rng:NextNumber(2, 6)) * k
					b.lower.AssemblyLinearVelocity = (-side * rng:NextNumber(10, 14) + Vector3.new(0, rng:NextNumber(8, 12), 0) + ccf.LookVector * rng:NextNumber(2, 6)) * k
					b.upper.AssemblyAngularVelocity = rng:NextUnitVector() * rng:NextNumber(5, 10)
					b.lower.AssemblyAngularVelocity = rng:NextUnitVector() * rng:NextNumber(5, 10)
					spray(at, nil, 30, 9, 24)
					local burst = Instance.new("Attachment")
					burst.Parent = Workspace.Terrain
					burst.WorldCFrame = CFrame.new(at)
					local e = mist(burst, 180)
					e.Speed = NumberRange.new(6, 16)
					e:Emit(90)
					task.delay(2, function()
						burst:Destroy()
					end)
					for _, g in gushes do
						g.Rate = 70
					end
					task.delay(1.2, function()
						for _, g in gushes do
							g.Rate = 14
						end
					end)
					task.delay(4, function()
						for _, g in gushes do
							g.Rate = 0
						end
					end)
					fadeBody(b)
				elseif b then
					-- no gore: it is simply gone
					b.model:Destroy()
					b = nil
				end
				TweenService:Create(light, TweenInfo.new(2.5), { Brightness = 0 }):Play()
			end

			if stage == 3 then
				-- trails of blood behind both halves, and a pool where each one lands
				for _, e in ends do
					if e.part.Parent then
						local wp = e.part.CFrame * e.at
						local out = e.part.CFrame:VectorToWorldSpace(e.out)
						if t - lastDrip > 0.07 then
							spray(wp, out, 1, 2, 7)
						end
						if not e.landed and t > T_RIP + 0.25 then
							local hit = Workspace:Raycast(wp, Vector3.new(0, -2.4, 0), rayParams())
							if hit then
								e.landed = true
								Sound.play("splat", hit.Position, 0.9, rng:NextNumber(0.9, 1.1))
								pool(hit.Position, hit.Normal, rng:NextNumber(2.6, 3.8), 2.5)
							end
						end
					end
				end
				if t - lastDrip > 0.07 then
					lastDrip = t
				end
				if t > T_FADE then
					for _, d in m:GetDescendants() do
						if d:IsA("BasePart") and d.Name ~= "Root" then
							d.LocalTransparencyModifier = rng:NextNumber() > 0.5 and 0 or 1
						end
					end
				end
			end
			RunService.Heartbeat:Wait()
		end
		m:Destroy()
		if headLight then
			headLight:Destroy()
		end
		-- the halves keep bleeding where they lie for a while; the lamp goes
		task.delay(3, function()
			lamp:Destroy()
		end)
		-- late landings (it can take a while to stop rolling)
		local t1 = os.clock()
		while os.clock() - t1 < 3 do
			for _, e in ends do
				if not e.landed and e.part.Parent then
					local wp = e.part.CFrame * e.at
					local hit = Workspace:Raycast(wp, Vector3.new(0, -2.4, 0), rayParams())
					if hit then
						e.landed = true
						Sound.play("splat", hit.Position, 0.8)
						pool(hit.Position, hit.Normal, rng:NextNumber(2.4, 3.4), 2.5)
					end
				end
			end
			task.wait(0.1)
		end
	end)
end

-- everything torn is cleaned away (a new night, back to the lobby)
function Gore.clear()
	for _, d in drops do
		d.part:Destroy()
	end
	table.clear(drops)
	folder:ClearAllChildren()
	livePools = 0
end

function Gore.init(parent: Instance, m: Instance, gui: ScreenGui)
	map = m
	folder = Instance.new("Folder")
	folder.Name = "Gore"
	folder.Parent = parent
	local f = Instance.new("Frame")
	f.Name = "Tint"
	f.Size = UDim2.fromScale(1, 1)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Color3.fromRGB(170, 0, 0)
	f.BackgroundTransparency = 1
	f.Visible = false
	f.Parent = gui
	tint = f
end

return Gore
