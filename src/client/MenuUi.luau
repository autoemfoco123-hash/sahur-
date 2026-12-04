-- The menu's screens, drawn like a VHS player's on-screen display over the dark hallway.
-- Everything is laid out in "units" for a screen 1000 units tall; a UIScale fits it to the real
-- screen. Menu.luau feeds it the lobby (Ui.render) and does what it asks (handlers.action).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)

local Ui = {}

export type Tape = {
	id: string,
	host: number,
	hostName: string,
	max: number,
	members: { number },
	friends: boolean,
	status: string,
	startAt: number,
}

export type Data = {
	tapes: { Tape },
	mine: Tape?,
	me: number,
	names: { [number]: string },
	online: number,
}

export type Handlers = {
	action: (string, ...any) -> (),
	headshot: (number) -> string,
	now: () -> number,
}

-- ------------------------------------------------------------------ look

local C = {
	bone = Color3.fromRGB(232, 226, 210),
	ash = Color3.fromRGB(156, 150, 138),
	dim = Color3.fromRGB(92, 88, 82),
	blood = Color3.fromRGB(196, 26, 30),
	ink = Color3.fromRGB(8, 8, 9),
	shell = Color3.fromRGB(26, 25, 24),
	shellLine = Color3.fromRGB(66, 62, 58),
	paper = Color3.fromRGB(218, 209, 186),
	paperInk = Color3.fromRGB(26, 26, 40),
	paperLine = Color3.fromRGB(168, 156, 132),
	tape = Color3.fromRGB(104, 66, 44),
	cyan = Color3.fromRGB(0, 220, 255),
	red = Color3.fromRGB(255, 0, 40),
}

local function family(name: string): string
	return "rbxasset://fonts/families/" .. name .. ".json"
end

local F = {
	osd = Font.new(family("PressStart2P")),
	display = Font.new(family("Oswald"), Enum.FontWeight.Bold),
	mono = Font.new(family("RobotoMono")),
	monoBold = Font.new(family("RobotoMono"), Enum.FontWeight.Bold),
	type = Font.new(family("SpecialElite")),
	marker = Font.new(family("PermanentMarker")),
	title = Font.new(family("GothamSSm"), Enum.FontWeight.Heavy),
}

local UNITS = 1000 -- the screen is this many units tall
local UNITS_COMPACT = 760 -- on short screens (phones) everything is drawn bigger
local BLOCK_W, BLOCK_H = 720, 700

-- ------------------------------------------------------------------ building blocks

local function on(inst: Instance, event: string, fn: (...any) -> ()): RBXScriptConnection
	return (inst :: any)[event]:Connect(fn)
end

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function px(x: number, y: number): UDim2
	return UDim2.fromOffset(x, y)
end

local function frame(parent: Instance, size: UDim2, pos: UDim2, color: Color3?, transparency: number?): Frame
	return make("Frame", {
		Size = size,
		Position = pos,
		BackgroundColor3 = color or C.ink,
		BackgroundTransparency = transparency or (color and 0 or 1),
		BorderSizePixel = 0,
	}, parent)
end

local function text(
	parent: Instance,
	str: string,
	font: Font,
	size: number,
	color: Color3,
	box: UDim2,
	pos: UDim2,
	align: Enum.TextXAlignment?
): TextLabel
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Size = box,
		Position = pos,
		FontFace = font,
		TextSize = size,
		TextColor3 = color,
		Text = str,
		TextXAlignment = align or Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, parent)
end

local function corner(p: Instance, r: number)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end

local function round(p: Instance)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, p)
end

local function stroke(p: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	return make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, p)
end

local function hitbox(parent: Instance, name: string, size: UDim2, pos: UDim2): TextButton
	return make("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = false,
		Size = size,
		Position = pos,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, parent)
end

local function tween(inst: Instance, t: number, goals: { [string]: any })
	TweenService:Create(inst, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals):Play()
end

-- ------------------------------------------------------------------ state

local handlers: Handlers
local gui: ScreenGui
local root: Frame
local scaler: UIScale
local block: Frame
local blockPos = UDim2.new(0.045, 0, 0.52, 0)
local compact = false
local screens: { [string]: Frame } = {}
local current = ""
local enterAt = 0
local data: Data = { tapes = {}, mine = nil, me = 0, names = {}, online = 1 }
local connections: { RBXScriptConnection } = {}
local clock = 0

-- things the step loop animates
local spinning: { [Frame]: number } = {} -- reel spokes and their speed
local blinkers: { GuiObject } = {}
local roomBlinkers: { GuiObject } = {}
local titleCells: { { red: TextLabel, cyan: TextLabel, bone: TextLabel, ch: string, popUntil: number } } = {}
local whisper: TextLabel
local whisperUntil = 0
local tagline: TextLabel
local taglineFull = ""
local onlineLabel: TextLabel
local hintLabel: TextLabel
local toast: Frame
local toastText: TextLabel
local toastSince = -100
local leaving: Frame
local leavingCounter: TextLabel
local leavingBar: Frame
local leavingSince = -1
local noise: { Frame } = {}

-- ------------------------------------------------------------------ focus (mouse, keys, gamepad)

type Item = { hit: GuiButton, set: (boolean) -> (), go: () -> (), key: string? }
local items: { [string]: { Item } } = {}
local focused: Item? = nil
local navMode = false

local function focus(it: Item?, quiet: boolean?)
	if focused == it then
		return
	end
	if focused then
		focused.set(false)
	end
	focused = it
	if it then
		it.set(true)
		if not quiet then
			Sound.play("blip", nil, 0.22, 0.9 + math.random() * 0.2)
		end
	end
end

local function press(it: Item)
	focus(it, true)
	Sound.play("click", nil, 0.6)
	Vhs.glitch(0.18)
	it.go()
end

local function addItem(screenName: string, hit: GuiButton, set: (boolean) -> (), go: () -> (), key: string?): Item
	local it: Item = { hit = hit, set = set, go = go, key = key }
	items[screenName] = items[screenName] or {}
	table.insert(items[screenName], it)
	on(hit, "MouseEnter", function()
		navMode = false
		focus(it)
	end)
	on(hit, "MouseLeave", function()
		if focused == it and not navMode then
			focus(nil, true)
		end
	end)
	on(hit, "Activated", function()
		press(it)
	end)
	set(false)
	return it
end

local function clearItems(screenName: string): string?
	local key = focused and focused.key
	local list = items[screenName]
	if list and focused and table.find(list, focused) then
		focused = nil
	else
		key = nil
	end
	items[screenName] = {}
	return key
end

local function refocus(screenName: string, key: string?)
	if not key then
		return
	end
	for _, it in items[screenName] or {} do
		if it.key == key then
			focus(it, true)
			return
		end
	end
