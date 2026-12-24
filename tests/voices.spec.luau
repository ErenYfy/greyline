--!strict
-- Who says what: enemies' lines, and what players say on a real raid server.
local harness = require("./harness")
local Server = require("./server")
local Calls = harness.shared("Raid/Calls")
local Kinds = harness.shared("Ai/Kinds")
local Voices = harness.shared("Voices")
local Vector3 = harness.Vector3

return {
	["enemies say what fits what they do"] = function()
		assert(Voices.react("patrol", "check") == "heard")
		assert(Voices.react("stare", "shoot") == "seen")
		assert(Voices.react("shoot", "search") == "search")
		assert(Voices.react("search", "patrol") == "clear")
		assert(Voices.react("cover", "dodge") == "grenade")
		assert(Voices.react("shoot", "blind") == "blind")
		assert(Voices.react("patrol", "patrol") == nil and Voices.react("shoot", nil) == nil)
	end,
	["friends don't talk over each other, but anyone can cry out"] = function()
		local here, far = Vector3.new(0, 0, 0), Vector3.new(500, 0, 0)
		local said = { { at = 10, by = "a", position = here } }
		assert(not Voices.may(said, "a", here, 12) and not Voices.may(said, "b", here, 11))
		assert(Voices.may(said, "b", far, 11) and Voices.may(said, "b", here, 12))
		assert(Voices.may(said, "a", here, 14) and #said == 0)
		assert(Voices.cry("death") and Voices.cry("surrender") and not Voices.cry("reload"))
	end,
	["every kind of enemy, every player and every call has a voice"] = function()
		for _, kind in Kinds do
			if type(kind) == "table" and kind.id then
				for _, roll in { 0, 0.5, 0.999, 1 } do
					assert(string.match(Voices.enemy(kind.id, roll), "^local%d$"))
				end
			end
		end
		for id = 1, 9 do
			assert(string.match(Voices.player(id), "^contractor[123]$"))
		end
		for kind, line in Voices.CALLS do
			assert(Calls.known(kind) and Voices.line(line), kind)
		end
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
		world.ask(speaker, "Voice", "clear")
		assert(world.last(close, "Voice")[1] == 1 and world.last(close, "Voice")[2] == "clear")
		assert(world.last(speaker, "Voice") and world.last(away, "Voice") == nil)
		world.ask(speaker, "Voice", "contact")
		assert(world.last(away, "Voice")[2] == "contact")
		assert(#heard == 2 and heard[1][2] < heard[2][2] and heard[2][3] == speaker.Character)
		for _, bad in { "pain", 5, false, {}, "../x" } :: { any } do
			world.ask(speaker, "Voice", bad)
		end
		assert(#heard == 2)
		-- Nobody can shout without end.
		for _ = 1, 50 do
			world.ask(speaker, "Voice", "yes")
		end
		assert(#heard == 3, `{#heard}`)
		world.pass(10)
		local health = world.load("Health")
		for _ = 1, 20 do
			health.damage(speaker.Character, "head", { damage = 200, penetration = 90, armorDamage = 1 })
		end
		assert(not health.alive(speaker.Character))
		world.ask(speaker, "Voice", "yes")
		assert(#heard == 3, "the dead say nothing")
	end,
}
