-- The whole game is a tape: scanlines, noise, a tracking band, the VCR's on-screen text,
-- and glitches when something happens.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local AssetService = game:GetService("AssetService")

local Config = require(ReplicatedStorage.Shared.Config)
local Strings = require(ReplicatedStorage.Shared.Strings)

local Vhs = {}

local player = Players.LocalPlayer
local state: Folder
local gui: ScreenGui
local noise: ImageLabel? = nil
local noiseImg: EditableImage? = nil
local noiseBuf: buffer? = nil
local NW, NH = 128, 72
local band: Frame
local tear: { Frame } = {}
local dropouts: { Frame } = {}
local osd: { [string]: TextLabel } = {}
local blur: BlurEffect
local grade: ColorCorrectionEffect

local base = 0.25 -- how bad the tape is right now (0..1), set from the game state
local glitch = 0 -- extra, decays
local shakeAmt = 0
local rewinding = 0
local OSD_FONT = Enum.Font.Arcade
local menuSince = os.clock()
local WHITE = Color3.fromRGB(236, 236, 230)

local function label(name: string, pos: UDim2, anchor: Vector2, align: Enum.TextXAlignment): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Font = OSD_FONT
	t.TextColor3 = WHITE
	t.TextStrokeTransparency = 0.55
	t.TextStrokeColor3 = Color3.new(0, 0, 0)
	t.TextScaled = true
	t.Size = UDim2.new(0.34, 0, 0.045, 0)
	t.Position = pos
	t.AnchorPoint = anchor
	t.TextXAlignment = align
	t.Text = ""
	t.ZIndex = 20
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 34
	c.MinTextSize = 10
	c.Parent = t
	t.Parent = gui
	osd[name] = t
	return t
end

local function edge(name: string, size: UDim2, pos: UDim2, rot: number)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = pos
	f.ZIndex = 2
	local g = Instance.new("UIGradient")
	g.Rotation = rot
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.5, 0.8),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	f.Parent = gui
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Vhs"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20 -- over the HUD too: everything is on the tape
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.Parent = player:WaitForChild("PlayerGui")

	-- vignette
	edge("Top", UDim2.new(1, 0, 0.22, 0), UDim2.new(0, 0, 0, 0), 90)
	edge("Bottom", UDim2.new(1, 0, 0.22, 0), UDim2.new(0, 0, 0.78, 0), -90)
	edge("Left", UDim2.new(0.18, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0)
	edge("Right", UDim2.new(0.18, 0, 1, 0), UDim2.new(0.82, 0, 0, 0), 180)

	-- scanlines
	local lines = Instance.new("Frame")
	lines.Name = "Scanlines"
	lines.BackgroundTransparency = 1
	lines.Size = UDim2.fromScale(1, 1)
	lines.ZIndex = 3
	lines.Parent = gui
	local N = 180
	for i = 0, N - 1 do
		local l = Instance.new("Frame")
		l.BorderSizePixel = 0
		l.BackgroundColor3 = Color3.new(0, 0, 0)
		l.BackgroundTransparency = 0.82
		l.Size = UDim2.new(1, 0, 0, 1)
		l.Position = UDim2.new(0, 0, i / N, 0)
		l.ZIndex = 3
		l.Parent = lines
	end

	-- moving noise (an EditableImage when allowed)
	local ok = pcall(function()
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(NW, NH) })
		local lbl = Instance.new("ImageLabel")
		lbl.Name = "Noise"
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.ImageContent = Content.fromObject(img)
		lbl.ResampleMode = Enum.ResamplerMode.Pixelated
		lbl.ImageTransparency = 0.9
		lbl.ZIndex = 4
		lbl.Parent = gui
		noise = lbl
		noiseImg = img
		noiseBuf = buffer.create(NW * NH * 4)
	end)
	if not ok then
		noise = nil
	end

	-- white specks and lines that come and go
	for i = 1, 14 do
		local d = Instance.new("Frame")
		d.Name = "Dropout" .. i
		d.BorderSizePixel = 0
		d.BackgroundColor3 = Color3.fromRGB(235, 235, 235)
		d.Visible = false
		d.ZIndex = 5
		d.Parent = gui
		dropouts[i] = d
	end

	-- the tracking band: a soft bright stripe crawling down the picture
	band = Instance.new("Frame")
	band.Name = "Tracking"
	band.BorderSizePixel = 0
	band.BackgroundColor3 = Color3.fromRGB(200, 200, 200)
	band.Size = UDim2.new(1, 0, 0.06, 0)
	band.ZIndex = 5
	local bg = Instance.new("UIGradient")
	bg.Rotation = 90
	bg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 0.86),
		NumberSequenceKeypoint.new(0.52, 0.55),
		NumberSequenceKeypoint.new(0.6, 0.88),
		NumberSequenceKeypoint.new(1, 1),
	})
	bg.Parent = band
	band.Parent = gui

	-- horizontal tears during glitches
	for i = 1, 6 do
		local t = Instance.new("Frame")
		t.Name = "Tear" .. i
		t.BorderSizePixel = 0
		t.Visible = false
		t.ZIndex = 6
		t.Parent = gui
		tear[i] = t
	end

	label("Mode", UDim2.new(0.04, 0, 0.05, 0), Vector2.new(0, 0), Enum.TextXAlignment.Left)
	label("Night", UDim2.new(0.96, 0, 0.05, 0), Vector2.new(1, 0), Enum.TextXAlignment.Right)
	label("Clock", UDim2.new(0.04, 0, 0.93, 0), Vector2.new(0, 1), Enum.TextXAlignment.Left)
	label("Date", UDim2.new(0.96, 0, 0.93, 0), Vector2.new(1, 1), Enum.TextXAlignment.Right)
	label("Speed", UDim2.new(0.04, 0, 0.1, 0), Vector2.new(0, 0), Enum.TextXAlignment.Left)
	osd.Speed.Text = "SP"
	osd.Date.Text = Strings.get("osd_date")

	local cam = Workspace.CurrentCamera
	blur = Instance.new("BlurEffect")
	blur.Name = "VhsBlur"
	blur.Size = 2
	blur.Parent = cam
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "VhsGrade"
	grade.Parent = cam
