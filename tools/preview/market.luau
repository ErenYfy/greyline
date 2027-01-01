--!strict
-- Draws the market and the insurance without Studio, from the layouts the game
-- uses: lune run tools/preview/market <folder> [folder with icons] [width] [height]
-- <folder>/soldier.jpg is what stands behind the insurance.
local fs = require("@lune/fs")
local process = require("@lune/process")
local draw = require("./sheet")
local harness = require("../../tests/harness")
local InsuranceLayout = harness.shared("Economy/InsuranceLayout")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Market = harness.shared("Economy/Market")
local MarketLayout = harness.shared("Economy/MarketLayout")

local folder, icons = process.args[1], process.args[2]
local width, height = tonumber(process.args[3]) or 1920, tonumber(process.args[4]) or 1080
local NOW = 1_800_000_000

local made = 0
local function new(id: string, count: number?, durability: number?): any
	made += 1
	local item = Inventory.new(id, `p{made}`)
	item.count, item.found = count, true
	item.durability = durability or item.durability
	Gunsmith.factory(item, function()
		made += 1
		return `p{made}`
	end)
	return item
end

local function save(name: string, sheet: any, back: string)
	fs.writeFile(`{folder}/{name}.html`, draw(sheet, width, height, back, icons))
end

local SELLERS = {
	"Lena_K",
	"oldwolf77",
	"Mikado",
	"JonasPlays",
	"tariq_x",
	"quietfox",
	"Bram_1998",
	"sunnyday",
	"Petra",
	"rookie_dan",
	"nightbus",
	"Ivo",
	"mossy",
	"KaffeeKalle",
}
local OFFERS = {
	{ "k45_bramble", 11200, 78 },
	{ "p9_warden", 6900, 64 },
	{ "cs9_linnet", 7400, 92 },
	{ "kp18_kestrel", 15900, 88 },
	{ "ar556_sentry", 21500, 71 },
	{ "ar556_sentry", 23900, 96 },
	{ "ar556_sentry", 26000, 100 },
	{ "dw7_flint", 31500, 90 },
	{ "tg55_alder", 29800, 58 },
	{ "va9_murmur", 44500, 100 },
	{ "pdw57_gale", 33000, 83 },
	{ "dw36_granit", 30500, 85 },
	{ "hn300_sable", 69000, 97 },
	{ "bh9_cicada", 19900, 90 },
	{ "bh9_cicada", 22500, 100 },
	{ "m12_harrow", 9800, 62 },
	{ "sw20_tanager", 38900, 99 },
	{ "k9r_harrier", 8100, 81 },
	{ "k45p_thorn", 8800, 94 },
	{ "hn16_meridian", 32000, 77 },
	{ "dw556_lancer", 41900, 100 },
	{ "bg50_colossus", 198000, 93 },
}
local shelf: { any } = {}
for i, offer in OFFERS do
	local gun = new(offer[1] :: string, nil, offer[3] :: number)
	local share = (offer[2] :: number) / (Items.get(gun.id) :: any).price
	Market.put(shelf, {
		id = `o{i}`,
		seller = if i == 9 then 1 else i + 10,
		name = SELLERS[i % #SELLERS + 1],
		price = math.floor(Market.value(gun) * share / 100) * 100,
		till = NOW + (i * 7919) % (47 * 3600) + 900,
		item = gun,
	}, NOW)
end
local rounds: { any } = {}
for i, count in { 60, 30, 120, 45, 90, 60, 20 } do
	Market.put(rounds, {
		id = `r{i}`,
		seller = i + 10,
		name = SELLERS[i + 3],
		price = math.floor(count * (70 + i * 9)),
		till = NOW + i * 11000,
		item = new("ammo_556_fmj", count),
	}, NOW)
end

local stash = new("@stash")
local cash = new("marks", 184500)
assert(Inventory.add(stash, cash) == nil)
local lot = new("ammo_556_fmj", 60)
for _, item in
	{
		lot,
		new("vk47_bastion", nil, 82),
		new("helmet_varrow_mt", nil, 24),
		new("gold_chain"),
		new("old_watch"),
		new("data_drive"),
		new("medkit_field"),
		new("electric_motor"),
		new("silver_coin"),
		new("rig_recce"),
		new("daypack"),
		new("surgery_suture"),
		new("circuit_board"),
		new("multitool"),
		new("grenade_frag"),
		new("coffee_can"),
		new("painkillers"),
		new("tourniquet"),
		new("duct_tape"),
		new("mag_ar556_30"),
		new("bandage"),
		new("chocolate_bar"),
		new("headset_quillmere_c3"),
		new("wrench_adjust"),
		new("spark_plugs"),
		new("pliers"),
	}
do
	if Items.get(item.id) then
		Inventory.add(stash, item)
	end
end

local function market(name: string, more: { [string]: any })
	local view: any = {
		width = width,
		height = height,
		unix = NOW,
		me = 1,
		level = 23,
		stash = stash,
		news = {},
		tab = "browse",
		shelf = "gun",
		counts = {
			gun = 22,
			magazine = 41,
			ammo = 118,
			armor = 36,
			worn = 19,
			bag = 27,
			medical = 53,
			food = 14,
			other = 87,
		},
		found = Market.page(shelf, nil, 1, NOW),
		sort = "price",
		down = false,
		afford = false,
		people = false,
		kindsFrom = 0,
		mine = {
			{ id = "m1", price = 29800, fee = 1490, till = NOW + 71000, item = new("tg55_alder", nil, 58) },
			{ id = "m2", price = 39000, fee = 1950, till = NOW + 122000, item = new("gold_chain") },
			{ id = "m3", price = 6300, fee = 495, till = NOW + 9000, item = new("ammo_556_fmj", 60) },
		},
		count = 1,
		price = 0,
		sellPage = 1,
	}
	for key, value in more do
		view[key] = value
	end
	save(name, (MarketLayout.solve(view)), "#0b0c0d")
end

market("market-locked", { level = 4 })
market("market-browse", { sure = "o3" })
-- As somebody at level 12 sees it: the traders' goods between those of players.
local both = harness.shared("Economy/TraderShelf").offers(
	"ammo",
	{
		stash = stash,
		traders = { quartermaster = { rep = 150, traded = 2_000_000, restock = 0, bought = {} } },
		progress = { xp = harness.shared("Progress/Levels").start(12), done = {}, quests = {}, open = {} },
	} :: any,
	NOW
)
table.move(rounds, 1, #rounds, #both + 1, both)
market("market-traders", { shelf = "ammo", found = Market.page(both, nil, 1, NOW), counts = {} })
market("market-new", {
	shelf = "ammo",
	level = 1,
	found = Market.page(both, nil, 1, NOW),
	counts = { ammo = #both },
})
market("market-afford", { found = Market.page({}, nil, 1, NOW), counts = {} })
market("market-mine", { tab = "mine" })
market("market-add", {
	tab = "add",
	pick = lot.uid,
	count = 60,
	price = 5100,
	others = Market.page(rounds, nil, 1, NOW, { sort = "worth" }).rows,
	lately = {
		count = 212,
		mean = 0.96,
		low = 0.78,
		high = 1.31,
		days = { 1.2, 1.31, 1.18, 1.05, 0, 0.98, 1.02, 0.9, 0.86, 0.84, 0.92, 0.96, 1.01, 0.94 },
	},
})
market("market-add-none", { tab = "add" })

-- Before the first raid: nothing but what everybody starts with.
save(
	"insurance-new",
	InsuranceLayout.solve({
		width = width,
		height = height,
		unix = NOW,
		me = 1,
		person = new("@person"),
		stash = stash,
		off = {},
		page = 1,
		parcels = {},
		news = {},
	}),
	"#000 url(soldier.jpg) center/100% 100%"
)
local person = new("@person")
local rifle = new("ar556_sentry", nil, 96)
rifle.parts.magazine = new("mag_ar556_30")
local rig, pack, spare = new("rig_grimwald_harrier"), new("pack_grimwald_trizip"), new("mag_ar556_30")
person.parts = {
	primary = rifle,
	holster = new("k45p_thorn"),
	helmet = new("helmet_clearholt_warden"),
	headset = new("headset_strake_freeman"),
	armor = new("carrier_strake_op6"),
	rig = rig,
	backpack = pack,
	melee = new("melee_ring7"),
}
for slot, item in person.parts do
	if Items.get(item.id) == nil then
		person.parts[slot] = nil
	end
end
Inventory.add(rig, spare)
Inventory.add(rig, new("mag_ar556_30"))
save(
	"insurance",
	InsuranceLayout.solve({
		width = width,
		height = height,
		unix = NOW,
		me = 1,
		person = person,
		stash = stash,
		off = { melee_ring7 = true, k45p_thorn = true },
		page = 1,
		parcels = {
			{
				id = "a",
				from = "insurance",
				at = NOW - 4000,
				till = NOW + 190000,
				items = { new("hn16_meridian"), new("helmet_pasgt"), new("rig_strap"), new("mag_ar556_30") },
			},
			{
				id = "b",
				from = "market",
				at = NOW - 90,
				till = NOW + 250000,
				items = { new("marks", 39000) },
			},
			{
				id = "c",
				from = "insurance",
				at = NOW + 4980,
				till = NOW + 300000,
				items = { new("dw7_flint"), new("daypack"), new("headset_quillmere_c3"), new("p9_warden") },
			},
			{
				id = "d",
				from = "insurance",
				at = NOW + 9900,
				till = NOW + 310000,
				items = { new("bh9_cicada"), new("rig_minnow"), new("helmet_steelpot") },
			},
		},
		news = {},
	}),
	"#000 url(soldier.jpg) center/100% 100%"
)
