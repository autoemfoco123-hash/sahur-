-- SKIN — server entry point.
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ScriptContext = game:GetService("ScriptContext")
local Workspace = game:GetService("Workspace")

Players.CharacterAutoLoads = false

-- Consoles have no developer console: the server's errors (and how far it got) are copied
-- where the clients' loading screen can show them (see first/Loading.client.luau).
local serverLog = Instance.new("StringValue")
serverLog.Name = "SkinServerLog"
serverLog.Parent = ReplicatedStorage
local function logLine(text: string)
	local v = serverLog.Value .. string.gsub(text, "%s+$", "") .. "\n"
	if #v > 2000 then
		v = string.sub(v, -2000)
	end
	serverLog.Value = v
end
ScriptContext.Error:Connect(function(message: string, trace: string)
	local where = string.match(trace or "", "[^\n]+") or ""
	logLine(message .. (where ~= "" and ("  @ " .. where) or ""))
end)
LogService.MessageOut:Connect(function(message: string, kind: Enum.MessageType)
	if kind == Enum.MessageType.MessageWarning and string.find(message, "[SKIN]", 1, true) then
		logLine(message)
	end
end)
local function stage(name: string)
	ReplicatedStorage:SetAttribute("SkinServerStage", name)
end
stage("módulos")

-- a module that fails to load is reported and replaced by an empty one, so the rest still runs
local function need(m: Instance): any
	local ok, res = pcall(require, m)
	if ok then
		return res
	end
	task.spawn(error, "[SKIN] não carregou " .. m.Name .. ": " .. tostring(res), 0)
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

local Net = require(ReplicatedStorage.Shared.Net)
local State = require(script.Parent.State)
local House = need(script.Parent.House)
local Copies = need(script.Parent.Copies)
local Grab = need(script.Parent.Grab)
local Giant = need(script.Parent.Giant)
local Hunter = need(script.Parent.Hunter)
local Characters = need(script.Parent.Characters)
local Rounds = need(script.Parent.Rounds)
local Lobby = need(script.Parent.Lobby)

-- the looks must never stop the game from starting
local function try(what: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		task.spawn(error, "[SKIN] " .. what .. ": " .. tostring(err), 0)
	end
end

stage("luz")
try("luz", function()
	-- night, everywhere
	Lighting.ClockTime = 0.4
	Lighting.Brightness = 0.35
	Lighting.Ambient = Color3.fromRGB(6, 6, 8)
	Lighting.OutdoorAmbient = Color3.fromRGB(24, 26, 34)
	Lighting.EnvironmentDiffuseScale = 0.15
	Lighting.EnvironmentSpecularScale = 0.35
	Lighting.GlobalShadows = true
	Lighting.ExposureCompensation = -0.15
	local function effect(class: string, name: string, props: { [string]: any })
		local e = Lighting:FindFirstChild(name) or Instance.new(class)
		e.Name = name
		for k, v in props do
			(e :: any)[k] = v
		end
		e.Parent = Lighting
	end
	effect("Atmosphere", "Atmosphere", {
		Density = 0.42,
		Offset = 0.08,
		Color = Color3.fromRGB(40, 44, 52),
		Decay = Color3.fromRGB(18, 20, 26),
		Glare = 0,
		Haze = 1.8,
	})
	effect("ColorCorrectionEffect", "Grade", {
		Saturation = -0.35,
		Contrast = 0.12,
		Brightness = 0,
		TintColor = Color3.fromRGB(226, 234, 222),
	})
	effect("BloomEffect", "Bloom", { Intensity = 0.6, Size = 24, Threshold = 1.6 })
end)

try("grupos de colisão", function()
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Carried")
	end)
	PhysicsService:CollisionGroupSetCollidable("Carried", "Default", false)
	PhysicsService:CollisionGroupSetCollidable("Carried", "Carried", false)
end)

stage("remotes")
Net.folder()
stage("mapa")
local map = Workspace:WaitForChild("Map", 30) :: Model
if not map then
	error("[SKIN] Workspace.Map não existe (o .rbxl publicado está incompleto)")
end
State.init(map)

-- One place, two jobs: public servers are the lobby (the menu), and each tape gets its own
-- reserved server of this same place, where the nights are played.
local reserved = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
local started = false

local function startGame()
	if started then
		return
	end
	started = true
	Lobby.stop()
	local menu = Workspace:FindFirstChild("Menu")
	if menu then
		menu:Destroy()
	end
	State.set("Reserved", reserved)
	State.set("Mode", "Game")
	State.set("Phase", "Lobby")
	House.init(map)
	Copies.init(map)
	Grab.init()
	Giant.init(map)
	Hunter.init(map)
	Characters.init(map)
	Rounds.reserved = reserved
	Rounds.init()

	Copies.attachGrab = Grab.attach
	Copies.onRemove = Grab.releaseModel
	Characters.attachGrab = Grab.attach

	Players.PlayerAdded:Connect(Rounds.playerAdded)
	Players.PlayerRemoving:Connect(Rounds.playerRemoving)
	for _, p in Players:GetPlayers() do
		task.spawn(Rounds.playerAdded, p)
	end
	task.spawn(Rounds.run)
end

if reserved then
	stage("partida")
	startGame()
	stage("partida ok")
else
	stage("lobby")
	State.set("Mode", "Lobby")
	State.set("Phase", "Menu")
	Lobby.startHere = function(_members)
		-- Studio only: there are no teleports, so the tape is played right here
		startGame()
	end
	Lobby.init()
	stage("lobby ok")
end
