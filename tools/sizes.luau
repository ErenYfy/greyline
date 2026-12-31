--!strict
-- Measures every item where it lies and writes src/shared/View/Sizes.luau. Run it
-- after a model has changed:
--   lune run tools/sizes
local fs = require("@lune/fs")
local harness = require("../tests/harness")
local sizes = require("../tests/sizes")

local lines = {
	"--!strict",
	"-- Made by tools/sizes.luau: how long, high and wide each item is where it lies, in",
	"-- studs. What isn't here has no model of its own and never lies in the open.",
	"return {",
}
for _, def in harness.shared("Items").list do
	local size = sizes.of(def)
	if size then
		table.insert(lines, string.format("\t%s = { %g, %g, %g },", def.id, size[1], size[2], size[3]))
	end
end
table.insert(lines, "} :: { [string]: { number } }")
fs.writeFile("src/shared/View/Sizes.luau", table.concat(lines, "\n") .. "\n")
print(#lines - 5, "items")
