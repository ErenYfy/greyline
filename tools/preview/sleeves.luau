--!strict
-- The meshes of a uniform on an arm of the first person, as moves_scene.js wants them.
local harness = require("../../tests/harness")
local Sleeve = harness.shared("View/Sleeve")

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

local dress = {}

local function add(into: { any }, pieces: { any })
	for _, piece in pieces do
		local size = piece.size
		table.insert(into, {
			name = piece.name,
			cframe = numbers(piece.cframe),
			size = { size.X, size.Y, size.Z },
		})
	end
end

function dress.arm(into: { any }, uniform: string?, side: string, arm: any)
	for _, which in if uniform then { "upper", "fore" } else {} do
		add(into, Sleeve.solve(uniform, side, which, arm[which]))
	end
end

function dress.leg(into: { any }, uniform: string?, block: any)
	if uniform then
		add(into, Sleeve.solve(uniform, "Left", "shin", block))
	end
end

return dress
