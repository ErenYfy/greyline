--!strict
-- What a thing is good for besides selling it: which traders take it in a swap,
-- what can be made from it and which stations it builds. For a closer look.
local Items = require("../Items")
local People = require("../Traders/People")
local Rooms = require("../Hideout/Rooms")
local Traders = require("../Traders")

local SHOWN = 2 -- of each sort; the rest is only counted

local uses: { [string]: { string } } = {}

local function short(words: { string }): string
	local more = #words - SHOWN
	return table.concat(words, ", ", 1, math.min(#words, SHOWN))
		.. (if more > 0 then ` and {more} more` else "")
end

local function name(id: string): string
	local def = Items.get(id)
	return if def then def.short else id
end

-- Item to what it is for, each thing once.
type Index = { [string]: { string } }

local function note(index: Index, id: string, what: string)
	local list = index[id] or {}
	if table.find(list, what) == nil then
		table.insert(list, what)
	end
	index[id] = list
end

local function lay(index: Index, before: string)
	for id, words in index do
		local lines = uses[id] or {}
		table.insert(lines, before .. short(words))
		uses[id] = lines
	end
end

local swaps: { [string]: Index } = {}
for _, trader in Traders.list do
	swaps[trader.id] = {}
end
for _, swap in People.swaps do
	for _, want in swap.wants do
		note(swaps[swap.trader], want.id, name(swap.gives.id))
	end
end
for _, trader in Traders.list do
	lay(swaps[trader.id], `{trader.name} swaps it for `)
end

local made: Index, builds: Index = {}, {}
for _, recipe in Rooms.recipes do
	for _, need in recipe.needs do
		note(made, need.id, name(recipe.gives.id))
	end
end
for _, room in Rooms.list do
	for _, step in room.steps do
		for _, need in step.goods do
			note(builds, need.id, room.name)
		end
	end
end
lay(made, "Makes ")
lay(builds, "Builds ")

local Uses = {}

function Uses.lines(id: string): { string }
	return uses[id] or {}
end

return Uses
