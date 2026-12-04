--!nocheck
-- The map: one small house at the end of a long, straight country road.
-- House floor at y = 1 (a foundation above the lawn). The front door faces +Z; the road runs
-- from the front gate (z = 46) straight away from the house, lit by five lamp posts.
-- Everything the scripts look for has a fixed name (see src/shared/Config.luau).
local lib = require("./lib")

local Instance = lib.Instance
local CFrame = lib.CFrame
local Vector3 = lib.Vector3
local Color3 = lib.Color3
local Enum = lib.Enum
local V = Vector3.new
local rgb = Color3.fromRGB

local FY = 1 -- floor level
local H = 12 -- wall height
local T = 1 -- wall thickness

local WALL = rgb(126, 118, 98)
local WALL_HALL = rgb(104, 112, 96)
local WALL_OUT = rgb(92, 96, 102)
local TRIM = rgb(54, 40, 30)
local FLOOR_WOOD = rgb(86, 62, 44)
local TILE = rgb(150, 150, 140)
local CEIL = rgb(140, 136, 124)
local DARK = rgb(20, 18, 17)
local GLASS = rgb(40, 52, 60)

local M = {}

local map, house, props, copyNodes, outside, lamps

local function part(parent, name, size, cf, color, mat, opts)
	return lib.part(parent, name, size, cf, color, mat, opts)
end

local function box(parent, name, a, b, color, mat, opts)
	return lib.box(parent, name, a, b, color, mat, opts)
end

