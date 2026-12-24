--!strict
-- The inventory screen as sheets to draw: one for everything that stays put and
-- one for each column, which scrolls and is cut off at its edges.
local InventoryLayout = require("./InventoryLayout")
local LobbyBar = require("./LobbyBar")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Widgets = require("./Widgets")

type Column = InventoryLayout.Column

export type Meter = { name: string, value: string, share: number, colour: Style.Colour }

export type Look = {
	width: number,
	height: number,
	money: number?, -- what the stash holds; only the lobby has it, and its bar at the top
	meters: { Meter },
	filter: LootRoll.Sort?, -- the rest of the stash steps back
	dragging: string?, -- uid of the item on the mouse
	scroll: { [Column]: number },
	device: ("mouse" | "touch" | "pad")?, -- whose keys stand along the bottom
}

export type Sheets = { fixed: Sheet.Sheet, columns: { [Column]: Sheet.Sheet } }

local InventorySheet = {}

local KEYS: { [string]: { Widgets.Key } } = {
	touch = {
		{ key = "HOLD", text = "Move it" },
		{ key = "2ND FINGER", text = "Turn" },
		{ key = "TAP", text = "More" },
		{ key = "SWIPE", text = "Look around" },
	},
	pad = {
		{ key = "A", text = "Move it" },
		{ key = "Y", text = "Turn, quick move" },
		{ key = "LB", text = "Take half" },
		{ key = "X", text = "More" },
		{ key = "B", text = "Close" },
	},
}
KEYS.mouse = {
	{ key = "R", text = "Turn" },
	{ key = "CTRL", text = "Quick move" },
	{ key = "SHIFT", text = "Take half" },
	{ key = "RMB", text = "More" },
	{ key = "TAB", text = "Close" },
}

-- A button for each, with an item everyone knows.
local FILTERS: { { sort: LootRoll.Sort, picture: string } } = {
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

-- What could be worn there, faintly.
local GHOSTS: { [string]: string } = {
	primary = "ar556_sentry",
	secondary = "vk47_bastion",
	holster = "k45p_thorn",
	melee = "melee_k4",
	helmet = "helmet_clearholt_warden",
	headset = "headset_strake_freeman",
	eyes = "eyes_ostrin_navigator",
	face = "face_hollowmere_neoprene",
	armor = "carrier_strake_op6",
	armband = "armband_blue",
	rig = "rig_grimwald_harrier",
	backpack = "daypack",
}

local STEPPED_BACK, ON_THE_MOUSE = 0.8, 0.6

local function fixed(layout: InventoryLayout.Layout, look: Look): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = layout.scale
	if look.money then
		LobbyBar.draw(sheet, look.width, s, "stash", look.money)
	else
		Widgets.bar(sheet, look.width, s, { { text = "GEAR" } }, 1)
	end
	for name, column in layout.columns do
		local more = layout.content[name]
		Widgets.scroll(
			sheet,
			column.x + column.w + 4 * s,
			column.y,
			column.h,
			s,
			more,
			look.scroll[name] or 0
		)
	end
	if look.money then
		local column = layout.columns.other
		local size, step = math.floor(42 * s), math.floor(46 * s)
		local x, y = column.x - size - math.floor(8 * s), column.y + math.floor(34 * s)
		local function button(i: number, sort: LootRoll.Sort?, picture: string?)
			local on = look.filter == sort
			table.insert(
				sheet,
				{
					x = x,
					y = y + i * step,
					w = size,
					h = size,
					fill = if on then Style.accent else Style.panel,
					line = if on then nil else Style.line,
					text = if picture then nil else "ALL",
					size = 12 * s,
					colour = if on then Style.ink else Style.dim,
					align = "middle",
					bold = true,
					action = { name = "filter", arg = sort },
				} :: Sheet.Element
			)
			if picture then
				table.insert(
					sheet,
					{
						x = x,
						y = y + i * step,
						w = size,
						h = size,
						picture = picture,
						pad = 0.2,
						fade = if on then 0 else 0.45,
					} :: Sheet.Element
				)
			end
		end
		button(0, nil, nil)
		for i, filter in FILTERS do
			button(i, filter.sort, filter.picture)
		end
	end
	local h = math.floor(Widgets.BAR * s)
	local y = Widgets.foot(sheet, look.width, look.height, s, KEYS[look.device or "mouse"])
	for i, meter in look.meters do
		local x = layout.soldier.x + (i - 1) * 190 * s
		Widgets.meter(sheet, x, y, 170 * s, h, s, meter.name, meter.value, meter.share, meter.colour)
	end
	return sheet
end

function InventorySheet.build(layout: InventoryLayout.Layout, look: Look): Sheets
	local s = layout.scale
	local columns: { [Column]: Sheet.Sheet } = { worn = {}, carried = {}, other = {} }
	local function seen(box: { column: Column, y: number, h: number }): boolean
		local column = layout.columns[box.column]
		return box.y + box.h > column.y and box.y < column.y + column.h
	end

	for _, heading in layout.headings do
		local column = layout.columns[heading.column]
		Widgets.heading(
			columns[heading.column],
			heading.x - column.x,
			heading.y - column.y,
			heading.w,
			s,
			heading.text,
			heading.note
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
			Widgets.slot(columns[zone.column], x, y, zone.w, zone.h, s, {
				label = zone.label or "",
				picture = if tile and not held and not tile.hidden then tile.item.id else nil,
				name = if tile and not held then tile.name else nil,
				note = if tile and not held then tile.note else nil,
				ghost = if tile and tile.hidden then nil else GHOSTS[zone.slot],
				key = if tile then tile.key else nil,
			})
		else
			Widgets.grid(columns[zone.column], x, y, zone.cols, zone.rows, layout.cell)
		end
	end
	for _, tile in layout.tiles do
		if not seen(tile :: any) or (tile.slot and tile.w > layout.cell) then
			continue
		end
		local column = layout.columns[tile.column]
		local away = look.filter ~= nil and tile.column == "other" and tile.sort ~= look.filter
		Widgets.tile(columns[tile.column], tile.x - column.x, tile.y - column.y, tile.w, tile.h, s, {
			picture = if tile.hidden then nil else tile.item.id,
			sort = tile.sort,
			name = tile.name,
			note = tile.note,
			turned = tile.turned,
			found = tile.found,
			needed = tile.needed,
			key = tile.key,
			fade = if look.dragging == tile.item.uid then ON_THE_MOUSE elseif away then STEPPED_BACK else nil,
		})
	end
	return { fixed = fixed(layout, look), columns = columns }
end

return InventorySheet
