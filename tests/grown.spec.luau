--!strict
-- A gun takes more cells with a big suppressor or a big magazine on it. It never
-- lies on top of something else, and nothing is lost where it grew in a save.
local harness = require("./harness")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Moves = harness.shared("Menu/InventoryMoves")
local Reasons = harness.shared("Menu/Reasons")
local Traders = harness.shared("Traders")

local GUN = "ar556_sentry"
local LONG, SHORT, DRUM, USUAL = "supp_556_long", "supp_556", "mag_ar_drum", "mag_ar556_30"

local count = 0
local function uid(): string
	count += 1
	return `n{count}`
end
local function new(id: string): any
	return Inventory.new(id, uid())
end

local function lay(root: any, item: any, x: number, y: number, turned: boolean?): any
	table.insert(root.grids[1], { item = item, x = x, y = y, turned = turned == true })
	return item
end

local function placeOf(root: any, item: any): any
	for _, placed in root.grids[1] do
		if placed.item == item then
			return placed
		end
	end
	return nil
end

-- Nothing on top of anything, and nothing over the edge.
local function sound(root: any, w: number, h: number)
	local taken = {}
	for _, placed in root.grids[1] do
		local wide, high = Inventory.size(placed.item, placed.turned)
		for x = placed.x, placed.x + wide - 1 do
			for y = placed.y, placed.y + high - 1 do
				assert(x < w and y < h and not taken[x * 100 + y], `{placed.item.id} lies on something`)
				taken[x * 100 + y] = true
			end
		end
	end
end

