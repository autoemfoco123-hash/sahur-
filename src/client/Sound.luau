-- Plays pieces of the one uploaded sound file (see Config.SOUND_ID and SoundMap).
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SoundMap = require(ReplicatedStorage.Shared.SoundMap)

local Sound = {}

local ID = "rbxassetid://" .. tostring(Config.SOUND_ID)
local enabled = Config.SOUND_ID ~= 0
-- built into every Roblox client, used for footsteps when no sound file has been uploaded yet
local FALLBACK_STEP = "rbxasset://sounds/action_footsteps_plastic.mp3"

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

-- where: a BasePart / Attachment (3D), a Vector3 (3D) or nil (everywhere)
function Sound.play(name: string, where: any?, volume: number?, pitch: number?): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Volume = volume or 1
	s.PlaybackSpeed = pitch or 1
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
	s:Play()
	if not s.Looped then
		local clip = SoundMap[name]
		local life = (clip and clip.length or 2) / s.PlaybackSpeed + 0.5
		Debris:AddItem(holder or s, life)
	end
	return s
end

-- a looping sound everywhere (ambience); returns it so it can be faded
function Sound.loop(name: string, volume: number): Sound?
	local s = make(name)
	if not s then
		return nil
	end
	s.Looped = true
	s.Volume = volume
	s.Parent = SoundService
	s:Play()
	return s
end

function Sound.enabled(): boolean
	return enabled
end

return Sound
