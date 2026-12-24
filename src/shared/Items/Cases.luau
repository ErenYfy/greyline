--!strict
-- Secure containers: what is inside comes home, however the raid ends. They
-- have no price, so they are never loot, for sale or insured. The bigger ones
-- come from the Broker (Traders/People).
local Types = require("./Types")

local function case(id: string, name: string, w: number, h: number, weight: number): Types.Def
	return {
		id = id,
		name = name,
		short = "Secure",
		size = { w = w, h = h },
		weight = weight,
		price = 0,
		stack = 1,
		slots = { "secure" },
		grids = { { w = w, h = h } },
	}
end

return {
	case("secure_box_s", "Small secure container", 2, 2, 0.6),
	case("secure_box_m", "Medium secure container", 3, 2, 0.9),
	case("secure_box_l", "Large secure container", 3, 3, 1.3),
}
