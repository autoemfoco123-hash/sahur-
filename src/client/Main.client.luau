-- SKIN — client entry point.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = require(script.Parent.Sound)
local Occupant = require(script.Parent.Occupant)
local Vhs = require(script.Parent.Vhs)
local Hud = require(script.Parent.Hud)
local Tv = require(script.Parent.Tv)
local Effects = require(script.Parent.Effects)
local Scares = require(script.Parent.Scares)
local Controls = require(script.Parent.Controls)

local state = ReplicatedStorage:WaitForChild("SkinState") :: Folder
local map = Workspace:WaitForChild("Map") :: Model
Net.folder()

Vhs.init(state)
Hud.init(state)
Tv.init(state, map)
Effects.init(state, map)
Scares.init(state, map)
Controls.init(state)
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

Net.get("Sfx").OnClientEvent:Connect(function(name, where, volume, pitch)
	if type(name) ~= "string" then
		return
	end
	Sound.play(name, where, volume, pitch)
	local g = GLITCH[name]
	if g then
		Vhs.glitch(g)
	end
end)

Net.get("Broadcast").OnClientEvent:Connect(function(lines)
	if type(lines) == "table" then
		Tv.show(lines)
		Hud.captions(lines)
	end
end)

Net.get("Notice").OnClientEvent:Connect(function(key, args)
	if type(key) ~= "string" then
		return
	end
	local list = type(args) == "table" and args or {}
	Hud.notice(Strings.get(key, table.unpack(list)), IMPORTANT[key] == true)
end)

Net.get("Scare").OnClientEvent:Connect(function(kind, data)
	if type(kind) == "string" then
		Scares.handle(kind, data)
	end
end)

Net.get("Giant").OnClientEvent:Connect(function(index)
	Scares.giant(type(index) == "number" and index or nil)
end)
