-- The house itself: the front door, the power, the TV antenna, the windows and what the TV says.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)

local House = {}

local map: Model
local door: Model
local hinge: BasePart
local moving: { [BasePart]: CFrame } = {}
local doorOpen = false
local doorBusy = false
local bulbs: { BasePart } = {}
local bulbLook: { [BasePart]: { any } } = {}
local windows: { BasePart } = {}
local antennaHead: Model
local antennaCF: CFrame
local tvGlow: SurfaceLight?
local breakerPrompt: ProximityPrompt
local antennaPrompt: ProximityPrompt
local lastBroadcast: { any }? = nil

House.onDoorOpened = Instance.new("BindableEvent")
House.onKnockPrompt = nil :: ((Player) -> ())?
House.onThrowPrompt = nil :: ((Player) -> ())?

local function prompt(parent: Instance, name: string, actionKey: string, objectKey: string, hold: number, offset: Vector3?): ProximityPrompt
	local att = Instance.new("Attachment")
	att.Name = name .. "At"
	att.Position = offset or Vector3.zero
	att.Parent = parent
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = actionKey
	p.ObjectText = objectKey
	p.HoldDuration = hold
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Enum.KeyCode.E
	p:SetAttribute("LabelKey", actionKey)
	p:SetAttribute("ObjectKey", objectKey)
	p.Parent = att
	return p
end

local function swing(target: number, duration: number)
	local start = os.clock()
	local from = door:GetAttribute("Angle") or 0
	while true do
		local t = math.clamp((os.clock() - start) / duration, 0, 1)
		local e = 1 - (1 - t) ^ 3
		local a = from + (target - from) * e
		local hcf = hinge.CFrame * CFrame.Angles(0, a, 0)
		for p, off in moving do
			p.CFrame = hcf * off
		end
		door:SetAttribute("Angle", a)
		if t >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end

function House.isDoorOpen(): boolean
	return doorOpen
end

-- opens the door, keeps it open for `hold` seconds, then slams it
function House.openDoor(hold: number?): boolean
	if doorBusy then
		return false
	end
	doorBusy = true
	doorOpen = true
	State.sfx("door_open", hinge)
	task.spawn(function()
		swing(math.rad(100), 0.7)
		House.onDoorOpened:Fire()
		task.wait(hold or Config.DOOR_OPEN_TIME)
		swing(0, 0.25)
		doorOpen = false
		State.sfx("door_slam", hinge)
		doorBusy = false
	end)
	return true
end

-- ------------------------------------------------------------------ power

function House.setPower(on: boolean)
	if State.get("Power") == on then
		return
	end
	State.set("Power", on)
	for _, b in bulbs do
		local l = b:FindFirstChildOfClass("PointLight")
		if l then
			l.Enabled = on
		end
		local look = bulbLook[b]
		if on then
			b.Color = look[1]
			b.Material = look[2]
		else
			b.Color = Color3.fromRGB(40, 36, 30)
			b.Material = Enum.Material.SmoothPlastic
		end
	end
	if tvGlow then
		tvGlow.Enabled = on
	end
	local led = map:FindFirstChild("Breaker") and map.Breaker:FindFirstChild("Led") :: BasePart?
	if led then
		led.Color = on and Color3.fromRGB(40, 255, 60) or Color3.fromRGB(255, 30, 30)
	end
	breakerPrompt.Enabled = not on
	if on then
		State.sfx("power_up", map.Breaker.Box)
		State.notice(nil, "h_power_on")
		House.rebroadcast()
	else
		State.sfx("power_down", nil, 0.9)
		State.notice(nil, "h_power_out")
	end
end

-- ------------------------------------------------------------------ antenna

function House.setAntenna(ok: boolean)
	if State.get("Antenna") == ok then
		return
	end
	State.set("Antenna", ok)
	antennaHead:PivotTo(ok and antennaCF or antennaCF * CFrame.Angles(0.95, 0.6, 0.3))
	antennaPrompt.Enabled = not ok
	if ok then
		State.notice(nil, "h_antenna_ok")
		House.rebroadcast()
	else
		State.sfx("thud", antennaHead:GetPivot().Position)
		State.notice(State.humans("Inside"), "h_antenna")
	end
end

-- ------------------------------------------------------------------ windows

