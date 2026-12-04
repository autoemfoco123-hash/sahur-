-- Small things that make the house feel alive: footsteps (except tonight's quiet ones),
-- copies that stare, lights that flicker near them, prompts in your language, your flashlight,
-- and the ambience.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)

local Effects = {}

local player = Players.LocalPlayer
local state: Folder
local map: Model
local rng = Random.new()

local function isInside(pos: Vector3): boolean
	local lo, hi = Config.INSIDE_MIN, Config.INSIDE_MAX
	return pos.X > lo.X and pos.X < hi.X and pos.Y > lo.Y and pos.Y < hi.Y and pos.Z > lo.Z and pos.Z < hi.Z
end

local function alive(): boolean
	local l = player:GetAttribute("Life")
	return l == "Inside" or l == "Outside"
end

-- ------------------------------------------------------------------ footsteps

type Walker = { model: Model, hum: Humanoid, root: BasePart, dist: number, foot: number }
local walkers: { [Model]: Walker } = {}

local function track(m: Instance)
	if not m:IsA("Model") or walkers[m] then
		return
	end
	local hum = m:FindFirstChildOfClass("Humanoid")
	local root = m:FindFirstChild("HumanoidRootPart")
	if hum and root and root:IsA("BasePart") then
		walkers[m] = { model = m, hum = hum, root = root, dist = 0, foot = 0 }
	end
end

local function steps(dt: number)
	for m, w in walkers do
		if not m.Parent or not w.root.Parent then
			walkers[m] = nil
			continue
		end
		if m:GetAttribute("Quiet") then
			continue
		end
		local v = w.root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		if speed < 2 or w.hum.FloorMaterial == Enum.Material.Air then
			w.dist = math.min(w.dist, 2.5)
			continue
		end
		w.dist += speed * dt
		if w.dist >= 4.6 then
			w.dist = 0
			w.foot += 1
			if m == player.Character then
				continue -- yours are played by FirstPerson, in time with your head
			end
			local inside = isInside(w.root.Position)
			local name = inside and ("step_wood_" .. (w.foot % 4)) or ("step_grass_" .. (w.foot % 2))
			Sound.play(name, w.root, 0.9, 0.92 + rng:NextNumber() * 0.16)
			if inside and rng:NextNumber() < 0.1 then
				Sound.play("creak_floor_" .. rng:NextInteger(0, 2), w.root, 0.6, 0.9 + rng:NextNumber() * 0.2)
			end
		end
	end
end

-- ------------------------------------------------------------------ staring

local neckC0: { [Motor6D]: CFrame } = {}

local function stare()
	local cam = Workspace.CurrentCamera.CFrame.Position
	for m in walkers do
		if not m:GetAttribute("Stare") then
			continue
		end
		local head = m:FindFirstChild("Head")
		local neck = head and head:FindFirstChild("Neck")
		if not neck or not neck:IsA("Motor6D") or not neck.Part0 then
			continue
		end
		local c0 = neckC0[neck]
		if not c0 then
			local saved = neck:GetAttribute("BaseC0")
			c0 = typeof(saved) == "CFrame" and saved or neck.C0
			neck:SetAttribute("BaseC0", c0)
			neckC0[neck] = c0
		end
		local joint = (neck.Part0 :: BasePart).CFrame * c0
		if (joint.Position - cam).Magnitude > 70 then
			continue
		end
		local d = joint:VectorToObjectSpace((cam - joint.Position).Unit)
		local yaw = math.clamp(math.atan2(-d.X, -d.Z), -1.4, 1.4)
		local pitch = math.clamp(math.asin(math.clamp(d.Y, -1, 1)), -0.7, 0.7)
		neck.C0 = c0 * CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	end
	for neck in neckC0 do
		if not neck.Parent then
			neckC0[neck] = nil
		end
	end
end

-- ------------------------------------------------------------------ lights

local bulbs: { { part: BasePart, light: Light } } = {}
local flickering: { [Light]: boolean } = {}
local flickerAllUntil = 0

