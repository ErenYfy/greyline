--!strict
-- Every message between client and server, by name. The server makes them, the
-- client waits for them; nothing else creates remotes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

export type Name =
	"GunFire" -- client: shot number, muzzle, direction · server to others: shooter, muzzle, direction, gun id
	| "GunReload" -- client asks · server to owner: refused
	| "GunMode" -- client: next fire mode
	| "GunState" -- server to owner: the true state after something didn't match
	| "Stance" -- client: crouched

local NAMES: { Name } = { "GunFire", "GunReload", "GunMode", "GunState", "Stance" }

local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

function Net.event(name: Name): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Net
