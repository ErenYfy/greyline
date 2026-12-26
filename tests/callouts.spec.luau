--!strict
-- What players say to each other, on a real raid server.
local harness = require("./harness")
local Server = require("./server")
local CalloutLayout = harness.shared("Menu/CalloutLayout")
local Callouts = harness.shared("Callouts")
local Compass = harness.shared("Raid/Compass")
local Vector3 = harness.Vector3

return {
	["what was said can be read for a while, newest last"] = function()
		local said = {}
		for i = 1, 6 do
			Callouts.add(said, { who = `player {i}`, text = "Yes", at = i })
		end
		assert(#said == 4 and said[1].who == "player 3")
		Callouts.add(said, { who = "player 4", text = "No", at = 7 })
		assert(#said == 4 and said[4].text == "No" and said[1].who == "player 3")
		Callouts.pass(said, 7 + Callouts.STAY)
		assert(#said == 1 and said[1].who == "player 4")
		local words = {}
		for _, e in CalloutLayout.solve(0, 900, said) do
			table.insert(words, e.text)
		end
		assert(#CalloutLayout.solve(0, 900, {}) == 0 and table.concat(words, " ") == "player 4 No")
	end,
	["where it came from, in letters"] = function()
		assert(Compass.wind(0) == "N" and Compass.wind(350) == "N" and Compass.wind(50) == "NE")
		assert(Compass.wind(270) == "W")
	end,
	["what someone says reaches those in earshot and nobody else"] = function()
		local world = Server.new()
		world.boot({ Range = { build = function() end, hit = function() end } })
		local speaker = world.join(1, Vector3.new(0, 3, 0))
		local close, away = world.join(2, Vector3.new(50, 3, 0)), world.join(3, Vector3.new(150, 3, 0))
		world.pass(0.3)
		local heard = {}
		local ai = world.load("Ai")
		local hear = ai.hear
		ai.hear = function(...)
			table.insert(heard, { ... })
			hear(...)
		end
		world.ask(speaker, "Callout", "clear")
		assert(world.last(close, "Callout")[1] == 1 and world.last(close, "Callout")[2] == "clear")
		assert(world.last(speaker, "Callout") and world.last(away, "Callout") == nil)
		world.ask(speaker, "Callout", "contact")
		assert(world.last(away, "Callout")[2] == "contact")
		assert(#heard == 2 and heard[1][2] < heard[2][2] and heard[2][3] == speaker.Character)
		for _, bad in { "pain", 5, false, {}, "../x" } :: { any } do
			world.ask(speaker, "Callout", bad)
		end
		assert(#heard == 2)
		-- Nobody can shout without end.
		for _ = 1, 50 do
			world.ask(speaker, "Callout", "yes")
		end
		assert(#heard == 3, `{#heard}`)
		world.pass(10)
		local health = world.load("Health")
		for _ = 1, 20 do
			health.damage(speaker.Character, "head", { damage = 200, penetration = 90, armorDamage = 1 })
		end
		assert(not health.alive(speaker.Character))
		world.ask(speaker, "Callout", "yes")
		assert(#heard == 3, "the dead say nothing")
	end,
}
