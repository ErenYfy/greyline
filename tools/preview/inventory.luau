--!strict
-- Draws the inventory screen without Studio, from the same layout and colours
-- the game uses:
--
--   lune run tools/preview/inventory <out.html> [raid|stash] [folder with icons]
--
-- Icons are <item id>.png from icon.py. Open the file in any browser. The items
-- are made up for the picture where the game doesn't have them yet.
local fs = require("@lune/fs")
local process = require("@lune/process")
local harness = require("../../tests/harness")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Layout = harness.shared("Menu/InventoryLayout")
local Style = harness.shared("Menu/Style")

local extra: { [string]: any } = {}
local realGet = Items.get
Items.get = function(id: string)
	return realGet(id) or extra[id]
end
local function make(id: string, short: string, size: { number }, more: { [string]: any })
	more.id, more.name, more.short = id, short, short
	more.size = { w = size[1], h = size[2] }
	more.slots, more.stack = more.slots or {}, more.stack or 1
	more.weight, more.price = more.weight or 1, 100
	extra[id] = more
end
local pouch, wide = { w = 1, h = 2 }, { w = 2, h = 2 }
local plate = { class = 4, durability = 60, zones = { "thorax" } }
make(
	"rig_grimwald_harrier",
	"Harrier",
	{ 3, 3 },
	{ slots = { "rig" }, grids = { pouch, pouch, pouch, pouch, wide } }
)
make("rig_grimwald_t56", "T56", { 3, 2 }, { slots = { "rig" }, grids = { pouch, pouch, pouch } })
make("pack_grimwald_trizip", "Trizip", { 4, 5 }, { slots = { "backpack" }, grids = { { w = 5, h = 6 } } })
make("daypack", "Daypack", { 3, 4 }, { slots = { "backpack" }, grids = { { w = 4, h = 4 } } })
make("helmet_clearholt_warden", "Warden", { 2, 2 }, {
	slots = { "helmet" },
	armor = { class = 4, durability = 30, zones = { "head" } },
})
make("helmet_varrow_hc", "Varrow HC", { 2, 2 }, {
	slots = { "helmet" },
	armor = { class = 4, durability = 34, zones = { "head" } },
})
make("carrier_strake_op6", "OP6", { 3, 3 }, { slots = { "armor" }, armor = plate })
make("carrier_drift3", "Drift 3", { 3, 3 }, { slots = { "armor" }, armor = plate })
make("headset_strake_freeman", "Freeman", { 2, 2 }, { slots = { "headset" } })
make("face_strake_m50", "M-50", { 2, 2 }, { slots = { "face" } })
make("grenade_frag", "Frag", { 1, 1 }, { grids = {} })
make("grenade_smoke", "Smoke", { 1, 1 }, {})
make("chocolate_bar", "Chocolate", { 1, 1 }, { food = { energy = 40, water = 0, time = 4 } })
make("coffee_can", "Cold brew", { 1, 2 }, { food = { energy = 10, water = 30, time = 4 } })
for id, look in
	{
		car_battery = { "Battery", 3, 2 },
		duct_tape = { "Duct tape", 1, 1 },
		gold_chain = { "Gold chain", 1, 1 },
		data_drive = { "Data drive", 1, 1 },
		electric_motor = { "Motor", 2, 2 },
		fuel_canister = { "Fuel", 2, 3 },
		brass_lighter = { "Lighter", 1, 1 },
		circuit_board = { "Circuit", 2, 1 },
		case_ammo = { "Ammo can", 3, 3 },
	} :: { [string]: { any } }
do
	make(id, look[1], { look[2], look[3] }, {})
end
for id, look in
	{
		vk47_bastion_v2 = { "VK-47", 5, 2 },
		pdw57_gale_v2 = { "PDW-57", 4, 2 },
		vd54_steppe_v2 = { "VD-54", 6, 2 },
		k45p_thorn_v2 = { "K45 Thorn", 2, 1 },
	} :: { [string]: { any } }
do
	make(id, look[1], { look[2], look[3] }, { gun = "ar556_sentry", slots = { "primary", "secondary" } })
end
extra.k45p_thorn_v2.slots = { "holster" }

local made = 0
local function new(id: string, count: number?): any
	made += 1
	local item = Inventory.new(id, `p{made}`)
	item.count = count or item.count
	return item
end
local function mag(rounds: number): any
	local item = new("mag_ar556_30")
	item.rounds = table.create(rounds, "ammo_556_fmj")
	return item
end
local function gun(id: string, rounds: number): any
	local item = new(id)
	item.parts, item.chamber = { magazine = mag(rounds) }, "ammo_556_fmj"
	return item
end
local function found(item: any): any
	item.found = true
	return item
end
local function fill(holder: any, items: { any })
	for _, item in items do
		assert(Inventory.add(holder, item) == nil, item.id)
	end
end

