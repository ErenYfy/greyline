--!strict
-- Draws the trader screen without Studio, from the layout the game uses:
--
--   lune run tools/preview/traders <folder> [folder with icons] [width] [height]
--
-- Icons are <item id>.png from icon.py. In the hole
-- at the top left is <folder>/<trader>.png, a square picture of the trader.
local fs = require("@lune/fs")
local process = require("@lune/process")
local draw = require("./sheet")
local harness = require("../../tests/harness")
local Quests = harness.shared("Progress/Quests")
local Inventory = harness.shared("Inventory")
local Layout = harness.shared("Traders/TraderLayout")
local Traders = harness.shared("Traders")

local folder, icons = process.args[1], process.args[2]
local width, height = tonumber(process.args[3]) or 1920, tonumber(process.args[4]) or 1080
local NOW = 1_800_000_000

local made = 0
local function new(id: string, count: number?): any
	made += 1
	local item = Inventory.new(id, `p{made}`)
	item.count = count or item.count
	harness.shared("Gunsmith").factory(item, function()
		made += 1
		return `p{made}`
	end)
	return item
end
local rifle, magazine = new("vk47_bastion"), new("mag_vk47_30")
magazine.rounds = table.create(30, "ammo_762x39_fmj")
rifle.parts.magazine = magazine
rifle.durability = 61
local worn = new("carrier_drift3")
worn.durability = 31
local battery, motor, chain = new("car_battery"), new("electric_motor"), new("gold_chain")
local stash = new("@stash")
for _, item in
	{
		rifle,
		new("daypack"),
		worn,
		new("helmet_varrow_hc"),
		battery,
		motor,
		new("marks", 184500),
		new("crowns", 1240),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 44),
		new("silver_coin"),
		chain,
		new("old_watch"),
		new("pliers"),
		new("bolts_box"),
		new("wrench_adjust"),
		new("coffee_can"),
		new("coffee_can"),
		new("chocolate_bar"),
		new("circuit_board"),
		new("duct_tape"),
		new("bandage"),
		new("bandage"),
		new("tourniquet"),
		new("medkit_field"),
		new("water_bottle"),
		new("fuel_canister"),
		new("mag_ar556_30"),
		new("grenade_frag"),
		new("k45_bramble"),
		new("rig_grimwald_t56"),
		new("medkit_ward"),
		new("ammobox_556"),
		new("grenade_smoke"),
		new("optic_holo_box"),
		new("ration_can"),
		new("stew_can"),
		new("tea_tin"),
		new("lab_flask"),
		new("copper_wire"),
		new("helmet_clearholt_warden"),
		new("ammo_762x39_fmj", 60),
		new("mag_ar556_30"),
		new("headset_quillmere_c3"),
		new("armor_gatekeeper"),
	}
do
	assert(Inventory.add(stash, item) == nil, item.id)
end

local known = Quests.new()
known.xp = 30000
local records: any = {}
for id, rep in { quartermaster = 412, ilse = 236, tinker = 64, broker = 815 } do
	records[id] = { rep = rep, traded = rep * 900, restock = (Traders.restock(id, NOW)), bought = {} }
end
records.quartermaster.bought.grenade_flash = 5

local function save(name: string, more: any)
	local view: any = {
		width = width,
		height = height,
		now = NOW,
		stash = stash,
		records = records,
		progress = known,
		count = 1,
		given = {},
		mode = if more.given then "sell" else "buy",
		scroll = { goods = 0, given = 0, stash = 0 },
	}
	for key, value in more do
		view[key] = value
	end
	local sheet, areas = Layout.solve(view)
	local at = areas.portrait
	local back = `#000 url({view.trader}.png) {at.x}px {at.y}px/{at.w}px {at.h}px no-repeat`
	fs.writeFile(`{folder}/{name}.html`, draw(sheet, width, height, back, icons))
end

local quests = Quests.offered("ilse")
if quests[1] then
	Quests.take(known, quests[1].id, NOW)
end
fs.writeFile(
	`{folder}/traders-all.html`,
	draw(
		harness.shared("Traders/PeopleLayout").solve({
			width = width,
			height = height,
			now = NOW,
			money = Layout.money(stash),
			records = records,
			progress = known,
		}),
		width,
		height,
		"#000",
		icons
	)
)
save("traders-buy", { trader = "quartermaster", pick = "ar556_sentry" })
save("traders-swap", { trader = "ilse", pick = "swap_medkit_field" })
save("traders-sell", {
	trader = "broker",
	given = { battery.uid, motor.uid, chain.uid },
	takes = { electric_motor = 1, duct_tape = 2 },
})
do
	-- Just home from a raid, with a full bag.
	local person = new("@person")
	local bag = new("daypack")
	person.parts = { backpack = bag }
	for _, id in
		{
			"electric_motor",
			"car_battery",
			"gold_chain",
			"silver_coin",
			"old_watch",
			"duct_tape",
			"chocolate_bar",
			"pliers",
		}
	do
		if harness.shared("Items").get(id) then
			Inventory.add(bag, new(id))
		end
	end
	Inventory.add(person, new("bandage", 1))
	local first = Inventory.find(bag, bag.grids[1][1].item.uid).item.uid
	save("traders-carried", { trader = "broker", person = person, carried = true, given = { first } })
	save("traders-carried-not", { trader = "broker", person = person, mode = "sell", given = {} })
end
save("traders-tinker", { trader = "tinker" })
save("traders-armor", { trader = "quartermaster", filter = "armor", pick = "armor_gatekeeper" })
save("traders-quest", { trader = "tinker", pick = "swap_field_radio" })
save("traders-repair", { trader = "tinker", given = { rifle.uid, worn.uid } })
save("traders-stash", { trader = "tinker", given = {} })
save("traders-idle", { trader = "broker" })
