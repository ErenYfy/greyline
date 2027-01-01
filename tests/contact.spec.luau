--!strict
-- A blow that lands has to be felt: it sticks or bounces, without a jump.
local harness = require("./harness")
local Contact = harness.shared("View/Contact")
local HandPose = harness.shared("View/HandPose")
local Melee = harness.shared("Melee")

local function each(run: (weapon: any, attack: any, move: string) -> ())
	for _, weapon in Melee.list do
		for _, attack in { weapon.quick, weapon.heavy } do
			run(weapon, attack, attack.move)
		end
		run(weapon, weapon.quick, "back")
	end
end

return {
	["whatever it hits, the hands go on from where they were and end out of view"] = function()
		each(function(weapon, attack, move)
			for _, kind in { "air", "person", "hard" } do
				local what = `{weapon.id} {move} {kind}`
				local before = HandPose.swing(move, Melee.IMPACT, weapon.points, weapon.twoHands).right
				local since, over = 0, false
				while not over and since < 3 do
					local hit = Contact.solve(kind, move, since, attack.time)
					local now = HandPose.swing(move, hit.at, weapon.points, weapon.twoHands, hit).right
					assert((now - before).Magnitude < 0.2, `{what} jumps after {since} s`)
					before, over = now, hit.over
					since += 1 / 240
				end
				assert(over and before.Y < -1.3, `{what} ends in view at {before}`)
				local late = since - (1 - Melee.IMPACT) * attack.time
				assert(late < 0.15, `{what} takes {late} s longer`)
			end
		end)
	end,

	["it sticks in a person and comes back off a wall"] = function()
		each(function(weapon, attack, move)
			local person = Contact.solve("person", move, 0.1, attack.time)
			local hard = Contact.solve("hard", move, 0.1, attack.time)
			local air = Contact.solve("air", move, 0.1, attack.time)
			assert(person.at < air.at and person.at > Melee.IMPACT, `{weapon.id} {move} goes through`)
			assert(hard.at < Melee.IMPACT - 0.08, `{weapon.id} {move} doesn't bounce`)
		end)
	end,

	["the view takes the knock, a chop more than a slash, and calms down"] = function()
		local function most(kind: string, move: string): number
			local best = 0
			for i = 0, 60 do
				best = math.max(best, math.deg(Contact.solve(kind, move, i / 120, 0.8).head.Magnitude))
			end
			return best
		end
		for _, kind in { "person", "hard" } do
			assert(most(kind, "slash") > 0.6 and most(kind, "chop") > most(kind, "slash"))
			assert(most(kind, "chop") < 5)
			assert(math.deg(Contact.solve(kind, "chop", 0.8, 0.8).head.Magnitude) < 0.05)
		end
		assert(most("air", "chop") == 0)
	end,
}
