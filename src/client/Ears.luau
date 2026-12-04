-- What you hear between the scares. Every room has its own echo (the bathroom rings, the
-- hallway is long, outside is open), the house settles and ticks at night, the fridge hums
-- until the power goes, the wind pushes on the windows. And your own body: you breathe slowly
-- when you are calm and pant when you are scared, your heart comes up when it gets bad, and
-- when it gets very bad the world goes dull around you.
--
-- Fear only listens to things you can know: being outside, looking at the giant, being
-- carried, the dark, how late it is, and the scares you just saw. It never reacts to a copy
-- you have not found out yet.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Sound = require(script.Parent.Sound)
local Effects = require(script.Parent.Effects)

local Ears = {}

local player = Players.LocalPlayer
local state: Folder
local map: Model
local rng = Random.new()

local fear = 0
local spikeAmt = 0
local bulbs: { { part: BasePart, room: string } } = {}
local windows: { BasePart } = {}
local fridgePart: BasePart? = nil
local fridgeSound: Sound? = nil
local fridgeLevel = 0
local loops: { [string]: Sound } = {}
local nextSettle = 0
local nextGust = 0
local reverb: Enum.ReverbType? = nil

local ROOM_REVERB: { [string]: Enum.ReverbType } = {
	Living = Enum.ReverbType.LivingRoom,
	BedroomA = Enum.ReverbType.LivingRoom,
	BedroomB = Enum.ReverbType.LivingRoom,
	Kitchen = Enum.ReverbType.Room,
	Hall = Enum.ReverbType.Hallway,
	Corridor = Enum.ReverbType.Hallway,
	Bathroom = Enum.ReverbType.Bathroom,
	Garage = Enum.ReverbType.StoneRoom,
}
local OUTSIDE_REVERB = Enum.ReverbType.Forest

local function alive(): boolean
	local l = player:GetAttribute("Life")
	return l == "Inside" or l == "Outside"
end

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- ------------------------------------------------------------------ the rooms' echo

local function mapParams(): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { map }
	return p
end

-- the room you are in: the nearest ceiling lamp you can see (or just the nearest)
local function roomAt(pos: Vector3): string?
	local params = mapParams()
	local best, bestD = nil, math.huge
	local seen, seenD = nil, math.huge
	for _, b in bulbs do
		local target = b.part.Position - Vector3.new(0, 1.5, 0)
		local d = (target - pos).Magnitude
		if d < bestD then
			best, bestD = b.room, d
		end
		if d < seenD and d < 40 then
			local hit = Workspace:Raycast(pos, target - pos, params)
			if not hit then
				seen, seenD = b.room, d
			end
		end
	end
	return seen or best
end

local function echo()
	local cam = Workspace.CurrentCamera.CFrame.Position
	local want = OUTSIDE_REVERB
	if Effects.isInside(cam) then
		local room = roomAt(cam)
		want = (room and ROOM_REVERB[room]) or Enum.ReverbType.Room
	end
	if want ~= reverb then
		reverb = want
		SoundService.AmbientReverb = want
	end
end

-- ------------------------------------------------------------------ the house at night

local function insideSpot(around: Vector3): Vector3
	local lo, hi = Config.INSIDE_MIN, Config.INSIDE_MAX
	local a = rng:NextNumber(0, math.pi * 2)
	local r = rng:NextNumber(8, 26)
	local p = around + Vector3.new(math.cos(a) * r, rng:NextNumber(-1, 6), math.sin(a) * r)
	return Vector3.new(
		math.clamp(p.X, lo.X + 1, hi.X - 1),
		math.clamp(p.Y, lo.Y + 4, hi.Y - 2),
		math.clamp(p.Z, lo.Z + 1, hi.Z - 1)
	)
end

