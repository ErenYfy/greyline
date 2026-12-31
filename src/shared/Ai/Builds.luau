--!strict
-- What enemies have put on their guns. A build is a list of steps: each step
-- names parts that do the same job, and the first of them (shuffled) that goes on
-- this gun is put on. What fits is decided by the Gunsmith alone, so one build
-- works for every gun, and a new part in a list shows up by itself. Everything
-- really is on the gun: it changes how they shoot, and drops with it.
local Fit = require("../Gunsmith/Fit")
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Kinds = require("./Kinds")
local Parts = require("../Gunsmith/Parts")

type Step = { string }
type Build = { Step }
type Shots = Guns.Gun

local LEAST, HELPS = 0.8, 0.12 -- how much steadier a scope makes them at most, and how fast

local Builds = {}

-- Rails and sights for guns that have no rail on top.
local MOUNTS: Step = {
	"mount_m12_rail",
	"mount_vm91_side",
	"mount_thistle_rail",
	"mount_claw_hornet",
	"mount_vp54_feed",
	"mount_murmur_top",
	"mount_marl_saddle",
	"mount_rampart_rail",
}
local EAST_RAIL: Step = { "mount_dovetail_rail", "mount_dovetail_low", unpack(MOUNTS) }

local CHANCE: { [Step]: number } = {} -- of a step, always when it isn't here

local function maybe(chance: number, step: Step): Step
	CHANCE[step] = chance
	return step
end

