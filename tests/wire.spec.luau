--!strict
-- The check that everything the pretend server sends and saves goes through.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local wire = require("./wire")

return {
	["what Roblox would change on the way is found"] = function()
		local own: any = {}
		own.me = own
		for name, value in
			{
				gap = { [1] = "a", [3] = "c" },
				mixed = { "a", name = "b" },
				keys = { [true] = 1 },
				call = { x = function() end },
				own = own,
			} :: { [string]: any }
		do
			assert(wire.problem({ { value } }, name) ~= nil, `{name} went through`)
		end
		for name, value in { place = harness.Vector3.zero, endless = math.huge } :: { [string]: any } do
			assert(wire.problem(value, name, true) ~= nil, `{name} was saved`)
			assert(wire.problem(value, name) == nil, `{name} can't be sent`)
		end
		assert(
			wire.problem({ list = { 1, 2 }, names = { a = { b = true } }, none = {} }, "fine", true) == nil
		)
	end,
	["the pretend server refuses them"] = function()
		local world = Server.new()
		local player = world.join(1, harness.Vector3.zero)
		assert(not pcall(function()
			world.net.event("Say"):FireClient(player, { [2] = "x" })
		end))
		assert(not pcall(function()
			instances.new("Part"):SetAttribute("Two words", 1)
		end))
	end,
}
