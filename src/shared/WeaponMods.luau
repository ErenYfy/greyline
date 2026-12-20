--!strict
-- Weapon part trees and the handling they produce. Pure module. Part data is
-- in WeaponParts.luau, item data (size, weight, price) in Items.luau.
--
-- A weapon's `mods` maps root slot names to installed parts; each part may
-- carry its own `mods` for the child slots it adds. A slot path is the slot
-- names from the weapon down, joined with "/": "handguard/rail_top/optic".
--
-- A part goes in a slot when its `slot` type is one of the slot's `types`, it
-- carries one of the slot's `tags` (if any), its `fits` names the parent part,
-- the weapon or either's platform (if set), and nothing installed conflicts
-- with it. Required slots must be filled for the weapon to fire (isComplete).
--
-- Handling: fractions add up before they are applied (two parts with recoil =
-- -0.1 give 20% less recoil). Loudness multiplies. Ergonomics points add and
-- clamp to 0-100. The main optic sets magnification, reticle and ADS FOV.
-- The inserted magazine adds its `magErgonomics`; a weapon's own `loudness`
-- (integral suppressor) is the base the parts multiply.

local Items = require("./Items")
local Types = require("./Types")
local WeaponParts = require("./WeaponParts")
local Weapons = require("./Weapons")

type ModDef = Types.ModDef
type SlotDef = Types.SlotDef
type Handling = Types.Handling
type ItemInstance = Types.ItemInstance

-- One installed part, as walk() lists it.
export type Entry = {
	path: string,
	segments: { string },
	depth: number, -- 1 = on the weapon itself
	part: ItemInstance,
	slot: SlotDef,
	parentId: string, -- def id of the weapon or part it sits on
}

-- One slot of the tree, filled or not, as slotTree() lists it.
export type SlotEntry = {
	path: string,
	depth: number,
	slot: SlotDef,
	part: ItemInstance?,
	parentId: string,
}

local byId: { [string]: ModDef } = {}
for _, def in WeaponParts do
	assert(byId[def.id] == nil, `duplicate mod {def.id}`)
	byId[def.id] = def
end

local WeaponMods = {}

local function shortName(id: string): string
	local item = Items.get(id)
	return if item then item.shortName else id
end

WeaponMods.MAX_DEPTH = 8
-- Floor on the combined fraction for recoil, ADS time and spread (parts never take more than 70% off).
local MIN_FACTOR = 0.3
-- Loudness at or below this counts as suppressed.
local SUPPRESSED_AT = 0.6

function WeaponMods.get(id: string): ModDef?
	return byId[id]
end

function WeaponMods.all(): { ModDef }
	return table.clone(WeaponParts)
end

-- Paths ----------------------------------------------------------------------

-- "a/b/c" -> { "a", "b", "c" }; nil when empty, too deep or a segment is not [A-Za-z0-9_]+.
function WeaponMods.splitPath(path: string): { string }?
	local segments: { string } = {}
	for segment in string.gmatch(path .. "/", "([^/]*)/") do
		if string.match(segment, "^[%w_]+$") == nil then
			return nil
		end
		table.insert(segments, segment)
	end
	if #segments == 0 or #segments > WeaponMods.MAX_DEPTH then
		return nil
	end
	return segments
end

function WeaponMods.joinPath(segments: { string }): string
	return table.concat(segments, "/")
end

local function segmentsOf(path: { string } | string): { string }?
	if type(path) == "string" then
		return WeaponMods.splitPath(path)
	end
	if #path == 0 or #path > WeaponMods.MAX_DEPTH then
		return nil
	end
	return path
end

-- Slots ------------------------------------------------------------------------

local NO_SLOTS: { SlotDef } = table.freeze({} :: { SlotDef })

-- Slots a weapon or part offers (by def id or instance).
function WeaponMods.slotsOf(of: string | ItemInstance): { SlotDef }
	local id = if type(of) == "string" then of else of.defId
	local stats = Weapons.get(id)
	if stats ~= nil then
		return stats.slots
	end
	local def = byId[id]
	return if def ~= nil and def.slots ~= nil then def.slots else NO_SLOTS
end