local TASTES: { [string]: { Build } } = {
	-- Whatever turned up: old wood, tape, a torch on a ring around the barrel.
	rough = {
		{
			{ "hg_vk_wood", "hg_paladin_wood", "hg_sentry_round", "hg_vk_poly", "hg_rampart_poly" },
			{ "stock_vk_wood", "stock_ar_fixed", "stock_vk_under", "stock_b20_pistol", "stock_vm91_cut" },
			{
				"pg_ar_wood",
				"pg_vk_plum",
				"pg_regent_wood",
				"pg_heron_wood",
				"pg_linnet_wood",
				"pg_harrier_wood",
			},
			maybe(0.7, { "optic_dot_side", "optic_ploughman" }),
			maybe(0.6, { "bayonet_vk", "bayonet_vm91", "ch_m12_shells", "choke_b20_set" }),
		},
		{
			{ "hg_vk_poly", "hg_sentry_poly", "hg_talon_slim", "hg_rampart_poly", "hg_sentry_round" },
			{ "stock_vk_fold", "stock_ar_lite", "stock_vk_under", "stock_light_wire" },
			{
				"pg_vk_rubber",
				"pg_ar_ergo",
				"pg_regent_rubber",
				"pg_wren_rubber",
				"pg_thorn_rubber",
				"pg_linnet_rubber",
			},
			maybe(0.5, { "pad_vk_launcher", "pad_slim", "pad_ar_lock" }),
			maybe(0.7, { "tac_barrel_ring", "tac_hornet_ring" }),
			maybe(0.7, { "tac_light_pointer", "tac_light" }),
		},
		{
			{
				"comp_vk_vane",
				"comp_556_hook",
				"comp_hornet",
				"comp_thorn",
				"choke_12_cyl",
				"choke_12_full",
				"comp_54_ridge",
			},
			{ "pg_vk_lite", "pg_vk_saw", "pg_ar_short", "pg_sentry_vert", "pg_harrier_slim" },
			maybe(0.6, { "irons_vk_glow", "irons_fiber_alder", "irons_glow_g", "irons_glow_thorn" }),
			maybe(0.6, { "ch_vk_ext", "ch_sentry_ext", "ch_hornet_big", "ch_m12_shells" }),
			maybe(0.6, { "optic_dot_pane", "optic_dot_sprat", "optic_reflex_rook" }),
		},
	},
	-- Somebody spent money on it, one matching thing after the other.
	kept = {
		{
			{
				"hg_vk_quad",
				"hg_m12_light",
				"hg_thistle_rail",
				"hg_granit_rail",
				"hg_hornet_rail",
				"hg_talon_rail",
				"hg_vs12_rail",
			},
			{
				"stock_vk_crest",
				"stock_ar_lock",
				"stock_sentry_mod",
				"stock_m12_spacer",
				"stock_granit_tele",
				"stock_hornet_retract",
			},
			{ "pg_vk_ergo", "pg_ar_tread", "pg_sentry_ergo", "pg_talon_ergo" },
			EAST_RAIL,
			{ "optic_dot_patrol", "optic_dot_micro", "optic_holo_box", "optic_dot_wellhead", "optic_rd_pip" },
			{ "grip_vert_post", "grip_vert_tread", "grip_stubby" },
			{ "tac_light", "tac_light_compact", "tac_scout_mini" },
			maybe(0.6, { "comp_vk_vane", "comp_556", "comp_556_large", "comp_hornet", "choke_12_full" }),
		},
		{
			{
				"hg_vk_full",
				"hg_m12_mlok",
				"hg_thistle_rail",
				"hg_granit_rail",
				"hg_hornet_wide",
				"hg_talon_rail",
				"hg_vs9_rail",
			},
			{
				"stock_vk_fold",
				"stock_ar_defender",
				"stock_light_wire",
				"stock_m12_spacer",
				"stock_hornet_k_pdw",
			},
			{ "pg_vk_saw", "pg_ar_battle", "pg_ar_modular" },
			maybe(0.5, { "optic_bastion", "optic_tulip", "optic_4x_sentinel" }),
			MOUNTS,
			{ "optic_dot_drum", "optic_prism_lantern", "optic_holo_short", "optic_dot_closed" },
			{ "grip_angle_short", "grip_hook_short", "grip_barrier" },
			{ "tac_laser_pointer", "tac_light", "tac_scout" },
			maybe(0.6, { "fh_vk_4prong", "fh_4prong", "fh_crown", "fh_vk_vane2" }),
		},
	},
	-- Issued: everybody in the line has nearly the same.
	issue = {
		{
			{ "barrel_sentry_14" },
			{ "stock_ar_lancer_slim" },
			{ "pg_ar_tread" },
			{ "optic_dot_patrol", "optic_dot_tube" },
			{ "grip_vert_post", "grip_vert_long" },
			{ "tac_scout" },
			{ "fh_3prong" },
		},
		{
			{ "barrel_sentry_14" },
			{ "stock_ar_storage" },
			{ "pg_ar_tread" },
			{ "optic_3x_prism", "optic_4x_tube" },
			{ "grip_vert_long", "grip_pod" },
			{ "tac_light_harbor" },
			{ "comp_556" },
		},
		{
			{ "stock_ar_lancer_slim" },
			{ "optic_holo_box", "optic_holo_mini" },
			{ "grip_stubby", "grip_angle_short" },
			{ "tac_combo" },
			{ "fh_crown", "comp_hornet" },
		},
	},
	-- The night shift: black, short, made for the dark.
	night = {
		{
			{ "hg_vk_full", "hg_anvil_rail", "hg_sentry_short" },
			{ "barrel_falke_12", "barrel_anvil_para", "barrel_sentry_10" },
			{ "stock_vk_crest", "stock_ar_viper", "stock_anvil_collapse" },
			{ "pg_vk_hook", "pg_sentry_skel" },
			EAST_RAIL,
			{ "optic_holo_mini", "optic_holo_short", "optic_dot_closed" },
			{ "grip_hook_tilt", "grip_loop", "grip_rake" },
			{ "tac_light_harbor" },
			{ "tac_laser_pointer" },
			{ "comp_vk_vane", "fh_snout", "comp_556_racer" },
		},
		{
			{ "hg_vk_mlok", "hg_anvil_rail" },
			{ "stock_vk_fold", "stock_ar_lock", "stock_anvil_collapse" },
			{ "pg_vk_saw", "pg_ar_battle" },
			EAST_RAIL,
			{ "optic_prism_lantern", "optic_dot_drum", "optic_2x_prism" },
			{ "grip_vert_kern", "grip_vert_tread", "grip_vert_long" },
			{ "tac_scout" },
			{ "fh_vk_4prong", "fh_blast", "fh_4prong" },
		},
	},
	-- Long guns that never leave the window.
	far = {
		{
			{ "mount_vm91_side", "mount_vm91_arch" },
			{ "optic_ploughman", "optic_tulip", "optic_4x_tube", "optic_hunt_9" },
			{ "bipod_strider", "bipod_vd54" },
			{ "pad_recoil_pro", "pad_thick_gel", "cheek_vd54" },
			maybe(0.5, { "brake_vm91", "comp_54_ridge", "fh_308_prong" }),
		},
		{
			{ "stock_vm91_chassis", "stock_vd54_fold", "stock_ar_storage", "stock_boreal_alu" },
			{ "mount_vm91_side", "mount_vm91_scout" },
			{ "optic_ploughman", "optic_hyperion", "optic_steppe", "optic_4x_tube" },
			{ "bipod_fern", "bipod_strider", "bipod_vd54" },
			{ "pad_ar_lock", "cheek_vd54" },
		},
	},
	-- One of a kind each.
	foreman = {
		{
			{ "hg_vs12_rail" },
			{ "stock_vk_tube_heavy" },
			{ "pg_vk_hook" },
			{ "mount_dovetail_rail" },
			{ "optic_holo_box" },
			{ "grip_loop" },
			{ "tac_light_harbor" },
			{ "tac_laser_combo" },
			{ "brake_12_port" },
		},
	},
	-- Nothing that shines or makes a sound.
	hush = {
		{ { "supp_bramble" }, maybe(0.5, { "pad_slim", "stock_light_wire" }) },
	},
	dispatcher = {
		{
			{ "barrel_vigil_16" },
			{ "stock_vigil_thin" },
			{ "pg_ar_modular" },
			{ "optic_lpvo_8" },
			{ "grip_vert_mlok" },
			{ "tac_scout" },
			{ "supp_556_long" },
		},
	},
	nils = {
		{
			{ "hg_vp54_rail" },
			{ "stock_vp54_fold" },
			{ "mount_vp54_feed" },
			{ "optic_dot_drum" },
			{ "grip_vert_long" },
			{ "tac_laser" },
			{ "tac_light" },
		},
	},
	arvid = { { { "optic_holo_mini" }, { "supp_sable9" } } },
	ferryman = {
		{
			{ "hg_vs9_rail" },
			{ "optic_nv_east" },
			{ "grip_angle_fin" },
			{ "tac_laser_slim" },
		},
	},
	undertaker = {
		{
			{ "stock_vm91_chassis" },
			{ "mount_vm91_arch", "mount_vm91_side" },
			{ "optic_ploughman", "optic_6x_ranger" },
			{ "bipod_fern" },
			{ "pad_recoil_pro" },
			{ "supp_vm91" },
		},
	},
}
Builds.tastes = TASTES