end

-- ------------------------------------------------------------------ shared pieces

local function screen(name: string): Frame
	local f = frame(block, UDim2.fromScale(1, 1), UDim2.new(), nil)
	f.Name = name
	f.Visible = false
	screens[name] = f
	items[name] = items[name] or {}
	return f
end

local function header(f: Frame, kicker: string, title: string): TextLabel
	text(f, "▶ " .. kicker, F.monoBold, 18, C.blood, px(BLOCK_W, 22), px(0, 0))
	local t = text(f, title, F.display, 58, C.bone, px(BLOCK_W, 70), px(0, 24))
	t.TextScaled = true
	make("UITextSizeConstraint", { MaxTextSize = 58 }, t)
	frame(f, px(56, 4), px(0, 104), C.blood)
	frame(f, px(BLOCK_W - 66, 1), px(66, 106), C.dim, 0.3)
	return t
end

type Kind = "primary" | "ghost" | "small"

-- a flat VCR-menu button: chosen = turns into a bright bar with dark letters
local function button(
	parent: Instance,
	screenName: string,
	name: string,
	label: string,
	kind: Kind,
	size: UDim2,
	pos: UDim2,
	go: () -> (),
	key: string?
): (TextButton, Item)
	local hit = hitbox(parent, name, size, pos)
	local primary = kind == "primary"
	local baseColor = primary and C.blood or C.ink
	local baseAlpha = primary and 0 or 0.3
	hit.BackgroundColor3 = baseColor
	hit.BackgroundTransparency = baseAlpha
	local s = stroke(hit, C.bone, 2, primary and 1 or 0.5)
	local t = text(
		hit,
		label,
		kind == "small" and F.monoBold or F.osd,
		kind == "small" and 15 or (primary and 20 or 17),
		C.bone,
		UDim2.fromScale(1, 1),
		UDim2.new(),
		Enum.TextXAlignment.Center
	)
	local it = addItem(screenName, hit, function(chosen)
		hit.BackgroundColor3 = chosen and C.bone or baseColor
		hit.BackgroundTransparency = chosen and 0 or baseAlpha
		t.TextColor3 = chosen and C.ink or C.bone
		s.Transparency = chosen and 1 or (primary and 1 or 0.5)
		hit.Position = chosen and (pos + px(4, 0)) or pos
	end, go, key)
	return hit, it
end

-- a cassette reel: brown tape wound on a white sprocket; the spokes turn
local function reel(parent: Instance, center: UDim2, wound: number, small: number): { Frame }
	local tapeDisk = frame(parent, px(wound, wound), center, C.tape)
	tapeDisk.AnchorPoint = Vector2.new(0.5, 0.5)
	round(tapeDisk)
	local hub = frame(parent, px(small, small), center, C.bone)
	hub.AnchorPoint = Vector2.new(0.5, 0.5)
	round(hub)
	local hole = frame(parent, px(small * 0.42, small * 0.42), center, C.ink)
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	round(hole)
	local spokes = {}
	for k = 0, 2 do
		local sp = frame(parent, px(3, small * 0.62), center, C.ink)
		sp.AnchorPoint = Vector2.new(0.5, 0.5)
		sp.Rotation = k * 60
		table.insert(spokes, sp)
	end
	return spokes
end

local function reelWindow(parent: Instance, pos: UDim2, w: number, h: number, fullness: number): { Frame }
	local win = frame(parent, px(w, h), pos, Color3.fromRGB(12, 11, 11))
	corner(win, math.floor(h / 2))
	stroke(win, C.shellLine, 1.5)
	local spokes = {}
	local big = h - 4
	local hub = math.floor(h * 0.4)
	local left = math.floor(hub + (big - hub) * (0.25 + 0.75 * (1 - fullness)))
	local right = math.floor(hub + (big - hub) * (0.25 + 0.75 * fullness))
	for _, sp in reel(win, UDim2.new(0, h / 2 + 4, 0.5, 0), left, hub) do
		table.insert(spokes, sp)
	end
	for _, sp in reel(win, UDim2.new(1, -(h / 2 + 4), 0.5, 0), right, hub) do
		table.insert(spokes, sp)
	end
	return spokes
end

local function setSpin(spokes: { Frame }, speed: number)
	for _, sp in spokes do
		spinning[sp] = speed
	end
end

local function nameOf(id: number): string
	return data.names[id] or ("#" .. id)
end

-- ------------------------------------------------------------------ main

