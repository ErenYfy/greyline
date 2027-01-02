--!strict
-- Only for the private test with a friend: fully built guns, loaded magazines and
-- loose rounds in everybody's first stash. Saves gives them out where the place has
-- the switch TestGear on. The project files never have it.
local Gunsmith = require("./Gunsmith")
local GunLoad = require("./Inventory/GunLoad")
local Inventory = require("./Inventory")
local Items = require("./Items")
local Types = require("./Items/Types")

type Item = Types.Item
type Gun = {
	id: string,
	parts: { { string } }, -- where, and what goes there; nothing takes off what is there
	ammo: string,
	magazine: string?,
	spares: number, -- more magazines, loaded
	rounds: number, -- loose ones
}

local TestGear = {}

TestGear.guns = {
	{
		id = "ar556_sentry",
		parts = {
			{ "handguard/bottom", "grip_angle_fin" },
			{ "handguard/left", "tac_light" },
			{ "handguard/right", "tac_laser" },
			{ "muzzle", "supp_556" },
			{ "pistolgrip", "pg_sentry_ergo" },
			{ "stock", "stock_ar_lock" },
			{ "charging", "ch_sentry_ext" },
			{ "optic", "optic_holo_box" },
			{ "magnifier", "optic_mag_3x" },
		},
		ammo = "ammo_556_fmj",
		magazine = "mag_ar_40",
		spares = 3,
		rounds = 120,
	},
	{
		id = "vk74_stray",
		parts = {
			{ "handguard", "hg_vk_quad" },
			{ "handguard/bottom", "grip_vert_post" },
			{ "handguard/left", "tac_light" },
			{ "handguard/right", "tac_laser" },
			{ "muzzle", "supp_545" },
			{ "pistolgrip", "pg_vk_ergo" },
			{ "stock", "stock_vk_crest" },
			{ "charging", "ch_vk_ext" },
			{ "optic", "mount_dovetail_rail" },
			{ "optic/optic", "optic_dot_patrol" },
		},
		ammo = "ammo_545_fmj",
		magazine = "mag_vk74_45",
		spares = 3,
		rounds = 120,
	},
	{
		id = "sr308_longrun",
		parts = {
			{ "handguard" },
			{ "barrel/gasblock", "gas_heavy_low" },
			{ "handguard", "hg_heavy_mlok" },
			{ "handguard/bottom", "bipod_fern_rail" },
			{ "handguard/left", "tac_scout" },
			{ "barrel/muzzle", "supp_308" },
			{ "pistolgrip", "pg_ar_ergo" },
			{ "stock", "stock_longrun_prec" },
			{ "optic", "mount_cantilever" },
			{ "optic/optic", "optic_lpvo_10" },
		},
		ammo = "ammo_308_fmj",
		magazine = "mag_sr308_20",
		spares = 3,
		rounds = 80,
	},
	{
		id = "vd98_boreal",
		parts = {
			{ "muzzle", "supp_boreal" },
			{ "stock", "stock_boreal_alu" },
			{ "stock/buttpad", "pad_recoil_pro" },
			{ "optic", "optic_20x_ridge" },
		},
		ammo = "ammo_762x54_fmj",
		magazine = "mag_boreal_10",
		spares = 3,
		rounds = 40,
	},
	{
		id = "vs9_hush",
		parts = {
			{ "handguard", "hg_vs9_rail" },
			{ "handguard/bottom", "grip_stubby" },
			{ "handguard/left", "tac_light_compact" },
			{ "handguard/right", "tac_laser_slim" },
			{ "stock", "stock_vs9_mod" },
			{ "optic", "mount_dovetail_rail" },
			{ "optic/optic", "optic_4x_tube" },
		},
		ammo = "ammo_9x39_sub",
		magazine = "mag_vs9_30",
		spares = 3,
		rounds = 100,
	},
	{
		id = "lmg556_anvil",
		parts = {
			{ "handguard", "hg_anvil_rail" },
			{ "handguard/left", "tac_light" },
			{ "handguard/right", "tac_laser" },
			{ "handguard/bottom", "grip_vert_tread" },
			{ "barrel/muzzle", "comp_556_large" },
			{ "stock", "stock_anvil_collapse" },
			{ "optic", "optic_3x_prism" },
		},
		ammo = "ammo_556_fmj",
		magazine = "mag_anvil_200",
		spares = 1,
		rounds = 0,
	},
	{
		id = "cs12_marl",
		parts = {
			{ "tube", "tube_marl_7" },
			{ "handguard", "hg_marl_rail" },
			{ "handguard/bottom", "grip_stubby" },
			{ "side", "tac_light" },
			{ "muzzle", "choke_12_full" },
			{ "optic", "optic_dot_wellhead" },
		},
		ammo = "ammo_12_buck",
		spares = 0,
		rounds = 60,
	},
	{
		id = "pdw57_gale",
		parts = {
			{ "rail_ext", "hg_gale_sides" },
			{ "rail_ext/side", "tac_combo" },
			{ "muzzle", "supp_gale" },
		},
		ammo = "ammo_57_fmj",
		magazine = "mag_pdw57_50",
		spares = 3,
		rounds = 120,
	},
	{
		id = "kp18_kestrel",
		parts = {
			{ "barrel", "barrel_ember_long" },
			{ "muzzle", "supp_9_obs" },
			{ "optic", "mount_ember_plate" },
			{ "optic/dot", "optic_rd_pip" },
			{ "tactical", "tac_combo" },
			{ "stock", "stock_kp18_wire" },
		},
		ammo = "ammo_9mm_fmj",
		magazine = "mag_kp18_33",
		spares = 3,
		rounds = 100,
	},
	{
		id = "p9_warden",
		parts = {
			{ "barrel", "barrel_p9_thread" },
			{ "barrel/muzzle", "supp_9_45" },
			{ "optic", "optic_rd_pip" },
			{ "tactical", "tac_combo" },
		},
		ammo = "ammo_9mm_fmj",
		magazine = "mag_p9_21",
		spares = 3,
		rounds = 50,
	},
} :: { Gun }

