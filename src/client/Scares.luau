-- What the Occupant does on screen: unfolding when a copy is thrown out, running at you when
-- you are outside, and what it does when it takes you (see Gore for what the others see).
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Occupant = require(script.Parent.Occupant)
local Gore = require(script.Parent.Gore)
local Ears = require(script.Parent.Ears)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)
local Effects = require(script.Parent.Effects)

local Scares = {}

local player = Players.LocalPlayer
local state: Folder
local map: Model
local folder: Folder
local giant: Model? = nil
local giantIndex: number? = nil
local flash: Frame
local drips: Frame
local rng = Random.new()

local function setVisible(m: Model, visible: boolean)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Root" then
			d.LocalTransparencyModifier = visible and 0 or 1
		end
	end
end

-- jerky, like stop motion: a new pose of the head every few frames
local function twitch(m: Model, amount: number)
	Occupant.setTilt(m, Vector3.new(rng:NextNumber(-amount, amount), rng:NextNumber(-amount, amount), rng:NextNumber(-amount, amount) * 1.5))
end

local function dimLight(parent: Instance, color: Color3, brightness: number, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = parent
	return l
end

local function distanceTo(pos: Vector3): number
	return (Workspace.CurrentCamera.CFrame.Position - pos).Magnitude
end

-- ------------------------------------------------------------------ reveal

function Scares.reveal(cf: CFrame)
	task.spawn(function()
		Occupant.waitReady(3)
		local ground = Occupant.ground(cf.Position)
		local look = cf.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude < 0.1 then
			look = Vector3.new(0, 0, -1)
		end
		local at = CFrame.lookAt(ground, ground + look.Unit)
		local m = Occupant.new("Fold", 1, at)
		m.Parent = folder
		local root = m.PrimaryPart
		if root then
			dimLight(root, Color3.fromRGB(200, 210, 230), 0.6, 9)
		end
		local d = distanceTo(ground)
		local near = math.clamp(1 - d / 60, 0, 1)
		Vhs.glitch(0.25 + near * 0.6)
		Vhs.shake(near * 0.8)
		Ears.spike(0.3 + near * 0.5)

		local t0 = os.clock()
		local stage = 0
		local last = 0
		while os.clock() - t0 < 2.8 and m.Parent do
			local t = os.clock() - t0
			if stage == 0 and t > 0.45 then
				stage = 1
				Occupant.setPose(m, "Stand")
				Vhs.glitch(0.3 + near * 0.5)
			elseif stage == 1 and t > 1.25 then
				stage = 2
				-- it turns to whoever is closest and reaches
				local cam = Workspace.CurrentCamera.CFrame.Position
				local flat = Vector3.new(cam.X, ground.Y, cam.Z)
				if (flat - ground).Magnitude > 0.5 then
					Occupant.place(m, CFrame.lookAt(ground, flat))
				end
				Occupant.setPose(m, "Reach")
				Vhs.glitch(0.4 + near * 0.5)
			elseif stage == 2 and t > 2.2 then
				stage = 3
			end
			if t - last > 0.08 then
				last = t
				twitch(m, stage == 1 and 0.22 or 0.1)
				if stage == 3 then
					setVisible(m, rng:NextNumber() > 0.5)
				end
			end
			RunService.Heartbeat:Wait()
		end
		m:Destroy()
	end)
end

-- ------------------------------------------------------------------ the giant

local function giantLoop()
	local last = 0
	while giant and giant.Parent do
		local t = os.clock()
		if t - last > rng:NextNumber(0.08, 0.45) then
			last = t
			twitch(giant, 0.12)
		end
		-- "do not look at the street lamps"
		local cam = Workspace.CurrentCamera
		local face = Occupant.facePosition(giant)
		local _, onScreen = cam:WorldToViewportPoint(face)
		local dir = (face - cam.CFrame.Position).Unit
		local looking = onScreen and dir:Dot(cam.CFrame.LookVector) > 0.86
		Effects.setLookingAtGiant(looking and player:GetAttribute("Life") == "Outside")
		RunService.Heartbeat:Wait()
	end
	Effects.setLookingAtGiant(false)
end

function Scares.giant(index: number?)
	if index == nil then
		if giant then
			giant:Destroy()
			giant = nil
		end
		giantIndex = nil
		return
	end
	local lamps = map:FindFirstChild("Lamps")
	local lamp = lamps and lamps:FindFirstChild("Lamp" .. index)
	local spot = lamp and lamp:FindFirstChild("GiantSpot") :: BasePart?
	if not spot then
		return
	end
	Occupant.waitReady(3)
	local g = Occupant.ground(spot.Position)
	local look = (Vector3.new(0, g.Y, 8) - g) * Vector3.new(1, 0, 1)
	local cf = CFrame.lookAt(g, g + (look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)))
	local first = giant == nil
	if first then
		giant = Occupant.new("Stand", 2.6, cf)
		local m = giant :: Model
		m.Name = "Giant"
		m.Parent = folder
		local root = m.PrimaryPart
		if root then
			dimLight(root, Color3.fromRGB(255, 190, 130), 0.4, 14)
		end
		task.spawn(giantLoop)
	else
		local m = giant :: Model
		Occupant.place(m, cf)
		-- it moves only while the lamps blink: caught mid-step
		Occupant.setPose(m, "Reach")
		task.delay(0.35, function()
			if giant == m then
				Occupant.setPose(m, "Stand")
			end
		end)
	end
	giantIndex = index
	local outside = player:GetAttribute("Life") == "Outside"
	Vhs.glitch(outside and 0.55 or 0.2)
	if outside then
		Vhs.shake(0.5)
		Effects.flickerTorch(0.6)
		Ears.spike(0.4)
	end
