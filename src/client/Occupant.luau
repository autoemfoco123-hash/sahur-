-- The Occupant's real shape (the one copies turn into).
-- It is built on the client from the mesh data in ReplicatedStorage.Shared.OccupantData
-- (EditableMesh + EditableImage), so it works without uploading anything. If those APIs are
-- not allowed in this experience, it uses MeshParts imported by hand into
-- ReplicatedStorage.SkinAssets (OccupantHead / OccupantStand / OccupantFold / OccupantReach),
-- and if those are missing too, the part-built creature in ReplicatedStorage.SkinAssets.Creature.
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Data = ReplicatedStorage.Shared:WaitForChild("OccupantData")
local Poses = require(Data:WaitForChild("Poses"))

local Occupant = {}

export type Pose = "Stand" | "Fold" | "Reach"

-- the head's lean, the way it was approved: lolling to one side
Occupant.TILT = CFrame.fromEulerAnglesYXZ(0.12, 0.15, 0.95)

local templates: { [string]: BasePart } = {}
local images: { [string]: EditableImage } = {}
local mode: "mesh" | "imported" | "parts" | "none" = "none"
local ready = false
local building = false

-- ------------------------------------------------------------------ base64

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64: { [number]: number } = {}
for i = 1, 64 do
	B64[string.byte(ALPHABET, i)] = i - 1
end

local function decode(text: string): buffer
	local s = string.gsub(text, "[^%w%+/]", "") -- drops line breaks and '=' padding
	local n = #s
	local outLen = (n * 3) // 4
	local out = buffer.create(outLen)
	local o = 0
	for i = 1, n, 4 do
		local a, b, c, d = string.byte(s, i, i + 3)
		local v = B64[a] * 262144 + B64[b] * 4096 + (c and B64[c] or 0) * 64 + (d and B64[d] or 0)
		buffer.writeu8(out, o, v // 65536)
		if o + 1 < outLen then
			buffer.writeu8(out, o + 1, (v // 256) % 256)
		end
		if o + 2 < outLen then
			buffer.writeu8(out, o + 2, v % 256)
		end
		o += 3
		if i % 40000 == 1 then
			task.wait()
		end
	end
	return out
end

-- ------------------------------------------------------------------ building

local function buildImage(d: any): EditableImage
	local ts = d.texSize
	local ind = decode(d.tex)
	local pal = d.palette
	local colors = table.create(256, 0)
	for k = 0, 255 do
		local r = pal[k * 3 + 1] or 0
		local g = pal[k * 3 + 2] or 0
		local b = pal[k * 3 + 3] or 0
		-- RGBA, little endian
		colors[k + 1] = r + g * 256 + b * 65536 + 255 * 16777216
	end
	local px = buffer.create(ts * ts * 4)
	for i = 0, ts * ts - 1 do
		buffer.writeu32(px, i * 4, colors[buffer.readu8(ind, i) + 1])
	end
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(ts, ts) })
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(ts, ts), px)
	return img
end

