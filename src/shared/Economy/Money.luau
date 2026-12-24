--!strict
-- Marks are an item, so paying and being paid means moving stacks.
local Inventory = require("../Inventory")
local Items = require("../Items")

type Item = Items.Item

local Money = {}

local MARKS = "marks"

local function stacks(root: Item): { Item }
	local list: { Item } = {}
	Inventory.walk(root, function(item)
		if item.id == MARKS then
			table.insert(list, item)
		end
		return false
	end)
	return list
end

function Money.has(root: Item): number
	local total = 0
	for _, stack in stacks(root) do
		total += Inventory.count(stack)
	end
	return total
end

-- Takes the whole amount, or nothing and returns false.
function Money.take(root: Item, amount: number): boolean
	if amount ~= amount or amount < 0 or Money.has(root) < amount then
		return false
	end
	for _, stack in stacks(root) do
		local part = math.min(amount, Inventory.count(stack))
		amount -= part
		if part == Inventory.count(stack) then
			Inventory.remove(root, stack.uid)
		else
			stack.count = Inventory.count(stack) - part
		end
		if amount <= 0 then
			break
		end
	end
	return true
end

-- Stacks worth this much, not in any inventory yet.
function Money.make(amount: number, newUid: () -> string): { Item }
	local most = (Items.get(MARKS) :: Items.Def).stack
	local list: { Item } = {}
	while amount > 0 do
		local stack = Inventory.new(MARKS, newUid())
		stack.count = math.min(amount, most)
		amount -= Inventory.count(stack)
		table.insert(list, stack)
	end
	return list
end

return Money
