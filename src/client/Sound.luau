-- Plays pieces of the one uploaded sound file (see Config.SOUND_ID and SoundMap).
-- Sounds in the world go through the "World" group and are muffled by the walls between them
-- and your ears; your own body (breath, steps, clothes) goes through the "Body" group.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SoundMap = require(ReplicatedStorage.Shared.SoundMap)

local Sound = {}

local ID = "rbxassetid://" .. tostring(Config.SOUND_ID)
local enabled = Config.SOUND_ID ~= 0
-- built into every Roblox client, used for footsteps when no sound file has been uploaded yet
local FALLBACK_STEP = "rbxasset://sounds/action_footsteps_plastic.mp3"

local function group(name: string): (SoundGroup, EqualizerSoundEffect)
	local g = SoundService:FindFirstChild(name)
	if not g or not g:IsA("SoundGroup") then
		g = Instance.new("SoundGroup")
		g.Name = name
		g.Volume = 1
		g.Parent = SoundService
	end
	local eq = g:FindFirstChildOfClass("EqualizerSoundEffect")
	if not eq then
		eq = Instance.new("EqualizerSoundEffect")
		eq.LowGain = 0
		eq.MidGain = 0
		eq.HighGain = 0
		eq.Parent = g
	end
	return g :: SoundGroup, eq :: EqualizerSoundEffect
end

local worldGroup, worldEq = group("World")
local bodyGroup = group("Body")

local function make(name: string): Sound?
	local clip = SoundMap[name]
	if not clip then
		return nil
	end
	if not enabled then
		if string.sub(name, 1, 5) == "step_" then
			local s = Instance.new("Sound")
			s.SoundId = FALLBACK_STEP
			s.PlaybackRegionsEnabled = true
			s.PlaybackRegion = NumberRange.new(0, 0.35)
			return s
		end
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = ID
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(clip.start, clip.start + clip.length)
	if clip.loop then
		s.LoopRegion = NumberRange.new(clip.start, clip.start + clip.length)
		s.Looped = true
	end
	return s
end

-- ------------------------------------------------------------------ walls between you and a sound

local world: Instance? = nil
type Heard = { s: Sound, eq: EqualizerSoundEffect, base: number, occ: number, skip: Instance? }
local heard: { Heard } = {}
local nextCheck = 0

-- how many walls (a window counts less) lie between the ears and `to`
local function walls(to: Vector3, skip: Instance?): number
	if not world then
		return 0
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { world }
	local from = Workspace.CurrentCamera.CFrame.Position
	local full = to - from
	local len = full.Magnitude - 1 -- whatever makes the sound is not in its own way
	if len < 1 then
		return 0
	end
	local dir = full.Unit
	local origin = from
	local left = len
	local n = 0
	for _ = 1, 4 do
		local hit = Workspace:Raycast(origin, dir * left, params)
		if not hit then
			break
		end
		local inst = hit.Instance
		if not (skip and (inst == skip or inst:IsDescendantOf(skip))) then
			n += inst:GetAttribute("Window") and 0.4 or 1
		end
		local moved = (hit.Position - origin).Magnitude + 0.05
		origin = hit.Position + dir * 0.05
		left -= moved
		if left <= 0.1 then
			break
		end
	end
	return n
end

local function shade(h: Heard)
	local o = math.min(h.occ, 3)
	h.eq.HighGain = -o * 13
	h.eq.MidGain = -o * 5
	h.eq.LowGain = -o * 1.5
	h.s.Volume = h.base * (1 - math.min(o, 2.5) * 0.17)
end

local function source(s: Sound): Vector3?
	local p = s.Parent
	if p and p:IsA("Attachment") then
		return p.WorldPosition
	elseif p and p:IsA("BasePart") then
		return p.Position
	end
	return nil
end

local function listen(s: Sound, base: number, skip: Instance?)
	local eq = Instance.new("EqualizerSoundEffect")
	eq.Parent = s
	local pos = source(s)
	local h: Heard = { s = s, eq = eq, base = base, occ = pos and walls(pos, skip) or 0, skip = skip }
	shade(h)
	table.insert(heard, h)