return {
	["a gun is as big as its items say until something big is on it"] = function()
		for _, def in Items.list do
			if def.gun then
				local gun = Traders.make(def.id, uid)
				local magazine = LootRoll.magazineFor(def.id)
				if magazine and Gunsmith.check(gun, gun.uid, "magazine", new(magazine.id)) == nil then
					Gunsmith.swap(gun, gun.uid, "magazine", new(magazine.id))
				end
				local w, h = Inventory.size(gun, false)
				assert(w == def.size.w and h == def.size.h, `{def.id} grew without a reason`)
			end
		end
		local gun = Traders.make(GUN, uid)
		local function is(w: number, h: number): boolean
			local wide, high = Inventory.size(gun, false)
			local up, along = Inventory.size(gun, true)
			return wide == w and high == h and up == h and along == w
		end
		Gunsmith.swap(gun, gun.uid, "muzzle", new(SHORT))
		assert(is(5, 2), "a small suppressor makes it longer")
		Gunsmith.swap(gun, gun.uid, "muzzle", new(LONG))
		assert(is(6, 2), "a big suppressor doesn't make it longer")
		Gunsmith.swap(gun, gun.uid, "magazine", new(DRUM))
		assert(is(6, 3), "a drum doesn't make it higher")
	end,

	["a part that makes it bigger needs room around the gun"] = function()
		for _, way in { "put", "fit", "move" } do
			for _, id in { LONG, DRUM } do
				local slot = if id == DRUM then "magazine" else "muzzle"
				local stash = new("@stash")
				local gun = lay(stash, Traders.make(GUN, uid), 0, 0)
				local wall =
					lay(stash, new("duct_tape"), if id == DRUM then 2 else 5, if id == DRUM then 2 else 1)
				local part = lay(stash, new(id), 0, 10)
				-- Only the magazine goes on by dragging alone: the muzzle has something on.
				Gunsmith.swap(gun, gun.uid, "muzzle", nil)
				local function try(): string?
					if way == "fit" then
						return Inventory.fit(stash, part.uid, stash, gun.uid, slot)
					elseif way == "put" then
						table.remove(stash.grids[1], 3)
						local why = Inventory.put(stash, part, { holder = gun.uid, slot = slot })
						if why then
							lay(stash, part, 0, 10)
						end
						return why
					end
					return Inventory.move(stash, part.uid, stash, { holder = gun.uid, slot = slot }, nil, uid)
				end
				local before = #stash.grids[1]
				local why = try()
				assert(why == "grow", `{id} by {way}: {why}`)
				assert(#stash.grids[1] == before and gun.parts[slot] == nil, "a part of it was done")
				local words = Reasons("grow", part, gun)
				assert(string.find(words, "room"), words)
				Inventory.remove(stash, wall.uid)
				why = try()
				assert(why == nil and gun.parts[slot] == part, `{id} by {way}: {why}`)
				sound(stash, 10, 30)
			end
		end
	end,

	["at the edge, on you and beside its own part"] = function()
		local stash = new("@stash")
		local gun = lay(stash, Traders.make(GUN, uid), 5, 0) -- up to the last cell
		local part = lay(stash, new(LONG), 0, 0)
		assert(Inventory.fit(stash, part.uid, stash, gun.uid, "muzzle") == "grow")
		placeOf(stash, gun).x = 0
		-- The suppressor lies where the gun needs its new cell.
		placeOf(stash, part).x = 5
		assert(Inventory.fit(stash, part.uid, stash, gun.uid, "muzzle") == nil)
		sound(stash, 10, 30)
		-- The old one can't go back there: it finds a place of its own.
		assert(#stash.grids[1] == 2, "the old muzzle is gone")
		-- In your hands there is always room.
		local person = new("@person")
		person.parts = { primary = Traders.make(GUN, uid) }
		stash.grids[1] = {}
		local drum = lay(stash, new(DRUM), 0, 0)
		local to = { holder = person.parts.primary.uid, slot = "magazine" }
		assert(Inventory.move(stash, drum.uid, person, to, nil, uid) == nil)
	end,

	["it says so before you let go"] = function()
		local stash = new("@stash")
		local gun = lay(stash, Traders.make(GUN, uid), 0, 0)
		lay(stash, new("duct_tape"), 0, 2)
		local drum = lay(stash, new(DRUM), 0, 10)
		local roots = { [stash.uid] = stash, me = new("@person") }
		local ask = Moves.drop(roots, stash.uid, drum, { item = gun, root = stash.uid }, nil)
		assert(ask.problem == "grow", ask.problem)
		lay(stash, new("duct_tape"), 5, 0)
		local long = lay(stash, new(LONG), 0, 12)
		local fit = Moves.drop(roots, stash.uid, long, { item = gun, root = stash.uid }, nil)
		assert(fit.name == "fit" and fit.problem == "grow", fit.problem)
	end,

	["guns that grew in a save find a new place, and nothing is lost"] = function()
		for turned, x in { [false] = 0, [true] = 3 } :: { [boolean]: number } do
			local stash = new("@stash")
			local gun = Traders.make(GUN, uid)
			Gunsmith.swap(gun, gun.uid, "muzzle", new(LONG))
			Gunsmith.swap(gun, gun.uid, "magazine", new(DRUM))
			lay(stash, gun, x, 0, turned)
			local others = {}
			for cx = 0, 9 do
				for cy = 0, 8 do
					local wide, high = if turned then 2 else 5, if turned then 5 else 2
					if not (cx >= x and cx < x + wide and cy < high) then
						table.insert(others, { lay(stash, new("duct_tape"), cx, cy), cx, cy })
					end
				end
			end
			local loose = Inventory.repair(stash)
			assert(#loose == 0, `{#loose} things have no place`)
			assert(#stash.grids[1] == #others + 1)
			for _, one in others do
				local at = placeOf(stash, one[1])
				assert(at.x == one[2] and at.y == one[3], "the gun pushed something away")
			end
			sound(stash, 10, 30)
			-- And the next time it stays where it is.
			local at = table.clone(placeOf(stash, gun))
			assert(#Inventory.repair(stash) == 0)
			assert(placeOf(stash, gun).x == at.x and placeOf(stash, gun).y == at.y)
		end
	end,

	["a full stash hands the gun back whole"] = function()
		local stash = new("@stash")
		local gun = Traders.make(GUN, uid)
		Gunsmith.swap(gun, gun.uid, "muzzle", new(LONG))
		lay(stash, gun, 0, 0)
		for cx = 0, 9 do
			for cy = 0, 29 do
				if cx >= 5 or cy >= 2 then
					lay(stash, new("duct_tape"), cx, cy)
				end
			end
		end
		local all = #stash.grids[1]
		local loose = Inventory.repair(stash)
		assert(#loose == 1 and loose[1] == gun and gun.parts.muzzle.id == LONG)
		assert(#stash.grids[1] == all - 1)
	end,
}
