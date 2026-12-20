--!strict
-- Modular gear rules: bolt-on helmet parts and carrier, rig and belt pouches.
-- Pure module (runs under Lune). Data in GearParts.luau (shell slots, part
-- effects) and ItemsGearMods.luau (names, sizes, weights, prices).
--
-- Same model as weapon parts (WeaponMods): a shell item (helmet, plate
-- carrier, chest rig, body armour, belt) offers named slots; a fitted part
-- sits in the shell's `mods` under the slot name and travels with it. Gear
-- trees are one level deep: parts carry no parts.
--
-- A part goes in a slot when the shell has that slot, the slot is empty, the
-- part lists the slot, and every slot it `requires` is filled (NVG needs a
-- Shroud). A part comes off when no other fitted part requires its slot and,
-- for a pouch, its grid is empty.
--
-- EarPro decision: ear pro fitted on a worn helmet IS the player's headset.
-- It sets hearing (hearingDefId) and closes the separate headset slot:
--   * a headset can't be put on while the worn helmet has ear pro
--     (EquipSlots.canEquip),
--   * a helmet with ear pro can't be put on over a worn headset,
--   * ear pro can't be fitted to the worn helmet while a headset is worn.
-- So the two never stack, and taking either off simply frees the ears.
--
-- Pouches: a fitted pouch with a `grid` carries its own small grid in the
-- part's `contents`; the server addresses it as "gear:<equipSlot>/<slot>"
-- ("gear:rig/LeftChest"). Pouches with `quickSlots` add quick-use keys on top
-- of QUICK_BASE (up to every key in QUICK_KEYS).

local GearParts = require("./GearParts")
local Grid = require("./Grid")
local Items = require("./Items")
local Types = require("./Types")
local Weight = require("./Weight")

type ItemInstance = Types.ItemInstance
type GearPartDef = Types.GearPartDef
type GridState = Types.GridState

local GearMods = {}

-- Equipment slots whose item can be a shell, in walk order.
GearMods.EQUIP_SLOTS = table.freeze({ "helmet", "rig", "armor", "belt" })

-- Quick-use keys: QUICK_BASE are always there, pouches unlock the rest.
GearMods.QUICK_KEYS = table.freeze({ "4", "5", "6", "7", "8", "9" })
GearMods.QUICK_BASE = 4

GearMods.GRID_PREFIX = "gear:"
-- Helmet balance: ergonomics points lost per kg·stud of front (or rear) load.
GearMods.FRONT_PENALTY = 10
GearMods.REAR_PENALTY = 5

GearMods.HEADSET_WORN_REASON = "Take off your headset first: helmet ear pro replaces it."
GearMods.EARPRO_FITTED_REASON = "Your helmet's ear pro already covers your ears."

local byId: { [string]: GearPartDef } = {}
for _, def in GearParts.LIST do
	assert(byId[def.id] == nil, `duplicate gear part {def.id}`)
	byId[def.id] = def
end

local NO_SLOTS: { string } = table.freeze({} :: { string })

function GearMods.get(id: string): GearPartDef?
	return byId[id]
end

function GearMods.all(): { GearPartDef }
	return table.clone(GearParts.LIST)
end

local function shortName(id: string): string
	local item = Items.get(id)
	return if item then item.shortName else id
end

-- Slots a shell offers (by def id or instance); colour variants use their base's.
function GearMods.slotsOf(of: string | ItemInstance): { string }
	local id = if type(of) == "string" then of else of.defId
	return GearParts.SHELLS[Items.baseOf(id)] or NO_SLOTS
end

function GearMods.isShell(id: string): boolean
	return #GearMods.slotsOf(id) > 0
end

function GearMods.hasSlot(shell: string | ItemInstance, slot: string): boolean
	return table.find(GearMods.slotsOf(shell), slot) ~= nil
end

-- The part fitted in `slot`, if any.
function GearMods.partAt(shell: ItemInstance, slot: string): ItemInstance?
	local mods = shell.mods
	return if mods then mods[slot] else nil
end

export type Fitted = { slot: string, part: ItemInstance, def: GearPartDef }

-- Fitted parts in the shell's slot order. Parts under unknown slots or with
-- no part data are skipped (sanitize removes them on load).
function GearMods.fitted(shell: ItemInstance): { Fitted }
	local out: { Fitted } = {}
	local mods = shell.mods
	if mods == nil then
		return out
	end
	for _, slot in GearMods.slotsOf(shell) do
		local part = mods[slot]
		local def = if part then byId[part.defId] else nil
		if part ~= nil and def ~= nil then
			table.insert(out, { slot = slot, part = part, def = def })
		end
	end
	return out
