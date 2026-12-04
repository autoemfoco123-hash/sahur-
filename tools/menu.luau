--!nocheck
-- The main menu's room: a long, narrow hallway of an old house at night, seen from one end.
-- Your own avatar stands at the far end. Every time the bulbs blink, it is closer.
-- Floor top at y = 0, the hallway runs from z = Z0 (camera end) towards -Z.
-- The scripts look for: CameraSpot, Spots (Spot1 = farthest .. Spot6 = closest),
-- bulbs with the attribute MenuLight, and FaceSpot (right in front of the lens).
local lib = require("./lib")

local CFrame = lib.CFrame
local Vector3 = lib.Vector3
local Color3 = lib.Color3
local Enum = lib.Enum
local V = Vector3.new
local rgb = Color3.fromRGB

local X0, X1 = -5, 5 -- walls (inner faces)
local Z0, Z1 = -694, -772 -- camera end, far end (inner faces)
local H = 11
local WALLPAPER = rgb(78, 86, 66)
local WAINSCOT = rgb(58, 42, 30)
local TRIM = rgb(40, 29, 21)
local CEIL = rgb(118, 112, 98)
local PLANK_A = rgb(74, 52, 36)
local PLANK_B = rgb(66, 46, 32)
local RUG = rgb(70, 22, 22)
local DARK = rgb(8, 8, 8)

local M = {}

local function part(parent, name, size, cf, color, mat, opts)
	return lib.part(parent, name, size, cf, color, mat, opts)
end

local function box(parent, name, a, b, color, mat, opts)
	return lib.box(parent, name, a, b, color, mat, opts)
end

