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
local Sheet = require("./Sheet")
local Shown = require("../Inventory/Shown")
local Style = require("./Style")

type Column = InventoryLayout.Column

-- `alarm` stands in place of the name when something is wrong with it.
export type Meter = { name: string, value: string, share: number?, colour: Style.Colour, alarm: string? }

export type Look = {
	width: number,
	height: number,
	night: number?, -- how dark it is outside, 0 to 1
	money: number?, -- what the stash holds; only the lobby has it
	notes: { [string]: string }?, -- other pages of the lobby where something waits
	meters: { Meter }, -- how you are, at your feet
	health: HealthSheet.Input?, -- your health is shown instead of your gear
	map: MapSheet.Input?, -- or the map, over the whole page
	chart: boolean?, -- there is a map of this place
	set: boolean?, -- it's a gear set, on its own page (Menu/SetsLayout)
	inside: boolean?, -- open furniture or a body is behind the page: it shows through
	busy: ((uid: string) -> number?)?, -- how far a magazine is that rounds go into or out of
	dragging: string?, -- uid of the item on the mouse
	scroll: { [Column]: number },
	device: ("mouse" | "touch" | "pad")?, -- whose keys are shown
}

export type Sheets = {
	back: Sheet.Sheet, -- behind everything
	fixed: Sheet.Sheet,
	columns: { [Column]: Sheet.Sheet },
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
		{ key = "{ButtonL2}, {ButtonR2}", text = "Pages" },
		{ key = "{ButtonA}", text = "Move" },
		{ key = "{ButtonY}", text = "Turn, quick move" },
		{ key = "{ButtonL1}", text = "Split" },
		{ key = "{ButtonX}", text = "More" },
	},
}
KEYS.mouse = {
	{ key = "[#R]", text = "Turn" },
	{ key = "Ctrl", text = "Quick move, or pull over many" },
	{ key = "Alt", text = "Equip" },
	{ key = "Shift", text = "Split" },
	{ key = "Right click", text = "More" },
}
local DRAG: Look.Key = { key = "Drag", text = "Medicine onto a part of the body" }
local CLOSE: { [string]: Look.Key? } = {
	mouse = { key = "[Tab]", text = "Close" },
	pad = { key = "{ButtonB}", text = "Close" },
}

local ON_THE_MOUSE = 0.6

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
local NIGHT = 0.3 -- how much darker the page is at night, like all there is to read then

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
		Look.words(sheet, at, y, wide, s, meter.alarm or meter.name, {
			size = Look.small,
			bold = meter.alarm ~= nil,
			colour = if meter.alarm then Look.bad else Look.dim,
		})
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