end

-- What else is worn, for the ear pro / headset rule. `equipSlot` is where
-- the shell is worn (nil = not worn, e.g. in the stash).
export type Context = { equipSlot: string?, loadout: { [string]: any }? }

-- Can part `partId` go in the empty `slot` of `shell`? (false, reason) when not.
function GearMods.canInstall(
	shell: ItemInstance,
	slot: string,
	partId: string,
	ctx: Context?
): (boolean, string?)
	local slots = GearMods.slotsOf(shell)
	if #slots == 0 then
		return false, "nothing fits on that"
	end
	if table.find(slots, slot) == nil then
		return false, "no such slot"
	end
	local def = byId[partId]
	if def == nil then
		return false, "not a gear part"
	end
	if GearMods.partAt(shell, slot) ~= nil then
		return false, `{slot} slot is taken`
	end
	if table.find(def.slots, slot) == nil then
		return false, `doesn't go in the {slot} slot`
	end
	for _, needed in def.requires or {} do
		if GearMods.partAt(shell, needed) == nil then
			return false, `needs a {needed} first`
		end
	end
	if def.kind == "earpro" and ctx ~= nil and ctx.equipSlot == "helmet" then
		local loadout = ctx.loadout
		if loadout ~= nil and loadout.headset ~= nil then
			return false, GearMods.HEADSET_WORN_REASON
		end
	end
	return true, nil
end

-- The first slot of `shell` that takes `partId`, if any.
function GearMods.findSlotFor(shell: ItemInstance, partId: string, ctx: Context?): string?
	for _, slot in GearMods.slotsOf(shell) do
		if GearMods.canInstall(shell, slot, partId, ctx) then
			return slot
		end
	end
	return nil
end

-- Can the part in `slot` come off? Not while another part needs its slot or
-- while its pouch grid holds anything.
function GearMods.canRemove(shell: ItemInstance, slot: string): (boolean, string?)
	local part = GearMods.partAt(shell, slot)
	if part == nil then
		return false, "nothing fitted there"
	end
	for _, f in GearMods.fitted(shell) do
		if f.slot ~= slot and table.find(f.def.requires or {}, slot) ~= nil then
			return false, `take off the {shortName(f.part.defId)} first`
		end
	end
	local contents = part.contents
	if contents ~= nil and next(contents.entries) ~= nil then
		return false, "empty the pouch first"
	end
	return true, nil
end

-- Fits `part` in `slot` (in place). No rule checks: call canInstall first.
-- A pouch gets its empty grid; a two-state part starts off (NVG up).
function GearMods.install(shell: ItemInstance, slot: string, part: ItemInstance)
	local def = byId[part.defId]
	assert(def ~= nil, `not a gear part: {part.defId}`)
	local grid = def.grid
	if grid ~= nil and part.contents == nil then
		part.contents = Grid.new(grid.width, grid.height)
	elseif grid == nil then
		part.contents = nil
	end
	part.active = nil
	local mods: { [string]: ItemInstance } = if shell.mods then shell.mods else {}
	mods[slot] = part
	shell.mods = mods
end

-- Takes the part out of `slot` (in place) and returns it as a loose item
-- (no grid, state reset). No rule checks: call canRemove first.
function GearMods.remove(shell: ItemInstance, slot: string): ItemInstance?
	local mods = shell.mods
	local part = if mods then mods[slot] else nil
	if mods == nil or part == nil then
		return nil
	end
	mods[slot] = nil
	if next(mods) == nil then
		shell.mods = nil
	end
	part.contents = nil
	part.active = nil
	return part
end

-- Sets a two-state part (NVG down, light or strobe on). (false, reason) for
-- an empty slot or a part with one state.
function GearMods.setActive(shell: ItemInstance, slot: string, on: boolean): (boolean, string?)
	local part = GearMods.partAt(shell, slot)
	local def = if part then byId[part.defId] else nil
	if part == nil or def == nil then
		return false, "nothing fitted there"
	end
	if not def.toggle then
		return false, "that part has no switch"
	end
	part.active = if on then true else nil
	return true, nil
end

