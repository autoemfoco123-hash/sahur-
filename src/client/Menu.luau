-- The main menu and the lobby.
-- Behind the menu: a dark hallway, and at the far end someone wearing your avatar. Every time
-- the bulbs blink it is closer. Then it is not you any more.
-- In front: PLAY (choose a tape or record a new one for 1 to 8 people), HOW TO PLAY, CREDITS.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Vhs = require(script.Parent.Vhs)
local Occupant = require(script.Parent.Occupant)
local MenuUi = require(script.Parent.MenuUi)

local Menu = {}

local player = Players.LocalPlayer
local open = false
local rng = Random.new()
local connections: { RBXScriptConnection } = {}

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

-- ================================================================== the screens (MenuUi)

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

local function snapshot(): MenuUi.Data
	local names = {}
	for _, pl in Players:GetPlayers() do
		names[pl.UserId] = pl.DisplayName
	end
	local myTape = player:GetAttribute("Party") or ""
	local tapes: { MenuUi.Tape } = {}
	local mine: MenuUi.Tape? = nil
	local folder = partiesFolder()
	if folder then
		local list = folder:GetChildren()
		table.sort(list, function(a, b)
			return (tonumber(a.Name) or 0) < (tonumber(b.Name) or 0)
		end)
		for _, p in list do
			local t: MenuUi.Tape = {
				id = p.Name,
				host = p:GetAttribute("Host") or 0,
				hostName = p:GetAttribute("HostName") or "?",
				max = p:GetAttribute("Max") or 1,
				members = memberIds(p),
				friends = p:GetAttribute("Friends") == true,
				status = p:GetAttribute("Status") or "open",
				startAt = p:GetAttribute("StartAt") or 0,
			}
			table.insert(tapes, t)
			if p.Name == myTape then
				mine = t
			end
		end
	end
	return {
		tapes = tapes,
		mine = mine,
		me = player.UserId,
		names = names,
		online = #Players:GetPlayers(),
	}
end

function Menu.notice(text: string)
	if open then
		MenuUi.notice(text)
	end
end

function Menu.titleGlitch(whisper: boolean?)
	MenuUi.titleGlitch(whisper)
	Vhs.glitch(0.5)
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
	local function line(text: string, family: string, weight: Enum.FontWeight, y: number, h: number, color: Color3)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(0.8, 0, h, 0)
		t.Position = UDim2.new(0.1, 0, y, 0)
		t.FontFace = Font.new("rbxasset://fonts/families/" .. family .. ".json", weight)
		t.Text = text
		t.TextColor3 = color
		t.TextScaled = true
		t.Parent = bg
	end
	line("◀◀ REW", "PressStart2P", Enum.FontWeight.Regular, 0.34, 0.05, Color3.fromRGB(232, 226, 210))
	line("SKIN", "GothamSSm", Enum.FontWeight.Heavy, 0.42, 0.12, Color3.fromRGB(232, 226, 210))
	line(Strings.get("r_leaving"), "SpecialElite", Enum.FontWeight.Regular, 0.58, 0.04, Color3.fromRGB(156, 150, 138))
	return g
end

local function onGo(going: boolean)
	MenuUi.leaving(going)
	if going then
		MenuUi.show("room")
		Vhs.rewind(3)
		Sound.play("rewind", nil, 0.8)
		pcall(function()
			TeleportService:SetTeleportGui(teleportGui())
		end)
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

local function headshot(userId: number): string
	return "rbxthumb://type=AvatarHeadShot&id=" .. math.max(userId, 1) .. "&w=150&h=150"
end

function Menu.init(_state: Folder)
	open = true
	task.spawn(hideCoreUi)
	local3d = Instance.new("Folder")
	local3d.Name = "MenuLocal"
	local3d.Parent = Workspace

	MenuUi.build(player:WaitForChild("PlayerGui"), {
		action = function(action: string, ...: any)
			Net.get("Party"):FireServer(action, ...)
		end,
		headshot = headshot,
		now = function(): number
			return Workspace:GetServerTimeNow()
		end,
	})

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
	table.insert(connections, Players.PlayerAdded:Connect(markDirty))
	table.insert(connections, Players.PlayerRemoving:Connect(function()
		task.defer(markDirty)
	end))
	table.insert(connections, player:GetAttributeChangedSignal("Party"):Connect(function()
		local id = player:GetAttribute("Party") or ""
		markDirty()
		dirty = false
		MenuUi.render(snapshot())
		if id ~= "" then
			MenuUi.show("room")
		elseif MenuUi.current() == "room" then
			MenuUi.show("list")
		end
	end))
	table.insert(connections, Net.get("PartyGo").OnClientEvent:Connect(onGo))

	local acc = 0
	table.insert(connections, RunService.RenderStepped:Connect(function(dt)
		MenuUi.step(dt)
		acc += dt
		if acc > 0.25 then
			acc = 0
			if dirty then
				dirty = false
				MenuUi.render(snapshot())
			end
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
	MenuUi.destroy()
	if local3d then
		local3d:Destroy()
	end
	local cam = Workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
end

return Menu
