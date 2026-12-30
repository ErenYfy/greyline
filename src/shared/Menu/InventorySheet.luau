--!strict
-- The inventory screen as sheets to draw: one for everything that stays put and
-- one for each column, which scrolls and is cut off at its edges. In the lobby
-- your soldier stands behind it for real (Menu/Set), so the worn column has no
-- background of its own.
local HealthSheet = require("./HealthSheet")
local Items = require("../Items")
local InventoryLayout = require("./InventoryLayout")
local Look = require("./Look")
local MapSheet = require("./MapSheet")
local LootRoll = require("../Inventory/LootRoll")
local Seek = require("../Inventory/Seek")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Column = InventoryLayout.Column

export type Meter = { name: string, value: string, share: number?, colour: Style.Colour }

export type Look = {
	width: number,
	height: number,
	money: number?, -- what the stash holds; only the lobby has it
	meters: { Meter }, -- how you are, at your feet
	health: HealthSheet.Input?, -- your health is shown instead of your gear
	map: MapSheet.Input?, -- or the map, over the whole page
	chart: boolean?, -- there is a map of this place
	inside: boolean?, -- open furniture or a body is behind the page: it shows through
	filter: LootRoll.Sort?, -- the rest of the stash steps back
	search: string?, -- what is typed to find something by name; nil while nobody does
	busy: ((uid: string) -> number?)?, -- how far a magazine is that rounds go into or out of
	stash: string?, -- its uid, for the button that puts it in order
	dragging: string?, -- uid of the item on the mouse
	scroll: { [Column]: number },
	device: ("mouse" | "touch" | "pad")?, -- whose keys are shown
}

export type Sheets = {
	back: Sheet.Sheet, -- behind everything
	fixed: Sheet.Sheet,
	columns: { [Column]: Sheet.Sheet },
	field: InventoryLayout.Box?, -- where the name is typed
}

local InventorySheet = {}

local INSIDE = 0.3 -- how much of a drawer or a body one sees behind the page while searching it
local BAR = 60 -- the strip at the top

local KEYS: { [string]: { Look.Key } } = {
	touch = {
		{ key = "Hold", text = "Move" },
		{ key = "2nd finger", text = "Turn" },
		{ key = "Tap", text = "More" },
	},
	pad = {
		{ key = "A", text = "Move" },
		{ key = "Y", text = "Turn, quick move" },
		{ key = "LB", text = "Split" },
		{ key = "X", text = "More" },
	},
}
KEYS.mouse = {
	{ key = "R", text = "Turn" },
	{ key = "Ctrl", text = "Quick move" },
	{ key = "Alt", text = "Equip" },
	{ key = "Shift", text = "Split" },
	{ key = "Right click", text = "More" },
}
local DRAG: Look.Key = { key = "Drag", text = "Medicine onto a part of the body" }
local CLOSE: { [string]: Look.Key? } = {
	mouse = { key = "Tab", text = "Close" },
	pad = { key = "B", text = "Close" },
}

-- A button for each, with an item everyone knows.
local FILTERS: { { sort: LootRoll.Sort?, picture: string? } } = {
	{ sort = nil, picture = nil },
	{ sort = "gun", picture = "vk47_bastion" },
	{ sort = "armor", picture = "carrier_strake_op6" },
	{ sort = "bag", picture = "daypack" },
	{ sort = "magazine", picture = "mag_ar556_30" },
	{ sort = "ammo", picture = "ammo_556_fmj" },
	{ sort = "part", picture = "optic_holo_box" },
	{ sort = "medical", picture = "medkit_field" },
	{ sort = "food", picture = "ration_can" },
	{ sort = "other", picture = "electric_motor" },
}

local STEPPED_BACK, ON_THE_MOUSE = 0.8, 0.6

local function add(sheet: Sheet.Sheet, element: any)
	table.insert(sheet, element :: Sheet.Element)
end

-- What the armor on the chest stops, and how much of it is left.
function InventorySheet.armor(person: Items.Item): Meter
	local worn = person.parts and person.parts.armor
	local def = worn and Items.get(worn.id)
	local armor = def and def.armor
	if worn == nil or armor == nil then
		return { name = "Armor", value = "None", share = 0, colour = Look.weight }
	end
	local share = (worn.durability or armor.durability) / armor.durability
	return {
		name = "Armor",
		value = `Class {armor.class}`,
		share = share,
		colour = if share < 0.4 then Look.amber else Look.weight,
	}
