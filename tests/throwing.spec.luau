--!strict
-- Enemies with grenades: there is time to run from theirs, they stay out of the
-- way of it themselves and warn each other of yours. And what they carry is
-- what they have: a bandage used is gone, and nobody starts without spares.
local harness = require("./harness")
local arena = require("./arena")
local Flight = harness.shared("Grenades/Flight")
local Grenades = harness.shared("Grenades")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")
local Mind = harness.shared("Ai/Mind")
local Squad = harness.shared("Ai/Squad")
local Throws = harness.shared("Ai/Throws")
local Vector3 = harness.Vector3

local EYE = Vector3.new(0, 4.5, 0)

local function open(): boolean
	return true
end

local function ground(from: any, move: any): any
	return if from.Y + move.Y < 0
		then { Position = from - move * (from.Y / move.Y), Normal = Vector3.yAxis }
		else nil
end

local function group(seed: number, many: number): (any, { any }, any)
	local a = arena.new({}, seed, 400)
	local squad, list = Squad.new(), {}
	for i = 1, many do
		local at = Vector3.new(i * 14 - 28, 0, 0)
		table.insert(list, a:add({ side = "a", at = at, look = Vector3.new(0, 0, -1), squad = squad }))
	end
	return a, list, squad
end

return {
	["a grenade lies there long enough to run from it"] = function()
		local frag = Grenades.get("grenade_frag")
		for _, distance in { 45, 60, 80, 95 } do
			local plan = Throws.plan(frag, EYE, Vector3.new(0, 0, -distance), open)
			assert(plan, `nothing for {distance} studs`)
			local flight, now = Flight.new(EYE, plan.velocity), 0
			while flight.bounces == 0 and now < frag.fuse do
				Flight.step(flight, 0.05, ground)
				now += 0.05
			end
			assert(frag.fuse - now > 1.2, `{distance} studs: {frag.fuse - now} seconds to run`)
		end
	end,
	["a throw never comes back from the corner right in front"] = function()
		local a = arena.new({ { x0 = 1.5, x1 = 20, z0 = -6, z1 = -5, height = 12 } }, 1, 400)
		local function clear(from: any, to: any): boolean
			return a:clear(from, to)
		end
		local frag, random = Grenades.get("grenade_frag"), arena.random(4)
		local plan = Throws.plan(frag, EYE, Vector3.new(0, 0, -60), clear)
		assert(plan)
		for _ = 1, 60 do
			local velocity = Throws.hand(frag, EYE, plan, 12, random, clear)
			assert(clear(EYE, EYE + velocity.Unit * 9), "into the wall beside him")
		end
	end,
	["whoever sees a grenade warns the ones next to it"] = function()
		local a, list = group(1, 3)
		local w = a:world(list[1])
		-- Only the first of them has seen it.
		list[1].mind.bomb = { position = Vector3.new(0, 0, -12), since = w.now - 1, to = nil, told = nil }
		local warned = false
		for _ = 1, 20 do
			a:step()
			warned = warned or list[1].order.say == "bomb"
		end
		assert(warned, "no sign to the others")
		assert(list[2].order.state == "dodge" and list[3].order.state == "dodge", "they stay where they are")
	end,
	["nobody walks to where a friend's grenade goes off"] = function()
		local squad = Squad.new()
		Squad.threw(squad, 10, Vector3.new(0, 0, -60))
		assert(squad.blast and squad.blast.till > 14 and squad.blast.till < 17)
		Squad.threw(squad, 30) -- smoke
		assert(squad.blast == nil)
	end,
	["another bang far away isn't the one they run from"] = function()
		local mind = { bomb = { position = Vector3.new(0, 0, 0), since = 0 } } :: any
		Mind.bang(mind, Vector3.new(80, 0, 0))
		assert(mind.bomb)
		Mind.bang(mind, Vector3.new(4, 0, 0))
		assert(mind.bomb == nil)
	end,
	["they carry every bandage they can use, and rounds for a whole fight"] = function()
		local uid = 0
		for id, kind in Kinds.all do
			for seed = 1, 12 do
				local person, gun = Kit.make(kind, 0.6, arena.random(seed), function()
					uid += 1
					return tostring(uid)
				end)
				local bandages, magazines = 0, 0
				Inventory.walk(person, function(item: any)
					bandages += if item.id == Kit.BANDAGE then 1 else 0
					local def = Items.get(item.id) -- the body itself is none
					magazines += if def and def.magazine then 1 else 0
					return false
				end)
				assert(bandages >= kind.heals, `{id}: {bandages} bandages for {kind.heals}`)
				if gun and id == "foreman" or id == "arvid" then
					assert(magazines >= 3, `{id}: {magazines} magazines`)
				end
			end
		end
	end,
}