local function lights()
	local power = state:GetAttribute("Power") ~= false
	local now = os.clock()
	local near = {}
	for m in walkers do
		if m:GetAttribute("Flicker") then
			local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r then
				table.insert(near, r.Position)
			end
		end
	end
	for _, b in bulbs do
		local hit = now < flickerAllUntil
		if not hit then
			for _, p in near do
				if (p - b.part.Position).Magnitude < 20 then
					hit = true
					break
				end
			end
		end
		if hit and power then
			flickering[b.light] = true
			b.light.Enabled = rng:NextNumber() > 0.4
		elseif flickering[b.light] then
			flickering[b.light] = nil
			b.light.Enabled = power
		end
	end
end

function Effects.flickerAll(seconds: number)
	flickerAllUntil = math.max(flickerAllUntil, os.clock() + seconds)
	Sound.play("flicker", nil, 0.5)
end

-- ------------------------------------------------------------------ prompts

local prompts: { [ProximityPrompt]: boolean } = {}

local function localize(p: ProximityPrompt)
	local key = p:GetAttribute("LabelKey")
	if type(key) == "string" then
		p.ActionText = Strings.get(key)
	end
	local obj = p:GetAttribute("ObjectKey")
	if type(obj) == "string" then
		p.ObjectText = Strings.get(obj)
	elseif p.Name == "GrabPrompt" then
		local m = p:FindFirstAncestorOfClass("Model")
		local hum = m and m:FindFirstChildOfClass("Humanoid")
		p.ObjectText = hum and hum.DisplayName or ""
	end
	prompts[p] = true
end

local function promptRules()
	local life = player:GetAttribute("Life")
	local night = state:GetAttribute("Phase") == "Night"
	local carrying = player:GetAttribute("Carrying") == true
	local carried = player:GetAttribute("Carried") == true
	for p in prompts do
		if not p.Parent then
			prompts[p] = nil
			continue
		end
		local n = p.Name
		if n == "OpenPrompt" then
			p.Enabled = life == "Inside" and not carrying and not carried
		elseif n == "ThrowPrompt" then
			p.Enabled = life == "Inside" and carrying
		elseif n == "KnockPrompt" then
			p.Enabled = life == "Outside" and not carried
		elseif n == "GrabPrompt" then
			local m = p:FindFirstAncestorOfClass("Model")
			p.Enabled = night and life == "Inside" and not carrying and not carried and m ~= player.Character
			if m and m:FindFirstChildOfClass("Humanoid") then
				p.ObjectText = (m:FindFirstChildOfClass("Humanoid") :: Humanoid).DisplayName
			end
		end
	end
end

-- ------------------------------------------------------------------ flashlight

local torchOn = false
local torchPart: Part
local torch: SpotLight
local spill: PointLight
local torchFlickerUntil = 0

function Effects.setFlashlight(on: boolean)
	on = on and alive()
	if torchOn == on then
		return
	end
	torchOn = on
	Sound.play("click", nil, 0.5)
	Net.get("Flashlight"):FireServer(on)
end

function Effects.toggleFlashlight()
	Effects.setFlashlight(not torchOn)
end

function Effects.flickerTorch(seconds: number)
	torchFlickerUntil = math.max(torchFlickerUntil, os.clock() + seconds)
end

local torchRot: CFrame? = nil

local function torchStep(dt: number)
	local cam = Workspace.CurrentCamera
	local want = cam.CFrame.Rotation
	local r = torchRot and torchRot:Lerp(want, 1 - math.exp(-dt * 14)) or want
	torchRot = r
	torchPart.CFrame = CFrame.new((cam.CFrame * CFrame.new(0.35, -0.35, 0.2)).Position) * r
	local on = torchOn
	if on and os.clock() < torchFlickerUntil then
		on = rng:NextNumber() > 0.5
	end
	torch.Enabled = on
	spill.Enabled = on
end

-- the server's beam (seen by others) is hidden for its owner, who uses the smooth local one
local function hideOwnBeam(char: Model)
	task.spawn(function()
		local head = char:WaitForChild("Head", 10)
		local l = head and head:WaitForChild("Flashlight", 10)
		if l and l:IsA("SpotLight") then
			l.Brightness = 0
			l.Range = 0
		end
	end)
end

-- ------------------------------------------------------------------ ambience and tape quality

local loops: { [string]: Sound } = {}
local lookingAtGiant = false

function Effects.setLookingAtGiant(v: boolean)
	lookingAtGiant = v
end

function Effects.lookingAtGiant(): boolean
	return lookingAtGiant
