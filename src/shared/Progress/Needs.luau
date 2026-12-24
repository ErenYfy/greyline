--!strict
-- Which things a player still needs for the quests they are doing, so the
-- inventory can mark them and say what for.
local Inventory = require("../Inventory")
local Quests = require("./Quests")
local Types = require("../Items/Types")

type Item = Types.Item

export type Need = { quest: string, left: number, found: boolean }

local Needs = {}

-- Everything this item would be good for.
function Needs.of(progress: Quests.Progress, item: Item): { Need }
	local needs: { Need } = {}
	for _, quest in Quests.running(progress) do
		for i, task in quest.tasks do
			local left = Quests.needed(task) - (progress.quests[quest.id].counts[i] or 0)
			if left > 0 and Quests.wants(task, item) then
				table.insert(needs, {
					quest = quest.name,
					left = left,
					found = task.kind == "give" and task.found == true,
				})
			end
		end
	end
	return needs
end

-- For a closer look: "For the quest Cold Hands: 3 more".
function Needs.lines(progress: Quests.Progress, item: Item): { string }
	local lines = {}
	for _, need in Needs.of(progress, item) do
		local only = if need.found and not item.found then ", but found in a raid" else ""
		table.insert(lines, `For the quest {need.quest}: {need.left} more{only}`)
	end
	return lines
end

-- Whether a tile gets the mark. Not once enough of them are here already.
function Needs.marked(progress: Quests.Progress, item: Item): boolean
	for _, need in Needs.of(progress, item) do
		if item.found or not need.found then
			return true
		end
	end
	return false
end

-- The same for many tiles, asked again only when the quests changed.
function Needs.marker(progress: Quests.Progress?): (item: Item) -> boolean
	local seen: { [string]: boolean } = {}
	return function(item: Item): boolean
		if progress == nil or Inventory.count(item) < 1 then
			return false
		end
		local key = `{item.id} {item.found == true} {item.uses or ""}`
		if seen[key] == nil then
			seen[key] = Needs.marked(progress, item)
		end
		return seen[key]
	end
end

return Needs
