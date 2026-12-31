--!strict
-- lune run tools/town_sky/colours: the colour of the mist for every picture of
-- the town's sky (Sky/Town), as "name red green blue".
local harness = require("../../tests/harness")
local Sky, Town = harness.shared("Sky"), harness.shared("Sky/Town")

for _, kind in { "cloudy", "rain" } do
	for step = 0, Town.STEPS do
		local look = Town.look(4.4 + step * 4.2 / Town.STEPS, Sky.kind(kind))
		print(look.sky, look.fog[1], look.fog[2], look.fog[3])
	end
end