-- Puts one part on, or takes off what is there. Returns why not.
local function fit(gun: Item, where: string, id: string?, newUid: Inventory.NewUid): string?
	for _, spot in Gunsmith.spots(gun) do
		if spot.path == where then
			local part = if id then Inventory.new(id, newUid()) else nil
			local _, problem = Gunsmith.swap(gun, spot.holder.uid, spot.slot.name, part)
			return problem
		end
	end
	return "no such place"
end

local function loaded(id: string, ammo: string, newUid: Inventory.NewUid): Item
	local magazine = Inventory.new(id, newUid())
	local def = assert(Items.get(id), id)
	magazine.rounds = table.create(assert(def.magazine, id).size, ammo)
	return magazine
end

-- One of them with everything on it and loaded, and what didn't go on.
function TestGear.build(kind: Gun, newUid: Inventory.NewUid): (Item, { string })
	local gun = Inventory.new(kind.id, newUid())
	Gunsmith.factory(gun, newUid)
	local wrong: { string } = {}
	for _, part in kind.parts do
		local problem = fit(gun, part[1], part[2], newUid)
		if problem then
			table.insert(wrong, `{kind.id} {part[1]} {part[2]}: {problem}`)
		end
	end
	if kind.magazine then
		local parts: { [string]: Item } = gun.parts or {}
		parts.magazine = loaded(kind.magazine, kind.ammo, newUid)
		gun.parts = parts
	else
		GunLoad.fill(gun, kind.ammo, 1)
	end
	return gun, wrong
end

-- Everything into this stash. Returns what didn't work, for the log.
function TestGear.give(stash: Item, newUid: Inventory.NewUid): { string }
	local wrong: { string } = {}
	local function add(item: Item)
		if Inventory.add(stash, item) then
			table.insert(wrong, `no room for {item.id}`)
		end
	end
	for _, kind in TestGear.guns do
		local gun, off = TestGear.build(kind, newUid)
		table.move(off, 1, #off, #wrong + 1, wrong)
		add(gun)
	end
	for _, kind in TestGear.guns do
		for _ = 1, kind.spares do
			add(loaded(assert(kind.magazine), kind.ammo, newUid))
		end
		local left, stack = kind.rounds, assert(Items.get(kind.ammo), kind.ammo).stack
		while left > 0 do
			local rounds = Inventory.new(kind.ammo, newUid())
			rounds.count = math.min(left, stack)
			left -= stack
			add(rounds)
		end
	end
	return wrong
end

return TestGear