end

-- ------------------------------------------------------------------ OSD text

local function clockText(): string
	local phase = state:GetAttribute("Phase")
	if phase == "Night" then
		local start = state:GetAttribute("NightStart") or 0
		local len = state:GetAttribute("NightLength") or Config.NIGHT_LENGTH
		local f = math.clamp((Workspace:GetServerTimeNow() - start) / len, 0, 1)
		local hours = Config.START_HOUR + f * (Config.END_HOUR - Config.START_HOUR)
		local h = math.floor(hours) % 24
		local m = math.floor((hours % 1) * 60)
		return string.format("%02d:%02d", h, m)
	elseif phase == "Dawn" or phase == "Ending" then
		return "06:00"
	elseif phase == "Menu" then
		-- the tape counter, running since you sat down
		local t = math.floor(os.clock() - menuSince)
		return string.format("%d:%02d:%02d", t // 3600, (t // 60) % 60, t % 60)
	end
	return "--:--"
end

local function updateOsd(t: number)
	local phase = state:GetAttribute("Phase")
	local night = state:GetAttribute("Night") or 0
	if rewinding > 0 or phase == "Leaving" then
		osd.Mode.Text = "◀◀ REW"
	elseif phase == "Lobby" then
		osd.Mode.Text = (math.floor(t * 1.4) % 2 == 0) and Strings.get("pause") or ""
	else
		osd.Mode.Text = Strings.get("tape")
	end
	osd.Night.Text = night > 0 and Strings.get("night", night) or ""
	osd.Clock.Text = clockText()
	osd.Speed.Visible = rewinding <= 0
end

-- ------------------------------------------------------------------ per frame

local lastNoise = 0
local bandY = -0.1
local bandSpeed = 0.035
local rng = Random.new()

local function updateNoise(strength: number)
	if not noise or not noiseImg or not noiseBuf then
		return
	end
	local buf = noiseBuf :: buffer
	for i = 0, NW * NH - 1 do
		local v = rng:NextInteger(0, 255)
		buffer.writeu32(buf, i * 4, v + v * 256 + v * 65536 + 255 * 16777216)
	end
	-- a few bright horizontal streaks inside the noise itself
	for _ = 1, math.floor(strength * 6) do
		local y = rng:NextInteger(0, NH - 1)
		local x0 = rng:NextInteger(0, NW - 1)
		for x = x0, math.min(NW - 1, x0 + rng:NextInteger(6, 40)) do
			buffer.writeu32(buf, (y * NW + x) * 4, 0xFFF0F0F0)
		end
	end
	local img = noiseImg :: EditableImage
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(NW, NH), buf)
	local lbl = noise :: ImageLabel
	lbl.ImageTransparency = 0.93 - strength * 0.5
