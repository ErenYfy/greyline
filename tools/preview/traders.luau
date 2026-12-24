--!strict
-- Draws the trader screen without Studio, from the layout the game uses:
--
--   lune run tools/preview/traders <folder> [folder with icons] [width] [height]
--
-- Icons are <item id>.png from icon.py and trader_<id>.png from faces.py. Some
-- gear is made up for the picture where the game doesn't have it yet.
local fs = require("@lune/fs")
local process = require("@lune/process")
local harness = require("../../tests/harness")
local Items = harness.shared("Items")

local extra: { [string]: any } = {}
local realGet = Items.get
Items.get = function(id: string)
	return realGet(id) or extra[id]
end
local function gear(id: string, short: string, w: number, h: number, price: number, more: any)
	if realGet(id) then
		return
	end
	more.id, more.name, more.short, more.size, more.price = id, short, short, { w = w, h = h }, price
	more.stack, more.weight, more.slots = 1, 1.5, more.slots or {}
	extra[id] = more
	table.insert(Items.list, more)
end
local function plate(class: number): any
	return { class = class, durability = 60, zones = { "thorax" } }
end
local GUN = { "primary", "secondary" }
gear("k45p_thorn_v2", "K45 Thorn", 2, 1, 16000, { gun = "ar556_sentry", slots = { "holster" } })
gear("vk47_bastion_v2", "VK-47", 5, 2, 38000, { gun = "ar556_sentry", slots = GUN })
gear("pdw57_gale_v2", "PDW-57", 4, 2, 62000, { gun = "ar556_sentry", slots = GUN })
gear("vd54_steppe_v2", "VD-54", 6, 2, 98000, { gun = "ar556_sentry", slots = GUN })
gear("rig_grimwald_t56", "T56", 3, 2, 12000, { slots = { "rig" }, grids = { { w = 3, h = 2 } } })
gear("daypack", "Daypack", 3, 4, 17000, { slots = { "backpack" }, grids = { { w = 4, h = 4 } } })
gear("helmet_clearholt_warden", "Warden", 2, 2, 28000, { slots = { "helmet" }, armor = plate(3) })
gear("helmet_varrow_hc", "Varrow HC", 2, 2, 52000, { slots = { "helmet" }, armor = plate(4) })
gear("carrier_drift3", "Drift 3", 3, 3, 66000, { slots = { "armor" }, armor = plate(4) })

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
	return item
end
local rifle, magazine = new("vk47_bastion_v2"), new("mag_ar556_30")
magazine.rounds = table.create(30, "ammo_556_fmj")
rifle.parts = { magazine = magazine }
rifle.durability = 61
local worn = new("carrier_drift3")
worn.durability = 31
local coin, chain, watch = new("silver_coin"), new("gold_chain"), new("old_watch")
local stash = new("@stash")
for _, item in
	{
		rifle,
		new("daypack"),
		worn,
		new("helmet_varrow_hc"),
		new("car_battery"),
		new("electric_motor"),
		new("marks", 184500),
		new("crowns", 1240),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 44),
		coin,
		chain,
		watch,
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
	}
do
	assert(Inventory.add(stash, item) == nil, item.id)
end

local records: any = {}
for id, rep in { quartermaster = 412, ilse = 236, tinker = 64, broker = 815 } do
	records[id] = { rep = rep, restock = (Traders.restock(id, NOW)), bought = {} }
end
records.quartermaster.bought.grenade_flash = 5

local function css(c: any, fade: number?): string
	return `rgba({c[1]},{c[2]},{c[3]},{1 - (fade or 0)})`
end
local ALIGN = { left = "left", right = "right", middle = "center" }

local function save(name: string, more: any)
	local view: any = {
		width = width,
		height = height,
		now = NOW,
		stash = stash,
		records = records,
		progress = Quests.new(),
		count = 1,
		table = {},
		shelfScroll = 0,
		stashScroll = 0,
	}
	for key, value in more do
		view[key] = value
	end
	local out = {}
	for _, e in (Layout.solve(view)) do
		local style =
			`left:{e.x}px;top:{e.y}px;width:{e.w}px;height:{e.h}px;line-height:{e.h}px;text-align:{ALIGN[e.align or "left"]};`
		if e.fill then
			style ..= `background:{css(e.fill, e.fade)};`
		end
		if e.line then
			style ..= `box-shadow:0 0 0 1px {css(e.line)};`
		end
		if e.text then
			style ..= `color:{css(e.colour)};font-size:{e.size * 0.88}px;font-weight:{if e.bold
				then 700
				else 500};`
		end
		local image = ""
		if e.picture and icons and fs.isFile(`{icons}/{e.picture}.png`) then
			local w, h = e.w - 8, e.h - 8
			if e.turned then
				w, h = h, w
			end
			image =
				`<img src="file://{icons}/{e.picture}.png" style="position:absolute;object-fit:contain;width:{w}px;height:{h}px;left:{(e.w - w) / 2}px;top:{(e.h - h) / 2}px;opacity:{1 - (e.fade or 0)};{if e.turned
					then "transform:rotate(-90deg)"
					else ""}">`
		end
		table.insert(out, `<p style="{style}">{image}{e.text or ""}</p>`)
	end
	fs.writeFile(
		`{folder}/{name}.html`,
		`<!doctype html><meta charset=utf-8><style>body\{margin:0;height:{height}px;overflow:hidden;background:#000}p\{position:absolute;margin:0;font-family:Montserrat,Arial,sans-serif;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}</style>{table.concat(
			out
		)}`
	)
end

save("traders-buy", { trader = "quartermaster", pick = "ar556_sentry" })
save("traders-swap", { trader = "ilse", pick = "swap_medkit_field" })
save("traders-sell", { trader = "broker", table = { coin.uid, chain.uid, watch.uid } })
save("traders-tinker", { trader = "tinker" })
save("traders-armor", { trader = "quartermaster", filter = "armor", pick = "armor_gatekeeper" })
save("traders-quest", { trader = "tinker", pick = "swap_field_radio" })
save("traders-repair", { trader = "tinker", table = { rifle.uid, worn.uid } })
