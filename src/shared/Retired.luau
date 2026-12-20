--!strict
-- Load-time clean-up of gear that no longer has a place in the game. Pure
-- module (runs under Lune); PlayerData runs it first on every profile load.
--
-- * Items whose kind no longer exists (Items.get is nil: the retired belts
--   and carrier/rig pouches, Eren 2026-12-20) leave every grid and slot and
--   are dropped. Grid code needs every id to be known (Grid.footprint), so
--   this runs before anything is placed.
-- * What a dropped item carried comes out loose: the contents of its grid
--   (a retired pouch's grid) and its fitted parts that still exist.
-- * Equipment slots that no longer exist (RETIRED_SLOTS: "belt") are emptied
--   the same way; a known item found there comes out loose.
-- * Gear parts that no longer fit a kept item come off (GearMods.sanitize:
--   pouches fitted on vests and rigs, helmet parts on a slot the helmet's
--   structure no longer has).
--
-- Returns the loose items (all known ids) for the caller to put in the
-- stash. Weapons and their part trees are left to WeaponMods.

local EquipSlots = require("./EquipSlots")
local GearMods = require("./GearMods")
local Items = require("./Items")
local Types = require("./Types")
local Weapons = require("./Weapons")

type ItemInstance = Types.ItemInstance
type GridState = Types.GridState

local Retired = {}

-- Loadout keys that were equipment slots once.
Retired.RETIRED_SLOTS = table.freeze({ "belt" })

export type ProfileLike = {
	stash: GridState,
	secure: GridState?,
	loadout: { [string]: any },
}

local function isItem(item: any): boolean
	return type(item) == "table" and type(item.defId) == "string"
end

local function known(item: any): boolean
	return isItem(item) and Items.get(item.defId) ~= nil
end

function Retired.sweep(profile: ProfileLike): { ItemInstance }
	local loose: { ItemInstance } = {}
	local keep: (item: ItemInstance) -> ()
	local drop: (item: any) -> ()

	-- A known item that comes out loose: cleaned like a kept one.
	local function free(item: ItemInstance)
		item.active = nil
		keep(item)
		table.insert(loose, item)
	end

	-- Known entries stay (and are cleaned); unknown ones go.
	local function sweepGrid(grid: any)
		if type(grid) ~= "table" or type(grid.entries) ~= "table" then
			return
		end
		for uid, entry in grid.entries do
			local item = if type(entry) == "table" then entry.item else nil
			if known(item) then
				keep(item)
			else
				grid.entries[uid] = nil
				drop(item)
			end
		end
	end

	-- An item that is dropped: what it carried comes out loose.
	function drop(item: any)
		if type(item) ~= "table" then
			return
		end
		local contents = item.contents
		item.contents = nil
		if type(contents) == "table" and type(contents.entries) == "table" then
			for _, entry in contents.entries do
				local inner = if type(entry) == "table" then entry.item else nil
				if known(inner) then
					free(inner)
				else
					drop(inner)
				end
			end
		end
		local mods = item.mods
		item.mods = nil
		if type(mods) == "table" then
			for _, part in mods do
				if known(part) then
					free(part)
				else
					drop(part)
				end
			end
		end
	end

	-- A kept item: its grid is swept and gear parts that no longer fit come off.
	function keep(item: ItemInstance)
		sweepGrid(item.contents)
		if item.mods ~= nil and Weapons.get(item.defId) == nil then
			for _, part in GearMods.sanitize(item) do
				if known(part) then
					-- A loose gear part carries no grid (old pouches did).
					local contents = part.contents
					part.contents = nil
					if contents ~= nil then
						drop({ contents = contents })
					end
					free(part)
				else
					drop(part)
				end
			end
		end
	end

	sweepGrid(profile.stash)
	sweepGrid(profile.secure)
	local loadout = profile.loadout
	sweepGrid(loadout.pockets)
	for _, slot in Retired.RETIRED_SLOTS do
		local item = loadout[slot]
		loadout[slot] = nil
		if known(item) then
			free(item)
		else
			drop(item)
		end
	end
	for _, slot in EquipSlots.LIST do
		local item = loadout[slot]
		if item ~= nil then
			if known(item) then
				keep(item)
			elseif isItem(item) then
				loadout[slot] = nil
				drop(item)
			end
		end
	end
	return loose
end

return table.freeze(Retired)