end

local function step(dt: number)
	local t = os.clock()
	glitch = math.max(0, glitch - dt * 0.9)
	rewinding = math.max(0, rewinding - dt)
	local s = math.clamp(base + glitch + (rewinding > 0 and 0.6 or 0), 0, 1)

	if t - lastNoise > 1 / 15 then
		lastNoise = t
		updateNoise(s)
		updateOsd(t)
		for _, d in dropouts do
			if rng:NextNumber() < s * 0.35 then
				d.Visible = true
				local w = rng:NextNumber(0.01, 0.25)
				d.Size = UDim2.new(w, 0, 0, rng:NextInteger(1, 3))
				d.Position = UDim2.new(rng:NextNumber(0, 1 - w), 0, rng:NextNumber(), 0)
				d.BackgroundTransparency = rng:NextNumber(0.2, 0.7)
			else
				d.Visible = false
			end
		end
		for i, tr in tear do
			if s > 0.45 and rng:NextNumber() < (s - 0.4) then
				tr.Visible = true
				local h = rng:NextNumber(0.004, 0.05)
				tr.Size = UDim2.new(1, 0, h, 0)
				tr.Position = UDim2.new(rng:NextNumber(-0.08, 0.08), 0, rng:NextNumber(), 0)
				local g = rng:NextInteger(0, 60)
				tr.BackgroundColor3 = (i % 3 == 0) and Color3.fromRGB(230, 230, 230) or Color3.fromRGB(g, g, g + 8)
				tr.BackgroundTransparency = rng:NextNumber(0.1, 0.6)
			else
				tr.Visible = false
			end
		end
	end

	bandY += dt * (bandSpeed + s * 0.5)
	if bandY > 1.1 then
		bandY = -0.15
		bandSpeed = rng:NextNumber(0.02, 0.07)
	end
	band.Position = UDim2.new(0, 0, bandY, 0)
	band.BackgroundTransparency = 0.6 - s * 0.4

	blur.Size = 2 + s * 6 + (rewinding > 0 and 8 or 0)
	grade.Saturation = -0.05 - s * 0.25
	grade.Contrast = 0.05 + s * 0.15
	grade.TintColor = rewinding > 0 and Color3.fromRGB(210, 225, 255) or Color3.new(1, 1, 1)
end

-- after the camera scripts: the tape wobbles the picture
local function shakeCamera(dt: number)
	local s = math.max(shakeAmt, glitch * 0.25, rewinding > 0 and 0.5 or 0)
	shakeAmt = math.max(0, shakeAmt - dt * 1.6)
	if s <= 0.01 then
		return
	end
	local cam = Workspace.CurrentCamera
	local j = s * 0.03
	cam.CFrame = cam.CFrame
		* CFrame.new(rng:NextNumber(-j, j), rng:NextNumber(-j, j) * 2, 0)
		* CFrame.Angles(0, 0, rng:NextNumber(-j, j))
end

-- ------------------------------------------------------------------ API

function Vhs.setBase(v: number)
	base = math.clamp(v, 0, 1)
end

function Vhs.glitch(amount: number)
	glitch = math.max(glitch, amount)
end

function Vhs.shake(amount: number)
	shakeAmt = math.max(shakeAmt, amount)
end

function Vhs.rewind(seconds: number?)
	rewinding = seconds or 1.4
	glitch = math.max(glitch, 0.6)
end

function Vhs.gui(): ScreenGui
	return gui
end

function Vhs.init(st: Folder)
	state = st
	build()
	RunService.RenderStepped:Connect(step)
	RunService:BindToRenderStep("SkinVhsShake", Enum.RenderPriority.Camera.Value + 2, shakeCamera)
end

return Vhs