-- Not every gun takes what a build names. Then something else that goes on it,
-- until there is this much, none of it dearer than this.
local FILL: { [string]: { least: number, price: number } } = {
	rough = { least = 2, price = 9500 },
	kept = { least = 3, price = 18500 },
	issue = { least = 4, price = 25000 },
	night = { least = 5, price = 25000 },
	far = { least = 3, price = 25000 },
}
-- What people look for first.
local WANTED = {
	"mount",
	"optic",
	"tactical",
	"foregrip",
	"pistolgrip",
	"muzzle",
	"irons",
	"stock",
	"slide",
	"handguard",
}
local MOST_ZOOM = 1.9 -- more is for people who stay where they are

local spares: { [string]: { string } } = {} -- by kind, cheapest first
for _, part in Parts.list do
	local def = Items.get(part.id)
	if def and part.made and table.find(WANTED, part.kind) and not def.trophy then
		local quiet = string.sub(part.id, 1, 5) == "supp_"
		local far = part.kind == "optic" and Fit.zoom(part.id) > MOST_ZOOM
		local short = part.kind == "stock" and string.find(part.id, "pistol", 1, true) ~= nil
		if not quiet and not far and not short then
			local list = spares[part.kind] or {}
			table.insert(list, part.id)
			spares[part.kind] = list
		end
	end
