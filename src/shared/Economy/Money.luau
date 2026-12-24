--!strict
-- Marks are an item, so paying and being paid means moving stacks.
local Deals = require("../Traders/Deals")
local Inventory = require("../Inventory")
local Items = require("../Items")

type Item = Items.Item

local Money = {}

local MARKS = "marks"

function Money.has(root: Item): number
	return Deals.has(root, MARKS)
end

-- Takes the whole amount, or nothing and returns false.
function Money.take(root: Item, amount: number): boolean
	return Deals.pay(root, MARKS, amount)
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
