--!strict
-- What the next levels bring, so there is always something to look forward to.
local Market = require("../Economy/Market")
local People = require("../Traders/People")

local Ahead = {}

-- Who has more then, and from which of their own levels. Without a trader it's the market.
export type Opens = { trader: string?, level: number? }
export type Next = { level: number, text: string, opens: { Opens } }

-- The next level that opens something, or nil when all of it is open.
function Ahead.after(level: number): Next?
	local best: number?, names, opens: { Opens } = nil, {}, {}
	local function add(at: number, name: string, what: Opens)
		if at <= level or (best and at > best) then
			return
		elseif at ~= best then
			best, names, opens = at, {}, {}
		end
		table.insert(names, name)
		table.insert(opens, what)
	end
	add(Market.LEVEL, "trade with other players", {})
	for _, trader in People.list do
		for i, at in trader.player do
			add(
				at,
				`more from {string.gsub(trader.name, "^The ", "the ")}`,
				{ trader = trader.id, level = i }
			)
		end
	end
	return if best
		then { level = best, text = `Level {best}: {table.concat(names, ", ")}`, opens = opens }
		else nil
end

return Ahead
