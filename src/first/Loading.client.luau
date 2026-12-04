-- The first thing anyone sees: a black screen and a tape being loaded (replaces Roblox's
-- loading screen). If you came from the lobby, the lobby's "rewinding" screen stays up instead.
--
-- It also watches the start-up: consoles have no developer console, so if the game does not
-- open, this screen says where it stopped and shows the errors (the server's too) instead of
-- fading to black. Errors after start-up are shown only to the game's owner.
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ScriptContext = game:GetService("ScriptContext")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

ReplicatedFirst:RemoveDefaultLoadingScreen()

-- ------------------------------------------------------------------ errors

local clientLines: { string } = {}
local serverText = ""
local refreshPanel: () -> () = function() end

local function addLine(text: string)
	text = string.gsub(text, "%s+$", "")
	for _, l in clientLines do
		if l == text then
			return
		end
	end
	table.insert(clientLines, text)
	while #clientLines > 8 do
		table.remove(clientLines, 1)
	end
	refreshPanel()
end

ScriptContext.Error:Connect(function(message: string, trace: string, _script: Instance?)
	local where = ""
	for line in string.gmatch(trace or "", "[^\n]+") do
		where = line
		break
	end
	addLine(message .. (where ~= "" and ("  @ " .. where) or ""))
end)
LogService.MessageOut:Connect(function(message: string, kind: Enum.MessageType)
	if kind == Enum.MessageType.MessageWarning and string.find(message, "[SKIN]", 1, true) then
		addLine(message)
	end
end)

local function isOwner(): boolean
	if RunService:IsStudio() then
		return true
	end
	return game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
end

local function stages(): string
	local c = player:GetAttribute("SkinBoot") or "?"
	local s = ReplicatedStorage:GetAttribute("SkinServerStage") or "?"
	return string.format("cliente: %s   ·   servidor: %s", tostring(c), tostring(s))
end

-- ------------------------------------------------------------------ the error panel

local panel: ScreenGui? = nil
local panelText: TextLabel? = nil
local stuck = false

local function ensurePanel()
	if panel then
		return
	end
	local g = Instance.new("ScreenGui")
	g.Name = "SkinErrors"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = 1000
	local box = Instance.new("TextLabel")
	box.Name = "Text"
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.new(0.5, 0, 0.95, 0)
	box.Size = UDim2.new(0.9, 0, 0.34, 0)
	box.BackgroundColor3 = Color3.new(0, 0, 0)
	box.BackgroundTransparency = 0.2
	box.BorderSizePixel = 0
	box.TextColor3 = Color3.fromRGB(255, 120, 110)
	box.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json")
	box.TextSize = 17
	box.TextWrapped = true
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextYAlignment = Enum.TextYAlignment.Top
	box.Text = ""
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 10)
	pad.Parent = box
	box.Parent = g
	g.Parent = playerGui
	panel = g
	panelText = box
end

refreshPanel = function()
	local any = #clientLines > 0 or serverText ~= ""
	if not stuck and not (any and isOwner()) then
		return
	end
	ensurePanel()
	local out = {}
	if stuck then
		table.insert(out, "A FITA TRAVOU AO ABRIR (mande uma foto desta tela)")
	else
		table.insert(out, "ERROS (só o dono do jogo vê isto)")
	end
	table.insert(out, stages())
	if #clientLines > 0 then
		table.insert(out, "— cliente —")
		for _, l in clientLines do
			table.insert(out, l)
		end
	end
	if serverText ~= "" then
		table.insert(out, "— servidor —")
		table.insert(out, serverText)
	end
	if not any then
		table.insert(out, "(nenhum erro registrado: está esperando)")
	end
	local text = table.concat(out, "\n")
	if #text > 2400 then
		text = string.sub(text, 1, 2400) .. "…"
	end
	(panelText :: TextLabel).Text = text
end

task.spawn(function()
	local log = ReplicatedStorage:WaitForChild("SkinServerLog", 120) :: StringValue?
	if not log then
		return
	end
	local function read()
		serverText = string.gsub(log.Value, "%s+$", "")
		refreshPanel()
	end
	log.Changed:Connect(read)
	read()
end)
ReplicatedStorage:GetAttributeChangedSignal("SkinServerStage"):Connect(function()
	refreshPanel()
end)
player:GetAttributeChangedSignal("SkinBoot"):Connect(function()
	refreshPanel()
end)

-- ------------------------------------------------------------------ the tape loader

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

local gui: ScreenGui? = nil
pcall(function()
	gui = TeleportService:GetArrivingTeleportGui()
end)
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
-- the client scripts build their screens; then the tape plays. If they never do, the tape
-- stays up and says why (never a black screen).
local function opened(): boolean
	return playerGui:FindFirstChild("Menu") ~= nil or playerGui:FindFirstChild("Hud") ~= nil
end
local t0 = os.clock()
while not opened() do
	if not stuck and os.clock() - t0 > 20 then
		stuck = true
		base = pt and "A FITA TRAVOU" or "THE TAPE IS STUCK"
	end
	if stuck then
		refreshPanel()
		task.wait(1)
	else
		task.wait(0.1)
	end
end
if stuck then
	stuck = false
	if panel and not (#clientLines > 0 or serverText ~= "") then
		panel:Destroy()
		panel = nil
		panelText = nil
	else
		refreshPanel()
	end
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
-- the owner's error panel goes away by itself after a while
task.delay(45, function()
	if panel then
		panel.Enabled = false
	end
end)
