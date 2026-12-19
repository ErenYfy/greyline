--!strict
-- Search time for world containers. Pure module (runs under Lune tests).
--
-- Each player has their own search state per container. Items start hidden
-- and are revealed one at a time, top-left first, while the player keeps the
-- container open. Bigger items take longer. Closing the container pauses the
-- search; the time already spent on the current item is kept.

local Items = require("./Items")
local Types = require("./Types")

type GridState = Types.GridState
type GridEntry = Types.GridEntry

export type State = {
	revealed: { [string]: boolean }, -- item uids this player has seen
	progress: number, -- seconds spent on the next hidden item
}

-- What the client gets for an item it has not found yet: only the footprint.
export type Hidden = { hidden: boolean, x: number, y: number, w: number, h: number }

-- A grid as one player sees it: revealed entries plus placeholders.
export type View = {
	width: number,
	height: number,
	entries: { [string]: GridEntry },
	hidden: { Hidden },
}

local BASE_SECONDS = 0.6
local PER_EXTRA_CELL = 0.2
local MAX_SECONDS = 1.4

local SearchState = {}

SearchState.BASE_SECONDS = BASE_SECONDS
SearchState.MAX_SECONDS = MAX_SECONDS

function SearchState.new(): State
	return { revealed = {}, progress = 0 }
end

local function footprint(entry: GridEntry): (number, number)
	local def = Items.get(entry.item.defId)
	local w = if def then def.width else 1
	local h = if def then def.height else 1
	if entry.placement.rotated then
		return h, w
	end
	return w, h
end

-- Seconds to reveal an item of this many cells.
function SearchState.revealSeconds(cells: number): number
	return math.min(MAX_SECONDS, BASE_SECONDS + PER_EXTRA_CELL * math.max(0, cells - 1))
end

function SearchState.isRevealed(state: State, uid: string): boolean
	return state.revealed[uid] == true
end

function SearchState.reveal(state: State, uid: string)
	state.revealed[uid] = true
end

-- The next hidden entry in reading order (top row first, then left to right).
function SearchState.nextHidden(state: State, grid: GridState): (string?, GridEntry?)
	local bestUid: string? = nil
	local best: GridEntry? = nil
	for uid, entry in grid.entries do
		if not state.revealed[uid] then
			local p = entry.placement
			local b = best
			if
				b == nil
				or p.y < b.placement.y
				or (p.y == b.placement.y and p.x < b.placement.x)
				or (p.y == b.placement.y and p.x == b.placement.x and uid < (bestUid :: string))
			then
				bestUid, best = uid, entry
			end
		end
	end
	return bestUid, best
end

-- Spend `dt` seconds searching. Returns how many items were revealed.
function SearchState.advance(state: State, grid: GridState, dt: number): number
	local count = 0
	state.progress += math.max(0, dt)
	while true do
		local uid, entry = SearchState.nextHidden(state, grid)
		if uid == nil or entry == nil then
			state.progress = 0
			return count
		end
		local w, h = footprint(entry)
		local need = SearchState.revealSeconds(w * h)
		if state.progress < need then
			return count
		end
		state.progress -= need
		state.revealed[uid] = true
		count += 1
	end
end

-- (revealed, total) items currently in the grid for this player.
function SearchState.counts(state: State, grid: GridState): (number, number)
	local revealed, total = 0, 0
	for uid in grid.entries do
		total += 1
		if state.revealed[uid] then
			revealed += 1
		end
	end
	return revealed, total
end

-- Forget items that have left the grid (keeps the set small on busy containers).
function SearchState.prune(state: State, grid: GridState)
	for uid in state.revealed do
		if grid.entries[uid] == nil then
			state.revealed[uid] = nil
		end
	end
end

-- The grid as this player may see it. Hidden items carry no uid or item id.
function SearchState.view(state: State, grid: GridState): View
	local entries: { [string]: GridEntry } = {}
	local hidden: { Hidden } = {}
	for uid, entry in grid.entries do
		if state.revealed[uid] then
			entries[uid] = entry
		else
			local w, h = footprint(entry)
			table.insert(
				hidden,
				{ hidden = true, x = entry.placement.x, y = entry.placement.y, w = w, h = h }
			)
		end
	end
	-- Stable order so the placeholder list itself says nothing about uids.
	table.sort(hidden, function(a: Hidden, b: Hidden): boolean
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	end)
	return { width = grid.width, height = grid.height, entries = entries, hidden = hidden }
end

return table.freeze(SearchState)
