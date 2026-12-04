-- What the Occupant does on screen: unfolding when a copy is thrown out, standing under the
-- street lamps, and what it does when it takes you (see Gore for what the others see).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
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

-- ------------------------------------------------------------------ being taken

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

-- what the one being taken sees: it grabs you, lifts you, pulls, and you tear. Red, then black.
function Scares.jumpscare(data: any)
	task.spawn(function()
		local outside = type(data) == "table" and data.outside == true
		local gore = Config.GORE ~= false
		Occupant.waitReady(1.5)
		local cam = Workspace.CurrentCamera
		local oldType = cam.CameraType
		local oldFov = cam.FieldOfView
		cam.CameraType = Enum.CameraType.Scriptable
		local base = cam.CFrame
		local size = outside and 2.6 or 1
		-- its arms come at you from both sides of the screen
		local m = Occupant.new("Reach", size, base)
		m.Parent = folder
		local root = m.PrimaryPart :: BasePart?
		local light: PointLight? = nil
		local head = m:FindFirstChild("Head") or root
		if head then
			light = dimLight(head, Color3.fromRGB(255, 70, 50), 5, 12 * size)
		end

		-- keep its face right in front of the lens
		local function put(at: CFrame, dist: number, jx: number, jy: number)
			local target = at.Position + at.LookVector * dist + at.RightVector * jx + at.UpVector * jy
			local facing = CFrame.lookAt(target, target - at.LookVector, at.UpVector)
			local flat = CFrame.lookAt(Vector3.zero, -at.LookVector * Vector3.new(1, 0, 1) + Vector3.new(0, 0, 1e-3))
			local rot = outside and flat or facing.Rotation
			Occupant.place(m, CFrame.new(target) * rot)
			local fp = Occupant.facePosition(m)
			Occupant.place(m, CFrame.new(target + (target - fp)) * rot)
		end

		Sound.play("scream", nil, 1)
		Sound.play("stinger", nil, 0.9)
		flash.Visible = true
		local RIP = 1.05
		local side = rng:NextNumber() < 0.5 and -1 or 1
		local t0 = os.clock()
		local last = 0
		local tore = false
		local view = base
		while os.clock() - t0 < RIP do
			local t = os.clock() - t0
			if not tore and t > RIP - 0.5 then
				tore = true
				Sound.play(gore and "tear" or "scream", nil, 1)
			end
			local lunge = math.clamp(t / 0.14, 0, 1)
			local dist = (outside and 6.5 or 2.7) - lunge * (outside and 3.6 or 1.55)
			-- lifted off the floor, then twisted as it pulls
			local lift = math.clamp((t - 0.1) / 0.3, 0, 1) * 1.6
			local pull = math.clamp((t - 0.5) / (RIP - 0.5), 0, 1)
			if t - last > 0.045 then
				last = t
				twitch(m, 0.3)
				flash.BackgroundColor3 = rng:NextNumber() > 0.5 and Color3.fromRGB(200, 0, 0) or Color3.new(1, 1, 1)
				flash.BackgroundTransparency = rng:NextNumber(0.55, 0.92)
				if light then
					light.Brightness = rng:NextNumber(2, 9)
				end
			end
			view = base
				* CFrame.new(0, lift, 0)
				* CFrame.Angles(lift * 0.04, 0, rng:NextNumber(-0.05, 0.05) + side * pull * pull * 0.6)
			put(view, dist, rng:NextNumber(-0.04, 0.04), rng:NextNumber(-0.04, 0.04))
			cam.CFrame = view
			cam.FieldOfView = oldFov - pull * 16
			Vhs.glitch(1)
			Vhs.shake(1.2 + pull)
			RunService.RenderStepped:Wait()
		end

		-- torn: red, the world falling and turning behind it, then black
		m:Destroy()
		flash.BackgroundColor3 = Color3.fromRGB(190, 0, 0)
		flash.BackgroundTransparency = 0.15
		if gore then
			bleed()
			task.delay(0.35, function()
				Sound.play("splat", nil, 0.9)
			end)
		end
		Vhs.glitch(1)
		Vhs.shake(2)
		task.delay(0.2, function()
			Sound.play("tinnitus", nil, 0.6)
		end)
		local t1 = os.clock()
		while os.clock() - t1 < 2.6 do
			local t = os.clock() - t1
			local fall = math.clamp(t / 0.55, 0, 1)
			cam.CFrame = view * CFrame.new(0, -fall * fall * 4, 0) * CFrame.Angles(fall * 0.5, 0, side * (0.6 + fall * 0.9))
			if t < 0.6 then
				flash.BackgroundTransparency = 0.15 * (1 - t / 0.6)
			else
				flash.BackgroundTransparency = 0
				local k = math.clamp((t - 0.6) / 0.7, 0, 1)
				flash.BackgroundColor3 = Color3.fromRGB(190, 0, 0):Lerp(Color3.new(0, 0, 0), k)
			end
			if t > 2 then
				local f = (t - 2) / 0.6
				for _, d in drips:GetChildren() do
					if d:IsA("Frame") then
						d.BackgroundTransparency = math.max(d.BackgroundTransparency, f)
					end
				end
			end
			RunService.RenderStepped:Wait()
		end
		drips.Visible = false
		drips:ClearAllChildren()
		flash.Visible = false
		cam.FieldOfView = oldFov
		cam.CameraType = oldType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or oldType
	end)
end

-- what everyone else sees (see Gore)
function Scares.taken(data: any)
	local pos = type(data) == "table" and data.pos or nil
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
	Gore.init(folder, map, g)
	state:GetAttributeChangedSignal("Phase"):Connect(function()
		if state:GetAttribute("Phase") ~= "Night" then
			Scares.giant(nil)
			Gore.clear()
		end
	end)
end

return Scares