end

local function update()
	local now = os.clock()
	if now < nextCheck then
		return
	end
	nextCheck = now + 0.12
	for i = #heard, 1, -1 do
		local h = heard[i]
		if not h.s.Parent or (not h.s.IsPlaying and not h.s.Looped) then
			table.remove(heard, i)
			continue
		end
		local pos = source(h.s)
		if pos then
			h.occ += (walls(pos, h.skip) - h.occ) * 0.5
			shade(h)
		end
	end
end

-- ------------------------------------------------------------------ playing

local function place(s: Sound, where: any?): Instance?
	local holder: Instance? = nil
	if typeof(where) == "Instance" and (where:IsA("BasePart") or where:IsA("Attachment")) then
		s.Parent = where
	elseif typeof(where) == "Vector3" then
		local a = Instance.new("Attachment")
		a.Name = "SfxAt"
		a.Position = where
		a.Parent = Workspace.Terrain
		holder = a
		s.Parent = a
	else
		s.Parent = SoundService
	end
	if s.Parent ~= SoundService then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = 8
		s.RollOffMaxDistance = 140
	end
	return holder
end

-- where: a BasePart / Attachment (3D), a Vector3 (3D) or nil (everywhere)
function Sound.play(name: string, where: any?, volume: number?, pitch: number?): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Volume = volume or 1
	s.PlaybackSpeed = pitch or 1
	s.SoundGroup = worldGroup
	local holder = place(s, where)
	if s.Parent ~= SoundService then
		local skip = typeof(where) == "Instance" and (where :: Instance) or nil
		if skip and skip:IsA("Attachment") then
			skip = skip.Parent
		end
		local model = skip and skip:FindFirstAncestorWhichIsA("Model")
		listen(s, s.Volume, (model and model ~= world and model ~= Workspace) and model or skip)
	end
	s:Play()
	if not s.Looped then
		local clip = SoundMap[name]
		local life = (clip and clip.length or 2) / s.PlaybackSpeed + 0.5
		Debris:AddItem(holder or s, life)
	end
	return s
end

-- your own body: breath, steps, clothes (not muffled with the world)
function Sound.own(name: string, volume: number?, pitch: number?): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Volume = volume or 1
	s.PlaybackSpeed = pitch or 1
	s.SoundGroup = bodyGroup
	s.Parent = SoundService
	s:Play()
	if not s.Looped then
		local clip = SoundMap[name]
		Debris:AddItem(s, (clip and clip.length or 2) / s.PlaybackSpeed + 0.5)
	end
	return s
end

-- a looping sound everywhere (ambience); returns it so it can be faded
function Sound.loop(name: string, volume: number, own: boolean?): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Looped = true
	s.Volume = volume
	s.SoundGroup = own and bodyGroup or worldGroup
	s.Parent = SoundService
	s:Play()
	return s
end

-- a looping sound that sits somewhere (the fridge); muffled by walls like the rest
function Sound.loopAt(name: string, where: BasePart, volume: number): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Looped = true
	s.Volume = volume
	s.SoundGroup = worldGroup
	place(s, where)
	s.RollOffMinDistance = 4
	s.RollOffMaxDistance = 40
	listen(s, volume, where)
	s:Play()
	return s
end

-- changes the volume of a sound made by loopAt (keeps the wall muffling)
function Sound.setBase(s: Sound, volume: number)
	for _, h in heard do
		if h.s == s then
			h.base = volume
			shade(h)
			return
		end
	end
	s.Volume = volume
end

-- the whole world goes dull (fear, being carried): 0 = clear, 1 = very muffled
function Sound.muffle(amount: number)
	local a = math.clamp(amount, 0, 1)
	worldEq.HighGain = -a * 16
	worldEq.MidGain = -a * 5
end

-- the map whose walls muffle sounds
function Sound.setWorld(map: Instance)
	if world then
		world = map
		return
	end
	world = map
	RunService.Heartbeat:Connect(update)
end

function Sound.enabled(): boolean
	return enabled
end

return Sound
