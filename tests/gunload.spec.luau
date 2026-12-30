--!strict
local harness = require("./harness")
local GunLoad = harness.shared("Inventory/GunLoad")
local GunState = harness.shared("Guns/GunState")
local Guns = harness.shared("Guns")
local Items = harness.shared("Items")
local Inventory = harness.shared("Inventory")

local gun = Guns.get("ar556_sentry")
local made = 0
local function uid(): string
	made += 1
	return `g{made}`
end

local function magazine(rounds: number): any
	local mag = Inventory.new("mag_ar556_30", uid())
	mag.rounds = table.create(rounds, "ammo_556_fmj")
	return mag
end

-- A crate stands in for a rig: any holder with room works the same.
local function soldier(mags: { number }): (any, any)
	local person, rifle = Inventory.new("@person", uid()), Inventory.new("ar556_sentry", uid())
	rifle.parts = { magazine = magazine(30) }
	local rig = Inventory.new("@crate", uid())
	person.parts = { primary = rifle, rig = rig }
	for _, rounds in mags do
		assert(Inventory.add(rig, magazine(rounds)) == nil)
	end
	return person, rifle
end

local function total(root: any): number
	local n = 0
	Inventory.walk(root, function(item: any)
		n += #(item.rounds or {}) + (if item.chamber then 1 else 0)
		return false
	end)
	return n
end

local function same(a: any, b: any, when: string)
	assert(a.mag == b.mag and a.chambered == b.chambered, `{when}: {a.mag}/{b.mag}`)
	local x, y = table.clone(a.spares), table.clone(b.spares)
	table.sort(x)
	table.sort(y)
	assert(
		table.concat(x, ",") == table.concat(y, ","),
		`{when}: {table.concat(x, ",")} / {table.concat(y, ",")}`
	)
end

