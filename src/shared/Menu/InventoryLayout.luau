--!strict
-- Where everything on the inventory screen goes, in pixels. Pure: the game
-- draws these boxes, and tools/preview draws the same ones offline.
--
-- Three columns: what you wear around a picture of you, what you carry, and what
-- you are searching. Menu/InventorySheet turns this into something to draw.
local HealthSheet = require("./HealthSheet")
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
	note: string, -- count, rounds or condition
	found: boolean,
	hidden: boolean, -- not examined yet
	needed: boolean, -- for a quest
	key: string?, -- 4 to 9 when it's on a quick key
	slot: boolean, -- worn: it fills a slot instead of cells
}

-- A name with a thin line under it.
export type Heading = { column: Column, x: number, y: number, w: number, text: string, note: string? }

export type Box = { x: number, y: number, w: number, h: number }

-- Only where it is and how big, never what it is.
export type Finding = {
	column: Column,
	x: number,
	y: number,
	w: number,
	h: number,
	time: number, -- seconds it takes
	till: number, -- server time it turns up
}

export type Layout = {
	scale: number,
	cell: number,
	columns: { [Column]: Box },
	content: { [Column]: number }, -- full height, for scrolling
	soldier: Box, -- where you see yourself, behind the slots
	zones: { Zone },
	tiles: { Tile },
	headings: { Heading },
	finding: Finding?, -- what is just being found
	closers: { { column: Column, uid: string, x: number, y: number, w: number, h: number } }, -- shuts an opened bag
	seekers: { Seeker },
}

-- The name of a pocket, rig or bag that wasn't gone through yet: a click there
-- has it searched before the others.
export type Seeker = { column: Column, root: string, uid: string, x: number, y: number, w: number, h: number }

export type Input = {
	width: number,
	height: number,
	map: boolean?, -- only the map is shown
	health: boolean?, -- your soldier with cards on them (Menu/HealthSheet) instead of slots
	lobby: boolean?, -- with the stash, and buttons over it to find things
	scale: number?, -- a small screen shows it bigger than it would fit
	person: Item,
	others: { Item }, -- what is being searched
	opened: { { root: Item, bag: Item } }?, -- bags and cases that are looked into
	scroll: { [Column]: number },
	hidden: ((item: Item) -> boolean)?, -- not examined yet: shows as "?"
	needed: ((item: Item) -> boolean)?, -- for a quest: gets a mark
	keyOf: ((id: string) -> string?)?, -- the quick key it's on
}

local InventoryLayout = {}

-- Everything below is for 1920 x 1080 and scaled from there.
local CELL = 60
local GAP = 8
local TOP, FOOT = 84, 72
local HEAD = 38 -- a heading with the space under it
local SPACE = 22 -- between two sections
local FILTERS = 68 -- the row of buttons over the stash
local HOLDER = { w = 112, h = 121 } -- a rig or bag next to what's in it
local EDGE = 4 -- a column is this much wider than what's in it, for the outlines
local PLACES: { [Column]: { x: number, w: number } } = {
	worn = { x = 36, w = 578 },
	carried = { x = 662, w = 574 },
	other = { x = 1284, w = 601 },
}

local SLOT_NAMES: { [string]: string } = {
	primary = "Primary gun",
	secondary = "Second gun",
	holster = "Sidearm",
	melee = "Melee",
	helmet = "Head",
	headset = "Headset",
	eyes = "Eyes",
	face = "Face",
	armor = "Armor",
	armband = "Armband",
	tag = "Tag",
}

-- Slots in the first column, from its top left.
local WORN_SLOTS: { { slot: Types.Slot, x: number, y: number, w: number, h: number } } = {
	{ slot = "headset", x = 0, y = 0, w = 128, h = 116 },
	{ slot = "eyes", x = 0, y = 124, w = 128, h = 116 },
	{ slot = "armband", x = 0, y = 248, w = 128, h = 116 },
	{ slot = "helmet", x = 450, y = 0, w = 128, h = 116 },
	{ slot = "face", x = 450, y = 124, w = 128, h = 116 },
	{ slot = "armor", x = 450, y = 248, w = 128, h = 164 },
	{ slot = "primary", x = 0, y = 498, w = 578, h = 134 },
	{ slot = "secondary", x = 0, y = 640, w = 578, h = 134 },
	{ slot = "holster", x = 0, y = 782, w = 378, h = 134 },
	{ slot = "melee", x = 386, y = 782, w = 192, h = 134 },
}
local WORN_HEIGHT = 918
local SOLDIER = 486 -- how high the picture of you is, down to the guns

