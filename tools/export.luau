--!nocheck
-- Dumps the parts and lights of a model as JSON, for the Godot preview renderer.
local lib = require("./lib")
local serde = require("@lune/serde")
local fs = require("@lune/fs")

local Enum = lib.Enum

local M = {}

local function shapeOf(p)
	if p.ClassName == "WedgePart" then
		return "wedge"
	end
	if p.ClassName ~= "Part" then
		return "block"
	end
	local mesh = p:FindFirstChildOfClass("SpecialMesh")
	if mesh and mesh.MeshType == Enum.MeshType.Sphere then
		return "ellipsoid"
	end
	if p.Shape == Enum.PartType.Ball then
		return "ball"
	elseif p.Shape == Enum.PartType.Cylinder then
		return "cyl"
	end
	return "block"
end

function M.dump(roots, path: string)
	local parts, lights = {}, {}
	for _, root in roots do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Transparency < 1 then
					local cf = d.CFrame
					local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
					table.insert(parts, {
						n = d.Name,
						t = shapeOf(d),
						s = { d.Size.X, d.Size.Y, d.Size.Z },
						p = { x, y, z },
						r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 },
						c = { d.Color.R, d.Color.G, d.Color.B },
						tr = d.Transparency,
						neon = d.Material == Enum.Material.Neon,
						glass = d.Material == Enum.Material.Glass,
					})
				end
			elseif (d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight")) and d.Parent:IsA("BasePart") then
				local pos = d.Parent.CFrame.Position
				local dir = d.Parent.CFrame.LookVector
				if d:IsA("SpotLight") then
					if d.Face == Enum.NormalId.Bottom then
						dir = -d.Parent.CFrame.UpVector
					elseif d.Face == Enum.NormalId.Top then
						dir = d.Parent.CFrame.UpVector
					end
				end
				table.insert(lights, {
					k = d.ClassName,
					p = { pos.X, pos.Y, pos.Z },
					d = { dir.X, dir.Y, dir.Z },
					c = { d.Color.R, d.Color.G, d.Color.B },
					b = d.Brightness,
					range = d.Range,
					angle = d:IsA("SpotLight") and d.Angle or 0,
				})
			end
		end
	end
	fs.writeFile(path, serde.encode("json", { parts = parts, lights = lights }))
	return #parts, #lights
end

return M