-- Load-time check (never trust a saved profile): takes out parts under slots
-- the shell no longer has, unknown parts, parts in a slot they don't list
-- and parts whose required slot is empty. Returns them as loose items.
function GearMods.sanitize(shell: ItemInstance): { ItemInstance }
	local evicted: { ItemInstance } = {}
	local mods = shell.mods
	local shellDef = Items.get(shell.defId)
	if mods == nil or shellDef == nil or shellDef.category == "Weapon" then
		return evicted
	end
	local slots = GearMods.slotsOf(shell)
	local keys: { string } = {}
	for key in mods do
		table.insert(keys, key)
	end
	table.sort(keys)
	local function evict(key: string)
		local part = mods[key]
		mods[key] = nil
		if type(part) == "table" and type(part.defId) == "string" then
			part.active = nil
			-- A grid with items keeps them: the caller stashes the pouch as is.
			if part.contents ~= nil and next(part.contents.entries) == nil then
				part.contents = nil
			end
			table.insert(evicted, part)
		end
	end
	for _, key in keys do
		local part = mods[key]
		local def = if type(part) == "table" then byId[part.defId] else nil
		if table.find(slots, key) == nil or def == nil or table.find(def.slots, key) == nil then
			evict(key)
		end
	end
	-- Requirements after the first pass (an NVG whose shroud was evicted).
	for _, key in keys do
		local part = mods[key]
		local def = if part ~= nil then byId[part.defId] else nil
		if def ~= nil then
			for _, needed in def.requires or {} do
				if mods[needed] == nil then
					evict(key)
					break
				end
			end
		end
	end
	if next(mods) == nil then
		shell.mods = nil
	end
	return evicted
end

-- Weight of the shell with its parts and everything in its pouches (kg).
function GearMods.weight(shell: ItemInstance): number
	return Weight.ofItem(shell)
end

-- True when the item has fitted pouches with grids: it then counts as a
-- container (stash, its slot or a world container only, like a rig).
function GearMods.holdsGrids(item: ItemInstance): boolean
	local mods = item.mods
	if mods == nil or not GearMods.isShell(item.defId) then
		return false
	end
	for _, part in mods do
		if part.contents ~= nil then
			return true
		end
	end
	return false
end

-- Helmets -------------------------------------------------------------------

export type HelmetStats = {
	weight: number, -- kg, shell + parts
	frontLoad: number, -- kg·studs, + = nose-heavy, - = tail-heavy
	ergonomics: number, -- points (<= 0) lost to neck strain from an unbalanced helmet
	nvg: string?, -- fitted NVG part id
	nvgDown: boolean, -- NVG flipped down: the client may switch to night vision
	lightsOn: number, -- helmet lights switched on
	strobeOn: boolean,
	earPro: string?, -- fitted ear pro part id
	hearing: number?, -- ear pro hearing multiplier (same scale as a headset)
}

-- Derived stats of a helmet and its fitted parts.
function GearMods.helmetStats(helmet: ItemInstance): HelmetStats
	local front = 0
	local stats: HelmetStats = {
		weight = Weight.ofItem(helmet),
		frontLoad = 0,
		ergonomics = 0,
		nvgDown = false,
		lightsOn = 0,
		strobeOn = false,
	}
	for _, f in GearMods.fitted(helmet) do
		front += f.def.frontLoad or 0
		local on = f.part.active == true
		if f.def.kind == "nvg" then
			stats.nvg = f.part.defId
			stats.nvgDown = on
		elseif f.def.kind == "light" and on then
			stats.lightsOn += 1
		elseif f.def.kind == "strobe" then
			stats.strobeOn = on
		elseif f.def.kind == "earpro" then
			stats.earPro = f.part.defId
			stats.hearing = f.def.hearing
		end
	end
	stats.frontLoad = front
	local penalty = if front > 0 then front * GearMods.FRONT_PENALTY else -front * GearMods.REAR_PENALTY
	stats.ergonomics = -math.floor(penalty + 0.5)
	return stats
end

-- The ear pro part id fitted on a helmet, if any.
function GearMods.earProOf(helmet: ItemInstance?): string?
	if helmet == nil then
		return nil
	end
	for _, f in GearMods.fitted(helmet) do
		if f.def.kind == "earpro" then
			return f.part.defId
		end
	end
	return nil
end

-- The item def id whose `hearing` the wearer gets: the headset, else the
-- worn helmet's ear pro, else nil (bare ears).
function GearMods.hearingDefId(loadout: { [string]: any }): string?
	local headset: ItemInstance? = loadout.headset
	if headset ~= nil then
		return headset.defId
	end
	return GearMods.earProOf(loadout.helmet)
end

-- Pouch grids -------------------------------------------------------------------

function GearMods.gridId(equipSlot: string, slot: string): string
	return `{GearMods.GRID_PREFIX}{equipSlot}/{slot}`
end

