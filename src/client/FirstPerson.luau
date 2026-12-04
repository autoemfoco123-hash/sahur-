-- Strictly first person: the camera is your eyes.
--   * head bob: it rises and falls with every step and rocks from foot to foot (the step you
--     hear is the step you see: your footsteps are played here, at the bottom of each bob);
--   * sway: the view leans when you walk sideways and banks a little when you turn;
--   * landing: it dips and settles when you land;
--   * breath: standing still, it rises and falls with your breathing (faster when scared),
--     and it trembles when you are terrified;
--   * your body: you can see your own chest, arms and legs when you look down;
--   * after you are taken you watch through someone else's eyes, where they are looking.
-- Everyone else's head nods up and down with where its owner is looking (copies do it too,
-- so it gives nothing away). Config.HEAD_BOB scales all the movement (0 turns it off).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Sound = require(script.Parent.Sound)
local Effects = require(script.Parent.Effects)
local Ears = require(script.Parent.Ears)

local FirstPerson = {}

local player = Players.LocalPlayer
local rng = Random.new()

local STRIDE = 4.6 -- studs per step (the same as everyone's footsteps in Effects)
local BOB_Y, BOB_X, BOB_ROLL, BOB_PITCH = 0.12, 0.07, 0.012, 0.009
local EYE_FORWARD = 0.3 -- eyes a little in front of the neck, so you see your chest, not inside it

type Gait = { phase: number, amp: number, steps: number }
local mine: Gait = { phase = 0, amp = 0, steps = 0 }
local theirs: Gait = { phase = 0, amp = 0, steps = 0 }

local applied = 0 -- the bob's pitch already inside the camera's look (the camera keeps it)
local roll, sideX, turn = 0, 0, 0
local landY, landV = 0, 0
local airVy = 0
local wasAir = false
local lastYaw: number? = nil
local breathPh = 0
local lastTurnRustle = 0
local watching: Player? = nil
local specRot: CFrame? = nil
local sentPitch, sentAt = 0, 0
local lookRemote: RemoteEvent? = nil

local nods: { [Motor6D]: number } = setmetatable({}, { __mode = "k" }) :: any
local seeds: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function strength(): number
	local k = Config.HEAD_BOB
	return type(k) == "number" and k or 1
end

-- ------------------------------------------------------------------ walking

-- advances a walk cycle; true on the frame a foot comes down
local function gait(g: Gait, speed: number, grounded: boolean, dt: number): boolean
	local moving = grounded and speed > 0.8
	local target = moving and math.clamp(speed / Config.WALK_SPEED, 0, 1.4) or 0
	g.amp += (target - g.amp) * (1 - math.exp(-dt * 6))
	if not moving then
		return false
	end
	local before = math.floor(g.phase / math.pi)
	g.phase += dt * math.pi * speed / STRIDE
	return math.floor(g.phase / math.pi) > before
end

-- side, height, nod and roll of the head for a walk cycle
local function bob(g: Gait, k: number): (number, number, number, number)
	local s = math.sin(g.phase)
	local a = g.amp * k
	local up = math.abs(s) - 0.64
	return BOB_X * a * s, BOB_Y * a * up, BOB_PITCH * a * up, BOB_ROLL * a * s
end

local function ownStep(root: BasePart, speed: number)
	mine.steps += 1
	local inside = Effects.isInside(root.Position)
	local name = inside and ("step_wood_" .. (mine.steps % 4)) or ("step_grass_" .. (mine.steps % 2))
	local v = 0.26 + math.clamp(speed / Config.WALK_SPEED, 0, 1.3) * 0.1
	Sound.own(name, v, 0.92 + rng:NextNumber() * 0.16)
	if mine.steps % 2 == 0 then
		Sound.own("cloth_" .. rng:NextInteger(0, 2), 0.1, 0.9 + rng:NextNumber() * 0.2)
	end
	if inside and rng:NextNumber() < 0.1 then
		Sound.own("creak_floor_" .. rng:NextInteger(0, 2), 0.3, 0.9 + rng:NextNumber() * 0.2)
	end
end

-- ------------------------------------------------------------------ bodies

local function onHead(p: BasePart, head: Instance?): boolean
	if p == head then
		return true
	end
	if p:FindFirstAncestorWhichIsA("Accessory") then
		local w = p:FindFirstChild("AccessoryWeld")
		if w and w:IsA("JointInstance") then
			return w.Part0 == head or w.Part1 == head
		end
		return true -- can't tell: keep it out of your eyes
	end
	return false
end

-- body visible, head (and hats, hair, face) hidden
local function showBody(char: Model, on: boolean)
	local head = char:FindFirstChild("Head")
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = (not on or onHead(d, head)) and 1 or 0
		elseif d:IsA("Decal") then
			d.LocalTransparencyModifier = (not on or d.Parent == head) and 1 or 0
		end
	end
end

local function showAll(char: Model?)
	if not char then
		return
	end
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = 0
		end
	end
end

-- everyone else's head follows where they look (copies glance about like people do)
local function heads(dt: number)
	local t = os.clock()
	for _, m in Workspace:GetChildren() do
		if not m:IsA("Model") or m == player.Character or m:GetAttribute("Stare") then
			continue
		end
		local head = m:FindFirstChild("Head")
		local neck = head and head:FindFirstChild("Neck")
		if not neck or not neck:IsA("Motor6D") or not m:FindFirstChildOfClass("Humanoid") then
			continue
		end
		local want: number
		if Players:GetPlayerFromCharacter(m) then
			local p = m:GetAttribute("Pitch")
			want = type(p) == "number" and p or 0
		else
			local seed = seeds[m]
			if not seed then
				seed = rng:NextNumber(0, 100)
				seeds[m] = seed
			end
			want = math.noise(t * 0.3, seed, 1.7) * 0.6 - 0.05
		end
		local base = neck:GetAttribute("BaseC0")
		if typeof(base) ~= "CFrame" then
			base = neck.C0
			neck:SetAttribute("BaseC0", base)
		end
		local cur = nods[neck] or 0
		cur += (math.clamp(want, -1.2, 1.2) * 0.7 - cur) * (1 - math.exp(-dt * 8))
		nods[neck] = cur
		neck.C0 = (base :: CFrame) * CFrame.Angles(cur, 0, 0)
	end
end

-- ------------------------------------------------------------------ someone else's eyes

local function eyes(p: Player, dt: number): CFrame?
	local char = p.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not head or not root then
		return nil
	end
	local pitch = char:GetAttribute("Pitch")
	pitch = type(pitch) == "number" and math.clamp(pitch, -1.3, 1.3) or 0
	local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	local target = CFrame.lookAt(Vector3.zero, flat.Unit) * CFrame.Angles(pitch :: number, 0, 0)
	local r = specRot and specRot:Lerp(target, 1 - math.exp(-dt * 10)) or target
	specRot = r
	local v = root.AssemblyLinearVelocity
	local hum = char:FindFirstChildOfClass("Humanoid")
	gait(theirs, Vector3.new(v.X, 0, v.Z).Magnitude, hum ~= nil and hum.FloorMaterial ~= Enum.Material.Air, dt)
	local k = strength()
	local bx, by, bp, br = bob(theirs, k)
	if Config.SHOW_BODY ~= false then
		showBody(char, true)
	end
	local at = CFrame.new(head.Position) * r * CFrame.new(0, 0.1, -EYE_FORWARD)
	return at * CFrame.new(bx, by, 0) * CFrame.Angles(bp, 0, br)
end

-- ------------------------------------------------------------------ every frame

local function sendPitch(cam: Camera)
	local now = os.clock()
	local p = math.asin(math.clamp(cam.CFrame.LookVector.Y, -1, 1))
	if lookRemote and now - sentAt > 0.12 and math.abs(p - sentPitch) > 0.03 then
		sentAt, sentPitch = now, p
		lookRemote:FireServer(math.floor(p * 100 + 0.5) / 100)
	end
end

local function step(dt: number)
	dt = math.min(dt, 1 / 20)
	local cam = Workspace.CurrentCamera
	if cam.CameraType == Enum.CameraType.Scriptable then
		applied = 0
		lastYaw = nil
		return
	end
	local life = player:GetAttribute("Life")
	local alive = life == "Inside" or life == "Outside"

	if not alive then
		local w = watching
		if w then
			local cf = eyes(w, dt)
			if cf then
				cam.CFrame = cf
				applied = 0
			end
		end
		return
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not char or not hum or not root or cam.CameraSubject ~= hum then
		return
	end
	if Config.SHOW_BODY ~= false then
		showBody(char, true)
		hum.CameraOffset = Vector3.new(0, 0, -EYE_FORWARD)
	end
	sendPitch(cam)

	local k = strength()
	local carried = player:GetAttribute("Carried") == true
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude

	-- walking (being carried, you bounce on someone's shoulder instead)
	local air = hum.FloorMaterial == Enum.Material.Air and not carried
	if gait(mine, speed, not air, dt) and not carried then
		ownStep(root, speed)
	end
	local bx, by, bp, br = bob(mine, k * (carried and 1.8 or 1))

	-- landing
	if air then
		airVy = math.min(airVy, v.Y)
	elseif wasAir then
		local impact = math.clamp(-airVy / 60, 0, 1)
		if impact > 0.1 then
			landV -= impact * 4 * k
			Sound.own("thud", 0.15 + impact * 0.4, 1.1)
			Sound.own("cloth_1", 0.2)
		end
		airVy = 0
	end
	wasAir = air
	landV += (-landY * 160 - landV * 18) * dt
	landY += landV * dt

	-- sway: lean when walking sideways, bank a little into turns
	local look = cam.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local rate = 0
	if lastYaw then
		local d = yaw - lastYaw
		if d > math.pi then
			d -= 2 * math.pi
		elseif d < -math.pi then
			d += 2 * math.pi
		end
		rate = d / math.max(dt, 1 / 240)
	end
	lastYaw = yaw
	turn += (math.clamp(rate, -9, 9) - turn) * (1 - math.exp(-dt * 10))
	local strafe = math.clamp(cam.CFrame:VectorToObjectSpace(v).X / Config.WALK_SPEED, -1.2, 1.2)
	local rollWant = math.clamp(turn * 0.008 - strafe * 0.028, -0.09, 0.09) * k
	roll += (rollWant - roll) * (1 - math.exp(-dt * 7))
	sideX += (math.clamp(-turn * 0.008, -0.05, 0.05) * k - sideX) * (1 - math.exp(-dt * 8))
	if math.abs(turn) > 4.5 and os.clock() - lastTurnRustle > 0.7 then
		lastTurnRustle = os.clock()
		Sound.own("cloth_" .. rng:NextInteger(0, 2), 0.08, 0.95 + rng:NextNumber() * 0.15)
	end

	-- breathing, and shaking when it is very bad
	local fear = Ears.fear()
	breathPh += dt * 2 * math.pi * (0.2 + fear * 0.45)
	local still = 1 - math.clamp(mine.amp, 0, 1) * 0.7
	local breathY = math.sin(breathPh) * (0.014 + fear * 0.02) * still * k
	local breathPitch = math.sin(breathPh - 0.7) * (0.003 + fear * 0.004) * still * k
	local t = os.clock()
	local shake = math.max(0, fear - 0.55) * k
	local tremble = math.noise(t * 7, 3.3) * 0.012 * shake
	local trembleY = math.noise(t * 8, 7.7) * 0.02 * shake

	local pitch = bp + breathPitch
	cam.CFrame = cam.CFrame
		* CFrame.Angles(pitch - applied, 0, 0)
		* CFrame.new(bx + sideX, by + breathY + landY + trembleY, 0)
		* CFrame.Angles(0, 0, br + roll + tremble)
	applied = pitch
end

-- ------------------------------------------------------------------ API

-- who you are watching after being taken (nil: nobody)
function FirstPerson.setWatching(p: Player?)
	if watching and watching ~= p then
		showAll(watching.Character)
	end
	watching = p
	specRot = nil
	theirs.amp = 0
end

function FirstPerson.init()
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 0.5
	local fov = Config.FOV
	if type(fov) == "number" then
		Workspace.CurrentCamera.FieldOfView = fov
	end
	lookRemote = Net.get("Look")
	player.CharacterAdded:Connect(function()
		mine.amp, mine.phase = 0, 0
		landY, landV, airVy, wasAir = 0, 0, 0, false
	end)
	RunService:BindToRenderStep("SkinFirstPerson", Enum.RenderPriority.Camera.Value + 1, step)
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		acc += dt
		if acc >= 1 / 30 then
			heads(acc)
			acc = 0
		end
	end)
end

return FirstPerson
