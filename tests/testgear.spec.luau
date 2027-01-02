--!strict
-- The built guns for the private test with a friend: Shared/TestGear.
local harness = require("./harness")
local GunLoad = harness.shared("Inventory/GunLoad")
local Fit = harness.shared("Gunsmith/Fit")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Server = require("./server")
local TestGear = harness.shared("TestGear")

local made = 0
local function uid(): string
	made += 1
	return `t{made}`
end

local function guns(stash: any): number
	local many = 0
	for _, item in Inventory.within(stash) do
		for _, kind in TestGear.guns do
			many += if item.id == kind.id then 1 else 0
		end
	end
	return many
end

local function first(on: boolean): any
	local game: any = Server.shared()
	game.places = { lobby = 1, raid = 2 }
	local world = Server.new(game)
	world.workspace:SetAttribute("TestGear", if on then true else nil)
	world.boot({}, "hideout")
	local player = world.join(1)
	world.pass(1)
	world.quit(player)
	return game.saved.player_1.stash
end

return {
	["every part goes on, and every gun is whole and loaded"] = function()
		for _, kind in TestGear.guns do
			local gun, wrong = TestGear.build(kind, uid)
			assert(#wrong == 0, table.concat(wrong, ", "))
			assert(#Gunsmith.missing(gun) == 0, `{kind.id} lacks something`)
			assert(Fit.fault(gun) == nil, `{kind.id} can't be like that`)
			local from = if kind.magazine then GunLoad.magazine(gun) else gun
			assert(from and #(from.rounds or {}) > 0, `{kind.id} is empty`)
		end
	end,

	["all of it has room in the first stash and survives a repair"] = function()
		local stash = Inventory.new("@stash", uid())
		local wrong = TestGear.give(stash, uid)
		assert(#wrong == 0, table.concat(wrong, ", "))
		assert(guns(stash) == #TestGear.guns)
		local out = Inventory.repair(stash, uid)
		assert(#out == 0, `{#out} things fell out`)
	end,

	["a new player has them only where the place says so"] = function()
		assert(guns(first(true)) == #TestGear.guns, "none with the switch on")
		assert(guns(first(false)) == 0, "given out without the switch")
	end,
}
