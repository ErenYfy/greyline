--!strict
-- Builds the copies of profile data that are sent to their owner.
-- Remote events serialize at send time, so the client never holds live tables.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local ProfileTemplate = require(script.Parent.ProfileTemplate)

export type ContainerView = { id: string, title: string, grid: Types.GridState }

export type InventoryView = {
	marks: number,
	level: number,
	-- Keyed by equip slot name. Bags and rigs are sent without contents; their
	-- grids come as the "backpack" and "rig" containers instead.
	slots: { [string]: Types.ItemInstance },
	quickSlots: { [string]: string },
	containers: { ContainerView },
}

local ProfileView = {}

-- `ids` lists the player containers this place shows, in display order.
function ProfileView.inventory(data: ProfileTemplate.ProfileData, ids: { string }): InventoryView
	local containers: { ContainerView } = {}
	for _, id in ids do
		if id == "stash" then
			table.insert(containers, { id = id, title = "STASH", grid = data.stash })
		elseif id == "pockets" then
			table.insert(containers, { id = id, title = "POCKETS", grid = data.loadout.pockets })
		elseif id == "secure" then
			table.insert(containers, { id = id, title = "SECURE CONTAINER", grid = data.secure })
		elseif id == "backpack" then
			local pack = data.loadout.backpack
			if pack ~= nil and pack.contents ~= nil then
				table.insert(containers, { id = id, title = "BACKPACK", grid = pack.contents })
			end
		elseif id == "rig" then
			local rig = data.loadout.rig
			if rig ~= nil and rig.contents ~= nil then
				table.insert(containers, { id = id, title = "CHEST RIG", grid = rig.contents })
			end
		end
	end
	local slots: { [string]: Types.ItemInstance } = {}
	for _, slot in { "primary", "holster", "helmet", "armor", "rig", "backpack" } do
		local item: Types.ItemInstance? = (data.loadout :: any)[slot]
		if item ~= nil then
			if item.contents ~= nil then
				local copy = table.clone(item)
				copy.contents = nil
				slots[slot] = copy
			else
				slots[slot] = item
			end
		end
	end
	return {
		marks = data.marks,
		level = data.level,
		slots = slots,
		quickSlots = data.loadout.quickSlots,
		containers = containers,
	}
end

return ProfileView
