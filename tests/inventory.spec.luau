--!strict
local harness = require("./harness")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")

-- Made-up items, so these specs don't change when the real lists do.
local extra: { [string]: any } = {}
local function item(id: string, fields: any)
	fields.id = id
	fields.name, fields.short, fields.weight, fields.price = id, id, fields.weight or 1, 1
	fields.stack = fields.stack or 1
	fields.slots = fields.slots or {}
	extra[id] = fields
end
item("t_bag", { size = { w = 4, h = 5 }, slots = { "backpack" }, grids = { { w = 5, h = 6 } } })
item("t_rig", { size = { w = 3, h = 3 }, slots = { "rig" }, grids = { { w = 1, h = 2 }, { w = 1, h = 2 } } })
item("t_carrier", {
	size = { w = 3, h = 3 },
	slots = { "rig" },
	grids = { { w = 2, h = 2 } },
	armor = { class = 4, durability = 50, zones = { "thorax" } },
})
item("t_vest", {
	size = { w = 3, h = 3 },
	slots = { "armor" },
	armor = { class = 3, durability = 40, zones = { "thorax" } },
})
local realGet = Items.get
Items.get = function(id: string)
	return extra[id] or realGet(id)
end

local made = 0
local function uid(): string
	made += 1
	return `u{made}`
end
local function new(id: string, count: number?): any
	local fresh = Inventory.new(id, uid())
	if count then
		fresh.count = count
	end
	return fresh
end
local function at(holder: any, x: number, y: number, turned: boolean?, grid: number?): any
	return { holder = holder.uid, grid = grid or 1, x = x, y = y, turned = turned or false }
end
local function ok(problem: any)
	assert(problem == nil, tostring(problem))
end
local function refused(problem: any, why: string)
	assert(problem == why, `expected {why}, got {problem}`)
end

-- How many of each thing there are, rounds in magazines included, and that no
-- uid is there twice and nothing overlaps or sticks out.
local function audit(roots: { any }): { [string]: number }
	local totals: { [string]: number } = {}
	local seen: { [string]: boolean } = {}
	for _, root in roots do
		Inventory.walk(root, function(inner: any)
			assert(not seen[inner.uid], `{inner.uid} is there twice`)
			seen[inner.uid] = true
			totals[inner.id] = (totals[inner.id] or 0) + (inner.count or 1)
			for _, round in inner.rounds or {} do
				totals[round] = (totals[round] or 0) + 1
			end
			for g, grid in inner.grids or {} do
				local cells: { [string]: boolean } = {}
				for _, placed in grid do
					local w, h = Inventory.size(placed.item, placed.turned)
					for x = placed.x, placed.x + w - 1 do
						for y = placed.y, placed.y + h - 1 do
							assert(not cells[`{x},{y}`], `overlap in {inner.id} grid {g}`)
							cells[`{x},{y}`] = true
						end
					end
				end
			end
			return false
		end)
	end
	return totals
end

