--!strict
-- What others in the main menu may see of a player, to decide who they go in with.
local Awards = require("./Awards")
local Quests = require("./Quests")
local Record = require("./Record")

export type Card = {
	id: number,
	name: string, -- on Roblox
	soldier: string?,
	level: number,
	raids: number,
	outs: number,
	enemies: number,
	players: number,
	seconds: number,
	awards: number,
	most: number, -- kills in one raid
	streak: number, -- most raids survived in a row
	gun: string?, -- the one with the most kills
	gunKills: number,
}

local Card = {}

function Card.of(id: number, name: string, soldier: string?, progress: Quests.Progress): Card
	local record = progress.record
	local enemies, players = Record.killed(record)
	local awards = 0
	for _ in Awards.reached(progress) do
		awards += 1
	end
	local best: string?, kills = nil, 0
	for gun, count in record.guns or {} do
		if count > kills or count == kills and best and gun < best then
			best, kills = gun, count
		end
	end
	return {
		id = id,
		name = name,
		soldier = soldier,
		level = Quests.level(progress),
		raids = record.raids,
		outs = record.outs,
		enemies = enemies,
		players = players,
		seconds = record.seconds,
		awards = awards,
		most = record.bestKills,
		streak = record.bestStreak,
		gun = best,
		gunKills = kills,
	}
end

return Card
