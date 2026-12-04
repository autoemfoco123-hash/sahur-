-- The main menu and the lobby.
-- Behind the menu: a dark hallway, and at the far end someone wearing your avatar. Every time
-- the bulbs blink it is closer. Then it is not you any more.
-- In front: PLAY (choose a tape or record a new one for 1 to 8 people), HOW TO PLAY, CREDITS.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)
local Occupant = require(script.Parent.Occupant)

local Menu = {}

local player = Players.LocalPlayer
local open = false
local rng = Random.new()
local connections: { RBXScriptConnection } = {}

local RED = Color3.fromRGB(205, 30, 28)
local WHITE = Color3.fromRGB(232, 230, 222)
local DIM = Color3.fromRGB(150, 146, 138)
local OSD = Enum.Font.Arcade
local TYPE = Enum.Font.SpecialElite
local TITLE = Enum.Font.GothamBlack

-- ================================================================== the hallway

local scene: Model? = nil
local camSpot: CFrame
local faceSpot: CFrame
local spots: { CFrame } = {}
local bulbs: { { part: BasePart, light: PointLight, color: Color3 } } = {}
local double: Model? = nil
local doubleOffset = 3
local creature: Model? = nil
local local3d: Folder
local loops: { Sound } = {}
local neckC0: CFrame? = nil

local function setLights(on: boolean, dim: number?)
	for _, b in bulbs do
		b.light.Enabled = on
		b.light.Brightness = (dim or 1) * (b.part:GetAttribute("BaseBrightness") or b.light.Brightness)
		b.part.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
		b.part.Color = on and b.color or Color3.fromRGB(30, 26, 22)
	end
end

local function setVisible(m: Model?, visible: boolean)
	if not m then
		return
	end
	for _, d in m:GetDescendants() do
		local part = d:IsA("BasePart") and d.Name ~= "Root" and d.Name ~= "HumanoidRootPart"
		if part or d:IsA("Decal") then
			(d :: any).LocalTransparencyModifier = visible and 0 or 1
		end
	end
end

local function placeDouble(k: number)
	local m = double
	if not m then
		return
	end
	m:PivotTo(spots[k] * CFrame.new(0, doubleOffset, 0))
end

-- the double's head: still, staring, or leaning like the thing it is
local function doubleHead(mode: "still" | "stare" | "lean")
	local m = double
	local head = m and m:FindFirstChild("Head")
	local neck = head and head:FindFirstChild("Neck")
	if not neck or not neck:IsA("Motor6D") or not neck.Part0 then
		return
	end
	if not neckC0 then
		neckC0 = neck.C0
	end
	local c0 = neckC0 :: CFrame
	if mode == "still" then
		neck.C0 = c0
		return
	end
	local joint = (neck.Part0 :: BasePart).CFrame * c0
	local d = joint:VectorToObjectSpace((camSpot.Position - joint.Position).Unit)
	local yaw = math.clamp(math.atan2(-d.X, -d.Z), -1.2, 1.2)
	local pitch = math.clamp(math.asin(math.clamp(d.Y, -1, 1)), -0.6, 0.6)
	local roll = mode == "lean" and 0.85 or 0
	neck.C0 = c0 * CFrame.fromEulerAnglesYXZ(pitch, yaw, roll)
end

local function findScene()
	local menu = Workspace:WaitForChild("Menu", 20)
	if not menu then
		return
	end
	scene = menu :: Model
	camSpot = (menu:WaitForChild("CameraSpot") :: BasePart).CFrame
	faceSpot = (menu:WaitForChild("FaceSpot") :: BasePart).CFrame
	local folder = menu:WaitForChild("Spots")
	for k = 1, 6 do
		spots[k] = (folder:WaitForChild("Spot" .. k) :: BasePart).CFrame
	end
	for _, d in menu:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("MenuLight") then
			local l = d:FindFirstChildOfClass("PointLight")
			if l then
				d:SetAttribute("BaseBrightness", l.Brightness)
				table.insert(bulbs, { part = d, light = l, color = d.Color })
			end
		end
	end
end

