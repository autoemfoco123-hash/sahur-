-- Outside, it runs. When someone is out of the house at night it shows up in the dark behind
-- them (farther from the house than they are), stands still for a moment, screams and sprints
-- at whoever outside is nearest. Inside the house you are safe: it stops at the front door,
-- beats on it and goes. If it reaches you, it takes you.
--
-- The server only moves an invisible part ("SkinHunter" in Workspace, feet on the ground,
-- looking where it runs) and says what it is doing in its "Mode" attribute:
-- "warn" (standing, about to run), "run", "door" (beating on the door), "feed" (it got someone).
-- Every client draws the creature on that part (see client/Scares).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)

local Hunter = {}
Hunter.onTake = nil :: ((Player) -> ())?

local map: Model
local part: Part? = nil
local mode = "idle"
local speed = 0
local modeSince = 0
local restUntil = 0
local beat: RBXScriptConnection? = nil
local groundParams = RaycastParams.new()

-- the house (where it never goes) and the yard's fences (where it never leaves)
local HOUSE_LO = Config.INSIDE_MIN - Vector3.new(2.5, 0, 2.5)
local HOUSE_HI = Config.INSIDE_MAX + Vector3.new(2.5, 0, 2.5)
local YARD_LO = Vector3.new(-66, 0, -38)
local YARD_HI = Vector3.new(46, 0, 362)

local function night(): number
	return math.clamp(State.night, 1, 5)
end

