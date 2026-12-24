--!strict
-- What the world sounds like: grounds, steps, hits and items in hand.
local harness = require("./harness")
local GunSounds = harness.shared("Guns/Sounds")
local Items = harness.shared("Items")
local Reloads = harness.shared("View/Reloads")
local WorldSounds = harness.shared("WorldSounds")

local function person(parts: any, inside: any): any
	return { uid = "me", id = "@person", parts = parts, grids = { inside } }
end

local function at(x: number, item: any): any
	return { x = x, y = 1, turned = false, item = item }
end

return {
	["every gun set has the parts its reload plays"] = function()
		for _, kind in { "ar", "ak", "battle", "smg" } do
			for _, timeline in Reloads.boxMagazine do
				for _, sound in timeline.sounds do
					assert(table.find(GunSounds.handling[kind], sound.name), `{kind} has no {sound.name}`)
				end
			end
		end
		for name, set in GunSounds.list do
			assert(GunSounds.handling[set.handling], `{name} reloads like nothing known`)
			assert(set.volume > 0 and set.carries >= 200, name)
		end
	end,
	["a bigger gun is louder and a silenced one doesn't carry"] = function()
		local function volume(name: string): number
			return GunSounds.get(name).volume
		end
		assert(volume("fifty") > volume("bolt308") and volume("bolt308") > volume("ar556"))
		assert(volume("ar556") > volume("mp5") and volume("mp5") > volume("vss"))
		assert(GunSounds.get("vss").carries < 300)
	end,
	["a silencer swaps the shot for a quiet one"] = function()
		local plain, volume, carries = GunSounds.fired("ar556", 1)
		local quiet, less, near = GunSounds.fired("ar556", 0.3)
		assert(plain == GunSounds.get("ar556") and quiet == GunSounds.get("quiet_rifle"))
		assert(less < volume and near < carries)
		assert(GunSounds.fired("mp5", 0.3) == GunSounds.get("quiet_pistol"))
		assert(GunSounds.fired("vss", 1) == GunSounds.get("vss"))
	end,
	["steps follow the ground"] = function()
		assert(WorldSounds.ground("WoodPlanks") == "wood" and WorldSounds.ground("Asphalt") == "concrete")
		assert(
			WorldSounds.impact("Glass") == "impacts/glass"
				and WorldSounds.impact("LeafyGrass") == "impacts/dirt"
		)
		assert(
			WorldSounds.case("Grass") == "impacts/case_soft"
				and WorldSounds.case("Concrete") == "impacts/case_hard"
		)
	end,
	["sprinting is loud, crouching almost silent, standing makes no steps"] = function()
		local sprint, sprintReach = WorldSounds.step(18, false)
		local walk, walkReach = WorldSounds.step(11, false)
		local crouch, crouchReach = WorldSounds.step(6, true)
		assert(sprint > walk and walk > crouch and sprintReach > walkReach and walkReach > crouchReach)
		assert(WorldSounds.step(0.5, false) == nil)
		-- Two to three and a half steps a second, like people.
		for _, speed in { 6, 11, 18 } do
			local pace = speed / WorldSounds.stride(speed)
			assert(pace > 1.7 and pace < 3.5, `{pace} steps a second at {speed}`)
		end
	end,
	["picking up, moving and dropping an item each sound right"] = function()
		local bandage, rounds = { uid = "b", id = "bandage" }, { uid = "r", id = "ammo_556_fmj", count = 10 }
		local empty = WorldSounds.held(person({}, {}))
		local one = WorldSounds.held(person({}, { at(1, bandage) }))
		local moved = WorldSounds.held(person({}, { at(2, bandage) }))
		local both = WorldSounds.held(person({}, { at(1, bandage), at(3, rounds) }))
		assert(WorldSounds.change(empty, one) == "loot/take")
		assert(WorldSounds.change(one, moved) == "loot/put")
		assert(WorldSounds.change(one, both) == "loot/ammo")
		assert(WorldSounds.change(one, empty) == "loot/put")
		assert(WorldSounds.change(one, one) == nil)
		rounds.count = 25 -- more rounds onto the same stack
		local more = WorldSounds.held(person({}, { at(1, bandage), at(3, rounds) }))
		assert(WorldSounds.change(both, more) == "loot/ammo" and WorldSounds.gained(more, both) == nil)
	end,
	["a whole bag that moves sounds once, whatever is in it"] = function()
		local bag = { uid = "bag", id = "daypack", grids = { { at(1, { uid = "b", id = "bandage" }) } } }
		local worn = WorldSounds.held(person({ backpack = bag }, {}))
		local off = WorldSounds.held(person({}, { at(1, bag) }))
		assert(worn.b.place == off.b.place and WorldSounds.change(worn, off) == "loot/put")
	end,
	["every item has a sound for the hand"] = function()
		for _, def in Items.list do
			assert(string.match(WorldSounds.item(def.id), "^loot/%w+$"), def.id)
		end
		assert(WorldSounds.item("ar556_sentry") == "loot/gun")
	end,
	["day turns into night outside, and indoors it hums"] = function()
		local noon, midnight = WorldSounds.ambience(12, false), WorldSounds.ambience(0, false)
		assert(noon.day > 0.5 and noon.night == 0 and midnight.night > 0.5 and midnight.day == 0)
		local inside = WorldSounds.ambience(12, true)
		assert(inside.indoors > inside.day and noon.indoors == 0)
		local dusk = WorldSounds.ambience(20, false)
		assert(math.abs(dusk.day - dusk.night) < 0.01)
	end,
}