return {
	["things go where there's room and nowhere else"] = function()
		local stash = new("@stash")
		local gun = new("ar556_sentry")
		ok(Inventory.put(stash, gun, at(stash, 0, 0)))
		refused(Inventory.put(stash, new("ammo_556_fmj"), at(stash, 4, 1)), "space")
		ok(Inventory.put(stash, new("ammo_556_fmj"), at(stash, 5, 1)))
		refused(Inventory.put(stash, new("ar556_sentry"), at(stash, 6, 5)), "space")
		ok(Inventory.put(stash, new("ar556_sentry"), at(stash, 8, 5, true)))
		for _, bad in { -1, 0.5, 0 / 0, math.huge } do
			refused(Inventory.move(stash, gun.uid, stash, at(stash, bad, 0), nil, uid), "space")
		end
		refused(Inventory.move(stash, gun.uid, stash, at(stash, 0, 0, false, 2), nil, uid), "gone")
	end,
	["an item can shift onto its own old cells"] = function()
		local stash = new("@stash")
		local gun = new("ar556_sentry")
		ok(Inventory.put(stash, gun, at(stash, 0, 0)))
		ok(Inventory.move(stash, gun.uid, stash, at(stash, 1, 0), nil, uid))
		ok(Inventory.move(stash, gun.uid, stash, at(stash, 0, 0, true), nil, uid))
		audit({ stash })
	end,
	["stacks split and merge without making or losing rounds"] = function()
		local stash = new("@stash")
		local ammo = new("ammo_556_fmj", 50)
		ok(Inventory.put(stash, ammo, at(stash, 0, 0)))
		ok(Inventory.move(stash, ammo.uid, stash, at(stash, 1, 0), 20, uid))
		assert(ammo.count == 30 and audit({ stash }).ammo_556_fmj == 50)
		refused(Inventory.move(stash, ammo.uid, stash, at(stash, 0, 0), 10, uid), "space")
		for _, bad in { 0, -5, 31, 1.5, 0 / 0 } do
			refused(Inventory.move(stash, ammo.uid, stash, at(stash, 3, 0), bad, uid), "count")
		end
		local other = new("ammo_556_fmj", 45)
		ok(Inventory.put(stash, other, at(stash, 5, 5)))
		ok(Inventory.merge(stash, ammo.uid, stash, other.uid))
		assert(other.count == 60 and ammo.count == 15 and audit({ stash }).ammo_556_fmj == 95)
		refused(Inventory.merge(stash, ammo.uid, stash, other.uid), "full")
		refused(Inventory.merge(stash, ammo.uid, stash, ammo.uid), "space")
	end,
	["a bag never ends up inside itself"] = function()
		local stash = new("@stash")
		local outer, inner = new("t_bag"), new("t_bag")
		ok(Inventory.put(stash, outer, at(stash, 0, 0)))
		ok(Inventory.put(stash, inner, at(outer, 0, 0)))
		refused(Inventory.move(stash, outer.uid, stash, at(outer, 0, 0), nil, uid), "inside")
		refused(Inventory.move(stash, outer.uid, stash, at(inner, 0, 0), nil, uid), "inside")
	end,
	["one thing can be taken out of a bag on a body"] = function()
		local body, me = new("@person"), new("@person")
		local bag, ammo = new("t_bag"), new("ammo_556_fmj", 12)
		ok(Inventory.put(body, bag, { holder = body.uid, slot = "backpack" }))
		ok(Inventory.put(body, ammo, at(bag, 2, 2)))
		ok(Inventory.move(body, ammo.uid, me, at(me, 0, 0, false, 3), nil, uid))
		assert(Inventory.find(body, ammo.uid) == nil and Inventory.find(me, ammo.uid).grid == 3)
		assert(body.parts.backpack == bag, "the bag stays on")
	end,
	["gear only goes where it's worn"] = function()
		local me = new("@person")
		refused(Inventory.put(me, new("ar556_sentry"), { holder = me.uid, slot = "helmet" }), "slot")
		refused(Inventory.put(me, new("ar556_sentry"), { holder = me.uid, slot = "nonsense" }), "slot")
		ok(Inventory.put(me, new("ar556_sentry"), { holder = me.uid, slot = "primary" }))
		refused(Inventory.put(me, new("ar556_sentry"), { holder = me.uid, slot = "primary" }), "space")
		local vest = new("t_vest")
		ok(Inventory.put(me, vest, { holder = me.uid, slot = "armor" }))
		refused(Inventory.put(me, new("t_carrier"), { holder = me.uid, slot = "rig" }), "armor")
		ok(Inventory.put(me, new("t_rig"), { holder = me.uid, slot = "rig" }))
	end,
	["quick move wears it, then uses rig, pockets and bag"] = function()
		local me = new("@person")
		assert(Inventory.quickSpot(me, new("ar556_sentry")).slot == "primary")
		local rig, bag = new("t_rig"), new("t_bag")
		ok(Inventory.put(me, rig, Inventory.quickSpot(me, rig)))
		ok(Inventory.put(me, bag, Inventory.quickSpot(me, bag)))
		local where = {}
		for _ = 1, 3 do
			local mag = new("mag_ar556_30")
			local spot = Inventory.quickSpot(me, mag)
			ok(Inventory.put(me, mag, spot))
			table.insert(where, spot.holder)
		end
		assert(where[1] == rig.uid and where[2] == rig.uid and where[3] == bag.uid)
	end,
	["what doesn't fit comes back"] = function()
		local crate = new("@crate")
		local fitted = 0
		for _ = 1, 10 do
			if Inventory.add(crate, new("ar556_sentry")) == nil then
				fitted += 1
			end
		end
		assert(fitted == 2, `{fitted} fitted`)
		assert(Inventory.add(crate, new("ammo_556_fmj", 60)) == nil)
		local left = crate
		for _ = 1, 5 do
			left = Inventory.add(crate, new("ammo_556_fmj", 60))
		end
		assert(left ~= nil and left.count == 60, "the sixth stack is handed back")
	end,
	["magazines load by hand, mixed, last in first out"] = function()
		extra.ammo_556_t = {
			id = "ammo_556_t",
			size = { w = 1, h = 1 },
			stack = 60,
			weight = 1,
			slots = {},
			ammo = { caliber = "556" },
		}
		extra.ammo_9 = {
			id = "ammo_9",
			size = { w = 1, h = 1 },
			stack = 60,
			weight = 1,
			slots = {},
			ammo = { caliber = "9x19" },
		}
		local stash = new("@stash")
		local mag, ball, tracer, wrong =
			new("mag_ar556_30"), new("ammo_556_fmj", 25), new("ammo_556_t", 10), new("ammo_9", 9)
		for i, thing in { mag, ball, tracer, wrong } do
			ok(Inventory.put(stash, thing, at(stash, i, 0)))
		end
		refused(Inventory.loadMagazine(stash, mag.uid, wrong.uid, 1), "caliber")
		refused(Inventory.loadMagazine(stash, mag.uid, ball.uid, 26), "count")
		ok(Inventory.loadMagazine(stash, mag.uid, ball.uid, 25))
		assert(Inventory.find(stash, ball.uid) == nil, "an empty stack is gone")
		refused(Inventory.loadMagazine(stash, mag.uid, tracer.uid, 6), "full")
		ok(Inventory.loadMagazine(stash, mag.uid, tracer.uid, 5))
		local out = Inventory.unloadMagazine(stash, mag.uid, uid)
		assert(out.id == "ammo_556_t" and out.count == 5 and #mag.rounds == 25)
		-- The rounds may lie somewhere else than the magazine.
		local crate, more = new("@crate"), new("ammo_556_fmj", 3)
		ok(Inventory.put(crate, more, at(crate, 0, 0)))
		refused(Inventory.loadMagazine(stash, mag.uid, more.uid, 1), "gone")
		ok(Inventory.loadMagazine(stash, mag.uid, more.uid, 1, crate))
		assert(more.count == 2 and #mag.rounds == 26)
		ok(Inventory.loadMagazine(stash, mag.uid, more.uid, 2, crate))
		assert(Inventory.find(crate, more.uid) == nil and #mag.rounds == 28)
	end,
	["parts swap places with the ones on the gun"] = function()
		local stash, gun = new("@stash"), new("ar556_sentry")
		Gunsmith.factory(gun, uid)
		ok(Inventory.put(stash, gun, at(stash, 0, 0)))
		local grip, guard = new("grip_vert_tread"), gun.parts.handguard
		ok(Inventory.put(stash, grip, at(stash, 7, 3)))
		ok(Inventory.fit(stash, grip.uid, stash, guard.uid, "bottom"))
		assert(guard.parts.bottom == grip and Inventory.find(stash, grip.uid).holder == guard)
		-- The old one lands where the new one lay.
		local stub = new("grip_angle_fin")
		ok(Inventory.put(stash, stub, at(stash, 9, 9)))
		ok(Inventory.fit(stash, stub.uid, stash, guard.uid, "bottom"))
		local lies = Inventory.find(stash, grip.uid)
		assert(lies.holder == stash and stash.grids[1][lies.index].x == 9)
		-- Refusals change nothing.
		local before = audit({ stash })
		refused(Inventory.fit(stash, grip.uid, stash, gun.uid, "stock"), "slot")
		refused(Inventory.fit(stash, "nothing", stash, gun.uid, "stock"), "gone")
		refused(Inventory.fit(stash, guard.uid, stash, guard.uid, "bottom"), "gone")
		refused(
			Inventory.move(stash, grip.uid, stash, { holder = guard.uid, slot = "bottom" }, nil, uid),
			"space"
		)
		for id, count in audit({ stash }) do
			assert(before[id] == count, id)
		end
		-- Dragging works as well, both ways.
		ok(Inventory.move(stash, stub.uid, stash, at(stash, 0, 12), nil, uid))
		assert(guard.parts.bottom == nil)
		ok(Inventory.move(stash, grip.uid, stash, { holder = guard.uid, slot = "bottom" }, nil, uid))
		assert(guard.parts.bottom == grip)
	end,
	["a part with no room to go back stays where it is"] = function()
		local crate, stash, gun = new("t_rig"), new("@stash"), new("ar556_sentry")
		Gunsmith.factory(gun, uid)
		ok(Inventory.put(stash, gun, at(stash, 0, 0)))
		local pad = new("grip_vert_tread")
		ok(Inventory.put(crate, pad, at(crate, 0, 0)))
		ok(Inventory.put(crate, new("mag_ar556_30"), at(crate, 0, 0, false, 2)))
		refused(Inventory.fit(crate, nil, stash, gun.uid, "handguard"), "space")
		assert(gun.parts.handguard and #crate.grids[1] == 1)
	end,
	["a saved gun with impossible parts loses only those"] = function()
		local stash, gun = new("@stash"), new("ar556_sentry")
		Gunsmith.factory(gun, uid)
		gun.parts.optic = new("grip_vert_tread")
		gun.parts.magnifier = new("optic_dot_tube")
		gun.parts.magazine = new("mag_ar556_30")
		ok(Inventory.put(stash, gun, at(stash, 0, 0)))
		local loose = Inventory.repair(stash)
		assert(#loose == 2 and gun.parts.optic == nil and gun.parts.magnifier == nil)
		assert(gun.parts.magazine and gun.parts.handguard and gun.parts.stock)
	end,
	["weight counts everything inside"] = function()
		local bag, mag = new("t_bag"), new("mag_ar556_30")
		mag.rounds = { "ammo_556_fmj", "ammo_556_fmj" }
		ok(Inventory.put(bag, mag, at(bag, 0, 0)))
		harness.near(Inventory.weight(bag), 1 + Items.get("mag_ar556_30").weight + 2 * 0.012, 1e-9)
	end,
	["a damaged save is repaired and nothing is thrown away"] = function()
		local stash = new("@stash")
		local bag, ammo = new("t_bag"), new("ammo_556_fmj", 500)
		ok(Inventory.put(stash, bag, at(stash, 0, 0)))
		ok(Inventory.put(stash, ammo, at(bag, 0, 0)))
		table.insert(stash.grids[1], { x = 1, y = 1, turned = false, item = new("ar556_sentry") }) -- overlaps
		table.insert(stash.grids[1], { x = 5, y = 0, turned = false, item = table.clone(ammo) }) -- copied
		table.insert(
			stash.grids[1],
			{ x = 6, y = 0, turned = false, item = { uid = "old", id = "removed_item" } }
		)
		local loose = Inventory.repair(stash)
		assert(#loose == 3 and ammo.count == 60, `{#loose} loose`)
		audit({ stash })
		assert(#Inventory.repair(stash) == 0, "a repaired save stays as it is")
	end,
	["20,000 random actions never copy or lose anything"] = function()
		local random = 11
		local function roll(n: number): number
			random = (random * 1103515245 + 12345) % 2147483648
			return math.floor(random / 65536) % n + 1
		end
		local roots = { new("@person"), new("@stash"), new("@person"), new("@crate") }
		local ids =
			{ "ar556_sentry", "mag_ar556_30", "ammo_556_fmj", "t_bag", "t_rig", "t_carrier", "t_vest" }
		for _ = 1, 40 do
			local id = ids[roll(#ids)]
			Inventory.add(roots[2], new(id, if id == "ammo_556_fmj" then roll(60) else nil))
		end
		local slots = { "primary", "secondary", "rig", "armor", "backpack", "helmet" }
		local before = audit(roots)
		local worked = 0
		for step = 1, 20000 do
			local all: { any } = {}
			for _, root in roots do
				Inventory.walk(root, function(inner: any)
					table.insert(all, { root = root, item = inner })
					return false
				end)
			end
			local a, b = all[roll(#all)], all[roll(#all)]
			local kind, problem = roll(10), nil
			if kind <= 5 then
				local count = if roll(3) == 1 then roll(60) else nil
				local target = at(b.item, roll(12) - 2, roll(12) - 2, roll(2) == 1, roll(4))
				if kind <= 3 and Items.get(a.item.id) then
					target = Inventory.spot(b.item, a.item) or target
				end
				problem = Inventory.move(a.root, a.item.uid, b.root, target, count, uid)
			elseif kind <= 7 then
				local target = { holder = b.item.uid, slot = slots[roll(#slots)] }
				problem = Inventory.move(a.root, a.item.uid, b.root, target, nil, uid)
			elseif kind == 8 then
				problem = Inventory.merge(a.root, a.item.uid, b.root, b.item.uid, nil)
			elseif kind == 9 then
				problem = Inventory.loadMagazine(b.root, b.item.uid, a.item.uid, roll(30))
			else
				local out = Inventory.unloadMagazine(a.root, a.item.uid, uid)
				while out do
					out = Inventory.add(roots[roll(#roots)], out)
				end
				problem = "skip"
			end
			worked += if problem == nil then 1 else 0
			if step % 200 == 0 then
				local now = audit(roots)
				for id, count in before do
					assert(now[id] == count, `step {step}: {id} was {count}, is {now[id]}`)
				end
				for id in now do
					assert(before[id], id)
				end
			end
		end
		assert(worked > 500, `only {worked} actions did anything`)
	end,
	["helmet parts go only on helmets that take them, and come off with a mouse move"] = function()
		local me, helmet = new("@person"), new("helmet_varrow_hc")
		ok(Inventory.put(me, helmet, { holder = me.uid, slot = "helmet" }))
		local part, wrong = nil, nil
		for _, def in Items.list do
			local id = def.id
			if def.fits and #def.slots > 0 then
				if table.find(def.fits, helmet.id) then
					part = part or id
				elseif def.slots[1] ~= "nightVision" then
					wrong = wrong or id
				end
			end
		end
		assert(part and wrong, "no parts to try")
		local slot = realGet(part).slots[1]
		refused(
			Inventory.put(me, new(wrong), { holder = helmet.uid, slot = realGet(wrong).slots[1] }),
			"slot"
		)
		local fitted = new(part)
		local spot = Inventory.quickSpot(me, fitted)
		assert(spot.holder == helmet.uid and spot.slot == slot)
		ok(Inventory.put(me, fitted, spot))
		assert(#Inventory.repair(me) == 0 and helmet.parts[slot] == fitted)
		ok(Inventory.move(me, fitted.uid, me, at(me, 0, 0), nil, uid))
	end,
	["what can't be worn together is refused, but fine in a bag"] = function()
		local Rules = harness.shared("Wear/Rules")
		local headset, helmet = nil, nil
		for _, first in Items.list do
			for _, second in Items.list do
				local a, b = first.id, second.id
				if first.slots[1] == "headset" and second.slots[1] == "helmet" and Rules.clash({ a }, b) then
					headset, helmet = a, b
				end
			end
		end
		assert(headset, "nothing clashes")
		local me, bag = new("@person"), new("@crate")
		local worn, second = new(headset), new(helmet)
		ok(Inventory.put(me, worn, { holder = me.uid, slot = "headset" }))
		refused(Inventory.put(me, second, { holder = me.uid, slot = "helmet" }), "clash")
		ok(Inventory.put(bag, second, at(bag, 0, 0)))
		ok(Inventory.move(me, worn.uid, bag, at(bag, 2, 0), nil, uid))
		ok(Inventory.move(bag, second.uid, me, { holder = me.uid, slot = "helmet" }, nil, uid))
	end,
	["a new player starts with a rig full of magazines"] = function()
		local Kit = harness.shared("Inventory/Kit")
		local me, stash = new("@person"), new("@stash")
		assert(#Kit.give(me, stash, uid) == 0)
		local parts = me.parts
		assert(parts.primary and parts.armor and parts.backpack and parts.rig)
		local GunLoad = harness.shared("Inventory/GunLoad")
		assert(#GunLoad.spares(me, parts.primary) >= 3)
		assert(#Inventory.repair(me) == 0)
	end,
	["a storage case only takes its own sort, and only at home when it is full"] = function()
		local stash, person = new("@stash"), new("@person")
		local ammo, keys, all = new("case_ammo"), new("case_keys"), new("case_items")
		local rounds, key, pills = new("ammo_556_fmj", 40), new("key_freight_gate"), new("painkillers")
		for _, thing in { ammo, keys, all, rounds, key, pills } do
			assert(Inventory.add(stash, thing) == nil)
		end
		refused(Inventory.move(stash, pills.uid, stash, at(ammo, 0, 0), nil, uid), "kind")
		refused(Inventory.move(stash, ammo.uid, stash, at(all, 0, 0), nil, uid), "kind")
		ok(
			Inventory.move(
				stash,
				ammo.uid,
				person,
				{ holder = person.uid, slot = "backpack" } :: any,
				nil,
				uid
			)
					== "slot"
				and nil
		)
		local pack = new("daypack")
		ok(Inventory.put(person, pack, { holder = person.uid, slot = "backpack" } :: any))
		-- Empty it may go anywhere, also out of a raid.
		ok(Inventory.move(stash, ammo.uid, person, at(pack, 0, 0), nil, uid))
		refused(Inventory.move(stash, rounds.uid, person, at(ammo, 0, 0), nil, uid), "home")
		ok(Inventory.move(person, ammo.uid, stash, Inventory.spot(stash, ammo), nil, uid))
		ok(Inventory.move(stash, rounds.uid, stash, at(ammo, 0, 0), nil, uid))
		refused(Inventory.move(stash, ammo.uid, person, at(pack, 0, 0), nil, uid), "home")
		-- Not inside a bag either.
		local bag = new("daypack")
		ok(Inventory.put(stash, bag, Inventory.spot(stash, bag)))
		ok(Inventory.move(stash, ammo.uid, stash, at(bag, 0, 0), nil, uid))
		local worn = Inventory.remove(person, pack.uid)
		assert(worn)
		refused(
			Inventory.move(
				stash,
				bag.uid,
				person,
				{ holder = person.uid, slot = "backpack" } :: any,
				nil,
				uid
			),
			"home"
		)
		-- The key case comes along with everything in it.
		ok(Inventory.move(stash, key.uid, stash, at(keys, 0, 0), nil, uid))
		ok(Inventory.move(stash, keys.uid, person, at(person, 0, 0), nil, uid))
		assert(#Inventory.repair(stash) == 0 and #Inventory.repair(person) == 0)
	end,
	["a closed box opens where it lies, or stays closed"] = function()
		local stash = new("@stash")
		local box = new("ammobox_12")
		box.found = true
		assert(Inventory.add(stash, box) == nil)
		ok(Inventory.unpack(stash, box.uid, uid))
		assert(audit({ stash }).ammo_12_buck == 25 and audit({ stash }).ammobox_12 == nil)
		for _, placed in stash.grids[1] do
			assert(placed.item.found)
		end
		local person = new("@person")
		for x = 1, 4 do
			local other = new("ammobox_12")
			ok(Inventory.put(person, other, at(person, 0, 0, false, x)))
		end
		local first = person.grids[1][1].item
		refused(Inventory.unpack(person, first.uid, uid), "space")
		assert(audit({ person }).ammobox_12 == 4 and audit({ person }).ammo_12_buck == nil)
	end,
	["every box holds rounds of its own caliber"] = function()
		local boxes = 0
		for _, def in Items.list do
			if def.pack then
				local inside = Items.get(def.pack.id)
				assert(inside.ammo and def.pack.count >= 10, def.id)
				boxes += 1
			end
		end
		assert(boxes >= 15, boxes) -- one for nearly every caliber some gun takes
	end,
	["a stash is put in order with nothing lost, or left as it is"] = function()
		local Tidy = harness.shared("Inventory/Tidy")
		local made = 0
		local function new(id: string): any
			made += 1
			return Inventory.new(id, `tidy{made}`)
		end
		local stash = new("@stash")
		for _, id in { "bandage", "vk47_bastion", "marks", "daypack", "pliers", "ar556_sentry", "bandage" } do
			assert(Inventory.add(stash, new(id)) == nil)
		end
		local bag = Inventory.first(stash, "daypack")
		assert(Inventory.add(bag, new("pliers")) == nil)
		stash.grids[1][2].y += 9 -- somewhere far down
		assert(Tidy(stash) == nil and #stash.grids[1] == 7)
		audit({ stash })
		assert(#Inventory.repair(stash) == 0, "something lies on something else")
		assert(#bag.grids[1] == 1, "what is in a bag stays there")
		local first = stash.grids[1][1]
		assert(first.x == 0 and first.y == 0 and Items.get(first.item.id).gun, "guns come first")
		assert(stash.grids[1][7].item.id == "marks")
		-- To the last cell.
		local full = new("@stash")
		while Inventory.add(full, new("pliers")) == nil do
		end
		local count, before = #full.grids[1], full.grids[1]
		assert(Tidy(full) == nil and #full.grids[1] == count and #Inventory.repair(full) == 0)
		-- More than there is room for, as nobody could have it: nothing moves.
		before = full.grids[1]
		table.insert(before, { item = new("vk47_bastion"), x = 0, y = 0, turned = false })
		assert(Tidy(full) == "tidy" and full.grids[1] == before)
		assert(Tidy(new("daypack")) == "gone")
	end,
}
