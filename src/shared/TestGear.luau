--!strict
-- Only for the private test with a friend: one fully built rifle, loaded magazines and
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
		id = "dw556_lancer",
		parts = {
			{ "barrel", "barrel_lancer_14" },
			{ "handguard/bottom", "grip_angle_fin" },
			{ "handguard/left", "tac_light" },
			{ "handguard/right", "tac_laser" },
			{ "handguard/left/switch", "sw_pressure" },
			{ "barrel/muzzle", "supp_556" },
			{ "pistolgrip", "pg_sentry_ergo" },
			{ "stock", "stock_ar_lock" },
			{ "stock/buttpad", "pad_ar_lock" },
			{ "stock/cheek", "cheek_riser" },
			{ "optic", "optic_dot_micro" },
			{ "magnifier", "optic_mag_3x" },
			{ "sling", "sling_strap" },
		},
		ammo = "ammo_556_fmj",
		magazine = "mag_ar_40",
		spares = 5,
		rounds = 180,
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
