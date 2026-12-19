--!strict
-- Thin typed wrapper around RemoteEvents and RemoteFunctions.
-- Server: creates the remotes listed in Remotes.luau, wraps every handler in a
-- per-player rate limit and pcall. Client: looks remotes up by name.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require("./Remotes")

local FOLDER_NAME = "Remotes"

local Net = {}

local folder: Folder

local function isKnown(list: { string }, name: string): boolean
	return table.find(list, name) ~= nil
end

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, name in Remotes.events do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	for _, name in Remotes.functions do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function getEvent(name: string): RemoteEvent
	assert(isKnown(Remotes.events, name), `unknown event {name}`)
	return folder:WaitForChild(name) :: RemoteEvent
end

local function getFunction(name: string): RemoteFunction
	assert(isKnown(Remotes.functions, name), `unknown function {name}`)
	return folder:WaitForChild(name) :: RemoteFunction
end

-- Server API ---------------------------------------------------------------

export type Limiter = { check: (self: any, key: any) -> boolean, forget: (self: any, key: any) -> () }

-- Handle a client request. `handler` gets raw, untrusted arguments and must
-- validate them. Requests over the rate limit get `nil` back.
function Net.handle(name: string, limiter: Limiter, handler: (player: Player, ...unknown) -> ...any)
	assert(RunService:IsServer(), "Net.handle is server-only")
	local remote = getFunction(name)
	remote.OnServerInvoke = function(player: Player, ...: unknown)
		if not limiter:check(player) then
			return nil
		end
		local results = table.pack(pcall(handler, player, ...))
		if not results[1] then
			warn(`[Net] {name} failed for {player.UserId}: {results[2]}`)
			return nil
		end
		return table.unpack(results, 2, results.n)
	end
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

function Net.fireClient(name: string, player: Player, ...: any)
	assert(RunService:IsServer(), "Net.fireClient is server-only")
	getEvent(name):FireClient(player, ...)
end

function Net.fireAll(name: string, ...: any)
	assert(RunService:IsServer(), "Net.fireAll is server-only")
	getEvent(name):FireAllClients(...)
end

-- Client API ---------------------------------------------------------------

function Net.request(name: string, ...: any): ...any
	assert(RunService:IsClient(), "Net.request is client-only")
	return getFunction(name):InvokeServer(...)
end

function Net.on(name: string, callback: (...any) -> ()): RBXScriptConnection
	assert(RunService:IsClient(), "Net.on is client-only")
	return getEvent(name).OnClientEvent:Connect(callback)
end

return table.freeze(Net)
