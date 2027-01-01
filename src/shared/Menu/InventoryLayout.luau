--!strict
-- Where everything on the inventory screen goes, in pixels. Pure: the game
-- draws these boxes, and tools/preview draws the same ones offline.
--
-- Three columns: what you wear around a picture of you, what you carry, and what
-- you are searching. Menu/InventorySheet turns this into something to draw. With
-- your health on it there are two: your body, and what heals (Menu/HealthSheet).
local HealthSheet = require("./HealthSheet")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Labels = require("../Inventory/Labels")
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
	like: string?, -- and an item that does
	unseen: ("now" | "later" | "same")?, -- not all of it is known: it is being searched
	-- now or waits for that. "same" for its other pouches.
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
	wanted: boolean, -- for the hideout or your own list
	key: string?, -- 4 to 9 when it's on a quick key
	label: string?, -- what its owner wrote on it, instead of the name
	locked: boolean?,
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
	edge: number, -- where the page starts from the left
	columns: { [Column]: Box },
	content: { [Column]: number }, -- full height, for scrolling
	soldier: Box, -- where you see yourself, behind the slots
	stats: Box, -- how you are, at your feet
	zones: { Zone },
	tiles: { Tile },
	headings: { Heading },
	finding: Finding?, -- what is just being found
	closers: { { column: Column, uid: string, x: number, y: number, w: number, h: number } }, -- shuts an opened bag
	empties: Place?, -- the name of my backpack, when a click puts all of it in the stash
	remedies: { HealthSheet.Remedy }?, -- what heals, only with your health
	seekers: { Seeker },
}

export type Place = { column: Column, x: number, y: number, w: number, h: number }

-- The name of a pocket, rig or bag that wasn't gone through yet: a click there
-- has it searched before the others.
export type Seeker = { column: Column, root: string, uid: string, x: number, y: number, w: number, h: number }

export type Input = {
	width: number,
	height: number,
	map: boolean?, -- only the map is shown
	health: boolean?, -- your body and what heals it instead of your gear
	lobby: boolean?, -- with the stash, and buttons over it to find things
	scale: number?, -- a small screen shows it bigger than it would fit
	person: Item,
	others: { Item }, -- what is being searched
	opened: { { root: Item, bag: Item } }?, -- bags and cases that are looked into
	scroll: { [Column]: number },
	hidden: ((item: Item) -> boolean)?, -- not examined yet: shows as "?"
	needed: ((item: Item) -> boolean)?, -- for a quest: gets a mark
	wanted: ((item: Item) -> boolean)?, -- for the hideout or your own list: a paler one
	keyOf: ((id: string) -> string?)?, -- the quick key it's on
	alone: Box?, -- only what is in the first of `others`, here
	set: boolean?, -- a gear set (Menu/SetsLayout): nothing in the third column, nor what is never lost
}

local InventoryLayout = {}

-- Everything below is for 1920 x 1080 and scaled from there.
local CELL = 60
local GAP = 8
local TOP, FOOT = 84, 72
local HEAD = 35 -- a heading with the space under it
local SPACE = 22 -- between two sections
local EMPTIES = 150 -- the button that empties the backpack
local NOTED = 294 -- how wide a heading with a note is
local HOLDER = 120 -- a rig or bag next to what's in it, two cells
local EDGE = 4 -- a column is this much wider than what's in it, for the outlines
local PLACES: { [Column]: { x: number, w: number } } = {
	worn = { x = 36, w = 578 },
	carried = { x = 662, w = 574 },
	other = { x = 1284, w = 601 },
}
-- On a wider screen the stash stays at its right edge, and the other two share
-- what is left: up to this much, and this part of it for what you wear.
local WIDER, MINE = 420, 0.5

