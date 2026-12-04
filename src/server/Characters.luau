-- Giving players a body in the house (characters do not load on their own in this game).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local State = require(script.Parent.State)

local Characters = {}
Characters.attachGrab = nil :: ((Model) -> ())?

local spawns: { BasePart } = {}
local nextSpawn = 1

function Characters.init(map: Model)
	for _, s in map:WaitForChild("Spawns"):GetChildren() do
		if s:IsA("BasePart") then
			table.insert(spawns, s)
		end
	end
	table.sort(spawns, function(a, b)
		return a.Name < b.Name
	end)
end

function Characters.spawnCFrame(): CFrame
	local s = spawns[nextSpawn]
	nextSpawn = nextSpawn % #spawns + 1
	local p = s.Position + Vector3.new(math.random(-10, 10) / 10, 0.5, math.random(-10, 10) / 10)
	-- face the middle of the living room
	return CFrame.lookAt(p, Vector3.new(20, p.Y, 4) + Vector3.new(0.01, 0, 0.01))
end

function Characters.despawn(p: Player)
	local c = p.Character
	if c then
		p.Character = nil
		c:Destroy()
	end
end

function Characters.spawn(p: Player, cf: CFrame?): Model?
	if not p.Parent then
		return nil
	end
	local ok = pcall(function()
		p:LoadCharacterAsync()
	end)
	local char = p.Character
	if not ok or not char then
		return nil
	end
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local head = char:WaitForChild("Head", 10) :: BasePart?
	if not hum or not root or not head then
		return char
	end
	char:PivotTo(cf or Characters.spawnCFrame())
	hum.WalkSpeed = Config.WALK_SPEED
	hum.UseJumpPower = true
	hum.JumpPower = 0
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 60
	hum.BreakJointsOnDeath = false

	-- everyone can see everyone else's flashlight; the owner's own beam is drawn locally
	local light = Instance.new("SpotLight")
	light.Name = "Flashlight"
	light.Face = Enum.NormalId.Front
	light.Brightness = 2.4
	light.Range = 42
	light.Angle = 50
	light.Shadows = true
	light.Color = Color3.fromRGB(255, 236, 205)
	light.Enabled = false
	light.Parent = head

	task.spawn(function()
		local okDesc, desc = pcall(function()
			return hum:GetAppliedDescription()
		end)
		if okDesc and desc then
			State.descriptions[p.UserId] = desc
		end
	end)
	if Characters.attachGrab then
		Characters.attachGrab(char)
	end
	hum.Died:Connect(function()
		local l = State.life(p)
		if (l == "Inside" or l == "Outside") and p.Character == char then
			State.setLife(p, "Taken")
		end
	end)
	return char
end

return Characters
