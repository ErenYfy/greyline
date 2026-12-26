--!strict
-- Examining unknown things, and the keys 4 to 9.
local harness = require("./harness")
local Server = require("./server")
local Examine = harness.shared("Inventory/Examine")
local Inventory = harness.shared("Inventory")
local Layout = harness.shared("Menu/InventoryLayout")
local Moves = harness.shared("Menu/InventoryMoves")
local Quick = harness.shared("Inventory/Quick")
local Vector3 = harness.Vector3

local RARE = "" -- any dear helmet
for _, def in harness.shared("Items").list do
	if table.find(def.slots, "helmet") and def.price > 60000 then
		RARE = def.id
		break
	end
end

local function start(shared: any?): (any, any)
	local world = Server.new(shared)
	for _, name in { "GunServer", "InventoryServer", "Progress", "Habits", "Saves" } do
		world.load(name).start()
	end
	local player = world.join(1, Vector3.new(0, 3, 0))
	world.load("InventoryServer").wear(player, world.load("Saves").enter(player))
	world.pass(0.3)
	return world, player
end

return {
	["only dear things are unknown, and not twice"] = function()
		local rare, cheap = Inventory.new(RARE, "a"), Inventory.new("bandage", "b")
		local known = {}
		assert(Examine.unknown(known, rare) and not Examine.unknown(known, cheap))
		assert(Examine.learn(known, rare) == 1 and Examine.learn(known, rare) == 0)
		assert(not Examine.unknown(known, Inventory.new(RARE, "c")))
		-- In the lobby only what came out of a raid.
		assert(not Examine.hidden({}, rare, true) and Examine.hidden({}, rare, false))
		rare.found = true
		assert(Examine.hidden({}, rare, true))
	end,
	["an unknown thing shows no name and can only be examined, taken or dropped"] = function()
		local me, crate, rare = Inventory.new("@person", "me"), Inventory.new("@crate", "crate"), nil :: any
		rare = Inventory.new(RARE, "rare")
		assert(Inventory.add(crate, rare) == nil)
		local layout = Layout.solve({
			width = 1920,
			height = 1080,
			person = me,
			others = { crate },
			scroll = {},
			hidden = function(item: any)
				return item == rare
			end,
			keyOf = function()
				return "4"
			end,
		})
		assert(#layout.tiles == 1)
		local tile = layout.tiles[1]
		assert(tile.name == "?" and tile.note == "" and tile.hidden and tile.key == nil)
		local labels = {}
		for _, choice in Moves.choices({ me = me, crate = crate }, "me", "crate", rare, true) do
			table.insert(labels, choice.label)
		end
		assert(table.concat(labels, " ") == "Take Examine", table.concat(labels, " "))
	end,
	["examining takes a moment, is remembered and gives experience once"] = function()
		local world, player = start()
		local inventory, saves = world.load("InventoryServer"), world.load("Saves")
		local crate = Inventory.new("@crate", "crate")
		assert(Inventory.add(crate, Inventory.new(RARE, "rare")) == nil)
		inventory.open(crate, function()
			return Vector3.new(0, 3, 4)
		end)
		local data = saves.data(player)
		assert(data.known.ar556_sentry, "the start gun is known")
		world.ask(player, "InventoryAsk", "look", "crate")
		world.pass(3)
		world.ask(player, "InventoryAsk", "examine", "crate", "rare")
		world.pass(0.3)
		assert(not data.known[RARE])
		world.pass(3)
		assert(data.known[RARE] and world.last(player, "KnownItems")[1][RARE])
		assert(data.progress.xp == Examine.XP)
		world.ask(player, "InventoryAsk", "examine", "crate", "rare")
		world.pass(3)
		assert(data.progress.xp == Examine.XP)
		for _, bad in { "nothing", 4, {} } :: { any } do
			world.ask(player, "InventoryAsk", "examine", bad, bad)
		end
	end,
	["a key holds one kind, a kind sits on one key"] = function()
		local keys = {}
		Quick.set(keys, "4", "bandage")
		Quick.set(keys, "7", "bandage")
		assert(keys["4"] == nil and Quick.keyOf(keys, "bandage") == "7")
		Quick.set(keys, "7", "grenade_frag")
		assert(keys["7"] == "grenade_frag" and Quick.keyOf(keys, "bandage") == nil)
		Quick.set(keys, "7", "grenade_frag")
		assert(next(keys) == nil, "the same again takes it off")
		assert(not Quick.can("ar556_sentry") and not Quick.can("nothing"))
	end,
	["a key uses up the most used one, from the pockets or the rig"] = function()
		local me = Inventory.new("@person", "me")
		local bag = Inventory.new("daypack", "bag")
		me.parts = { backpack = bag, rig = Inventory.new("rig_grimwald_t56", "rig") }
		local inBag, full, used =
			Inventory.new("bandage", "x"), Inventory.new("bandage", "y"), Inventory.new("bandage", "z")
		assert(Inventory.add(bag, inBag) == nil)
		assert(Quick.find(me, "bandage") == nil, "a backpack is not at hand")
		full.uses, used.uses = 3, 1
		assert(Inventory.add(me.parts.rig, full) == nil)
		assert(Inventory.put(me, used, { holder = "me", grid = 1, x = 0, y = 0, turned = false }) == nil)
		assert(Quick.find(me, "bandage") == used)
	end,
	["keys are saved and nonsense is refused"] = function()
		local world, player = start()
		local data = world.load("Saves").data(player)
		world.ask(player, "QuickKeys", "4", "bandage")
		assert(data.keys["4"] == "bandage" and world.last(player, "QuickKeys")[1]["4"] == "bandage")
		for _, bad in
			{ { "3", "bandage" }, { "5", "ar556_sentry" }, { 5, "bandage" }, { "5", 5 }, { "5" } } :: { any }
		do
			world.pass(1)
			world.ask(player, "QuickKeys", bad[1], bad[2])
		end
		assert(data.keys["5"] == nil and data.keys["3"] == nil and data.keys["4"] == "bandage")
	end,
}
