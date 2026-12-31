--!strict
-- What kind of thing one is, finer than its colour on a tile: gun parts by where
-- they go, for one trader alone has hundreds. And what each kind is called.
local Gunsmith = require("../Gunsmith")
local Items = require("../Items")
local Traders = require("../Traders")

-- Gun parts by where they go: one trader has hundreds. What isn't here is a small part.
local PARTS: { [string]: string } = {
	optic = "sight",
	magnifier = "sight",
	irons = "sight",
	frontsight = "sight",
	leaf = "sight",
	mount = "mount",
	offset = "mount",
	magbase = "mount",
	rail_seg = "mount",
	rail_ext = "mount",
	muzzle = "muzzle",
	barrel = "barrel",
	gasblock = "barrel",
	gastube = "barrel",
	receiver = "barrel",
	slide = "barrel",
	dustcover = "barrel",
	tube = "barrel",
	handguard = "handguard",
	foregrip = "grip",
	pistolgrip = "grip",
	bipod = "grip",
	stock = "stock",
	cheek = "stock",
	buttpad = "stock",
	tactical = "light",
	switch = "light",
}
local Kinds = {}

-- Kinds of gun parts, in the order they are shown.
Kinds.parts = { "sight", "mount", "muzzle", "barrel", "handguard", "grip", "stock", "light", "piece" }

Kinds.names = {
	gun = "Guns",
	magazine = "Magazines",
	ammo = "Ammunition",
	armor = "Armor",
	worn = "Clothing",
	bag = "Rigs and bags",
	grenade = "Grenades",
	melee = "Melee",
	sight = "Sights",
	mount = "Mounts and rails",
	muzzle = "Muzzles",
	barrel = "Barrels and receivers",
	handguard = "Handguards",
	grip = "Grips and bipods",
	stock = "Stocks",
	light = "Lights and lasers",
	piece = "Small parts",
	tool = "Tools",
	quest = "For quests",
	medical = "Medicine",
	food = "Food",
	key = "Keys",
	case = "Cases",
	box = "Ammunition boxes",
	money = "Money",
	other = "Other things",
	valuable = "Valuables",
	swap = "Swaps",
} :: { [string]: string }

function Kinds.of(id: string): string
	local def = assert(Items.get(id), id)
	local kind = Traders.kind(def)
	local part = if kind == "part" then Gunsmith.part(id) else nil
	return if part then PARTS[part.kind] or "piece" else kind
end

-- What stands on the button for a kind: an item everyone knows. Without one it
-- is a word.
Kinds.icons = {
	gun = "vk47_bastion",
	magazine = "mag_ar556_30",
	ammo = "ammo_556_fmj",
	armor = "carrier_strake_op6",
	worn = "helmet_clearholt_warden",
	bag = "daypack",
	grenade = "grenade_frag",
	melee = "melee_k4",
	sight = "optic_holo_box",
	mount = "mount_riser_q",
	muzzle = "fh_cage",
	barrel = "barrel_p9_std",
	handguard = "hg_sentry_std",
	grip = "grip_vert_post",
	stock = "stock_sentry_std",
	light = "tac_light",
	piece = "ch_sentry_std",
	tool = "pliers",
	quest = "field_radio",
	medical = "medkit_field",
	food = "ration_can",
	key = "key_dock_cage",
	case = "case_items",
	box = "ammobox_556",
	money = "crowns",
	other = "electric_motor",
	valuable = "gold_chain",
} :: { [string]: string }

local sold: { [any]: { string } } = {} -- by what they offer, it never changes

-- The kinds of things a trader sells, gun parts from the front to the back before
-- everything else, and "swap" when they swap.
function Kinds.sold(trader: string): { string }
	local offers = Traders.offers(trader)
	if sold[offers] then
		return sold[offers]
	end
	local kinds: { string } = {}
	local swaps = false
	for _, offer in offers do
		if offer.wants then
			swaps = true
		elseif table.find(kinds, Kinds.of(offer.item)) == nil then
			table.insert(kinds, Kinds.of(offer.item))
		end
	end
	local came = table.clone(kinds)
	table.sort(kinds, function(a: string, b: string): boolean
		local first, second = table.find(Kinds.parts, a) or 99, table.find(Kinds.parts, b) or 99
		if first == second then
			return (table.find(came, a) :: number) < (table.find(came, b) :: number)
		end
		return first < second
	end)
	if swaps then
		table.insert(kinds, "swap")
	end
	sold[offers] = kinds
	return kinds
end

return Kinds
