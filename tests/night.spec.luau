--!strict
-- What the pages before a raid say about the light, and who is warned.
local harness = require("./harness")

local Inventory = harness.shared("Inventory")
local Night = harness.shared("Raid/Night")
local Traders = harness.shared("Traders")

local made = 0
local function new(id: string): any
	made += 1
	return Inventory.new(id, `n{made}`)
end

return {
	["the light of a raid has a word and says when it turns"] = function()
		for hour, word in
			{ [3] = "Night", [5] = "Dawn", [12] = "Day", [17] = "Dusk", [19.5] = "Night", [27] = "Night" }
		do
			assert(Night.word(hour) == word, `{hour}: {Night.word(hour)}`)
		end
		assert(Night.turns(12) == nil and Night.turns(22) == nil)
		assert(Night.turns(17) == "Dark from 19:24", Night.turns(17))
		assert(Night.turns(2) == "Light from 04:48", Night.turns(2))
	end,

	["only who has nothing to see by is warned, and only for the dark"] = function()
		local person = new("@person")
		assert(Night.blind(person, 1) and Night.blind(person, 17))
		assert(Night.blind(person, 1) ~= Night.blind(person, 17), "it isn't dark yet")
		assert(not Night.blind(person, 15.5), "the last minutes don't count")
		assert(not Night.blind(person, 9) and not Night.blind(nil, 1))
		person.parts = { helmet = new("helmet_miner") }
		assert(not Night.blind(person, 1), "a miner's hat has a lamp")
		local gun = Traders.make("ar556_sentry", function()
			made += 1
			return `n{made}`
		end)
		person.parts = { primary = gun }
		assert(Night.blind(person, 1), "a gun without a lamp")
		local Gunsmith = harness.shared("Gunsmith")
		local fitted = false
		for _, spot in Gunsmith.spots(gun) do
			if not fitted and spot.part == nil then
				Gunsmith.swap(gun, spot.holder.uid, spot.slot.name, new("tac_combo"))
				fitted = not Night.blind(person, 1)
			end
		end
		assert(fitted, "a lamp on the gun is light enough")
	end,

	["what it advises is for sale"] = function()
		assert(string.find(Night.advice(), "Marks", 1, true), Night.advice())
	end,
}
