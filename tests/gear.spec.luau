--!strict
-- What people wear: every piece needs a reason to be picked.
local harness = require("./harness")
local Facts = harness.shared("Items/Facts")
local Flash = harness.shared("Grenades/Flash")
local HeadLight = harness.shared("Wear/HeadLight")
local Hearing = harness.shared("Hearing")
local Items = harness.shared("Items")
local Kit = harness.shared("Inventory/Kit")
local Inventory = harness.shared("Inventory")
local Rules = harness.shared("Wear/Rules")
local Stamina = harness.shared("Stamina")

local SLOTS = { "helmet", "headset", "eyes", "armor", "rig", "backpack", "light", "visor" }
local LOOKS = 6000 -- hats and the like may be worn for the look of it

-- Everything about an item where more is better.
local function good(def: any): { [string]: number }
	local marks: { [string]: number } = {
		light = -def.weight,
		size = -def.size.w * def.size.h,
		hearing = def.hearing or 1,
		quiet = -(def.bangs or 1),
		shade = def.shade or 0,
		cells = 0,
	}
	local shapes: { [string]: number } = {}
	for _, grid in def.grids or {} do
		marks.cells += grid.w * grid.h
		-- How many things of a common shape go in.
		for _, thing in { { 1, 2 }, { 2, 2 }, { 2, 7 }, { 4, 4 } } do
			local w, h = thing[1], thing[2]
			local fit = math.max((grid.w // w) * (grid.h // h), (grid.w // h) * (grid.h // w))
			shapes[`fits {w}x{h}`] = (shapes[`fits {w}x{h}`] or 0) + fit
		end
	end
	for name, count in shapes do
		marks[name] = count
	end
	local armor = def.armor
	if armor then
		marks.class, marks.durability = armor.class, armor.durability
		marks.ricochet = armor.ricochet or 0
		for _, zone in armor.zones do
			marks[zone] = 1
		end
		for _, area in armor.covers or { "front", "back", "side" } do
			marks[area] = 1
		end
	end
	for _, slot in def.partSlots or {} do
		marks[`part {slot}`] = 1
	end
	for _, host in def.fits or {} do
		marks[`on {host}`] = 1
	end
	if armor and def.slots[1] == "helmet" and not Rules.clash({ def.id }, "headset_quillmere_c5") then
		marks.headset = 1
	end
	local light = HeadLight.kinds[def.id]
	if light then
		marks.wide, marks.narrow, marks.hidden = light.angle, light.narrow, -light.seen
	end
	return marks
end

-- Whether `a` is at least as good in everything.
local function covers(a: { [string]: number }, b: { [string]: number }): boolean
	for name, mark in b do
		if (a[name] or 0) < mark - 1e-6 then
			return false
		end
	end
	for name, mark in a do
		if mark < 0 and b[name] == nil then
			return false
		end
	end
	return true
end

return {
	["no gear is beaten in everything by something that costs no more"] = function()
		local bad = {}
		for _, slot in SLOTS do
			local list = {}
			for _, def in Items.list do
				if def.slots[1] == slot and not def.trophy and (slot ~= "helmet" or def.price > LOOKS) then
					table.insert(list, { def = def, marks = good(def) })
				end
			end
			assert(#list > 1, slot)
			for _, a in list do
				for _, b in list do
					if a == b or a.def.price > b.def.price or not covers(a.marks, b.marks) then
						continue
					end
					-- The same thing in another colour costs the same.
					if a.def.price == b.def.price and covers(b.marks, a.marks) then
						continue
					end
					table.insert(bad, `{b.def.id} by {a.def.id}`)
				end
			end
		end
		assert(#bad == 0, table.concat(bad, "\n"))
	end,
	["two different things are never the same but for the price"] = function()
		for _, slot in SLOTS do
			local seen: { [string]: any } = {}
			for _, def in Items.list do
				if def.slots[1] ~= slot or def.trophy or (slot == "helmet" and def.price <= LOOKS) then
					continue
				end
				local words = {}
				for name, mark in good(def) do
					table.insert(words, `{name} {mark}`)
				end
				table.sort(words)
				local key = table.concat(words, ",")
				local twin = seen[key]
				assert(twin == nil or twin.price == def.price, `{def.id} and {twin and twin.id}`)
				seen[key] = def
			end
		end
	end,
	["heavy armor slows down, what a new player starts with doesn't"] = function()
		local n = 0
		local person, stash = Inventory.new("@person", "a"), Inventory.new("@stash_4", "b")
		Kit.give(person, stash, function()
			n += 1
			return `k{n}`
		end)
		local weight = Inventory.weight(person)
		assert(Stamina.load(weight, 1).speed == 1, weight)
		local function with(id: string): number
			return Stamina.load(weight + Items.get(id).weight, 1).speed
		end
		assert(with("vest_soft") > 0.95 and with("armor_featherline") > 0.95, "hardly to be felt")
		assert(with("armor_rampart") < 0.92 and with("armor_citadel") < with("armor_rampart"))
	end,
	["goggles shorten a flash, a headset softens a bang"] = function()
		local function wears(slot: string, id: string): any
			return { uid = "p", id = "@person", parts = { [slot] = { uid = "x", id = id } } }
		end
		assert(Flash.through(nil) == 1 and Flash.through(wears("face", "face_hollowmere_bala")) == 1)
		local glasses = Flash.through(wears("eyes", "eyes_ostrin_roamer"))
		local goggles = Flash.through(wears("eyes", "eyes_lumivane_gk50"))
		assert(goggles < glasses and glasses < 1 and goggles > 0.5)
		assert(Flash.through(wears("face", "face_strake_m50")) < 1)
		assert(Hearing.bangs(nil) == 1)
		for _, def in Items.list do
			assert((def.hearing == nil) == (def.bangs == nil), def.id)
			if def.bangs then
				assert(
					def.bangs > 0 and def.bangs < 1 and Hearing.bangs(wears("headset", def.id)) == def.bangs
				)
			end
		end
	end,
	["every helmet light shines, and the shop says what gear is for"] = function()
		for _, def in Items.list do
			if def.slots[1] == "light" then
				assert(HeadLight.kinds[def.id] and HeadLight.of({ def.id }) == def.id, def.id)
				assert(HeadLight.seen(def.id) > 0)
			end
			for _, fact in Facts(def) do
				assert(#fact.name > 0 and #fact.value > 0 and #fact.value < 80, `{def.id}: {fact.value}`)
			end
		end
		assert(HeadLight.seen(nil) == 0 and HeadLight.seen("nothing") == 0)
		local function says(id: string, name: string): string?
			for _, fact in Facts(Items.get(id)) do
				if fact.name == name then
					return fact.value
				end
			end
			return nil
		end
		assert(says("armor_slab", "Covers") == "Chest, front only")
		assert(says("vest_heavy", "Covers") == "Chest, belly and arms, all around")
		assert(says("rig_strap", "Space") == "5 in 3 pouches")
	end,
}