local function findSlot(slots: { SlotDef }, name: string): SlotDef?
	for _, s in slots do
		if s.name == name then
			return s
		end
	end
	return nil
end

-- Platform of a weapon or part id, if any.
function WeaponMods.platformOf(id: string): string?
	local stats = Weapons.get(id)
	if stats ~= nil then
		return stats.platform
	end
	local def = byId[id]
	return if def then def.platform else nil
end

-- True when the slot takes this part's type and (if it lists tags) one of its tags.
function WeaponMods.slotAccepts(slot: SlotDef, def: ModDef): boolean
	if table.find(slot.types, def.slot) == nil then
		return false
	end
	local wanted = slot.tags
	if wanted == nil then
		return true
	end
	for _, tag in def.tags or {} do
		if table.find(wanted, tag) ~= nil then
			return true
		end
	end
	return false
end

-- True when `fits` (if set) names the parent, the weapon or either's platform.
function WeaponMods.fitsOn(def: ModDef, parentId: string, weaponId: string): boolean
	local fits = def.fits
	if fits == nil then
		return true
	end
	for _, id in { parentId, weaponId } do
		if table.find(fits, id) ~= nil then
			return true
		end
		local platform = WeaponMods.platformOf(id)
		if platform ~= nil and table.find(fits, platform) ~= nil then
			return true
		end
	end
	return false
end

-- Whether a part could sit anywhere on this weapon (some slot type and fits match).
-- A loose check for UI and tests; canAttach is the real rule.
function WeaponMods.fits(weaponId: string, modId: string): boolean
	local def = byId[modId]
	if def == nil or Weapons.get(weaponId) == nil then
		return false
	end
	return WeaponMods.fitsOn(def, weaponId, weaponId)
end

local function blocks(a: ModDef, b: ModDef): boolean
	local list = a.conflicts
	if list == nil then
		return false
	end
	if table.find(list, b.id) ~= nil then
		return true
	end
	for _, tag in b.tags or {} do
		if table.find(list, tag) ~= nil then
			return true
		end
	end
	return false
end

-- True when the two parts can't be installed together (either way round).
function WeaponMods.conflicts(a: ModDef, b: ModDef): boolean
	return blocks(a, b) or blocks(b, a)
end

-- Tree walking ------------------------------------------------------------------

local function walkInto(node: ItemInstance, prefix: { string }, out: { Entry }?, slotsOut: { SlotEntry }?)
	if #prefix >= WeaponMods.MAX_DEPTH then
		return
	end
	local mods = node.mods
	for _, slot in WeaponMods.slotsOf(node) do
		local segments = table.clone(prefix)
		table.insert(segments, slot.name)
		local path = table.concat(segments, "/")
		local part = if mods then mods[slot.name] else nil
		if slotsOut ~= nil then
			table.insert(slotsOut, {
				path = path,
				depth = #segments,
				slot = slot,
				part = part,
				parentId = node.defId,
			})
		end
		if part ~= nil then
			if out ~= nil then
				table.insert(out, {
					path = path,
					segments = segments,
					depth = #segments,
					part = part,
					slot = slot,
					parentId = node.defId,
				})
			end
			walkInto(part, segments, out, slotsOut)
		end
	end
end

-- Every installed part, depth first in slot order. Parts under slot names the
-- weapon or part doesn't declare are skipped.
function WeaponMods.walk(weapon: ItemInstance): { Entry }
	local out: { Entry } = {}
	walkInto(weapon, {}, out, nil)
	return out
end

-- Every slot of the tree, filled or empty, depth first (for the mod panel).
function WeaponMods.slotTree(weapon: ItemInstance): { SlotEntry }
	local out: { SlotEntry } = {}
	walkInto(weapon, {}, nil, out)
	return out
end

-- Empty slots anywhere in the tree.
function WeaponMods.openSlots(weapon: ItemInstance): { SlotEntry }
	local out: { SlotEntry } = {}
	for _, s in WeaponMods.slotTree(weapon) do
		if s.part == nil then
			table.insert(out, s)
		end
	end
	return out
end

