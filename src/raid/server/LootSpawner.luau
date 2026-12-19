--!strict
-- Rolls loot into every crate and loose-item spot when the raid starts.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local LootTables = require(ReplicatedStorage.Shared.LootTables)
local Types = require(ReplicatedStorage.Shared.Types)
local Greybox = require(script.Parent.Greybox)
local WorldContainers = require(script.Parent.WorldContainers)

local LootSpawner = {}

local CRATE_COLOR = Color3.fromRGB(104, 84, 58)
local LAB_COLOR = Color3.fromRGB(170, 172, 176)
local LOOSE_COLOR = Color3.fromRGB(214, 160, 70)

-- World items get a server uid; "w-" marks them as never having been in a profile.
local function worldItem(defId: string, stack: number): Types.ItemInstance
	local def = Items.getOrError(defId)
	local item: Types.ItemInstance = {
		uid = `w-{HttpService:GenerateGUID(false)}`,
		defId = defId,
		stack = math.clamp(stack, 1, def.maxStack),
		foundInRaid = true,
	}
	if def.category == "Weapon" then
		item.loaded = 0
	end
	return item
end

function LootSpawner.spawn(spots: { Greybox.LootSpot }, rng: Random): number
	local total = 0
	for _, spot in spots do
		local rolls = LootTables.roll(spot.lootTable, rng)
		if #rolls == 0 then
			continue
		end
		local items: { Types.ItemInstance } = {}
		for _, r in rolls do
			table.insert(items, worldItem(r.id, r.stack))
		end
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = spot.kind == "crate"
		p.CFrame = spot.cframe
		if spot.kind == "crate" then
			p.Size = Vector3.new(4, 3, 3)
			p.Color = if spot.lootTable == "lab" then LAB_COLOR else CRATE_COLOR
			p.Material = if spot.lootTable == "lab" then Enum.Material.Metal else Enum.Material.WoodPlanks
			p.Name = "Crate"
			local title = if spot.lootTable == "lab" then "Lab cabinet" else "Supply crate"
			local c = WorldContainers.create(title, p, 6, 4, "Search", false)
			WorldContainers.fill(c, items)
		else
			p.Size = Vector3.new(1.2, 0.6, 1.2)
			p.Color = LOOSE_COLOR
			p.Material = Enum.Material.Fabric
			p.Name = "LooseItem"
			local def = Items.getOrError(items[1].defId)
			local c = WorldContainers.create(def.name, p, 4, 4, "Look", true)
			WorldContainers.fill(c, { items[1] })
		end
		total += #items
	end
	return total
end

return LootSpawner
