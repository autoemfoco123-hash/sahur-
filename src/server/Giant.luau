-- Outside, it is very tall. Whenever someone is out of the house it appears under the farthest
-- street lamp, and each time the lamps flicker it is one lamp closer. When it reaches the
-- house, everyone still outside is gone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local State = require(script.Parent.State)

local Giant = {}
Giant.onTake = nil :: ((Player) -> ())?

local lamps: { [number]: Model } = {}
local index: number? = nil
local nextStep = 0
local FAR = 5

local function setLamp(i: number, on: boolean)
	local m = lamps[i]
	local bulb = m and m:FindFirstChild("Bulb") :: BasePart?
	if not bulb then
		return
	end
	local l = bulb:FindFirstChildOfClass("SpotLight")
	if l then
		l.Enabled = on
	end
	bulb.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
	bulb.Color = on and Color3.fromRGB(255, 170, 90) or Color3.fromRGB(40, 34, 30)
end

local function show(i: number)
	-- the lamps it has passed go out behind it
	for j = 0, FAR do
		setLamp(j, j <= i)
	end
	Net.get("Giant"):FireAllClients(i)
	local spot = lamps[i]:FindFirstChild("GiantSpot") :: BasePart
	State.sfx("giant_step", spot.Position, 1)
	State.sfx("flicker", (lamps[i]:FindFirstChild("Bulb") :: BasePart).Position, 0.8)
end

function Giant.reset()
	if index ~= nil then
		Net.get("Giant"):FireAllClients(nil)
	end
	index = nil
	for j = 0, FAR do
		setLamp(j, true)
	end
end

function Giant.index(): number?
	return index
end

function Giant.stepNow()
	nextStep = 0
end

function Giant.update()
	local outside = State.humans("Outside")
	if #outside == 0 then
		if index ~= nil then
			Giant.reset()
		end
		return
	end
	local now = os.clock()
	local step = Config.GIANT_STEP[math.clamp(State.night, 1, #Config.GIANT_STEP)]
	if index == nil then
		index = FAR
		nextStep = now + step
		show(FAR)
		return
	end
	if now < nextStep then
		return
	end
	nextStep = now + step
	index = (index :: number) - 1
	if (index :: number) < 0 then
		for _, p in outside do
			if Giant.onTake then
				Giant.onTake(p)
			end
		end
		Giant.reset()
		return
	end
	show(index :: number)
end

function Giant.init(map: Model)
	local folder = map:WaitForChild("Lamps")
	for i = 0, FAR do
		lamps[i] = folder:WaitForChild("Lamp" .. i) :: Model
	end
end

return Giant
