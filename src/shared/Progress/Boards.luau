--!strict
-- The record boards of all players: which there are and what counts on them.
local Quests = require("./Quests")
local Record = require("./Record")

export type Row = { name: string, value: number, me: boolean? }
export type Board = { id: string, name: string, words: string, value: (progress: Quests.Progress) -> number }

local Boards = {}

Boards.ROWS = 15 -- places shown

Boards.list = {
	{
		id = "level",
		name = "Highest level",
		words = "Experience",
		value = function(progress)
			return math.floor(progress.xp)
		end,
	},
	{
		id = "outs",
		name = "Most raids survived",
		words = "Raids",
		value = function(progress)
			return progress.record.outs
		end,
	},
	{
		id = "players",
		name = "Most players killed",
		words = "Kills",
		value = function(progress)
			local _, players = Record.killed(progress.record)
			return players
		end,
	},
} :: { Board }

return Boards
