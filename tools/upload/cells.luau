--!strict
-- How many cells of the stash every item is long, for the size of its picture:
--
--   lune run tools/upload/cells.luau
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Items = harness.shared("Items")

local cells: { [string]: number } = {}
for _, def in Items.list do
	cells[def.id] = math.max(def.size.w, def.size.h)
end
print(serde.encode("json", cells))
