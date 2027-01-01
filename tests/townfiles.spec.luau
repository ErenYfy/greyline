--!strict
-- What the hideout fetches of the town, and in which order.
local harness = require("./harness")
local TownFiles = harness.shared("TownFiles")

local function seen(id: string, ...: number): any
	return { file = { kind = "m", id = id }, gaps = { ... } }
end

return {
	["what most starts need comes first, what nobody sees at first comes last"] = function()
		local files = TownFiles.order({
			seen("1", 500, 600, 700),
			seen("2", 100, 300, 300),
			seen("3", 300, 20, 300), -- right beside one start
			seen("4", 30, 10, 300), -- beside two
			seen("5", 100, 100, 300),
			seen("6", 190, 10000, 400),
		})
		local row = ""
		for _, file in files do
			row ..= file.id
		end
		assert(row == "435261", row)
	end,
	["the list comes back as it was written, also in several texts"] = function()
		local files = {}
		for i = 1, 20000 do
			files[i] = { kind = if i % 3 == 0 then "p" else "m", id = tostring(100000000000000 + i) }
		end
		local texts, count = TownFiles.write(files), 0
		assert(#texts == 2)
		for _, text in texts do
			assert(#text <= TownFiles.ROOM)
			for _, file in TownFiles.read(text) do
				count += 1
				assert(file.id == files[count].id and file.kind == files[count].kind)
			end
		end
		assert(count == #files)
		assert(#TownFiles.read("") == 0)
	end,
}