end

-- A small name, the number below it and a bar for how much that is.
local function stats(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	list: { Meter }
)
	local gap = math.floor(18 * s)
	local each = (w + gap) / math.max(1, #list) - gap
	for i, meter in list do
		local at, wide = math.floor(x + (i - 1) * (each + gap)), math.floor(each)
		Look.words(sheet, at, y, wide, s, meter.name, { size = Look.small, colour = Look.dim })
		Look.words(sheet, at, y + math.floor(21 * s), wide, s, meter.value, { bold = true })
		local thick = math.max(2, math.floor(4 * s))
		add(sheet, { x = at, y = y + h - thick, w = wide, h = thick, fill = Look.line, fade = 0.3 })
		add(sheet, {
			x = at,
			y = y + h - thick,
			w = math.floor(wide * math.clamp(meter.share or 1, 0, 1)),
			h = thick,
			fill = meter.colour,
		})
	end
end

-- A magnifying glass, from a ring and a short line.
local function glass(sheet: Sheet.Sheet, x: number, y: number, size: number, s: number, ink: Style.Colour)
	local ring, thick = math.floor(size * 0.36), math.max(2, math.floor(3 * s))
	for i = 0, thick - 1 do
		local at = size * 0.25 + i
		local w = ring - i * 2
		add(sheet, { x = x + at, y = y + at, w = w, h = w, line = ink, round = w / 2 })
	end
	local long = math.floor(size * 0.26)
	local middle = size * 0.25 + ring + long * 0.26
	add(sheet, {
		x = math.floor(x + middle - long / 2),
		y = math.floor(y + middle - thick / 2),
		w = long,
		h = thick,
		turn = 45,
		fill = ink,
	})
end

-- Whether the stash steps back around the thing that is looked for.
local function aside(look: Look, tile: InventoryLayout.Tile): boolean
	if tile.column ~= "other" then
		return false
	end
	local search = look.search
	return look.filter ~= nil and tile.sort ~= look.filter
		or search ~= nil and search ~= "" and (tile.hidden or not Seek.fits(search, tile.item))
end

-- Looks for one kind of thing in the stash or for a name, and puts all of it in
-- order. Returns where the name is typed.
local function tools(sheet: Sheet.Sheet, layout: InventoryLayout.Layout, look: Look): InventoryLayout.Box?
	local s, on = layout.scale, look.filter
	local size, step = math.floor(42 * s), 46 * s
	local x, y = layout.columns.other.x + 4, layout.columns.worn.y + 6
	local right = x + layout.columns.other.w - 8
	local search = look.search
	if search then
		local count = 0
		for _, tile in layout.tiles do
			count += if tile.column == "other" and not aside(look, tile) then 1 else 0
		end
		local done = math.floor(110 * s)
		local box = { x = x, y = y, w = right - x - done - math.floor(6 * s), h = size }
		add(sheet, { x = box.x, y = box.y, w = box.w, h = box.h, fill = Look.back, line = Look.bone })
		glass(sheet, box.x, box.y, size, s, Look.dim)
		if search ~= "" then
			add(sheet, {
				x = box.x,
				y = box.y,
				w = box.w - math.floor(14 * s),
				h = box.h,
				text = if count == 0 then "Nothing found" else `{count} found`,
				look = true,
				size = Look.small * s,
				colour = if count == 0 then Look.bad else Look.dim,
				align = "right",
			})
		end
		Look.button(sheet, right - done, y, done, size, s, {
			text = "Done",
			middle = true,
			action = { name = "searchNo", arg = nil },
		})
		return {
			x = box.x + size,
			y = box.y,
			w = box.w - size - math.floor(150 * s),
			h = box.h,
		}
	end
	for i, filter in FILTERS do
		local active = on == filter.sort
		local box = { x = math.floor(x + (i - 1) * step), y = y, w = size, h = size }
		add(sheet, {
			x = box.x,
			y = box.y,
			w = box.w,
			h = box.h,
			fill = if active then Look.bone else Look.panel,
			fade = if active then 0 else 0.1,
			line = if active then Look.bone else Look.line,
			over = if active then nil else Look.line,
			text = if filter.picture then nil else "All",
			look = true,
			size = 24 * s,
			colour = if active then Look.ink else Look.text,
			align = "middle",
			bold = true,
			action = { name = "filter", arg = filter.sort },
		})
		if filter.picture then
			add(sheet, {
				x = box.x,
				y = box.y,
				w = box.w,
				h = box.h,
				picture = filter.picture,
				pad = 0.16,
				fade = if active then 0 else 0.25,
			})
		end
	end
	local at = math.floor(x + #FILTERS * step)
	add(sheet, {
		x = at,
		y = y,
		w = size,
		h = size,
		fill = Look.panel,
		fade = 0.1,
		line = Look.line,
		over = Look.line,
		action = { name = "search", arg = nil },
	})
	glass(sheet, at, y, size, s, Look.text)
	at = math.floor(at + step)
	Look.button(sheet, at, y, right - at, size, s, {
		text = "Sort",
		middle = true,
		action = if look.stash then { name = "tidy", arg = look.stash } else nil,
	})
	return nil
end

-- In the lobby only what you wear lets the soldier behind it through, or the
-- middle of the page with your health.
local function back(layout: InventoryLayout.Layout, look: Look): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	if look.money == nil or look.map then
		local through = if look.inside and not look.map and not look.health then INSIDE else 0.07
		Sheet.box(sheet, 0, 0, look.width, look.height, Look.back, through)
		return sheet
	end
	local from = layout.columns.carried.x - math.floor(24 * layout.scale)
	local soft = math.floor(170 * layout.scale)
	if look.health then
		local list = layout.soldier.x - math.floor(60 * layout.scale)
		add(sheet, { x = 0, y = 0, w = list, h = look.height, fill = Look.back, fade = 0.3 })
		add(
			sheet,
			{ x = list, y = 0, w = soft, h = look.height, fill = Look.back, fade = 0.3, fades = "right" }
		)
	end
	add(sheet, { x = 0, y = 0, w = from, h = look.height, fill = Look.back, fade = 0.72 })
	add(
		sheet,
		{ x = from - soft, y = 0, w = soft, h = look.height, fill = Look.back, fade = 0.07, fades = "left" }
	)
	Sheet.box(sheet, from, 0, look.width - from, look.height, Look.back, 0.07)
	return sheet
end

local function fixed(layout: InventoryLayout.Layout, look: Look): (Sheet.Sheet, InventoryLayout.Box?)
	local sheet: Sheet.Sheet = {}
	local field: InventoryLayout.Box? = nil
	local s = layout.scale
	local h = math.floor(BAR * s)
	local edge = layout.edge
	local right = look.width - edge
	add(sheet, { x = 0, y = 0, w = look.width, h = h, fill = Look.back, cover = true })
	add(sheet, { x = 0, y = h, w = look.width, h = 1, fill = Look.line })
	add(sheet, {
		x = edge,
		y = 0,
		w = math.floor(220 * s),
		h = h,
		text = "Character",
		look = true,
		size = 34 * s,
		colour = Look.text,
		bold = true,
	})
	local x = edge + math.floor(190 * s)
	local tabW = math.floor(112 * s)
	local shown = if look.map then "Map" elseif look.health then "Health" else "Gear"
	local tabs = { "Gear", "Health" }
	if look.chart then
		table.insert(tabs, "Map")
	end
	for i, tab in tabs do
		local on = tab == shown
		add(sheet, {
			x = x + (i - 1) * tabW,
			y = math.floor(8 * s),
			w = tabW - math.floor(6 * s),
			h = h - math.floor(16 * s),
			fill = if on then Look.bone else Look.cell,
			over = if on then nil else Look.line,
			text = tab,
			look = true,
			flat = on,
			size = Look.body * s,
			bold = true,
			colour = if on then Look.ink else Look.text,
			align = "middle",
			action = if on then nil else { name = "tab", arg = tab },
		})
	end
	local device = look.device or "mouse"
	local keys = if look.map
		then {}
		elseif look.health then (if look.health.body then { DRAG } else {})
		else table.clone(KEYS[device])
	if look.money then
		local text = `{Sheet.number(look.money)} Marks`
		local w = Look.width(text, 30, s) + math.floor(30 * s)
		add(sheet, {
			x = right - w,
			y = 0,
			w = w,
			h = h,
			text = text,
			look = true,
			size = 30 * s,
			colour = Look.text,
			bold = true,
			align = "right",
		})
		Look.keys(sheet, right - w, 0, h, s, keys)
		if look.map == nil and look.health == nil then
			field = tools(sheet, layout, look)
		end
		Look.nav(sheet, look.width, look.height, s, "stash")
	else
		local close = CLOSE[device]
		if close then
			table.insert(keys, close)
		end
		local tall = math.floor(Look.NAV * s)
		local y = look.height - tall
		add(sheet, { x = 0, y = y, w = look.width, h = tall, fill = Look.back, cover = true })
		add(sheet, { x = 0, y = y, w = look.width, h = 1, fill = Look.line })
		Look.keys(sheet, right, y, tall, s, keys)
	end
	if look.map then
		local map = MapSheet.build(look.map)
		table.move(map, 1, #map, #sheet + 1, sheet)
		return sheet, nil
	end
	for name, column in layout.columns do
		local at = look.scroll[name] or 0
		Look.scroll(sheet, column.x + column.w + 5 * s, column.y, column.h, s, layout.content[name], at)
	end
	return sheet, field
end

function InventorySheet.build(layout: InventoryLayout.Layout, look: Look): Sheets
	local s = layout.scale
	local columns: { [Column]: Sheet.Sheet } = { worn = {}, carried = {}, other = {} }
	if look.map then
		return { back = back(layout, look), fixed = (fixed(layout, look)), columns = columns }
	end
	local function seen(box: { column: Column, y: number, h: number }): boolean
		local column = layout.columns[box.column]
		return box.y + box.h > column.y and box.y < column.y + column.h
	end

	for _, heading in layout.headings do
		local column = layout.columns[heading.column]
		Look.heading(
			columns[heading.column],
			heading.x - column.x,
			heading.y - column.y,
			heading.w,
			s,
			heading.text,
			heading.note,
			if heading.note == "Close" or heading.note == InventoryLayout.SEARCH then Look.text else nil
		)
	end

	-- What is worn is drawn with its slot.
	local worn: { [string]: InventoryLayout.Tile } = {}
	for _, tile in layout.tiles do
		if tile.slot then
			worn[`{tile.root} {tile.x} {tile.y}`] = tile
		end
	end
	for _, zone in layout.zones do
		if not seen(zone :: any) then
			continue
		end
		local column = layout.columns[zone.column]
		local x, y = zone.x - column.x, zone.y - column.y
		if zone.slot and zone.w > layout.cell then
			local tile = worn[`{zone.root} {zone.x} {zone.y}`]
			local held = tile ~= nil and look.dragging == tile.item.uid
			Look.slot(columns[zone.column], x, y, zone.w, zone.h, s, {
				label = zone.label or "",
				like = zone.like,
				picture = if tile and not held and not tile.hidden then tile.item.id else nil,
				name = if tile and not held then tile.name else nil,
				note = if tile and not held then tile.note else nil,
				key = if tile then tile.key else nil,
			})
		else
			Look.grid(columns[zone.column], x, y, zone.cols, zone.rows, layout.cell)
		end
	end
	for _, tile in layout.tiles do
		if look.health or not seen(tile :: any) or (tile.slot and tile.w > layout.cell) then
			continue
		end
		local column = layout.columns[tile.column]
		Look.tile(columns[tile.column], tile.x - column.x, tile.y - column.y, tile.w, tile.h, s, {
			picture = if tile.hidden then nil else tile.item.id,
			sort = tile.sort,
			name = tile.name,
			note = tile.note,
			turned = tile.turned,
			found = tile.found,
			needed = tile.needed,
			wanted = tile.wanted,
			key = tile.key,
			fade = if look.dragging == tile.item.uid
				then ON_THE_MOUSE
				elseif aside(look, tile) then STEPPED_BACK
				else nil,
			busy = if look.busy then look.busy(tile.item.uid) else nil,
		})
	end
	local meters = look.meters
	if look.health then
		columns.worn = HealthSheet.build(look.health)
		local other = layout.columns.other
		HealthSheet.remedies(
			columns.other,
			look.health,
			layout.remedies or {},
			other.x,
			other.y,
			look.dragging
		)
		-- Your health is over your soldier already, and big.
		meters = table.clone(meters)
		if meters[1] and meters[1].name == "Health" then
			table.remove(meters, 1)
		end
	end
	local box, column = layout.stats, layout.columns.worn
	stats(columns.worn, box.x - column.x, box.y - column.y, box.w, box.h, s, meters)
	local front, field = fixed(layout, look)
	return { back = back(layout, look), fixed = front, columns = columns, field = field }
end

return InventorySheet
