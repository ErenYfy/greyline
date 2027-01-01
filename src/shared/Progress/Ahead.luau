--!strict
-- What the next levels bring, so there is always something to look forward to.
local Market = require("../Economy/Market")
local People = require("../Traders/People")

local Ahead = {}

export type Next = { level: number, text: string }

-- The next level that opens something, or nil when all of it is open.
function Ahead.after(level: number): Next?
	local best: number?, names = nil, {}
	local function add(at: number, name: string)
		if at <= level or (best and at > best) then
			return
		elseif at ~= best then
			best, names = at, {}
		end
		table.insert(names, name)
	end
	add(Market.LEVEL, "trade with other players")
	for _, trader in People.list do
		for _, at in trader.player do
			add(at, `more from {string.gsub(trader.name, "^The ", "the ")}`)
		end
	end
	return if best then { level = best, text = `Level {best}: {table.concat(names, ", ")}` } else nil
end

return Ahead