end

local function shuffled(step: Step, random: () -> number): { string }
	local ids: { string } = {}
	for _, id in step do
		table.insert(ids, math.floor(random() * (#ids + 1)) + 1, id)
	end
	return ids
end

-- Puts this part on the first place it goes, on top only if there is no other.
-- `own` are the parts that stay where they are.
local function put(gun: Items.Item, id: string, own: { [string]: boolean }, newUid: Inventory.NewUid): boolean
	local places = Gunsmith.spots(gun)
	table.sort(places, function(a: Gunsmith.Spot, b: Gunsmith.Spot): boolean
		local up, other = a.slot.name == "top", b.slot.name == "top"
		return if up == other then a.path < b.path else other
	end)
	for _, spot in places do
		if spot.closed or (spot.item and own[spot.item.uid]) then
			continue
		end
		if spot.item and spot.item.id == id then
			own[spot.item.uid] = true
			return true
		end
		if not Fit.fits(gun.id, spot.slot, id) then
			continue
		end
		local new = Inventory.new(id, newUid())
		if Gunsmith.check(gun, spot.holder.uid, spot.slot.name, new) == nil then
			Gunsmith.swap(gun, spot.holder.uid, spot.slot.name, new)
			own[new.uid] = true
			return true
		end
	end
	return false
end

-- The first of these that goes on the gun somewhere.
function Builds.one(gun: Items.Item, ids: { string }, newUid: Inventory.NewUid)
	for _, id in ids do
		if put(gun, id, {}, newUid) then
			return
		end
	end
end

local function count(own: { [string]: boolean }): number
	local many = 0
	for _ in own do
		many += 1
	end
	return many
end

local function fill(
	gun: Items.Item,
	least: number,
	price: number,
	own: { [string]: boolean },
	random: () -> number,
	newUid: Inventory.NewUid
)
	for _, kind in WANTED do
		if count(own) >= least then
			return
		end
		local ids = {}
		for _, id in shuffled(spares[kind] or {}, random) do
			if (Items.get(id) :: Items.Def).price <= price then
				table.insert(ids, id)
			end
		end
		for _, spot in Gunsmith.spots(gun) do
			if spot.closed or spot.item and own[spot.item.uid] or not table.find(spot.slot.kinds, kind) then
				continue
			end
			local done = false
			for _, id in ids do
				if (spot.item == nil or spot.item.id ~= id) and Fit.fits(gun.id, spot.slot, id) then
					local new = Inventory.new(id, newUid())
					if Gunsmith.check(gun, spot.holder.uid, spot.slot.name, new) == nil then
						Gunsmith.swap(gun, spot.holder.uid, spot.slot.name, new)
						own[new.uid] = true
						done = true
						break
					end
				end
			end
			if done then
				break
			end
		end
	end
end

-- Puts one of this taste's builds on a gun that is complete already.
function Builds.fit(gun: Items.Item, taste: string, random: () -> number, newUid: Inventory.NewUid)
	local builds = assert(TASTES[taste], `no taste {taste}`)
	local own: { [string]: boolean } = {}
	for _, step in builds[math.floor(random() * #builds) + 1] do
		if random() >= (CHANCE[step] or 1) then
			continue
		end
		for _, id in shuffled(step, random) do
			if put(gun, id, own, newUid) then
				break
			end
		end
	end
	local more = FILL[taste]
	if more then
		fill(gun, more.least, more.price, own, random, newUid)
	end
end

-- The same skill with what is on this gun: `built` is the gun with its parts,
-- `plain` the way it left the factory.
function Builds.used(skill: Kinds.Skill, built: Shots, plain: Shots): Kinds.Skill
	local own = table.clone(skill)
	own.kick *= built.recoil.climb / math.max(plain.recoil.climb, 1e-3)
	own.settle *= built.aimTime / plain.aimTime
	-- Seeing the target bigger helps, though never as much as it says on the scope.
	own.steady *= math.max(LEAST, (built.aimZoom / plain.aimZoom) ^ HELPS)
	return own
end

return Builds
