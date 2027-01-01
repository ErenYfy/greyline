-- Two groups of enemies who run into each other: when, where, and what they do.
local arena = require("./arena")
local harness = require("./harness")

local Clashes = harness.shared("Ai/Clashes")
local Vector3 = harness.Vector3

return {
	["some raids have one, a few have two, and none in the first minutes"] = function()
		local random = arena.random(4)
		local counts = { [0] = 0, 0, 0 }
		for _ = 1, 4000 do
			local plan = Clashes.plan(random)
			counts[#plan] += 1
			for _, one in plan do
				assert(one.at >= 5 * 60 and one.at <= 24 * 60, `after {one.at} s`)
			end
			assert(#plan < 2 or plan[2].at - plan[1].at >= Clashes.APART, "one right after the other")
		end
		assert(math.abs(counts[0] / 4000 - 0.28) < 0.04, `{counts[0]} of 4000 without`)
		assert(math.abs(counts[2] / 4000 - 0.18) < 0.04, `{counts[2]} of 4000 with two`)
	end,
	["they are found where a player hears it and doesn't stand in it"] = function()
		local random = arena.random(5)
		local players = { Vector3.new(0, 0, 0), Vector3.new(900, 0, 0) }
		local groups = {
			{ at = Vector3.new(60, 0, 0), size = 2 },
			{ at = Vector3.new(450, 0, 0), size = 2 },
			{ at = Vector3.new(200, 0, 0), size = 1 },
			{ at = Vector3.new(700, 0, 0), size = 3 },
		}
		for _ = 1, 40 do
			assert(Clashes.pick(groups, players, true, random) == 4, "somebody on his own before three")
		end
		table.remove(groups, 4)
		assert(Clashes.pick(groups, players, false, random) == nil, "somebody on his own at once")
		assert(Clashes.pick(groups, players, true, random) == 3)
		table.remove(groups, 3)
		assert(Clashes.pick(groups, players, true, random) == nil, "nobody would hear it")
	end,
	["soldiers and townspeople start on each other, bosses and lookouts stay out of it"] = function()
		local Kinds = harness.shared("Ai/Kinds")
		local function rivals(a: string, b: string): boolean
			local one, other =
				Kinds.rivals(Kinds.get(a), Kinds.get(b)), Kinds.rivals(Kinds.get(b), Kinds.get(a))
			assert(one == other, `{a} and {b} don't agree`)
			return one
		end
		assert(rivals("cordon", "drifter") and rivals("cordon", "cutter"))
		for _, kind in { "cordon", "foreman", "guard", "nils", "dispatcher", "lookout" } do
			assert(not rivals("cordon", kind), `soldiers start on the {kind}`)
			assert(not rivals("drifter", kind) or kind == "cordon", `drifters start on the {kind}`)
		end
	end,
	["what a fight among themselves leaves is battered and half used up"] = function()
		local Kit, Kinds = harness.shared("Ai/Kit"), harness.shared("Ai/Kinds")
		local Inventory, Items = harness.shared("Inventory"), harness.shared("Items")
		local random, uid = arena.random(6), 0
		local function count(person: any): (number, number, number)
			local rounds, used, gun = 0, 0, 0
			Inventory.walk(person, function(item)
				local def = Items.get(item.id)
				if def and def.gun then
					gun = item.durability
				elseif def and (def.medical or def.grenade) then
					used += 1
				elseif def and def.magazine then
					rounds += #(item.rounds or {})
				end
				return false
			end)
			return rounds, used, gun
		end
		local before, after = { 0, 0, 0 }, { 0, 0, 0 }
		for _ = 1, 40 do
			local person = Kit.make(Kinds.get("cordon"), 0, random, function()
				uid += 1
				return `u{uid}`
			end)
			for i, many in { count(person) } do
				before[i] += many
			end
			Kit.spent(person, random)
			for i, many in { count(person) } do
				after[i] += many
			end
		end
		for i = 1, 3 do
			local left = after[i] / before[i]
			assert(left > 0.25 and left < 0.75, `{left} of number {i} is left`)
		end
	end,
}
