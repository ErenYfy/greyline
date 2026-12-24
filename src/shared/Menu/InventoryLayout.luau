--!strict
-- Where everything on the inventory screen goes, in pixels. Pure: the game
-- draws these boxes, and tools/preview draws the same ones offline.
--
-- Three columns: what you wear, what you carry, and what you are searching.
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Roots = require("../Inventory/Roots")
local Types = require("../Items/Types")

type Item = Types.Item

export type Column = "worn" | "carried" | "other"

-- One place that can take items: a slot or a grid.
export type Zone = {
	column: Column,
	root: string, -- uid of the root this belongs to
	holder: string,
	slot: Types.Slot?,
	grid: number?,
	cols: number,
	rows: number,
	x: number,
	y: number,
	w: number,
	h: number,
	label: string?, -- slots: what goes there
}

export type Tile = {
	column: Column,
	root: string,
	item: Item,
	sort: LootRoll.Sort,
	x: number,
	y: number,
	w: number,
	h: number,
	turned: boolean,
	name: string,
	size: number, -- of the letters
	note: string, -- count, rounds or condition
	found: boolean,
	hidden: boolean, -- not examined yet
	key: string?, -- 4 to 9 when it's on a quick key
}

export type Text = {
	column: Column,
	x: number,
	y: number,
	w: number,
	size: number,
	text: string,
	right: string?,
	dim: boolean,
}

export type Layout = {
	scale: number,
	cell: number,
	columns: { [Column]: { x: number, y: number, w: number, h: number } },
	content: { [Column]: number }, -- full height, for scrolling
	zones: { Zone },
	tiles: { Tile },
	texts: { Text },
}

export type Input = {
	width: number,
	height: number,
	person: Item,
	others: { Item }, -- what is being searched
	scroll: { [Column]: number },
	hidden: ((item: Item) -> boolean)?, -- not examined yet: shows as "?"
	keyOf: ((id: string) -> string?)?, -- the quick key it's on
}

local InventoryLayout = {}

local CELL = 52
local GAP = 8
local MARGIN = 48
local WORN, CARRIED, OTHER = 520, 560, 560
local BETWEEN = 44
local TOP = 92

local SLOT_NAMES: { [string]: string } = {
	primary = "PRIMARY",
	secondary = "SECONDARY",
	holster = "SIDEARM",
	melee = "MELEE",
	helmet = "HEAD",
	headset = "EARS",
	eyes = "EYES",
	face = "FACE",
	armor = "BODY ARMOR",
	rig = "RIG",
	backpack = "BACKPACK",
	armband = "ARMBAND",
	secure = "SECURE",
	special1 = "SPECIAL",
	special2 = "SPECIAL",
	special3 = "SPECIAL",
}

-- Slots in the first column, as cells from its top left.
local WORN_SLOTS: { { slot: Types.Slot, x: number, y: number, w: number, h: number } } = {
	{ slot = "headset", x = 0, y = 0, w = 2, h = 2 },
	{ slot = "helmet", x = 2, y = 0, w = 2, h = 2 },
	{ slot = "face", x = 4, y = 0, w = 2, h = 2 },
	{ slot = "eyes", x = 6, y = 0, w = 2, h = 2 },
	{ slot = "armor", x = 0, y = 2, w = 3, h = 3 },
	{ slot = "rig", x = 3, y = 2, w = 3, h = 3 },
	{ slot = "armband", x = 6, y = 2, w = 2, h = 1 },
	{ slot = "melee", x = 6, y = 3, w = 2, h = 2 },
	{ slot = "primary", x = 0, y = 5, w = 8, h = 2 },
	{ slot = "secondary", x = 0, y = 7, w = 8, h = 2 },
	{ slot = "holster", x = 0, y = 9, w = 3, h = 2 },
	{ slot = "backpack", x = 3, y = 9, w = 3, h = 2 },
	{ slot = "secure", x = 6, y = 9, w = 2, h = 2 },
	{ slot = "special1", x = 0, y = 11, w = 2, h = 1 },
	{ slot = "special2", x = 2, y = 11, w = 2, h = 1 },
	{ slot = "special3", x = 4, y = 11, w = 2, h = 1 },
}

local function title(item: Item): string
	local def = Items.get(item.id)
	if def then
		return string.upper(def.name)
	end
	local names: { [string]: string } =
		{ ["@crate"] = "CRATE", ["@ground"] = "ON THE GROUND", ["@person"] = "BODY" }
	return names[item.id] or "EVERYTHING YOU OWN"
end

local function searching(root: Item): boolean
	return Inventory.walk(root, function(item)
		return item.searching == true
	end)
end

