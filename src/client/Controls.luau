-- Keys and buttons: flashlight, struggling, watching the others after you are taken,
-- and the Studio test keys. Also hides the Roblox UI this game does not want.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Effects = require(script.Parent.Effects)
local Hud = require(script.Parent.Hud)
local FirstPerson = require(script.Parent.FirstPerson)

local Controls = {}

local player = Players.LocalPlayer
local state: Folder
local watching: Player? = nil
local lastStruggle = 0

local DEBUG = {
	[Enum.KeyCode.N] = "N",
	[Enum.KeyCode.C] = "C",
	[Enum.KeyCode.V] = "V",
	[Enum.KeyCode.J] = "J",
	[Enum.KeyCode.K] = "K",
	[Enum.KeyCode.P] = "P",
	[Enum.KeyCode.Q] = "A", -- A is a movement key
	[Enum.KeyCode.O] = "O",
	[Enum.KeyCode.G] = "G",
	[Enum.KeyCode.R] = "R",
}

function Controls.struggle()
	if not player:GetAttribute("Carried") then
		return
	end
	local now = os.clock()
	if now - lastStruggle < 0.07 then
		return
	end
	lastStruggle = now
	Net.get("Struggle"):FireServer()
	Hud.struggled()
end

-- ------------------------------------------------------------------ spectating

local function living(): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		local l = p:GetAttribute("Life")
		if p ~= player and (l == "Inside" or l == "Outside") and p.Character and p.Character:FindFirstChildOfClass("Humanoid") then
			table.insert(out, p)
		end
	end
	table.sort(out, function(a, b)
		return a.UserId < b.UserId
	end)
	return out
end

local function watch(p: Player?)
	watching = p
	FirstPerson.setWatching(p) -- through their eyes
	local cam = Workspace.CurrentCamera
	if p and p.Character then
		local hum = p.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			cam.CameraSubject = hum
		end
		Hud.setSpectating(p.DisplayName)
	else
		Hud.setSpectating(nil)
	end
end

function Controls.spectate(dir: number)
	local list = living()
	if #list == 0 then
		watch(nil)
		return
	end
	local i = 0
	for k, p in list do
		if p == watching then
			i = k
		end
	end
	i = (i - 1 + dir) % #list + 1
	watch(list[i])
end

local function spectateStep()
	local life = player:GetAttribute("Life")
	local phase = state:GetAttribute("Phase")
	local mine = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local cam = Workspace.CurrentCamera
	if life == "Inside" or life == "Outside" or phase == "Lobby" then
		if watching then
			watch(nil)
		end
		if mine and cam.CameraSubject ~= mine and cam.CameraType ~= Enum.CameraType.Scriptable then
			cam.CameraSubject = mine
		end
		return
	end
	-- taken, or joined in the middle of a night
	local w = watching
	local wl = w and w:GetAttribute("Life")
	if not w or not w.Parent or (wl ~= "Inside" and wl ~= "Outside") or not w.Character then
		Controls.spectate(1)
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

function Controls.init(st: Folder)
	state = st
	task.spawn(hideCoreUi)

	Hud.onFlashlight = Effects.toggleFlashlight
	Hud.onStruggle = Controls.struggle
	Hud.onSpectate = Controls.spectate

	local debugOn = RunService:IsStudio() and Config.DEBUG_KEYS
	UserInputService.InputBegan:Connect(function(input, processed)
		local k = input.KeyCode
		-- jump is bound by the default controls, so do not trust `processed` for it
		if (k == Enum.KeyCode.Space or k == Enum.KeyCode.ButtonA) and player:GetAttribute("Carried") then
			if not UserInputService:GetFocusedTextBox() then
				Controls.struggle()
			end
			return
		end
		if processed then
			return
		end
		if k == Enum.KeyCode.F or k == Enum.KeyCode.ButtonY then
			Effects.toggleFlashlight()
		elseif k == Enum.KeyCode.Z or k == Enum.KeyCode.DPadLeft then
			Controls.spectate(-1)
		elseif k == Enum.KeyCode.X or k == Enum.KeyCode.DPadRight then
			Controls.spectate(1)
		elseif k == Enum.KeyCode.ButtonB then
			Hud.pressLobby()
		elseif debugOn and DEBUG[k] then
			Net.get("Debug"):FireServer(DEBUG[k])
		end
	end)
	-- tapping anywhere also counts as struggling on phones
	UserInputService.TouchTap:Connect(function(_, processed)
		if not processed then
			Controls.struggle()
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.3 then
			acc = 0
			spectateStep()
		end
	end)
end

return Controls
