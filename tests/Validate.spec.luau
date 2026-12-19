--!strict
local Validate = require("../src/shared/Validate")
local T = require("./TestKit")

return {
	{
		name = "integer rejects NaN, fractions, ranges and other types",
		run = function()
			T.eq(Validate.integer(3, 0, 5), 3)
			T.eq(Validate.integer(0 / 0, 0, 5), nil, "NaN")
			T.eq(Validate.integer(1.5, 0, 5), nil, "fraction")
			T.eq(Validate.integer(6, 0, 5), nil, "above max")
			T.eq(Validate.integer("3", 0, 5), nil, "string")
			T.eq(Validate.integer(math.huge, 0, 5), nil, "inf")
		end,
	},
	{
		name = "string checks type, length and utf8",
		run = function()
			T.eq(Validate.string("abc", 5), "abc")
			T.eq(Validate.string("", 5), nil, "empty")
			T.eq(Validate.string("abcdef", 5), nil, "too long")
			T.eq(Validate.string("\255\254", 5), nil, "bad utf8")
			T.eq(Validate.string({}, 5), nil, "table")
		end,
	},
	{
		name = "boolean and oneOf",
		run = function()
			T.eq(Validate.boolean(false), false)
			T.eq(Validate.boolean(0), nil)
			T.eq(Validate.oneOf("Hideout", { "Hideout", "Raid" }), "Hideout")
			T.eq(Validate.oneOf("Admin", { "Hideout", "Raid" }), nil)
		end,
	},
}
