--!nocheck
-- lune run tools/build_assets.luau [previewDir]
-- Builds assets/Creature.rbxm and assets/Map.rbxm, plus JSON dumps for the Godot preview.
local fs = require("@lune/fs")
local process = require("@lune/process")
local lib = require("./lib")
local creature = require("./creature")
local export = require("./export")

local out = process.args[1] or "preview"
fs.writeDir(out)

local occ = creature.build()
fs.writeFile("assets/Creature.rbxm", lib.roblox.serializeModel({ occ }))
local n = export.dump({ occ }, out .. "/creature.json")
print("creature parts", n, #occ:GetDescendants())

local ok, map = pcall(require, "./map")
if ok and map then
	local m = map.build()
	fs.writeFile("assets/Map.rbxm", lib.roblox.serializeModel({ m }))
	local np, nl = export.dump({ m }, out .. "/map.json")
	print("map parts", np, "lights", nl)
elseif not ok then
	print("map:", map)
end

local menu = require("./menu")
local mm = menu.build()
fs.writeFile("assets/Menu.rbxm", lib.roblox.serializeModel({ mm }))
local mp, ml = export.dump({ mm }, out .. "/menu.json")
print("menu parts", mp, "lights", ml)
