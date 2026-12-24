--!strict
-- What the world sounds like: grounds, steps, hits and items in hand.
local harness = require("./harness")
local GunSounds = harness.shared("Guns/Sounds")
local Items = harness.shared("Items")
local Guns = harness.shared("Guns")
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
		for _, gun in Guns.list do
			local kind = GunSounds.get(gun.sounds).handling
			for name in gun.reloadTime do
				-- What a gun has no recording for stays quiet; the main ones must be there.
				local heard = 0
				for _, sound in Reloads[gun.reload][name].sounds do
					heard += if table.find(GunSounds.handling[kind], sound.name) then 1 else 0
				end
				local all = #Reloads[gun.reload][name].sounds
				assert(heard == all or name == "jam" and gun.inside, `{gun.id} {name}: {heard} of {all}`)
			end
		end
		for name, set in GunSounds.list do
			assert(GunSounds.handling[set.handling], `{name} reloads like nothing known`)
			assert(set.volume > 0 and set.carries >= 200, name)
		end
	end,
	["a sound starts early enough for its click to land on the move"] = function()
		local move, rack = { at = 0.5, name = "magIn" }, { at = 0.52, name = "chamberBack" }
		local start = GunSounds.starts("ar556", move, 2)
		assert(start < 1 and start > 0.5, start)
		-- Every sound once, however the frames fall.
		local heard, last = {}, -1
		for i = 1, 130 do
			for _, name in GunSounds.due("ar556", { move, rack }, 2, last, i / 60) do
				table.insert(heard, name)
			end
			last = i / 60
		end
		table.sort(heard)
		assert(table.concat(heard, " ") == "chamberBack magIn", table.concat(heard, " "))
	end,
	["a bigger gun is louder and a silenced one doesn't carry"] = function()
		local function volume(name: string): number
			return GunSounds.get(name).volume
		end
		assert(volume("fifty") > volume("bolt308") and volume("bolt308") > volume("ar556"))
		assert(volume("ar556") > volume("hornet") and volume("hornet") > volume("hush"))
		assert(GunSounds.get("hush").carries < 300)
	end,
	["a silencer swaps the shot for a quiet one"] = function()
		local plain, volume, carries = GunSounds.fired("ar556", 1)
		local quiet, less, near = GunSounds.fired("ar556", 0.3)
		assert(plain == GunSounds.get("ar556") and quiet == GunSounds.get("quiet_rifle"))
		assert(less < volume and near < carries)
		assert(GunSounds.fired("hornet", 0.3) == GunSounds.get("quiet_pistol"))
		assert(GunSounds.fired("hush", 1) == GunSounds.get("hush"))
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
		local function mix(clock: number, indoors: boolean): any
			return WorldSounds.ambience({ clock = clock, indoors = indoors, rain = 0, wind = 0.3 })
		end
		local noon, midnight = mix(12, false), mix(0, false)
		assert(noon.day > 0.5 and noon.night == 0 and midnight.night > 0.5 and midnight.day == 0)
		local inside = mix(12, true)
		assert(inside.indoors > inside.day and noon.indoors == 0)
		local dusk = mix(20, false)
		assert(math.abs(dusk.day - dusk.night) < 0.01)
	end,
	["rain drums on the roof indoors and hushes the birds"] = function()
		local function mix(indoors: boolean, rain: number, wind: number): any
			return WorldSounds.ambience({ clock = 12, indoors = indoors, rain = rain, wind = wind })
		end
		local dry, wet, roof = mix(false, 0, 0.3), mix(false, 1, 0.8), mix(true, 1, 0.8)
		assert(dry.rain == 0 and dry.roof == 0 and dry.storm == 0)
		assert(wet.rain > 0.5 and wet.roof == 0 and wet.day < dry.day and wet.storm > 0.2)
		assert(roof.roof > 0.4 and roof.rain == 0)
		for _, sounds in { dry, wet, roof } do
			for name in WorldSounds.LOOPS do
				assert(sounds[name] >= 0 and sounds[name] <= 0.8, name)
			end
		end
	end,
	["thunder close by cracks, far away it only rolls"] = function()
		local near, loud = WorldSounds.thunder(1, false)
		local far, soft = WorldSounds.thunder(9, false)
		assert(near == "weather/thunder_near" and far == "weather/thunder_far" and loud > soft)
		local _, inside = WorldSounds.thunder(1, true)
		assert(inside < loud)
		assert(WorldSounds.door("metal", true) == "doors/metal_open")
		assert(WorldSounds.door("?", false) == "doors/wood_close")
	end,
	["deals sound like money, gun parts like tools"] = function()
		local function stash(...: any): any
			local inside = {}
			for i, item in { ... } do
				table.insert(inside, at(i, item))
			end
			return { uid = "stash", id = "@stash", grids = { inside } }
		end
		local money: any = nil
		for _, def in Items.list do
			money = if def.money then def.id else money
		end
		local part: any = nil
		for _, def in Items.list do
			part = if def.part then def.id else part
		end
		assert(money and part)
		local bandage = { uid = "b", id = "bandage" }
		local rich = WorldSounds.held(person({}, {}), stash({ uid = "m", id = money, count = 500 }))
		local bought =
			WorldSounds.held(person({}, {}), stash({ uid = "m", id = money, count = 380 }, bandage))
		assert(
			WorldSounds.deal(rich, bought) == "loot/money" and WorldSounds.deal(bought, rich) == "loot/money"
		)
		assert(WorldSounds.deal(rich, rich) == nil)

		local loose = { uid = "p", id = part }
		local bare = { uid = "g", id = "ar556_sentry", parts = {} }
		local built = { uid = "g", id = "ar556_sentry", parts = { x = loose } }
		local off = WorldSounds.held(person({}, {}), stash(bare, loose))
		local on = WorldSounds.held(person({}, {}), stash(built))
		assert(WorldSounds.deal(off, on) == "gunsmith/fit" and WorldSounds.deal(on, off) == "gunsmith/off")
		-- A whole gun that arrives is a gun, however many parts it has.
		local empty = WorldSounds.held(person({}, {}), stash())
		assert(WorldSounds.deal(empty, on) == "loot/gun")
	end,
	["a new level, a finished quest and a taken one each have a sound"] = function()
		local Quests = harness.shared("Progress/Quests")
		local before, after = Quests.new(), Quests.new()
		assert(WorldSounds.progress(before, after) == nil)
		after.quests.a = { counts = { 0 } }
		assert(WorldSounds.progress(before, after) == "menu/take")
		before.quests.a = { counts = { 0 } }
		after.quests.a = { counts = { 1 }, done = true }
		assert(WorldSounds.progress(before, after) == "menu/quest")
		after.xp = 5000
		assert(WorldSounds.progress(before, after) == "menu/level")
		assert(WorldSounds.click("start") == "menu/raid" and WorldSounds.click("nudge") == "menu/click")
	end,
}
