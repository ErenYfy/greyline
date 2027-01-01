--!strict
-- What a request to the server will do, done right away on the player's own
-- screen, so nothing waits for the connection. The server answers later with what
-- is true (client/InventoryClient). Only what gives the same result there and here.
local Inventory = require("../Inventory")
local Types = require("../Items/Types")

type Item = Types.Item

local Foresee = {}

-- Stands in for the uid the server will give the other half of a stack. Nothing
-- can be asked about it until the real one is there.
Foresee.NEW = "~"

type Roots = { [string]: Item }

local acts: { [string]: (roots: Roots, mine: string, args: { any }) -> string? } = {
	move = function(roots, _, args)
		return Inventory.move(roots[args[1]], args[2], roots[args[3]], args[4], args[5], function()
			return `{Foresee.NEW}{args[2]}`
		end)
	end,
	merge = function(roots, _, args)
		return Inventory.merge(roots[args[1]], args[2], roots[args[3]], args[4], args[5])
	end,
	pick = function(roots, mine, args)
		return Inventory.send(roots[args[1]], args[2], roots[mine])
	end,
	send = function(roots, _, args)
		return Inventory.send(roots[args[1]], args[2], roots[args[3]])
	end,
	empty = function(roots, _, args)
		Inventory.empty(roots[args[1]], args[2], roots[args[3]])
		return nil
	end,
	swap = function(roots, _, args)
		return Inventory.swap(roots[args[1]], args[2], roots[args[3]], args[4], args[5])
	end,
	fit = function(roots, _, args)
		return Inventory.fit(roots[args[1]], args[2], roots[args[3]], args[4], args[5])
	end,
	drop = function(roots, mine, args)
		return if Inventory.remove(roots[mine], args[1]) then nil else "gone"
	end,
}

-- Which inventories it changes, or nil when it can't be told what happens.
function Foresee.touches(roots: Roots, mine: string, name: string, args: { any }): { string }?
	if acts[name] == nil or roots[mine] == nil then
		return nil
	end
	local home = false
	for _, root in roots do
		home = home or Inventory.home(root)
	end
	if name == "fit" and not home then
		return nil -- takes both hands for a while
	elseif name == "drop" then
		return if home then nil else { mine }
	end
	local list = { args[1], if name == "pick" then mine else args[3] }
	for i = 1, 2 do
		if type(list[i]) ~= "string" or roots[list[i]] == nil then
			return nil
		end
	end
	return list
end

-- The inventories as they are after it. These here stay as they are; what
-- changed is a copy.
function Foresee.after(roots: Roots, mine: string, name: string, args: { any }): Roots
	local touched = Foresee.touches(roots, mine, name, args)
	if touched == nil then
		return roots
	end
	local next = table.clone(roots)
	for _, uid in touched do
		if next[uid] == roots[uid] then
			next[uid] = Inventory.copy(roots[uid])
		end
	end
	return if acts[name](next, mine, args) then roots else next
end

return Foresee
