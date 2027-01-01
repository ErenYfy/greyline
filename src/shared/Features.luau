--!strict
-- Parts of the game that are made but not in it yet. Read them when something is
-- asked, not once at the start: the tests turn them on for themselves.
return {
	-- Quests come back together with the story. Until then nothing gives, counts or
	-- shows one, and what they opened at a trader opens with the level alone. Quests a
	-- player already has stay in the save.
	quests = false,
	-- A tick in the handbook and some experience for the first of each kind brought out
	-- of a raid (Progress/Collection). What is ticked stays in the save.
	collection = true,
}
