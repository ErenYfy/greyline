--!strict
-- The smallest raid worth looking at: one gun, one soldier and the petrol
-- station. Our models have never been through Roblox, so these go up first
-- (docs/UPLOAD.md). tools/upload/first.luau lists what has to be uploaded for
-- it, and server/FirstLook builds it.
local Inventory = require("../Inventory")
local Items = require("../Items")
local Kit = require("../Inventory/Kit")
local Uniforms = require("../Wear/Uniforms")

local FirstLook = {}

FirstLook.ZONE = "Gas station"
FirstLook.UNIFORM = Uniforms.DEFAULT

-- On the forecourt, between the pumps. The player looks north at the soldier,
-- with the shop behind.
FirstLook.PLAYER = { 374, 0.2, 412 }
FirstLook.SOLDIER = { 374, 0.2, 401 }
FirstLook.FLOOR = { 380, 1, 408 }

-- What everybody starts with is only a hard hat, and helmets fit the tightest.
local HELMET = "helmet_varrow_hc"

-- The soldier in what every new player gets, but with a real helmet.
function FirstLook.soldier(newUid: Inventory.NewUid): Items.Item
	local person = Inventory.new("@person", newUid())
	Kit.give(person, Inventory.new("@stash", newUid()), newUid)
	assert(person.parts, "nothing on").helmet = nil
	local problem = Inventory.put(person, FirstLook.helmet(newUid), { holder = person.uid, slot = "helmet" })
	assert(problem == nil, "the helmet doesn't go on")
	return person
end

-- Another one lies on the ground, to pick up and wear.
function FirstLook.helmet(newUid: Inventory.NewUid): Items.Item
	return Inventory.new(HELMET, newUid())
end

return FirstLook