-- everyone's double is in the same spot: keep only mine
local function watchDoubles()
	local folder = Workspace:WaitForChild("MenuDoubles", 20)
	if not folder then
		return
	end
	local function check(m: Instance)
		if not m:IsA("Model") then
			return
		end
		if m:GetAttribute("Owner") ~= player.UserId then
			task.defer(function()
				m.Parent = nil
			end)
			return
		end
		double = m
		neckC0 = nil
		local hum = m:FindFirstChildOfClass("Humanoid")
		local rootPart = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hum and rootPart then
			doubleOffset = hum.HipHeight + rootPart.Size.Y / 2 - 0.1
		end
	end
	for _, m in folder:GetChildren() do
		check(m)
	end
	table.insert(connections, folder.ChildAdded:Connect(check))
end

-- the camera: held by someone who is trying not to breathe
local function cameraStep()
	if not open or not scene then
		return
	end
	local cam = Workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	local t = os.clock()
	local sway = CFrame.Angles(
		math.noise(t * 0.21, 1.3) * 0.025,
		math.noise(t * 0.17, 7.1) * 0.035,
		math.noise(t * 0.13, 3.7) * 0.02
	)
	cam.CFrame = camSpot * CFrame.new(math.noise(t * 0.3, 9.9) * 0.08, math.noise(t * 0.25, 4.4) * 0.06, 0) * sway
	cam.FieldOfView = 62
end

local function flicker(seconds: number)
	local t0 = os.clock()
	Sound.play("flicker", scene and bulbs[1] and bulbs[1].part or nil, 0.6)
	while os.clock() - t0 < seconds and open do
		setLights(rng:NextNumber() > 0.5, rng:NextNumber(0.4, 1))
		task.wait(rng:NextNumber(0.03, 0.12))
	end
end

local function showCreature(pose: string, at: CFrame?)
	if not creature then
		local made = Occupant.new("Stand", 1, at or spots[6])
		made.Parent = local3d
		creature = made
	end
	local c = creature :: Model
	Occupant.setPose(c, pose :: any)
	if at then
		Occupant.place(c, at)
	end
	setVisible(c, true)
end

local function hideCreature()
	setVisible(creature, false)
end

-- one loop of the hallway: about a minute
local function hallway()
	findScene()
	if not scene then
		return
	end
	Occupant.waitReady(10)
	while open do
		hideCreature()
		setVisible(double, true)
		doubleHead("still")
		placeDouble(1)
		if not double then
			-- no avatar to wear (yet): it comes as it is
			showCreature("Fold", spots[1])
		end
		setLights(true)
		for k = 2, 6 do
			task.wait(rng:NextNumber(7, 11))
			if not open then
				return
			end
			if rng:NextNumber() < 0.5 then
				Sound.play(rng:NextNumber() < 0.5 and "whisper" or "breath", spots[k], 0.5)
			end
			-- the bulbs blink; when they come back, it is closer
			flicker(0.22)
			setLights(false)
			if k < 6 and double then
				placeDouble(k)
				doubleHead(k >= 5 and "lean" or (k >= 3 and "stare" or "still"))
			elseif k < 6 then
				showCreature(k >= 4 and "Stand" or "Fold", spots[k])
			else
				setVisible(double, false)
				showCreature("Reach", spots[6])
				Sound.play("groan", spots[6], 0.7)
				Vhs.glitch(0.6)
			end
			task.wait(0.35)
			setLights(true)
			Vhs.glitch(k >= 5 and 0.45 or 0.2)
		end
		-- it reached the lens
		task.wait(2.5)
		if not open then
			return
		end
		flicker(0.8)
		setLights(false)
		hideCreature()
		Sound.play("teeth", nil, 0.5)
		task.wait(1.3)
		if not open then
			return
		end
		showCreature("Stand", faceSpot)
		local face = Occupant.facePosition(creature :: Model)
		local want = camSpot.Position + camSpot.LookVector * 3.2
		Occupant.place(creature :: Model, faceSpot + (want - face))
		local red = Instance.new("PointLight")
		red.Color = Color3.fromRGB(255, 60, 40)
		red.Brightness = 4
		red.Range = 10
		red.Parent = (creature :: Model).PrimaryPart
		Sound.play("stinger", nil, 0.55)
		Vhs.glitch(1)
		Vhs.shake(1)
		task.wait(0.14)
		red:Destroy()
		hideCreature()
		Menu.titleGlitch(true)
		task.wait(1.6)
	end
