-- The living-room TV: the emergency channel that counts you.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)

local Tv = {}

local player = Players.LocalPlayer
local state: Folder
local screen: BasePart
local gui: SurfaceGui
local page: Frame
local header: TextLabel
local body: TextLabel
local ticker: TextLabel
local bars: Frame
local title: TextLabel
local static: Frame
local cells: { Frame } = {}
local nosignal: TextLabel
local staticSound: Sound? = nil

local queue: { string } = {}
local showing = false
local lastLine = ""

local BLUE = Color3.fromRGB(10, 16, 72)
local RED = Color3.fromRGB(190, 18, 18)
local WHITE = Color3.fromRGB(240, 240, 236)

local function text(parent: Instance, name: string, size: UDim2, pos: UDim2, font: Enum.Font): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Font = font
	t.TextColor3 = WHITE
	t.TextScaled = true
	t.TextWrapped = true
	t.Text = ""
	t.Parent = parent
	return t
end

local function build(map: Model)
	screen = (map:WaitForChild("TV") :: Model):WaitForChild("Screen") :: BasePart
	gui = Instance.new("SurfaceGui")
	gui.Name = "TvScreen"
	gui.Adornee = screen
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(420, 320)
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.ResetOnSpawn = false
	gui.ClipsDescendants = true
	gui.Parent = player:WaitForChild("PlayerGui")

	page = Instance.new("Frame")
	page.Name = "Page"
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundColor3 = BLUE
	page.BorderSizePixel = 0
	page.Parent = gui

	local hb = Instance.new("Frame")
	hb.Name = "HeaderBar"
	hb.Size = UDim2.new(1, 0, 0.16, 0)
	hb.BackgroundColor3 = RED
	hb.BorderSizePixel = 0
	hb.Parent = page
	header = text(hb, "Header", UDim2.new(0.94, 0, 0.8, 0), UDim2.new(0.03, 0, 0.1, 0), Enum.Font.Arcade)
	header.Text = Strings.get("tv_station")

	body = text(page, "Body", UDim2.new(0.88, 0, 0.56, 0), UDim2.new(0.06, 0, 0.22, 0), Enum.Font.Code)
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 34
	c.Parent = body

	local tb = Instance.new("Frame")
	tb.Name = "TickerBar"
	tb.Size = UDim2.new(1, 0, 0.12, 0)
	tb.Position = UDim2.new(0, 0, 0.86, 0)
	tb.BackgroundColor3 = Color3.new(0, 0, 0)
	tb.BorderSizePixel = 0
	tb.ClipsDescendants = true
	tb.Parent = page
	ticker = text(tb, "Ticker", UDim2.new(3, 0, 1, 0), UDim2.new(1, 0, 0, 0), Enum.Font.Code)
	ticker.TextScaled = false
	ticker.TextSize = 24
	ticker.TextXAlignment = Enum.TextXAlignment.Left
	ticker.TextWrapped = false
	ticker.Text = Strings.get("tv_idle")

	-- test card before the first night
	bars = Instance.new("Frame")
	bars.Name = "Bars"
	bars.Size = UDim2.fromScale(1, 1)
	bars.BorderSizePixel = 0
	bars.BackgroundColor3 = Color3.new(0, 0, 0)
	bars.Parent = gui
	local colors = {
		Color3.fromRGB(190, 190, 190),
		Color3.fromRGB(190, 190, 0),
		Color3.fromRGB(0, 190, 190),
		Color3.fromRGB(0, 190, 0),
		Color3.fromRGB(190, 0, 190),
		Color3.fromRGB(190, 0, 0),
		Color3.fromRGB(0, 0, 190),
	}
	for i, col in colors do
		local b = Instance.new("Frame")
		b.BorderSizePixel = 0
		b.BackgroundColor3 = col
		b.Size = UDim2.new(1 / #colors, 1, 0.7, 0)
		b.Position = UDim2.new((i - 1) / #colors, 0, 0, 0)
		b.Parent = bars
	end
	title = text(bars, "Title", UDim2.new(0.8, 0, 0.26, 0), UDim2.new(0.1, 0, 0.72, 0), Enum.Font.Arcade)
	title.Text = "SKIN\n" .. Strings.get("tv_lobby")

	static = Instance.new("Frame")
	static.Name = "Static"
	static.Size = UDim2.fromScale(1, 1)
	static.BorderSizePixel = 0
	static.BackgroundColor3 = Color3.new(0, 0, 0)
	static.Visible = false
	static.Parent = gui
	local CW, CH = 21, 16
	for y = 0, CH - 1 do
		for x = 0, CW - 1 do
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.Size = UDim2.new(1 / CW, 1, 1 / CH, 1)
			f.Position = UDim2.new(x / CW, 0, y / CH, 0)
			f.Parent = static
			table.insert(cells, f)
		end
	end
	nosignal = text(static, "NoSignal", UDim2.new(0.7, 0, 0.18, 0), UDim2.new(0.15, 0, 0.41, 0), Enum.Font.Arcade)
	nosignal.Text = Strings.get("tv_nosignal")
	nosignal.ZIndex = 3
	nosignal.BackgroundTransparency = 0.2
	nosignal.BackgroundColor3 = Color3.new(0, 0, 0)
end

-- ------------------------------------------------------------------ what is on

local function refresh()
	local power = state:GetAttribute("Power") ~= false
	local antenna = state:GetAttribute("Antenna") ~= false
	local phase = state:GetAttribute("Phase")
	gui.Enabled = power
	static.Visible = power and not antenna
	bars.Visible = power and antenna and phase == "Lobby"
	page.Visible = power and antenna and phase ~= "Lobby"
	local wantStatic = power and not antenna
	if wantStatic and not staticSound then
		staticSound = Sound.play("tv_static", screen, 0.55)
		if staticSound then
			staticSound.Looped = true
		end
	elseif not wantStatic and staticSound then
		staticSound:Destroy()
		staticSound = nil
	end
end

local function typeLine(line: string)
	body.Text = ""
	local n = utf8.len(line) or #line
	local i = 0
	for _, code in utf8.codes(line) do
		i += 1
		body.Text ..= utf8.char(code)
		if code == 32 and i % 2 == 0 then
			Sound.play("blip", screen, 0.18, 0.9 + math.random() * 0.2)
		end
		task.wait(n > 40 and 0.025 or 0.04)
	end
end

local function pump()
	if showing then
		return
	end
	showing = true
	task.spawn(function()
		while #queue > 0 do
			local line = table.remove(queue, 1) :: string
			lastLine = line
			typeLine(line)
			task.wait(math.max(2.6, #line * 0.06))
		end
		showing = false
	end)
end

-- lines: { {key, args...}, ... } from the server
function Tv.show(lines: { any })
	table.clear(queue)
	for _, l in lines do
		if type(l) == "table" and type(l[1]) == "string" then
			table.insert(queue, Strings.get(l[1], table.unpack(l, 2)))
		end
	end
	pump()
end

function Tv.lastLine(): string
	return lastLine
end

function Tv.screen(): BasePart
	return screen
end

function Tv.init(st: Folder, map: Model)
	state = st
	build(map)
	refresh()
	for _, k in { "Power", "Antenna", "Phase" } do
		state:GetAttributeChangedSignal(k):Connect(refresh)
	end
	state:GetAttributeChangedSignal("Phase"):Connect(function()
		local phase = state:GetAttribute("Phase")
		if phase == "Lobby" then
			table.clear(queue)
			body.Text = ""
		end
	end)

	local tickX = 1
	local last = 0
	RunService.RenderStepped:Connect(function(dt)
		if not gui.Enabled then
			return
		end
		if page.Visible then
			tickX -= dt * 0.12
			if tickX < -2.2 then
				tickX = 1
			end
			ticker.Position = UDim2.new(tickX, 0, 0, 0)
		end
		local t = os.clock()
		if static.Visible and t - last > 1 / 18 then
			last = t
			for _, f in cells do
				local g = math.random(0, 255)
				f.BackgroundColor3 = Color3.fromRGB(g, g, g)
			end
		end
	end)
end

return Tv
