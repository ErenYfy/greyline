--!strict
-- What a thing is good for besides selling it: which traders take it in a swap,
-- what can be made from it and which stations it builds. For a closer look.
local Features = require("../Features")
local Here = require("../Map/Here")
local Items = require("../Items")
local People = require("../Traders/People")
local Rooms = require("../Hideout/Rooms")
local There = require("../Items/There")
local Traders = require("../Traders")

local SHOWN = 2 -- of each sort; the rest is only counted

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

-- Whether what comes out of it is good for anything now.
local function wanted(id: string): boolean
	local def = Items.get(id)
	return def ~= nil and There.is(def)
end

local function all(): Index
	local uses: Index = {}
	local function lay(index: Index, before: string)
		for id, words in index do
			note(uses, id, before .. short(words))
		end
	end
	for _, trader in Traders.list do
		local swaps: Index = {}
		for _, swap in People.swaps do
			for _, want in if swap.trader == trader.id and wanted(swap.gives.id) then swap.wants else {} do
				note(swaps, want.id, name(swap.gives.id))
			end
		end
		lay(swaps, `{trader.name} swaps it for `)
	end
	local made: Index, builds: Index = {}, {}
	for _, recipe in Rooms.recipes do
		for _, need in if wanted(recipe.gives.id) then recipe.needs else {} do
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
	return uses
end

local known: Index, knownFor = {}, ""

local Uses = {}

function Uses.lines(id: string): { string }
	local now = `{Here.version} {Features.quests}`
	if now ~= knownFor then
		known, knownFor = all(), now
	end
	return known[id] or {}
end

return Uses
