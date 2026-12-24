--!strict
local harness = require("./harness")
local Guns = harness.shared("Guns")
local Items = harness.shared("Items")

return {
	["every item makes sense"] = function()
		for _, def in Items.list do
			assert(string.match(def.id, "^[a-z0-9_]+$"), `{def.id}: odd id`)
			assert(def.name ~= "" and #def.short <= 12, `{def.id}: name`)
			assert(
				def.size.w >= 1 and def.size.h >= 1 and def.size.w % 1 == 0 and def.size.h % 1 == 0,
				def.id
			)
			assert(def.weight > 0 and def.price >= 0 and def.stack >= 1, def.id)
			assert(def.stack == 1 or #def.slots == 0, `{def.id}: worn items don't stack`)
			for _, grid in def.grids or {} do
				assert(grid.w >= 1 and grid.h >= 1, def.id)
			end
		end
	end,
	["every gun can be carried, loaded and fired"] = function()
		for _, gun in Guns.list do
			local carried, loaded, fed = false, false, false
			local own = Items.get(gun.id).holds
			loaded = own ~= nil and own.caliber == gun.caliber and own.size == gun.inside
			for _, def in Items.list do
				carried = carried or def.gun == gun.id
				local mag = def.magazine
				if mag and table.find(mag.fits, gun.id) then
					-- One for another caliber needs that barrel, and has rounds as well.
					loaded = loaded or (mag.size == gun.magSize and mag.caliber == gun.caliber)
				end
				fed = fed or (def.ammo ~= nil and def.ammo.caliber == gun.caliber)
			end
			assert(carried and loaded and fed, `{gun.id}: item {carried}, magazine {loaded}, ammo {fed}`)
		end
	end,
	["every magazine has rounds, and every round a magazine"] = function()
		local rounds, magazines = {}, {}
		for _, def in Items.list do
			if def.ammo then
				rounds[def.ammo.caliber] = true
			elseif def.magazine then
				magazines[def.magazine.caliber] = true
			end
		end
		for caliber in magazines do
			assert(rounds[caliber], caliber)
		end
		for caliber in rounds do
			assert(magazines[caliber], caliber)
		end
	end,
	["every item points at a real gun"] = function()
		for _, def in Items.list do
			if def.gun then
				assert(Guns.get(def.gun), `{def.id}: no gun {def.gun}`)
			end
			for _, id in if def.magazine then def.magazine.fits else {} do
				assert(Guns.get(id), `{def.id}: no gun {id}`)
			end
		end
	end,
}
