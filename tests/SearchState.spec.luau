--!strict
local Grid = require("../src/shared/Grid")
local SearchState = require("../src/shared/SearchState")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function item(uid: string, defId: string): Types.ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = true }
end

-- bandage 1x1 at (0,0), relay_board 2x1 at (2,0), ar556_sentry 5x2 at (0,1)
local function crate(): Types.GridState
	local g = Grid.new(6, 4)
	T.truthy(Grid.place(g, item("a", "bandage"), { x = 0, y = 0, rotated = false }))
	T.truthy(Grid.place(g, item("b", "relay_board"), { x = 2, y = 0, rotated = false }))
	T.truthy(Grid.place(g, item("c", "ar556_sentry"), { x = 0, y = 1, rotated = false }))
	return g
end

local function near(a: number, b: number, label: string)
	T.truthy(math.abs(a - b) < 1e-9, `{label}: expected {b}, got {a}`)
end

return {
	{
		name = "reveal time grows with size and is capped",
		run = function()
			near(SearchState.revealSeconds(1), 0.6, "1 cell")
			near(SearchState.revealSeconds(2), 0.8, "2 cells")
			near(SearchState.revealSeconds(4), 1.2, "4 cells")
			near(SearchState.revealSeconds(5), 1.4, "5 cells")
			near(SearchState.revealSeconds(10), 1.4, "10 cells (cap)")
		end,
	},
	{
		name = "items reveal one at a time in reading order",
		run = function()
			local g = crate()
			local s = SearchState.new()
			T.eq(SearchState.advance(s, g, 0.5), 0, "nothing before 0.6 s")
			T.eq(SearchState.advance(s, g, 0.1), 1, "bandage at 0.6 s")
			T.truthy(SearchState.isRevealed(s, "a"))
			T.falsy(SearchState.isRevealed(s, "b"))
			T.eq(SearchState.advance(s, g, 0.79), 0, "relay needs 0.8 s")
			T.eq(SearchState.advance(s, g, 0.01), 1, "relay revealed")
			T.eq(SearchState.advance(s, g, 1.3), 0, "rifle needs 1.4 s")
			T.eq(SearchState.advance(s, g, 0.1), 1, "rifle revealed")
			local r, total = SearchState.counts(s, g)
			T.eq(r, 3)
			T.eq(total, 3)
			T.eq(s.progress, 0, "progress resets when done")
		end,
	},
	{
		name = "a long step reveals several items and keeps the remainder",
		run = function()
			local g = crate()
			local s = SearchState.new()
			T.eq(SearchState.advance(s, g, 1.5), 2, "0.6 + 0.8")
			near(s.progress, 0.1, "remainder")
		end,
	},
	{
		name = "view hides unrevealed items without ids",
		run = function()
			local g = crate()
			local s = SearchState.new()
			SearchState.advance(s, g, 0.6)
			local v = SearchState.view(s, g)
			T.truthy(v.entries.a ~= nil, "bandage visible")
			T.eq(v.entries.b, nil, "relay hidden")
			T.eq(#v.hidden, 2)
			local first = v.hidden[1] :: any
			T.eq(first.hidden, true)
			T.eq(first.x, 2)
			T.eq(first.w, 2)
			T.eq(first.h, 1)
			T.eq(first.uid, nil, "no uid")
			T.eq(first.defId, nil, "no defId")
			T.eq(first.item, nil, "no item")
			T.eq(v.hidden[2].w, 5)
		end,
	},
	{
		name = "rotated items report their rotated footprint",
		run = function()
			local g = Grid.new(4, 6)
			T.truthy(Grid.place(g, item("r", "ar556_sentry"), { x = 0, y = 0, rotated = true }))
			local v = SearchState.view(SearchState.new(), g)
			T.eq(v.hidden[1].w, 2)
			T.eq(v.hidden[1].h, 5)
		end,
	},
	{
		name = "placed items are revealed and state is per player",
		run = function()
			local g = crate()
			local mine = SearchState.new()
			local theirs = SearchState.new()
			T.truthy(Grid.place(g, item("d", "bandage"), { x = 5, y = 3, rotated = false }))
			SearchState.reveal(mine, "d")
			local r1 = SearchState.counts(mine, g)
			local r2 = SearchState.counts(theirs, g)
			T.eq(r1, 1)
			T.eq(r2, 0)
			-- The placed item is skipped by the search order.
			SearchState.advance(mine, g, 0.6)
			T.truthy(SearchState.isRevealed(mine, "a"))
		end,
	},
	{
		name = "prune forgets items that left the grid",
		run = function()
			local g = crate()
			local s = SearchState.new()
			SearchState.advance(s, g, 0.6)
			Grid.remove(g, "a")
			SearchState.prune(s, g)
			T.falsy(SearchState.isRevealed(s, "a"))
		end,
	},
}