local SLOT_NAMES: { [string]: string } = {
	primary = "First gun",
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

-- What everybody knows of each kind, for its outline in an empty slot.
local LIKE: { [string]: string } = {
	primary = "ar556_sentry",
	secondary = "m12_harrow",
	holster = "p9_warden",
	melee = "melee_k4",
	helmet = "helmet_varrow_hc",
	headset = "headset_strake_freeman",
	eyes = "eyes_ostrin_roamer",
	face = "face_strake_m50",
	armor = "carrier_lpv2",
	armband = "armband_white",
	rig = "rig_grimwald_harrier",
	backpack = "daypack",
	secure = "secure_box_s",
}
InventoryLayout.LIKE = LIKE

-- Slots in the first column, from its top left. `right` counts from its right
-- edge; one without a width goes all the way there.
local WORN_SLOTS: { { slot: Types.Slot, x: number?, right: number?, y: number, w: number?, h: number } } = {
	{ slot = "headset", x = 0, y = 0, w = 132, h = 132 },
	{ slot = "eyes", x = 0, y = 140, w = 132, h = 132 },
	{ slot = "armband", x = 0, y = 280, w = 132, h = 132 },
	{ slot = "helmet", right = 0, y = 0, w = 132, h = 116 },
	{ slot = "face", right = 0, y = 124, w = 132, h = 116 },
	{ slot = "armor", right = 0, y = 248, w = 132, h = 164 },
	{ slot = "primary", x = 0, y = 556, h = 116 },
	{ slot = "secondary", x = 0, y = 680, h = 116 },
	{ slot = "holster", x = 0, y = 804, w = 372, h = 116 },
	{ slot = "melee", x = 380, y = 804, h = 116 },
}
local WORN_HEIGHT = 920
local SOLDIER = 482 -- how high the picture of you is, down to the numbers
local STATS = { y = 484, h = 56 }
-- On a body: guns take the place of two.
local LONG: { [string]: boolean } = { primary = true, secondary = true, holster = true }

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
		["@ammobox"] = "Ammo box",
		["@stowage"] = "Stowage box",
		["@medbox"] = "Medical box",
		["@medbag"] = "Medical bag",
		["@toolbox"] = "Toolbox",
		["@toolchest"] = "Tool chest",
		["@desk"] = "Desk",
		["@commode"] = "Chest of drawers",
		["@nightstand"] = "Bedside table",
		["@register"] = "Cash register",
		["@bin"] = "Trash can",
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
InventoryLayout.EMPTY = "All to the stash"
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
	elseif def.pack then -- a shut box: how many are in it
		return tostring(def.pack.count)
	elseif def.stack > 1 then
		return tostring(Inventory.count(item))
	elseif def.armor and item.durability then
		return `{math.floor(item.durability)}/{def.armor.durability}`
	elseif def.medical and def.medical.uses > 1 and item.uses then
		return `{item.uses}/{def.medical.uses}`
	end
	return ""
end

-- How much room is left in a stash.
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
	return `{room - taken} of {room} free`
end

local REMEDY, BETWEEN = 100, 8 -- a line of what heals, and free under it
-- The most urgent first, then what only fills you up again.
local URGENT: { Types.Trouble } = { "heavyBleed", "lightBleed", "destroyed", "fracture", "pain" }

local function urgency(def: Types.Def): number
	for i, trouble in URGENT do
		if def.medical and not def.medical.heals and table.find(def.medical.fixes, trouble) then
			return i
		end
	end
	return if def.medical then 0 else #URGENT + 1
end

type Found = { remedy: HealthSheet.Remedy, first: number, key: string }

-- The page with your health: your body with everything about it, and what heals
-- on the right. It gets by with less width than your gear.
local function health(input: Input, scale: number): Layout
	local function px(value: number): number
		return math.floor(value * scale + 0.5)
	end
	local span = math.clamp(input.width / scale, HealthSheet.LEAST, 1920 + WIDER)
	local left, top = math.floor((input.width - span * scale) / 2), px(TOP)
	local wide = px(430 + (span - HealthSheet.LEAST) * 0.24)
	local edge, h = left + px(PLACES.worn.x), input.height - top - px(FOOT)
	local x = left + math.floor(span * scale) - px(PLACES.worn.x) - wide
	local body: Box = { x = edge, y = top, w = x - edge - px(36), h = h }
	local at = HealthSheet.places(body.w, body.h, scale)
	local tall = math.floor((at.bottom - at.top) / (HealthSheet.BOTTOM - HealthSheet.TOP))
	local layout: Layout = {
		scale = scale,
		cell = px(CELL),
		edge = edge,
		columns = {
			worn = { x = body.x - 1, y = top - 1, w = body.w + 2, h = h + 2 },
			carried = { x = x, y = top, w = 0, h = 0 },
			other = { x = x - 1, y = top - 1, w = wide + 2, h = h + 2 },
		},
		content = { worn = 0, carried = 0, other = 0 },
		soldier = {
			x = body.x + at.x,
			y = top + at.top - math.floor(tall * HealthSheet.TOP),
			w = at.w,
			h = tall,
		},
		stats = { x = body.x + at.x, y = top + h - px(STATS.h), w = at.w, h = px(STATS.h) },
		zones = {},
		tiles = {},
		headings = {},
		closers = {},
		seekers = {},
	}
	local remedies: { HealthSheet.Remedy } = {}
	layout.remedies = remedies
	local start = top - (input.scroll.other or 0)
	local y = start

	local function part(root: Item, own: boolean, food: boolean, text: string, none: string?)
		local found: { [string]: HealthSheet.Remedy } = {}
		local list: { Found } = {}
		Inventory.walk(root, function(item)
			local def = Items.get(item.id)
			if
				def
				and (if food then def.food else def.medical)
				and not (input.hidden and input.hidden(item))
			then
				local key = `{item.id} {item.uses}`
				local same = found[key]
				if same then
					same.count += 1
				else
					same = {
						item = item,
						count = 1,
						own = own,
						x = x,
						y = 0,
						w = wide,
						h = px(REMEDY),
						note = InventoryLayout.note(item),
					}
					found[key] = same
					table.insert(list, { remedy = same, first = urgency(def), key = key })
				end
			end
			return false
		end)
		if #list == 0 and none == nil then
			return
		end
		table.insert(
			layout.headings,
			{
				column = "other",
				x = x,
				y = y,
				w = wide,
				text = text,
				note = if #list == 0 then none else nil,
			} :: Heading
		)
		y += px(HEAD)
		table.sort(list, function(a: Found, b: Found)
			return if a.first == b.first then a.key < b.key else a.first < b.first
		end)
		for _, one in list do
			local item = one.remedy.item
			local def = Items.get(item.id) :: Types.Def
			one.remedy.y = y
			table.insert(remedies, one.remedy)
			table.insert(
				layout.tiles,
				{
					column = "other",
					root = root.uid,
					item = item,
					sort = LootRoll.sort(def),
					x = x,
					y = y,
					w = wide,
					h = px(REMEDY),
					turned = false,
					name = def.short,
					note = one.remedy.note,
					found = false,
					hidden = false,
					needed = false,
					slot = false,
				} :: Tile
			)
			y += px(REMEDY + BETWEEN)
		end
		y += px(SPACE - BETWEEN)
	end

	if input.lobby then
		part(input.person, true, false, "Medicine you take with you", "None")
		if input.others[1] then
			part(input.others[1], false, false, "Medicine in your stash", "None")
		end
	else
		part(input.person, true, false, "What you carry that heals", "Nothing")
		part(input.person, true, true, "Food and drink")
	end
	layout.content.other = y - px(SPACE) - start
	return layout
end

function InventoryLayout.solve(input: Input): Layout
	local scale = input.scale or math.min(input.width / 1920, input.height / 1080)
	if input.health then
		return health(input, scale)
	end
	local function px(value: number): number
		return math.floor(value * scale + 0.5)
	end
	local cell, gap = px(CELL), px(GAP)
	local wider = math.clamp(input.width / scale - 1920, 0, WIDER)
	local left = math.floor((input.width - (1920 + wider) * scale) / 2)
	local top = px(TOP)
	local columns: { [Column]: Box } = {} :: any
	local places = table.clone(PLACES)
	places.worn = { x = PLACES.worn.x, w = PLACES.worn.w + wider * MINE }
	places.carried = { x = PLACES.carried.x + wider * MINE, w = PLACES.carried.w + wider * (1 - MINE) }
	places.other = { x = PLACES.other.x + wider, w = PLACES.other.w }
	for name, place in places do
		columns[name] = {
			x = left + px(place.x) - EDGE,
			y = top - EDGE,
			w = px(place.w) + EDGE * 2,
			h = input.height - top - px(FOOT) + EDGE,
		}
	end
	local layout: Layout = {
		scale = scale,
		cell = cell,
		edge = left + px(PLACES.worn.x),
		columns = columns,
		content = {} :: any,
		soldier = {
			x = left + px(PLACES.worn.x),
			y = top - (input.scroll.worn or 0),
			w = px(places.worn.w),
			h = px(SOLDIER),
		},
		stats = {
			x = left + px(PLACES.worn.x),
			y = top - (input.scroll.worn or 0) + px(STATS.y),
			w = px(places.worn.w),
			h = px(STATS.h),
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
				wanted = not hidden and input.wanted ~= nil and input.wanted(item),
				key = if input.keyOf and not hidden then input.keyOf(item.id) else nil,
				name = if hidden then "?" else def.short,
				label = if hidden then nil else Labels.of(item),
				locked = item.locked,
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
			like = LIKE[name],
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
		local now = root.finding ~= nil and root.finding.holder == holder.uid
		local asks = not now -- one of them has the button, one where nothing lies yet
		for g, shape in shapes do
			local tall = math.min(shape.h, rows or shape.h)
			local below = across ~= nil and (g - 1) % across == 0
			if x > first and (below or x + shape.w * cell > right) then
				x, y = first, lowest + gap
			end
			local unseen: ("now" | "later" | "same")? = nil
			if holder.searching then
				unseen = if now then "now" elseif asks and #(filled[g] or {}) == 0 then "later" else "same"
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
				unseen = unseen,
			})
			if unseen == "later" then
				asks = false
				table.insert(layout.seekers, {
					column = column,
					root = root.uid,
					uid = holder.uid,
					x = x,
					y = y,
					w = shape.w * cell,
					h = tall * cell,
				})
			end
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
		local x, w, h = box.x + EDGE, px(HOLDER), px(HOLDER)
		-- What is said about it stands near it, not at the far end of a wide column.
		local across = box.w - EDGE * 2
		y = headed(
			column,
			root,
			worn,
			x,
			y,
			if note then math.min(across, px(NOTED)) else across,
			words,
			note
		)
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
		if own and not input.set then
			local at = x + px(280)
			heading(column, at, y, px(NOTED), "Special", "Kept when you die")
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
			local home = own and not input.set and input.others[1] and Inventory.home(input.others[1])
			local bag: Item? = worn.backpack
			if home and bag ~= nil and not Inventory.bare(bag) then
				layout.empties = {
					column = column,
					x = x + px(NOTED - EMPTIES),
					y = y - px(4),
					w = px(EMPTIES),
					h = px(HEAD) - 1,
				}
			end
			y = holder(column, root, "backpack", "Backpack", nil, y)
		end
		if own and not input.set then
			y = holder(column, root, "secure", "Secure box", "Kept when you die", y)
		end
		return y
	end

	if input.map then
		layout.content = { worn = 0, carried = 0, other = 0 }
		return layout
	end

	if input.alone then
		local place = input.alone
		layout.columns.other = place
		local root, from = input.others[1], place.y - (input.scroll.other or 0)
		layout.content = { worn = 0, carried = 0, other = grids("other", root, root, place.x, from) - from }
		return layout
	end

	-- Column one: worn.
	local box = layout.columns.worn
	local y = top - (input.scroll.worn or 0)
	local first, last = box.x + EDGE, box.x + box.w - EDGE
	for _, place in WORN_SLOTS do
		local x = if place.x then first + px(place.x) else last - px((place.right or 0) + (place.w or 0))
		local w = if place.w then px(place.w) else last - x
		slot("worn", input.person, input.person, place.slot, x, y + px(place.y), w, px(place.h))
	end
	layout.content.worn = px(WORN_HEIGHT)

	-- Column two: carried.
	local start = top - (input.scroll.carried or 0)
	layout.content.carried = carried("carried", input.person, start, true) - px(SPACE) - start

	if input.set then
		layout.content.other = 0
		return layout
	end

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
		y = heading(
			"other",
			x,
			y,
			wide,
			if Labels.of(open.bag) then `{title(open.bag)}: {Labels.of(open.bag)}` else title(open.bag),
			"Close"
		)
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
			local i = 0 -- places of a quarter of the column
			for _, place in WORN_SLOTS do
				if root.parts and root.parts[place.slot] then
					local takes = if LONG[place.slot] then 2 else 1
					if i % 4 + takes > 4 then
						i += 4 - i % 4
					end
					slot(
						"other",
						root,
						root,
						place.slot,
						math.floor(x + i % 4 * w),
						y + i // 4 * cell * 2,
						math.floor(w * takes - gap),
						cell * 2 - gap
					)
					i += takes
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
	layout.content.other = y - px(SPACE) - start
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

InventoryLayout.used = used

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

-- Whether a click here empties my backpack.
function InventoryLayout.emptiesAt(layout: Layout, x: number, y: number): boolean
	return layout.empties ~= nil and reachable(layout, layout.empties, x, y)
end

-- The pocket, rig or bag to search whose name, or place that wasn't gone through, is
-- at a point. What was found there already can still be taken.
function InventoryLayout.seekerAt(layout: Layout, x: number, y: number): Seeker?
	for _, seeker in layout.seekers do
		if reachable(layout, seeker, x, y) and InventoryLayout.tileAt(layout, x, y) == nil then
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