end

function Effects.isInside(pos: Vector3): boolean
	return isInside(pos)
end

local function loopVolume(name: string, target: number, dt: number)
	local s = loops[name]
	if not s then
		local made = Sound.loop(name, 0)
		if not made then
			return
		end
		loops[name] = made
		s = made
	end
	s.Volume += (target - s.Volume) * math.clamp(dt * 1.5, 0, 1)
end

local function ambience(dt: number)
	local life = player:GetAttribute("Life")
	local phase = state:GetAttribute("Phase")
	local power = state:GetAttribute("Power") ~= false
	local night = phase == "Night"
	local outside = life == "Outside"
	local progress = 0
	if night then
		local start = state:GetAttribute("NightStart") or 0
		local len = state:GetAttribute("NightLength") or Config.NIGHT_LENGTH
		progress = math.clamp((Workspace:GetServerTimeNow() - start) / len, 0, 1)
	end
	local cam = Workspace.CurrentCamera.CFrame.Position
	local inHouse = isInside(cam)
	loopVolume("amb_inside", inHouse and 0.45 or 0.05, dt)
	loopVolume("amb_outside", inHouse and 0.06 or 0.55, dt)
	loopVolume("drone", night and (0.08 + progress * 0.22 + (power and 0 or 0.12)) or 0.03, dt)
	-- your heart and breath are in Ears

	local base = 0.16 + (state:GetAttribute("Night") or 0) * 0.025
	if not power then
		base += 0.14
	end
	if outside then
		base += 0.12
	end
	if lookingAtGiant then
		base += 0.45
		Vhs.shake(0.25)
	end
	if life == "Taken" or life == "Waiting" then
		base += 0.2
	end
	Vhs.setBase(base)
end

-- ------------------------------------------------------------------ init

function Effects.init(st: Folder, m: Model)
	state = st
	map = m

	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("HouseLight") then
			local l = d:FindFirstChildWhichIsA("Light")
			if l then
				table.insert(bulbs, { part = d, light = l })
			end
		end
	end

	for _, c in Workspace:GetChildren() do
		track(c)
	end
	Workspace.ChildAdded:Connect(function(c)
		task.defer(track, c)
		task.delay(1, track, c)
	end)

	for _, d in Workspace:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			localize(d)
		end
	end
	Workspace.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			task.defer(localize, d)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function()
		Sound.play("click", nil, 0.35)
	end)

	torchPart = Instance.new("Part")
	torchPart.Name = "LocalTorch"
	torchPart.Size = Vector3.new(0.2, 0.2, 0.2)
	torchPart.Transparency = 1
	torchPart.Anchored = true
	torchPart.CanCollide = false
	torchPart.CanQuery = false
	torchPart.CanTouch = false
	torchPart.CastShadow = false
	torchPart.Parent = Workspace
	torch = Instance.new("SpotLight")
	torch.Face = Enum.NormalId.Front
	torch.Brightness = 2.6
	torch.Range = 48
	torch.Angle = 52
	torch.Shadows = true
	torch.Color = Color3.fromRGB(255, 236, 205)
	torch.Enabled = false
	torch.Parent = torchPart
	spill = Instance.new("PointLight")
	spill.Brightness = 0.35
	spill.Range = 7
	spill.Color = Color3.fromRGB(255, 236, 205)
	spill.Shadows = false
	spill.Enabled = false
	spill.Parent = torchPart

	if player.Character then
		hideOwnBeam(player.Character)
	end
	player.CharacterAdded:Connect(function(c)
		torchOn = false
		hideOwnBeam(c)
	end)
	player:GetAttributeChangedSignal("Life"):Connect(function()
		if not alive() then
			Effects.setFlashlight(false)
		end
	end)
	state:GetAttributeChangedSignal("Power"):Connect(function()
		if state:GetAttribute("Power") == false then
			Effects.flickerTorch(0.8)
			Vhs.glitch(0.5)
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		steps(dt)
		acc += dt
		if acc >= 0.1 then
			lights()
			promptRules()
			ambience(acc)
			acc = 0
		end
	end)
	RunService:BindToRenderStep("SkinTorch", Enum.RenderPriority.Camera.Value + 3, torchStep)
	RunService.RenderStepped:Connect(stare)
end

return Effects
