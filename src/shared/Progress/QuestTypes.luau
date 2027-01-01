--!strict
-- What a quest is. The quests themselves are in QuestList and Daily.
local Measure = require("../Gunsmith/Measure")
local Sorts = require("../Guns/Sorts")

export type Trader = "quartermaster" | "ilse" | "tinker" | "broker"

export type Sort = "medical" | "food" | "tool" | "valuable" | "key" | "melee" | "magazine"

export type Task =
	-- who: "enemy", "player", "miner", or one kind of enemy
	-- zone: only there, an id from Zones
	{
		kind: "kill",
		who: string,
		count: number,
		head: boolean?,
		with: ("melee" | "blast")?,
		gun: Sorts.Sort?, -- only with this sort of gun
		far: number?, -- metres at least, with a shot
		near: number?, -- metres at most
		quiet: boolean?, -- with a suppressor
		night: boolean?, -- only in the dark
		zone: string?,
		from: string?, -- where you have to be yourself, also from Zones
		once: boolean?, -- all of them in one raid
	}
	| { kind: "extract", count: number, exit: string? } -- id in Raid/Extracts
	-- found: in a raid. any: everything of this sort will do, and `item` is only
	-- the picture of it.
	| { kind: "give", item: string, count: number, found: boolean?, any: Sort? }
	| { kind: "place", item: string, spot: string }
	| { kind: "photo", spot: string } -- with the camera from a special slot
	-- A thing that lies in one spot for whoever has the quest, and for nobody
	-- else. It takes no room, is lost with its finder and counts once it is out.
	-- `item` is what it looks like, `name` what it is.
	| { kind: "fetch", item: string, name: string, spot: string }
	-- A gun built to measure, handed in from the stash. Any of the sort will do
	-- with `sort`; then `item` is only the picture.
	| {
		kind: "build",
		item: string,
		sort: Sorts.Sort?,
		has: { Measure.Kind }?,
		most: { [string]: number }?, -- by name in Measure.Numbers
		least: { [string]: number }?,
	}

export type Reward = {
	xp: number,
	marks: number,
	trust: number, -- with the trader who gave it
	items: { { id: string, count: number } }?,
}

export type Quest = {
	id: string, -- never changes: it is in the saves
	trader: Trader,
	name: string,
	text: { string }, -- what the trader says, one entry per line
	thanks: string?, -- what they say when it's done
	level: number, -- player level it takes
	after: string?, -- a quest that has to be finished first
	also: { string }?, -- more of them, also from other traders
	tasks: { Task },
	reward: Reward,
}

return nil
