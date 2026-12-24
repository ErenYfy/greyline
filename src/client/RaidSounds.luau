--!strict
-- The moments of a raid: it begins, time runs low, a way out lets you go, and
-- how it ended. RaidHud shows the same.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MenuSounds = require("./MenuSounds")
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Raid.Rules)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local RaidSounds = {}

function RaidSounds.start()
	local running = false
	local endsAt: number? = nil
	Net.event("RaidState").OnClientEvent:Connect(function(state: any)
		if state.phase == "running" and not running then
			MenuSounds.play("menu/raid")
		end
		running = state.phase == "running"
		endsAt = if running then state.endsAt else nil
	end)

	local leaving = false
	local asked: string? = nil -- what the way out they stand at wants
	local at: string? = nil
	Net.event("RaidExit").OnClientEvent:Connect(function(exit: any)
		local wants = exit and exit.status
		local id = exit and exit.id
		if id ~= nil and id == at and wants ~= asked then
			local done = WorldSounds.exit(asked)
			if done then
				MenuSounds.play(done, 0.7)
			end
		end
		at, asked = id, wants
		local now = exit ~= nil and exit.leaveAt ~= nil
		if now and not leaving then
			MenuSounds.play("menu/notice", 0.6)
		end
		leaving = now
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function(result: any)
		running, endsAt, leaving = false, nil, false
		MenuSounds.play(if result.outcome == "extracted" then "menu/out" else "menu/lost", 0.7)
	end)

	-- Leaving something for a quest: rummaging, then it's down.
	local till: number? = nil
	Net.event("QuestPlace").OnClientEvent:Connect(function(new: number?)
		if new then
			MenuSounds.play("loot/search")
		elseif till and workspace:GetServerTimeNow() >= till - 0.2 then
			MenuSounds.play("loot/put")
		end
		till = new
	end)

	local before = math.huge
	RunService.Heartbeat:Connect(function()
		local left = if endsAt then endsAt - workspace:GetServerTimeNow() else math.huge
		for _, warn in Rules.WARN do
			if before > warn and before < math.huge and left <= warn then
				MenuSounds.play("menu/clock", 0.6)
			end
		end
		before = left
	end)
end

return RaidSounds
