-- The first thing anyone sees: a black screen and a tape being loaded (replaces Roblox's
-- loading screen). If you came from the lobby, the lobby's "rewinding" screen stays up instead.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

ReplicatedFirst:RemoveDefaultLoadingScreen()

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
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(0.5, 0, 0.06, 0)
	t.Position = UDim2.new(0.05, 0, 0.06, 0)
	t.Font = Enum.Font.Arcade
	t.TextColor3 = Color3.fromRGB(232, 230, 222)
	t.TextScaled = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Text = "▶ PLAY"
	t.Parent = bg
	local s = Instance.new("TextLabel")
	s.BackgroundTransparency = 1
	s.Size = UDim2.new(0.5, 0, 0.12, 0)
	s.Position = UDim2.new(0.25, 0, 0.44, 0)
	s.Font = Enum.Font.GothamBlack
	s.TextColor3 = Color3.fromRGB(232, 230, 222)
	s.TextScaled = true
	s.Text = "SKIN"
	s.Parent = bg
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
