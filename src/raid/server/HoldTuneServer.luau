--!strict
-- Studio-only: feeds HoldTune while a play test runs. The tuning text lives
-- in a StringValue synced by Rojo (Shared/HoldTuneLive, a .txt file kept out
-- of the repo); a running play test doesn't see Rojo's edits, so this asks
-- the Rojo dev server for the value's current text and copies it onto
-- ReplicatedStorage for HoldTune to read. Needs HttpService.HttpEnabled.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoldTune = require(ReplicatedStorage.Shared.HoldTune)

local HoldTuneServer = {}

local ROJO = "http://localhost:34872"
local VALUE_NAME = "HoldTuneLive"
-- The text sits between these marks, so it can be found in any reply format.
-- Split so this script's own source never matches.
local OPEN = "HOLD" .. "TUNE<<"
local CLOSE = ">>"
local STATUS = "HoldTuneStatus"

local function extract(body: string): string?
	local _, openEnd = string.find(body, OPEN, 1, true)
	if openEnd == nil then
		return nil
	end
	local closeStart = string.find(body, CLOSE, openEnd + 1, true)
	if closeStart == nil then
		return nil
	end
	return string.sub(body, openEnd + 1, closeStart - 1)
end
HoldTuneServer.extract = extract

local function status(text: string)
	ReplicatedStorage:SetAttribute(STATUS, text)
end

local function apply(text: string, source: string)
	if ReplicatedStorage:GetAttribute(HoldTune.ATTRIBUTE) ~= text then
		ReplicatedStorage:SetAttribute(HoldTune.ATTRIBUTE, text)
		print(`[Greyline] HoldTune ({source}): {text}`)
	end
end

local function get(path: string): string?
	local ok, body = pcall(function()
		return HttpService:GetAsync(ROJO .. path, true)
	end)
	if not ok then
		status(`http failed: {string.sub(tostring(body), 1, 80)}`)
		return nil
	end
	return body
end

-- The id Rojo gave the value, read once from the whole tree, so later reads
-- fetch only that one instance. Nil when the reply isn't plain JSON.
local function findValueId(body: string): string?
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(body)
	end)
	if not ok or typeof(decoded) ~= "table" then
		return nil
	end
	local instances = (decoded :: any).instances
	if typeof(instances) ~= "table" then
		return nil
	end
	for id, instance in instances :: { [string]: any } do
		if typeof(instance) == "table" and instance.Name == VALUE_NAME then
			return id
		end
	end
	return nil
end

function HoldTuneServer.start()
	if not HoldTune.enabled then
		return
	end
	-- The value as it was when the play test started.
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local value = if shared then shared:FindFirstChild(VALUE_NAME) else nil
	if value ~= nil and value:IsA("StringValue") then
		local text = extract(value.Value)
		if text ~= nil then
			apply(text, "start")
		end
	end
	task.spawn(function()
		local root: string? = nil
		while root == nil do
			local info = get("/api/rojo")
			root = if info then string.match(info, "rootInstanceId[^%x]*(%x+)") else nil
			if root == nil then
				if info ~= nil then
					status("no rojo root id")
				end
				task.wait(5)
			end
		end
		local path = "/api/read/" .. (root :: string)
		local wait = 2
		local tree = get(path)
		local id = if tree then findValueId(tree) else nil
		if id ~= nil then
			path = "/api/read/" .. id
			wait = 1
		end
		local count = 0
		while true do
			local body = get(path)
			if body ~= nil then
				local text = extract(body)
				count += 1
				if text ~= nil then
					apply(text, "live")
					status(`live #{count} ({if id then "value" else "tree"}, {#body} bytes)`)
				else
					status(`no tune text in reply ({#body} bytes)`)
				end
			end
			task.wait(wait)
		end
	end)
end

return HoldTuneServer
