--!strict
-- Turns an AILoadouts spec into real item instances for an NPC, and drops a
-- searchable body with everything it still carries when it dies.
--
-- NPC items are world items ("w-" uids, like LootSpawner's) marked found in
-- raid: whoever loots them gets FIR gear (InventoryRemotes' onLooted too).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AILoadouts = require(ReplicatedStorage.Shared.AILoadouts)
local ArmorSlots = require(ReplicatedStorage.Shared.ArmorSlots)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local LootTables = require(ReplicatedStorage.Shared.LootTables)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local WorldContainers = require(script.Parent.Parent.WorldContainers)

type ItemInstance = Types.ItemInstance

export type Loadout = {
	primary: ItemInstance?,
	holster: ItemInstance?,
	helmet: ItemInstance?,
	armor: ItemInstance?,
	rig: ItemInstance?,
	belt: ItemInstance?,
	backpack: ItemInstance?,
	headset: ItemInstance?,
	faceCover: ItemInstance?,
	eyewear: ItemInstance?,
	pockets: Types.GridState,
}

local POCKETS_W, POCKETS_H = 4, 1
local BODY_W, BODY_H = 10, 12

local NpcGear = {}

function NpcGear.newItem(defId: string, stack: number?): ItemInstance
	local def = Items.getOrError(defId)
	local item: ItemInstance = {
		uid = `w-{HttpService:GenerateGUID(false)}`,
		defId = defId,
		stack = math.clamp(stack or 1, 1, def.maxStack),
		foundInRaid = true,
	}
	if def.gridWidth ~= nil and def.gridHeight ~= nil then
		item.contents = Grid.new(def.gridWidth, def.gridHeight)
	end
	if def.armor ~= nil then
		item.durability = def.armor.durability
	end
	return item
end

local function loadedMag(
	magId: string,
	ammoId: string,
	fill: AILoadouts.Range,
	rng: () -> number
): ItemInstance
	local mag = NpcGear.newItem(magId)
	Magazine.push(mag, ammoId, AILoadouts.rollRounds(fill, Magazine.capacity(mag), rng))
	return mag
end

-- First grid with room: rig, pockets, then backpack.
local function stow(loadout: Loadout, item: ItemInstance): boolean
	local rig = loadout.rig
	if rig ~= nil and rig.contents ~= nil and Grid.autoPlace(rig.contents, item) ~= nil then
		return true
	end
	if Grid.autoPlace(loadout.pockets, item) ~= nil then
		return true
	end
	local pack = loadout.backpack
	return pack ~= nil and pack.contents ~= nil and Grid.autoPlace(pack.contents, item) ~= nil
end

-- Pockets first for small things (meds, shells), then rig, then backpack.
local function pocket(loadout: Loadout, item: ItemInstance): boolean
	if Grid.autoPlace(loadout.pockets, item) ~= nil then
		return true
	end
	return stow(loadout, item)
end

local function weapon(spec: AILoadouts.WeaponSpec, loadout: Loadout, rng: () -> number): ItemInstance
	local gun = NpcGear.newItem(spec.weapon)
	-- Factory parts, then the spec's parts by slot path.
	WeaponMods.installDefaults(gun, function(defId: string): ItemInstance
		return NpcGear.newItem(defId)
	end)
	local mods = spec.mods
	if mods ~= nil then
		local ok, reason = WeaponMods.install(gun, mods, function(defId: string): ItemInstance
			return NpcGear.newItem(defId)
		end)
		if not ok then
			warn(`[NpcGear] {spec.weapon}: {reason}`)
		end
	end
	local mag = loadedMag(spec.mag, spec.ammo, spec.fill, rng)
	gun.chambered = Magazine.pop(mag)
	gun.mag = mag
	for _ = 1, spec.spares or 0 do
		stow(loadout, loadedMag(spec.mag, spec.ammo, { min = 1, max = 1 }, rng))
	end
	return gun
end

-- Fits the spec's modular parts on a shell (bad entries warn and are skipped).
local function fitParts(shell: ItemInstance?, parts: { [string]: string }?)
	if shell == nil or parts == nil then
		return
	end
	local ok, reason = GearMods.fit(shell, parts, function(partId: string): ItemInstance
		return NpcGear.newItem(partId)
	end)
	if not ok then
		warn(`[NpcGear] {shell.defId}: {reason}`)
	end
end

-- Builds the item instances for a spec. Items that don't fit anywhere are dropped.
function NpcGear.build(spec: AILoadouts.Spec, rng: () -> number): Loadout
	local loadout: Loadout = { pockets = Grid.new(POCKETS_W, POCKETS_H) }
	-- Containers first so spares and pocket items have somewhere to go.
	if spec.rig ~= nil then
		loadout.rig = NpcGear.newItem(spec.rig)
	end
	if spec.backpack ~= nil then
		loadout.backpack = NpcGear.newItem(spec.backpack)
	end
	if spec.helmet ~= nil then
		loadout.helmet = NpcGear.newItem(spec.helmet)
	end
	if spec.belt ~= nil then
		loadout.belt = NpcGear.newItem(spec.belt)
	end
	fitParts(loadout.helmet, spec.helmetParts)
	fitParts(loadout.rig, spec.rigParts)
	fitParts(loadout.belt, spec.beltParts)
	-- An armored rig fills the body armor slot too (same rule as players).
	if spec.armor ~= nil and not ArmorSlots.armorBlockedBy(spec.rig) then
		loadout.armor = NpcGear.newItem(spec.armor)
	end
	if spec.primary ~= nil then
		loadout.primary = weapon(spec.primary, loadout, rng)
	end
	if spec.holster ~= nil then
		loadout.holster = weapon(spec.holster, loadout, rng)
	end
	for _, entry in spec.pockets do
		local stack = AILoadouts.rollPocket(entry, rng)
		local maxStack = Items.getOrError(entry.id).maxStack
		while stack > 0 do
			local n = math.min(stack, maxStack)
			stack -= n
			if not pocket(loadout, NpcGear.newItem(entry.id, n)) then
				break
			end
		end
	end
	return loadout
end

-- Puts worn kit (face cover, eyewear, headset item ids; any may be nil) on
-- an NPC built by `build`. Drops on death with the rest of its gear.
function NpcGear.wear(loadout: Loadout, wear: AILoadouts.Wear)
	if wear.faceCover ~= nil then
		loadout.faceCover = NpcGear.newItem(wear.faceCover)
	end
	if wear.eyewear ~= nil then
		loadout.eyewear = NpcGear.newItem(wear.eyewear)
	end
	-- Helmet ear pro is the headset (EquipSlots, GearMods).
	if wear.headset ~= nil and not EquipSlots.hasEarPro(loadout.helmet) then
		loadout.headset = NpcGear.newItem(wear.headset)
	end
end

-- Everything an NPC carries as a flat list of top-level items (rig and
-- backpack keep their contents inside them).
function NpcGear.carried(loadout: Loadout): { ItemInstance }
	local list: { ItemInstance } = {}
	local function add(item: ItemInstance?)
		if item ~= nil then
			table.insert(list, item)
		end
	end
	add(loadout.primary)
	add(loadout.holster)
	add(loadout.helmet)
	add(loadout.armor)
	add(loadout.rig)
	add(loadout.belt)
	add(loadout.backpack)
	add(loadout.headset)
	add(loadout.faceCover)
	add(loadout.eyewear)
	for _, entry in loadout.pockets.entries do
		table.insert(list, entry.item)
	end
	return list
end

local TITLES: { [string]: string } = {
	drifter = "Dead Drifter",
	foreman = "The Foreman's body",
	guard = "Dead Yard Crew",
}

-- Drops a searchable body at `position` with the NPC's gear plus a roll on
-- `lootTable` (its extra pocket/bag loot). Returns the container.
function NpcGear.dropBody(
	kind: string,
	position: Vector3,
	loadout: Loadout,
	lootTable: string?,
	random: Random
): WorldContainers.Container
	local items = NpcGear.carried(loadout)
	if lootTable ~= nil and LootTables.has(lootTable) then
		for _, r in LootTables.roll(lootTable, random) do
			table.insert(items, NpcGear.newItem(r.id, r.stack))
		end
	end
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(2, 1, 5)
	body.Color = Color3.fromRGB(64, 66, 60)
	body.Material = Enum.Material.Fabric
	body.CFrame = CFrame.new(position.X, position.Y - 2.5, position.Z)
		* CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	local grid = WorldContainers.create(TITLES[kind] or "Body", body, BODY_W, BODY_H, "Search", false)
	WorldContainers.fill(grid, items)
	return grid
end

return NpcGear
