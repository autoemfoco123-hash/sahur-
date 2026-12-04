-- The tape: a lobby, five nights from 22:00 to 06:00, and an ending.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local State = require(script.Parent.State)
local House = require(script.Parent.House)
local Copies = require(script.Parent.Copies)
local Grab = require(script.Parent.Grab)
local Giant = require(script.Parent.Giant)
local Hunter = require(script.Parent.Hunter)
local Characters = require(script.Parent.Characters)

local Rounds = {}
-- true in the tape's own (reserved) server: people arrive from the lobby and go back to it
Rounds.reserved = false

local expected = 0 -- how many people the lobby sent here
local firstArrival = 0

local skipNight = false
local usedTells: { [string]: boolean } = {}
local RULES = { "tv_rule", "tv_rule2", "tv_rule3", "tv_rule4", "tv_rule5" }

local function now(): number
	return Workspace:GetServerTimeNow()
end

-- ------------------------------------------------------------------ being taken

function Rounds.take(victim: Player, by: Model?)
	local l = State.life(victim)
	if l ~= "Inside" and l ~= "Outside" then
		return
	end
	Grab.releasePlayer(victim)
	State.setLife(victim, "Taken")
	local r = State.root(victim)
	local pos = r and r.Position or Vector3.zero
	local hum = State.humanoid(victim)
	if hum then
		hum.WalkSpeed = 0
	end
	Net.get("Scare"):FireClient(victim, "jumpscare", { outside = l == "Outside" })
	-- everyone else watches it tear the body in half (each client builds that scene itself from
	-- the character, which stays a little longer; they hide the real one)
	local seen = { pos = pos, char = victim.Character, by = by, outside = l == "Outside" }
	for _, p in Players:GetPlayers() do
		if p ~= victim then
			Net.get("Scare"):FireClient(p, "taken", seen)
		end
	end
	State.notice(State.humans(), "h_someone_taken")
	task.delay(2.4, function()
		if State.life(victim) == "Taken" then
			Characters.despawn(victim)
		end
	end)
	if l == "Inside" then
		House.broadcast({ { "tv_less" }, { "tv_count_now", State.countInside() } })
	end
end

-- ------------------------------------------------------------------ inside / outside

local function trackDoorway()
	for _, p in State.humans() do
		local r = State.root(p)
		if r and not p:GetAttribute("Carried") then
			local inside = State.isInside(r.Position)
			local l = State.life(p)
			if l == "Outside" and inside then
				State.setLife(p, "Inside")
				House.broadcastCount()
			elseif l == "Inside" and not inside then
				Grab.releasePlayer(p)
				State.setLife(p, "Outside")
				State.notice(p, "h_outside")
				House.broadcastCount()
			end
		end
	end
end

local function randomEvents(night: number, dt: number)
	-- chances are "per minute": roll a little every tick
	local per = dt / 60
	if State.get("Power") and math.random() < Config.POWER_CHANCE[night] * per then
		House.setPower(false)
	end
	if State.get("Antenna") and math.random() < Config.ANTENNA_CHANCE[night] * per then
		House.setAntenna(false)
	end
end

-- ------------------------------------------------------------------ phases

local function everyoneInside()
	for _, p in Players:GetPlayers() do
		Grab.releasePlayer(p)
	end
	local pending = 0
	for _, p in Players:GetPlayers() do
		pending += 1
		task.spawn(function()
			Characters.spawn(p)
			State.setLife(p, "Inside")
			p:SetAttribute("Carrying", false)
			p:SetAttribute("Carried", false)
			pending -= 1
		end)
	end
	local t0 = os.clock()
	while pending > 0 and os.clock() - t0 < 12 do
		task.wait(0.1)
	end
	task.wait(0.5)
end

local function lobby()
	State.set("Phase", "Lobby")
	State.set("Night", 0)
	State.set("Tell", "")
	State.night = 0
	usedTells = {}
	Copies.endNight()
	Copies.clearAll(false)
	Giant.reset()
	Hunter.reset()
	House.reset()
	everyoneInside()
	-- wait for the whole tape to arrive (or for the stragglers to give up)
	while true do
		local n = #Players:GetPlayers()
		local enough = n >= math.max(Config.MIN_PLAYERS, expected)
		local waited = firstArrival > 0 and os.clock() - firstArrival > Config.PARTY_WAIT
		if n >= 1 and (enough or waited) then
			break
		end
		task.wait(0.5)
	end
	local t = RunService:IsStudio() and Config.LOBBY_TIME_STUDIO or Config.LOBBY_TIME
	State.set("LobbyEnd", now() + t)
	task.wait(t)
