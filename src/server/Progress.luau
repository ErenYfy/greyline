--!strict
-- Each player's experience and quests, in the lobby and in raids. Counts what
-- happened, saves it and tells the player. The rules are in Shared/Progress.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Awards = require(ReplicatedStorage.Shared.Progress.Awards)
local Daily = require(ReplicatedStorage.Shared.Progress.Daily)
local Levels = require(ReplicatedStorage.Shared.Progress.Levels)
local Net = require(ReplicatedStorage.Shared.Net)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Saves = require("./Saves")
local Skills = require(ReplicatedStorage.Shared.Progress.Skills)

local Progress = {}

local earned: { [Player]: { [string]: boolean } } = {} -- awards they have

local function dataOf(player: Player): Quests.Progress?
	local data = Saves.data(player)
	return data and data.progress
end

function Progress.of(player: Player): Quests.Progress?
	return dataOf(player)
end

function Progress.level(player: Player): number
	local progress = dataOf(player)
	return if progress then Quests.level(progress) else 1
end

-- Says so when something they did earned an award.
function Progress.awards(player: Player)
	local progress, had = dataOf(player), earned[player]
	if progress == nil then
		return
	end
	local now = Awards.reached(progress)
	for _, award in Awards.all() do
		if had and now[award.id] and not had[award.id] then
			Progress.say(player, `Award  ·  {award.name}`)
		end
	end
	earned[player] = now
end

function Progress.send(player: Player)
	Progress.awards(player)
	local progress = dataOf(player)
	if progress then
		Net.event("ProgressState"):FireClient(player, progress)
	end
end

-- One line that shows up on the player's screen for a moment.
function Progress.say(player: Player, text: string)
	Net.event("ProgressNews"):FireClient(player, text)
end

-- Says so when the experience in `change` was enough for a new level.
function Progress.changed(player: Player, change: (progress: Quests.Progress) -> ())
	local progress = dataOf(player)
	if progress == nil then
		return
	end
	local before = Quests.level(progress)
	change(progress)
	Progress.send(player)
	local after = Quests.level(progress)
	if after > before then
		Progress.say(player, `Level {after}`)
	end
end

function Progress.addXp(player: Player, amount: number)
	Progress.changed(player, function(progress)
		progress.xp = math.min(progress.xp + math.max(0, math.floor(amount)), Levels.start(Levels.MAX))
	end)
end

function Progress.tellSteps(player: Player, steps: { Quests.Step })
	for _, step in steps do
		local task = step.quest.tasks[step.task]
		Progress.say(
			player,
			`{step.quest.name}  ·  {Quests.words(task)}  ·  {step.count}/{Quests.needed(task)}`
		)
	end
end

-- Something happened in a raid that quests may be waiting for.
function Progress.count(player: Player, event: Quests.Event)
	local progress = dataOf(player)
	if progress then
		local steps = Quests.count(progress, event)
		if #steps > 0 then
			Progress.send(player)
			Progress.tellSteps(player, steps)
		end
	end
end

function Progress.start()
	Saves.onLoaded(function(player, data)
		Quests.tidy(data.progress, os.time(), Saves.carried(player) ~= nil)
		Skills.rust(data.progress.skills, Daily.day(os.time()))
		Progress.send(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		earned[player] = nil
	end)
end

return Progress