local function houseNoises()
	local now = os.clock()
	local night = state:GetAttribute("Phase") == "Night"
	local cam = Workspace.CurrentCamera.CFrame.Position
	local inHouse = Effects.isInside(cam)
	if night and now > nextSettle then
		nextSettle = now + rng:NextNumber(9, 24)
		if inHouse then
			local k = rng:NextInteger(0, 2)
			Sound.play("settle_" .. k, insideSpot(cam), rng:NextNumber(0.55, 0.9), rng:NextNumber(0.88, 1.1))
		end
	end
	if now > nextGust then
		nextGust = now + rng:NextNumber(10, 26)
		if inHouse then
			-- the wind leans on a window somewhere
			local near = {}
			for _, w in windows do
				if (w.Position - cam).Magnitude < 45 then
					table.insert(near, w)
				end
			end
			if #near > 0 then
				local w = near[rng:NextInteger(1, #near)]
				Sound.play("wind_gust", w.Position, rng:NextNumber(0.5, 0.8), rng:NextNumber(0.85, 1.1))
			end
		else
			local a = rng:NextNumber(0, math.pi * 2)
			local at = cam + Vector3.new(math.cos(a) * 22, 4, math.sin(a) * 22)
			Sound.play("wind_gust", at, rng:NextNumber(0.6, 0.9), rng:NextNumber(0.85, 1.1))
		end
	end
	-- the fridge hums while there is power
	if fridgePart and not fridgeSound then
		fridgeSound = Sound.loopAt("fridge", fridgePart, 0)
	end
	if fridgeSound then
		local want = state:GetAttribute("Power") ~= false and 0.55 or 0
		fridgeLevel += (want - fridgeLevel) * (want > fridgeLevel and 0.08 or 0.35)
		Sound.setBase(fridgeSound, fridgeLevel)
	end
end

-- ------------------------------------------------------------------ your own body

local function loop(name: string, target: number, rate: number, pitch: number?)
	local s = loops[name]
	if not s then
		local made = Sound.loop(name, 0, true)
		if not made then
			return
		end
		loops[name] = made
		s = made
	end
	s.Volume += (target - s.Volume) * math.clamp(rate, 0, 1)
	if pitch then
		s.PlaybackSpeed += (pitch - s.PlaybackSpeed) * math.clamp(rate, 0, 1)
	end
end

local function body(dt: number)
	local life = player:GetAttribute("Life")
	local carried = player:GetAttribute("Carried") == true
	local f = 0
	if alive() then
		if life == "Outside" then
			f += 0.3
		end
		if Effects.lookingAtGiant() then
			f += 0.6
		end
		if carried then
			f += 0.7
		end
		if state:GetAttribute("Power") == false then
			f += 0.2
		end
		if state:GetAttribute("Phase") == "Night" then
			local start = state:GetAttribute("NightStart") or 0
			local len = state:GetAttribute("NightLength") or Config.NIGHT_LENGTH
			f += 0.15 * math.clamp((Workspace:GetServerTimeNow() - start) / len, 0, 1)
		end
		f += spikeAmt
	end
	f = math.clamp(f, 0, 1)
	-- it comes fast and goes slowly
	fear += (f - fear) * (1 - math.exp(-dt * (f > fear and 2.5 or 0.45)))
	spikeAmt = math.max(0, spikeAmt - dt * 0.12)

	local on = alive() and 1 or 0
	local rate = dt * 1.5
	loop("breath_calm", on * 0.16 * (1 - smooth(0.3, 0.7, fear)), rate)
	loop("breath_fast", on * 0.5 * smooth(0.3, 0.85, fear), rate, 0.95 + fear * 0.15)
	loop("heartbeat", on * 0.9 * smooth(0.25, 0.95, fear), rate, 0.85 + fear * 0.45)
	Sound.muffle((carried and 0.3 or 0) + math.max(0, fear - 0.6) * 1.4)
end

-- ------------------------------------------------------------------ API

-- something frightening just happened (0..1)
function Ears.spike(amount: number)
	spikeAmt = math.max(spikeAmt, math.clamp(amount, 0, 0.9))
end

-- how scared you are right now (0..1)
function Ears.fear(): number
	return fear
end

function Ears.init(st: Folder, m: Model)
	state = st
	map = m
	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") then
			local room = d:GetAttribute("Room")
			if type(room) == "string" and d:GetAttribute("HouseLight") then
				table.insert(bulbs, { part = d, room = room })
			end
			if d:GetAttribute("Window") then
				table.insert(windows, d)
			end
			if d.Name == "Fridge" then
				fridgePart = d
			end
		end
	end
	nextSettle = os.clock() + rng:NextNumber(6, 14)
	nextGust = os.clock() + rng:NextNumber(8, 16)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		body(dt)
		acc += dt
		if acc >= 0.25 then
			acc = 0
			echo()
			houseNoises()
		end
	end)
end

return Ears
