--!nocheck
-- Small helpers shared by the asset builders (run with Lune, not inside Roblox).
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Enum = roblox.Enum

local lib = {}

lib.roblox = roblox
lib.Instance = Instance
lib.CFrame = CFrame
lib.Vector3 = Vector3
lib.Color3 = roblox.Color3
lib.Enum = Enum

-- deterministic pseudo random numbers, so every build gives the same model
local seed = 6767
function lib.rand(a: number?, b: number?): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	local r = seed / 2147483648
	if a == nil then
		return r
	end
	return a + (b - a) * r
end

function lib.reseed(s: number)
	seed = s
end

-- a part with the defaults every static prop wants
function lib.part(parent, name: string, size, cf, color, material, opts)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts then
		for k, v in opts do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- an axis aligned box from two corners
function lib.box(parent, name: string, a, b, color, material, opts)
	local lo = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
	local hi = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
	local size = hi - lo
	return lib.part(parent, name, size, CFrame.new((lo + hi) / 2), color, material, opts)
end

function lib.ellipsoid(p)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

-- frame at `at` whose -Z looks at `target`, safe when the direction is vertical
function lib.look(at, target)
	local d = target - at
	if d.Magnitude < 1e-6 then
		return CFrame.new(at)
	end
	local u = d.Unit
	if math.abs(u.Y) > 0.98 then
		return CFrame.lookAt(at, target, Vector3.new(0, 0, -1))
	end
	return CFrame.lookAt(at, target)
end

function lib.model(parent, name: string)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

function lib.folder(parent, name: string)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

return lib
