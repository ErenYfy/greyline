--!strict
-- The first of each kind somebody brings out of a raid (Progress/Collection).
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Awards = harness.shared("Progress/Awards")
local Collection = harness.shared("Progress/Collection")
local Features = harness.shared("Features")
local Handbook = harness.shared("Menu/Handbook")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kills = harness.shared("Raid/Kills")
local LootRoll = harness.shared("Inventory/LootRoll")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local RANGE = { build = function() end, hit = function() end }
local EXIT = Vector3.new(800, 5, 0)

local function marker(world: any, tag: string, at: any, id: string?)
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = CFrame.new(at), at, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	if id then
		part:SetAttribute("Id", id)
	end
end

local function carry(world: any, player: any, id: string, found: boolean)
	local item = Inventory.new(id, `carried_{id}`)
	item.found = found or nil
	local person = world.load("InventoryServer").person(player)
	assert(Inventory.add(person.parts.backpack, item) == nil, `no room for {id}`)
end

-- Somebody in a raid who fought, so that it counts, with one thing they found, one
-- they came with and some money. Then they get out.
local function out(shared: any, fought: boolean, more: ((world: any, player: any) -> ())?): (any, any, any)
	local world = Server.new(shared)
	marker(world, "PlayerSpawn", Vector3.new(0, 0, -700))
	marker(world, "Extract", EXIT, "rail_tunnel")
	world.boot({ Range = RANGE })
	local player = world.join(1)
	world.pass(0.5)
	world.load("InventoryServer").person(player).parts.backpack =
		Inventory.new("pack_grimwald_trizip", "pack")
	carry(world, player, "pliers", true)
	carry(world, player, "brass_lighter", false)
	carry(world, player, "marks", true)
	if more then
		more(world, player)
	end
	if fought then
		local model = instances.character(world.workspace)
		model:SetAttribute("Enemy", "foreman")
		world.load("Health").add(model)
		world
			.load("Health")
			.damage(model, "thorax", { damage = 500, penetration = 90, armorDamage = 1, by = player.Character })
	end
	local before = world.saved.player_1.progress.xp
	player.Character:PivotTo(CFrame.new(EXIT))
	world.load("Characters").moved(player, EXIT)
	world.pass(9)
	local result = world.last(player, "RaidResult")[1]
	assert(result.outcome == "extracted")
	return world, result, world.saved.player_1.progress.xp - before
end

return {
	["what counts is what can be found, and each of it can"] = function()
		local can: { [string]: boolean } = {}
		for _, place in LootRoll.places do
			for id in LootRoll.chances(place) do
				can[id] = true
			end
		end
		local all = 0
		for _, def in Items.list do
			if Collection.counts(def) then
				all += 1
				assert(can[def.id], `{def.id} counts, but nobody can find it`)
				assert(Collection.xp(def.id) > 0)
			end
		end
		assert(all > 1000)
		assert(
			Collection.xp("marks") == 0 and Collection.xp("secure_box_s") == 0 and Collection.xp("gone") == 0
		)
		assert(Collection.xp("soldier_tag") == Collection.XP["very rare"])
	end,
	["each kind counts once"] = function()
		local state = {}
		local haul = { { id = "pliers", count = 3, worth = 5 }, { id = "marks", count = 50, worth = 50 } }
		local new = Collection.add(state, haul)
		assert(#new == 1 and new[1] == "pliers" and Collection.worth(new) == Collection.xp("pliers"))
		assert(Collection.line({}, "pliers") and Collection.line(state, "pliers") == nil)
		assert(#Collection.add(state, haul) == 0 and Collection.kinds(state) == 1)
		local have, all = 0, 0
		for _, shelf in Handbook.shelves() do
			for _, group in shelf.groups do
				local mine, most = Collection.of(state, group.items)
				have, all = have + mine, all + most
			end
		end
		assert(have == 1 and all > 1000)
	end,
	["the page after the raid has a line for it that adds up"] = function()
		local xp, sum = Collection.worth({ "pliers", "medkit_field" }), 0
		local rows = Kills.gains({}, 900, 0, 5000, { "pliers", "medkit_field" })
		for _, row in rows do
			sum += row.xp
			assert(row.text ~= "First of their kind" or row.xp == xp and row.note == "2")
		end
		assert(sum == 5000)
	end,
	["somebody gets out: what they found is new, once, and is saved"] = function()
		local world, result, xp = out(nil, true)
		local data = world.saved.player_1
		assert(#result.new == 1 and result.new[1] == "pliers", "only what was found in there")
		assert(data.brought.pliers and not data.brought.brass_lighter and not data.brought.marks)
		assert(data.progress.record.kinds == 1)
		-- The same again, without anything new.
		local again, second, less = out(nil, true, function(other, player)
			other.load("Saves").data(player).brought.pliers = true
		end)
		assert(#second.new == 0 and again.saved.player_1.progress.record.kinds == nil)
		assert(xp - less == Collection.xp("pliers"))
	end,
	["nothing for running through"] = function()
		local world, result = out(nil, false)
		assert(result.through and result.new == nil and #result.haul == 2)
		assert(next(world.saved.player_1.brought) == nil)
	end,
	["nothing on a practice raid"] = function()
		local _, result = out(nil, true, function(world)
			world.workspace:SetAttribute("TestPractice", true)
		end)
		assert(result.practice and result.new == nil)
	end,
	["switched off there is none of it, and what was ticked stays"] = function()
		Features.collection = false
		local ok, problem = pcall(function()
			local world, result = out(nil, true, function(other, player)
				other.load("Saves").data(player).brought.tourniquet = true
			end)
			assert(#result.new == 0 and world.saved.player_1.brought.tourniquet)
			assert(Collection.line({}, "pliers") == nil)
			for _, award in Awards.all() do
				assert(string.sub(award.id, 1, 6) ~= "kinds_", award.id)
			end
		end)
		Features.collection = true
		assert(ok, problem)
	end,
	["awards for it come on the way"] = function()
		local progress = harness.shared("Progress/Quests").new()
		progress.record.kinds = 50
		local got = Awards.reached(progress)
		assert(got.kinds_50 and not got.kinds_250)
	end,
}
