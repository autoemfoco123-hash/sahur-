-- Shared server state: the replicated SkinState folder (attributes every client reads),
-- player life states, and small helpers the other server modules use.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local State = {}

State.folder = nil :: Folder?
State.map = nil :: Model?
State.night = 0
State.copies = {} -- set by Copies: [Model] = record
State.descriptions = {} -- [userId] = HumanoidDescription (last one seen)

function State.init(map: Model)
	State.map = map
	local f = Instance.new("Folder")
	f.Name = "SkinState"
	f:SetAttribute("Mode", "")
	f:SetAttribute("Phase", "Lobby")
	f:SetAttribute("Night", 0)
	f:SetAttribute("NightStart", 0)
	f:SetAttribute("NightLength", Config.NIGHT_LENGTH)
	f:SetAttribute("LobbyEnd", 0)
	f:SetAttribute("Power", true)
	f:SetAttribute("Antenna", true)
	f:SetAttribute("Count", 0)
	f:SetAttribute("Tell", "")
	f.Parent = ReplicatedStorage
	State.folder = f
end

function State.set(key: string, value: any)
	(State.folder :: Folder):SetAttribute(key, value)
end

function State.get(key: string): any
	return (State.folder :: Folder):GetAttribute(key)
end

function State.isInside(pos: Vector3): boolean
	local lo, hi = Config.INSIDE_MIN, Config.INSIDE_MAX
	return pos.X > lo.X and pos.X < hi.X and pos.Y > lo.Y and pos.Y < hi.Y and pos.Z > lo.Z and pos.Z < hi.Z
end

-- "Waiting" (not playing yet), "Inside", "Outside", "Taken"
function State.life(p: Player): string
	return p:GetAttribute("Life") or "Waiting"
end

function State.setLife(p: Player, v: string)
	p:SetAttribute("Life", v)
end

function State.root(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function State.humanoid(p: Player): Humanoid?
	local c = p.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- players who are in the game and alive, optionally only those with a given life state
function State.humans(only: string?): { Player }
	local out = {}
	for _, p in Players:GetPlayers() do
		local l = State.life(p)
		if (l == "Inside" or l == "Outside") and (only == nil or l == only) and State.root(p) then
			table.insert(out, p)
		end
	end
	return out
end

function State.countInside(): number
	return #State.humans("Inside")
end

function State.copyCount(): number
	local n = 0
	for _ in State.copies do
		n += 1
	end
	return n
end

function State.sfx(name: string, where: any?, volume: number?, pitch: number?)
	Net.get("Sfx"):FireAllClients(name, where, volume, pitch)
end

function State.notice(target: Player | { Player } | nil, key: string, ...: any)
	local ev = Net.get("Notice")
	if target == nil then
		ev:FireAllClients(key, { ... })
	elseif typeof(target) == "Instance" then
		ev:FireClient(target :: Player, key, { ... })
	else
		for _, p in target :: { Player } do
			ev:FireClient(p, key, { ... })
		end
	end
end

function State.door(): Model
	return (State.map :: Model):FindFirstChild("FrontDoor") :: Model
end

function State.outsideSpot(): CFrame
	return (State.door():FindFirstChild("OutsideSpot") :: BasePart).CFrame
end

function State.insideSpot(): CFrame
	return (State.door():FindFirstChild("InsideSpot") :: BasePart).CFrame
end

return State
