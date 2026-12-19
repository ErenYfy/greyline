--!strict
-- Text helpers for describing items on the client (inspect panel, tile badges,
-- weapon checks). Counts are turned into rough words on purpose: the player
-- judges a magazine by feel, not by a number.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)

type ItemInstance = Types.ItemInstance

-- One row of a weapon's handling table: the value with mods and the change
-- against the bare weapon. `good` is nil when nothing changed.
export type HandlingRow = {
	label: string,
	text: string,
	deltaText: string,
	good: boolean?,
}

local ItemInfo = {}

local APPROX_TEXT: { [string]: string } = {
	full = "Full",
	most = "Nearly full",
	half = "About half",
	few = "Low",
	empty = "Empty",
}

local CALIBER_TEXT: { [string]: string } = {
	["9x19"] = "9mm",
	["556"] = "5.56mm",
	["45acp"] = ".45 ACP",
	["308"] = ".308",
	["338"] = ".338",
	["12ga"] = "12 gauge",
}

local FIRE_MODE_TEXT: { [string]: string } = {
	semi = "Semi",
	auto = "Auto",
	bolt = "Bolt action",
	pump = "Pump action",
}

ItemInfo.MOD_SLOT_TEXT = table.freeze({
	optic = "Optic",
	muzzle = "Muzzle",
	grip = "Foregrip",
	stock = "Stock",
	handguard = "Handguard",
	tactical = "Tactical",
} :: { [string]: string })

local MED_TEXT: { [string]: string } = {
	bandage = "Stops a light bleed",
	tourniquet = "Stops a heavy bleed",
	splint = "Sets a fracture",
	painkiller = "Dulls pain for a while",
	medkit = "Restores health on damaged parts and closes light bleeds",
	surgery = "Restores a destroyed arm, leg or stomach (lower max health)",
}

function ItemInfo.approxText(approx: string?): string
	return if approx then APPROX_TEXT[approx] or approx else "Unknown"
end

-- Same buckets the server uses for CheckWeapon.
function ItemInfo.approxFromCount(count: number, capacity: number): string
	if count <= 0 or capacity <= 0 then
		return "empty"
	end
	local f = count / capacity
	return if f >= 0.95 then "full" elseif f >= 0.6 then "most" elseif f >= 0.35 then "half" else "few"
end

function ItemInfo.caliberText(caliber: string?): string
	return if caliber then CALIBER_TEXT[caliber] or caliber else "-"
end

function ItemInfo.displayName(defId: string?): string
	if defId == nil then
		return "None"
	end
	local def = Items.get(defId)
	return if def then def.name else defId
end

-- Armor, helmets and weapons: (left, max) or nil for anything else.
-- Weapon durability is 0-100 (nil = 100).
function ItemInfo.durability(item: ItemInstance): (number?, number?)
	local def = Items.get(item.defId)
	if def ~= nil and def.category == "Weapon" then
		return item.durability or 100, 100
	end
	local armor = if def then def.armor else nil
	if armor == nil then
		return nil, nil
	end
	return item.durability or armor.durability, armor.durability
end

-- Medical items: (left, max) or nil.
function ItemInfo.resource(item: ItemInstance): (number?, number?)
	local def = Items.get(item.defId)
	local med = if def then def.med else nil
	if med == nil then
		return nil, nil
	end
	return item.resource or med.resource, med.resource
end

local function magLine(mag: ItemInstance): string
	local def = Items.get(mag.defId)
	local capacity = if def then def.capacity or 0 else 0
	local rounds = mag.rounds
	local count = if rounds then #rounds else 0
	return `{if def then def.shortName else mag.defId}, {string.lower(
		ItemInfo.approxText(ItemInfo.approxFromCount(count, capacity))
	)}`
end

-- Installed mod item ids (slot -> mod defId) of a weapon instance.
function ItemInfo.modsOf(item: ItemInstance): { [string]: string }
	local out: { [string]: string } = {}
	local mods = item.mods
	if mods ~= nil then
		for slot, mod in mods do
			out[slot] = mod.defId
		end
	end
	return out
end

local function signed(n: number, decimals: number): string
	local text = string.format(`%.{decimals}f`, math.abs(n))
	return (if n < 0 then "-" else "+") .. text
end