local function ghost(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.CastShadow = false
	return p
end

local function bulb(parent, name, pos, brightness, range)
	local cord = part(parent, name .. "Cord", V(0.06, 1.6, 0.06), CFrame.new(pos + V(0, 1.0, 0)), DARK, Enum.Material.SmoothPlastic)
	cord.CastShadow = false
	local b = part(parent, name, V(0.42, 0.55, 0.42), CFrame.new(pos), rgb(255, 214, 160), Enum.Material.Neon)
	lib.ellipsoid(b)
	b.CastShadow = false
	b:SetAttribute("MenuLight", true)
	local l = lib.Instance.new("PointLight")
	l.Brightness = brightness
	l.Range = range
	l.Color = rgb(255, 196, 140)
	l.Shadows = true
	l.Parent = b
	return b
end

local function door(parent, z, side, ajar)
	local x = side < 0 and X0 or X1
	local inward = -side -- towards the middle of the hall
	local frameColor = TRIM
	-- frame
	part(parent, "DoorFrameL", V(0.4, 8.4, 0.5), CFrame.new(x + inward * 0.05, 4.2, z - 2.25), frameColor, Enum.Material.Wood)
	part(parent, "DoorFrameR", V(0.4, 8.4, 0.5), CFrame.new(x + inward * 0.05, 4.2, z + 2.25), frameColor, Enum.Material.Wood)
	part(parent, "DoorFrameTop", V(0.4, 0.5, 5), CFrame.new(x + inward * 0.05, 8.35, z), frameColor, Enum.Material.Wood)
	-- the dark room behind (only shows where the door stands open)
	part(parent, "DoorDark", V(0.05, 8, 4), CFrame.new(x + inward * 0.03, 4, z), DARK, Enum.Material.SmoothPlastic)
	local panelColor = rgb(52, 38, 28)
	if ajar then
		-- swung a little into the hall, a black gap beside it
		local hinge = V(x + inward * 0.1, 4, z - 2)
		local cf = CFrame.new(hinge) * CFrame.Angles(0, -side * 0.55, 0) * CFrame.new(0, 0, 2)
		part(parent, "Door", V(0.25, 8, 4), cf, panelColor, Enum.Material.Wood)
	else
		part(parent, "Door", V(0.25, 8, 4), CFrame.new(x + inward * 0.02, 4, z), panelColor, Enum.Material.Wood)
		part(parent, "Knob", V(0.25, 0.25, 0.25), CFrame.new(x + inward * 0.25, 3.9, z + 1.5), rgb(120, 96, 50), Enum.Material.Metal)
	end
end

local function frame(parent, z, side, y, w, h, inner)
	local x = (side < 0 and X0 or X1) - side * 0.12
	part(parent, "PictureFrame", V(0.15, h, w), CFrame.new(x, y, z), rgb(30, 22, 14), Enum.Material.Wood)
	part(parent, "Picture", V(0.16, h - 0.4, w - 0.4), CFrame.new(x - side * 0.02, y, z), inner, Enum.Material.SmoothPlastic)
end

function M.build()
	lib.reseed(1414)
	local menu = lib.Instance.new("Model")
	menu.Name = "Menu"

	-- shell
	box(menu, "Floor", V(X0 - 1, -1, Z1 - 1), V(X1 + 1, -0.2, Z0 + 1), PLANK_B, Enum.Material.Wood)
	local z = Z0
	local i = 0
	while z > Z1 do
		-- planks running along the hall
		for k = 0, 9 do
			local x = X0 + k + 0.5
			local len = lib.rand(6, 14)
			local zz = math.max(z - len, Z1)
			local c = ((k + i) % 2 == 0) and PLANK_A or PLANK_B
			local d = lib.rand(-6, 6)
			c = rgb(math.clamp(c.R * 255 + d, 0, 255), math.clamp(c.G * 255 + d, 0, 255), math.clamp(c.B * 255 + d, 0, 255))
			box(menu, "Plank", V(x - 0.48, -0.2, z), V(x + 0.48, 0, zz), c, Enum.Material.Wood)
		end
		z -= 10
		i += 1
	end
	box(menu, "Rug", V(-2, 0, Z0 - 3), V(2, 0.06, Z1 + 6), RUG, Enum.Material.Fabric)
	box(menu, "Ceiling", V(X0 - 1, H, Z1 - 1), V(X1 + 1, H + 1, Z0 + 1), CEIL, Enum.Material.Plaster)
	for _, side in { -1, 1 } do
		local x = side < 0 and X0 or X1
		local out = side < 0 and X0 - 1 or X1 + 1
		box(menu, "Wall", V(out, 0, Z1 - 1), V(x, H, Z0 + 1), WALLPAPER, Enum.Material.Fabric)
		box(menu, "Wainscot", V(x, 0, Z1), V(x - side * 0.12, 3.4, Z0), WAINSCOT, Enum.Material.Wood)
		box(menu, "ChairRail", V(x, 3.4, Z1), V(x - side * 0.2, 3.65, Z0), TRIM, Enum.Material.Wood)
		box(menu, "Crown", V(x, H - 0.4, Z1), V(x - side * 0.25, H, Z0), TRIM, Enum.Material.Wood)
		-- damp stains
		for _ = 1, 5 do
			local zz = lib.rand(Z1 + 4, Z0 - 4)
			local yy = lib.rand(4.5, 9.5)
			local s = lib.rand(1.2, 3)
			part(menu, "Stain", V(0.05, s * lib.rand(0.6, 1.4), s), CFrame.new(x - side * 0.03, yy, zz), rgb(56, 58, 44), Enum.Material.Fabric)
		end
	end
	box(menu, "BackWall", V(X0 - 1, 0, Z0), V(X1 + 1, H, Z0 + 1), WALLPAPER, Enum.Material.Fabric)

	-- the far wall with a window onto the night
	local endWall = Z1
	box(menu, "EndWallL", V(X0, 0, endWall - 1), V(-1.8, H, endWall), WALLPAPER, Enum.Material.Fabric)
	box(menu, "EndWallR", V(1.8, 0, endWall - 1), V(X1, H, endWall), WALLPAPER, Enum.Material.Fabric)
	box(menu, "EndWallLow", V(-1.8, 0, endWall - 1), V(1.8, 3.2, endWall), WALLPAPER, Enum.Material.Fabric)
	box(menu, "EndWallHigh", V(-1.8, 8.8, endWall - 1), V(1.8, H, endWall), WALLPAPER, Enum.Material.Fabric)
	box(menu, "Night", V(-1.8, 3.2, endWall - 1.6), V(1.8, 8.8, endWall - 1.4), rgb(14, 22, 40), Enum.Material.Neon)
	box(menu, "WindowGlass", V(-1.8, 3.2, endWall - 0.6), V(1.8, 8.8, endWall - 0.5), rgb(40, 52, 60), Enum.Material.Glass, { Transparency = 0.6 })
	box(menu, "WindowBarV", V(-0.07, 3.2, endWall - 0.5), V(0.07, 8.8, endWall - 0.35), TRIM, Enum.Material.Wood)
	box(menu, "WindowBarH", V(-1.8, 5.9, endWall - 0.5), V(1.8, 6.05, endWall - 0.35), TRIM, Enum.Material.Wood)
	box(menu, "CurtainL", V(-2.6, 2.6, endWall + 0.1), V(-1.4, 9.4, endWall + 0.35), rgb(64, 30, 32), Enum.Material.Fabric)
	box(menu, "CurtainR", V(1.5, 2.6, endWall + 0.1), V(2.4, 9.4, endWall + 0.35), rgb(64, 30, 32), Enum.Material.Fabric)
	local moon = part(menu, "Moonlight", V(1, 1, 1), CFrame.lookAt(V(0, 7, endWall - 3), V(0, 0, endWall + 20)), DARK, Enum.Material.SmoothPlastic)
	ghost(moon)
	local ml = lib.Instance.new("SpotLight")
	ml.Brightness = 1.2
	ml.Range = 30
	ml.Angle = 45
	ml.Color = rgb(120, 150, 210)
	ml.Shadows = true
	ml.Parent = moon

	-- doors and pictures
	door(menu, -712, -1, false)
	door(menu, -726, 1, true)
	door(menu, -742, -1, true)
	door(menu, -756, 1, false)
	frame(menu, -703, 1, 6.5, 2.6, 3.2, rgb(70, 64, 52))
	frame(menu, -719, -1, 6.8, 3.4, 2.4, rgb(46, 52, 44))
	frame(menu, -734, 1, 6.4, 2.2, 2.8, rgb(60, 50, 46))
	frame(menu, -749, -1, 6.6, 2, 2.6, rgb(36, 36, 40))
	frame(menu, -763, 1, 6.6, 2.4, 3, rgb(52, 44, 40))

	-- a small table and a dead phone near the camera
	part(menu, "SideTable", V(1.6, 3, 2.4), CFrame.new(X1 - 0.9, 1.5, -700), rgb(50, 36, 26), Enum.Material.Wood)
	part(menu, "Phone", V(0.8, 0.45, 1.1), CFrame.new(X1 - 0.9, 3.25, -700.2), rgb(26, 24, 22), Enum.Material.SmoothPlastic)

	-- the bulbs
	bulb(menu, "Bulb1", V(0, H - 1.6, -704), 1.1, 16)
	bulb(menu, "Bulb2", V(0, H - 1.6, -724), 0.9, 16)
	bulb(menu, "Bulb3", V(0, H - 1.6, -744), 0.9, 16)
	bulb(menu, "Bulb4", V(0, H - 1.6, -762), 1.0, 15)

	-- where things go
	local cam = part(menu, "CameraSpot", V(1, 1, 1), CFrame.lookAt(V(0.6, 5.3, Z0 - 2), V(0, 4.6, Z1)), DARK, Enum.Material.SmoothPlastic)
	ghost(cam)
	local spots = lib.folder(menu, "Spots")
	local zs = { -765, -753, -741, -729, -718, -709 }
	local xs = { 0.2, -0.6, 0.5, -0.3, 0.4, 0 }
	for k, zz in zs do
		local p = part(spots, "Spot" .. k, V(1, 0.2, 1), CFrame.lookAt(V(xs[k], 0.1, zz), V(xs[k], 0.1, zz + 1)), DARK, Enum.Material.SmoothPlastic)
		ghost(p)
	end
	local face = part(menu, "FaceSpot", V(1, 0.2, 1), CFrame.lookAt(V(0.6, 0.1, Z0 - 4.6), V(0.6, 0.1, Z0)), DARK, Enum.Material.SmoothPlastic)
	ghost(face)
	return menu
end

return M
