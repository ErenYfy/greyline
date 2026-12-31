--!strict
-- Quests that ask for a gun built to measure: what they want in words, and
-- whether a gun is it.
local Gunsmith = require("../Gunsmith")
local Inventory = require("../Inventory")
local ItemTypes = require("../Items/Types")
local Items = require("../Items")
local Measure = require("../Gunsmith/Measure")
local Sorts = require("../Guns/Sorts")
local Types = require("./QuestTypes")

type Item = ItemTypes.Item

-- One thing that is asked for. `met` is for the gun it was compared with.
export type Term = { text: string, met: boolean, stat: string? }

local Orders = {}

-- How each number reads, in the order they are told. `stat` is its line on the
-- gunsmith's page.
local NUMBERS: { { id: string, name: string, unit: string, stat: string } } = {
	{ id = "rounds", name = "magazine", unit = " rounds", stat = "Magazine" },
	{ id = "recoil", name = "recoil up", unit = "", stat = "Recoil up" },
	{ id = "aim", name = "time to aim", unit = " ms", stat = "Time to aim" },
	{ id = "spread", name = "spread at 100 m", unit = " cm", stat = "Spread at 100 m" },
	{ id = "speed", name = "bullet speed", unit = " m/s", stat = "Bullet speed" },
	{ id = "noise", name = "noise", unit = " %", stat = "Noise" },
	{ id = "weight", name = "weight", unit = " kg", stat = "Weight" },
}

local KINDS: { [Measure.Kind]: string } = {
	sight = "a sight",
	scope = "a scope",
	suppressor = "a suppressor",
	light = "a light",
	laser = "a laser",
	foregrip = "a foregrip",
}

-- As the gunsmith's page rounds them, so 60 % there is 60 % here.
local function shown(id: string, value: number): number
	local step = if id == "weight" then 0.01 elseif id == "spread" then 0.1 else 1
	return math.floor(value / step + 0.5) * step
end

local function joined(words: { string }): string
	if #words < 2 then
		return words[1] or ""
	end
	return `{table.concat(words, ", ", 1, #words - 1)} and {words[#words]}`
end

-- "a rifle", or the gun's own name.
function Orders.gun(task: Types.Task): string
	if task.kind ~= "build" then
		return ""
	elseif task.sort then
		return `a {Sorts.words[task.sort][1]}`
	end
	local def = Items.get(task.item)
	return `the {if def then def.name else task.item}`
end

local function right(task: any, item: Item): boolean
	return if task.sort then Sorts.of(item.id) == task.sort else item.id == task.item
end

-- Everything it asks for and whether `item` has it.
function Orders.terms(task: Types.Task, item: Item?): { Term }
	local terms: { Term } = {}
	if task.kind ~= "build" then
		return terms
	end
	local numbers = item and Measure.of(item) :: any
	local kinds: { [Measure.Kind]: boolean } = if item then Measure.kinds(item) else {}
	table.insert(terms, { text = Orders.gun(task), met = item ~= nil and right(task, item) })
	for _, kind in task.has or {} do
		table.insert(terms, { text = `with {KINDS[kind]}`, met = kinds[kind] == true })
	end
	for _, number in NUMBERS do
		local most, least = task.most and task.most[number.id], task.least and task.least[number.id]
		local value = if numbers then shown(number.id, numbers[number.id]) else nil
		if most then
			table.insert(terms, {
				text = `{number.name} {most}{number.unit} or less`,
				met = value ~= nil and value <= most + 1e-6,
				stat = number.stat,
			})
		end
		if least then
			table.insert(terms, {
				text = `{number.name} {least}{number.unit} or more`,
				met = value ~= nil and value >= least - 1e-6,
				stat = number.stat,
			})
		end
	end
	return terms
end

function Orders.words(task: Types.Task): string
	if task.kind ~= "build" then
		return ""
	end
	local has, limits = {}, {}
	for _, kind in task.has or {} do
		table.insert(has, KINDS[kind])
	end
	for _, term in Orders.terms(task, nil) do
		if term.stat then
			table.insert(limits, term.text)
		end
	end
	return `Hand in {Orders.gun(task)}`
		.. (if #has > 0 then ` with {joined(has)}` else "")
		.. (if #limits > 0 then `: {table.concat(limits, ", ")}` else "")
end

-- Whether this gun is what was ordered, and fires. Nobody pays for the free start
-- gear.
function Orders.fits(task: Types.Task, item: Item): boolean
	if task.kind ~= "build" or item.issued or not right(task, item) or #Gunsmith.missing(item) > 0 then
		return false
	end
	for _, term in Orders.terms(task, item) do
		if not term.met then
			return false
		end
	end
	return true
end

local function price(item: Item): number
	local total = 0
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		total += if def then def.price * Inventory.count(inner) else 0
		return false
	end)
	return total
end

-- The guns of a stash that will do, the cheapest first. Not one that is worn.
function Orders.all(task: Types.Task, root: Item): { Item }
	local list: { Item }, cost: { [Item]: number } = {}, {}
	local function search(holder: Item)
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				local item = placed.item
				if Orders.fits(task, item) then
					table.insert(list, item)
					cost[item] = price(item)
				end
				search(item)
			end
		end
	end
	search(root)
	table.sort(list, function(a: Item, b: Item): boolean
		return if cost[a] == cost[b] then a.uid < b.uid else cost[a] < cost[b]
	end)
	return list
end

-- The one that goes: the chosen one, or without a choice the cheapest.
function Orders.pick(task: Types.Task, root: Item, uid: string?): Item?
	for _, item in Orders.all(task, root) do
		if uid == nil or item.uid == uid then
			return item
		end
	end
	return nil
end

return Orders