local function per(list: { number }): number
	return list[math.clamp(night(), 1, #list)]
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function groundAt(pos: Vector3): Vector3
	local hit = Workspace:Raycast(Vector3.new(pos.X, 30, pos.Z), Vector3.new(0, -60, 0), groundParams)
	return Vector3.new(pos.X, hit and hit.Position.Y or 0, pos.Z)
end

local function inHouse(p: Vector3): boolean
	return p.X > HOUSE_LO.X and p.X < HOUSE_HI.X and p.Z > HOUSE_LO.Z and p.Z < HOUSE_HI.Z
end

-- never inside the house: pushed out through the nearest wall (so it slides around corners)
local function keepOut(p: Vector3): Vector3
	local x = math.clamp(p.X, YARD_LO.X, YARD_HI.X)
	local z = math.clamp(p.Z, YARD_LO.Z, YARD_HI.Z)
	if inHouse(Vector3.new(x, 0, z)) then
		local dl, dr = x - HOUSE_LO.X, HOUSE_HI.X - x
		local db, df = z - HOUSE_LO.Z, HOUSE_HI.Z - z
		local m = math.min(dl, dr, db, df)
		if m == dl then
			x = HOUSE_LO.X
		elseif m == dr then
			x = HOUSE_HI.X
		elseif m == db then
			z = HOUSE_LO.Z
		else
			z = HOUSE_HI.Z
		end
	end
	return Vector3.new(x, p.Y, z)
end

local function setMode(m: string)
	mode = m
	modeSince = os.clock()
	if part then
		part:SetAttribute("Mode", m)
	end
end

local function nearestOutside(from: Vector3): (Player?, BasePart?)
	local best, bestRoot, bestD = nil, nil, math.huge
	for _, p in State.humans("Outside") do
		local r = State.root(p)
		if r then
			local d = (flat(r.Position) - flat(from)).Magnitude
			if d < bestD then
				best, bestRoot, bestD = p, r, d
			end
		end
	end
	return best, bestRoot
end

local function doorPos(): Vector3
	return State.outsideSpot().Position
end

local function face(pos: Vector3, toward: Vector3)
	local p = part :: Part
	local dir = flat(toward - pos)
	if dir.Magnitude < 0.05 then
		p.CFrame = CFrame.new(pos) * p.CFrame.Rotation
	else
		p.CFrame = CFrame.lookAt(pos, pos + dir.Unit)
	end
end

local function stop()
	if beat then
		beat:Disconnect()
		beat = nil
	end
	if part then
		part:Destroy()
		part = nil
	end
	mode = "idle"
end

-- appears in the dark behind `r` (on the far side from the front door)
local function appear(r: BasePart)
	local door = doorPos()
	local away = flat(r.Position - door)
	if away.Magnitude < 4 then
		away = Vector3.new(0, 0, 1)
	end
	local spot = keepOut(r.Position + away.Unit * Config.HUNTER_DISTANCE)
	-- squeezed against the fence: come from along the street instead
	if (flat(spot) - flat(r.Position)).Magnitude < Config.HUNTER_DISTANCE * 0.6 then
		spot = keepOut(r.Position + Vector3.new(0, 0, Config.HUNTER_DISTANCE))
	end
	local p = Instance.new("Part")
	p.Name = "SkinHunter"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(2, 2, 2)
	p:SetAttribute("Size", Config.HUNTER_SIZE)
	part = p
	face(groundAt(spot), r.Position)
	p.Parent = Workspace
	setMode("warn")
	speed = 0
	State.sfx("reveal", p.Position + Vector3.new(0, 6, 0), 1, 0.8)
end

local function step(dt: number)
	local p = part
	if not p then
		return
	end
	local now = os.clock()
	local pos = p.Position
	local victim, r = nearestOutside(pos)

	if mode == "warn" then
		if r then
			face(pos, r.Position)
		end
		if now - modeSince > per(Config.HUNTER_WARN) then
			setMode("run")
			State.sfx("scream", pos + Vector3.new(0, 6, 0), 1, 0.75)
		end
		return
	elseif mode == "feed" then
		if now - modeSince > 2.2 then
			if victim then
				setMode("warn")
				modeSince = now - per(Config.HUNTER_WARN) * 0.5 -- a shorter pause for the next one
			else
				stop()
				restUntil = now + 4
			end
		end
		return
	elseif mode == "door" then
		if victim then
			setMode("run")
		elseif now - modeSince > 3 then
			stop()
			restUntil = now + 5
		end
		return
	end

	-- running: at whoever is outside, or to the front door if everyone got in
	local goal = r and r.Position or doorPos()
	local top = per(Config.HUNTER_SPEED)
	speed = math.min(top, speed + top * dt / 1.2)
	local to = flat(goal - pos)
	local dist = to.Magnitude
	if r and dist < Config.HUNTER_CATCH and math.abs(r.Position.Y - pos.Y) < 8 then
		setMode("feed")
		if Hunter.onTake and victim then
			Hunter.onTake(victim)
		end
		return
	end
	if not r and dist < 2 then
		setMode("door")
		State.sfx("door_slam", State.door():FindFirstChild("Hinge"), 1)
		State.sfx("scream", pos + Vector3.new(0, 6, 0), 0.9, 0.7)
		return
	end
	local stepLen = math.min(dist, speed * dt)
	local nextPos = keepOut(pos + (dist > 0 and to.Unit or Vector3.zero) * stepLen)
	face(groundAt(nextPos), goal)
end

-- called by the round a few times a second: starts the chase when someone is outside
function Hunter.update()
	if State.get("Phase") ~= "Night" then
		if part then
			stop()
		end
		return
	end
	if part or os.clock() < restUntil then
		return
	end
	local victim, r = nearestOutside(doorPos())
	if victim and r then
		appear(r)
		beat = RunService.Heartbeat:Connect(step)
	end
end

-- Studio test key: start now, whoever is outside
function Hunter.startNow()
	restUntil = 0
	Hunter.update()
end

function Hunter.reset()
	stop()
	restUntil = 0
end

function Hunter.init(m: Model)
	map = m
	local outside = map:FindFirstChild("Outside")
	local floors = {}
	if outside then
		for _, n in { "Lawn", "Field", "Road", "Path", "Porch", "Step" } do
			local f = outside:FindFirstChild(n)
			if f then
				table.insert(floors, f)
			end
		end
	end
	groundParams.FilterType = Enum.RaycastFilterType.Include
	groundParams.FilterDescendantsInstances = floors
end

return Hunter