-- The part installed at a path, if any.
function WeaponMods.partAt(weapon: ItemInstance, path: { string } | string): ItemInstance?
	local segments = segmentsOf(path)
	if segments == nil then
		return nil
	end
	local node: ItemInstance? = weapon
	for _, segment in segments do
		local mods = if node then node.mods else nil
		node = if mods then mods[segment] else nil
	end
	return node
end

-- The node a path's last slot hangs on, and that slot's definition.
local function resolve(weapon: ItemInstance, segments: { string }): (ItemInstance?, SlotDef?, string?)
	local node = weapon
	for i = 1, #segments - 1 do
		if findSlot(WeaponMods.slotsOf(node), segments[i]) == nil then
			return nil, nil, "no such slot"
		end
		local mods = node.mods
		local child = if mods then mods[segments[i]] else nil
		if child == nil then
			return nil, nil, `nothing in {segments[i]}`
		end
		node = child
	end
	local slot = findSlot(WeaponMods.slotsOf(node), segments[#segments])
	if slot == nil then
		return nil, nil, "no such slot"
	end
	return node, slot, nil
end

-- Item def ids of every installed part, sorted.
function WeaponMods.modIdsOf(weapon: ItemInstance): { string }
	local out: { string } = {}
	for _, e in WeaponMods.walk(weapon) do
		table.insert(out, e.part.defId)
	end
	table.sort(out)
	return out
end

-- path -> part def id for every installed part (the client payload).
function WeaponMods.flatten(weapon: ItemInstance): { [string]: string }
	local out: { [string]: string } = {}
	for _, e in WeaponMods.walk(weapon) do
		out[e.path] = e.part.defId
	end
	return out
end

local function byDepth(paths: { string }): { string }
	local depth: { [string]: number } = {}
	for _, p in paths do
		local _, n = string.gsub(p, "/", "")
		depth[p] = n
	end
	table.sort(paths, function(a: string, b: string): boolean
		if depth[a] ~= depth[b] then
			return depth[a] < depth[b]
		end
		return a < b
	end)
	return paths
end

local function sortedPaths(flat: { [string]: string }): { string }
	local paths: { string } = {}
	for p in flat do
		table.insert(paths, p)
	end
	return byDepth(paths)
end

-- Pure edits -----------------------------------------------------------------

local function setAt(node: ItemInstance, segments: { string }, i: number, part: ItemInstance?): ItemInstance
	local copy = table.clone(node)
	local mods: { [string]: ItemInstance } = if node.mods then table.clone(node.mods) else {}
	local key = segments[i]
	if i == #segments then
		mods[key] = part
	else
		local child = mods[key]
		assert(child ~= nil, `nothing mounted at {key}`)
		mods[key] = setAt(child, segments, i + 1, part)
	end
	copy.mods = if next(mods) ~= nil then mods else nil
	return copy
end

-- A copy of the weapon with `part` (and the subtree it carries) at `path`.
-- No rule checks: call canAttachItem first. Untouched branches are shared.
function WeaponMods.attach(weapon: ItemInstance, path: { string } | string, part: ItemInstance): ItemInstance
	local segments = segmentsOf(path)
	assert(segments ~= nil, "bad path")
	return setAt(weapon, segments, 1, part)
end

-- A copy of the weapon without the part at `path`, and that part (still
-- carrying its own subtree). Returns the weapon unchanged and nil when empty.
function WeaponMods.detach(weapon: ItemInstance, path: { string } | string): (ItemInstance, ItemInstance?)
	local segments = segmentsOf(path)
	if segments == nil then
		return weapon, nil
	end
	local part = WeaponMods.partAt(weapon, segments)
	if part == nil then
		return weapon, nil
	end
	return setAt(weapon, segments, 1, nil), part
end

-- Rules ------------------------------------------------------------------------

-- Checks one part (by def) for a slot on `parentId`, against the installed parts.
-- `skip` = parts to ignore in the conflict check (the part's own subtree).
local function checkPart(
	weaponId: string,
	installed: { Entry },
	slot: SlotDef,
	parentId: string,
	def: ModDef,
	skip: { [ItemInstance]: boolean }?
): (boolean, string?)
	if not WeaponMods.slotAccepts(slot, def) then
		return false, `doesn't go in the {slot.name} slot`
	end
	if not WeaponMods.fitsOn(def, parentId, weaponId) then
		return false, "doesn't fit this weapon"
	end
	for _, e in installed do
		if skip == nil or not skip[e.part] then
			local other = byId[e.part.defId]
			if other ~= nil and WeaponMods.conflicts(def, other) then
				return false, `conflicts with {shortName(other.id)}`
			end
		end
	end
	return true, nil
end

-- Can part `modId` go in the empty slot at `path`? (false, reason) when the
-- weapon or part is unknown, the path doesn't lead to a slot, the slot is
-- taken, or type / tags / fits / conflicts rule it out.
function WeaponMods.canAttach(
	weapon: ItemInstance,
	path: { string } | string,
	modId: string
): (boolean, string?)
	if Weapons.get(weapon.defId) == nil then
		return false, "not a weapon"
	end
	local def = byId[modId]
	if def == nil then
		return false, "not a weapon part"
	end
	local segments = segmentsOf(path)
	if segments == nil then
		return false, "no such slot"
	end
	local parent, slot, reason = resolve(weapon, segments)
	if parent == nil or slot == nil then
		return false, reason
	end
	local mods = parent.mods
	if mods ~= nil and mods[slot.name] ~= nil then
		return false, `{slot.name} slot is taken`
	end
	return checkPart(weapon.defId, WeaponMods.walk(weapon), slot, parent.defId, def, nil)
end

-- canAttach for a part instance that may carry its own subtree: every part
-- in that subtree must still fit (and not conflict) in its new place.
function WeaponMods.canAttachItem(
	weapon: ItemInstance,
	path: { string } | string,
	part: ItemInstance
): (boolean, string?)
	local ok, reason = WeaponMods.canAttach(weapon, path, part.defId)
	if not ok or part.mods == nil then
		return ok, reason
	end
	local after = WeaponMods.attach(weapon, path, part)
	local own: { [ItemInstance]: boolean } = { [part] = true }
	local prefix = table.concat(segmentsOf(path) :: { string }, "/") .. "/"
	local everything = WeaponMods.walk(after)
	for _, e in everything do
		if string.sub(e.path, 1, #prefix) == prefix then
			own[e.part] = true
		end
	end
	local others: { Entry } = {}
	for _, e in everything do
		if not own[e.part] then
			table.insert(others, e)
		end
	end
	for _, e in everything do
		if own[e.part] and e.part ~= part then
			local def = byId[e.part.defId]
			if def == nil then
				return false, "unknown part"
			end
			local fine, why = checkPart(weapon.defId, others, e.slot, e.parentId, def, nil)
			if not fine then
				return false, `{shortName(def.id)}: {why}`
			end
		end
	end
	return true, nil
end

-- First empty slot path where the part (with its subtree) can go, if any.
function WeaponMods.findSlotFor(weapon: ItemInstance, part: ItemInstance): string?
	for _, s in WeaponMods.openSlots(weapon) do
		if WeaponMods.canAttachItem(weapon, s.path, part) then
			return s.path
		end
	end
	return nil
end

-- (true) when every required slot in the tree is filled, else (false, path of the first empty one).
function WeaponMods.isComplete(weapon: ItemInstance): (boolean, string?)
	for _, s in WeaponMods.slotTree(weapon) do
		if s.slot.required and s.part == nil then
			return false, s.path
		end
	end
	return true, nil
end

-- Handling ---------------------------------------------------------------------

-- Handling of a weapon over its whole part tree. Unknown parts are ignored.
function WeaponMods.aggregate(weapon: ItemInstance): Handling
	local weaponId = weapon.defId
	local stats = Weapons.get(weaponId)
	assert(stats ~= nil, `unknown weapon {weaponId}`)
	local weaponDef = Items.get(weaponId)
	local recoil, ergonomics, adsTime, velocity, spread = 0, 0, 0, 0, 0
	-- Integral suppressors set the base; parts multiply on top.
	local loudness = stats.loudness or 1
	local weight = if weaponDef then weaponDef.weight else 0
	-- An inserted magazine changes handling (big drums are clumsy).
	local magDef = if weapon.mag ~= nil then Items.get(weapon.mag.defId) else nil
	if magDef ~= nil then
		ergonomics += magDef.magErgonomics or 0
	end
	local light, laser, ir = false, false, false
	local mainOptic: ModDef? = nil
	local backupOptic: ModDef? = nil
	local magnifier: ModDef? = nil
	for _, s in WeaponMods.slotTree(weapon) do
		local part = s.part
		if part == nil then
			local penalty = s.slot.whenEmpty
			if penalty ~= nil then
				recoil += penalty.recoil or 0
				ergonomics += penalty.ergonomics or 0
				adsTime += penalty.adsTime or 0
			end
			continue
		end
		local item = Items.get(part.defId)
		if item ~= nil then
			weight += item.weight
		end
		local def = byId[part.defId]
		if def == nil then
			continue
		end
		recoil += def.recoil or 0
		ergonomics += def.ergonomics or 0
		adsTime += def.adsTime or 0
		velocity += def.velocity or 0
		spread += def.spread or 0
		loudness *= def.loudness or 1
		if def.slot == "optic" then
			if s.slot.secondary then
				backupOptic = backupOptic or def
			else
				mainOptic = mainOptic or def
			end
		elseif def.slot == "magnifier" then
			magnifier = magnifier or def
		end
		light = light or def.light == true
		laser = laser or def.laser == true
		ir = ir or def.ir == true
	end
	local optic = mainOptic or backupOptic
	-- A flip magnifier behind a 1x sight sets the zoom; the sight keeps its reticle.
	local zoom: ModDef? = optic
	if optic ~= nil and (optic.magnification or 1) <= 1 and magnifier ~= nil then
		zoom = magnifier
	end
	local recoilFactor = math.max(MIN_FACTOR, 1 + recoil)
	local ergo = math.clamp(stats.ergonomics + ergonomics, 0, 100)
	local ads = stats.adsTime * math.max(MIN_FACTOR, 1 + adsTime) * (1 - (ergo - 50) / 200)
	local handling: Handling = {
		recoilVertical = stats.recoil * recoilFactor,
		recoilHorizontal = stats.recoilHorizontal * recoilFactor,
		ergonomics = ergo,
		adsTime = ads,
		loudness = loudness,
		weight = weight,
		velocity = math.max(0.5, 1 + velocity),
		spread = math.max(MIN_FACTOR, 1 + spread),
		adsFov = if zoom then zoom.adsFov or stats.adsFov else stats.adsFov,
		magnification = if zoom then zoom.magnification or 1 else 1,
		reticle = if optic then optic.reticle else nil,
		suppressed = loudness <= SUPPRESSED_AT,
		light = light,
		laser = laser,
		ir = ir,
	}
	return handling
end

-- The main ADS optic (first optic outside a backup slot, else the first backup).
function WeaponMods.mainOptic(weapon: ItemInstance): (ModDef?, string?)
	local backup: Entry? = nil
	for _, e in WeaponMods.walk(weapon) do
		local def = byId[e.part.defId]
		if def ~= nil and def.slot == "optic" then
			if not e.slot.secondary then
				return def, e.path
			end
			backup = backup or e
		end
	end
	if backup ~= nil then
		return byId[backup.part.defId], backup.path
	end
	return nil, nil
end

-- Building trees ---------------------------------------------------------------

export type MakeItem = (defId: string) -> ItemInstance

-- The factory build of a weapon: path -> part id.
function WeaponMods.defaultsOf(weaponId: string): { [string]: string }
	local stats = Weapons.get(weaponId)
	return if stats then stats.defaultParts else {}
end

-- Mounts the weapon's factory parts into empty slots (in place). Paths whose
-- parent is missing or that are already filled are skipped.
function WeaponMods.installDefaults(weapon: ItemInstance, makeItem: MakeItem)
	local defaults = WeaponMods.defaultsOf(weapon.defId)
	for _, path in sortedPaths(defaults) do
		if WeaponMods.partAt(weapon, path) == nil and WeaponMods.canAttach(weapon, path, defaults[path]) then
			weapon.mods = WeaponMods.attach(weapon, path, makeItem(defaults[path])).mods
		end
	end
end

-- Mounts parts by path (in place), shallow paths first; a filled path is
-- replaced (the old part and its subtree are dropped). Stops at the first part
-- that can't go in and returns (false, "path: reason").
function WeaponMods.install(
	weapon: ItemInstance,
	flat: { [string]: string },
	makeItem: MakeItem
): (boolean, string?)
	for _, path in sortedPaths(flat) do
		if WeaponMods.partAt(weapon, path) ~= nil then
			weapon.mods = (WeaponMods.detach(weapon, path)).mods
		end
		local ok, reason = WeaponMods.canAttach(weapon, path, flat[path])
		if not ok then
			return false, `{path}: {reason}`
		end
		weapon.mods = WeaponMods.attach(weapon, path, makeItem(flat[path])).mods
	end
	return true, nil
end

-- A fresh weapon instance (factory parts + `extra` by path) for tests, AI and
-- previews. Errors when an extra part can't go in. Uids are placeholders.
function WeaponMods.build(weaponId: string, extra: { [string]: string }?, bare: boolean?): ItemInstance
	assert(Weapons.get(weaponId) ~= nil, `unknown weapon {weaponId}`)
	local n = 0
	local function make(defId: string): ItemInstance
		n += 1
		return { uid = `part-{n}`, defId = defId, stack = 1, foundInRaid = false }
	end
	local weapon: ItemInstance =
		{ uid = `build-{weaponId}`, defId = weaponId, stack = 1, foundInRaid = false }
	if not bare then
		WeaponMods.installDefaults(weapon, make)
	end
	if extra ~= nil then
		local ok, reason = WeaponMods.install(weapon, extra, make)
		if not ok then
			error(`{weaponId}: {reason}`)
		end
	end
	return weapon
end

-- Rebuilds a tree from a flattened payload without rule checks (client side:
-- the server already validated it). Parts whose parent path is missing are dropped.
function WeaponMods.fromFlat(weaponId: string, flat: { [string]: string }?): ItemInstance
	local weapon: ItemInstance = { uid = `flat-{weaponId}`, defId = weaponId, stack = 1, foundInRaid = false }
	if flat == nil then
		return weapon
	end
	for _, path in sortedPaths(flat) do
		local segments = WeaponMods.splitPath(path)
		if segments ~= nil then
			local parentOk = #segments == 1
				or WeaponMods.partAt(weapon, table.move(segments, 1, #segments - 1, 1, {})) ~= nil
			if parentOk then
				local part: ItemInstance =
					{ uid = `flat-{path}`, defId = flat[path], stack = 1, foundInRaid = false }
				weapon.mods = WeaponMods.attach(weapon, segments, part).mods
			end
		end
	end
	return weapon
end

-- Converts a weapon saved under the old flat model (one mod per fixed slot)
-- in place: factory parts first, then each old mod into the first slot that
-- takes it (replacing a factory part if that is the only place). Returns the
-- mods that found no place, for the caller to stash.
function WeaponMods.upgradeLegacy(weapon: ItemInstance, makeItem: MakeItem): { ItemInstance }
	local old = weapon.mods
	weapon.mods = nil
	WeaponMods.installDefaults(weapon, makeItem)
	local leftovers: { ItemInstance } = {}
	if old == nil then
		return leftovers
	end
	local keys: { string } = {}
	for key in old do
		table.insert(keys, key)
	end
	table.sort(keys)
	local defaults = WeaponMods.defaultsOf(weapon.defId)
	for _, key in keys do
		local part = old[key]
		part.mods = nil
		local path = WeaponMods.findSlotFor(weapon, part)
		if path == nil then
			-- Swap out a factory part that has nothing on it.
			for _, e in WeaponMods.walk(weapon) do
				if defaults[e.path] == e.part.defId and e.part.mods == nil then
					local without = WeaponMods.detach(weapon, e.path)
					if WeaponMods.canAttachItem(without, e.path, part) then
						weapon.mods = without.mods
						path = e.path
						break
					end
				end
			end
		end
		if path ~= nil then
			weapon.mods = WeaponMods.attach(weapon, path, part).mods
		else
			table.insert(leftovers, part)
		end
	end
	return leftovers
end

return table.freeze(WeaponMods)