local function fixed(layout: InventoryLayout.Layout, look: Look): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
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
	local shown = if look.map
		then "Map"
		elseif look.health then "Health"
		elseif look.set then "Sets"
		else "Gear"
	local tabs = { "Gear", "Health" }
	if look.chart then
		table.insert(tabs, "Map")
	end
	if look.money then
		table.insert(tabs, "Sets")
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
		if tab == "Health" and not on and look.notes and look.notes.stash then
			local dot = math.max(5, math.floor(9 * s))
			local y = math.floor(14 * s)
			add(sheet, {
				x = x + (i - 1) * tabW + tabW - math.floor(20 * s),
				y = y,
				w = dot,
				h = dot,
				fill = Look.amber,
			})
		end
	end
	local device = look.device or "mouse"
	local keys = if look.map or look.set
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
		Look.nav(sheet, look.width, look.height, s, "stash", look.notes)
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
	Sheet.dim(sheet, 1 - NIGHT * (look.night or 0))
	if look.map then
		local map = MapSheet.build(look.map)
		table.move(map, 1, #map, #sheet + 1, sheet)
		return sheet
	end
	for name, column in layout.columns do
		local at = look.scroll[name] or 0
		Look.scroll(sheet, column.x + column.w + 5 * s, column.y, column.h, s, layout.content[name], at)
	end
	return sheet
end

-- A dark, hatched cover over cells nobody has looked into yet, so they aren't taken
-- for empty ones, and on what waits for it a button that has it searched.
local function unseen(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	zone: InventoryLayout.Zone,
	cell: number,
	s: number
)
	add(sheet, { x = x + 1, y = y + 1, w = zone.w - 1, h = zone.h - 1, fill = Look.back, fade = 0.3 })
	local long = cell * math.sqrt(2)
	for i = 0, zone.cols * zone.rows - 1 do
		add(sheet, {
			x = x + (i % zone.cols + 0.5) * cell - long / 2,
			y = y + (i // zone.cols + 0.5) * cell,
			w = long,
			h = 1,
			turn = -45,
			fill = Look.line,
			fade = 0.35,
		})
	end
	if zone.unseen ~= "later" then
		return
	end
	local size = math.floor(math.min(26 * s, cell * 0.5))
	local text = InventoryLayout.SEARCH
	local gap = math.floor(10 * s)
	local wordW = Look.width(text, Look.body, s)
	local w, h = size + gap + wordW + math.floor(28 * s), math.floor(40 * s)
	local full = w < zone.w - 4 * s
	w = if full then w else math.min(h, cell - 2)
	h = math.min(h, cell - 2)
	local left, top = math.floor(x + (zone.w - w) / 2), math.floor(y + (zone.h - h) / 2)
	add(sheet, { x = left, y = top, w = w, h = h, fill = Look.cell, line = Look.dim, over = Look.line })
	local iconX = if full then left + math.floor(14 * s) else math.floor(left + (w - size) / 2)
	Look.glass(sheet, iconX, math.floor(top + (h - size) / 2), size)
	if full then
		add(sheet, {
			x = iconX + size + gap,
			y = top,
			w = wordW + math.floor(8 * s),
			h = h,
			text = text,
			look = true,
			size = Look.body * s,
			colour = Look.text,
			bold = true,
		})
	end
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

	local empties = layout.empties
	if empties then
		local column, sheet = layout.columns[empties.column], columns[empties.column]
		local x, y = empties.x - column.x, empties.y - column.y
		table.insert(
			sheet,
			{ x = x, y = y, w = empties.w, h = empties.h, fill = Look.cell, line = Look.line } :: Sheet.Element
		)
		Look.words(
			sheet,
			x,
			y + (empties.h - Look.small * s * 1.2) // 2,
			empties.w,
			s,
			InventoryLayout.EMPTY,
			{
				size = Look.small,
				align = "middle",
			}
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
				picture = if tile and not held then tile.item.id else nil,
				shape = tile ~= nil and tile.hidden,
				gun = if tile and not held and not tile.hidden then Shown.of(tile.item) else nil,
				name = if tile and not held then tile.name else nil,
				note = if tile and not held then tile.note else nil,
				key = if tile then tile.key else nil,
			})
		else
			Look.grid(columns[zone.column], x, y, zone.cols, zone.rows, layout.cell)
			if zone.unseen then
				unseen(columns[zone.column], x, y, zone, layout.cell, s)
			end
		end
	end
	for _, tile in layout.tiles do
		if look.health or not seen(tile :: any) or (tile.slot and tile.w > layout.cell) then
			continue
		end
		local column = layout.columns[tile.column]
		Look.tile(columns[tile.column], tile.x - column.x, tile.y - column.y, tile.w, tile.h, s, {
			picture = tile.item.id,
			shape = tile.hidden,
			gun = if tile.hidden then nil else Shown.of(tile.item),
			sort = tile.sort,
			name = tile.name,
			label = tile.label,
			locked = tile.locked,
			note = tile.note,
			turned = tile.turned,
			found = tile.found,
			needed = tile.needed,
			wanted = tile.wanted,
			key = tile.key,
			fade = if look.dragging == tile.item.uid then ON_THE_MOUSE else nil,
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
	for _, sheet in columns do
		Sheet.dim(sheet, 1 - NIGHT * (look.night or 0))
	end
	return { back = back(layout, look), fixed = fixed(layout, look), columns = columns }
end

return InventorySheet
