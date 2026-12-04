-- RemoteEvents, created by the server and found by the clients.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- server -> client
	"Sfx", -- (name, where: Vector3 | BasePart | nil, volume?, pitch?)
	"Broadcast", -- (key, args): what the TV says
	"Scare", -- (kind, data)
	"Giant", -- (lamp index | nil)
	"Notice", -- (key, args): a line of text on the HUD
	"PartyGo", -- (true | false): your tape is leaving for the house / the trip failed
	-- client -> server
	"Flashlight", -- (on)
	"Struggle", -- ()
	"Debug", -- (command)
	"Party", -- (action, a, b): create / join / leave / size / friends / start / kick
	"ToLobby", -- (): back to the lobby
	"Look", -- (pitch): where you are looking up/down (heads nod; spectators see it)
}

local Net = {}
local folder: Folder? = nil

function Net.folder(): Folder
	if folder then
		return folder
	end
	if RunService:IsServer() then
		local f = ReplicatedStorage:FindFirstChild("Remotes")
		if not f then
			f = Instance.new("Folder")
			f.Name = "Remotes"
		end
		for _, n in NAMES do
			if not f:FindFirstChild(n) then
				local r = Instance.new("RemoteEvent")
				r.Name = n
				r.Parent = f
			end
		end
		f.Parent = ReplicatedStorage
		folder = f
	else
		folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	end
	return folder :: Folder
end

function Net.get(name: string): RemoteEvent
	return Net.folder():WaitForChild(name) :: RemoteEvent
end

return Net
