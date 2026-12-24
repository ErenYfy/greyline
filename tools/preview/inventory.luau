--!strict
-- Draws the inventory screen without Studio, from the same layout and colours
-- the game uses:
--
--   lune run tools/preview/inventory <out.html> [raid|stash] [folder with icons] [width] [height] [pan]
--
-- A small size shows it as on a phone, moved `pan` pixels to the left.
--
-- Icons are <item id>.png from icon.py. Open the file in any browser. The page
-- needs the fonts folder that sheet.luau speaks of.
local fs = require("@lune/fs")
local process = require("@lune/process")
local harness = require("../../tests/harness")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Layout = harness.shared("Menu/InventoryLayout")
local InventorySheet = harness.shared("Menu/InventorySheet")
local Style = harness.shared("Menu/Style")
local Zoom = harness.shared("Menu/Zoom")
local draw = require("./sheet")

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
	holster = gun("k45p_thorn", 7),
	rig = new("rig_grimwald_harrier"),
	backpack = new("pack_grimwald_trizip"),
	helmet = new("helmet_clearholt_warden"),
	headset = new("headset_strake_freeman"),
	armor = new("carrier_strake_op6"),
}
me.parts.secure, me.parts.special1 = new("secure_box_s"), new("surgery_kit")
fill(me.parts.secure, { new("key_dock_cage"), new("gold_chain") })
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
		gun("vd54_steppe", 9),
		new("pack_grimwald_trizip"),
		gun("vk47_bastion", 29),
		mag(30),
		new("carrier_drift3"),
		new("field_radio"),
		new("daypack"),
		new("helmet_varrow_hc"),
		gun("pdw57_gale", 49),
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
		primary = gun("vk47_bastion", 12),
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

local screen, height = tonumber(process.args[4]) or 1920, tonumber(process.args[5]) or 1080
local pan = tonumber(process.args[6]) or 0
local scale = Zoom.scale(screen, height)
local width = math.max(screen, math.floor(1920 * scale + 0.5))
local layout = Layout.solve({
	width = width,
	height = height,
	scale = scale,
	person = me,
	others = others,
	scroll = {},
})

local weight = Inventory.weight(me)
local sheets = InventorySheet.build(layout, {
	width = width,
	height = height,
	money = if scene == "stash" then 60000 else nil,
	meters = {
		{ name = "HEALTH", value = "440", share = 1, colour = Style.health },
		{ name = "WATER", value = "84", share = 0.84, colour = Style.water },
		{ name = "ENERGY", value = "91", share = 0.91, colour = Style.energy },
		{
			name = "WEIGHT",
			value = string.format("%.1f kg", weight),
			share = weight / 55,
			colour = Style.weight,
		},
	},
	scroll = {},
	device = if screen < 1200 then "touch" else "mouse",
})
-- One sheet for the picture. Nothing is scrolled, so nothing is cut off.
local all: { any } = {}
for name, sheet in sheets.columns do
	local column = layout.columns[name]
	for _, element in sheet do
		element.x += column.x
		element.y += column.y
		table.insert(all, element)
	end
end
for _, element in sheets.fixed do
	table.insert(all, element)
end
for _, element in all do
	element.x -= pan
end
fs.writeFile(process.args[1], draw(all, screen, height, `rgb({table.concat(Style.back, ",")})`, icons))