end

-- ================================================================== the UI

local gui: ScreenGui
local screens: { [string]: Frame } = {}
local current = ""
local titleLayers: { TextLabel } = {}
local titleText = "SKIN"
local noticeLabel: TextLabel
local listBox: ScrollingFrame
local roomBox: Frame
local newSize = 4
local newFriends = false
local newButtons: { TextButton } = {}
local friendsToggle: TextButton
local leavingFrame: Frame

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, font: Enum.Font, max: number, color: Color3?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Font = font
	t.Text = text
	t.TextColor3 = color or WHITE
	t.TextScaled = true
	t.TextWrapped = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextStrokeTransparency = 0.6
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = max
	c.Parent = t
	t.Parent = parent
	return t
end

-- a menu entry: plain text that gets a cursor and turns red when chosen
local function entry(parent: Instance, text: string, size: UDim2, pos: UDim2, onClick: () -> (), max: number?): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundTransparency = 1
	b.AutoButtonColor = false
	b.Size = size
	b.Position = pos
	b.Font = OSD
	b.Text = "  " .. text
	b.TextColor3 = WHITE
	b.TextScaled = true
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextStrokeTransparency = 0.5
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = max or 34
	c.Parent = b
	b:SetAttribute("Label", text)
	b.MouseEnter:Connect(function()
		b.Text = "▶ " .. (b:GetAttribute("Label") or text)
		b.TextColor3 = RED
		Sound.play("blip", nil, 0.25, 0.9 + rng:NextNumber() * 0.2)
	end)
	b.MouseLeave:Connect(function()
		b.Text = "  " .. (b:GetAttribute("Label") or text)
		b.TextColor3 = WHITE
	end)
	b.Activated:Connect(function()
		Sound.play("click", nil, 0.6)
		Vhs.glitch(0.25)
		onClick()
	end)
	b.Parent = parent
	return b
end

local function boxButton(parent: Instance, text: string, size: UDim2, pos: UDim2, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
	b.BackgroundTransparency = 0.25
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = OSD
	b.Text = text
	b.TextColor3 = WHITE
	b.TextScaled = true
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.18, 0)
	pad.PaddingBottom = UDim.new(0.18, 0)
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = WHITE
	stroke.Transparency = 0.55
	stroke.Thickness = 1.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 26
	c.Parent = b
	b.Activated:Connect(function()
		Sound.play("click", nil, 0.6)
		onClick()
	end)
	b.Parent = parent
	return b
end

local function screen(name: string): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(0.46, 0, 0.72, 0)
	f.Position = UDim2.new(0.05, 0, 0.15, 0)
	f.Visible = false
	f.Parent = gui
	screens[name] = f
	return f
end

local function show(name: string)
	if current == name then
		return
	end
	current = name
	for n, f in screens do
		f.Visible = n == name
	end
	Vhs.glitch(0.3)
end