function House.breakWindow(): CFrame?
	local intact = {}
	for _, w in windows do
		if w.Transparency < 1 then
			table.insert(intact, w)
		end
	end
	if #intact == 0 then
		intact = windows
	end
	local w = intact[math.random(1, #intact)]
	w.Transparency = 1
	State.sfx("glass", w.Position, 1)
	State.notice(State.humans("Inside"), "h_window")
	local centre = Vector3.new(-11, w.Position.Y, -6)
	local inward = (centre - w.Position) * Vector3.new(1, 0, 1)
	-- the wall is axis aligned: step in along the dominant axis
	if math.abs(inward.X) > math.abs(inward.Z) and math.abs(w.Size.X) < math.abs(w.Size.Z) then
		inward = Vector3.new(math.sign(inward.X), 0, 0)
	else
		inward = Vector3.new(0, 0, math.sign(inward.Z))
	end
	local p = w.Position + inward * 4.5
	return CFrame.lookAt(Vector3.new(p.X, 4.2, p.Z), Vector3.new(p.X, 4.2, p.Z) + inward)
end

function House.resetWindows()
	for _, w in windows do
		w.Transparency = 0.55
	end
end

-- ------------------------------------------------------------------ TV

-- lines: { {key, args...}, ... } shown one after another on the TV and as captions
function House.broadcast(lines: { any }, keep: boolean?)
	if keep ~= false then
		lastBroadcast = lines
	end
	if State.get("Power") and State.get("Antenna") then
		State.sfx("tv_tone", map.TV.Screen, 0.8)
		Net.get("Broadcast"):FireAllClients(lines)
	end
end

function House.rebroadcast()
	if lastBroadcast and State.get("Phase") == "Night" then
		House.broadcast(lastBroadcast)
	end
end

function House.broadcastCount()
	House.broadcast({ { "tv_count_now", State.countInside() } })
end

function House.reset()
	House.setPower(true)
	House.setAntenna(true)
	House.resetWindows()
	lastBroadcast = nil
end

function House.init(m: Model)
	map = m
	door = map:WaitForChild("FrontDoor") :: Model
	hinge = door:WaitForChild("Hinge") :: BasePart
	for _, n in { "Panel", "Inset", "Peep", "Knob" } do
		for _, c in door:GetChildren() do
			if c.Name == n and c:IsA("BasePart") then
				moving[c] = hinge.CFrame:ToObjectSpace(c.CFrame)
			end
		end
	end
	door:SetAttribute("Angle", 0)

	for _, d in map:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("HouseLight") then
			table.insert(bulbs, d)
			bulbLook[d] = { d.Color, d.Material }
		elseif d:IsA("BasePart") and d:GetAttribute("Window") then
			table.insert(windows, d)
		end
	end
	tvGlow = map.TV.Screen:FindFirstChild("Glow") :: SurfaceLight?
	antennaHead = map.Antenna:WaitForChild("Head") :: Model
	antennaCF = antennaHead:GetPivot()

	local inside = door:WaitForChild("InsideSpot") :: BasePart
	local outside = door:WaitForChild("OutsideSpot") :: BasePart
	-- InsideSpot is turned to face into the house, so its -Z points back at the door
	local open = prompt(inside, "OpenPrompt", "p_open", "p_door", 0.25, Vector3.new(1.2, 2.2, -2.6))
	local throw = prompt(inside, "ThrowPrompt", "p_throw", "p_door", 0.4, Vector3.new(-1.2, 2.2, -2.6))
	local knock = prompt(outside, "KnockPrompt", "p_knock", "p_door", 0, Vector3.new(0, 2.2, -2.6))
	throw.Enabled = true

	open.Triggered:Connect(function(player)
		if State.life(player) ~= "Inside" then
			return
		end
		local r = State.root(player)
		if not r or not State.isInside(r.Position) then
			return
		end
		if player:GetAttribute("Carrying") then
			return
		end
		House.openDoor()
	end)
	local lastKnock = 0
	knock.Triggered:Connect(function(player)
		if State.life(player) ~= "Outside" or os.clock() - lastKnock < 2.5 then
			return
		end
		lastKnock = os.clock()
		State.sfx("knock", hinge, 1)
		State.notice(State.humans("Inside"), "h_knock")
		-- nobody inside to open it (alone, or everyone is out): it gives way
		if #State.humans("Inside") == 0 then
			task.delay(0.8, function()
				if #State.humans("Inside") == 0 then
					House.openDoor()
				end
			end)
		end
		if House.onKnockPrompt then
			House.onKnockPrompt(player)
		end
	end)
	throw.Triggered:Connect(function(player)
		if House.onThrowPrompt then
			House.onThrowPrompt(player)
		end
	end)

	breakerPrompt = prompt(map.Breaker.Box, "BreakerPrompt", "p_breaker", "p_breaker_obj", 2.5, Vector3.new(0, 0, 0.6))
	breakerPrompt.Enabled = false
	breakerPrompt.Triggered:Connect(function(player)
		if State.life(player) == "Inside" then
			House.setPower(true)
		end
	end)
	antennaPrompt = prompt(map.Antenna.Base, "AntennaPrompt", "p_antenna", "p_antenna_obj", 3, Vector3.new(0, 2.5, 0))
	antennaPrompt.Enabled = false
	antennaPrompt.Triggered:Connect(function(player)
		local l = State.life(player)
		if l == "Inside" or l == "Outside" then
			House.setAntenna(true)
		end
	end)
end

return House