local function buildMesh(name: string): BasePart
	local d = require(Data:WaitForChild(name)) :: any
	local buf = decode(d.data)
	local nv, nt = d.verts, d.tris
	local lo, hi = d.lo, d.hi
	-- vertices are stored around the mesh's own bounding box; put them around its centre
	local cx, cy, cz = (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2
	local sx, sy, sz = (hi[1] - lo[1]) / 65535, (hi[2] - lo[2]) / 65535, (hi[3] - lo[3]) / 65535
	local oN, oU, oI = nv * 6, nv * 9, nv * 13
	local flipV = Config.MESH_FLIP_V
	local flipW = Config.MESH_FLIP_WINDING

	local em = AssetService:CreateEditableMesh({})
	local vid = table.create(nv)
	local nid = table.create(nv)
	local uid = table.create(nv)
	for i = 0, nv - 1 do
		local p = i * 6
		vid[i + 1] = em:AddVertex(Vector3.new(
			lo[1] + buffer.readu16(buf, p) * sx - cx,
			lo[2] + buffer.readu16(buf, p + 2) * sy - cy,
			lo[3] + buffer.readu16(buf, p + 4) * sz - cz
		))
		local q = oN + i * 3
		local nrm = Vector3.new(
			(buffer.readu8(buf, q) - 128) / 127,
			(buffer.readu8(buf, q + 1) - 128) / 127,
			(buffer.readu8(buf, q + 2) - 128) / 127
		)
		if nrm.Magnitude < 1e-3 then
			nrm = Vector3.yAxis
		end
		nid[i + 1] = em:AddNormal(nrm.Unit)
		local u = oU + i * 4
		local v = buffer.readu16(buf, u + 2) / 65535
		if flipV then
			v = 1 - v
		end
		uid[i + 1] = em:AddUV(Vector2.new(buffer.readu16(buf, u) / 65535, v))
		if i % 3000 == 2999 then
			task.wait()
		end
	end
	for t = 0, nt - 1 do
		local q = oI + t * 6
		local a = buffer.readu16(buf, q) + 1
		local b = buffer.readu16(buf, q + 2) + 1
		local c = buffer.readu16(buf, q + 4) + 1
		if flipW then
			b, c = c, b
		end
		local f = em:AddTriangle(vid[a], vid[b], vid[c])
		em:SetFaceNormals(f, { nid[a], nid[b], nid[c] })
		em:SetFaceUVs(f, { uid[a], uid[b], uid[c] })
		if t % 2500 == 2499 then
			task.wait()
		end
	end

	local okPart, part = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromObject(em), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	if not okPart then
		part = AssetService:CreateMeshPartAsync(Content.fromObject(em))
	end
	local mp = part :: MeshPart
	local img = buildImage(d)
	images[name] = img
	mp.TextureContent = Content.fromObject(img)
	mp.Size = Vector3.new(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
	return mp
end

local function finish(p: BasePart, name: string)
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Color = Color3.new(1, 1, 1)
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.CastShadow = true
	-- always the size the pose table expects, whatever the importer did
	local info = (Poses :: any)[name]
	if info then
		p.Size = info.size
	end
	templates[name] = p
end

local function tryMeshData(): boolean
	local ok, err = pcall(function()
		for _, name in { "Head", "Stand", "Fold", "Reach" } do
			finish(buildMesh(name), name)
			task.wait()
		end
	end)
	if not ok then
		warn("[SKIN] Occupant mesh data could not be built (enable Game Settings > Security > Allow Mesh / Image APIs):", err)
		table.clear(templates)
	end
	return ok
end

local function tryImported(): boolean
	local assets = ReplicatedStorage:FindFirstChild("SkinAssets")
	if not assets then
		return false
	end
	local found = {}
	for _, name in { "Head", "Stand", "Fold", "Reach" } do
		local obj = assets:FindFirstChild("Occupant" .. name, true)
		if obj and not obj:IsA("MeshPart") then
			obj = obj:FindFirstChildWhichIsA("MeshPart", true)
		end
		if not obj then
			return false
		end
		found[name] = obj
	end
	for name, obj in found do
		finish(obj:Clone(), name)
	end
	return true
end

function Occupant.init()
	if building then
		return
	end
	building = true
	if tryMeshData() then
		mode = "mesh"
	elseif tryImported() then
		mode = "imported"
	else
		local assets = ReplicatedStorage:FindFirstChild("SkinAssets")
		mode = (assets and assets:FindFirstChild("Creature")) and "parts" or "none"
	end
	ready = true
end

function Occupant.isReady(): boolean
	return ready
end

function Occupant.mode(): string
	return mode
end

-- waits (a little) for the meshes to finish building
function Occupant.waitReady(timeout: number?)
	local t0 = os.clock()
	while not ready and os.clock() - t0 < (timeout or 6) do
		task.wait(0.05)
	end
end

-- ------------------------------------------------------------------ instances

local function clonePart(name: string): BasePart
	local t = templates[name]
	local c = t:Clone()
	local img = images[name]
	if img and c:IsA("MeshPart") then
		c.TextureContent = Content.fromObject(img)
	end
	return c
end

local function placeParts(model: Model)
	local root = model.PrimaryPart :: BasePart
	local s = model:GetAttribute("Size") or 1
	local pose = model:GetAttribute("Pose") or "Stand"
	local info = (Poses :: any)[pose]
	local body = model:FindFirstChild("Body") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	local tilt = model:GetAttribute("Tilt") or Vector3.zero
	if body then
		body.Size = info.size * s
		body.CFrame = root.CFrame * CFrame.new(info.center * s)
	end
	if head then
		head.Size = Poses.Head.size * s
		local lean = Occupant.TILT * CFrame.fromEulerAnglesYXZ(tilt.X, tilt.Y, tilt.Z)
		head.CFrame = root.CFrame * CFrame.new(info.headJoint * s) * lean * CFrame.new(Poses.Head.center * s)
	end
end

-- a new Occupant standing with its feet at `cf` (looking along cf.LookVector)
function Occupant.new(pose: Pose?, size: number?, cf: CFrame?): Model
	local model = Instance.new("Model")
	model.Name = "Occupant"
	local at = cf or CFrame.new()
	if mode == "parts" then
		local m = (ReplicatedStorage.SkinAssets :: any).Creature:Clone() :: Model
		m.Name = "Occupant"
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		if size and size ~= 1 then
			pcall(function()
				m:ScaleTo(size)
			end)
		end
		m:PivotTo(at * CFrame.new(0, 0.1 * (size or 1), 0))
		m:SetAttribute("Pose", pose or "Stand")
		return m
	end
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.CFrame = at
	root.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("Pose", pose or "Stand")
	model:SetAttribute("Size", size or 1)
	if mode == "mesh" or mode == "imported" then
		local body = clonePart(pose or "Stand")
		body.Name = "Body"
		body.Parent = model
		local head = clonePart("Head")
		head.Name = "Head"
		head.Parent = model
		placeParts(model)
	end
	return model
end

function Occupant.setPose(model: Model, pose: Pose)
	if model:GetAttribute("Pose") == pose then
		return
	end
	model:SetAttribute("Pose", pose)
	if mode ~= "mesh" and mode ~= "imported" then
		return
	end
	local old = model:FindFirstChild("Body")
	local body = clonePart(pose)
	body.Name = "Body"
	body.Parent = model
	if old then
		old:Destroy()
	end
	placeParts(model)
end

-- extra lean on top of the approved one (radians), for twitching
function Occupant.setTilt(model: Model, tilt: Vector3)
	model:SetAttribute("Tilt", tilt)
	if mode == "mesh" or mode == "imported" then
		placeParts(model)
	end
end

function Occupant.place(model: Model, cf: CFrame)
	if mode == "parts" then
		model:PivotTo(cf * CFrame.new(0, 0.1 * (model:GetScale()), 0))
		return
	end
	local root = model.PrimaryPart
	if root then
		root.CFrame = cf
		placeParts(model)
	end
end

-- the world position of the face (for cameras and lights)
function Occupant.facePosition(model: Model): Vector3
	local head = model:FindFirstChild("Head") :: BasePart?
	if head then
		return head.Position
	end
	return model:GetPivot().Position + Vector3.new(0, 8, 0)
end

-- just the head, for the jumpscare
function Occupant.head(): BasePart?
	if mode == "mesh" or mode == "imported" then
		return clonePart("Head")
	end
	return nil
end

-- the ground under a point (ignores characters and the creature itself)
function Occupant.ground(pos: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local map = Workspace:FindFirstChild("Map")
	params.FilterDescendantsInstances = { map or Workspace.Terrain, Workspace.Terrain }
	local hit = Workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
	return hit and hit.Position or pos
end

return Occupant