local function nocollide(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

-- A wall running along X at constant z, from x0 to x1, with rectangular openings
-- {a, b, y0, y1, glass?} given in world x and height above the floor.
local function wallX(z, x0, x1, openings, color, mat, y0f, h)
	y0f = y0f or FY
	h = h or H
	openings = openings or {}
	table.sort(openings, function(p, q)
		return p[1] < q[1]
	end)
	local x = x0
	for _, o in openings do
		if o[1] > x then
			box(house, "Wall", V(x, y0f, z - T / 2), V(o[1], y0f + h, z + T / 2), color, mat)
		end
		if o[3] > 0 then
			box(house, "Wall", V(o[1], y0f, z - T / 2), V(o[2], y0f + o[3], z + T / 2), color, mat)
		end
		if o[4] < h then
			box(house, "Wall", V(o[1], y0f + o[4], z - T / 2), V(o[2], y0f + h, z + T / 2), color, mat)
		end
		if o[5] then
			local g = box(house, "WindowGlass", V(o[1], y0f + o[3], z - 0.1), V(o[2], y0f + o[4], z + 0.1), GLASS, Enum.Material.Glass, { Transparency = 0.55, Reflectance = 0.1 })
			g:SetAttribute("Window", true)
			-- frame and cross bars
			box(house, "Trim", V(o[1] - 0.3, y0f + o[3] - 0.3, z - 0.65), V(o[2] + 0.3, y0f + o[3], z + 0.65), TRIM, Enum.Material.Wood)
			box(house, "Trim", V(o[1] - 0.3, y0f + o[4], z - 0.65), V(o[2] + 0.3, y0f + o[4] + 0.3, z + 0.65), TRIM, Enum.Material.Wood)
			local mx = (o[1] + o[2]) / 2
			nocollide(box(house, "Trim", V(mx - 0.12, y0f + o[3], z - 0.2), V(mx + 0.12, y0f + o[4], z + 0.2), TRIM, Enum.Material.Wood))
			local my = y0f + (o[3] + o[4]) / 2
			nocollide(box(house, "Trim", V(o[1], my - 0.12, z - 0.2), V(o[2], my + 0.12, z + 0.2), TRIM, Enum.Material.Wood))
		end
		x = o[2]
	end
	if x < x1 then
		box(house, "Wall", V(x, y0f, z - T / 2), V(x1, y0f + h, z + T / 2), color, mat)
	end
end

-- same, along Z at constant x
local function wallZ(x, z0, z1, openings, color, mat)
	openings = openings or {}
	table.sort(openings, function(p, q)
		return p[1] < q[1]
	end)
	local z = z0
	for _, o in openings do
		if o[1] > z then
			box(house, "Wall", V(x - T / 2, FY, z), V(x + T / 2, FY + H, o[1]), color, mat)
		end
		if o[3] > 0 then
			box(house, "Wall", V(x - T / 2, FY, o[1]), V(x + T / 2, FY + o[3], o[2]), color, mat)
		end
		if o[4] < H then
			box(house, "Wall", V(x - T / 2, FY + o[4], o[1]), V(x + T / 2, FY + H, o[2]), color, mat)
		end
		if o[5] then
			local g = box(house, "WindowGlass", V(x - 0.1, FY + o[3], o[1]), V(x + 0.1, FY + o[4], o[2]), GLASS, Enum.Material.Glass, { Transparency = 0.55, Reflectance = 0.1 })
			g:SetAttribute("Window", true)
			box(house, "Trim", V(x - 0.65, FY + o[3] - 0.3, o[1] - 0.3), V(x + 0.65, FY + o[3], o[2] + 0.3), TRIM, Enum.Material.Wood)
			box(house, "Trim", V(x - 0.65, FY + o[4], o[1] - 0.3), V(x + 0.65, FY + o[4] + 0.3, o[2] + 0.3), TRIM, Enum.Material.Wood)
			local mz = (o[1] + o[2]) / 2
			nocollide(box(house, "Trim", V(x - 0.2, FY + o[3], mz - 0.12), V(x + 0.2, FY + o[4], mz + 0.12), TRIM, Enum.Material.Wood))
		end
		z = o[2]
	end
	if z < z1 then
		box(house, "Wall", V(x - T / 2, FY, z), V(x + T / 2, FY + H, z1), color, mat)
	end
end

local function ceilingLamp(name, pos, range)
	local base = part(props, "LampFixture", V(1.6, 0.4, 1.6), CFrame.new(pos + V(0, -0.2, 0)), rgb(60, 56, 50), Enum.Material.Metal)
	nocollide(base)
	local bulb = part(props, "LampBulb", V(1.1, 0.5, 1.1), CFrame.new(pos + V(0, -0.6, 0)), rgb(255, 214, 150), Enum.Material.Neon)
	lib.ellipsoid(bulb)
	nocollide(bulb)
	local l = Instance.new("PointLight")
	l.Color = rgb(255, 196, 130)
	l.Brightness = 0.55
	l.Range = range or 18
	l.Shadows = true
	l.Parent = bulb
	bulb:SetAttribute("HouseLight", true)
	bulb:SetAttribute("Room", name)
	return bulb
end

local function node(name, pos, room)
	local p = part(copyNodes, name, V(1, 1, 1), CFrame.new(pos), rgb(255, 0, 0), Enum.Material.SmoothPlastic, { Transparency = 1 })
	nocollide(p)
	p:SetAttribute("Room", room)
	return p
end

-- ------------------------------------------------------------------ furniture

local function sofa(cf, color)
	local m = lib.model(props, "Sofa")
	local function rel(sz, off, c)
		local p = part(m, "Sofa", sz, cf * CFrame.new(off), c or color, Enum.Material.Fabric)
		return p
	end
	rel(V(9, 1.6, 3.4), V(0, 1.3, 0))
	rel(V(9, 2.6, 1), V(0, 2.9, 1.3))
	rel(V(1, 2.2, 3.4), V(-4.5, 2.1, 0))
	rel(V(1, 2.2, 3.4), V(4.5, 2.1, 0))
	for i = -1, 1 do
		rel(V(2.8, 0.5, 2.6), V(i * 2.9, 2.35, -0.3), Color3.new(color.R * 0.85, color.G * 0.85, color.B * 0.85))
	end
	return m
end

local function tableAt(cf, w, d, h, color)
	local m = lib.model(props, "Table")
	part(m, "Top", V(w, 0.3, d), cf * CFrame.new(0, h - 0.15, 0), color, Enum.Material.Wood)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(m, "Leg", V(0.35, h - 0.3, 0.35), cf * CFrame.new(sx * (w / 2 - 0.4), (h - 0.3) / 2, sz * (d / 2 - 0.4)), color, Enum.Material.Wood)
		end
	end
	return m
end

local function chair(cf, color)
	local m = lib.model(props, "Chair")
	part(m, "Seat", V(2, 0.3, 2), cf * CFrame.new(0, 2, 0), color, Enum.Material.Wood)
	part(m, "Back", V(2, 2.4, 0.3), cf * CFrame.new(0, 3.3, 0.85), color, Enum.Material.Wood)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(m, "Leg", V(0.25, 1.85, 0.25), cf * CFrame.new(sx * 0.8, 0.95, sz * 0.8), color, Enum.Material.Wood)
		end
	end
	return m
end

local function bed(cf, blanket)
	local m = lib.model(props, "Bed")
	part(m, "Frame", V(6, 1.2, 9), cf * CFrame.new(0, 0.9, 0), rgb(70, 50, 36), Enum.Material.Wood)
	part(m, "Mattress", V(5.6, 1, 8.6), cf * CFrame.new(0, 2, 0), rgb(200, 196, 184), Enum.Material.Fabric)
	part(m, "Blanket", V(5.8, 0.4, 5.8), cf * CFrame.new(0, 2.6, -1.3), blanket, Enum.Material.Fabric)
	part(m, "Pillow", V(4, 0.7, 1.8), cf * CFrame.new(0, 2.8, 3.2), rgb(214, 210, 200), Enum.Material.Fabric)
	part(m, "Head", V(6, 4.4, 0.5), cf * CFrame.new(0, 2.2, 4.4), rgb(62, 44, 32), Enum.Material.Wood)
	return m
end

local function wardrobe(cf)
	local m = lib.model(props, "Wardrobe")
	part(m, "Body", V(5, 9, 2.4), cf * CFrame.new(0, 4.5, 0), rgb(64, 46, 34), Enum.Material.Wood)
	nocollide(part(m, "Gap", V(0.1, 8.4, 0.1), cf * CFrame.new(0, 4.6, -1.22), DARK, Enum.Material.SmoothPlastic))
	return m
end

local function picture(cf, w, h)
	local m = lib.model(props, "Picture")
	nocollide(part(m, "Frame", V(w + 0.5, h + 0.5, 0.2), cf, rgb(48, 36, 26), Enum.Material.Wood))
	-- the faces in every picture have been rubbed out
	nocollide(part(m, "Canvas", V(w, h, 0.22), cf, rgb(66, 64, 58), Enum.Material.Fabric))
	nocollide(part(m, "Smudge", V(w * 0.35, h * 0.3, 0.24), cf * CFrame.new(0, h * 0.12, 0), rgb(30, 28, 26), Enum.Material.Fabric))
	return m
end

-- ------------------------------------------------------------------ house

local function buildHouse()
	house = lib.folder(map, "House")
	props = lib.folder(map, "Props")
	copyNodes = lib.folder(map, "CopyNodes")

	-- foundation and floors (floor surface at y = FY)
	box(house, "Foundation", V(-59, 0, -29), V(37, FY - 0.2, 17), rgb(70, 70, 70), Enum.Material.Concrete)
	box(house, "Floor", V(-36, FY - 0.2, -6), V(-8, FY, 16), TILE, Enum.Material.CeramicTiles)
	box(house, "Floor", V(-8, FY - 0.2, -6), V(36, FY, 16), FLOOR_WOOD, Enum.Material.WoodPlanks)
	box(house, "Floor", V(-36, FY - 0.2, -28), V(22, FY, -6), FLOOR_WOOD, Enum.Material.WoodPlanks)
	box(house, "Floor", V(22, FY - 0.2, -28), V(36, FY, -6), TILE, Enum.Material.CeramicTiles)
	box(house, "Floor", V(-58, FY - 0.2, -28), V(-36, FY, 16), rgb(88, 88, 86), Enum.Material.Concrete)
	box(house, "Ceiling", V(-58, FY + H, -28), V(36, FY + H + 0.6, 16), CEIL, Enum.Material.Plaster)

	-- exterior walls
	local winH = { 3.5, 8.5 }
	wallX(16, -58, 36, {
		{ -56, -38, 0, 10 }, -- garage roller door opening (closed by the door itself)
		{ -28, -18, winH[1], winH[2], true }, -- kitchen window
		{ -2.5, 2.5, 0, 8.2 }, -- front door
		{ 18, 28, winH[1], winH[2], true }, -- living room window
	}, WALL_OUT, Enum.Material.Brick)
	wallX(-28, -58, 36, {
		{ -26, -20, winH[1], winH[2], true }, -- bedroom B
		{ -2, 2, 0, 8 }, -- back door (boarded)
		{ 10, 16, winH[1], winH[2], true }, -- bedroom A
		{ 28, 31, 6, 9, true }, -- bathroom
	}, WALL_OUT, Enum.Material.Brick)
	wallZ(-58, -28, 16, { { -14, -6, winH[1], winH[2], true } }, WALL_OUT, Enum.Material.Brick)
	wallZ(36, -28, 16, { { -20, -14, winH[1], winH[2], true }, { 0, 8, winH[1], winH[2], true } }, WALL_OUT, Enum.Material.Brick)

	-- interior walls
	wallZ(-36, -28, 16, { { -2, 3, 0, 8 } }, WALL, Enum.Material.Plaster) -- garage | kitchen, bedroom B
	wallZ(-8, -6, 16, { { 2, 8, 0, 8.5 } }, WALL, Enum.Material.Plaster) -- kitchen | hall
	wallZ(8, -6, 16, { { -2, 12, 0, 9 } }, WALL, Enum.Material.Plaster) -- hall | living (wide)
	wallX(-6, -36, 36, { { -5, 5, 0, 9 } }, WALL_HALL, Enum.Material.Plaster) -- front rooms | corridor + bedrooms
	wallZ(-5, -28, -6, { { -19, -14, 0, 8 } }, WALL_HALL, Enum.Material.Plaster) -- corridor | bedroom B
	wallZ(5, -28, -6, { { -19, -14, 0, 8 } }, WALL_HALL, Enum.Material.Plaster) -- corridor | bedroom A
	wallZ(22, -28, -6, { { -12, -8, 0, 8 } }, WALL, Enum.Material.Plaster) -- bedroom A | bathroom

	-- the boarded back door: it does not open
	local back = box(house, "BackDoor", V(-2, FY, -28.4), V(2, FY + 8, -27.8), rgb(58, 42, 30), Enum.Material.Wood)
	back:SetAttribute("Boarded", true)
	for i = 0, 3 do
		local p = part(house, "Board", V(5.2, 0.7, 0.3), CFrame.new(0, FY + 1.6 + i * 1.8, -27.5) * CFrame.Angles(0, 0, (i % 2 == 0 and 0.18 or -0.14)), rgb(96, 74, 52), Enum.Material.WoodPlanks)
		p.CanCollide = false
	end

	-- garage roller door
	box(house, "GarageDoor", V(-56, FY, 15.6), V(-38, FY + 10, 16.3), rgb(110, 112, 108), Enum.Material.CorrodedMetal)
	for i = 1, 9 do
		nocollide(box(house, "Rib", V(-56, FY + i * 1.05, 16.3), V(-38, FY + i * 1.05 + 0.12, 16.45), rgb(80, 82, 80), Enum.Material.Metal))
	end

	-- skirting along the interior
	-- roof: two slopes over the house, one over the garage
	local function roofSlope(x0, x1, zMid, rise, depth, side)
		local w = Instance.new("WedgePart")
		w.Name = "Roof"
		w.Anchored = true
		w.Size = V(x1 - x0, rise, depth)
		w.Color = rgb(52, 48, 50)
		w.Material = Enum.Material.RoofShingles
		w.CFrame = CFrame.new((x0 + x1) / 2, FY + H + 0.6 + rise / 2, zMid + side * depth / 2) * CFrame.Angles(0, side > 0 and math.pi or 0, 0)
		w.Parent = house
	end
	roofSlope(-37, 37, -6, 9, 23.5, 1)
	roofSlope(-37, 37, -6, 9, 23.5, -1)
	roofSlope(-59, -37, -6, 5, 23.5, 1)
	roofSlope(-59, -37, -6, 5, 23.5, -1)
	box(house, "Chimney", V(20, FY + H, -12), V(24, FY + H + 12, -8), rgb(80, 52, 44), Enum.Material.Brick)

	-- front door: a hinged panel the server swings; inside/outside spots for the scripts
	local door = lib.model(map, "FrontDoor")
	local hingeX, z = -2.25, 16
	local hinge = part(door, "Hinge", V(0.4, 8.2, 0.4), CFrame.new(hingeX, FY + 4.1, z), TRIM, Enum.Material.Wood, { Transparency = 1, CanCollide = false })
	local panel = part(door, "Panel", V(4.5, 8.2, 0.5), CFrame.new(0, FY + 4.1, z), rgb(70, 30, 26), Enum.Material.WoodPlanks)
	for _, oy in { 1.4, -1.8 } do
		nocollide(part(door, "Inset", V(3.2, 2.6, 0.6), CFrame.new(0, FY + 4.1 + oy, z), rgb(60, 24, 22), Enum.Material.WoodPlanks))
	end
	-- peephole window at eye height
	local peep = part(door, "Peep", V(1.4, 1.4, 0.62), CFrame.new(0, FY + 6, z), GLASS, Enum.Material.Glass, { Transparency = 0.4 })
	peep.CanCollide = false
	local knob = part(door, "Knob", V(0.45, 0.45, 1.2), CFrame.new(1.7, FY + 3.6, z), rgb(170, 150, 90), Enum.Material.Metal)
	knob.Shape = Enum.PartType.Ball
	knob.CanCollide = false
	local outside = part(door, "OutsideSpot", V(2, 1, 2), CFrame.new(0, FY + 2.5, z + 5) * CFrame.Angles(0, 0, 0), rgb(0, 255, 0), Enum.Material.SmoothPlastic, { Transparency = 1 })
	nocollide(outside)
	local inside = part(door, "InsideSpot", V(2, 1, 2), CFrame.new(0, FY + 2.5, z - 5) * CFrame.Angles(0, math.pi, 0), rgb(0, 255, 0), Enum.Material.SmoothPlastic, { Transparency = 1 })
	nocollide(inside)
	box(house, "Trim", V(-3, FY, 15.3), V(-2.5, FY + 8.7, 16.7), TRIM, Enum.Material.Wood)
	box(house, "Trim", V(2.5, FY, 15.3), V(3, FY + 8.7, 16.7), TRIM, Enum.Material.Wood)
	box(house, "Trim", V(-3, FY + 8.2, 15.3), V(3, FY + 8.7, 16.7), TRIM, Enum.Material.Wood)
	-- porch light over the door (part of the house power)
	local porch = ceilingLamp("Porch", V(0, FY + 10.6, 18.2), 22)
	porch.Parent = props

	-- lights per room
	ceilingLamp("Hall", V(0, FY + H, 6))
	ceilingLamp("Living", V(22, FY + H, 5), 22)
	ceilingLamp("Kitchen", V(-22, FY + H, 5), 22)
	ceilingLamp("Corridor", V(0, FY + H, -17))
	ceilingLamp("BedroomA", V(13, FY + H, -17))
	ceilingLamp("BedroomB", V(-20, FY + H, -17))
	ceilingLamp("Bathroom", V(29, FY + H, -17), 14)
	ceilingLamp("Garage", V(-47, FY + H, -6), 24)

	-- copy wander nodes
	node("N", V(0, FY + 3, 10), "Hall")
	node("N", V(0, FY + 3, 0), "Hall")
	node("N", V(16, FY + 3, 10), "Living")
	node("N", V(28, FY + 3, -1), "Living")
	node("N", V(22, FY + 3, 12), "Living")
	node("N", V(-16, FY + 3, 10), "Kitchen")
	node("N", V(-28, FY + 3, 0), "Kitchen")
	node("N", V(0, FY + 3, -12), "Corridor")
	node("N", V(0, FY + 3, -24), "Corridor")
	node("N", V(12, FY + 3, -22), "BedroomA")
	node("N", V(16, FY + 3, -10), "BedroomA")
	node("N", V(29, FY + 3, -20), "Bathroom")
	node("N", V(-14, FY + 3, -22), "BedroomB")
	node("N", V(-28, FY + 3, -12), "BedroomB")
	node("N", V(-46, FY + 3, -16), "Garage")
	node("N", V(-46, FY + 3, 8), "Garage")

	-- spawns, all inside
	local spawns = lib.folder(map, "Spawns")
	local spots = { V(18, FY + 3, 8), V(24, FY + 3, 2), V(14, FY + 3, 0), V(0, FY + 3, 8), V(-16, FY + 3, 4), V(-24, FY + 3, 10), V(12, FY + 3, 12), V(26, FY + 3, 10) }
	for i, p in spots do
		nocollide(part(spawns, "Spawn" .. i, V(2, 1, 2), CFrame.new(p), rgb(0, 0, 255), Enum.Material.SmoothPlastic, { Transparency = 1 }))
	end
end

local function furnish()
	-- living room: sofa facing the TV on the east wall
	sofa(CFrame.new(20, FY, 4) * CFrame.Angles(0, -math.pi / 2, 0), rgb(92, 70, 60))
	part(props, "Rug", V(12, 0.1, 14), CFrame.new(26, FY + 0.05, 4), rgb(96, 40, 36), Enum.Material.Carpet, { CanCollide = false })
	tableAt(CFrame.new(27, FY, 4), 3, 6, 1.8, rgb(70, 50, 36))
	local tvStand = part(props, "TVStand", V(3, 3, 7), CFrame.new(34, FY + 1.5, 4), rgb(54, 40, 30), Enum.Material.Wood)
	local tv = lib.model(map, "TV")
	part(tv, "Body", V(3.4, 4, 5.2), CFrame.new(33.8, FY + 5, 4), rgb(40, 38, 36), Enum.Material.SmoothPlastic)
	local screen = part(tv, "Screen", V(4.2, 3.2, 0.2), CFrame.lookAt(V(32.05, FY + 5.1, 4), V(0, FY + 5.1, 4)), rgb(10, 12, 12), Enum.Material.Glass)
	screen.CanCollide = false
	local glow = Instance.new("SurfaceLight")
	glow.Name = "Glow"
	glow.Face = Enum.NormalId.Front
	glow.Color = rgb(170, 200, 255)
	glow.Brightness = 1.4
	glow.Range = 16
	glow.Angle = 120
	glow.Parent = screen
	for _, oz in { -1, 1 } do
		local ant = part(tv, "Rabbit", V(0.15, 3, 0.15), CFrame.new(33.8, FY + 8, 4 + oz * 0.6) * CFrame.Angles(oz * 0.5, 0, 0) * CFrame.new(0, 1.2, 0), rgb(150, 150, 150), Enum.Material.Metal)
		ant.CanCollide = false
	end
	tvStand.Parent = props
	local chairA = lib.model(props, "Armchair")
	part(chairA, "Seat", V(4, 2.2, 4), CFrame.new(30, FY + 1.1, 13), rgb(70, 76, 60), Enum.Material.Fabric)
	part(chairA, "Back", V(4, 3, 1), CFrame.new(30, FY + 3.2, 14.6), rgb(70, 76, 60), Enum.Material.Fabric)
	part(props, "Bookshelf", V(1.8, 9, 7), CFrame.new(10, FY + 4.5, -2), rgb(60, 44, 32), Enum.Material.Wood)
	picture(CFrame.new(22, FY + 7, -5.35), 4, 3)
	picture(CFrame.new(35.35, FY + 7, -2) * CFrame.Angles(0, math.pi / 2, 0), 2.6, 3.4)

	-- hall
	part(props, "HallTable", V(1.6, 3, 4), CFrame.new(-6.8, FY + 1.5, 12), rgb(64, 46, 34), Enum.Material.Wood)
	part(props, "Phone", V(1, 0.6, 1.4), CFrame.new(-6.8, FY + 3.3, 12), rgb(30, 30, 30), Enum.Material.SmoothPlastic)
	local rack = part(props, "CoatRack", V(0.4, 7, 0.4), CFrame.new(6, FY + 3.5, 14.2), rgb(54, 40, 30), Enum.Material.Wood)
	rack.CanCollide = false
	part(props, "Coat", V(1.6, 3.4, 0.8), CFrame.new(6, FY + 4.6, 13.6), rgb(40, 36, 44), Enum.Material.Fabric, { CanCollide = false })
	part(props, "Doormat", V(4, 0.08, 2.5), CFrame.new(0, FY + 0.04, 13.8), rgb(80, 64, 44), Enum.Material.Fabric, { CanCollide = false })

	-- kitchen
	box(props, "Counter", V(-35.5, FY, -5.5), V(-14, FY + 3.4, -2.5), rgb(150, 140, 120), Enum.Material.Marble)
	box(props, "Cabinet", V(-35.5, FY + 7, -5.5), V(-14, FY + 10.5, -3.5), rgb(90, 70, 52), Enum.Material.Wood)
	box(props, "Fridge", V(-35.5, FY, 6), V(-32, FY + 8.5, 11), rgb(200, 200, 190), Enum.Material.SmoothPlastic)
	box(props, "Stove", V(-24, FY, -5.5), V(-20, FY + 3.5, -2.5), rgb(60, 60, 62), Enum.Material.Metal)
	box(props, "Sink", V(-30, FY + 3.4, -5.2), V(-27, FY + 3.5, -2.8), rgb(160, 160, 160), Enum.Material.Metal)
	tableAt(CFrame.new(-22, FY, 7), 7, 4.5, 3, rgb(84, 60, 42))
	chair(CFrame.new(-22, FY, 10.5) * CFrame.Angles(0, 0, 0), rgb(70, 50, 36))
	chair(CFrame.new(-22, FY, 3.5) * CFrame.Angles(0, math.pi, 0), rgb(70, 50, 36))
	chair(CFrame.new(-27, FY, 7) * CFrame.Angles(0, math.pi / 2, 0), rgb(70, 50, 36))
	picture(CFrame.new(-9.4, FY + 7, 12) * CFrame.Angles(0, -math.pi / 2, 0), 3, 2.2)

	-- corridor
	part(props, "Runner", V(4, 0.08, 20), CFrame.new(0, FY + 0.04, -17), rgb(70, 30, 30), Enum.Material.Carpet, { CanCollide = false })
	picture(CFrame.new(-4.35, FY + 7, -10) * CFrame.Angles(0, math.pi / 2, 0), 2.4, 3)
	picture(CFrame.new(4.35, FY + 7, -24) * CFrame.Angles(0, -math.pi / 2, 0), 2.4, 3)
	picture(CFrame.new(4.35, FY + 7, -10) * CFrame.Angles(0, -math.pi / 2, 0), 2, 2)

	-- bedrooms
	bed(CFrame.new(16, FY, -21.5) * CFrame.Angles(0, math.pi, 0), rgb(70, 80, 100))
	wardrobe(CFrame.new(20, FY, -8) * CFrame.Angles(0, math.pi, 0))
	part(props, "Nightstand", V(2, 2.4, 2), CFrame.new(11.5, FY + 1.2, -26), rgb(64, 46, 34), Enum.Material.Wood)
	bed(CFrame.new(-28, FY, -21.5) * CFrame.Angles(0, math.pi, 0), rgb(100, 70, 76))
	wardrobe(CFrame.new(-34.6, FY, -12) * CFrame.Angles(0, -math.pi / 2, 0))
	part(props, "ToyBox", V(3, 2, 2), CFrame.new(-10, FY + 1, -26), rgb(150, 60, 50), Enum.Material.Wood)

	-- bathroom
	box(props, "Tub", V(30, FY, -27.5), V(35.5, FY + 2.6, -21), rgb(200, 200, 196), Enum.Material.Marble)
	box(props, "Toilet", V(33, FY, -12), V(35.5, FY + 2.4, -9.5), rgb(210, 210, 205), Enum.Material.Marble)
	box(props, "BathSink", V(23, FY + 2.6, -16), V(25, FY + 3.4, -13), rgb(210, 210, 205), Enum.Material.Marble)

	-- garage: dead car, workbench, the breaker box on the back wall
	local car = lib.model(props, "Car")
	part(car, "Body", V(7, 3, 14), CFrame.new(-47, FY + 2.2, 4), rgb(60, 70, 64), Enum.Material.Metal)
	part(car, "Cabin", V(6.4, 2.6, 7), CFrame.new(-47, FY + 4.9, 3), rgb(56, 64, 60), Enum.Material.Metal)
	part(car, "Windows", V(6.5, 2, 7.1), CFrame.new(-47, FY + 5, 3), rgb(20, 24, 28), Enum.Material.Glass, { Transparency = 0.2, CanCollide = false })
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local w = part(car, "Wheel", V(1.2, 2.6, 2.6), CFrame.new(-47 + sx * 3.4, FY + 1.3, 4 + sz * 4.4), rgb(20, 20, 20), Enum.Material.Rubber)
			w.Shape = Enum.PartType.Cylinder
		end
	end
	box(props, "Workbench", V(-57.5, FY, -20), V(-54, FY + 3.2, -10), rgb(90, 70, 50), Enum.Material.WoodPlanks)
	box(props, "Shelf", V(-46, FY, -27.5), V(-38, FY + 8, -25.5), rgb(80, 80, 78), Enum.Material.Metal)
	for i = 0, 2 do
		part(props, "Box", V(2.4, 2, 1.8), CFrame.new(-44 + i * 2.6, FY + 2.6 + (i % 2) * 2.6, -26.5), rgb(150, 120, 80), Enum.Material.Cardboard)
	end
	local breaker = lib.model(map, "Breaker")
	part(breaker, "Box", V(3, 4, 0.8), CFrame.new(-50, FY + 5, -27.1), rgb(120, 124, 120), Enum.Material.Metal)
	local lever = part(breaker, "Lever", V(0.5, 1.4, 0.6), CFrame.new(-50, FY + 5, -26.5), rgb(160, 30, 30), Enum.Material.SmoothPlastic)
	lever.CanCollide = false
	local led = part(breaker, "Led", V(0.3, 0.3, 0.2), CFrame.new(-49, FY + 6.4, -26.65), rgb(40, 255, 60), Enum.Material.Neon)
	led.CanCollide = false
end

-- ------------------------------------------------------------------ outside

local function tree(pos, h, r)
	local m = lib.model(outside, "Tree")
	local trunk = part(m, "Trunk", V(1.4, h, 1.4), CFrame.new(pos + V(0, h / 2, 0)), rgb(34, 26, 22), Enum.Material.Wood)
	trunk.Shape = Enum.PartType.Block
	local n = 4
	for i = 0, n - 1 do
		local s = r * (1 - i / (n + 0.6))
		local p = part(m, "Leaves", V(s * 2, h * 0.24, s * 2), CFrame.new(pos + V(0, h * 0.42 + i * h * 0.16, 0)) * CFrame.Angles(0, lib.rand(0, 6.28), 0), rgb(18, 28, 22), Enum.Material.LeafyGrass)
		p.CanCollide = false
	end
	return m
end

local function lampPost(name, z, x)
	local m = lib.model(lamps, name)
	x = x or 9
	part(m, "Pole", V(0.7, 15, 0.7), CFrame.new(x, 7.5, z), rgb(40, 40, 42), Enum.Material.Metal)
	part(m, "Arm", V(4.5, 0.4, 0.4), CFrame.new(x - 2, 14.8, z), rgb(40, 40, 42), Enum.Material.Metal)
	local head = part(m, "Head", V(1.8, 0.7, 1.2), CFrame.new(x - 4, 14.5, z), rgb(30, 30, 30), Enum.Material.Metal)
	head.CanCollide = false
	local bulb = part(m, "Bulb", V(1.2, 0.3, 0.8), CFrame.new(x - 4, 14.1, z), rgb(255, 170, 90), Enum.Material.Neon)
	bulb.CanCollide = false
	local l = Instance.new("SpotLight")
	l.Face = Enum.NormalId.Bottom
	l.Color = rgb(255, 164, 90)
	l.Brightness = 3
	l.Range = 26
	l.Angle = 100
	l.Shadows = true
	l.Parent = bulb
	m:SetAttribute("Z", z)
	-- where the giant stands, just at the edge of the light, facing the house
	local spot = part(m, "GiantSpot", V(2, 1, 2), CFrame.lookAt(V(x + 9, 0, z + 4), V(0, 0, 0)), rgb(255, 0, 255), Enum.Material.SmoothPlastic, { Transparency = 1 })
	nocollide(spot)
	return m
end

local function buildOutside()
	outside = lib.folder(map, "Outside")
	local out = outside
	lamps = lib.folder(map, "Lamps")
	box(out, "Lawn", V(-120, -2, -90), V(110, 0, 52), rgb(34, 44, 30), Enum.Material.Grass)
	box(out, "Field", V(-120, -2, 52), V(110, -0.05, 380), rgb(38, 42, 30), Enum.Material.Ground)
	box(out, "Road", V(-7, -0.05, 46), V(7, 0.1, 372), rgb(36, 36, 38), Enum.Material.Asphalt)
	for z = 52, 368, 14 do
		nocollide(box(out, "Line", V(-0.25, 0.1, z), V(0.25, 0.14, z + 6), rgb(170, 160, 120), Enum.Material.SmoothPlastic))
	end
	-- porch, steps and path
	box(out, "Porch", V(-8, FY - 0.4, 16.5), V(8, FY, 22), rgb(74, 58, 44), Enum.Material.WoodPlanks)
	box(out, "Step", V(-4, 0, 22), V(4, 0.5, 23.5), rgb(74, 58, 44), Enum.Material.WoodPlanks)
	box(out, "Path", V(-2.5, 0, 23.5), V(2.5, 0.06, 46), rgb(96, 94, 90), Enum.Material.Pavement)
	for _, sx in { -1, 1 } do
		part(out, "PorchPost", V(0.6, 11, 0.6), CFrame.new(sx * 7.6, FY + 5.5, 21.6), rgb(60, 48, 38), Enum.Material.Wood)
	end
	box(out, "PorchRoof", V(-8.5, FY + 11, 16), V(8.5, FY + 11.6, 22.4), rgb(52, 48, 50), Enum.Material.RoofShingles)

	-- picket fence around the yard, with the gate gap at the path
	local function fenceX(z, x0, x1)
		for x = x0, x1 - 1.5, 1.5 do
			if math.abs(x + 0.6) > 3.2 then
				part(out, "Picket", V(0.5, 3.6 + lib.rand(-0.2, 0.2), 0.3), CFrame.new(x + 0.6, 1.8, z) * CFrame.Angles(0, 0, lib.rand(-0.04, 0.04)), rgb(150, 146, 136), Enum.Material.Wood)
			end
		end
		box(out, "Rail", V(x0, 2.6, z - 0.1), V(-3, 2.9, z + 0.1), rgb(140, 136, 126), Enum.Material.Wood)
		box(out, "Rail", V(3, 2.6, z - 0.1), V(x1, 2.9, z + 0.1), rgb(140, 136, 126), Enum.Material.Wood)
	end
	fenceX(46, -62, 40)
	box(out, "SideFence", V(-62.3, 0, -32), V(-61.7, 3.5, 46), rgb(130, 126, 118), Enum.Material.WoodPlanks)
	box(out, "SideFence", V(39.7, 0, -32), V(40.3, 3.5, 46), rgb(130, 126, 118), Enum.Material.WoodPlanks)
	box(out, "BackFence", V(-62, 0, -32.3), V(40, 3.5, -31.7), rgb(130, 126, 118), Enum.Material.WoodPlanks)
	-- the gate hangs open
	local gate = part(out, "Gate", V(5.5, 3.4, 0.3), CFrame.new(3, 1.9, 46) * CFrame.Angles(0, -1.2, 0) * CFrame.new(2.75, 0, 0), rgb(140, 136, 126), Enum.Material.Wood)
	gate.CanCollide = false
	part(out, "Mailbox", V(1.2, 1.2, 2), CFrame.new(-5, 4, 47), rgb(60, 60, 70), Enum.Material.Metal)
	part(out, "MailPost", V(0.4, 3.4, 0.4), CFrame.new(-5, 1.7, 47), rgb(54, 40, 30), Enum.Material.Wood)

	-- TV antenna in the front yard
	local ant = lib.model(map, "Antenna")
	part(ant, "Base", V(2.6, 0.8, 2.6), CFrame.new(22, 0.4, 32), rgb(80, 80, 80), Enum.Material.Concrete)
	part(ant, "Mast", V(0.5, 20, 0.5), CFrame.new(22, 10, 32), rgb(130, 130, 134), Enum.Material.Metal)
	local head = lib.model(ant, "Head")
	local hcf = CFrame.new(22, 19.5, 32)
	part(head, "Boom", V(0.3, 0.3, 7), hcf, rgb(150, 150, 154), Enum.Material.Metal)
	for i = -3, 3 do
		part(head, "Element", V(5 - math.abs(i) * 0.5, 0.15, 0.15), hcf * CFrame.new(0, 0, i * 1.05), rgb(150, 150, 154), Enum.Material.Metal)
	end
	nocollide(part(ant, "Cable", V(0.15, 0.15, 16), CFrame.lookAt(V(22, 10, 24), V(22, 10, 16)) * CFrame.new(0, 0, 0), rgb(20, 20, 20), Enum.Material.Rubber))

	-- road lamps (the giant moves from one to the next), plus the lamp by the gate
	lampPost("Lamp5", 335)
	lampPost("Lamp4", 255)
	lampPost("Lamp3", 185)
	lampPost("Lamp2", 125)
	lampPost("Lamp1", 75)
	lampPost("Lamp0", 49, 11)

	-- trees along the fields and behind the house
	lib.reseed(46)
	for i = 1, 70 do
		local side = (i % 2 == 0) and 1 or -1
		local z = lib.rand(-80, 370)
		local x = side * lib.rand(22, 105)
		if not (z < 50 and x > -66 and x < 44) then
			tree(V(x, 0, z), lib.rand(16, 30), lib.rand(3, 6))
		end
	end
	for i = 1, 14 do
		tree(V(lib.rand(-110, 100), 0, lib.rand(-90, -40)), lib.rand(18, 32), lib.rand(3, 6))
	end

	-- neighbours: dark, far apart; one window is lit and someone stands in it
	local function neighbour(cx, cz, lit)
		local m = lib.model(out, "Neighbour")
		part(m, "Body", V(22, 11, 18), CFrame.new(cx, 5.5, cz), rgb(40, 40, 44), Enum.Material.Brick)
		local r = Instance.new("WedgePart")
		r.Anchored = true
		r.Size = V(22, 6, 9)
		r.CFrame = CFrame.new(cx, 14, cz + 4.5) * CFrame.Angles(0, math.pi, 0)
		r.Color = rgb(30, 28, 30)
		r.Material = Enum.Material.RoofShingles
		r.Parent = m
		local r2 = r:Clone()
		r2.CFrame = CFrame.new(cx, 14, cz - 4.5)
		r2.Parent = m
		local face = cx > 0 and -1 or 1
		local win = part(m, "Window", V(0.3, 3, 3), CFrame.new(cx + face * 11.05, 6, cz), lit and rgb(255, 190, 120) or rgb(10, 10, 12), lit and Enum.Material.Neon or Enum.Material.Glass)
		win.CanCollide = false
		if lit then
			nocollide(part(m, "Figure", V(0.2, 2.4, 0.9), CFrame.new(cx + face * 11.25, 5.6, cz + 0.4), rgb(8, 8, 8), Enum.Material.SmoothPlastic))
			nocollide(part(m, "FigureHead", V(0.2, 0.9, 0.8), CFrame.new(cx + face * 11.25, 7.3, cz + 0.4), rgb(8, 8, 8), Enum.Material.SmoothPlastic))
			local l = Instance.new("PointLight")
			l.Color = rgb(255, 180, 110)
			l.Brightness = 0.8
			l.Range = 12
			l.Parent = win
		end
	end
	neighbour(-46, 110, false)
	neighbour(44, 170, true)
	neighbour(-50, 240, false)
	neighbour(48, 300, false)

	-- invisible walls: the fields go on, but there is nowhere to go
	local walls = lib.folder(map, "Bounds")
	local function inv(a, b)
		local p = box(walls, "Bound", a, b, rgb(0, 0, 0), Enum.Material.SmoothPlastic, { Transparency = 1 })
		p.CanQuery = false
		return p
	end
	inv(V(-70, 0, -40), V(-68, 60, 380))
	inv(V(48, 0, -40), V(50, 60, 380))
	inv(V(-70, 0, -42), V(50, 60, -40))
	inv(V(-70, 0, 366), V(50, 60, 368))
	-- a fallen tree closes the road at the far end
	part(out, "FallenTree", V(30, 3, 3), CFrame.new(0, 1.5, 362) * CFrame.Angles(0, 0.15, 0.05), rgb(34, 26, 22), Enum.Material.Wood)
end

function M.build()
	lib.reseed(1997)
	map = Instance.new("Model")
	map.Name = "Map"
	buildHouse()
	furnish()
	buildOutside()
	return map
end

return M