local function title(item: Item): string
	local def = Items.get(item.id)
	if def then
		return def.name
	end
	local names: { [string]: string } = {
		["@crate"] = "Crate",
		["@cupboard"] = "Kitchen cupboard",
		["@linen"] = "Linen cupboard",
		["@dresser"] = "Chest of drawers",
		["@chest"] = "Wooden chest",
		["@longbox"] = "Long chest",
		["@larder"] = "Larder",
		["@cabinet"] = "Living room cabinet",
		["@stove"] = "Stove",
		["@suitcase"] = "Suitcase",
		["@flatcase"] = "Suitcase",
		["@gunbox"] = "Weapon crate",
		["@ammobox"] = "Ammunition box",
		["@medbox"] = "Medical box",
		["@medbag"] = "Medical bag",
		["@toolbox"] = "Toolbox",
		["@toolchest"] = "Tool chest",
		["@desk"] = "Desk",
		["@commode"] = "Chest of drawers",
		["@nightstand"] = "Bedside table",
		["@register"] = "Cash register",
		["@bin"] = "Rubbish bin",
		["@safe"] = "Safe",
		["@jacket"] = "Jacket",
		["@stash_ground"] = "Hidden stash",
		["@ground"] = "On the ground",
		["@person"] = "Body",
	}
	return names[item.id] or "Stash"
end

InventoryLayout.title = title

-- Whether there is more in it to find, also in the bags in it.
function InventoryLayout.searching(root: Item): boolean
	return Inventory.walk(root, function(item)
		return item.searching == true
	end)
end

-- What stands next to the name of pockets, a rig or a bag. Nil when all is found.
local SEARCH, SEARCHING = "Search", "Searching"
InventoryLayout.SEARCH = SEARCH
local function progress(root: Item, holder: Item): string?
	local more = holder.searching == true
	if holder ~= root then
		more = InventoryLayout.searching(holder)
	end
	local at = root.finding and root.finding.holder
	if not more then
		return nil
	end
	local here = at ~= nil and (at == holder.uid or (holder ~= root and Inventory.contains(holder, at)))
	return if here then SEARCHING else SEARCH
end

function InventoryLayout.note(item: Item): string
	local def = Items.get(item.id)
	if def == nil then
		return ""
	end
	if item.tag then
		return `Lv {item.tag.level}`
	elseif def.magazine then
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

-- How much of a stash is in use, "152 / 300".
local function used(root: Item): string?
	if not Inventory.home(root) then
		return nil
	end
	local taken, room = 0, 0
	for _, shape in Roots[root.id].grids do
		room += shape.w * shape.h
	end
	local filled: { { Types.Placed } } = root.grids or {}
	for _, grid in filled do
		for _, placed in grid do
			local w, h = Inventory.size(placed.item, placed.turned)
			taken += w * h
		end
	end
	return `{taken} of {room} used`
end

