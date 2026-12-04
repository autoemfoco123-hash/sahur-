-- SKIN — client entry point. In the lobby it runs the menu; in a tape's own server, the game.
-- Every step is guarded: a part that fails is reported on screen (first/Loading.client.luau)
-- and the rest still opens, so the screen never just stays black.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local function stage(name: string)
	player:SetAttribute("SkinBoot", name)
end
stage("módulos")

local function report(what: string, err: any)
	task.spawn(error, "[SKIN] " .. what .. ": " .. tostring(err), 0)
end

-- a module that fails to load is reported and replaced by an empty one
local function need(name: string): any
	local ok, res = pcall(function()
		return require(script.Parent:WaitForChild(name, 10) :: ModuleScript)
	end)
	if ok then
		return res
	end
	report("não carregou " .. name, res)
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end

local function try(what: string, fn: (...any) -> (), ...: any): boolean
	local ok, err = pcall(fn, ...)
	if not ok then
		report(what, err)
	end
	return ok
end

local Net = require(ReplicatedStorage.Shared.Net)
local Strings = require(ReplicatedStorage.Shared.Strings)
local Sound = need("Sound")
local Occupant = need("Occupant")
local Vhs = need("Vhs")
local Menu = need("Menu")
local Hud = need("Hud")
local Tv = need("Tv")
local Effects = need("Effects")
local Ears = need("Ears")
local Scares = need("Scares")
local Controls = need("Controls")
local FirstPerson = need("FirstPerson")

stage("esperando o servidor")
local state = ReplicatedStorage:WaitForChild("SkinState") :: Folder
while (state:GetAttribute("Mode") or "") == "" do
	task.wait(0.2)
end
stage("remotes")
Net.folder()

stage("fita")
-- in their own threads: if one of them ever got stuck, the menu still opens
task.spawn(try, "efeito de fita", Vhs.init, state)
task.spawn(try, "Ocupante", Occupant.init)
stage("eventos")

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
	stage("partida")
	try("fechar o menu", Menu.close)
	local map = Workspace:WaitForChild("Map") :: Model
	try("som", Sound.setWorld, map)
	try("HUD", Hud.init, state)
	try("TV", Tv.init, state, map)
	try("efeitos", Effects.init, state, map)
	try("ouvidos", Ears.init, state, map)
	try("sustos", Scares.init, state, map)
	try("controles", Controls.init, state)
	try("primeira pessoa", FirstPerson.init)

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
	stage("partida ok")
else
	stage("menu")
	try("menu", Menu.init, state)
	stage("menu ok")
	-- in Studio the tape starts in this same server
	state:GetAttributeChangedSignal("Mode"):Connect(function()
		if state:GetAttribute("Mode") == "Game" then
			startGame()
		end
	end)
end
