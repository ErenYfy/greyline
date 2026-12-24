--!strict
-- What the server last said about this player's experience and quests, and the
-- short news lines that go with it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)

local ProgressClient = {}

local SHOW = 6 -- seconds a news line stays up
local MOST = 4 -- lines at once

local progress: Quests.Progress? = nil
local markedAt = 0
local news: { { text: string, till: number } } = {}

function ProgressClient.get(): Quests.Progress?
	return progress
end

-- Counts experience from here on, for the result of a raid.
function ProgressClient.mark()
	markedAt = if progress then progress.xp else 0
end

function ProgressClient.gained(): number
	return if progress then math.max(0, progress.xp - markedAt) else 0
end

function ProgressClient.news(): { string }
	local now = os.clock()
	while news[1] and (news[1].till < now or #news > MOST) do
		table.remove(news, 1)
	end
	local lines = {}
	for _, line in news do
		table.insert(lines, line.text)
	end
	return lines
end

-- One line on the screen for a moment.
function ProgressClient.say(text: string)
	table.insert(news, { text = text, till = os.clock() + SHOW })
end

function ProgressClient.start()
	Net.event("ProgressState").OnClientEvent:Connect(function(new: Quests.Progress)
		local first = progress == nil
		progress = new
		if first then
			ProgressClient.mark()
		end
	end)
	Net.event("ProgressNews").OnClientEvent:Connect(ProgressClient.say)
end

return ProgressClient
