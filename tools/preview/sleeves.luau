--!strict
-- The meshes of a uniform on an arm of the first person, as moves_scene.js wants them.
local harness = require("../../tests/harness")
local Sleeve = harness.shared("View/Sleeve")

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

return function(into: { any }, uniform: string?, side: string, arm: any)
	for _, which in if uniform then { "upper", "fore" } else {} do
		for _, piece in Sleeve.solve(uniform, side, which, arm[which]) do
			local size = piece.size
			table.insert(into, {
				name = piece.name,
				cframe = numbers(piece.cframe),
				size = { size.X, size.Y, size.Z },
			})
		end
	end
end