function InventoryLayout.note(item: Item): string
	local def = Items.get(item.id)
	if def == nil then
		return ""
	end
	if def.magazine then
		return `{#(item.rounds or {})}/{def.magazine.size}`
	elseif def.gun then
		local mag = item.parts and item.parts.magazine
		local rounds = #(if mag then mag.rounds or {} else item.rounds or {})
			+ (if item.chamber then 1 else 0)
		-- Only a worn gun says so.
		local worn = if (item.durability or 100) < 90
			then ` · {math.floor(item.durability :: number)}%`
			else ""
		return (if mag or def.holds then tostring(rounds) else "NO MAG") .. worn
	elseif def.stack > 1 then
		return tostring(Inventory.count(item))
	elseif def.armor and item.durability then
		return `{math.floor(item.durability)}/{def.armor.durability}`
	elseif def.medical and def.medical.uses > 1 and item.uses then
		return `{item.uses}/{def.medical.uses}`
	end
	return ""
end

function InventoryLayout.solve(input: Input): Layout
	local scale = math.min(input.width / 1920, input.height / 1080)
	local cell = math.floor(CELL * scale + 0.5)
	local gap = math.floor(GAP * scale + 0.5)
	local total = (WORN + CARRIED + OTHER + BETWEEN * 2) * scale
	local left = math.floor((input.width - total) / 2)
	local top = math.floor(TOP * scale)
	local height = input.height - top - math.floor(MARGIN * scale)
	local layout: Layout = {
		scale = scale,
		cell = cell,
		columns = {
			worn = { x = left, y = top, w = WORN * scale, h = height },
			carried = { x = left + (WORN + BETWEEN) * scale, y = top, w = CARRIED * scale, h = height },
			other = {
				x = left + (WORN + CARRIED + BETWEEN * 2) * scale,
				y = top,
				w = OTHER * scale,
				h = height,
			},
		} :: any,
		content = {} :: any,
		zones = {},
		tiles = {},
		texts = {},
	}

	local function text(
		column: Column,
		x: number,
		y: number,
		w: number,
		size: number,
		words: string,
		right: string?,
		dim: boolean
	)
		table.insert(layout.texts, {
			column = column,
			x = x,
			y = y,
			w = w,
			size = math.max(9, math.floor(size * scale)),
			text = words,
			right = right,
			dim = dim,
		})
	end

	local function tile(
		column: Column,
		root: Item,
		item: Item,
		x: number,
		y: number,
		w: number,
		h: number,
		turned: boolean
	)
		local def = Items.get(item.id)
		if def then
			local hidden = input.hidden ~= nil and input.hidden(item)
			table.insert(layout.tiles, {
				column = column,
				root = root.uid,
				item = item,
				sort = LootRoll.sort(def),
				x = x,
				y = y,
				w = w,
				h = h,
				turned = turned,
				hidden = hidden,
				key = if input.keyOf and not hidden then input.keyOf(item.id) else nil,
				name = if hidden then "?" else def.short,
				size = math.max(8, math.floor((if w < cell * 1.5 then 10 else 12) * scale)),
				note = if hidden then "" else InventoryLayout.note(item),
				found = item.found == true,
			})
		end
	end

	local function slot(
		column: Column,
		root: Item,
		holder: Item,
		name: Types.Slot,
		x: number,
		y: number,
		w: number,
		h: number
	)
		table.insert(layout.zones, {
			column = column,
			root = root.uid,
			holder = holder.uid,
			slot = name,
			cols = 1,
			rows = 1,
			x = x,
			y = y,
			w = w,
			h = h,
			label = SLOT_NAMES[name],
		})
		local worn = holder.parts and holder.parts[name]
		if worn then
			tile(column, root, worn, x, y, w, h, false)
		end
	end

	-- A holder's grids next to each other, wrapping like pouches on a rig.
	-- Returns where the next thing can start.
	local function grids(column: Column, root: Item, holder: Item, y: number, rows: number?): number
		local box = layout.columns[column]
		local def = Items.get(holder.id)
		local shapes = if Roots[holder.id] then Roots[holder.id].grids else def and def.grids or {}
		local x, lowest = box.x, y
		local filled: { { Types.Placed } } = holder.grids or {}
		for g, shape in shapes do
			local tall = math.min(shape.h, rows or shape.h)
			if x > box.x and x + shape.w * cell > box.x + box.w then
				x, y = box.x, lowest + gap
			end
			table.insert(layout.zones, {
				column = column,
				root = root.uid,
				holder = holder.uid,
				grid = g,
				cols = shape.w,
				rows = tall,
				x = x,
				y = y,
				w = shape.w * cell,
				h = tall * cell,
			})
			for _, placed in filled[g] or {} do
				local w, h = Inventory.size(placed.item, placed.turned)
				tile(
					column,
					root,
					placed.item,
					x + placed.x * cell,
					y + placed.y * cell,
					w * cell,
					h * cell,
					placed.turned
				)
			end
			lowest = math.max(lowest, y + tall * cell)
			x += shape.w * cell + gap
		end
		return lowest
	end

	local head = math.floor(26 * scale)
	local space = math.floor(18 * scale)

	-- Holders worn on a person, one under the other.
	local function carried(column: Column, root: Item, y: number): number
		local worn: { [string]: Item } = root.parts or {}
		local box = layout.columns[column]
		local sections: { { name: string, holder: Item? } } = {
			{ name = "RIG", holder = worn.rig },
			{ name = "POCKETS", holder = root },
			{ name = "BACKPACK", holder = worn.backpack },
			{ name = "SECURE CONTAINER", holder = worn.secure },
		}
		for _, section in sections do
			local holder = section.holder
			if holder then
				text(column, box.x, y, box.w, 13, section.name, nil, true)
				y = grids(column, root, holder, y + head) + space
			end
		end
		return y
	end

	-- Column one: worn.
	local box = layout.columns.worn
	local y = box.y - (input.scroll.worn or 0)
	for _, place in WORN_SLOTS do
		local w = WORN * scale / 8
		slot(
			"worn",
			input.person,
			input.person,
			place.slot,
			math.floor(box.x + place.x * w),
			math.floor(y + place.y * (w + 4 * scale)),
			math.floor(place.w * w - gap),
			math.floor(place.h * (w + 4 * scale) - gap)
		)
	end
	layout.content.worn = 12 * (WORN * scale / 8 + 4 * scale)

	-- Column two: carried.
	local start = layout.columns.carried.y - (input.scroll.carried or 0)
	layout.content.carried = carried("carried", input.person, start) - start

	-- Column three: what is being searched.
	start = layout.columns.other.y - (input.scroll.other or 0)
	y = start
	box = layout.columns.other
	for _, root in input.others do
		text(
			"other",
			box.x,
			y,
			box.w,
			13,
			title(root) .. (if searching(root) then "  ·  SEARCHING" else ""),
			nil,
			true
		)
		y += head
		if root.id == "@person" then
			local w = box.w / 4
			local i = 0
			for _, place in WORN_SLOTS do
				if root.parts and root.parts[place.slot] then
					slot(
						"other",
						root,
						root,
						place.slot,
						math.floor(box.x + i % 4 * w),
						math.floor(y + i // 4 * cell * 2),
						math.floor(w - gap),
						math.floor(cell * 2 - gap)
					)
					i += 1
				end
			end
			y += math.ceil(i / 4) * cell * 2 + space
			y = carried("other", root, y)
		else
			local rows: number? = nil
			if root.id == "@ground" then
				-- Only as tall as what lies there.
				rows = 1
				local lying: { { Types.Placed } } = root.grids or {}
				for _, placed in lying[1] or {} do
					local _, h = Inventory.size(placed.item, placed.turned)
					rows = math.max(rows :: number, placed.y + h)
				end
			end
			y = grids("other", root, root, y, rows) + space
		end
	end
	layout.content.other = y - start

	local weight = Inventory.weight(input.person)
	local above = math.floor(58 * scale)
	text("worn", layout.columns.worn.x, above, WORN * scale - gap, 20, "GEAR", nil, false)
	text(
		"carried",
		layout.columns.carried.x,
		above,
		CARRIED * scale,
		20,
		"CARRIED",
		string.format("%.1f KG", weight),
		false
	)
	local first = input.others[1]
	local heading = if first == nil
		then "NOTHING NEARBY"
		elseif string.sub(first.id, 1, 6) == "@stash" then "STASH"
		else "SEARCHING"
	text("other", box.x, above, box.w, 20, heading, nil, false)
	return layout
end

local function inside(box: any, x: number, y: number): boolean
	return x >= box.x and y >= box.y and x < box.x + box.w and y < box.y + box.h
end

-- Boxes that are scrolled out of their column can't be touched.
local function reachable(layout: Layout, box: any, x: number, y: number): boolean
	return inside(box, x, y) and inside(layout.columns[box.column :: Column], x, y)
end

function InventoryLayout.tileAt(layout: Layout, x: number, y: number): Tile?
	for i = #layout.tiles, 1, -1 do
		if reachable(layout, layout.tiles[i], x, y) then
			return layout.tiles[i]
		end
	end
	return nil
end

export type Drop = { zone: Zone, target: Inventory.Target }

-- Where an item would land. x and y are its middle, not the mouse.
function InventoryLayout.dropAt(layout: Layout, item: Item, turned: boolean, x: number, y: number): Drop?
	for _, zone in layout.zones do
		if reachable(layout, zone, x, y) then
			if zone.slot then
				return { zone = zone, target = { holder = zone.holder, slot = zone.slot } }
			end
			local w, h = Inventory.size(item, turned)
			local cx = math.floor((x - zone.x) / layout.cell - w / 2 + 0.5)
			local cy = math.floor((y - zone.y) / layout.cell - h / 2 + 0.5)
			return {
				zone = zone,
				target = {
					holder = zone.holder,
					grid = zone.grid :: number,
					x = math.clamp(cx, 0, math.max(0, zone.cols - w)),
					y = math.clamp(cy, 0, math.max(0, zone.rows - h)),
					turned = turned,
				},
			}
		end
	end
	return nil
end

return InventoryLayout
