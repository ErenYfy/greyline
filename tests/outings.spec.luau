--!strict
-- What enemies do together while nothing is wrong (Ai/Outings).
local arena = require("./arena")
local harness = require("./harness")
local Marks = harness.shared("Map/Marks")
local Reflex = harness.shared("View/Reflex")
local Vector3 = harness.Vector3

local DRUM = { x0 = -1, x1 = 1, z0 = -1, z1 = 1, height = 3.2 }
local CUPBOARD = { x0 = -2, x1 = 2, z0 = 0.2, z1 = 1.6, height = 4 }
local WAY = Vector3.new(0, 0, -1)

-- Some who come along at (30, -20) and find `haunts`. Gives the seconds each spent on each thing.
local function watch(
	seed: number,
	count: number,
	dark: boolean,
	boxes: { any },
	haunts: { any },
	seconds: number
)
	local a = arena.new(boxes, seed, 300)
	a.dark, a.haunts = dark, haunts
	local squad, people, spent = arena.squad(a), {}, {}
	for i = 1, count do
		people[i] = a:add({ side = "b", at = Vector3.new(30 + 4 * i, 0, -20), squad = squad })
		people[i].route =
			harness.shared("Ai/Routes").new({ Vector3.new(30, 0, -20), Vector3.new(-30, 0, -30) })
	end
	a:run(seconds, function()
		for _, p in people do
			local word = p.order and p.order.idle
			if word then
				spent[word] = (spent[word] or 0) + 1 / 20
			end
		end
		return false
	end)
	return a, people, spent
end

local function fire(): any
	return { kind = "fire", at = Vector3.zero, high = 2.75 }
end

return {
	["at night they gather round a fire, by day less often"] = function()
		local night, day = 0, 0
		for seed = 1, 8 do
			local _, _, dark = watch(seed, 3, true, { DRUM }, { fire() }, 90)
			local _, _, light = watch(seed, 3, false, { DRUM }, { fire() }, 90)
			night += dark.warm or 0
			day += light.warm or 0
		end
		assert(night > 8 * 25, `only {night} s of warm hands in eight nights`)
		assert(day < night * 0.7 and day > 0, `{day} s by day, {night} s at night`)
	end,
	["round a fire nobody stands in another or in the flames, and one watches"] = function()
		for seed = 1, 6 do
			local a, people = watch(seed, 4, true, { DRUM }, { fire() }, 5)
			a:run(40, function()
				local outing = people[1].mind.squad.outing
				return outing ~= nil and outing.since ~= nil and a.now > 12
			end)
			if people[1].mind.squad.outing == nil then
				continue
			end
			a:run(8)
			local close = 0
			for i, p in people do
				local away = p.position.Magnitude
				close += if away < 6 then 1 else 0
				assert(away > 2.8, `{away} from the middle of the fire`)
				for k = i + 1, #people do
					assert((people[k].position - p.position).Magnitude > 2.4, "two in one place")
				end
			end
			assert(close == 3, `{close} of 4 at the fire`)
			return
		end
		error("nobody ever went to the fire")
	end,
	["one goes through the cupboard, the other keeps watch, and somewhere else next time"] = function()
		local searched = 0
		for seed = 1, 8 do
			local cupboard = { kind = "search", at = Vector3.new(0, 0, 0.6), way = WAY, high = 2.2 }
			local a, people = watch(seed, 2, false, { CUPBOARD }, { cupboard }, 0.1)
			local found = false
			a:run(60, function()
				local one, two = people[1], people[2]
				if one.order == nil or two.order == nil then
					return false
				end
				if one.order.idle == "search" and one.order.opens and a.now - (one.since or a.now) > 4 then
					found = true
					assert(one.look:Dot(WAY) < -0.3, "looks away from the cupboard")
					assert(two.order.idle ~= "search", "both of them search")
					assert(two.look:Dot(WAY) > 0, "nobody watches the room")
				end
				one.since = if one.order.idle == "search" then one.since or a.now else nil
				return found
			end)
			if found then
				searched += 1
				a:run(40)
				assert(cupboard.by == nil and cupboard.done > a.now, "goes there again and again")
			end
		end
		assert(searched >= 4, `only {searched} of 8 looked into it`)
	end,
	["the first noise ends it"] = function()
		local a, people = watch(2, 3, true, { DRUM }, { fire() }, 0.1)
		a:run(90, function()
			return people[1].order.idle == "warm"
		end)
		assert(people[1].order.idle == "warm", "never got to the fire")
		a:noise(
			{ side = "a", name = "shot" },
			Vector3.new(-50, 0, 40),
			harness.shared("Ai/Senses").LOUDNESS.shot
		)
		a:run(1)
		for _, p in people do
			assert(p.order.idle == nil and not Reflex.CALM[p.order.state], `still at {p.order.state}`)
		end
		a:run(20, function()
			assert(people[1].order.idle ~= "warm", "back at the fire as if nothing was")
			return false
		end)
	end,
	["two on their round walk side by side"] = function()
		local a, people = watch(1, 2, false, {}, {}, 3)
		local far, count = 0, 0
		a:run(60, function()
			local one, two = people[1], people[2]
			if one.velocity.Magnitude > 1 and two.velocity.Magnitude > 1 then
				far += (one.position - two.position).Magnitude
				count += 1
			end
			return false
		end)
		assert(count > 200, "hardly walk")
		assert(far / count > 3.5 and far / count < 11, `{far / count} apart`)
	end,
	["both burning drums of the town are marked"] = function()
		local drums = 0
		for _, mark in Marks.list do
			drums += if mark.tag == "Fire" then 1 else 0
		end
		assert(drums == 2, `{drums} drums`)
	end,
}
