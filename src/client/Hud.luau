-- Everything written on the screen: night cards, TV captions, notices, the lobby countdown,
-- being outside or taken, carrying and struggling, the ending and the credits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)

local Hud = {}
Hud.onFlashlight = nil :: (() -> ())?
Hud.onStruggle = nil :: (() -> ())?
Hud.onSpectate = nil :: ((number) -> ())?

local player = Players.LocalPlayer
local state: Folder
local gui: ScreenGui
local card: Frame
local cardBig: TextLabel
local cardSub: TextLabel
local countdown: TextLabel
local captionBox: Frame
local caption: TextLabel
local notices: Frame
local status: TextLabel
local takenFrame: Frame
local takenText: TextLabel
local takenSub: TextLabel
local spectate: Frame
local spectateName: TextLabel
local struggle: Frame
local struggleBar: Frame
local flashBtn: TextButton
local flashHint: TextLabel
local spectateHint: TextLabel
local struggleHint: TextLabel
local credits: Frame
local creditsText: TextLabel
local lobbyBtn: TextButton

local FONT = Enum.Font.Arcade
local BODY = Enum.Font.Code
local WHITE = Color3.fromRGB(236, 236, 230)
local RED = Color3.fromRGB(220, 40, 36)
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local presses = 0
local captionQueue: { string } = {}
local captioning = false
local cardToken = 0

-- ------------------------------------------------------------------ helpers

local function text(parent: Instance, name: string, size: UDim2, pos: UDim2, font: Enum.Font?, max: number?): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Font = font or FONT
	t.TextColor3 = WHITE
	t.TextStrokeTransparency = 0.5
	t.TextScaled = true
	t.TextWrapped = true
	t.Text = ""
	t.ZIndex = 30
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = max or 40
	c.Parent = t
	t.Parent = parent
	return t
end

