--!strict
-- What a player is looking for besides quests: kinds they put on their own
-- list, and what the next level of every station in the hideout still takes.
local Deals = require("../Traders/Deals")
local Hideout = require("../Hideout")
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item
export type List = { string } -- item ids
export type Missing = { [string]: number } -- how many of each kind the hideout still takes

local Wanted = {}

Wanted.MOST = 40

-- Puts a kind on the list or takes it off again. False when that can't be.
function Wanted.toggle(list: List, id: string): boolean
	local at = table.find(list, id)
	if at then
		table.remove(list, at)
		return true
	end
	local def = Items.get(id)
	if def == nil or def.money or #list >= Wanted.MOST then
		return false
	end
	table.insert(list, id)
	return true
end

-- What those levels take in all.
function Wanted.takes(state: Hideout.State): Missing
	local missing: Missing = {}
	for _, room in Hideout.list do
		-- What is being built is paid for.
		local step = if state.work[room.id] then nil else Hideout.next(state, room.id)
		for _, need in if step then step.goods else {} do
			missing[need.id] = (missing[need.id] or 0) + need.count
		end
	end
	return missing
end

-- And without what is in the stash already.
function Wanted.missing(state: Hideout.State, stash: Item): Missing
	local missing = Wanted.takes(state)
	for id, count in missing do
		local left = count - Deals.has(stash, id)
		missing[id] = if left > 0 then left else nil
	end
	return missing
end

-- For a closer look.
function Wanted.lines(list: List, missing: Missing, id: string): { string }
	local lines = {}
	if missing[id] then
		table.insert(lines, `For your hideout: {missing[id]} more`)
	end
	if table.find(list, id) then
		table.insert(lines, "On your wanted list")
	end
	return lines
end

return Wanted
