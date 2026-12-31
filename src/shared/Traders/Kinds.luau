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

return Kinds