end

function Scares.giantIndex(): number?
	return giantIndex
end

-- ------------------------------------------------------------------ the one that runs (outside)

-- The server moves an invisible part (server/Hunter); here it gets a body: stop motion, leaning
-- into the run, its steps hammering the ground, a red glow so you can see it coming.
local hunterHideUntil = 0

local function hunterLoop(p: BasePart)
	Occupant.waitReady(3)
	if not p.Parent then
		return
	end
	local size = p:GetAttribute("Size") or 1.15
	local m = Occupant.new("Stand", size, p.CFrame)
	m.Name = "Hunter"
	m.Parent = folder
	local head = m:FindFirstChild("Head") or m.PrimaryPart
	local glow = head and dimLight(head, Color3.fromRGB(255, 60, 40), 1.4, 16 * size) or nil
	local breathing = Sound.loopAt("breath_fast", p, 1.3)
	local lastSnap, lastStep, steps = 0, 0, 0
	local lastMode = ""
	local visible = true
	while p.Parent and m.Parent do
		local dt = RunService.RenderStepped:Wait()
		if not p.Parent then
			break
		end
		local t = os.clock()
		local mode = p:GetAttribute("Mode") or "warn"
		local me = player:GetAttribute("Life") == "Outside"
		if mode ~= lastMode then
			lastMode = mode
			if mode == "run" then
				Occupant.setPose(m, "Reach")
				Effects.flickerAll(0.8)
				if me then
					Ears.spike(0.8)
					Vhs.shake(0.7)
				end
			elseif mode == "warn" then
				Occupant.setPose(m, "Stand")
				Effects.flickerAll(1.4)
				if me then
					Ears.spike(0.55)
				end
			elseif mode == "door" then
				Occupant.setPose(m, "Reach")
				Vhs.shake(0.8)
			end
		end

		local hide = t < hunterHideUntil or mode == "feed"
		if hide == visible then
			visible = not hide
			setVisible(m, visible)
		end

		-- stop motion: its picture only changes every few frames, in jumps
		local interval = mode == "run" and 0.07 or 0.13
		if t - lastSnap > interval then
			lastSnap = t
			local bob, lean = 0, 0
			if mode == "run" then
				-- bent forward, the whole body bouncing with each stride
				bob = math.abs(math.sin(t * 14)) * 0.7 * size
				lean = -0.42
			elseif mode == "door" then
				lean = -0.25
				bob = rng:NextNumber(0, 0.4)
			end
			local cf = p.CFrame
				* CFrame.new(rng:NextNumber(-0.18, 0.18), bob, 0)
				* CFrame.Angles(lean, rng:NextNumber(-0.1, 0.1), rng:NextNumber(-0.12, 0.12))
			Occupant.place(m, cf)
			twitch(m, mode == "warn" and 0.2 or 0.45)
			if glow then
				glow.Brightness = mode == "run" and rng:NextNumber(1, 2.8) or rng:NextNumber(0.8, 1.6)
			end
		end

		-- far too many steps, far too fast
		if mode == "run" and t - lastStep > 0.11 then
			lastStep = t
			steps += 1
			Sound.play("step_grass_" .. (steps % 2), p, 1.6, rng:NextNumber(0.7, 0.86))
		elseif mode == "door" and t - lastStep > 0.32 then
			lastStep = t
			Sound.play("door_slam", p, 0.8, rng:NextNumber(0.8, 1))
		end

		-- the closer it gets, the worse you feel
		if me and visible then
			local d = distanceTo(p.Position + Vector3.new(0, 4, 0))
			local near = math.clamp(1 - d / 70, 0, 1)
			Ears.spike(0.3 + near * 0.6)
			if mode == "run" then
				Vhs.shake(near * near)
				if near > 0.65 and rng:NextNumber() < dt * 4 then
					Effects.flickerTorch(0.25)
				end
			end
		end
	end
	if breathing then
		breathing:Destroy()
	end
	m:Destroy()