-- Handling table for a weapon with the given mods, against the bare weapon.
function ItemInfo.handlingRows(weaponId: string, modIds: { string }): { HandlingRow }
	local base = WeaponMods.aggregate(weaponId, {})
	local now = WeaponMods.aggregate(weaponId, modIds)
	local rows: { HandlingRow } = {}
	-- (label, value now, value base, format, lower is better, show as percent change)
	local function row(
		label: string,
		a: number,
		b: number,
		fmt: string,
		lowerBetter: boolean,
		percent: boolean
	)
		local diff = a - b
		local same = math.abs(diff) < 1e-4
		local deltaText = ""
		if not same then
			if percent and math.abs(b) > 1e-6 then
				deltaText = `{signed(diff / b * 100, 0)}%`
			else
				deltaText = signed(diff, if fmt == "%d" then 0 else 2)
			end
		end
		local good: boolean? = nil
		if not same then
			good = if lowerBetter then diff < 0 else diff > 0
		end
		table.insert(rows, {
			label = label,
			text = string.format(fmt, if fmt == "%d" then math.floor(a + 0.5) else a),
			deltaText = deltaText,
			good = good,
		})
	end
	row("Recoil", now.recoilVertical, base.recoilVertical, "%.2f°", true, true)
	row("Ergonomics", now.ergonomics, base.ergonomics, "%d", false, false)
	row("ADS time", now.adsTime, base.adsTime, "%.2f s", true, true)
	row("Weight", now.weight, base.weight, "%.2f kg", true, false)
	row("Loudness", now.loudness * 100, base.loudness * 100, "%d", true, false)
	row("Velocity", now.velocity * 100, base.velocity * 100, "%d", false, false)
	return rows
end

-- Short lines describing what a mod changes.
function ItemInfo.modEffectLines(def: Types.ModDef): { string }
	local lines: { string } = {}
	local function pct(label: string, f: number?)
		if f ~= nil and f ~= 0 then
			table.insert(lines, `{label} {signed(f * 100, 0)}%`)
		end
	end
	pct("Recoil", def.recoil)
	if def.ergonomics ~= nil and def.ergonomics ~= 0 then
		table.insert(lines, `Ergonomics {signed(def.ergonomics, 0)}`)
	end
	pct("ADS time", def.adsTime)
	pct("Muzzle velocity", def.velocity)
	if def.loudness ~= nil and def.loudness ~= 1 then
		table.insert(lines, `Loudness {math.floor(def.loudness * 100 + 0.5)}%`)
	end
	if def.flashHider then
		table.insert(lines, "Hides muzzle flash")
	end
	if def.magnification ~= nil then
		local reticle = if def.reticle then ` · {def.reticle} reticle` else ""
		table.insert(lines, `Magnification {def.magnification}x{reticle}`)
	end
	if def.light then
		table.insert(lines, "Flashlight (Alt+T)")
	end
	if def.laser then
		table.insert(lines, "Visible laser (Alt+T)")
	end
	return lines
end

