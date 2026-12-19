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
	slots: { primary: Types.ItemInstance?, holster: Types.ItemInstance?, backpack: Types.ItemInstance? },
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
		end
	end
	return {
		marks = data.marks,
		level = data.level,
		slots = {
			primary = data.loadout.primary,
			holster = data.loadout.holster,
			-- The bag's contents are sent as the "backpack" container instead.
			backpack = if data.loadout.backpack
				then {
					uid = data.loadout.backpack.uid,
					defId = data.loadout.backpack.defId,
					stack = 1,
					foundInRaid = data.loadout.backpack.foundInRaid,
				}
				else nil,
		},
		containers = containers,
	}
end

return ProfileView