end

local function watchHunter()
	local function added(c: Instance)
		if c.Name == "SkinHunter" and c:IsA("BasePart") then
			task.spawn(hunterLoop, c)
		end
	end
	Workspace.ChildAdded:Connect(added)
	local existing = Workspace:FindFirstChild("SkinHunter")
	if existing then
		added(existing)
	end
end

-- ------------------------------------------------------------------ being taken

local subliminal: Frame
local subliminalText: TextLabel
local caption: TextLabel

-- blood running down the lens and a few splashes on it
local function bleed()
	drips:ClearAllChildren()
	drips.Visible = true
	for _ = 1, 18 do
		local w = rng:NextNumber(0.005, 0.022)
		local d = Instance.new("Frame")
		d.BorderSizePixel = 0
		d.BackgroundColor3 = rng:NextNumber() < 0.5 and Color3.fromRGB(64, 0, 4) or Color3.fromRGB(104, 4, 8)
		d.AnchorPoint = Vector2.new(0.5, 0)
		d.Position = UDim2.fromScale(rng:NextNumber(0.02, 0.98), rng:NextNumber(-0.06, 0.04))
		d.Size = UDim2.fromScale(w, 0)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = d
		d.Parent = drips
		local info = TweenInfo.new(rng:NextNumber(0.7, 2.4), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(d, info, { Size = UDim2.fromScale(w, rng:NextNumber(0.25, 1.05)) }):Play()
	end
	for _ = 1, 10 do
		local r = rng:NextNumber(0.03, 0.15)
		local d = Instance.new("Frame")
		d.BorderSizePixel = 0
		d.BackgroundColor3 = Color3.fromRGB(86, 2, 6)
		d.BackgroundTransparency = rng:NextNumber(0, 0.35)
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale(rng:NextNumber(0.05, 0.95), rng:NextNumber(0.05, 0.75))
		d.Size = UDim2.fromScale(r, r)
		local a = Instance.new("UIAspectRatioConstraint")
		a.Parent = d
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = d
		d.Parent = drips
	end
end

-- jumpscare sounds go straight to your ears (not muffled by fear like the world's)
local function loud(name: string, volume: number, pitch: number?)
	Sound.own(name, volume, pitch)
end

-- without the uploaded sound file the scare would be silent: these few are built into every
-- Roblox client, pitched down into something ugly
local BUILT_IN = {
	slam = { "rbxasset://sounds/Rocket shot.wav", 0.3, 3 },
	crunch = { "rbxasset://sounds/glassbreak.wav", 0.42, 2.5 },
	wet = { "rbxasset://sounds/splat.wav", 0.55, 2.5 },
	whoosh = { "rbxasset://sounds/swoosh.wav", 0.5, 2 },
}
local function bang(kind: string)
	if Sound.enabled() then
		return
	end
	local spec = BUILT_IN[kind]
	if not spec then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = spec[1]
	s.PlaybackSpeed = spec[2]
	s.Volume = spec[3]
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 6)
end

-- a copy of your own body, taken before the server removes it (it is wearing you now)
local function cloneSelf(): Model?
	local c = player.Character
	if not c then
		return nil
	end
	local ok, copy = pcall(function()
		local was = c.Archivable
		c.Archivable = true
		local d = c:Clone()
		c.Archivable = was
		return d
	end)
	if not ok or not copy then
		return nil
	end
	local d = copy :: Model
	for _, x in d:GetDescendants() do
		if x:IsA("LuaSourceContainer") or x:IsA("Sound") or x:IsA("Light") or x:IsA("ProximityPrompt") then
			x:Destroy()
		elseif x:IsA("BasePart") then
			x.LocalTransparencyModifier = 0
			x.CanCollide = false
			x.CanQuery = false
			x.CanTouch = false
			x.Anchored = x.Name == "HumanoidRootPart"
		end
	end
	local hum = d:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.PlatformStand = true
	end
	d.Name = "YourDouble"
	return d
end

-- a small black room far above the map, where nothing else can be seen
local VOID = CFrame.new(0, 1800, 0)
local function voidRoom(parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = "Void"
	local function wall(size: Vector3, offset: Vector3, color: Color3)
		local w = Instance.new("Part")
		w.Anchored = true
		w.CanCollide = false
		w.CanQuery = false
		w.CanTouch = false
		w.CastShadow = false
		w.Size = size
		w.CFrame = VOID * CFrame.new(offset)
		w.Color = color
		w.Material = Enum.Material.SmoothPlastic
		w.Parent = f
	end
	local black = Color3.new(0, 0, 0)
	wall(Vector3.new(40, 1, 40), Vector3.new(0, -0.5, 0), Color3.fromRGB(26, 20, 20))
	wall(Vector3.new(40, 1, 40), Vector3.new(0, 16, 0), black)
	wall(Vector3.new(1, 17, 40), Vector3.new(-20, 7.5, 0), black)
	wall(Vector3.new(1, 17, 40), Vector3.new(20, 7.5, 0), black)
	wall(Vector3.new(40, 17, 1), Vector3.new(0, 7.5, -20), black)
	wall(Vector3.new(40, 17, 1), Vector3.new(0, 7.5, 20), black)
	f.Parent = parent
	return f
end

local function lightRig(parent: Instance, color: Color3, range: number): (Part, PointLight)
	local p = Instance.new("Part")
	p.Name = "Rig"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Parent = parent
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = 0
	l.Shadows = false
	l.Parent = p
	return p, l
end

local function setNeck(model: Model, tilt: CFrame)
	for _, j in model:GetDescendants() do
		if j:IsA("Motor6D") and j.Name == "Neck" then
			local base = j:GetAttribute("BaseC0") or j.C0
			j:SetAttribute("BaseC0", base)
			j.C0 = (base :: CFrame) * tilt
		end
	end
end

local function flashText(text: string)
	subliminalText.Text = text
	subliminal.Visible = true
end

-- What the one being taken sees. About four seconds, then black:
--   it is there, its face in yours, jerking like stop motion, the picture cutting to black;
--   it lunges into the lens; it lifts you and tears you; red, falling, black;
--   then, in the dark, someone wearing your body looks at you, and runs at you.
local function runJumpscare(_data: any, keep: { any })
	local gore = Config.GORE ~= false
	local cam = Workspace.CurrentCamera
	local double = cloneSelf()
	if double then
		table.insert(keep, double)
	end
	Occupant.waitReady(1)
	hunterHideUntil = os.clock() + 6

	cam.CameraType = Enum.CameraType.Scriptable
	local base = cam.CFrame
	local fov0 = cam.FieldOfView
	local m = Occupant.new("Reach", 1, base)
	m.Parent = folder
	table.insert(keep, m)
	local lens, lensLight = lightRig(folder, Color3.fromRGB(235, 230, 255), 9)
	local under, underLight = lightRig(folder, Color3.fromRGB(255, 30, 20), 10)
	table.insert(keep, lens)
	table.insert(keep, under)

	-- its face, `dist` studs in front of the lens
	local function put(view: CFrame, dist: number, jx: number, jy: number, roll: number)
		local target = view.Position + view.LookVector * dist + view.RightVector * jx + view.UpVector * jy
		local rot = CFrame.lookAt(target, target - view.LookVector, view.UpVector).Rotation * CFrame.Angles(0, 0, roll)
		Occupant.place(m, CFrame.new(target) * rot)
		local fp = Occupant.facePosition(m)
		Occupant.place(m, CFrame.new(target + (target - fp)) * rot)
		lens.CFrame = CFrame.new(view.Position + view.LookVector * 0.2)
		under.CFrame = CFrame.new(target - view.UpVector * 1.3 + view.LookVector * -0.3)
	end
	local function shaken(view: CFrame, amount: number): CFrame
		return view
			* CFrame.new(rng:NextNumber(-amount, amount) * 0.1, rng:NextNumber(-amount, amount) * 0.1, 0)
			* CFrame.Angles(rng:NextNumber(-amount, amount) * 0.03, rng:NextNumber(-amount, amount) * 0.03, rng:NextNumber(-amount, amount) * 0.05)
	end

	local name = string.upper(player.DisplayName ~= "" and player.DisplayName or player.Name)
	local function frame(): number
		return RunService.RenderStepped:Wait()
	end

	-- 1. it is right there. White, then its face.
	loud("scream", 2.2)
	loud("stinger", 1.6)
	loud("grab", 1.4)
	bang("slam")
	bang("crunch")
	Ears.spike(0.9)
	flash.Visible = true
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 0
	local t0 = os.clock()
	local nextSnap = 0.08 -- the white flash first
	local dist, jx, jy, roll = 1.3, 0, 0, 0
	local cut = false
	local flashed1, flashed2 = false, false
	local subUntil = 0
	twitch(m, 0.55)
	while true do
		local t = os.clock() - t0
		if t > 1.15 then
			break
		end
		if t >= nextSnap then
			-- a new "frame" of it: closer, the head somewhere else; sometimes the tape drops out
			nextSnap = t + rng:NextNumber(0.05, 0.11)
			dist = math.max(0.72, 1.3 - t * 0.55 + rng:NextNumber(-0.05, 0.05))
			jx, jy = rng:NextNumber(-0.08, 0.08), rng:NextNumber(-0.08, 0.08)
			roll = rng:NextNumber(-0.25, 0.25)
			twitch(m, 0.55)
			cut = t > 0.15 and rng:NextNumber() < 0.22
			flash.BackgroundColor3 = Color3.new(0, 0, 0)
			flash.BackgroundTransparency = cut and 0 or 1
			lensLight.Brightness = rng:NextNumber(2.5, 6)
			underLight.Brightness = rng:NextNumber(4, 10)
			if rng:NextNumber() < 0.35 then
				bang("crunch")
			end
		end
		-- your name, and what it wants, for a few frames each
		if t > 0.42 and not flashed1 then
			flashed1 = true
			flashText(name)
			subUntil = t + 0.07
		elseif t > 0.86 and not flashed2 then
			flashed2 = true
			flashText(Strings.get("j_skin"))
			subUntil = t + 0.07
		end
		subliminal.Visible = t < subUntil
		local view = shaken(base, 1.2)
		put(view, dist, jx, jy, roll)
		cam.CFrame = view
		cam.FieldOfView = fov0 - math.min(t / 1.15, 1) * 18
		frame()
	end
	subliminal.Visible = false
	flash.BackgroundTransparency = 1

	-- 2. it lunges into the lens
	loud("scream", 2.4, 0.8)
	loud("teeth", 1.6)
	bang("whoosh")
	bang("slam")
	local t1 = os.clock()
	Occupant.setTilt(m, Vector3.new(0, 0, 0))
	while os.clock() - t1 < 0.45 do
		local t = os.clock() - t1
		local k = math.clamp(t / 0.12, 0, 1)
		local view = shaken(base, 1.6)
		put(view, 0.72 - k * 0.42, 0, -0.04, k * 0.5)
		if t > 0.14 then
			twitch(m, 0.7)
		end
		flash.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
		flash.BackgroundTransparency = (math.floor(t * 30) % 2 == 0) and 0.55 or 1
		lensLight.Brightness = 8
		underLight.Brightness = 10
		cam.CFrame = view
		cam.FieldOfView = fov0 - 22
		frame()
	end

	-- 3. it lifts you, pulls, and you tear
	loud(gore and "tear" or "scream", 2, 1)
	bang("crunch")
	local side = rng:NextNumber() < 0.5 and -1 or 1
	local t2 = os.clock()
	local view = base
	while os.clock() - t2 < 0.55 do
		local t = os.clock() - t2
		local lift = math.clamp(t / 0.3, 0, 1) * 1.6
		local pull = math.clamp(t / 0.55, 0, 1)
		view = shaken(base * CFrame.new(0, lift, 0) * CFrame.Angles(lift * 0.04, 0, side * pull * pull * 0.7), 2)
		put(view, 0.6, 0, 0, side * pull)
		twitch(m, 0.4)
		flash.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
		flash.BackgroundTransparency = rng:NextNumber(0.35, 0.8)
		cam.CFrame = view
		frame()
	end
	m:Destroy()
	lensLight.Brightness = 0
	underLight.Brightness = 0
	flash.BackgroundColor3 = Color3.fromRGB(190, 0, 0)
	flash.BackgroundTransparency = 0.1
	if gore then
		bleed()
		task.delay(0.3, function()
			loud("splat", 1.4)
			bang("wet")
		end)
	end
	task.delay(0.25, function()
		loud("tinnitus", 0.9)
	end)
	local t3 = os.clock()
	while os.clock() - t3 < 1.3 do
		local t = os.clock() - t3
		local fall = math.clamp(t / 0.55, 0, 1)
		cam.CFrame = view * CFrame.new(0, -fall * fall * 4, 0) * CFrame.Angles(fall * 0.5, 0, side * (0.6 + fall * 0.9))
		local k = math.clamp((t - 0.35) / 0.6, 0, 1)
		flash.BackgroundColor3 = Color3.fromRGB(190, 0, 0):Lerp(Color3.new(0, 0, 0), k)
		flash.BackgroundTransparency = 0.1 * (1 - k)
		frame()
	end
	drips.Visible = false
	drips:ClearAllChildren()
	flash.BackgroundColor3 = Color3.new(0, 0, 0)
	flash.BackgroundTransparency = 0
	task.wait(0.4)

	-- 4. in the dark, someone is wearing you
	local room = voidRoom(folder)
	table.insert(keep, room)
	local eye = VOID * CFrame.new(0, 4.4, 7)
	local lookAt = (VOID * CFrame.new(0, 4.2, 0)).Position
	cam.CFrame = CFrame.lookAt(eye.Position, lookAt)
	cam.FieldOfView = 60
	local who: Model
	if double then
		who = double
		who.Parent = folder
	else
		who = Occupant.new("Stand", 0.62, VOID)
		who.Parent = folder
		table.insert(keep, who)
	end
	local function stand(z: number)
		local feet = VOID * CFrame.new(0, 0, z)
		local facing = CFrame.lookAt(feet.Position, Vector3.new(eye.Position.X, feet.Position.Y, eye.Position.Z))
		if who == double then
			who:PivotTo(facing * CFrame.new(0, 3, 0))
			local cf, size = who:GetBoundingBox()
			local bottom = cf.Position.Y - size.Y / 2
			who:PivotTo(who:GetPivot() + Vector3.new(0, feet.Position.Y - bottom, 0))
		else
			Occupant.place(who, facing)
		end
	end
	stand(0)
	local rig, rigLight = lightRig(folder, Color3.fromRGB(255, 40, 30), 12)
	table.insert(keep, rig)
	rig.CFrame = VOID * CFrame.new(0, 0.6, 1.6)
	caption.Text = ""
	caption.Visible = true
	local line = Strings.get("j_now_you")
	loud("whisper", 1.4, 0.85)
	local t4 = os.clock()
	while os.clock() - t4 < 1.35 do
		local t = os.clock() - t4
		flash.BackgroundTransparency = math.clamp(t / 0.5, 0, 1) * 0.92
		rigLight.Brightness = 1.6 + rng:NextNumber(-0.3, 0.3)
		-- its head slowly falls to one side, the way the Occupant holds its own
		if who == double then
			local k = math.clamp(t / 1.0, 0, 1)
			setNeck(who, CFrame.Angles(0.15 * k, 0.2 * k, 0.95 * k))
		else
			twitch(who, 0.05)
		end
		local n = math.clamp(math.floor((t - 0.3) / 0.05), 0, utf8.len(line) or #line)
		local cutAt = utf8.offset(line, n + 1) or (#line + 1)
		caption.Text = string.sub(line, 1, cutAt - 1)
		cam.CFrame = CFrame.lookAt(eye.Position, lookAt) * CFrame.Angles(0, 0, math.sin(t * 2) * 0.01)
		frame()
	end

	-- and it runs into you
	loud("scream", 2.4, 0.65)
	loud("stinger", 1.4, 0.9)
	bang("slam")
	if who == double then
		setNeck(who, CFrame.Angles(-0.2, 0, -0.4))
	end
	rigLight.Brightness = 4
	local t5 = os.clock()
	while os.clock() - t5 < 0.16 do
		local k = math.clamp((os.clock() - t5) / 0.14, 0, 1)
		stand(k * 6.2)
		rig.CFrame = VOID * CFrame.new(0, 0.6, 1.6 + k * 6)
		cam.CFrame = shaken(CFrame.lookAt(eye.Position, lookAt), 1.5)
		frame()
	end
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 0
	frame()
	frame()
	flash.BackgroundColor3 = Color3.new(0, 0, 0)
	caption.Visible = false
	cam.FieldOfView = fov0
end

function Scares.jumpscare(data: any)
	task.spawn(function()
		player:SetAttribute("Jumpscare", true)
		local cam = Workspace.CurrentCamera
		local oldType = cam.CameraType
		local oldFov = cam.FieldOfView
		local oldCf = cam.CFrame
		local keep: { any } = {}
		local ok, err = pcall(runJumpscare, data, keep)
		-- it always ends on black, under the "taken" card
		flash.Visible = true
		flash.BackgroundColor3 = Color3.new(0, 0, 0)
		flash.BackgroundTransparency = 0
		player:SetAttribute("Jumpscare", false)
		task.wait(0.15)
		for _, x in keep do
			if typeof(x) == "Instance" then
				x:Destroy()
			end
		end
		subliminal.Visible = false
		caption.Visible = false
		drips.Visible = false
		drips:ClearAllChildren()
		flash.Visible = false
		cam.FieldOfView = oldFov
		cam.CFrame = oldCf -- back where you were, never left in the dark room
		cam.CameraType = oldType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or oldType
		if not ok then
			task.spawn(error, "[SKIN] susto: " .. tostring(err), 0)
		end
	end)
end

-- what everyone else sees (see Gore)
function Scares.taken(data: any)
	local pos = type(data) == "table" and data.pos or nil
	-- the one that was running steps aside: the others see it tear the body (Gore)
	hunterHideUntil = os.clock() + 3.5
	if typeof(pos) == "Vector3" then
		Sound.play("scream", pos, 1, 0.82)
		local near = math.clamp(1 - distanceTo(pos) / 70, 0, 1)
		Vhs.glitch(0.3 + near * 0.6)
		Ears.spike(0.45 + near * 0.45)
		local char = data.char
		local by = data.by
		Gore.tear({
			pos = pos,
			char = (typeof(char) == "Instance" and char:IsA("Model")) and char or nil,
			by = (typeof(by) == "Instance" and by:IsA("Model")) and by or nil,
			outside = data.outside == true,
		})
	else
		Vhs.glitch(0.4)
	end
	Effects.flickerAll(1.3)
end

function Scares.rewind()
	Vhs.rewind(2)
	Sound.play("rewind", nil, 0.9)
	Effects.flickerTorch(1)
end

function Scares.handle(kind: string, data: any)
	if kind == "reveal" and typeof(data) == "CFrame" then
		Scares.reveal(data)
	elseif kind == "jumpscare" then
		Scares.jumpscare(data)
	elseif kind == "taken" then
		Scares.taken(data)
	elseif kind == "rewind" then
		Scares.rewind()
	end
end

function Scares.init(st: Folder, m: Model)
	state = st
	map = m
	folder = Instance.new("Folder")
	folder.Name = "SkinLocal"
	folder.Parent = Workspace
	local g = Instance.new("ScreenGui")
	g.Name = "Scare"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = 9
	g.Parent = player:WaitForChild("PlayerGui")
	flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BorderSizePixel = 0
	flash.Visible = false
	flash.ZIndex = 1
	flash.Parent = g
	drips = Instance.new("Frame")
	drips.Name = "Drips"
	drips.Size = UDim2.fromScale(1, 1)
	drips.BackgroundTransparency = 1
	drips.ClipsDescendants = true
	drips.ZIndex = 2
	drips.Visible = false
	drips.Parent = g
	-- a few frames of huge red words, between the frames of its face
	subliminal = Instance.new("Frame")
	subliminal.Name = "Subliminal"
	subliminal.Size = UDim2.fromScale(1, 1)
	subliminal.BackgroundColor3 = Color3.new(0, 0, 0)
	subliminal.BorderSizePixel = 0
	subliminal.Visible = false
	subliminal.ZIndex = 5
	subliminal.Parent = g
	subliminalText = Instance.new("TextLabel")
	subliminalText.BackgroundTransparency = 1
	subliminalText.Size = UDim2.fromScale(0.94, 0.5)
	subliminalText.Position = UDim2.fromScale(0.03, 0.25)
	subliminalText.Font = Enum.Font.Arcade
	subliminalText.TextScaled = true
	subliminalText.TextColor3 = Color3.fromRGB(220, 0, 10)
	subliminalText.ZIndex = 6
	subliminalText.Parent = subliminal
	-- the line typed under it at the very end
	caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.BackgroundTransparency = 1
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.fromScale(0.5, 0.9)
	caption.Size = UDim2.fromScale(0.8, 0.07)
	caption.Font = Enum.Font.Arcade
	caption.TextScaled = true
	caption.TextColor3 = Color3.fromRGB(236, 236, 230)
	caption.TextStrokeTransparency = 0.4
	caption.Visible = false
	caption.ZIndex = 7
	caption.Parent = g
	Gore.init(folder, map, g)
	watchHunter()
	state:GetAttributeChangedSignal("Phase"):Connect(function()
		if state:GetAttribute("Phase") ~= "Night" then
			Scares.giant(nil)
			Gore.clear()
		end
	end)
end

return Scares
