--!nocheck
-- The Occupant: built out of parts so it can be edited in Studio and scaled with Model:ScaleTo.
-- Model space: feet on y = 0, facing -Z. About 10 studs tall, hunched, head hanging lower than
-- its shoulders, arms with one joint too many, a grin that wraps around the side of the head.
local lib = require("./lib")

local Instance = lib.Instance
local CFrame = lib.CFrame
local Vector3 = lib.Vector3
local Color3 = lib.Color3
local Enum = lib.Enum
local V = Vector3.new

local SKIN = Color3.fromRGB(204, 191, 172)
local SKIN_LIGHT = Color3.fromRGB(221, 210, 193)
local SKIN_DARK = Color3.fromRGB(150, 131, 116)
local TOOTH = Color3.fromRGB(232, 225, 201)
local MOUTH = Color3.fromRGB(24, 10, 12)
local EYE = Color3.fromRGB(5, 5, 5)
local GUM = Color3.fromRGB(141, 74, 78)
local TOOTH_LOW = Color3.fromRGB(205, 196, 170)

local M = {}

function M.build()
	lib.reseed(1996)
	local model = Instance.new("Model")
	model.Name = "Occupant"

	local function bodyPart(name, size, cf, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color or SKIN
		p.Material = material or Enum.Material.Marble
		p.Anchored = false
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local function blob(name, size, cf, color, material)
		return lib.ellipsoid(bodyPart(name, size, cf, color, material))
	end

	local function seg(name, a, b, t, color)
		local len = (b - a).Magnitude + t * 0.55
		return blob(name, V(t, t * 0.92, len), lib.look((a + b) / 2, b), color)
	end

	local function weld(p0, p1)
		local w = Instance.new("Weld")
		w.Name = "Weld"
		w.Part0 = p0
		w.Part1 = p1
		w.C0 = p0.CFrame:Inverse() * p1.CFrame
		w.C1 = CFrame.new()
		w.Parent = p1
		return w
	end

	local function motor(name, p0, p1, at)
		local j = CFrame.new(at)
		local m = Instance.new("Motor6D")
		m.Name = name
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = p0.CFrame:Inverse() * j
		m.C1 = p1.CFrame:Inverse() * j
		m.Parent = p0
		return m
	end

	-- skeleton points
	local pelvisC = V(0, 5.2, 0.1)
	local hip = { L = V(-0.72, 5.0, 0.1), R = V(0.72, 5.0, 0.1) }
	local knee = { L = V(-0.92, 2.75, -0.55), R = V(0.98, 2.82, -0.48) }
	local ankle = { L = V(-0.96, 0.55, 0.3), R = V(1.02, 0.55, 0.36) }
	local waistJ = V(0, 5.6, 0.1)
	local spineJ = V(0, 7.0, -0.2)
	local chestC = V(0, 7.9, -0.55)
	local neckBase = V(0, 8.9, -1.4)
	local headC = V(0.15, 7.75, -3.35)
	local headBase = headC + V(-0.1, 0.62, 0.42)
	local sh = { L = V(-1.3, 8.55, -0.95), R = V(1.3, 8.5, -0.95) }
	local e1 = { L = V(-1.66, 6.55, -1.25), R = V(1.72, 6.62, -1.18) }
	local e2 = { L = V(-1.56, 4.45, -1.85), R = V(1.86, 4.6, -1.5) }
	local wr = { L = V(-1.76, 2.4, -1.62), R = V(1.7, 2.52, -2.1) }

	-- root: invisible, anchored, on the ground; everything hangs off it
	local root = bodyPart("Root", V(1, 0.2, 1), CFrame.new(0, 0.1, 0), SKIN, Enum.Material.SmoothPlastic)
	root.Transparency = 1
	root.Anchored = true
	root.CastShadow = false
	model.PrimaryPart = root

	local pelvis = blob("Pelvis", V(1.6, 0.95, 1.0), CFrame.new(pelvisC))
	local abdomen = blob("Abdomen", V(0.98, 1.75, 0.7), CFrame.new(0, 6.35, 0.0) * CFrame.Angles(-0.12, 0, 0))
	local chestCF = CFrame.new(chestC) * CFrame.Angles(-0.45, 0, 0)
	local chest = blob("Chest", V(2.35, 2.1, 1.35), chestCF)
	motor("RootJoint", root, pelvis, pelvisC)
	motor("Waist", pelvis, abdomen, waistJ)
	motor("Spine", abdomen, chest, spineJ)

	-- ribs pushing through the skin
	for _, s in { -1, 1 } do
		for i = 1, 4 do
			local y = 0.62 - i * 0.34
			local a = chestCF:PointToWorldSpace(V(s * 0.1, y, -0.64))
			local b = chestCF:PointToWorldSpace(V(s * 1.04, y - 0.34, -0.22))
			weld(chest, seg("Rib", a, b, 0.11, SKIN_LIGHT))
		end
	end
	-- a too-thin waist with the spine showing on the back
	for i = 0, 6 do
		local t = i / 6
		local p = V(0, 5.9 + t * 3.0, 0.5 - t * 1.15)
		local b = blob("Vertebra", V(0.3, 0.24, 0.26), CFrame.new(p), SKIN_LIGHT)
		weld(i < 3 and abdomen or chest, b)
	end
	-- collarbones
	for _, s in { -1, 1 } do
		weld(chest, seg("Collarbone", neckBase + V(s * 0.2, -0.25, 0.1), sh[s < 0 and "L" or "R"], 0.16, SKIN_LIGHT))
	end

	-- neck and head
	local neck = seg("NeckSeg", neckBase, headBase, 0.42)
	motor("Neck", chest, neck, neckBase)
	for _, s in { -1, 1 } do -- tendons
		weld(neck, seg("Tendon", neckBase + V(s * 0.25, -0.1, 0.05), headBase + V(s * 0.18, -0.15, 0.1), 0.12, SKIN_LIGHT))
	end
	local headCF = CFrame.new(headC) * CFrame.Angles(0.32, 0.08, 0.5)
	local head = blob("Head", V(1.25, 1.66, 1.35), headCF)
	motor("HeadJoint", neck, head, headBase)

	local function onHead(name, size, localCF, color, isBlob, material)
		local p = bodyPart(name, size, headCF * localCF, color, material or Enum.Material.SmoothPlastic)
		if isBlob then
			lib.ellipsoid(p)
		end
		weld(head, p)
		return p
	end

	-- no nose, no ears: pinprick eyes set too high, one a little lower than the other
	onHead("Eye", V(0.1, 0.1, 0.08), CFrame.new(-0.2, 0.56, -0.6), EYE, true)
	onHead("Eye", V(0.085, 0.085, 0.07), CFrame.new(0.19, 0.5, -0.615), EYE, true)

	-- the grin: a human smile, packed flat teeth, pulled ~230 degrees around the head and
	-- curling up towards where the ears should be
	local a, c = 0.625, 0.675 -- head half width / half depth at mouth height
	local steps = 14
	for k = -steps, steps do
		local th = math.rad(k * (116 / steps))
		local st, ct = math.sin(th), math.cos(th)
		local r = 1 / math.sqrt((st * st) / (a * a) + (ct * ct) / (c * c)) - 0.004
		local y = -0.34 + 0.27 * (1 - ct) ^ 1.25
		local out = V(st, 0, -ct)
		local base = V(st * r, y, -ct * r)
		local function face(pos)
			return lib.look(pos, pos + out)
		end
		local w = 0.115
		onHead("Lip", V(w + 0.02, 0.4, 0.05), face(base), MOUTH, false)
		onHead("Gum", V(w + 0.01, 0.06, 0.05), face(base + out * 0.012 + V(0, 0.165, 0)), GUM, false)
		local fade = math.abs(k) / steps
		local uh = 0.2 - 0.07 * fade
		onHead("Tooth", V(w * 0.9, uh, 0.05), face(base + out * 0.024 + V(0, 0.14 - uh / 2, 0)), TOOTH, false)
		local lh = 0.13 - 0.05 * fade
		onHead("Tooth", V(w * 0.85, lh, 0.05), face(base + out * 0.022 + V(0, -0.16 + lh / 2, 0)), TOOTH_LOW, false)
	end

	-- arms: shoulder, two elbows, wrist
	local thick = { 0.44, 0.37, 0.32 }
	for _, side in { "L", "R" } do
		local s = side == "L" and -1 or 1
		local knob = blob("ShoulderKnob", V(0.66, 0.6, 0.66), CFrame.new(sh[side]), SKIN_LIGHT)
		weld(chest, knob)
		local up = seg("UpperArm" .. side, sh[side], e1[side], thick[1])
		local mid = seg("MidArm" .. side, e1[side], e2[side], thick[2])
		local fore = seg("Forearm" .. side, e2[side], wr[side], thick[3])
		motor("Shoulder" .. side, chest, up, sh[side])
		motor("Elbow1" .. side, up, mid, e1[side])
		motor("Elbow2" .. side, mid, fore, e2[side])
		weld(mid, blob("Joint", V(0.52, 0.5, 0.52), CFrame.new(e1[side]), SKIN_DARK))
		weld(fore, blob("Joint", V(0.45, 0.44, 0.45), CFrame.new(e2[side]), SKIN_DARK))

		-- hand: narrow palm, five long fingers that nearly touch the floor
		local palmC = wr[side] + V(0, -0.42, 0)
		local hand = blob("Hand" .. side, V(0.5, 0.78, 0.22), CFrame.new(palmC) * CFrame.Angles(0, s * 0.25, 0))
		motor("Wrist" .. side, fore, hand, wr[side])
		for f = 1, 4 do
			local x = (f - 2.5) * 0.13
			local p0 = palmC + V(x, -0.36, 0)
			local spread = (f - 2.5) * 0.12 * s
			local dir1 = V(spread, -1, -0.12).Unit
			local dir2 = V(spread * 0.6, -1, -0.38).Unit
			local dir3 = V(spread * 0.3, -0.85, -0.6).Unit
			local len = (f == 2 or f == 3) and 1 or 0.82
			local p1 = p0 + dir1 * 0.68 * len
			local p2 = p1 + dir2 * 0.58 * len
			local p3 = p2 + dir3 * 0.46 * len
			weld(hand, seg("Finger", p0, p1, 0.095))
			weld(hand, seg("Finger", p1, p2, 0.085))
			weld(hand, seg("Finger", p2, p3, 0.07, SKIN_LIGHT))
		end
		local t0 = palmC + V(-s * 0.24, -0.05, -0.05)
		local t1 = t0 + V(-s * 0.25, -0.45, -0.2)
		local t2 = t1 + V(-s * 0.05, -0.4, -0.25)
		weld(hand, seg("Thumb", t0, t1, 0.1))
		weld(hand, seg("Thumb", t1, t2, 0.08))
	end

	-- legs: bent, knees forward, long feet
	for _, side in { "L", "R" } do
		local s = side == "L" and -1 or 1
		local thigh = seg("Thigh" .. side, hip[side], knee[side], 0.56)
		local shin = seg("Shin" .. side, knee[side], ankle[side], 0.42)
		motor("Hip" .. side, pelvis, thigh, hip[side])
		motor("Knee" .. side, thigh, shin, knee[side])
		weld(shin, blob("Joint", V(0.58, 0.55, 0.6), CFrame.new(knee[side]), SKIN_DARK))
		local footC = ankle[side] + V(s * 0.04, -0.28, -0.5)
		local foot = blob("Foot" .. side, V(0.48, 0.3, 1.45), CFrame.new(footC) * CFrame.Angles(0.12, 0, 0))
		motor("Ankle" .. side, shin, foot, ankle[side])
		for t = 1, 4 do
			local x = (t - 2.5) * 0.11
			local p0 = footC + V(x, -0.02, -0.66)
			local p1 = p0 + V(x * 0.3, -0.12, -0.42)
			weld(foot, seg("Toe", p0, p1, 0.09, SKIN_LIGHT))
		end
	end

	model:SetAttribute("Kind", "Occupant")
	model:SetAttribute("Height", 10)
	return model
end

return M
