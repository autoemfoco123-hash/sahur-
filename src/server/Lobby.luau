-- The lobby: tapes (parties) of 1 to 8 people. When a tape is full, or its owner presses start,
-- everyone on it is sent to a server of their own (a reserved server of this same place),
-- where the five nights are played. In Studio, where teleports do not work, the tape starts in
-- this server instead.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local Lobby = {}
Lobby.startHere = nil :: (({ Player }) -> ())?

type Party = {
	id: string,
	host: Player,
	max: number,
	friends: boolean,
	members: { Player },
	startAt: number,
	forced: boolean,
	status: string, -- "open" | "teleporting"
	folder: Folder,
}

local parties: { [string]: Party } = {}
local partyOf: { [Player]: Party } = {}
local lastAction: { [Player]: number } = {}
local nextId = 0
local root: Folder
local doubles: Folder
local running = false

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function notice(p: Player, key: string, ...: any)
	Net.get("Notice"):FireClient(p, key, { ... })
end

local function sync(p: Party)
	local f = p.folder
	f:SetAttribute("Host", p.host.UserId)
	f:SetAttribute("HostName", p.host.DisplayName)
	f:SetAttribute("Max", p.max)
	f:SetAttribute("Friends", p.friends)
	local ids = {}
	for _, m in p.members do
		table.insert(ids, tostring(m.UserId))
	end
	f:SetAttribute("Members", table.concat(ids, ","))
	f:SetAttribute("Count", #p.members)
	f:SetAttribute("StartAt", p.startAt)
	f:SetAttribute("Status", p.status)
end

local function countdownFor(p: Party): number
	return p.max == 1 and 3 or Config.PARTY_COUNTDOWN
end

-- full tapes start on their own
local function checkFull(p: Party)
	if #p.members >= p.max then
		if p.startAt == 0 then
			p.startAt = now() + countdownFor(p)
		end
	elseif not p.forced then
		p.startAt = 0
	end
end

local function remove(p: Party)
	parties[p.id] = nil
	for _, m in p.members do
		if partyOf[m] == p then
			partyOf[m] = nil
			m:SetAttribute("Party", "")
		end
	end
	p.folder:Destroy()
end

local function leave(pl: Player)
	local p = partyOf[pl]
	if not p then
		return
	end
	partyOf[pl] = nil
	pl:SetAttribute("Party", "")
	local i = table.find(p.members, pl)
	if i then
		table.remove(p.members, i)
	end
	if #p.members == 0 then
		remove(p)
		return
	end
	if p.host == pl then
		p.host = p.members[1]
		p.forced = false
	end
	checkFull(p)
	sync(p)
end

local function join(pl: Player, p: Party)
	if partyOf[pl] == p then
		return
	end
	leave(pl)
	table.insert(p.members, pl)
	partyOf[pl] = p
	pl:SetAttribute("Party", p.id)
	checkFull(p)
	sync(p)
end

local function create(pl: Player, max: number, friends: boolean)
	leave(pl)
	nextId += 1
	local f = Instance.new("Folder")
	f.Name = tostring(nextId)
	local p: Party = {
		id = f.Name,
		host = pl,
		max = max,
		friends = friends,
		members = { pl },
		startAt = 0,
		forced = false,
		status = "open",
		folder = f,
	}
	parties[p.id] = p
	partyOf[pl] = p
	pl:SetAttribute("Party", p.id)
	checkFull(p)
	sync(p)
	f.Parent = root
end

local function validSize(n: any): boolean
	return type(n) == "number" and n % 1 == 0 and n >= 1 and n <= Config.MAX_PARTY
end

-- ------------------------------------------------------------------ leaving for the house

local function cancel(p: Party, members: { Player })
	if parties[p.id] == p then
		p.status = "open"
		p.startAt = 0
		p.forced = false
		sync(p)
	end
	for _, m in members do
		if m.Parent then
			Net.get("PartyGo"):FireClient(m, false)
			notice(m, "lobby_tp_fail")
		end
	end
end

local function launch(p: Party)
	p.status = "teleporting"
	sync(p)
	local members = table.clone(p.members)
	for _, m in members do
		Net.get("PartyGo"):FireClient(m, true)
	end
	task.wait(1.3) -- the tape rewinds on their screens

	if RunService:IsStudio() then
		for _, m in members do
			notice(m, "lobby_studio")
		end
		remove(p)
		if Lobby.startHere then
			Lobby.startHere(members)
		end
		return
	end

	local still = {}
	for _, m in members do
		if m.Parent then
			table.insert(still, m)
		end
	end
	if #still == 0 then
		remove(p)
		return
	end
	local ids = {}
	for _, m in still do
		table.insert(ids, m.UserId)
	end
	local ok, err = pcall(function()
		local opts = Instance.new("TeleportOptions")
		opts.ShouldReserveServer = true
		opts:SetTeleportData({ skinParty = ids, size = #still, max = p.max })
		TeleportService:TeleportAsync(game.PlaceId, still, opts)
	end)
	if not ok then
		warn("[SKIN] teleport failed:", err)
		cancel(p, still)
	end
end

-- ------------------------------------------------------------------ requests from the menu

local function onRequest(pl: Player, action: any, a: any, b: any)
	local t = os.clock()
	if t - (lastAction[pl] or 0) < 0.2 or type(action) ~= "string" then
		return
	end
	lastAction[pl] = t
	local mine = partyOf[pl]
	if mine and mine.status ~= "open" then
		return
	end

	if action == "create" then
		if validSize(a) then
			create(pl, a, b == true)
		end
	elseif action == "join" then
		local p = parties[tostring(a)]
		if not p or p.status ~= "open" then
			notice(pl, "lobby_gone")
		elseif #p.members >= p.max then
			notice(pl, "lobby_full_msg")
		elseif p.friends and p.host ~= pl then
			local ok, friend = pcall(function()
				return pl:IsFriendsWithAsync(p.host.UserId)
			end)
			if not (ok and friend) then
				notice(pl, "lobby_not_friend")
			elseif parties[p.id] == p and p.status == "open" and #p.members < p.max then
				join(pl, p)
			end
		else
			join(pl, p)
		end
	elseif action == "leave" then
		leave(pl)
	elseif mine and mine.host == pl then
		if action == "size" and validSize(a) and a >= #mine.members then
			mine.max = a
			checkFull(mine)
			sync(mine)
		elseif action == "friends" then
			mine.friends = a == true
			sync(mine)
		elseif action == "start" then
			if mine.startAt == 0 then
				mine.startAt = now() + 4
			end
			mine.forced = true
			sync(mine)
		elseif action == "kick" and type(a) == "number" then
			local target = Players:GetPlayerByUserId(a)
			if target and target ~= pl and partyOf[target] == mine then
				leave(target)
				notice(target, "lobby_kicked")
			end
		end
	end
end

-- ------------------------------------------------------------------ the double in the hallway

local function makeDouble(pl: Player)
	local okDesc, desc = pcall(function()
		return Players:GetHumanoidDescriptionFromUserIdAsync(math.max(pl.UserId, 1))
	end)
	if not okDesc or not desc then
		desc = Instance.new("HumanoidDescription")
	end
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model or not pl.Parent or not running then
		if ok and model then
			model:Destroy()
		end
		return
	end
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.EvaluateStateMachine = false
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	local rootPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if rootPart then
		rootPart.Anchored = true
	end
	model.Name = "Double" .. pl.UserId
	model:SetAttribute("Owner", pl.UserId)
	local menu = Workspace:FindFirstChild("Menu")
	local spot = menu and menu:FindFirstChild("Spots") and menu.Spots:FindFirstChild("Spot1") :: BasePart?
	if spot and rootPart and hum then
		model:PivotTo(spot.CFrame * CFrame.new(0, hum.HipHeight + rootPart.Size.Y / 2 - 0.1, 0))
	end
	model.Parent = doubles
end

-- ------------------------------------------------------------------ setup

function Lobby.stop()
	running = false
	for _, p in parties do
		p.folder:Destroy()
	end
	table.clear(parties)
	table.clear(partyOf)
	if doubles then
		doubles:Destroy()
	end
end

function Lobby.init()
	running = true
	root = Instance.new("Folder")
	root.Name = "Parties"
	root.Parent = ReplicatedStorage
	doubles = Instance.new("Folder")
	doubles.Name = "MenuDoubles"
	doubles.Parent = Workspace

	Net.get("Party").OnServerEvent:Connect(function(pl, action, a, b)
		if running then
			onRequest(pl, action, a, b)
		end
	end)
	TeleportService.TeleportInitFailed:Connect(function(pl)
		local p = partyOf[pl]
		if p then
			cancel(p, { pl })
		else
			Net.get("PartyGo"):FireClient(pl, false)
			notice(pl, "lobby_tp_fail")
		end
	end)
	local function added(pl: Player)
		pl:SetAttribute("Party", "")
		task.spawn(makeDouble, pl)
	end
	Players.PlayerAdded:Connect(function(pl)
		if running then
			added(pl)
		end
	end)
	for _, pl in Players:GetPlayers() do
		added(pl)
	end
	Players.PlayerRemoving:Connect(function(pl)
		leave(pl)
		lastAction[pl] = nil
		local d = doubles and doubles:FindFirstChild("Double" .. pl.UserId)
		if d then
			d:Destroy()
		end
	end)

	task.spawn(function()
		while running do
			task.wait(0.2)
			local t = now()
			for _, p in parties do
				if p.status == "open" and p.startAt > 0 and t >= p.startAt then
					task.spawn(launch, p)
				end
			end
		end
	end)
end

return Lobby