function InventoryLayout.solve(input: Input): Layout
	local scale = input.scale or math.min(input.width / 1920, input.height / 1080)
	local function px(value: number): number
		return math.floor(value * scale + 0.5)
	end
	local cell, gap = px(CELL), px(GAP)
	local left = math.floor((input.width - 1920 * scale) / 2)
	local top = px(TOP)
	local columns: { [Column]: Box } = {} :: any
	for name, place in PLACES do
		columns[name] = {
			x = left + px(place.x) - EDGE,
			y = top - EDGE,
			w = px(place.w) + EDGE * 2,
			h = input.height - top - px(FOOT) + EDGE,
		}
	end
	if input.lobby then
		columns.other.y += px(FILTERS)
		columns.other.h -= px(FILTERS)
	end
	local layout: Layout = {
		scale = scale,
		cell = cell,
		columns = columns,
		content = {} :: any,
		soldier = {
			x = left + px(PLACES.worn.x),
			y = top - (input.scroll.worn or 0),
			w = px(PLACES.worn.w),
			h = px(if input.health then HealthSheet.SOLDIER else SOLDIER),
		},
		zones = {},
		tiles = {},
		headings = {},
		closers = {},
		seekers = {},
	}

	local function heading(
		column: Column,
		x: number,
		y: number,
		w: number,
		text: string,
		note: string?
	): number
		table.insert(layout.headings, { column = column, x = x, y = y, w = w, text = text, note = note })
		return y + px(HEAD)
	end

	-- The same for something that may have to be searched.
	local function headed(
		column: Column,
		root: Item,
		searched: Item?,
		x: number,
		y: number,
		w: number,
		text: string,
		note: string?
	): number
		local how = if searched then progress(root, searched) else nil
		if searched and how then
			table.insert(
				layout.seekers,
				{ column = column, root = root.uid, uid = searched.uid, x = x, y = y, w = w, h = px(HEAD) }
			)
		end
		return heading(column, x, y, w, text, how or note)
	end

	local function tile(
		column: Column,
		root: Item,
		item: Item,
		x: number,
		y: number,
		w: number,
		h: number,
		turned: boolean,
		inSlot: boolean?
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
				needed = not hidden and input.needed ~= nil and input.needed(item),
				key = if input.keyOf and not hidden then input.keyOf(item.id) else nil,
				name = if hidden then "?" else def.short,
				slot = inSlot == true,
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
			tile(column, root, worn, x, y, w, h, false, true)
		end
	end

	-- A holder's grids next to each other from x, wrapping like pouches on a rig.
	-- Returns where the next thing can start.
	local function grids(
		column: Column,
		root: Item,
		holder: Item,
		x: number,
		y: number,
		rows: number?
	): number
		local box = layout.columns[column]
		local def = Items.get(holder.id)
		local shapes = if Roots[holder.id] then Roots[holder.id].grids else def and def.grids or {}
		local first, right, lowest = x, box.x + box.w, y
		local across = if Roots[holder.id] then Roots[holder.id].across else nil
		local filled: { { Types.Placed } } = holder.grids or {}
		for g, shape in shapes do
			local tall = math.min(shape.h, rows or shape.h)
			local below = across ~= nil and (g - 1) % across == 0
			if x > first and (below or x + shape.w * cell > right) then
				x, y = first, lowest + gap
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

	-- A rig, backpack or secure container, and what's in it next to it.
	local function holder(
		column: Column,
		root: Item,
		name: Types.Slot,
		words: string,
		note: string?,
		y: number
	): number
		local worn = root.parts and root.parts[name]
		local box = layout.columns[column]
		local x, w, h = box.x + EDGE, px(HOLDER.w), px(HOLDER.h)
		y = headed(column, root, worn, x, y, box.w - EDGE * 2, words, note)
		slot(column, root, root, name, x, y, w, h)
		local lowest = y + h
		if worn then
			lowest = math.max(lowest, grids(column, root, worn, x + w + px(10), y))
		end
		return lowest + px(SPACE)
	end

	-- Everything with room in it on a person, one under the other. A body only
	-- shows what it has.
	local function carried(column: Column, root: Item, y: number, own: boolean): number
		local worn: { [string]: Item } = root.parts or {}
		local x = layout.columns[column].x + EDGE
		if own or worn.rig then
			y = holder(column, root, "rig", "Rig", nil, y)
		end
		local below = headed(column, root, root, x, y, px(240), "Pockets")
		if own then
			local at = x + px(280)
			heading(column, at, y, px(294), "Special", "Kept when you die")
			for i, name in Inventory.SPECIAL do
				slot(column, root, root, name, at + (i - 1) * (cell + gap), below, cell, cell)
			end
		end
		-- Everyone who fell has one, and only a body shows it.
		if not own and worn.tag then
			local at = x + px(280)
			heading(column, at, y, px(240), "Tag")
			slot(column, root, root, "tag", at, below, cell, cell)
		end
		y = grids(column, root, root, x, below) + px(SPACE)
		if own or worn.backpack then
			y = holder(column, root, "backpack", "Backpack", nil, y)
		end
		if own then
			y = holder(column, root, "secure", "Secure box", "Kept when you die", y)
		end
		return y
	end

	if input.map then
		layout.content = { worn = 0, carried = 0, other = 0 }
		return layout
	end

	-- Column one: worn.
	local box = layout.columns.worn
	local y = top - (input.scroll.worn or 0)
	for _, place in if input.health then {} else WORN_SLOTS do
		slot(
			"worn",
			input.person,
			input.person,
			place.slot,
			box.x + EDGE + px(place.x),
			y + px(place.y),
			px(place.w),
			px(place.h)
		)
	end
	layout.content.worn = if input.health then 0 else px(WORN_HEIGHT)

	-- Column two: carried.
	local start = top - (input.scroll.carried or 0)
	layout.content.carried = carried("carried", input.person, start, true) - start

	-- Column three: what is being searched.
	box = layout.columns.other
	start = box.y + EDGE - (input.scroll.other or 0)
	y = start
	local x, wide = box.x + EDGE, box.w - EDGE * 2
	local column: Column = "other"
	local opened = input.opened or {}
	for _, open in opened do
		table.insert(
			layout.closers,
			{ column = column, uid = open.bag.uid, x = x, y = y, w = wide, h = px(HEAD) }
		)
		y = heading("other", x, y, wide, title(open.bag), "Close")
		y = grids("other", open.root, open.bag, x, y) + px(SPACE)
	end
	if #input.others == 0 and #opened == 0 then
		heading("other", x, y, wide, "Nothing nearby")
	end
	local piles = 0
	for _, root in input.others do
		piles = if root.id == "@ground" then piles + 1 else 0
		if piles > 1 then
			y -= px(SPACE) - gap * 2 -- one heading for everything that lies around
		else
			-- On a body the pockets and bags say so themselves.
			local more = root.id ~= "@person" and InventoryLayout.searching(root)
			y = heading("other", x, y, wide, title(root), if more then SEARCHING else used(root))
		end
		if root.id == "@person" then
			local w = (wide + gap) / 4
			local i = 0
			for _, place in WORN_SLOTS do
				if root.parts and root.parts[place.slot] then
					slot(
						"other",
						root,
						root,
						place.slot,
						math.floor(x + i % 4 * w),
						y + i // 4 * cell * 2,
						math.floor(w - gap),
						cell * 2 - gap
					)
					i += 1
				end
			end
			if i > 0 then
				y += math.ceil(i / 4) * cell * 2 + px(SPACE) - gap
			end
			y = carried("other", root, y, false)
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
			y = grids("other", root, root, x, y, rows) + px(SPACE)
		end
	end
	layout.content.other = y - start
	for _, root in { input.person, table.unpack(input.others) } do
		local finding = root.finding
		if finding == nil then
			continue
		end
		for _, zone in layout.zones do
			if zone.holder == finding.holder and zone.slot == finding.slot and zone.grid == finding.grid then
				layout.finding = {
					column = zone.column,
					x = zone.x + finding.x * cell,
					y = zone.y + finding.y * cell,
					w = if finding.slot then zone.w else finding.w * cell,
					h = if finding.slot then zone.h else finding.h * cell,
					time = finding.time,
					till = finding.till,
				}
				break
			end
		end
	end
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

-- The opened bag whose name is at a point: a click there shuts it.
function InventoryLayout.closerAt(layout: Layout, x: number, y: number): string?
	for _, closer in layout.closers do
		if reachable(layout, closer, x, y) then
			return closer.uid
		end
	end
	return nil
end

-- The pocket, rig or bag to search whose name is at a point.
function InventoryLayout.seekerAt(layout: Layout, x: number, y: number): Seeker?
	for _, seeker in layout.seekers do
		if reachable(layout, seeker, x, y) then
			return seeker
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