-- "gear:rig/LeftChest" -> ("rig", "LeftChest"); nil when malformed.
function GearMods.parseGridId(id: string): (string?, string?)
	local equipSlot, slot = string.match(id, "^gear:(%a+)/(%a+)$")
	if equipSlot == nil or slot == nil or table.find(GearMods.EQUIP_SLOTS, equipSlot) == nil then
		return nil, nil
	end
	return equipSlot, slot
end

export type PouchGrid = {
	id: string,
	equipSlot: string,
	slot: string,
	part: ItemInstance,
	grid: GridState,
}

-- Every fitted pouch grid on worn gear, in EQUIP_SLOTS then slot order.
function GearMods.pouchGrids(loadout: { [string]: any }): { PouchGrid }
	local out: { PouchGrid } = {}
	for _, equipSlot in GearMods.EQUIP_SLOTS do
		local shell: ItemInstance? = loadout[equipSlot]
		if shell ~= nil then
			for _, f in GearMods.fitted(shell) do
				local contents = f.part.contents
				if contents ~= nil then
					table.insert(out, {
						id = GearMods.gridId(equipSlot, f.slot),
						equipSlot = equipSlot,
						slot = f.slot,
						part = f.part,
						grid = contents,
					})
				end
			end
		end
	end
	return out
end

-- The worn pouch grid for "gear:<equipSlot>/<slot>", or nil.
function GearMods.pouchGrid(loadout: { [string]: any }, id: string): GridState?
	local equipSlot, slot = GearMods.parseGridId(id)
	if equipSlot == nil or slot == nil then
		return nil
	end
	local shell: ItemInstance? = loadout[equipSlot]
	local part = if shell ~= nil and GearMods.hasSlot(shell, slot) then GearMods.partAt(shell, slot) else nil
	return if part then part.contents else nil
end

-- How many quick-use keys the worn gear gives (QUICK_BASE + pouches, capped).
function GearMods.quickSlotCount(loadout: { [string]: any }): number
	local n = GearMods.QUICK_BASE
	for _, equipSlot in GearMods.EQUIP_SLOTS do
		local shell: ItemInstance? = loadout[equipSlot]
		if shell ~= nil then
			for _, f in GearMods.fitted(shell) do
				n += f.def.quickSlots or 0
			end
		end
	end
	return math.min(n, #GearMods.QUICK_KEYS)
end

-- Is quick key `key` usable with this worn gear?
function GearMods.quickKeyOpen(loadout: { [string]: any }, key: string): boolean
	local index = table.find(GearMods.QUICK_KEYS, key)
	return index ~= nil and index <= GearMods.quickSlotCount(loadout)
end

-- Looks -------------------------------------------------------------------------

-- One fitted part as GearLook draws it: on the shell worn in `on`, at the
-- Attachment named `slot`; `active` = NVG down / light on.
export type PartLook = { on: string, slot: string, id: string, active: boolean? }

function GearMods.lookParts(loadout: { [string]: any }): { PartLook }
	local out: { PartLook } = {}
	for _, equipSlot in GearMods.EQUIP_SLOTS do
		local shell: ItemInstance? = loadout[equipSlot]
		if shell ~= nil then
			for _, f in GearMods.fitted(shell) do
				table.insert(out, {
					on = equipSlot,
					slot = f.slot,
					id = f.part.defId,
					active = if f.part.active == true then true else nil,
				})
			end
		end
	end
	return out
end

-- A string that changes whenever the fitted looks change (redraw key).
function GearMods.lookKey(parts: { PartLook }): string
	local bits: { string } = {}
	for _, p in parts do
		table.insert(bits, `{p.on}.{p.slot}={p.id}{if p.active then "*" else ""}`)
	end
	return table.concat(bits, ",")
end

-- Building ------------------------------------------------------------------------

export type MakeItem = (defId: string) -> ItemInstance

-- Fits parts by slot (in place), for AI loadouts, previews and tests. Slots
-- are fitted in the shell's slot order so requirements come first. Returns
-- (false, "slot: reason") at the first part that can't go in.
function GearMods.fit(
	shell: ItemInstance,
	parts: { [string]: string },
	makeItem: MakeItem
): (boolean, string?)
	for _, slot in GearMods.slotsOf(shell) do
		local partId = parts[slot]
		if partId ~= nil then
			local ok, reason = GearMods.canInstall(shell, slot, partId, nil)
			if not ok then
				return false, `{slot}: {reason}`
			end
			GearMods.install(shell, slot, makeItem(partId))
		end
	end
	for slot in parts do
		if not GearMods.hasSlot(shell, slot) then
			return false, `{slot}: no such slot`
		end
	end
	return true, nil
end

return table.freeze(GearMods)