end

local function pickTell(): string
	local pool = {}
	for _, t in Config.TELLS do
		if not usedTells[t] then
			table.insert(pool, t)
		end
	end
	if #pool == 0 then
		usedTells = {}
		pool = table.clone(Config.TELLS)
	end
	local t = pool[math.random(1, #pool)]
	usedTells[t] = true
	return t
end

local function playNight(night: number): boolean
	State.night = night
	skipNight = false
	Copies.endNight()
	Copies.clearAll(false)
	Giant.reset()
	Hunter.reset()
	House.reset()
	local tell = pickTell()
	State.set("Tell", tell)
	everyoneInside()
	State.set("Night", night)
	State.set("NightStart", now())
	State.set("NightLength", Config.NIGHT_LENGTH)
	State.set("Count", State.countInside())
	State.set("Phase", "Night")
	task.delay(5, function()
		if State.get("Phase") == "Night" and State.get("Night") == night then
			House.broadcast({
				{ "tv_count", State.countInside() },
				{ "tv_tell" },
				{ "tell_" .. tell },
				{ RULES[(night - 1) % #RULES + 1] },
			})
		end
	end)
	Copies.beginNight(night)

	local start = os.clock()
	local last = os.clock()
	while os.clock() - start < Config.NIGHT_LENGTH and not skipNight do
		task.wait(0.2)
		local t = os.clock()
		local dt = t - last
		last = t
		trackDoorway()
		Copies.update(dt)
		Grab.update()
		Hunter.update()
		randomEvents(night, dt)
		if #State.humans() == 0 then
			Copies.endNight()
			return false
		end
	end

	-- 06:00
	Copies.endNight()
	State.set("Phase", "Dawn")
	State.sfx("chime", nil, 0.9)
	for _, p in Players:GetPlayers() do
		Grab.releasePlayer(p)
	end
	Copies.clearAll(true)
	Giant.reset()
	Hunter.reset()
	House.setPower(true)
	House.broadcast({ { "tv_dawn" } }, false)
	return true
end

local function intermission()
	State.set("Phase", "Dawn")
	State.set("LobbyEnd", now() + Config.INTERMISSION)
	task.wait(Config.INTERMISSION)
end

local function ending(won: boolean)
	Copies.endNight()
	Copies.clearAll(won)
	Giant.reset()
	Hunter.reset()
	State.set("Result", won and "won" or "failed")
	State.set("Phase", "Ending")
	if won then
		local n = #State.humans()
		task.delay(3, function()
			House.setPower(true)
			House.setAntenna(true)
			House.broadcast({ { "tv_end", n }, { "tv_end_twist", n + 1 } }, false)
		end)
		task.wait(26)
	else
		House.broadcast({ { "tv_fail" } }, false)
		task.wait(12)
	end
end

-- after the ending, everyone goes back to the lobby (a public server of this place)
local function backToLobby(list: { Player })
	if not Rounds.reserved or RunService:IsStudio() or #list == 0 then
		return
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, list)
	end)
	if not ok then
		warn("[SKIN] could not send players back to the lobby:", err)
	end
end

function Rounds.run()
	while true do
		lobby()
		local won = true
		for night = 1, Config.NIGHTS do
			if not playNight(night) then
				won = false
				break
			end
			if night < Config.NIGHTS then
				intermission()
			else
				task.wait(6)
			end
		end
		ending(won)
		if Rounds.reserved and not RunService:IsStudio() then
			State.set("Phase", "Leaving")
			backToLobby(Players:GetPlayers())
			-- whoever could not be sent back plays the tape again
			task.wait(15)
			expected = 0
		end
	end
end

-- ------------------------------------------------------------------ players

function Rounds.playerAdded(p: Player)
	if firstArrival == 0 then
		firstArrival = os.clock()
	end
	local okData, join = pcall(function()
		return p:GetJoinData()
	end)
	local data = okData and type(join) == "table" and join.TeleportData
	if type(data) == "table" and type(data.skinParty) == "table" then
		expected = math.max(expected, #data.skinParty)
	end
	State.setLife(p, "Waiting")
	p:SetAttribute("Carrying", false)
	p:SetAttribute("Carried", false)
	local phase = State.get("Phase")
	if phase == "Lobby" then
		task.spawn(function()
			Characters.spawn(p)
			State.setLife(p, "Inside")
		end)
	end
	-- during a night, newcomers watch until the next one starts
end

function Rounds.playerRemoving(p: Player)
	Grab.releasePlayer(p)
	State.descriptions[p.UserId] = nil
	if State.get("Phase") == "Night" and State.life(p) == "Inside" then
		task.defer(House.broadcastCount)
	end
end

-- ------------------------------------------------------------------ Studio test keys

function Rounds.debug(p: Player, cmd: string)
	if not RunService:IsStudio() or not Config.DEBUG_KEYS then
		return
	end
	if cmd == "N" then
		skipNight = true
	elseif cmd == "C" then
		Copies.spawnAtDoor()
	elseif cmd == "V" then
		Copies.spawnInside()
	elseif cmd == "J" then
		Net.get("Scare"):FireClient(p, "jumpscare", {})
	elseif cmd == "K" then
		-- a copy of you in front of you, torn the way the others would see you torn
		local c = p.Character
		local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if c and root then
			local was = c.Archivable
			c.Archivable = true
			local dummy = c:Clone()
			c.Archivable = was
			if dummy then
				for _, d in dummy:GetDescendants() do
					if d:IsA("LuaSourceContainer") then
						d:Destroy()
					end
				end
				local dr = dummy:FindFirstChild("HumanoidRootPart") :: BasePart?
				if dr then
					dr.Anchored = true
				end
				local h = dummy:FindFirstChildOfClass("Humanoid")
				if h then
					h.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
				dummy.Name = "TearTest"
				dummy:PivotTo(root.CFrame * CFrame.new(0, 0, -14) * CFrame.Angles(0, math.pi, 0))
				dummy.Parent = Workspace
				task.delay(0.3, function()
					local seen = { pos = dummy:GetPivot().Position, char = dummy, outside = State.life(p) == "Outside" }
					Net.get("Scare"):FireClient(p, "taken", seen)
					task.wait(3)
					dummy:Destroy()
				end)
			end
		end
	elseif cmd == "P" then
		House.setPower(not State.get("Power"))
	elseif cmd == "A" then
		House.setAntenna(not State.get("Antenna"))
	elseif cmd == "O" then
		local c = p.Character
		if c and State.life(p) == "Inside" then
			c:PivotTo(State.outsideSpot() * CFrame.new(0, 0.5, 5))
		end
	elseif cmd == "G" then
		Hunter.startNow()
	elseif cmd == "R" then
		local cf = State.outsideSpot() * CFrame.new(0, -2.5, 4)
		Net.get("Scare"):FireAllClients("reveal", cf)
		State.sfx("reveal", cf.Position, 1)
	end
end

function Rounds.init()
	Copies.onTake = Rounds.take
	Giant.onTake = function(p)
		Rounds.take(p, nil)
	end
	Hunter.onTake = function(p)
		Rounds.take(p, nil)
	end
	Net.get("Debug").OnServerEvent:Connect(function(p, cmd)
		if type(cmd) == "string" then
			Rounds.debug(p, cmd)
		end
	end)
	Net.get("ToLobby").OnServerEvent:Connect(function(p)
		backToLobby({ p })
	end)
	-- where each player looks up or down: their head nods for everyone, and whoever watches
	-- them after being taken sees through their eyes
	local lastLook: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
	Net.get("Look").OnServerEvent:Connect(function(p, pitch)
		if type(pitch) ~= "number" or pitch ~= pitch then
			return
		end
		local now = os.clock()
		if (lastLook[p] or 0) + 0.08 > now then
			return
		end
		lastLook[p] = now
		local c = p.Character
		if c then
			c:SetAttribute("Pitch", math.clamp(math.floor(pitch * 100 + 0.5) / 100, -1.4, 1.4))
		end
	end)
	Net.get("Flashlight").OnServerEvent:Connect(function(p, on)
		local c = p.Character
		local head = c and c:FindFirstChild("Head")
		local l = head and head:FindFirstChild("Flashlight") :: SpotLight?
		if l then
			l.Enabled = on == true
		end
	end)
end

return Rounds
