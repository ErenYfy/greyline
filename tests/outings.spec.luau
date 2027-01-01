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
			for _, word in { "warm", "sit", "eat", "sleep" } do
				night += dark[word] or 0
				day += light[word] or 0
			end
			assert(light.sleep == nil, "asleep by day")
		end
		assert(night > 8 * 25, `only {night} s of warm hands in eight nights`)
		assert(day < night * 0.8 and day > 0, `{day} s by day, {night} s at night`)
	end,
	["once they know of somebody out in the dark they leave the light of the fire"] = function()
		local tried, inside = 0, 0
		for seed = 1, 8 do
			local a, people = watch(seed, 3, true, { DRUM }, { fire() }, 45)
			local outing = people[1].mind.squad.outing
			if outing == nil or outing.since == nil then
				continue
			end
			local other = a:add({ side = "a", at = Vector3.new(0, 0, 45), brain = false, lamp = true })
			a:run(6, function()
				other.health, other.alive = 100, true
				return false
			end)
			for _, p in people do
				tried += 1
				inside += if p.position.Magnitude < 12 then 1 else 0
			end
		end
		assert(tried >= 12, `only {tried}`)
		assert(inside <= tried * 0.2, `{inside} of {tried} still at the fire`)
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
	["they sit, eat and sleep there, one is always on watch, and they change over"] = function()
		local slept, eaten, changes = 0, 0, 0
		for seed = 1, 5 do
			local a, people = watch(seed, 4, true, { DRUM }, { fire() }, 1)
			local guard = nil
			a:run(260, function()
				local outing = people[1].mind.squad.outing
				if outing == nil or outing.since == nil then
					guard = nil
					return false
				end
				local asleep, eats = 0, 0
				for _, p in people do
					asleep += if p.order.idle == "sleep" then 1 else 0
					eats += if p.order.idle == "eat" then 1 else 0
				end
				assert(asleep <= 2, `{asleep} of 4 asleep`)
				assert(outing.guard ~= nil and outing.guard.seat ~= "sleep", "nobody on watch")
				slept, eaten = slept + asleep / 20, eaten + eats / 20
				if guard and guard ~= outing.guard then
					changes += 1
				end
				guard = outing.guard
				return false
			end)
		end
		assert(slept > 100 and eaten > 30, `slept {slept} s, ate {eaten} s`)
		assert(changes >= 6, `{changes} changes`)
	end,
	["who sleeps wakes from steps close by, not from far ones, and needs a moment"] = function()
		local Mind, Memory = harness.shared("Ai/Mind"), harness.shared("Ai/Memory")
		local a = arena.new({}, 4, 300)
		local p = a:add({ side = "b", at = Vector3.zero })
		local m, w = p.mind, arena.world(a, p)
		local function sleeps()
			m.seat, m.seatAt = "sleep", w.now
		end
		sleeps()
		assert(Mind.sharpness(m, w.now) == 0, "sees in its sleep")
		Mind.hear(m, w, nil, Vector3.new(15, 0, 0), 0.2, Vector3.zero)
		assert(Memory.freshLead(m.memory, w.now) == nil, "hears everything in its sleep")
		Mind.hear(m, w, nil, Vector3.new(5, 0, 0), 0.7, Vector3.zero)
		assert(Memory.freshLead(m.memory, w.now), "sleeps through steps next to it")
		p.brain = true
		a:run(0.4)
		assert(p.order.state == "rise" and p.order.crouch, p.order.state)
		a:run(2.4)
		assert(p.order.state ~= "rise", "never gets up")
		m.gazed, w.now = a.now, a.now
		m.wary = 0
		assert(Mind.sharpness(m, w.now) < 0.6, "sees the dark as well out of the light")
	end,
	["in the small town they look up from a far shot, but only go for a closer one"] = function()
		local Mind, Memory = harness.shared("Ai/Mind"), harness.shared("Ai/Memory")
		local a = arena.new({}, 4, 300)
		local p = a:add({ side = "b", at = Vector3.zero })
		local m, w = p.mind, arena.world(a, p)
		m.wary = 0
		Mind.hear(m, w, nil, Vector3.new(160, 0, 0), 0.8, Vector3.zero, 150)
		assert(Memory.freshLead(m.memory, w.now) == nil and m.wary > w.now, "goes for it")
		Mind.hear(m, w, nil, Vector3.new(140, 0, 0), 0.8, Vector3.zero, 150)
		assert(Memory.freshLead(m.memory, w.now), "stays")
	end,
	["at night the one on watch goes round and shines a light, and a gun flash is seen"] = function()
		local Mind = harness.shared("Ai/Mind")
		local a, people = watch(3, 3, true, { DRUM }, { fire() }, 1)
		local shone, sides = 0, {}
		a:run(150, function()
			for _, p in people do
				if p.order.lights then
					shone += 1 / 20
					assert(
						p.order.idle == nil or p.order.idle == "gun",
						`shines about while they {p.order.idle}`
					)
					sides[math.round(math.atan2(p.position.Z, p.position.X))] = true
				end
			end
			return false
		end)
		local count = 0
		for _ in sides do
			count += 1
		end
		assert(shone > 20 and count >= 2, `{shone} s from {count} sides`)
		local m, who, eye = people[1].mind, {}, Vector3.new(0, 5, 0)
		local east = Vector3.new(1, 0, 0)
		Mind.flash(m, 500, who, Vector3.new(-80, 0, 0), eye, east, 750)
		Mind.flash(m, 500, who, Vector3.new(80, 0, 0), eye, east, 170)
		assert(m.memory.contacts[who] == nil, "sees flashes behind its back, or out of a suppressor")
		Mind.flash(m, 500, who, Vector3.new(80, 0, 0), eye, east, 750)
		assert(m.memory.contacts[who] and m.memory.contacts[who].flashAt == 500, "misses the flash")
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
	["at night some go to bed, one stays awake in the room, they change over, noise gets them up"] = function()
		local slept, changes, raids = 0, 0, 0
		for seed = 1, 6 do
			local lies = harness.CFrame.new(0, 2, 0)
			local function bed(x: number): any
				return { kind = "bed", at = Vector3.new(x, 0, -3), way = WAY, high = 2, lies = lies }
			end
			local one = { x0 = -1.7, x1 = 1.7, z0 = -1.5, z1 = 1.5, height = 2 }
			local two = { x0 = 8.3, x1 = 11.7, z0 = -1.5, z1 = 1.5, height = 2 }
			local a, people = watch(seed, 3, true, { one, two }, { bed(0), bed(10) }, 1)
			local guard, most = nil, 0
			a:run(280, function()
				local outing = people[1].mind.squad.outing
				if outing == nil then
					guard = nil
					return false
				end
				local asleep = 0
				for i, p in people do
					if p.order.lies then
						asleep += 1
						assert(p.velocity.Magnitude < 3, "walks about in bed")
						assert(p.mind ~= outing.guard, "nobody on watch")
						for k, other in people do
							assert(
								k == i
									or other.order.lies == nil
									or (other.position - p.position).Magnitude > 5,
								"two in one bed"
							)
						end
					end
				end
				slept += asleep / 20
				most = math.max(most, asleep)
				if guard and guard ~= outing.guard then
					changes += 1
				end
				guard = outing.guard
				return false
			end)
			assert(most <= 2, `{most} of 3 in bed`)
			raids += if most > 0 then 1 else 0
			a:run(300, function()
				return people[1].mind.seat == "sleep"
			end)
			if people[1].mind.seat == "sleep" then
				a:noise(
					{ side = "a", name = "shot" },
					Vector3.new(-30, 0, 30),
					harness.shared("Ai/Senses").LOUDNESS.shot
				)
				a:run(0.5)
				assert(people[1].order.lies == nil, "sleeps through a shot")
			end
		end
		assert(raids >= 4 and slept > 300, `in bed in {raids} of 6 nights, {slept} s`)
		assert(changes >= 4, `{changes} changes`)
		local _, _, day = watch(1, 3, false, {}, {
			{ kind = "bed", at = Vector3.zero, way = WAY, high = 2, lies = harness.CFrame.new(0, 2, 0) },
		}, 90)
		assert(day.bed == nil, "in bed by day")
	end,
	["the beds of the town can be lain in"] = function()
		local beds = 0
		for _, mark in Marks.list do
			if mark.tag == "Bed" then
				beds += 1
				assert(mark.solid and mark.size.Z > 5.5 and mark.size.X > 2.5 and mark.size.Y < 2.5, "no bed")
				assert(math.abs(mark.attributes.Side) <= 1, "no side")
			end
		end
		assert(beds >= 14, `{beds} beds`)
	end,
	["both burning drums of the town are marked"] = function()
		local drums = 0
		for _, mark in Marks.list do
			drums += if mark.tag == "Fire" then 1 else 0
		end
		assert(drums == 2, `{drums} drums`)
	end,
}
