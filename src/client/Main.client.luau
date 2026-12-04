-- SKIN — client entry point. In the lobby it runs the menu; in a tape's own server, the game.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Occupant = require(script.Parent.Occupant)
local Vhs = require(script.Parent.Vhs)
local Menu = require(script.Parent.Menu)
local Hud = require(script.Parent.Hud)
local Tv = require(script.Parent.Tv)
local Effects = require(script.Parent.Effects)
local Ears = require(script.Parent.Ears)
local Scares = require(script.Parent.Scares)
local Controls = require(script.Parent.Controls)
local FirstPerson = require(script.Parent.FirstPerson)

local state = ReplicatedStorage:WaitForChild("SkinState") :: Folder
while (state:GetAttribute("Mode") or "") == "" do
	state:GetAttributeChangedSignal("Mode"):Wait()
end
Net.folder()

Vhs.init(state)
task.spawn(Occupant.init)

local IMPORTANT = {
	h_power_out = true,
	h_antenna = true,
	h_someone_taken = true,
	h_window = true,
	h_broke_free = true,
	h_thrown_human = true,
	h_outside = true,
}

local GLITCH = {
	power_down = 0.6,
	glass = 0.35,
	door_slam = 0.15,
	thud = 0.2,
	scream = 0.4,
}

-- sounds that make your heart jump
local STARTLE = {
	power_down = 0.45,
	glass = 0.5,
	door_slam = 0.35,
	scream = 0.5,
	reveal = 0.5,
	knock_wrong = 0.3,
}

local playing = false

Net.get("Sfx").OnClientEvent:Connect(function(name, where, volume, pitch)
	if type(name) ~= "string" then
		return
	end
	Sound.play(name, where, volume, pitch)
	local g = GLITCH[name]
	if g then
		Vhs.glitch(g)
	end
	local s = STARTLE[name]
	if s and playing then
		Ears.spike(s)
	end
end)

Net.get("Notice").OnClientEvent:Connect(function(key, args)
	if type(key) ~= "string" then
		return
	end
	local list = type(args) == "table" and args or {}
	local text = Strings.get(key, table.unpack(list))
	if playing then
		Hud.notice(text, IMPORTANT[key] == true)
	elseif Menu.isOpen() then
		Menu.notice(text)
	end
end)

local function startGame()
	if playing then
		return
	end
	playing = true
	Menu.close()
	local map = Workspace:WaitForChild("Map") :: Model
	Sound.setWorld(map)
	Hud.init(state)
	Tv.init(state, map)
	Effects.init(state, map)
	Ears.init(state, map)
	Scares.init(state, map)
	Controls.init(state)
	FirstPerson.init()

	Net.get("Broadcast").OnClientEvent:Connect(function(lines)
		if type(lines) == "table" then
			Tv.show(lines)
			Hud.captions(lines)
		end
	end)
	Net.get("Scare").OnClientEvent:Connect(function(kind, data)
		if type(kind) == "string" then
			Scares.handle(kind, data)
		end
	end)
	Net.get("Giant").OnClientEvent:Connect(function(index)
		Scares.giant(type(index) == "number" and index or nil)
	end)
end

if state:GetAttribute("Mode") == "Game" then
	startGame()
else
	Menu.init(state)
	-- in Studio the tape starts in this same server
	state:GetAttributeChangedSignal("Mode"):Connect(function()
		if state:GetAttribute("Mode") == "Game" then
			startGame()
		end
	end)
end