local function buildMain()
	local f = screen("main")

	-- SKIN, one letter per cell, each in three colours that drift apart
	local titleBox = frame(f, px(360, 100), px(-8, 0), nil)
	titleBox.Name = "Title"
	make("UIScale", { Scale = 2 }, titleBox)
	for i, ch in { "S", "K", "I", "N" } do
		local cell = frame(titleBox, px(84, 100), px((i - 1) * 84, 0), nil)
		local function layer(color: Color3, alpha: number): TextLabel
			local l = text(cell, ch, F.title, 96, color, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
			l.TextTransparency = alpha
			return l
		end
		local red = layer(C.red, 0.35)
		local cyan = layer(C.cyan, 0.55)
		local bone = layer(C.bone, 0)
		table.insert(titleCells, { red = red, cyan = cyan, bone = bone, ch = ch, popUntil = 0 })
	end
	whisper = text(f, "", F.osd, 30, C.blood, px(BLOCK_W, 200), px(0, 0))
	whisper.TextWrapped = true
	whisper.Visible = false

	frame(f, px(6, 26), px(2, 214), C.blood)
	taglineFull = Strings.get("tagline")
	tagline = text(f, taglineFull, F.type, 26, C.bone, px(BLOCK_W - 20, 30), px(20, 212))

	local entries = {
		{ "play", "m_play", "list" },
		{ "how", "m_how", "how" },
		{ "credits", "m_credits", "credits" },
	}
	for i, e in entries do
		local hit = hitbox(f, "Item_" .. e[1], px(540, 64), px(0, 290 + (i - 1) * 74))
		local fill = frame(hit, UDim2.new(0, 0, 1, 0), UDim2.new(), C.bone)
		fill.ZIndex = 1
		local num = text(hit, string.format("%02d", i), F.monoBold, 18, C.ash, px(40, 64), px(16, 0))
		num.ZIndex = 2
		local t = text(hit, Strings.get(e[2]), F.osd, 28, C.bone, px(460, 64), px(66, 0))
		t.ZIndex = 2
		local target = e[3]
		addItem("main", hit, function(chosen)
			tween(fill, 0.12, { Size = UDim2.new(chosen and 1 or 0, 0, 1, 0) })
			t.TextColor3 = chosen and C.ink or C.bone
			num.Text = chosen and "▶" or string.format("%02d", i)
			num.TextColor3 = chosen and C.blood or C.ash
		end, function()
			Ui.show(target)
		end, e[1])
	end

	local dot = frame(f, px(10, 10), px(2, 543), C.blood)
	round(dot)
	table.insert(blinkers, dot)
	onlineLabel = text(f, "", F.monoBold, 17, C.ash, px(BLOCK_W - 24, 24), px(22, 536))

	hintLabel = text(f, "", F.mono, 15, C.dim, px(BLOCK_W, 20), px(0, 676))
end

-- ------------------------------------------------------------------ how to play / credits

local function buildHow()
	local f = screen("how")
	header(f, Strings.get("how_title"), Strings.get("m_how"))
	local box = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = px(BLOCK_W, 500),
		Position = px(0, 130),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.ash,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, f)
	make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, box)
	local body = Strings.get("how_body")
	local n = 0
	for chunk in string.gmatch(body .. "\n\n", "(.-)\n\n") do
		local line = string.gsub(chunk, "^•%s*", "")
		if line == "" then
			continue
		end
		n += 1
		local lines = math.max(1, math.ceil((utf8.len(line) or #line) / 54))
		local h = lines * 25 + 8
		local row = frame(box, px(BLOCK_W - 16, h), UDim2.new(), nil)
		row.LayoutOrder = n
		text(row, string.format("%02d", n), F.display, 26, C.blood, px(44, 30), px(0, 0))
		local t = text(row, line, F.type, 20, C.bone, px(BLOCK_W - 80, h), px(56, 0))
		t.TextWrapped = true
		t.TextYAlignment = Enum.TextYAlignment.Top
	end
	button(f, "how", "Back", "< " .. Strings.get("m_back"), "ghost", px(220, 52), px(0, 648), function()
		Ui.show("main")
	end)
end

local function buildCredits()
	local f = screen("credits")
	header(f, Strings.get("c_kicker"), Strings.get("m_credits"))
	text(f, Strings.get("c_by"), F.type, 24, C.ash, px(BLOCK_W, 30), px(0, 160))
	text(f, "epikdata", F.marker, 76, C.bone, px(BLOCK_W, 96), px(0, 196))
	text(f, Strings.get("c_and"), F.type, 24, C.ash, px(BLOCK_W, 30), px(6, 300))
	text(f, "yink64", F.marker, 76, C.bone, px(BLOCK_W, 96), px(0, 334))
	frame(f, px(56, 2), px(0, 470), C.dim)
	text(f, Strings.get("c_rec", Strings.get("osd_date")), F.monoBold, 15, C.dim, px(BLOCK_W, 20), px(0, 484))
	button(f, "credits", "Back", "< " .. Strings.get("m_back"), "ghost", px(220, 52), px(0, 648), function()
		Ui.show("main")
	end)
end

-- ------------------------------------------------------------------ the tape list

local listBox: ScrollingFrame

local function buildList()
	local f = screen("list")
	header(f, Strings.get("l_kicker"), Strings.get("l_title"))
	listBox = make("ScrollingFrame", {
		Name = "Tapes",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = px(BLOCK_W + 14, 508),
		Position = px(-4, 128),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.ash,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, f)
	make("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, listBox)
	make("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 14),
	}, listBox)
end

local function seats(parent: Instance, members: { number }, max: number, x: number, y: number, size: number, step: number)
	for i = 1, max do
		local pos = px(x + (i - 1) * step, y)
		local uid = members[i]
		if uid then
			local img = make("ImageLabel", {
				Size = px(size, size),
				Position = pos,
				BackgroundColor3 = C.dim,
				BorderSizePixel = 0,
				Image = handlers.headshot(uid),
				ZIndex = 2 + max - i,
			}, parent)
			round(img)
			stroke(img, C.shell, 2)
		else
			local ring = frame(parent, px(size, size), pos, C.ink, 0.2)
			ring.ZIndex = 2 + max - i
			round(ring)
			stroke(ring, C.dim, 1.5)
		end
	end
end

local function newCard(order: number)
	local hit = hitbox(listBox, "NewTape", UDim2.new(1, 0, 0, 96), UDim2.new())
	hit.LayoutOrder = order
	local body = frame(hit, UDim2.fromScale(1, 1), UDim2.new(), C.shell, 0.55)
	corner(body, 10)
	local s = stroke(body, C.ash, 2, 0.45)
	local ring = frame(body, px(56, 56), px(20, 20), nil)
	round(ring)
	local rs = stroke(ring, C.bone, 2, 0.15)
	local plus = text(ring, "+", F.display, 44, C.bone, UDim2.fromScale(1, 1), px(0, -2), Enum.TextXAlignment.Center)
	local t = text(body, Strings.get("l_new"), F.osd, 21, C.bone, UDim2.new(1, -120, 0, 30), px(96, 20))
	local sub = text(body, Strings.get("l_new_sub", Config.MAX_PARTY), F.mono, 16, C.ash, UDim2.new(1, -120, 0, 22), px(96, 56))
	local dot = frame(body, px(14, 14), UDim2.new(1, -34, 0.5, -7), C.blood)
	round(dot)
	addItem("list", hit, function(chosen)
		body.BackgroundColor3 = chosen and C.bone or C.shell
		body.BackgroundTransparency = chosen and 0 or 0.55
		body.Position = chosen and px(8, 0) or px(0, 0)
		s.Transparency = chosen and 1 or 0.45
		rs.Color = chosen and C.ink or C.bone
		plus.TextColor3 = chosen and C.ink or C.bone
		t.TextColor3 = chosen and C.ink or C.bone
		sub.TextColor3 = chosen and C.dim or C.ash
	end, function()
		Ui.show("new")
	end, "new")
end

local function tapeCard(tape: Tape, order: number)
	local count = #tape.members
	local full = count >= tape.max
	local hit = hitbox(listBox, "Tape" .. tape.id, UDim2.new(1, 0, 0, 124), UDim2.new())
	hit.LayoutOrder = order
	local body = frame(hit, UDim2.fromScale(1, 1), UDim2.new(), C.shell, 0.04)
	corner(body, 10)
	local s = stroke(body, C.shellLine, 2)
	for _, p in { px(9, 9), UDim2.new(1, -16, 0, 9), UDim2.new(0, 9, 1, -16), UDim2.new(1, -16, 1, -16) } do
		local screw = frame(body, px(7, 7), p, C.shellLine)
		round(screw)
	end

	-- the paper label, written on with a marker
	local sticker = frame(body, UDim2.new(1, -40, 0, 60), px(20, 9), C.paper)
	corner(sticker, 3)
	frame(sticker, UDim2.new(1, 0, 0, 7), UDim2.new(), C.blood)
	frame(sticker, UDim2.new(1, -28, 0, 1), px(14, 49), C.paperLine)
	local who = text(sticker, Strings.get("l_of", tape.hostName), F.marker, 30, C.paperInk, UDim2.new(1, -120, 0, 42), px(14, 8))
	who.TextTruncate = Enum.TextTruncate.AtEnd
	text(sticker, Strings.get("l_count", count, tape.max), F.marker, 30, C.paperInk, px(90, 42), UDim2.new(1, -104, 0, 8), Enum.TextXAlignment.Right)

	-- who is on it
	seats(body, tape.members, tape.max, 22, 80, 32, 26)

	local spokes = reelWindow(body, UDim2.new(0.5, 14, 0, 78), 150, 36, count / tape.max)
	if tape.friends then
		local tag = frame(sticker, px(104, 24), UDim2.new(1, -224, 0, 16), nil)
		corner(tag, 4)
		stroke(tag, C.blood, 1.5)
		text(tag, Strings.get("l_friends"), F.monoBold, 13, C.blood, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
	end

	local pill: Frame? = nil
	local pillText: TextLabel? = nil
	local pillStroke: UIStroke? = nil
	if full then
		who.TextColor3 = C.dim
		local stamp = text(body, Strings.get("l_full"), F.display, 30, C.blood, px(124, 42), UDim2.new(1, -150, 0, 72), Enum.TextXAlignment.Center)
		stamp.Rotation = -9
		stamp.TextTransparency = 0.05
		stroke(stamp, C.blood, 3, 0.05)
	else
		local p = frame(body, px(132, 34), UDim2.new(1, -150, 0, 79), nil)
		pillStroke = stroke(p, C.bone, 2, 0.35)
		pillText = text(p, Strings.get("l_join") .. " >", F.osd, 14, C.bone, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
		pill = p
	end

	addItem("list", hit, function(chosen)
		body.Position = chosen and px(8, 0) or px(0, 0)
		s.Color = chosen and C.bone or C.shellLine
		if pill and pillText and pillStroke then
			pill.BackgroundTransparency = chosen and 0 or 1
			pill.BackgroundColor3 = C.bone
			pillText.TextColor3 = chosen and C.ink or C.bone
			pillStroke.Transparency = chosen and 1 or 0.35
		end
		setSpin(spokes, chosen and 240 or 0)
	end, function()
		if full then
			Ui.notice(Strings.get("lobby_full_msg"))
		else
			handlers.action("join", tape.id)
		end
	end, "tape" .. tape.id)
end

local function renderList()
	for _, c in listBox:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local key = clearItems("list")
	newCard(0)
	local shown = 0
	for i, tape in data.tapes do
		if tape.status == "open" then
			shown += 1
			tapeCard(tape, i)
		end
	end
	if shown == 0 then
		local none = text(listBox, Strings.get("l_none"), F.type, 22, C.ash, UDim2.new(1, -20, 0, 90), UDim2.new())
		none.LayoutOrder = 1
		none.TextWrapped = true
		make("UIPadding", { PaddingLeft = UDim.new(0, 20) }, none)
	end
	button(screens.list, "list", "Back", "< " .. Strings.get("m_back"), "ghost", px(220, 52), px(0, 648), function()
		Ui.show("main")
	end, "back")
	refocus("list", key)
end

-- ------------------------------------------------------------------ recording a new tape

local newSize = 4
local newFriends = false
local figures: { { head: Frame, body: Frame, hs: UIStroke, bs: UIStroke, num: TextLabel } } = {}
local extraFig: { head: Frame, body: Frame }? = nil
local bigNumber: TextLabel
local bigWord: TextLabel
local newHint: TextLabel
local switchKnob: Frame
local switchPill: Frame
local extraFigure = 0

local function setSwitch(knob: Frame, pill: Frame, value: boolean)
	knob.Position = value and px(34, 4) or px(4, 4)
	knob.BackgroundColor3 = value and C.bone or C.ash
	pill.BackgroundColor3 = value and C.blood or C.ink
	pill.BackgroundTransparency = value and 0 or 0.3
end

local function refreshNew()
	bigNumber.Text = tostring(newSize)
	bigWord.Text = newSize == 1 and Strings.get("n_solo") or Strings.get("n_persons")
	newHint.Text = newSize == 1 and Strings.get("n_hint_solo") or Strings.get("n_hint", newSize + 1)
	extraFigure = newSize + 1
	for i, fig in figures do
		local chosen = i <= newSize
		local extra = i == extraFigure
		fig.head.Visible = i <= Config.MAX_PARTY or extra
		fig.body.Visible = fig.head.Visible
		local color = extra and C.blood or C.bone
		fig.head.BackgroundColor3 = color
		fig.body.BackgroundColor3 = color
		local alpha = chosen and 0 or (extra and 0.35 or 1)
		fig.head.BackgroundTransparency = alpha
		fig.body.BackgroundTransparency = alpha
		fig.hs.Transparency = (chosen or extra) and 1 or 0.45
		fig.bs.Transparency = fig.hs.Transparency
		-- the one that should not be there is thinner and stands a little taller
		fig.head.Size = extra and px(24, 24) or px(28, 28)
		fig.head.Position = extra and px(21, 4) or px(19, 14)
		fig.body.Size = extra and px(40, 130) or px(50, 120)
		fig.body.Position = extra and px(13, 38) or px(8, 52)
		if extra then
			extraFig = { head = fig.head, body = fig.body }
		end
		fig.num.TextColor3 = chosen and C.bone or C.dim
		fig.num.Visible = i <= Config.MAX_PARTY
	end
	setSwitch(switchKnob, switchPill, newFriends)
end

local function nudgeNew(d: number)
	local n = math.clamp(newSize + d, 1, Config.MAX_PARTY)
	if n ~= newSize then
		newSize = n
		Sound.play("tick", nil, 0.5, 0.8 + n * 0.05)
		refreshNew()
	end
end

local function arrowButton(parent: Instance, name: string, glyph: string, pos: UDim2, go: () -> ())
	local hit = hitbox(parent, name, px(56, 56), pos)
	hit.BackgroundColor3 = C.ink
	hit.BackgroundTransparency = 0.3
	local s = stroke(hit, C.bone, 2, 0.5)
	local t = text(hit, glyph, F.osd, 22, C.bone, UDim2.fromScale(1, 1), px(2, 1), Enum.TextXAlignment.Center)
	on(hit, "MouseEnter", function()
		hit.BackgroundColor3 = C.bone
		hit.BackgroundTransparency = 0
		t.TextColor3 = C.ink
		s.Transparency = 1
	end)
	on(hit, "MouseLeave", function()
		hit.BackgroundColor3 = C.ink
		hit.BackgroundTransparency = 0.3
		t.TextColor3 = C.bone
		s.Transparency = 0.5
	end)
	on(hit, "Activated", function()
		Sound.play("click", nil, 0.5)
		go()
	end)
	return hit
end

local function buildNew()
	local f = screen("new")
	header(f, Strings.get("n_kicker"), Strings.get("n_title"))

	-- the number, big
	arrowButton(f, "Less", "<", px(0, 170), function()
		nudgeNew(-1)
	end)
	local numBox = frame(f, px(70, 100), px(64, 132), nil)
	make("UIScale", { Scale = 1.5 }, numBox)
	bigNumber = text(numBox, "4", F.display, 100, C.bone, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
	arrowButton(f, "More", ">", px(176, 170), function()
		nudgeNew(1)
	end)
	bigWord = text(f, "", F.osd, 22, C.bone, px(470, 30), px(256, 158))
	newHint = text(f, "", F.type, 19, C.ash, px(462, 56), px(256, 194))
	newHint.TextWrapped = true
	newHint.TextYAlignment = Enum.TextYAlignment.Top

	-- the people in the house; one more than you asked for stands behind them
	local row = frame(f, px(BLOCK_W, 164), px(0, 276), nil)
	row.Name = "Figures"
	for i = 1, Config.MAX_PARTY + 1 do
		local hit = hitbox(row, "Figure" .. i, px(66, 136), px((i - 1) * 78, 0))
		hit.ClipsDescendants = true
		local head = frame(hit, px(28, 28), px(19, 6), C.bone)
		round(head)
		local hs = stroke(head, C.ash, 1.5, 0.45)
		local body = frame(hit, px(50, 120), px(8, 44), C.bone)
		make("UICorner", { CornerRadius = UDim.new(0, 22) }, body)
		local bs = stroke(body, C.ash, 1.5, 0.45)
		local num = text(row, tostring(i), F.monoBold, 15, C.dim, px(66, 20), px((i - 1) * 78, 141), Enum.TextXAlignment.Center)
		table.insert(figures, { head = head, body = body, hs = hs, bs = bs, num = num })
		if i <= Config.MAX_PARTY then
			on(hit, "Activated", function()
				if newSize ~= i then
					newSize = i
					Sound.play("tick", nil, 0.5, 0.8 + i * 0.05)
					refreshNew()
				end
			end)
		end
	end
	frame(row, px(BLOCK_W - 24, 2), px(0, 135), C.dim)

	-- friends only
	local sw = hitbox(f, "Friends", px(520, 56), px(0, 482))
	switchPill = frame(sw, px(64, 32), px(0, 12), C.ink, 0.3)
	round(switchPill)
	local ps = stroke(switchPill, C.ash, 1.5, 0.3)
	switchKnob = frame(switchPill, px(24, 24), px(4, 4), C.ash)
	round(switchKnob)
	local swLabel = text(sw, Strings.get("l_friends"), F.monoBold, 20, C.bone, px(430, 24), px(84, 6))
	text(sw, Strings.get("n_friends_desc"), F.mono, 15, C.ash, px(430, 20), px(84, 32))
	addItem("new", sw, function(chosen)
		swLabel.TextColor3 = chosen and C.blood or C.bone
		ps.Color = chosen and C.bone or C.ash
		ps.Transparency = chosen and 0 or 0.3
	end, function()
		newFriends = not newFriends
		refreshNew()
	end, "friends")

	button(f, "new", "Record", "● " .. Strings.get("n_create"), "primary", px(300, 60), px(0, 566), function()
		handlers.action("create", newSize, newFriends)
	end, "record")
	button(f, "new", "Back", "< " .. Strings.get("m_back"), "ghost", px(220, 60), px(316, 566), function()
		Ui.show("list")
	end, "back")
	refreshNew()
end

-- ------------------------------------------------------------------ inside a tape

local roomBox: Frame
local roomStatus: TextLabel
local roomRec: TextLabel
local countdown: Frame
local countdownScale: UIScale
local countdownNum: { TextLabel } = {}
local countdownShown = -1

local function slotTile(parent: Instance, i: number, uid: number?, tape: Tape, isHost: boolean)
	local tile = frame(parent, UDim2.new(), UDim2.new(), C.ink, uid and 0.25 or 0.6)
	tile.LayoutOrder = i
	corner(tile, 6)
	stroke(tile, uid and C.shellLine or C.dim, 1.5, uid and 0 or 0.4)
	text(tile, string.format("%02d", i), F.monoBold, 13, C.dim, px(30, 16), UDim2.new(1, -38, 0, 6), Enum.TextXAlignment.Right)
	if uid then
		local img = make("ImageLabel", {
			Size = px(54, 54),
			Position = px(10, 10),
			BackgroundColor3 = C.dim,
			BorderSizePixel = 0,
			Image = handlers.headshot(uid),
		}, tile)
		stroke(img, C.bone, 2)
		local me = uid == data.me
		local name = text(tile, nameOf(uid), F.display, 25, C.bone, UDim2.new(1, -120, 0, 32), px(78, 6))
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local x = 78
		local function tag(str: string, bg: Color3, fg: Color3)
			local w = 14 + (utf8.len(str) or #str) * 8
			local t = frame(tile, px(w, 20), px(x, 44), bg)
			corner(t, 3)
			text(t, str, F.monoBold, 12, fg, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
			x += w + 6
		end
		if uid == tape.host then
			tag(Strings.get("r_host"), C.bone, C.ink)
		end
		if me then
			tag(Strings.get("r_you"), C.blood, C.bone)
		end
		if isHost and not me then
			local kick = hitbox(tile, "Kick" .. uid, px(64, 24), UDim2.new(1, -74, 1, -32))
			local ks = stroke(kick, C.ash, 1.5, 0.4)
			local kt = text(kick, Strings.get("r_kick"), F.monoBold, 12, C.ash, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
			on(kick, "MouseEnter", function()
				ks.Color = C.blood
				ks.Transparency = 0
				kt.TextColor3 = C.blood
			end)
			on(kick, "MouseLeave", function()
				ks.Color = C.ash
				ks.Transparency = 0.4
				kt.TextColor3 = C.ash
			end)
			on(kick, "Activated", function()
				Sound.play("click", nil, 0.5)
				handlers.action("kick", uid)
			end)
		end
	else
		-- an empty seat: a dead little screen
		local tv = frame(tile, px(54, 54), px(10, 10), Color3.fromRGB(20, 20, 20))
		tv.ClipsDescendants = true
		stroke(tv, C.dim, 1.5, 0.3)
		for _ = 1, 5 do
			local bar = frame(tv, px(54, 2), px(0, 0), C.ash, 0.6)
			table.insert(noise, bar)
		end
		local w = text(tile, Strings.get("r_empty"), F.type, 19, C.dim, UDim2.new(1, -100, 0, 54), px(78, 10))
		table.insert(roomBlinkers, w)
	end
end

local function renderRoom()
	for _, c in roomBox:GetChildren() do
		c:Destroy()
	end
	table.clear(noise)
	table.clear(roomBlinkers)
	local key = clearItems("room")
	local tape = data.mine
	if not tape then
		return
	end
	local isHost = tape.host == data.me
	local count = #tape.members

	-- the tape itself, with its label and turning reels
	local shell = frame(roomBox, px(BLOCK_W, 150), px(0, 0), C.shell, 0.04)
	corner(shell, 12)
	stroke(shell, C.shellLine, 2)
	for _, p in { px(10, 10), UDim2.new(1, -18, 0, 10), UDim2.new(0, 10, 1, -18), UDim2.new(1, -18, 1, -18) } do
		local screw = frame(shell, px(8, 8), p, C.shellLine)
		round(screw)
	end
	local sticker = frame(shell, UDim2.new(1, -48, 0, 78), px(24, 12), C.paper)
	corner(sticker, 3)
	local band = frame(sticker, UDim2.new(1, 0, 0, 18), UDim2.new(), C.blood)
	text(band, Strings.get("r_band", string.format("%04d", tonumber(tape.id) or 0)), F.monoBold, 12, C.bone, UDim2.new(1, -20, 1, 0), px(10, 0))
	local title = text(sticker, Strings.get("r_title", tape.hostName), F.marker, 36, C.paperInk, UDim2.new(1, -150, 0, 56), px(16, 20))
	title.TextTruncate = Enum.TextTruncate.AtEnd
	roomRec = text(sticker, "● REC", F.monoBold, 18, C.blood, px(110, 56), UDim2.new(1, -124, 0, 20), Enum.TextXAlignment.Right)
	local spokes = reelWindow(shell, UDim2.new(0.5, -110, 0, 98), 220, 42, count / tape.max)
	setSpin(spokes, 120)

	-- how many people
	text(roomBox, Strings.get("r_size"), F.monoBold, 16, C.ash, px(220, 56), px(0, 164))
	if isHost then
		arrowButton(roomBox, "Less", "<", px(196, 164), function()
			if tape.max > math.max(1, count) then
				handlers.action("size", tape.max - 1)
			end
		end)
		text(roomBox, tostring(tape.max), F.display, 46, C.bone, px(64, 56), px(256, 164), Enum.TextXAlignment.Center)
		arrowButton(roomBox, "More", ">", px(324, 164), function()
			if tape.max < Config.MAX_PARTY then
				handlers.action("size", tape.max + 1)
			end
		end)
		local sw = hitbox(roomBox, "Friends", px(250, 56), px(412, 164))
		local pill = frame(sw, px(64, 32), px(0, 12), C.ink, 0.3)
		round(pill)
		stroke(pill, C.ash, 1.5, 0.3)
		local knob = frame(pill, px(24, 24), px(4, 4), C.ash)
		round(knob)
		setSwitch(knob, pill, tape.friends)
		text(sw, Strings.get("l_friends"), F.monoBold, 18, C.bone, px(170, 56), px(78, 0))
		on(sw, "Activated", function()
			Sound.play("click", nil, 0.5)
			handlers.action("friends", not tape.friends)
		end)
	else
		text(roomBox, tostring(tape.max), F.display, 46, C.bone, px(64, 56), px(206, 164), Enum.TextXAlignment.Center)
		if tape.friends then
			local tag = frame(roomBox, px(110, 26), px(300, 179), nil)
			corner(tag, 4)
			stroke(tag, C.blood, 1.5)
			text(tag, Strings.get("l_friends"), F.monoBold, 13, C.blood, UDim2.fromScale(1, 1), UDim2.new(), Enum.TextXAlignment.Center)
		end
	end

	-- the seats
	local grid = frame(roomBox, px(BLOCK_W, 326), px(0, 232), nil)
	grid.Name = "Seats"
	make("UIGridLayout", {
		CellSize = UDim2.new(0.5, -6, 0, 74),
		CellPadding = UDim2.fromOffset(12, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Horizontal,
	}, grid)
	for i = 1, tape.max do
		slotTile(grid, i, tape.members[i], tape, isHost)
	end

	-- what happens next
	local rows = math.ceil(tape.max / 2)
	roomStatus = text(roomBox, "", F.osd, 16, C.ash, px(BLOCK_W, 40), px(0, 232 + rows * 84 + 6))
	roomStatus.Name = "Status"
	if isHost then
		button(roomBox, "room", "Start", Strings.get("r_start") .. " >", "primary", px(360, 58), px(0, 634), function()
			handlers.action("start")
		end, "start")
	end
	button(roomBox, "room", "Leave", Strings.get("r_leave"), "ghost", px(300, 58), px(isHost and 376 or 0, 634), function()
		handlers.action("leave")
	end, "leave")
	refocus("room", key)
end

local function updateRoomStatus()
	local tape = data.mine
	countdown.Visible = false
	if not tape or not roomStatus or not roomStatus.Parent then
		countdownShown = -1
		return
	end
	local count = #tape.members
	local startAt = tape.startAt
	if tape.status == "teleporting" then
		roomStatus.Text = Strings.get("r_leaving")
		roomStatus.TextColor3 = C.blood
	elseif startAt > 0 then
		local left = math.max(0, math.ceil(startAt - handlers.now()))
		roomStatus.Text = Strings.get("r_starting", left)
		roomStatus.TextColor3 = C.blood
		if current == "room" then
			countdown.Visible = true
			if left ~= countdownShown then
				countdownShown = left
				for _, l in countdownNum do
					l.Text = tostring(left)
				end
				Sound.play("tick", nil, 0.7, 0.7)
				Vhs.glitch(0.3)
			end
		end
	elseif count < tape.max then
		countdownShown = -1
		local dots = string.rep(".", math.floor(clock * 2) % 4)
		roomStatus.Text = Strings.get("r_wait_short", count, tape.max) .. dots
		roomStatus.TextColor3 = C.ash
	else
		roomStatus.Text = Strings.get("r_waiting_host")
		roomStatus.TextColor3 = C.ash
	end
end

local function buildRoom()
	roomBox = screen("room")
end

-- ------------------------------------------------------------------ overlays

-- the last seconds before a tape leaves: a huge number over the hallway
local function buildCountdown()
	countdown = frame(root, px(300, 160), UDim2.new(0.73, 0, 0.5, 0), nil)
	countdown.Name = "Countdown"
	countdown.AnchorPoint = Vector2.new(0.5, 0.5)
	countdown.ZIndex = 5
	countdown.Visible = false
	countdownScale = make("UIScale", { Scale = 2.2 }, countdown)
	text(countdown, Strings.get("r_starts_in"), F.osd, 11, C.bone, px(300, 16), px(0, 0), Enum.TextXAlignment.Center)
	for i, spec in { { C.red, 0.4, -3 }, { C.cyan, 0.6, 3 }, { C.blood, 0, 0 } } do
		local l = text(countdown, "", F.display, 100, spec[1], px(300, 130), px(spec[3], 14), Enum.TextXAlignment.Center)
		l.TextTransparency = spec[2]
		l.ZIndex = i
		table.insert(countdownNum, l)
	end
end

local function buildToast()
	toast = frame(root, px(560, 62), UDim2.new(1, 40, 0.84, 0), C.ink, 0.08)
	toast.AnchorPoint = Vector2.new(1, 1)
	toast.Name = "Toast"
	toast.ZIndex = 20
	frame(toast, px(6, 62), px(0, 0), C.blood).ZIndex = 21
	toastText = text(toast, "", F.monoBold, 18, C.bone, UDim2.new(1, -40, 1, 0), px(24, 0))
	toastText.TextWrapped = true
	toastText.ZIndex = 21
	toast.Visible = false
end

local function toastAt(offscreen: boolean): UDim2
	if compact then
		return offscreen and UDim2.new(1, 600, 0.06, 0) or UDim2.new(0.96, 0, 0.06, 0)
	end
	return offscreen and UDim2.new(1, 600, 0.84, 0) or UDim2.new(0.96, 0, 0.84, 0)
end

function Ui.notice(str: string)
	toastText.Text = str
	toast.Visible = true
	toast.Position = toastAt(true)
	tween(toast, 0.18, { Position = toastAt(false) })
	toastSince = clock
	Sound.play("tick", nil, 0.5)
end

local function buildLeaving()
	leaving = frame(root, UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0))
	leaving.Name = "Leaving"
	leaving.ZIndex = 40
	leaving.Visible = false
	local mid = frame(leaving, px(700, 260), UDim2.fromScale(0.5, 0.5), nil)
	mid.AnchorPoint = Vector2.new(0.5, 0.5)
	mid.ZIndex = 41
	local rew = text(mid, "◀◀ REW", F.osd, 30, C.bone, px(700, 40), px(0, 0), Enum.TextXAlignment.Center)
	rew.ZIndex = 42
	leavingCounter = text(mid, "0:00:00", F.display, 96, C.bone, px(700, 120), px(0, 46), Enum.TextXAlignment.Center)
	leavingCounter.ZIndex = 42
	local track = frame(mid, px(420, 6), px(140, 186), C.dim)
	track.ZIndex = 42
	leavingBar = frame(track, UDim2.fromScale(0, 1), UDim2.new(), C.bone)
	leavingBar.ZIndex = 43
	local t = text(mid, Strings.get("r_leaving"), F.type, 24, C.ash, px(700, 40), px(0, 208), Enum.TextXAlignment.Center)
	t.ZIndex = 42
end

function Ui.leaving(going: boolean)
	leaving.Visible = going
	leavingSince = going and clock or -1
	if going then
		leaving.BackgroundTransparency = 1
		tween(leaving, 0.6, { BackgroundTransparency = 0 })
	end
end

-- ------------------------------------------------------------------ fitting the screen

local function fit()
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	compact = vp.Y < 600
	local scale = math.max(vp.Y, 200) / (compact and UNITS_COMPACT or UNITS)
	scaler.Scale = scale
	local w, h = vp.X / scale, vp.Y / scale
	root.Size = UDim2.fromOffset(w, h)
	local left
	if compact then
		-- beside the tape's on-screen text (PLAY / SP / the counter), using the whole height
		left = 0.04 * w + math.min(0.34 * w, 13 * 0.045 * h * 0.9) + 16
		blockPos = UDim2.new(0, left, 0.5, 0)
		toast.AnchorPoint = Vector2.new(1, 0)
	else
		left = 0.045 * w
		blockPos = UDim2.new(0.045, 0, 0.52, 0)
		toast.AnchorPoint = Vector2.new(1, 1)
	end
	block.Position = blockPos
	-- the countdown sits over the hallway, between the words and the right edge
	local free = math.max(w - (left + BLOCK_W), 200)
	countdownScale.Scale = math.clamp(free / 360, 0.9, 2.2)
	countdown.Position = UDim2.new(0, left + BLOCK_W + free / 2, 0.5, 0)
end


local function updateHint()
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		hintLabel.Text = ""
	elseif string.find(last.Name, "Gamepad") then
		hintLabel.Text = Strings.get("hint_pad")
	else
		hintLabel.Text = Strings.get("hint_keys")
	end
end

-- ------------------------------------------------------------------ keys and gamepad

local BACK = { how = "main", credits = "main", list = "main", new = "list" }

local function move(d: number)
	local list = items[current]
	if not list or #list == 0 then
		return
	end
	local i = focused and table.find(list, focused) or 0
	if i == 0 then
		i = d > 0 and 1 or #list
	else
		i = math.clamp(i + d, 1, #list)
	end
	focus(list[i])
end

local function sideways(d: number)
	if current == "new" then
		nudgeNew(d)
	elseif current == "room" then
		local tape = data.mine
		if tape and tape.host == data.me then
			local n = tape.max + d
			if n >= math.max(1, #tape.members) and n <= Config.MAX_PARTY then
				handlers.action("size", n)
			end
		end
	end
end

function Ui.back()
	local to = BACK[current]
	if to then
		Ui.show(to)
	end
end

local function onKey(input: InputObject, processed: boolean)
	if processed then
		return
	end
	local k = input.KeyCode
	local nav = true
	if k == Enum.KeyCode.Up or k == Enum.KeyCode.W or k == Enum.KeyCode.DPadUp then
		move(-1)
	elseif k == Enum.KeyCode.Down or k == Enum.KeyCode.S or k == Enum.KeyCode.DPadDown then
		move(1)
	elseif k == Enum.KeyCode.Left or k == Enum.KeyCode.A or k == Enum.KeyCode.DPadLeft then
		sideways(-1)
	elseif k == Enum.KeyCode.Right or k == Enum.KeyCode.D or k == Enum.KeyCode.DPadRight then
		sideways(1)
	elseif k == Enum.KeyCode.Return or k == Enum.KeyCode.KeypadEnter or k == Enum.KeyCode.ButtonA then
		if focused then
			press(focused)
		else
			move(1)
		end
	elseif k == Enum.KeyCode.Backspace or k == Enum.KeyCode.ButtonB then
		Ui.back()
	else
		nav = false
	end
	if nav then
		navMode = true
	end
end

-- ------------------------------------------------------------------ public

function Ui.show(name: string)
	if current == name or not screens[name] then
		return
	end
	current = name
	focus(nil, true)
	for n, f in screens do
		f.Visible = n == name
	end
	enterAt = clock
	Sound.play("tick", nil, 0.4)
	Vhs.glitch(0.22)
	if name == "main" then
		tagline.Text = ""
	end
	if navMode then
		local list = items[name]
		if list and list[1] then
			focus(list[1], true)
		end
	end
end

function Ui.current(): string
	return current
end

function Ui.titleGlitch(whispering: boolean?)
	if whispering then
		local keys = { "m_whisper1", "m_whisper2", "m_whisper3", "m_whisper4" }
		whisper.Text = Strings.get(keys[math.random(1, #keys)])
		whisperUntil = clock + 1.4
	end
	for _, cell in titleCells do
		cell.popUntil = clock + 0.12
	end
end

function Ui.render(d: Data)
	data = d
	local open = 0
	for _, t in d.tapes do
		if t.status == "open" then
			open += 1
		end
	end
	local people = d.online == 1 and Strings.get("m_online1") or Strings.get("m_online", d.online)
	local tapes = open == 1 and Strings.get("m_tapes1") or Strings.get("m_tapes", open)
	onlineLabel.Text = people .. "   ·   " .. tapes
	renderList()
	renderRoom()
end

local GLYPHS = { S = "5", K = "X", I = "1", N = "И" }

function Ui.step(dt: number)
	clock += dt

	-- the title never sits still
	local whispering = clock < whisperUntil
	whisper.Visible = whispering
	for _, cell in titleCells do
		local spread = 2 + math.random() * 1.6
		if math.random() < 0.05 then
			spread += 4 + math.random() * 6
		end
		cell.red.Position = px(-spread, math.random(-1, 1))
		cell.cyan.Position = px(spread, math.random(-1, 1))
		if clock > cell.popUntil and math.random() < 0.004 then
			cell.popUntil = clock + 0.05 + math.random() * 0.1
		end
		local popping = clock < cell.popUntil
		local ch = popping and (GLYPHS[cell.ch] or cell.ch) or cell.ch
		cell.bone.Position = popping and px(math.random(-3, 3), math.random(-4, 4)) or px(0, 0)
		for _, l in { cell.red, cell.cyan, cell.bone } do
			l.Text = ch
			l.Visible = not whispering
		end
	end

	-- the tagline types itself out
	if current == "main" then
		local len = utf8.len(taglineFull) or #taglineFull
		local n = math.min(math.floor((clock - enterAt - 0.25) / 0.035), len)
		if n >= 0 then
			local cut = utf8.offset(taglineFull, n + 1) or (#taglineFull + 1)
			tagline.Text = string.sub(taglineFull, 1, cut - 1) .. (n < len and "_" or "")
		end
	end

	-- a new screen arrives with a little tracking wobble
	local since = clock - enterAt
	if since < 0.22 then
		block.Position = blockPos + px(math.random(-10, 10) * (1 - since / 0.22), 0)
	else
		block.Position = blockPos
	end

	local blinkOn = math.floor(clock * 1.6) % 2 == 0
	for _, b in blinkers do
		b.BackgroundTransparency = blinkOn and 0 or 0.8
	end
	for _, b in roomBlinkers do
		if b:IsA("TextLabel") then
			b.TextTransparency = blinkOn and 0 or 0.5
		else
			b.BackgroundTransparency = blinkOn and 0 or 0.8
		end
	end
	if roomRec and roomRec.Parent then
		roomRec.TextTransparency = blinkOn and 0 or 1
	end

	for sp, speed in spinning do
		if sp.Parent then
			sp.Rotation = (sp.Rotation + speed * dt) % 360
		else
			spinning[sp] = nil
		end
	end
	for _, bar in noise do
		bar.Position = px(0, math.random(0, 52))
		bar.BackgroundTransparency = 0.3 + math.random() * 0.6
	end

	if extraFig and current == "new" then
		local a = math.random() < 0.08 and 0.85 or (0.25 + math.random() * 0.15)
		extraFig.head.BackgroundTransparency = a
		extraFig.body.BackgroundTransparency = a
		local dx = math.random() < 0.05 and math.random(-3, 3) or 0
		extraFig.head.Position = px(21 + dx, 4)
		extraFig.body.Position = px(13 + dx, 38)
	end

	if toast.Visible and clock - toastSince > 4 then
		toast.Visible = false
	end

	if leavingSince >= 0 then
		local t = clock - leavingSince
		local secs = math.max(0, math.floor(3600 - t * 2400))
		leavingCounter.Text = string.format("%d:%02d:%02d", secs // 3600, (secs // 60) % 60, secs % 60)
		leavingBar.Size = UDim2.fromScale(math.clamp(t / 3, 0, 1), 1)
	end

	updateRoomStatus()
end

function Ui.build(parent: Instance, h: Handlers): ScreenGui
	handlers = h
	gui = make("ScreenGui", {
		Name = "Menu",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = 15,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	root = frame(gui, UDim2.fromScale(1, 1), UDim2.new(), nil)
	root.Name = "Root"
	scaler = make("UIScale", { Scale = 1 }, root)

	-- darker on the left, where the words are
	local shade = frame(root, UDim2.fromScale(0.7, 1), UDim2.new(), Color3.new(0, 0, 0))
	shade.ZIndex = 0
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.55, 0.42),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, shade)

	block = frame(root, px(BLOCK_W, BLOCK_H), UDim2.new(0.045, 0, 0.52, 0), nil)
	block.Name = "Block"
	block.AnchorPoint = Vector2.new(0, 0.5)

	buildMain()
	buildHow()
	buildCredits()
	buildList()
	buildNew()
	buildRoom()
	buildToast()
	buildCountdown()
	buildLeaving()
	renderList()

	fit()
	local cam = Workspace.CurrentCamera
	if cam then
		table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit))
	end
	table.insert(connections, UserInputService.InputBegan:Connect(onKey))
	table.insert(connections, UserInputService.LastInputTypeChanged:Connect(updateHint))
	updateHint()

	Ui.show("main")
	gui.Parent = parent
	return gui
end

function Ui.destroy()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if gui then
		gui:Destroy()
	end
end

return Ui
