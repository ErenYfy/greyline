--!strict
-- Rolls loot into every crate and loose-item spot when the raid starts.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local Items = require(ReplicatedStorage.Shared.Items)
local Keys = require(ReplicatedStorage.Shared.Keys)
local LootTables = require(ReplicatedStorage.Shared.LootTables)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Greybox = require(script.Parent.Greybox)
local Locks = require(script.Parent.Locks)
local WorldContainers = require(script.Parent.WorldContainers)

local LootSpawner = {}

local CRATE_COLOR = Color3.fromRGB(104, 84, 58)
local LAB_COLOR = Color3.fromRGB(170, 172, 176)
local LOOSE_COLOR = Color3.fromRGB(214, 160, 70)
local STASH_COLOR = Color3.fromRGB(58, 62, 60)

-- World items get a server uid; "w-" marks them as never having been in a profile.
local function newItem(defId: string, stack: number): Types.ItemInstance
	local def = Items.getOrError(defId)
	return {
		uid = `w-{HttpService:GenerateGUID(false)}`,
		defId = defId,
		stack = math.clamp(stack, 1, def.maxStack),
		foundInRaid = true,
	}
end

-- Found weapons carry their default magazine, partly loaded with one ammo type
-- of their caliber, and an empty chamber.
local function worldItem(defId: string, stack: number, rng: Random): Types.ItemInstance
	local item = newItem(defId, stack)
	local stats = Weapons.get(defId)
	if stats ~= nil then
		local mag = newItem(stats.defaultMag, 1)
		local choices = Ammo.forCaliber(stats.caliber)
		local capacity = Magazine.capacity(mag)
		if #choices > 0 and capacity > 0 then
			local ammo = choices[rng:NextInteger(1, #choices)]
			Magazine.push(mag, ammo.id, rng:NextInteger(math.ceil(capacity * 0.2), math.ceil(capacity * 0.7)))
		end
		item.mag = mag
		-- Found guns come in their factory build.
		WeaponMods.installDefaults(item, function(partId: string): Types.ItemInstance
			return newItem(partId, 1)
		end)
	end
	return item
end

function LootSpawner.spawn(spots: { Greybox.LootSpot }, rng: Random): number
	local total = 0
	for _, spot in spots do
		local rolls = LootTables.roll(spot.lootTable, rng)
		if #rolls == 0 and spot.lock == nil then
			continue
		end
		local items: { Types.ItemInstance } = {}
		for _, r in rolls do
			table.insert(items, worldItem(r.id, r.stack, rng))
		end
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = spot.kind == "crate"
		p.CFrame = spot.cframe
		local lockId = spot.lock
		if lockId ~= nil then
			-- Locked stash: a small strongbox that needs its key first.
			p.Size = Vector3.new(2, 1.6, 2)
			p.Color = STASH_COLOR
			p.Material = Enum.Material.DiamondPlate
			p.Name = "Stash"
			local lock = Keys.get(lockId)
			local title = if lock then lock.name else "Locked stash"
			local c = WorldContainers.create(title, p, 5, 3, "Search", false)
			WorldContainers.fill(c, items)
			Locks.stash(lockId, c)
		elseif spot.kind == "crate" then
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
