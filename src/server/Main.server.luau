-- SKIN — server entry point.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

Players.CharacterAutoLoads = false

local Net = require(ReplicatedStorage.Shared.Net)
local State = require(script.Parent.State)
local House = require(script.Parent.House)
local Copies = require(script.Parent.Copies)
local Grab = require(script.Parent.Grab)
local Giant = require(script.Parent.Giant)
local Characters = require(script.Parent.Characters)
local Rounds = require(script.Parent.Rounds)
local Lobby = require(script.Parent.Lobby)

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

pcall(function()
	PhysicsService:RegisterCollisionGroup("Carried")
end)
PhysicsService:CollisionGroupSetCollidable("Carried", "Default", false)
PhysicsService:CollisionGroupSetCollidable("Carried", "Carried", false)

Net.folder()
local map = Workspace:WaitForChild("Map") :: Model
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
	startGame()
else
	State.set("Mode", "Lobby")
	State.set("Phase", "Menu")
	Lobby.startHere = function(_members)
		-- Studio only: there are no teleports, so the tape is played right here
		startGame()
	end
	Lobby.init()
end