local scene = process.args[2] or "raid"
local icons = process.args[3]
local me, others = new("@person"), {}
me.parts = {
	primary = gun("ar556_sentry", 29),
	holster = gun("k45p_thorn_v2", 7),
	rig = new("rig_grimwald_harrier"),
	backpack = new("pack_grimwald_trizip"),
	helmet = new("helmet_clearholt_warden"),
	headset = new("headset_strake_freeman"),
	armor = new("carrier_strake_op6"),
}
fill(me.parts.rig, { mag(30), mag(30), mag(17), new("grenade_frag"), new("grenade_smoke") })
fill(me, { new("bandage"), new("brass_lighter") })
fill(me.parts.backpack, {
	found(new("car_battery")),
	new("ammo_556_fmj", 60),
	found(new("chocolate_bar")),
	found(new("data_drive")),
	found(new("electric_motor")),
	found(new("coffee_can")),
})
if scene == "stash" then
	local stash = new("@stash")
	fill(stash, {
		gun("vd54_steppe_v2", 9),
		new("pack_grimwald_trizip"),
		gun("vk47_bastion_v2", 29),
		mag(30),
		new("carrier_drift3"),
		new("case_ammo"),
		new("daypack"),
		new("helmet_varrow_hc"),
		gun("pdw57_gale_v2", 49),
		new("face_strake_m50"),
		new("rig_grimwald_t56"),
		new("fuel_canister"),
		new("electric_motor"),
		mag(30),
		mag(30),
		mag(12),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 44),
		new("circuit_board"),
		new("gold_chain"),
		new("duct_tape"),
		new("duct_tape"),
		new("grenade_frag"),
		new("grenade_frag"),
		new("bandage"),
		new("bandage"),
		new("tourniquet"),
		new("chocolate_bar"),
		new("car_battery"),
	})
	others = { stash }
else
	local body, crate = new("@person"), new("@crate")
	body.parts = {
		primary = gun("vk47_bastion_v2", 12),
		rig = new("rig_grimwald_t56"),
		helmet = new("helmet_varrow_hc"),
	}
	fill(body, { found(new("ammo_556_fmj", 34)) })
	fill(
		crate,
		{ found(mag(8)), found(new("gold_chain")), found(new("bandage")), found(new("fuel_canister")) }
	)
	others = { crate, body }
end

local width, height = 1920, 1080
local layout = Layout.solve({ width = width, height = height, person = me, others = others, scroll = {} })

local out: { string } = {}
local function css(c: any): string
	return `rgb({c[1]},{c[2]},{c[3]})`
end
local function box(x: number, y: number, w: number, h: number, style: string, inner: string?)
	table.insert(
		out,
		`<div style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;{style}">{inner or ""}</div>`
	)
end
local function line(text: string, size: number, colour: any, place: string): string
	return `<p style="font-size:{size}px;color:{css(colour)};{place}">{text}</p>`
end

local function picture(tile: any): string
	local file = `{icons}/{tile.item.id}.png`
	if icons == nil or not fs.isFile(file) then
		return ""
	end
	-- A turned item shows its picture turned.
	local w, h = tile.w - 12, tile.h - 12
	if tile.turned then
		w, h = h, w
	end
	return `<img src="file://{file}" style="width:{w}px;height:{h}px;left:{(tile.w - 2 - w) / 2}px;top:{(tile.h - 2 - h) / 2}px;object-fit:contain;{if tile.turned
		then "transform:rotate(-90deg)"
		else ""}">`
end

box(0, 0, width, height, `background:{css(Style.back)}`)
for name, column in layout.columns do
	table.insert(
		out,
		`<section style="left:{column.x}px;top:{column.y}px;width:{column.w}px;height:{column.h}px">`
	)
	for _, zone in layout.zones do
		if zone.column == name then
			local size = math.max(9, math.floor(11 * layout.scale))
			local label = if zone.label
				then line(zone.label, size, Style.dim, "width:100%;text-align:center;top:42%")
				else ""
			local lines = if zone.slot
				then ""
				else `background-size:{layout.cell}px {layout.cell}px;background-image:linear-gradient(to right,{css(
					Style.line
				)} 1px,transparent 1px),linear-gradient(to bottom,{css(Style.line)} 1px,transparent 1px);`
			box(
				zone.x - column.x,
				zone.y - column.y,
				zone.w,
				zone.h,
				`background-color:{css(Style.cell)};outline:1px solid {css(Style.line)};{lines}`,
				label
			)
		end
	end
	for _, tile in layout.tiles do
		if tile.column == name then
			local size = tile.size
			box(
				tile.x - column.x + 1,
				tile.y - column.y + 1,
				tile.w - 2,
				tile.h - 2,
				`background:{css(Style.sorts[tile.sort])};outline:1px solid {css(Style.line)}`,
				picture(tile)
					.. line(tile.name, size, Style.text, "left:4px;top:2px")
					.. line(tile.note, size, Style.dim, "right:4px;bottom:2px")
					.. (if tile.found then line("✓", size, Style.accent, "left:4px;bottom:2px") else "")
			)
		end
	end
	for _, text in layout.texts do
		if text.column == name and text.dim then
			box(
				text.x - column.x,
				text.y - column.y,
				text.w,
				text.size + 8,
				"",
				line(text.text, text.size, Style.dim, "left:0;top:0")
			)
		end
	end
	table.insert(out, "</section>")
end
for _, text in layout.texts do
	if not text.dim then
		box(
			text.x,
			text.y,
			text.w,
			text.size + 8,
			"",
			line(text.text, text.size, Style.text, "left:0;top:0")
				.. line(text.right or "", text.size, Style.dim, "right:0;top:0")
		)
	end
end
fs.writeFile(
	process.args[1],
	"<!doctype html><meta charset=utf-8><style>body{margin:0;overflow:hidden}section,div,p,img{position:absolute;box-sizing:border-box;margin:0}section{overflow:hidden}p{font:500 12px Montserrat,Arial,sans-serif;white-space:nowrap;text-shadow:0 1px 2px #000;max-width:calc(100% - 8px);overflow:hidden;text-overflow:ellipsis}</style>"
		.. table.concat(out, "\n")
)