-- Lines for the inspect panel. The first line is the full name.
function ItemInfo.inspectLines(item: ItemInstance): { string }
	local def = Items.get(item.defId)
	if def == nil then
		return { item.defId }
	end
	local lines = { def.name }
	table.insert(
		lines,
		`{def.category}  ·  {def.width}x{def.height}  ·  {string.format("%.2f", def.weight)} kg`
	)
	if def.caliber ~= nil then
		table.insert(lines, `Caliber: {ItemInfo.caliberText(def.caliber)}`)
	end
	if def.category == "Magazine" then
		local capacity = def.capacity or 0
		local rounds = item.rounds
		local count = if rounds then #rounds else 0
		table.insert(lines, `Capacity: {capacity} rounds`)
		table.insert(lines, `Loaded: {ItemInfo.approxText(ItemInfo.approxFromCount(count, capacity))}`)
		if rounds ~= nil and #rounds > 0 then
			local top = Items.get(rounds[#rounds])
			table.insert(lines, `Top round: {if top then top.shortName else rounds[#rounds]}`)
		end
	elseif def.category == "Weapon" then
		local mag = item.mag
		table.insert(lines, `Magazine: {if mag then magLine(mag) else "none"}`)
		table.insert(lines, `Chamber: {if item.chambered then "loaded" else "empty"}`)
		table.insert(lines, `Condition: {math.floor((item.durability or 100) + 0.5)} / 100`)
		local stats = Weapons.get(def.id)
		local modes = if stats then stats.fireModes else nil
		if modes ~= nil and #modes > 0 then
			local names: { string } = {}
			for _, m in modes do
				table.insert(names, FIRE_MODE_TEXT[m] or m)
			end
			table.insert(lines, `Fire modes: {table.concat(names, " / ")}`)
		end
		if item.malfunction ~= nil then
			table.insert(lines, `Malfunction: {item.malfunction}`)
		end
		local mods = ItemInfo.modsOf(item)
		local modIds: { string } = {}
		local modNames: { string } = {}
		for slot, modId in mods do
			table.insert(modIds, modId)
			table.insert(modNames, `{ItemInfo.MOD_SLOT_TEXT[slot] or slot}: {ItemInfo.displayName(modId)}`)
		end
		table.sort(modNames)
		if #modNames > 0 then
			table.insert(lines, `Mods: {table.concat(modNames, ", ")}`)
		end
		for _, r in ItemInfo.handlingRows(def.id, modIds) do
			local delta = if r.deltaText ~= "" then ` ({r.deltaText})` else ""
			table.insert(lines, `{r.label}: {r.text}{delta}`)
		end
	elseif def.category == "Mod" then
		local mod = WeaponMods.get(def.id)
		if mod ~= nil then
			table.insert(lines, `Slot: {ItemInfo.MOD_SLOT_TEXT[mod.slot] or mod.slot}`)
			for _, line in ItemInfo.modEffectLines(mod) do
				table.insert(lines, line)
			end
			local fits: { string } = {}
			for _, weaponId in mod.fits do
				local w = Items.get(weaponId)
				table.insert(fits, if w then w.shortName else weaponId)
			end
			table.insert(lines, `Fits: {table.concat(fits, ", ")}`)
		end
	end
	local armor = def.armor
	if armor ~= nil then
		local left, max = ItemInfo.durability(item)
		table.insert(lines, `Armor class {armor.class}`)
		table.insert(lines, `Durability: {math.floor((left or 0) + 0.5)} / {max or 0}`)
		local names: { [string]: string } = {
			["head.top"] = "top of head",
			["head.back"] = "back of head",
			["head.ears"] = "ears",
			["head.face"] = "face",
			["head.jaw"] = "jaw",
			["thorax.front"] = "chest front",
			["thorax.back"] = "chest back",
			["thorax.side"] = "chest sides",
			["stomach.front"] = "stomach front",
			["stomach.back"] = "lower back",
			["stomach.side"] = "stomach sides",
		}
		local zones = {}
		if armor.coverage ~= nil then
			for _, z in armor.coverage do
				table.insert(zones, names[z] or z)
			end
		else
			for _, z in armor.zones do
				table.insert(zones, string.lower(z))
			end
		end
		table.insert(lines, `Covers: {table.concat(zones, ", ")}`)
		if armor.ricochet then
			table.insert(lines, `Ricochet chance: up to {math.floor(armor.ricochet * 100)}%`)
		end
		if armor.speedPenalty then
			table.insert(lines, `Movement: -{math.floor(armor.speedPenalty * 100 + 0.5)}%`)
		end
	end
	local med = def.med
	if med ~= nil then
		local left, max = ItemInfo.resource(item)
		table.insert(lines, MED_TEXT[med.kind] or med.kind)
		if med.kind == "medkit" then
			table.insert(lines, `Supplies: {math.floor(left or 0)} / {max or 0} HP`)
		else
			table.insert(lines, `Uses left: {left or 0} / {max or 0}`)
		end
		if med.duration then
			table.insert(lines, `Lasts {med.duration} s`)
		end
	end
	if def.energy ~= nil then
		table.insert(lines, `Energy {if def.energy >= 0 then "+" else ""}{def.energy}`)
	end
	if def.hydration ~= nil then
		table.insert(lines, `Hydration {if def.hydration >= 0 then "+" else ""}{def.hydration}`)
	end
	if def.useTime ~= nil then
		table.insert(lines, `Use time: {def.useTime} s`)
	end
	local grid = item.contents
	if def.gridWidth ~= nil and def.gridHeight ~= nil then
		table.insert(lines, `Storage: {def.gridWidth}x{def.gridHeight}`)
	elseif grid ~= nil then
		table.insert(lines, `Storage: {grid.width}x{grid.height}`)
	end
	if item.foundInRaid then
		table.insert(lines, "Found in raid")
	end
	return lines
end

return ItemInfo