return {
	["what the screen counts and what the items say never drift apart"] = function()
		local person, rifle = soldier({ 30, 12, 30, 5 })
		local state = GunLoad.state(gun, person, rifle, nil)
		state.mode = table.find(gun.modes, "auto")
		local start, fired, now, random = total(person), 0, 0, 3
		for step = 1, 4000 do
			now += 0.1
			random = (random * 1103515245 + 12345) % 2147483648
			if math.floor(random / 65536) % 12 == 0 then
				GunState.startReload(gun, state, now)
			elseif GunState.fire(gun, state, now) then
				assert(GunLoad.fire(rifle).id == "ammo_556_fmj")
				fired += 1
			end
			local kind = GunState.finishReload(gun, state, now)
			if kind then
				assert(GunLoad.finish(kind, person, rifle) == nil, "the old magazine goes back")
			end
			same(state, GunLoad.state(gun, person, rifle, state), `step {step}`)
			assert(total(person) + fired == start, `step {step}: rounds lost`)
		end
		assert(fired == start, "every round got used")
	end,
	["mixed rounds come out in the order they went in, last one first"] = function()
		local person, rifle = soldier({})
		rifle.parts.magazine.rounds = { "ammo_556_fmj", "gone_ammo", "ammo_556_fmj" }
		GunLoad.state(gun, person, rifle, nil)
		assert(rifle.chamber == "ammo_556_fmj" and #rifle.parts.magazine.rounds == 2)
		GunLoad.fire(rifle)
		assert(rifle.chamber == "gone_ammo")
	end,
	["taking the last magazine out of the rig stops the reload"] = function()
		local person, rifle = soldier({ 30 })
		local state = GunLoad.state(gun, person, rifle, nil)
		GunState.fire(gun, state, 1)
		GunLoad.fire(rifle)
		state = GunLoad.state(gun, person, rifle, state)
		assert(GunState.startReload(gun, state, 2))
		assert(GunLoad.state(gun, person, rifle, state).reload ~= nil, "goes on")
		person.parts.rig.grids[1] = {}
		assert(GunLoad.state(gun, person, rifle, state).reload == nil, "stops")
	end,
	["a gun without a magazine fires what's in the chamber and stops"] = function()
		local person, rifle = soldier({})
		GunLoad.state(gun, person, rifle, nil)
		rifle.parts.magazine = nil
		local state = GunLoad.state(gun, person, rifle, nil)
		assert(state.chambered and state.mag == 0 and GunLoad.fire(rifle) ~= nil)
		state = GunLoad.state(gun, person, rifle, state)
		assert(GunState.blocked(gun, state, 10) == "empty")
	end,
	["only magazines for this gun go in it"] = function()
		local person, rifle = soldier({ 30 })
		local rig = person.parts.rig
		local spare = rig.grids[1][1].item
		local slot = { holder = rifle.uid, slot = "magazine" }
		assert(Inventory.move(person, spare.uid, person, slot, nil, uid) == "space")
		assert(Inventory.move(person, rifle.uid, person, slot, nil, uid) == "inside")
		local out = Inventory.quickSpot(person, rifle.parts.magazine)
		assert(Inventory.move(person, rifle.parts.magazine.uid, person, out, nil, uid) == nil)
		assert(Inventory.move(person, spare.uid, person, slot, nil, uid) == nil)
	end,
	["dying leaves everything on the body but the secure container, the blade and the armband"] = function()
		local person, rifle = soldier({ 30 })
		local box, rig = Inventory.new("@crate", uid()), person.parts.rig
		local blade, band = Inventory.new("melee_k4", uid()), Inventory.new("armband_red", uid())
		person.parts.secure, person.parts.melee, person.parts.armband = box, blade, band
		local money = Inventory.new("marks", uid())
		money.count = 700
		assert(Inventory.stow(person, money) == nil)
		local kept, body = Inventory.death(person, uid)
		assert(kept.uid ~= body.uid and body.parts.primary == rifle and body.parts.rig == rig)
		for slot, item in { secure = box, melee = blade, armband = band } do
			assert(kept.parts[slot] == item and not Inventory.contains(body, item.uid), slot)
		end
		assert(Inventory.contains(body, money.uid) and not Inventory.contains(kept, money.uid))
		-- The band can still be seen on the arm.
		assert(table.find(harness.shared("Wear/Worn").list(body), "armband_red"))
		assert(kept.stays == nil)
	end,
	["special slots take quest tools and surgery kits, and come home too"] = function()
		local Items = harness.shared("Items")
		local person = soldier({ 30 })
		local kit = Inventory.new("surgery_kit", uid())
		local place = Inventory.quickSpot(person, kit)
		assert(place.slot == "special1" and Inventory.put(person, kit, place) == nil)
		local bandage = Inventory.new("bandage", uid())
		assert(
			Inventory.put(person, bandage, { holder = person.uid, slot = "special2" }) ~= nil,
			"not a tool"
		)
		local radio = Inventory.new("field_radio", uid())
		assert(Inventory.put(person, radio, { holder = person.uid, slot = "holster" }) ~= nil)
		assert(Inventory.put(person, radio, { holder = person.uid, slot = "special3" }) == nil)
		for _, loose in Inventory.repair(person) do
			assert(loose ~= kit and loose ~= radio, "loading a save leaves them there")
		end
		local kept, body = Inventory.death(person, uid)
		assert(kept.parts.special1 == kit and kept.parts.special3 == radio)
		assert(not Inventory.contains(body, kit.uid) and not Inventory.contains(body, radio.uid))
		for _, def in Items.list do
			assert(not def.special or #def.slots == 0 and def.stack == 1, def.id)
		end
	end,
	["a copy shares nothing with the original"] = function()
		local person, rifle = soldier({ 30 })
		local copy = Inventory.copy(person)
		GunLoad.state(gun, person, rifle, nil)
		GunLoad.fire(rifle)
		person.parts.rig.grids[1] = {}
		assert(#copy.parts.primary.parts.magazine.rounds == 30 and #copy.parts.rig.grids[1] == 1)
	end,
	["a gun loaded round by round never loses or makes one either"] = function()
		for _, id in { "m12_harrow", "b20_coach", "r357_lantern", "vm91_ploughman" } do
			local any = Guns.get(id)
			local round, clip: any = nil, nil
			for _, def in Items.list do
				round = round or (def.ammo and def.ammo.caliber == any.caliber and def)
				clip = clip or (def.magazine and table.find(def.magazine.fits, id) and def)
			end
			local person, item = soldier({}), Inventory.new(id, uid())
			person.parts.primary = item
			for _ = 1, 2 do
				local stack = Inventory.new(round.id, uid())
				stack.count = round.stack
				assert(Inventory.add(person.parts.rig, stack) == nil, id)
			end
			if clip then
				local full = Inventory.new(clip.id, uid())
				full.rounds = table.create(clip.magazine.size, round.id)
				assert(Inventory.add(person.parts.rig, full) == nil, id)
			end
			local function all(): number
				local n = 0
				Inventory.walk(person, function(inner: any)
					n += (if inner.id == round.id then inner.count or 1 else 0) + #(inner.rounds or {})
					n += if inner.chamber then 1 else 0
					return false
				end)
				return n
			end
			local start, fired, now = all(), 0, 0
			local state = GunLoad.state(any, person, item, nil)
			for step = 1, 6000 do
				now += 0.1
				if step % 90 == 0 then
					GunState.stop(any, state, now)
				elseif not state.chambered or step % 170 == 0 then
					GunState.startReload(any, state, now)
				elseif GunState.fire(any, state, now) then
					assert(GunLoad.fire(item).id == round.id)
					fired += 1
				end
				local kind = GunState.finishReload(any, state, now)
				if kind then
					local hand = GunLoad.inHand(kind, person, item)
					if kind == "round" or kind == "first" then
						assert(hand.id == round.id, "the hand shows the round that goes in")
					elseif kind == "clip" then
						assert(hand.id == clip.id, "the hand shows the clip")
					end
					assert(GunLoad.finish(kind, person, item) == nil)
				end
				local counted = GunLoad.state(any, person, item, state)
				assert(
					counted.mag == state.mag
						and counted.chambered == state.chambered
						and counted.loose == state.loose,
					`{id} step {step}: {counted.mag} and {state.mag}`
				)
				assert(all() + fired == start, `{id} step {step}: rounds lost`)
				state = counted
			end
			assert(all() == 0, `{id}: {all()} left`)
		end
	end,
}
