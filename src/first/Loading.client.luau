-- The first thing anyone sees: a black screen and a tape being loaded (replaces Roblox's
-- loading screen). If you came from the lobby, the lobby's "rewinding" screen stays up instead.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

ReplicatedFirst:RemoveDefaultLoadingScreen()

local function family(name: string): string
	return "rbxasset://fonts/families/" .. name .. ".json"
end

local BONE = Color3.fromRGB(232, 226, 210)
local pt = false
pcall(function()
	pt = string.sub(string.lower(game:GetService("LocalizationService").RobloxLocaleId), 1, 2) == "pt"
end)

local function label(parent: Instance, text: string, font: Font, size: UDim2, pos: UDim2, color: Color3, max: number): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.FontFace = font
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = true
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = max
	c.Parent = t
	t.Parent = parent
	return t
end

local gui = TeleportService:GetArrivingTeleportGui()
if not gui then
	local g = Instance.new("ScreenGui")
	g.Name = "SkinLoading"
	g.IgnoreGuiInset = true
	g.DisplayOrder = 100
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(0, 0, 0)
	bg.BorderSizePixel = 0
	bg.Parent = g
	local osd = label(bg, pt and "REPRODUZIR ▶" or "PLAY ▶", Font.new(family("PressStart2P")), UDim2.new(0.34, 0, 0.045, 0), UDim2.new(0.04, 0, 0.05, 0), BONE, 34)
	osd.TextXAlignment = Enum.TextXAlignment.Left
	-- the title, its colours slipping apart like a worn tape
	for _, spec in { { Color3.fromRGB(255, 0, 40), 0.35, -0.004 }, { Color3.fromRGB(0, 220, 255), 0.55, 0.004 }, { BONE, 0, 0 } } do
		local l = label(bg, "S K I N", Font.new(family("GothamSSm"), Enum.FontWeight.Heavy), UDim2.new(0.6, 0, 0.16, 0), UDim2.new(0.2 + spec[3], 0, 0.38, 0), spec[1], 160)
		l.TextTransparency = spec[2]
	end
	local track = Instance.new("Frame")
	track.BorderSizePixel = 0
	track.BackgroundColor3 = Color3.fromRGB(70, 66, 60)
	track.Size = UDim2.new(0.22, 0, 0, 3)
	track.Position = UDim2.new(0.39, 0, 0.59, 0)
	track.Parent = bg
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = Color3.fromRGB(196, 26, 30)
	bar.Size = UDim2.fromScale(0, 1)
	bar.Parent = track
	local t = label(bg, pt and "CARREGANDO A FITA" or "LOADING THE TAPE", Font.new(family("RobotoMono"), Enum.FontWeight.Bold), UDim2.new(0.4, 0, 0.03, 0), UDim2.new(0.3, 0, 0.61, 0), Color3.fromRGB(156, 150, 138), 20)
	t.Name = "Text"
	TweenService:Create(bar, TweenInfo.new(6, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(0.9, 1) }):Play()
	gui = g
end
local screen = gui :: ScreenGui
screen.Name = "SkinLoading"
screen.ResetOnSpawn = false
screen.Parent = playerGui

-- a blinking tape counter while things load
local text = screen:FindFirstChild("Text", true) :: TextLabel?
local base = text and text.Text or ""
local done = false
task.spawn(function()
	local n = 0
	while not done do
		n += 1
		if text then
			text.Text = base .. string.rep(".", n % 4)
		end
		task.wait(0.4)
	end
end)

if not game:IsLoaded() then
	game.Loaded:Wait()
end
-- the client scripts build their screens; then the tape plays
local t0 = os.clock()
while os.clock() - t0 < 25 do
	if playerGui:FindFirstChild("Menu") or playerGui:FindFirstChild("Hud") then
		break
	end
	task.wait(0.1)
end
task.wait(0.6)
done = true
for _, d in screen:GetDescendants() do
	if d:IsA("Frame") then
		TweenService:Create(d, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
	elseif d:IsA("TextLabel") then
		TweenService:Create(d, TweenInfo.new(1.2), { TextTransparency = 1 }):Play()
	end
end
task.wait(1.3)
screen:Destroy()
