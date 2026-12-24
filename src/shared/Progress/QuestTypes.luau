--!strict
-- What a quest is. The quests themselves are in QuestList and Daily.
export type Trader = "quartermaster" | "ilse" | "tinker" | "broker"

export type Sort = "medical" | "food" | "tool" | "valuable" | "key" | "melee" | "magazine"

export type Task =
	-- who: "enemy", "player", or one kind of enemy
	-- zone: only there, an id from Zones
	{
		kind: "kill",
		who: string,
		count: number,
		head: boolean?,
		with: ("melee" | "blast")?,
		zone: string?,
	}
	| { kind: "extract", count: number, exit: string? } -- id in Raid/Extracts
	-- found: in a raid. any: everything of this sort will do, and `item` is only
	-- the picture of it.
	| { kind: "give", item: string, count: number, found: boolean?, any: Sort? }
	| { kind: "place", item: string, spot: string }
	| { kind: "photo", spot: string } -- with the camera from a special slot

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