local function frame(parent: Instance, name: string, size: UDim2, pos: UDim2, color: Color3?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = color or Color3.new(0, 0, 0)
	f.BackgroundTransparency = transparency or 1
	f.BorderSizePixel = 0
	f.ZIndex = 25
	f.Parent = parent
	return f
end

local function button(parent: Instance, name: string, label: string, size: UDim2, pos: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.35
	b.BorderSizePixel = 0
	b.Font = FONT
	b.TextColor3 = WHITE
	b.TextScaled = true
	b.Text = label
	b.ZIndex = 40
	b.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = WHITE
	stroke.Transparency = 0.4
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.12, 0)
	pad.PaddingRight = UDim.new(0.12, 0)
	pad.PaddingTop = UDim.new(0.22, 0)
	pad.PaddingBottom = UDim.new(0.22, 0)
	pad.Parent = b
	b.Parent = parent
	return b
end

local function fade(obj: GuiObject, prop: string, to: number, time: number)
	TweenService:Create(obj, TweenInfo.new(time, Enum.EasingStyle.Quad), { [prop] = to }):Play()
end

-- ------------------------------------------------------------------ building

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.Parent = player:WaitForChild("PlayerGui")

	-- big title cards
	card = frame(gui, "Card", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), 1)
	card.ZIndex = 28
	card.Visible = false
	cardBig = text(card, "Big", UDim2.new(0.8, 0, 0.16, 0), UDim2.new(0.1, 0, 0.36, 0), FONT, 96)
	cardSub = text(card, "Sub", UDim2.new(0.8, 0, 0.07, 0), UDim2.new(0.1, 0, 0.54, 0), BODY, 30)

	countdown = text(gui, "Countdown", UDim2.new(0.7, 0, 0.05, 0), UDim2.new(0.15, 0, 0.66, 0), FONT, 30)

	-- TV captions
	captionBox = frame(gui, "Captions", UDim2.new(0.7, 0, 0.1, 0), UDim2.new(0.15, 0, 0.74, 0), Color3.new(0, 0, 0), 0.45)
	captionBox.Visible = false
	local tag = text(captionBox, "Tag", UDim2.new(0.22, 0, 0.28, 0), UDim2.new(0.01, 0, 0.04, 0), FONT, 16)
	tag.TextXAlignment = Enum.TextXAlignment.Left
	tag.TextColor3 = RED
	tag.Text = "CH4 ■"
	caption = text(captionBox, "Line", UDim2.new(0.96, 0, 0.6, 0), UDim2.new(0.02, 0, 0.34, 0), BODY, 28)

	-- notices, top centre
	notices = frame(gui, "Notices", UDim2.new(0.6, 0, 0.3, 0), UDim2.new(0.2, 0, 0.12, 0))
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Padding = UDim.new(0, 4)
	list.Parent = notices

	-- what is going on with you
	status = text(gui, "Status", UDim2.new(0.8, 0, 0.045, 0), UDim2.new(0.1, 0, 0.67, 0), FONT, 26)

	-- taken
	takenFrame = frame(gui, "Taken", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), 1)
	takenFrame.Visible = false
	takenFrame.ZIndex = 26
	takenText = text(takenFrame, "Text", UDim2.new(0.8, 0, 0.12, 0), UDim2.new(0.1, 0, 0.38, 0), FONT, 80)
	takenText.TextColor3 = RED
	takenSub = text(takenFrame, "Sub", UDim2.new(0.8, 0, 0.05, 0), UDim2.new(0.1, 0, 0.52, 0), BODY, 26)

	-- spectating
	spectate = frame(gui, "Spectate", UDim2.new(0.6, 0, 0.1, 0), UDim2.new(0.2, 0, 0.8, 0))
	spectate.Visible = false
	spectateName = text(spectate, "Name", UDim2.new(1, 0, 0.5, 0), UDim2.new(0, 0, 0, 0), FONT, 28)
	spectateHint = text(spectate, "Hint", UDim2.new(1, 0, 0.4, 0), UDim2.new(0, 0, 0.55, 0), FONT, 20)
	if touch then
		local prev = button(spectate, "Prev", "◀", UDim2.new(0, 64, 0, 64), UDim2.new(0.08, 0, 0.25, 0))
		local nxt = button(spectate, "Next", "▶", UDim2.new(0, 64, 0, 64), UDim2.new(0.92, 0, 0.25, 0))
		prev.Activated:Connect(function()
			if Hud.onSpectate then
				Hud.onSpectate(-1)
			end
		end)
		nxt.Activated:Connect(function()
			if Hud.onSpectate then
				Hud.onSpectate(1)
			end
		end)
	end

	-- struggling while carried
	struggle = frame(gui, "Struggle", UDim2.new(0.5, 0, 0.2, 0), UDim2.new(0.25, 0, 0.3, 0))
	struggle.Visible = false
	local st = text(struggle, "Title", UDim2.new(1, 0, 0.4, 0), UDim2.new(0, 0, 0, 0), FONT, 70)
	st.TextColor3 = RED
	st.Text = Strings.get("h_struggle")
	struggleHint = text(struggle, "Hint", UDim2.new(1, 0, 0.2, 0), UDim2.new(0, 0, 0.42, 0), BODY, 22)
	local barBack = frame(struggle, "Back", UDim2.new(0.8, 0, 0.1, 0), UDim2.new(0.1, 0, 0.7, 0), Color3.new(0, 0, 0), 0.3)
	struggleBar = frame(barBack, "Fill", UDim2.new(0, 0, 1, 0), UDim2.new(), RED, 0)
	if touch then
		local b = button(gui, "StruggleButton", "!", UDim2.new(0, 120, 0, 120), UDim2.new(0.82, 0, 0.62, 0))
		b.Visible = false
		b.Name = "StruggleButton"
		b.Activated:Connect(function()
			if Hud.onStruggle then
				Hud.onStruggle()
			end
		end)
		struggle:GetPropertyChangedSignal("Visible"):Connect(function()
			b.Visible = struggle.Visible
		end)
	end

	-- flashlight
	flashHint = text(gui, "FlashHint", UDim2.new(0.25, 0, 0.03, 0), UDim2.new(0.04, 0, 0.86, 0), FONT, 18)
	flashHint.TextXAlignment = Enum.TextXAlignment.Left
	flashHint.TextTransparency = 0.3
	flashHint.Visible = not touch
	flashBtn = button(gui, "Flashlight", Strings.get("h_flashlight"), UDim2.new(0, 132, 0, 52), UDim2.new(0.86, 0, 0.5, 0))
	flashBtn.Visible = touch
	flashBtn.Activated:Connect(function()
		if Hud.onFlashlight then
			Hud.onFlashlight()
		end
	end)

	-- credits
	credits = frame(gui, "Credits", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), 1)
	credits.Visible = false
	credits.ZIndex = 45
	creditsText = text(credits, "Text", UDim2.new(0.8, 0, 0.4, 0), UDim2.new(0.1, 0, 0.3, 0), FONT, 56)
	creditsText.ZIndex = 46

	-- back to the lobby (only in a tape's own server)
	lobbyBtn = button(gui, "ToLobby", Strings.get("h_to_lobby"), UDim2.new(0, 210, 0, 44), UDim2.new(0.86, 0, 0.17, 0))
	lobbyBtn.Visible = false
	lobbyBtn.ZIndex = 50
	lobbyBtn.Modal = true -- first person locks the mouse; while this shows, it is free to click it
	lobbyBtn.Activated:Connect(function()
		Hud.pressLobby()
	end)

	if RunService:IsStudio() and Config.DEBUG_KEYS then
		local d = text(gui, "Debug", UDim2.new(0.9, 0, 0.025, 0), UDim2.new(0.05, 0, 0.965, 0), BODY, 14)
		d.TextXAlignment = Enum.TextXAlignment.Left
		d.TextTransparency = 0.4
		d.Text = Strings.get("h_debug")
	end
end

-- ------------------------------------------------------------------ cards

function Hud.card(big: string, sub: string?, seconds: number, black: boolean?)
	cardToken += 1
	local token = cardToken
	card.Visible = true
	card.BackgroundTransparency = black and 0 or 1
	cardBig.Text = big
	cardSub.Text = sub or ""
	cardBig.TextTransparency = 0
	cardSub.TextTransparency = 0
	task.delay(seconds, function()
		if token ~= cardToken then
			return
		end
		fade(card, "BackgroundTransparency", 1, 1.2)
		fade(cardBig, "TextTransparency", 1, 1.2)
		fade(cardSub, "TextTransparency", 1, 1.2)
		task.wait(1.25)
		if token == cardToken then
			card.Visible = false
		end
	end)
end

-- ------------------------------------------------------------------ captions

local function pumpCaptions()
	if captioning then
		return
	end
	captioning = true
	task.spawn(function()
		while #captionQueue > 0 do
			local line = table.remove(captionQueue, 1) :: string
			captionBox.Visible = player:GetAttribute("Life") ~= "Outside"
			caption.Text = ""
			for _, code in utf8.codes(line) do
				caption.Text ..= utf8.char(code)
				task.wait(0.03)
			end
			task.wait(math.max(2.6, #line * 0.06))
		end
		captionBox.Visible = false
		captioning = false
	end)
end

function Hud.captions(lines: { any })
	table.clear(captionQueue)
	for _, l in lines do
		if type(l) == "table" and type(l[1]) == "string" then
			table.insert(captionQueue, Strings.get(l[1], table.unpack(l, 2)))
		end
	end
	pumpCaptions()
end

-- ------------------------------------------------------------------ notices

local order = 0
function Hud.notice(message: string, important: boolean?)
	order += 1
	local t = text(notices, "Notice", UDim2.new(1, 0, 0, 30), UDim2.new(), FONT, 24)
	t.LayoutOrder = order
	t.Text = message
	t.TextColor3 = important and RED or WHITE
	t.BackgroundColor3 = Color3.new(0, 0, 0)
	t.BackgroundTransparency = 0.55
	Sound.play("tick", nil, 0.4)
	task.delay(4.5, function()
		fade(t, "TextTransparency", 1, 0.8)
		fade(t, "BackgroundTransparency", 1, 0.8)
		fade(t, "TextStrokeTransparency", 1, 0.8)
		task.wait(0.85)
		t:Destroy()
	end)
	local kids = {}
	for _, c in notices:GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(kids, c)
		end
	end
	if #kids > 4 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		kids[1]:Destroy()
	end
end

-- ------------------------------------------------------------------ life, carrying

-- the hints name the keys of whatever you last used: keyboard or controller (console)
local function refreshHints()
	local pad = string.find(UserInputService:GetLastInputType().Name, "Gamepad") ~= nil
	flashHint.Text = Strings.get(pad and "h_flash_hint_pad" or "h_flash_hint")
	spectateHint.Text = (touch and not pad) and "" or Strings.get(pad and "h_spectate_hint_pad" or "h_spectate_hint")
	struggleHint.Text = Strings.get(pad and "h_struggle_hint_pad" or "h_struggle_hint")
	lobbyBtn.Text = Strings.get(pad and "h_to_lobby_pad" or "h_to_lobby")
end

-- the "back to the lobby" button, from a controller (B)
function Hud.pressLobby(): boolean
	if not lobbyBtn or not lobbyBtn.Visible then
		return false
	end
	lobbyBtn.Visible = false
	Hud.notice(Strings.get("h_leaving"))
	Net.get("ToLobby"):FireServer()
	return true
end

local function refreshStatus()
	local life = player:GetAttribute("Life")
	local phase = state:GetAttribute("Phase")
	if player:GetAttribute("Carrying") then
		status.Text = Strings.get("h_carrying")
		status.TextColor3 = WHITE
	elseif life == "Outside" and phase == "Night" then
		status.Text = Strings.get("h_outside")
		status.TextColor3 = RED
	else
		status.Text = ""
	end
	local carried = player:GetAttribute("Carried") == true
	if carried and not struggle.Visible then
		presses = 0
		struggleBar.Size = UDim2.new(0, 0, 1, 0)
	end
	struggle.Visible = carried
	local alive = life == "Inside" or life == "Outside"
	flashBtn.Visible = touch and alive
	lobbyBtn.Visible = state:GetAttribute("Reserved") == true
		and (life == "Taken" or life == "Waiting" or phase == "Ending")
		and phase ~= "Leaving"
	flashHint.Visible = not touch and alive and phase == "Night"
end

function Hud.struggled()
	presses += 1
	struggleBar.Size = UDim2.new(math.clamp(presses / Config.STRUGGLE_PRESSES, 0, 1), 0, 1, 0)
	Vhs.shake(0.6)
end

local function onLife()
	local life = player:GetAttribute("Life")
	refreshStatus()
	if life == "Taken" then
		task.spawn(function()
			-- the card comes after the jumpscare, on its black (never on top of it)
			local t0 = os.clock()
			task.wait(0.3)
			while player:GetAttribute("Jumpscare") and os.clock() - t0 < 9 do
				task.wait(0.05)
			end
			if player:GetAttribute("Life") ~= "Taken" then
				return
			end
			takenFrame.Visible = true
			takenFrame.BackgroundTransparency = 0
			takenText.Text = Strings.get("h_taken")
			takenSub.Text = Strings.get("h_next_night")
			takenText.TextTransparency = 0
			takenSub.TextTransparency = 0
			task.wait(4.5)
			if player:GetAttribute("Life") == "Taken" then
				fade(takenFrame, "BackgroundTransparency", 1, 1.5)
				fade(takenText, "TextTransparency", 1, 1.5)
				fade(takenSub, "TextTransparency", 1, 1.5)
				task.wait(1.6)
			end
			takenFrame.Visible = false
		end)
	else
		takenFrame.Visible = false
	end
end

function Hud.setSpectating(name: string?)
	spectate.Visible = name ~= nil
	spectateName.Text = name and Strings.get("h_spectating", name) or ""
end

-- ------------------------------------------------------------------ phases

local function credit()
	credits.Visible = true
	credits.BackgroundTransparency = 1
	creditsText.TextTransparency = 1
	creditsText.Text = Strings.get("credits")
	fade(credits, "BackgroundTransparency", 0, 2)
	task.wait(2.2)
	fade(creditsText, "TextTransparency", 0, 1.5)
	task.wait(5)
	fade(creditsText, "TextTransparency", 1, 1.5)
	task.wait(1.6)
	fade(credits, "BackgroundTransparency", 1, 1.5)
	task.wait(1.6)
	credits.Visible = false
end

local function onPhase()
	local phase = state:GetAttribute("Phase")
	local night = state:GetAttribute("Night") or 0
	refreshStatus()
	if phase == "Lobby" then
		Hud.card(Strings.get("title"), Strings.get("tagline"), 4, false)
	elseif phase == "Night" then
		Vhs.rewind(1.1)
		Sound.play("rewind", nil, 0.7)
		task.delay(1.1, function()
			Sound.play("click", nil, 0.8)
			Hud.card(Strings.get("night", night), Strings.get("night_sub"), 3.6, true)
		end)
	elseif phase == "Dawn" then
		Hud.card(Strings.get("h_dawn"), Strings.get("tv_dawn"), 4, false)
	elseif phase == "Ending" then
		local won = state:GetAttribute("Result") == "won"
		task.spawn(function()
			if won then
				Hud.card(Strings.get("h_won"), nil, 5, false)
				task.wait(12)
			else
				Hud.card(Strings.get("h_failed"), Strings.get("tv_fail"), 4, true)
				task.wait(3)
			end
			credit()
		end)
	end
end

local function updateCountdown()
	local phase = state:GetAttribute("Phase")
	local now = Workspace:GetServerTimeNow()
	local left = math.ceil((state:GetAttribute("LobbyEnd") or 0) - now)
	if phase == "Lobby" then
		countdown.Text = left > 0 and Strings.get("starting", left) or Strings.get("waiting")
	elseif phase == "Dawn" and (state:GetAttribute("Night") or 0) < Config.NIGHTS and left > 0 then
		countdown.Text = Strings.get("h_next_in", left)
	else
		countdown.Text = ""
	end
end

function Hud.init(st: Folder)
	state = st
	build()
	state:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	player:GetAttributeChangedSignal("Life"):Connect(onLife)
	player:GetAttributeChangedSignal("Carrying"):Connect(refreshStatus)
	player:GetAttributeChangedSignal("Carried"):Connect(refreshStatus)
	onPhase()
	onLife()
	refreshHints()
	UserInputService.LastInputTypeChanged:Connect(refreshHints)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc > 0.25 then
			acc = 0
			updateCountdown()
		end
	end)
end

return Hud
