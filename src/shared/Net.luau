--!strict
-- Thin wrapper around RemoteEvents and RemoteFunctions.
-- Server: creates the remotes listed in Remotes.luau and wraps every handler
-- in a per-player rate limit and pcall. Client: looks remotes up by name.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require("./Remotes")

local FOLDER_NAME = "Remotes"

local Net = {}

local folder: Folder

local function create(className: string, name: string)
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = folder
end

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, name in Remotes.toClient do
		create("RemoteEvent", name)
	end
	for _, name in Remotes.toServer do
		create("RemoteEvent", name)
	end
	for _, name in Remotes.functions do
		create("RemoteFunction", name)
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

local function getEvent(list: { string }, name: string): RemoteEvent
	assert(table.find(list, name) ~= nil, `unknown event {name}`)
	return folder:WaitForChild(name) :: RemoteEvent
end

local function getFunction(name: string): RemoteFunction
	assert(table.find(Remotes.functions, name) ~= nil, `unknown function {name}`)
	return folder:WaitForChild(name) :: RemoteFunction
end

export type Limiter = { check: (self: any, key: any) -> boolean, forget: (self: any, key: any) -> () }

local function forgetOnLeave(limiter: Limiter)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

-- Server API ---------------------------------------------------------------

-- Answer a client request. `handler` gets raw, untrusted arguments and must
-- validate them. Requests over the rate limit get `nil` back.
function Net.handle(name: string, limiter: Limiter, handler: (Player, ...unknown) -> ...any)
	assert(RunService:IsServer(), "Net.handle is server-only")
	getFunction(name).OnServerInvoke = function(player: Player, ...: unknown)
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
	forgetOnLeave(limiter)
end

-- Listen to a client event. Same rules as Net.handle; extra calls are dropped.
function Net.listen(name: string, limiter: Limiter, handler: (Player, ...unknown) -> ())
	assert(RunService:IsServer(), "Net.listen is server-only")
	getEvent(Remotes.toServer, name).OnServerEvent:Connect(function(player: Player, ...: unknown)
		if not limiter:check(player) then
			return
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			warn(`[Net] {name} failed for {player.UserId}: {err}`)
		end
	end)
	forgetOnLeave(limiter)
end

function Net.fireClient(name: string, player: Player, ...: any)
	assert(RunService:IsServer(), "Net.fireClient is server-only")
	getEvent(Remotes.toClient, name):FireClient(player, ...)
end

function Net.fireAll(name: string, ...: any)
	assert(RunService:IsServer(), "Net.fireAll is server-only")
	getEvent(Remotes.toClient, name):FireAllClients(...)
end

-- Client API ---------------------------------------------------------------

function Net.request(name: string, ...: any): ...any
	assert(RunService:IsClient(), "Net.request is client-only")
	return getFunction(name):InvokeServer(...)
end

function Net.send(name: string, ...: any)
	assert(RunService:IsClient(), "Net.send is client-only")
	getEvent(Remotes.toServer, name):FireServer(...)
end

function Net.on(name: string, callback: (...any) -> ()): RBXScriptConnection
	assert(RunService:IsClient(), "Net.on is client-only")
	return getEvent(Remotes.toClient, name).OnClientEvent:Connect(callback)
end

return table.freeze(Net)