function Menu.notice(text: string)
	noticeLabel.Text = text
	noticeLabel.TextTransparency = 0
	noticeLabel.TextStrokeTransparency = 0.5
	Sound.play("tick", nil, 0.5)
	task.delay(4, function()
		if noticeLabel.Text == text then
			TweenService:Create(noticeLabel, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

-- ------------------------------------------------------------------ the title

local WHISPERS = { "m_whisper1", "m_whisper2", "m_whisper3", "m_whisper4" }
local whisperUntil = 0

function Menu.titleGlitch(whisper: boolean?)
	if whisper then
		titleText = Strings.get(WHISPERS[rng:NextInteger(1, #WHISPERS)])
		whisperUntil = os.clock() + 1.4
	end
	Vhs.glitch(0.5)
end

local function titleStep()
	local t = os.clock()
	if t > whisperUntil then
		titleText = "SKIN"
	end
	local jitter = rng:NextNumber() < 0.06 and 1 or 0.15
	for i, l in titleLayers do
		local dx = (i == 1 and -0.006 or (i == 2 and 0.006 or 0)) * (1 + jitter * 3 * rng:NextNumber())
		local dy = (i == 3 and 0 or rng:NextNumber(-0.003, 0.003)) * jitter * 4
		l.Position = UDim2.new(dx, 0, dy, 0)
		l.Text = titleText
	end
	if rng:NextNumber() < 0.01 then
		titleLayers[3].Text = "SK" .. string.char(rng:NextInteger(65, 90)) .. "N"
	end
end

-- ------------------------------------------------------------------ building

local function headshot(userId: number): string
	return "rbxthumb://type=AvatarHeadShot&id=" .. math.max(userId, 1) .. "&w=150&h=150"
end

local function buildMain()
	local f = screen("main")
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0.3, 0)
	holder.Position = UDim2.new(0, 0, 0.04, 0)
	holder.Parent = f
	for i = 1, 3 do
		local l = label(holder, "SKIN", UDim2.fromScale(1, 1), UDim2.new(), TITLE, 150)
		l.TextStrokeTransparency = 1
		if i == 1 then
			l.TextColor3 = Color3.fromRGB(255, 0, 40)
			l.TextTransparency = 0.45
		elseif i == 2 then
			l.TextColor3 = Color3.fromRGB(0, 230, 255)
			l.TextTransparency = 0.6
		else
			l.TextColor3 = WHITE
		end
		titleLayers[i] = l
	end
	label(f, Strings.get("tagline"), UDim2.new(1, 0, 0.06, 0), UDim2.new(0, 0, 0.35, 0), TYPE, 26, RED)
	entry(f, Strings.get("m_play"), UDim2.new(0.9, 0, 0.085, 0), UDim2.new(0, 0, 0.5, 0), function()
		show("list")
	end, 40)
	entry(f, Strings.get("m_how"), UDim2.new(0.9, 0, 0.07, 0), UDim2.new(0, 0, 0.61, 0), function()
		show("how")
	end)
	entry(f, Strings.get("m_credits"), UDim2.new(0.9, 0, 0.07, 0), UDim2.new(0, 0, 0.7, 0), function()
		show("credits")
	end)
end

local function header(f: Frame, key: string)
	local h = label(f, Strings.get(key), UDim2.new(1, 0, 0.08, 0), UDim2.new(0, 0, 0, 0), OSD, 40)
	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = RED
	line.Size = UDim2.new(0.7, 0, 0, 2)
	line.Position = UDim2.new(0, 0, 0.09, 0)
	line.Parent = f
	return h
end

local function buildHow()
	local f = screen("how")
	header(f, "how_title")
	local body = label(f, Strings.get("how_body"), UDim2.new(1, 0, 0.74, 0), UDim2.new(0, 0, 0.12, 0), TYPE, 20)
	body.TextYAlignment = Enum.TextYAlignment.Top
	entry(f, Strings.get("m_back"), UDim2.new(0.6, 0, 0.065, 0), UDim2.new(0, 0, 0.9, 0), function()
		show("main")
	end)
end

local function buildCredits()
	local f = screen("credits")
	header(f, "m_credits")
	local body = label(f, Strings.get("credits"), UDim2.new(1, 0, 0.4, 0), UDim2.new(0, 0, 0.2, 0), OSD, 44)
	body.TextYAlignment = Enum.TextYAlignment.Top
	entry(f, Strings.get("m_back"), UDim2.new(0.6, 0, 0.065, 0), UDim2.new(0, 0, 0.9, 0), function()
		show("main")
	end)
end

local function buildList()
	local f = screen("list")
	header(f, "l_title")
	listBox = Instance.new("ScrollingFrame")
	listBox.BackgroundTransparency = 1
	listBox.BorderSizePixel = 0
	listBox.Size = UDim2.new(1, 0, 0.6, 0)
	listBox.Position = UDim2.new(0, 0, 0.12, 0)
	listBox.CanvasSize = UDim2.new()
	listBox.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listBox.ScrollBarThickness = 4
	listBox.ScrollBarImageColor3 = WHITE
	listBox.Parent = f
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listBox
	entry(f, Strings.get("l_new"), UDim2.new(0.9, 0, 0.075, 0), UDim2.new(0, 0, 0.76, 0), function()
		show("new")
	end, 36)
	entry(f, Strings.get("m_back"), UDim2.new(0.6, 0, 0.065, 0), UDim2.new(0, 0, 0.88, 0), function()
		show("main")
	end)
end

local function refreshNew()
	for i, b in newButtons do
		local chosen = i == newSize
		b.BackgroundColor3 = chosen and RED or Color3.fromRGB(10, 10, 10)
		b.BackgroundTransparency = chosen and 0.1 or 0.25
	end
	friendsToggle.Text = (newFriends and "[X] " or "[  ] ") .. Strings.get("l_friends")
end

local function buildNew()
	local f = screen("new")
	header(f, "n_title")
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0.4, 0)
	grid.Position = UDim2.new(0, 0, 0.14, 0)
	grid.Parent = f
	for i = 1, Config.MAX_PARTY do
		local col = (i - 1) % 4
		local row = (i - 1) // 4
		local b = boxButton(grid, tostring(i), UDim2.new(0.22, 0, 0.44, 0), UDim2.new(col * 0.25, 0, row * 0.52, 0), function()
			newSize = i
			refreshNew()
		end)
		newButtons[i] = b
		local sub = label(b, i == 1 and Strings.get("n_solo") or "", UDim2.new(1, 0, 0.3, 0), UDim2.new(0, 0, 1.05, 0), OSD, 14, DIM)
		sub.TextXAlignment = Enum.TextXAlignment.Center
	end
	friendsToggle = boxButton(f, "", UDim2.new(0.6, 0, 0.07, 0), UDim2.new(0, 0, 0.6, 0), function()
		newFriends = not newFriends
		refreshNew()
	end)
	friendsToggle.TextXAlignment = Enum.TextXAlignment.Left
	entry(f, Strings.get("n_create"), UDim2.new(0.9, 0, 0.085, 0), UDim2.new(0, 0, 0.74, 0), function()
		Net.get("Party"):FireServer("create", newSize, newFriends)
	end, 40)
	entry(f, Strings.get("m_back"), UDim2.new(0.6, 0, 0.065, 0), UDim2.new(0, 0, 0.88, 0), function()
		show("list")
	end)
	refreshNew()
end

local function buildRoom()
	local f = screen("room")
	roomBox = f
end

-- ------------------------------------------------------------------ live data

local function partiesFolder(): Folder?
	return ReplicatedStorage:FindFirstChild("Parties") :: Folder?
end

local function memberIds(p: Instance): { number }
	local out = {}
	for s in string.gmatch(p:GetAttribute("Members") or "", "[^,]+") do
		local n = tonumber(s)
		if n then
			table.insert(out, n)
		end
	end
	return out
end

local function nameOf(id: number): string
	local p = Players:GetPlayerByUserId(id)
	return p and p.DisplayName or ("#" .. id)
end

local function renderList()
	for _, c in listBox:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local folder = partiesFolder()
	local list = folder and folder:GetChildren() or {}
	table.sort(list, function(a, b)
		return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
	end)
	local shown = 0
	for i, p in list do
		if p:GetAttribute("Status") ~= "open" then
			continue
		end
		shown += 1
		local count, max = p:GetAttribute("Count") or 0, p:GetAttribute("Max") or 1
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 64)
		row.BackgroundColor3 = Color3.fromRGB(8, 8, 8)
		row.BackgroundTransparency = 0.3
		row.BorderSizePixel = 0
		row.Parent = listBox
		local img = Instance.new("ImageLabel")
		img.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
		img.BorderSizePixel = 0
		img.Size = UDim2.new(0, 52, 0, 52)
		img.Position = UDim2.new(0, 6, 0, 6)
		img.Image = headshot(p:GetAttribute("Host") or 1)
		img.Parent = row
		local tape = label(row, Strings.get("l_of", p:GetAttribute("HostName") or "?"), UDim2.new(0.55, -64, 0.5, 0), UDim2.new(0, 66, 0.05, 0), OSD, 22)
		tape.TextTruncate = Enum.TextTruncate.AtEnd
		local extra = Strings.get("l_count", count, max) .. (p:GetAttribute("Friends") and ("   " .. Strings.get("l_friends")) or "")
		label(row, extra, UDim2.new(0.55, -64, 0.36, 0), UDim2.new(0, 66, 0.55, 0), OSD, 18, DIM)
		local full = count >= max
		local id = p.Name
		local b = boxButton(row, full and Strings.get("l_full") or Strings.get("l_join"), UDim2.new(0.3, 0, 0.7, 0), UDim2.new(0.68, 0, 0.15, 0), function()
			if not full then
				Net.get("Party"):FireServer("join", id)
			end
		end)
		if full then
			b.TextColor3 = DIM
		end
	end
	if shown == 0 then
		local none = label(listBox, Strings.get("l_none"), UDim2.new(1, -8, 0, 90), UDim2.new(), TYPE, 22, DIM)
		none.LayoutOrder = 0
	end
end

local function renderRoom()
	for _, c in roomBox:GetChildren() do
		c:Destroy()
	end
	local folder = partiesFolder()
	local id = player:GetAttribute("Party") or ""
	local p = folder and folder:FindFirstChild(id)
	if not p then
		return
	end
	local hostId = p:GetAttribute("Host") or 0
	local isHost = hostId == player.UserId
	local max = p:GetAttribute("Max") or 1
	local ids = memberIds(p)
	label(roomBox, Strings.get("r_title", p:GetAttribute("HostName") or "?"), UDim2.new(1, 0, 0.08, 0), UDim2.new(), OSD, 40)
	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = RED
	line.Size = UDim2.new(0.7, 0, 0, 2)
	line.Position = UDim2.new(0, 0, 0.09, 0)
	line.Parent = roomBox

	-- how many people
	label(roomBox, Strings.get("r_size"), UDim2.new(0.5, 0, 0.05, 0), UDim2.new(0, 0, 0.11, 0), OSD, 22, DIM)
	if isHost then
		boxButton(roomBox, "◀", UDim2.new(0.09, 0, 0.065, 0), UDim2.new(0.5, 0, 0.1, 0), function()
			if max > math.max(1, #ids) then
				Net.get("Party"):FireServer("size", max - 1)
			end
		end)
		label(roomBox, tostring(max), UDim2.new(0.1, 0, 0.06, 0), UDim2.new(0.6, 0, 0.105, 0), OSD, 30).TextXAlignment =
			Enum.TextXAlignment.Center
		boxButton(roomBox, "▶", UDim2.new(0.09, 0, 0.065, 0), UDim2.new(0.71, 0, 0.1, 0), function()
			if max < Config.MAX_PARTY then
				Net.get("Party"):FireServer("size", max + 1)
			end
		end)
		local friends = p:GetAttribute("Friends") == true
		boxButton(roomBox, (friends and "[X] " or "[  ] ") .. Strings.get("l_friends"), UDim2.new(0.6, 0, 0.055, 0), UDim2.new(0, 0, 0.18, 0), function()
			Net.get("Party"):FireServer("friends", not friends)
		end).TextXAlignment = Enum.TextXAlignment.Left
	else
		label(roomBox, tostring(max), UDim2.new(0.2, 0, 0.06, 0), UDim2.new(0.5, 0, 0.105, 0), OSD, 30)
	end

	-- the people on the tape
	local slotH = math.min(0.065, 0.51 / max - 0.006)
	for i = 1, max do
		local y = 0.25 + (i - 1) * (slotH + 0.006)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, 0, slotH, 0)
		row.Position = UDim2.new(0, 0, y, 0)
		row.BackgroundColor3 = Color3.fromRGB(8, 8, 8)
		row.BackgroundTransparency = 0.35
		row.BorderSizePixel = 0
		row.Parent = roomBox
		local uid = ids[i]
		if uid then
			local img = Instance.new("ImageLabel")
			img.BackgroundTransparency = 1
			img.Size = UDim2.new(0.1, 0, 0.9, 0)
			img.Position = UDim2.new(0.01, 0, 0.05, 0)
			img.Image = headshot(uid)
			local ar = Instance.new("UIAspectRatioConstraint")
			ar.Parent = img
			img.Parent = row
			local name = nameOf(uid) .. (uid == hostId and ("  · " .. Strings.get("r_host")) or "")
			label(row, name, UDim2.new(0.6, 0, 0.7, 0), UDim2.new(0.13, 0, 0.15, 0), OSD, 22, uid == player.UserId and RED or WHITE)
			if isHost and uid ~= player.UserId then
				boxButton(row, Strings.get("r_kick"), UDim2.new(0.18, 0, 0.8, 0), UDim2.new(0.8, 0, 0.1, 0), function()
					Net.get("Party"):FireServer("kick", uid)
				end)
			end
		else
			label(row, Strings.get("r_empty"), UDim2.new(0.6, 0, 0.6, 0), UDim2.new(0.13, 0, 0.2, 0), TYPE, 18, DIM)
		end
	end

	-- what happens next
	local status = label(roomBox, "", UDim2.new(1, 0, 0.055, 0), UDim2.new(0, 0, 0.78, 0), OSD, 24, RED)
	status.Name = "Status"
	if isHost then
		boxButton(roomBox, Strings.get("r_start"), UDim2.new(0.46, 0, 0.07, 0), UDim2.new(0, 0, 0.86, 0), function()
			Net.get("Party"):FireServer("start")
		end)
	end
	boxButton(roomBox, Strings.get("r_leave"), UDim2.new(0.46, 0, 0.07, 0), UDim2.new(isHost and 0.5 or 0, 0, 0.86, 0), function()
		Net.get("Party"):FireServer("leave")
	end)
end

local function roomStatus()
	local s = roomBox:FindFirstChild("Status") :: TextLabel?
	local folder = partiesFolder()
	local p = folder and folder:FindFirstChild(player:GetAttribute("Party") or "")
	if not s or not p then
		return
	end
	local startAt = p:GetAttribute("StartAt") or 0
	local count, max = p:GetAttribute("Count") or 0, p:GetAttribute("Max") or 1
	if p:GetAttribute("Status") == "teleporting" then
		s.Text = Strings.get("r_leaving")
	elseif startAt > 0 then
		s.Text = Strings.get("r_starting", math.max(0, math.ceil(startAt - Workspace:GetServerTimeNow())))
	elseif count < max then
		s.Text = Strings.get("r_wait", count, max)
	else
		s.Text = Strings.get("r_waiting_host")
	end
end

local dirty = true
local function markDirty()
	dirty = true
end

local function watchParty(p: Instance)
	table.insert(connections, p.AttributeChanged:Connect(markDirty))
end

-- ------------------------------------------------------------------ leaving for the house

local function teleportGui(): ScreenGui
	local g = Instance.new("ScreenGui")
	g.Name = "SkinTeleport"
	g.IgnoreGuiInset = true
	g.DisplayOrder = 100
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(0, 0, 0)
	bg.BorderSizePixel = 0
	bg.Parent = g
	local t = label(bg, "◀◀ " .. Strings.get("load_go"), UDim2.new(0.5, 0, 0.06, 0), UDim2.new(0.05, 0, 0.06, 0), OSD, 40)
	t.Name = "Text"
	local s = label(bg, "SKIN", UDim2.new(0.5, 0, 0.12, 0), UDim2.new(0.25, 0, 0.44, 0), TITLE, 90)
	s.TextXAlignment = Enum.TextXAlignment.Center
	return g
end

local function onGo(going: boolean)
	if going then
		show("room")
		leavingFrame.Visible = true
		leavingFrame.BackgroundTransparency = 1
		TweenService:Create(leavingFrame, TweenInfo.new(1), { BackgroundTransparency = 0 }):Play()
		Vhs.rewind(3)
		Sound.play("rewind", nil, 0.8)
		pcall(function()
			TeleportService:SetTeleportGui(teleportGui())
		end)
	else
		leavingFrame.Visible = false
	end
end

-- ------------------------------------------------------------------ setup

local function hideCoreUi()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
			StarterGui:SetCore("ResetButtonCallback", false)
		end)
		if ok then
			return
		end
		task.wait(0.5)
	end
end

function Menu.init(_state: Folder)
	open = true
	task.spawn(hideCoreUi)
	local3d = Instance.new("Folder")
	local3d.Name = "MenuLocal"
	local3d.Parent = Workspace

	gui = Instance.new("ScreenGui")
	gui.Name = "Menu"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.Parent = player:WaitForChild("PlayerGui")

	-- darker on the left, where the words are
	local shade = Instance.new("Frame")
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BorderSizePixel = 0
	shade.Size = UDim2.new(0.62, 0, 1, 0)
	shade.ZIndex = 0
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = shade
	shade.Parent = gui

	noticeLabel = label(gui, "", UDim2.new(0.6, 0, 0.05, 0), UDim2.new(0.2, 0, 0.9, 0), OSD, 24, RED)
	noticeLabel.TextXAlignment = Enum.TextXAlignment.Center
	noticeLabel.ZIndex = 5

	leavingFrame = Instance.new("Frame")
	leavingFrame.BackgroundColor3 = Color3.new(0, 0, 0)
	leavingFrame.BorderSizePixel = 0
	leavingFrame.Size = UDim2.fromScale(1, 1)
	leavingFrame.Visible = false
	leavingFrame.ZIndex = 10
	leavingFrame.Parent = gui
	local lt = label(leavingFrame, "◀◀ " .. Strings.get("load_go"), UDim2.new(0.5, 0, 0.06, 0), UDim2.new(0.05, 0, 0.06, 0), OSD, 40)
	lt.ZIndex = 11

	buildMain()
	buildHow()
	buildCredits()
	buildList()
	buildNew()
	buildRoom()
	show("main")

	-- parties
	local folder = ReplicatedStorage:WaitForChild("Parties", 20)
	if folder then
		for _, p in folder:GetChildren() do
			watchParty(p)
		end
		table.insert(connections, folder.ChildAdded:Connect(function(p)
			watchParty(p)
			markDirty()
		end))
		table.insert(connections, folder.ChildRemoved:Connect(markDirty))
	end
	table.insert(connections, player:GetAttributeChangedSignal("Party"):Connect(function()
		local id = player:GetAttribute("Party") or ""
		if id ~= "" then
			show("room")
		elseif current == "room" then
			show("list")
		end
		markDirty()
	end))
	table.insert(connections, Net.get("PartyGo").OnClientEvent:Connect(onGo))

	local acc = 0
	table.insert(connections, RunService.RenderStepped:Connect(function(dt)
		titleStep()
		acc += dt
		if acc > 0.25 then
			acc = 0
			if dirty then
				dirty = false
				renderList()
				renderRoom()
			end
			roomStatus()
		end
	end))
	RunService:BindToRenderStep("SkinMenuCamera", Enum.RenderPriority.Camera.Value + 1, cameraStep)

	-- sound
	for _, spec in { { "drone", 0.3 }, { "amb_inside", 0.3 } } do
		local s = Sound.loop(spec[1], spec[2])
		if s then
			table.insert(loops, s)
		end
	end

	-- keyboard: Backspace goes back
	table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.Backspace then
			return
		end
		if current == "how" or current == "credits" or current == "list" then
			show("main")
		elseif current == "new" then
			show("list")
		end
	end))

	task.spawn(watchDoubles)
	task.spawn(hallway)
end

function Menu.isOpen(): boolean
	return open
end

function Menu.close()
	if not open then
		return
	end
	open = false
	pcall(function()
		RunService:UnbindFromRenderStep("SkinMenuCamera")
	end)
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for _, s in loops do
		s:Destroy()
	end
	table.clear(loops)
	if gui then
		gui:Destroy()
	end
	if local3d then
		local3d:Destroy()
	end
	local cam = Workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
end

return Menu
