--!strict
-- Tetris-style grid inventory logic. Pure and deterministic so the server can
-- validate every move, and so it can be unit tested under Lune.
-- The client may use the same module to preview moves, but the server's answer wins.

local Items = require("./Items")
local Types = require("./Types")

type GridState = Types.GridState
type GridEntry = Types.GridEntry
type ItemInstance = Types.ItemInstance
type Placement = Types.Placement

local Grid = {}

function Grid.new(width: number, height: number): GridState
	assert(width >= 1 and height >= 1, "grid must be at least 1x1")
	return { width = width, height = height, entries = {} }
end

-- Footprint of an item in cells, after rotation.
function Grid.footprint(defId: string, rotated: boolean): (number, number)
	local def = Items.getOrError(defId)
	if rotated then
		return def.height, def.width
	end
	return def.width, def.height
end

local function overlaps(
	ax: number,
	ay: number,
	aw: number,
	ah: number,
	bx: number,
	by: number,
	bw: number,
	bh: number
): boolean
	return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah
end

-- Whether `defId` fits at `placement`. `ignoreUid` lets an item be tested
-- against its own old spot when moving inside the same grid.
function Grid.canPlace(grid: GridState, defId: string, placement: Placement, ignoreUid: string?): boolean
	local w, h = Grid.footprint(defId, placement.rotated)
	local x, y = placement.x, placement.y
	if x ~= math.floor(x) or y ~= math.floor(y) then
		return false
	end
	if x < 0 or y < 0 or x + w > grid.width or y + h > grid.height then
		return false
	end
	for uid, entry in grid.entries do
		if uid ~= ignoreUid then
			local ew, eh = Grid.footprint(entry.item.defId, entry.placement.rotated)
			if overlaps(x, y, w, h, entry.placement.x, entry.placement.y, ew, eh) then
				return false
			end
		end
	end
	return true
end

function Grid.place(grid: GridState, item: ItemInstance, placement: Placement): boolean
	if grid.entries[item.uid] ~= nil then
		return false
	end
	if not Grid.canPlace(grid, item.defId, placement) then
		return false
	end
	grid.entries[item.uid] = {
		item = item,
		placement = { x = placement.x, y = placement.y, rotated = placement.rotated },
	}
	return true
end

function Grid.remove(grid: GridState, uid: string): ItemInstance?
	local entry = grid.entries[uid]
	if entry == nil then
		return nil
	end
	grid.entries[uid] = nil
	return entry.item
end

function Grid.move(grid: GridState, uid: string, placement: Placement): boolean
	local entry = grid.entries[uid]
	if entry == nil then
		return false
	end
	if not Grid.canPlace(grid, entry.item.defId, placement, uid) then
		return false
	end
	entry.placement = { x = placement.x, y = placement.y, rotated = placement.rotated }
	return true
end

-- First free spot scanning rows top to bottom, trying unrotated then rotated.
function Grid.findSpace(grid: GridState, defId: string): Placement?
	for y = 0, grid.height - 1 do
		for x = 0, grid.width - 1 do
			for _, rotated in { false, true } do
				local p: Placement = { x = x, y = y, rotated = rotated }
				if Grid.canPlace(grid, defId, p) then
					return p
				end
			end
		end
	end
	return nil
end

-- Place an item at the first free spot. Returns the placement or nil if full.
function Grid.autoPlace(grid: GridState, item: ItemInstance): Placement?
	local p = Grid.findSpace(grid, item.defId)
	if p ~= nil and Grid.place(grid, item, p) then
		return p
	end
	return nil
end

function Grid.count(grid: GridState): number
	local n = 0
	for _ in grid.entries do
		n += 1
	end
	return n
end

-- Grow or shrink a grid (stash upgrades). Fails if an item would fall outside.
function Grid.resize(grid: GridState, width: number, height: number): boolean
	for _, entry in grid.entries do
		local w, h = Grid.footprint(entry.item.defId, entry.placement.rotated)
		if entry.placement.x + w > width or entry.placement.y + h > height then
			return false
		end
	end
	grid.width = width
	grid.height = height
	return true
end

return table.freeze(Grid)
