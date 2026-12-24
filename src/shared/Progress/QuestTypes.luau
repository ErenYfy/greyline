--!strict
-- What a quest is. The quests themselves are in QuestList and Daily.
export type Trader = "quartermaster" | "ilse" | "tinker" | "broker"

export type Task =
	-- who: "enemy", "player", or one kind of enemy
	{ kind: "kill", who: string, count: number, head: boolean?, with: ("melee" | "blast")? }
	| { kind: "extract", count: number, exit: string? } -- id in Raid/Extracts
	| { kind: "give", item: string, count: number, found: boolean? } -- found: in a raid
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
	level: number, -- player level it takes
	after: string?, -- a quest that has to be finished first
	tasks: { Task },
	reward: Reward,
}

return nil
