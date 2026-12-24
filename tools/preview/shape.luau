--!strict
-- The size of an item and of its meshes, out of its rig.json, like ItemView
-- reads them from the model in the game.
local harness = require("../../tests/harness")
local Vector3 = harness.Vector3

local STUD = 0.28 -- metres

return function(rig: any): any
	local low, high = Vector3.one * 100, Vector3.one * -100
	local pieces = {}
	for name, mesh in rig.meshes or {} do
		local a = Vector3.new(mesh.min[1], mesh.min[2], mesh.min[3]) / STUD
		local b = Vector3.new(mesh.max[1], mesh.max[2], mesh.max[3]) / STUD
		low, high = low:Min(a), high:Max(b)
		pieces[name] = { middle = (a + b) / 2, size = b - a }
	end
	return { size = high - low, pieces = pieces }
end
