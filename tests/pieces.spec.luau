--!strict
-- Guns in other hands are the light models, with the full one where there is none.
local harness = require("./harness")
local instances = require("./instances")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Pieces = harness.shared("Gunsmith/Pieces")

local ID = "ar556_sentry"

local function shelf(assets: any, name: string, ids: { string })
	local folder = instances.new("Model", name, assets)
	for _, id in ids do
		local model = instances.new("Model", id, folder)
		local part = instances.new("Part", "Trigger", model)
		part.CFrame = harness.CFrame.new()
	end
end

local function finder(assets: any): (shelf: string, id: string) -> any
	return function(name, id)
		local models = assets:FindFirstChild(name)
		return models and models:FindFirstChild(id)
	end
end

local function from(pieces: { any }): { [string]: number }
	local count = {}
	for _, piece in pieces do
		local name = piece.part.Parent.Parent.Name
		count[name] = (count[name] or 0) + 1
	end
	return count
end

return {
	["light where there is one, full where there is none, full in your own hands"] = function()
		local uid = 0
		local item = Inventory.new(ID, "gun")
		Gunsmith.factory(item, function()
			uid += 1
			return tostring(uid)
		end)
		item.parts.optic = { id = "mount_riser_tall", uid = "mount" }
		item.parts.optic.parts = { optic = { id = "optic_dot_micro", uid = "optic" } }
		local assets = instances.new("Model", "Assets")
		shelf(assets, "Guns", { ID })
		shelf(assets, "GunParts", { "mount_riser_tall", "optic_dot_micro" })
		local plain = from(Pieces.of(finder(assets), ID, item, true))
		assert(
			plain.Guns == 1 and plain.GunParts == 2 and not plain.GunsLite,
			"a gun without a light version is gone"
		)
		local needs = Pieces.needs(ID, item, true)
		assert(needs[1] == `GunsLite/{ID}` and table.find(needs, "GunPartsLite/optic_dot_micro"))
		shelf(assets, "GunsLite", { ID })
		shelf(assets, "GunPartsLite", { "optic_dot_micro" })
		local light = from(Pieces.of(finder(assets), ID, item, true))
		assert(light.GunsLite == 1 and light.Guns == nil)
		assert(light.GunPartsLite == 1 and light.GunParts == 1)
		local own = from(Pieces.of(finder(assets), ID, item))
		assert(own.Guns == 1 and own.GunParts == 2 and own.GunsLite == nil and own.GunPartsLite == nil)
	end,
}
