-- The whole game is a tape: only the VCR's on-screen text (PLAY, the counter, the date, the
-- night). No static or picture effects over the screen; glitches only shake the picture a little.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Strings = require(ReplicatedStorage.Shared.Strings)

local Vhs = {}

local player = Players.LocalPlayer
local state: Folder
local gui: ScreenGui
local osd: { [string]: TextLabel } = {}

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

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Vhs"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20 -- over the HUD too: everything is on the tape
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.Parent = player:WaitForChild("PlayerGui")

	label("Mode", UDim2.new(0.04, 0, 0.05, 0), Vector2.new(0, 0), Enum.TextXAlignment.Left)
	label("Night", UDim2.new(0.96, 0, 0.05, 0), Vector2.new(1, 0), Enum.TextXAlignment.Right)
	label("Clock", UDim2.new(0.04, 0, 0.93, 0), Vector2.new(0, 1), Enum.TextXAlignment.Left)
	label("Date", UDim2.new(0.96, 0, 0.93, 0), Vector2.new(1, 1), Enum.TextXAlignment.Right)
	label("Speed", UDim2.new(0.04, 0, 0.1, 0), Vector2.new(0, 0), Enum.TextXAlignment.Left)
	osd.Speed.Text = "SP"
	osd.Date.Text = Strings.get("osd_date")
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

local lastOsd = 0
local rng = Random.new()

local function step(dt: number)
	local t = os.clock()
	glitch = math.max(0, glitch - dt * 0.9)
	rewinding = math.max(0, rewinding - dt)
	if t - lastOsd > 1 / 15 then
		lastOsd = t
		updateOsd(t)
	end
end

-- after the camera scripts: a glitch wobbles the picture a little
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

-- how bad the tape is (kept for the callers; there is no picture effect any more)
function Vhs.setBase(_v: number) end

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
