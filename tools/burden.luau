--!strict
-- How much soldiers weigh when they go in, and on the way home with what there is to
-- find: real gear, real finds, packed until nothing more fits.
--
--   lune run tools/burden [how many] [places.json: a list of the map's places to search]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../tests/harness")
local AiKit = harness.shared("Ai/Kit")
local Inventory = harness.shared("Inventory")
local InventoryKit = harness.shared("Inventory/Kit")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local LootRoll = harness.shared("Inventory/LootRoll")
local Stamina = harness.shared("Stamina")
local street = require("../tests/street")

local TIMES = tonumber(process.args[1]) or 200
local places: { string } = if process.args[2]
	then serde.decode("json", fs.readFile(process.args[2]))
	else {
		"chest",
		"dresser",
		"cabinet",
		"jacket",
		"toolbox",
		"gunbox",
		"desk",
		"medbag",
		"bin",
		"stash",
	}

local made = 0
local function uid(): string
	made += 1
	return `b{made}`
end

-- What they put on over the free kit.
local GEAR: { { name: string, wears: { string } } } = {
	{ name = "free kit", wears = {} },
	{ name = "middle", wears = { "helmet_eldmark_ac", "carrier_lowline4" } },
	{ name = "top", wears = { "helmet_kordava_z12", "armor_rampart" } },
	{ name = "heaviest", wears = { "armor_citadel", "pack_rescue4" } },
}
-- Finds and bodies searched on the way, from the simulated raids.
local WAYS = {
	{ finds = 0, bodies = 0 },
	{ finds = 15, bodies = 1 },
	{ finds = 25, bodies = 2 },
	{ finds = 37, bodies = 3 },
}

local function dressed(wears: { string }): any
	local person, stash = Inventory.new("@person", uid()), Inventory.new("@stash", uid())
	InventoryKit.give(person, stash, uid)
	for _, id in wears do
		local slot = (Items.get(id) :: any).slots[1]
		local held = {}
		local old = person.parts[slot]
		for _, grid in (old and old.grids) or {} do
			for _, placed in grid do
				table.insert(held, placed.item)
			end
		end
		person.parts[slot] = nil
		if id == "carrier_lowline4" then
			person.parts.armor = nil
		end
		assert(
			Inventory.put(person, Inventory.new(id, uid()), { holder = person.uid, slot = slot }) == nil,
			id
		)
		for _, item in held do
			Inventory.stow(person, item)
		end
	end
	return person
end

for _, gear in GEAR do
	for _, way in WAYS do
		local random = street.dice(7)
		local weights = {}
		for _ = 1, TIMES do
			local person = dressed(gear.wears)
			-- Guns of the dead first: nobody leaves those.
			for _ = 1, way.bodies do
				local body = AiKit.make(Kinds.get("drifter"), 0.5, random, uid)
				for _, slot in { "primary", "secondary" } do
					local gun = body.parts[slot]
					if gun and Inventory.stow(person, gun) == nil then
						break
					end
				end
			end
			for _ = 1, way.finds do
				local item = LootRoll.at(places[1 + math.floor(random() * #places)], uid, random)
				if item and item.id ~= "@crate" then
					Inventory.stow(person, item)
				end
			end
			table.insert(weights, Inventory.weight(person))
		end
		table.sort(weights)
		local function at(share: number): number
			return weights[math.max(1, math.round(share * #weights))]
		end
		print(
			string.format(
				"%-9s %2d finds %d guns   %4.1f kg, usually %4.1f to %4.1f   load %.2f",
				gear.name,
				way.finds,
				way.bodies,
				at(0.5),
				at(0.1),
				at(0.9),
				Stamina.load(at(0.5), 1).share
			)
		)
	end
end
