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

-- One row of a weapon's handling table: the value with its parts and the
-- change against the factory build. `good` is nil when nothing changed.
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
	["357"] = ".357",
	["57"] = "5.7mm",
	["545"] = "5.45mm",
	["762x39"] = "7.62x39mm",
	["9x39"] = "9x39mm",
	["762x54"] = "7.62x54R",
	["300"] = ".300 subsonic",
	["65"] = "6.5mm",
	["46"] = "4.6x30mm",
	["9x21"] = "9x21mm",
}

local FIRE_MODE_TEXT: { [string]: string } = {
	semi = "Semi",
	auto = "Auto",
	bolt = "Bolt action",
	pump = "Pump action",
}

-- Display names for slot names and slot types.
ItemInfo.MOD_SLOT_TEXT = table.freeze({
	optic = "Optic",
	muzzle = "Muzzle",
	grip = "Foregrip",
	foregrip = "Foregrip",
	stock = "Stock",
	handguard = "Handguard",
	tactical = "Tactical",
	barrel = "Barrel",
	gasblock = "Gas block",
	mount = "Mount",
	rail_top = "Top rail",
	rail_bottom = "Bottom rail",
	rail_left = "Left rail",
	rail_right = "Right rail",
	extension = "Rail extension",
	rail_ext = "Rail extension",
	pistolgrip = "Pistol grip",
	buttpad = "Buttpad",
	charging = "Charging handle",
	piggyback = "Backup sight",
	irons = "Iron sights",
	magazine = "Magazine",
	upper = "Upper receiver",
	magnifier = "Magnifier",
	switch = "Pressure switch",
	rail_aux = "Side rail",
	bipod = "Bipod",
} :: { [string]: string })

-- Display names for platforms and part tags used in `fits` / slot tags.
local PLATFORM_TEXT: { [string]: string } = {
	sentry_platform = "AR-556 platform",
	sentry_heavy_platform = "TF-308 platform",
	p9_platform = "P9",
	k45_platform = "DU-45",
	m12_platform = "M12",
	ridge_platform = "B-338",
	hn_light_platform = "BX-556 platform",
	hn_heavy_platform = "BX-762 / BX-65 platform",
	dk556_platform = "DK-556 platform",
	dk762_platform = "DK-762 platform",
	kx_platform = "KX platform (5.56 and .300)",
	dg55_platform = "DG-55",
	kr55_platform = "KR-55",
	vs9_platform = "ZS-9 platform",
	vk_platform = "VK platform",
}

local TAG_TEXT: { [string]: string } = {
	thread_9 = "9mm thread",
	thread_45 = ".45 thread",
	thread_556 = "5.56 thread",
	thread_wide = "wide thread",
	thread_308 = ".308 thread",
	thread_338 = ".338 thread",
	thread_545 = "5.45 thread",
	thread_762x39 = "7.62x39 thread",
	thread_54 = "7.62x54R thread",
	thread_57 = "5.7 thread",
	thread_46 = "4.6 thread",
	thread_12 = "12 gauge thread",
	qd_hub = "quick-detach hubs",
	buffer_tube = "buffer tubes",
	mini_dot = "micro dots",
	barrel_short = "short barrels",
	gas_tall = "tall gas blocks",
	rail_ext = "rail extensions",
	foregrip = "another foregrip",
	folding = "folding sights",
}

function ItemInfo.slotText(name: string): string
	return ItemInfo.MOD_SLOT_TEXT[name] or name
end

-- A weapon id, platform id, part id or tag as words.
function ItemInfo.refText(id: string): string
	local platform = PLATFORM_TEXT[id]
	if platform ~= nil then
		return platform
	end
	local tag = TAG_TEXT[id]
	if tag ~= nil then
		return tag
	end
	local def = Items.get(id)
	return if def then def.shortName else id
end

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

-- Installed parts of a weapon instance, flattened: slot path -> part defId.
function ItemInfo.modsOf(item: ItemInstance): { [string]: string }
	return WeaponMods.flatten(item)
end

local function signed(n: number, decimals: number): string
	local text = string.format(`%.{decimals}f`, math.abs(n))
	return (if n < 0 then "-" else "+") .. text
end

-- Handling table for a weapon over its part tree, against its factory build.
function ItemInfo.handlingRows(weapon: ItemInstance): { HandlingRow }
	local base = WeaponMods.aggregate(WeaponMods.build(weapon.defId))
	local now = WeaponMods.aggregate(weapon)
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
	row("Spread", now.spread * 100, base.spread * 100, "%d", true, false)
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
	pct("Spread", def.spread)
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

local function joinRefs(ids: { string }): string
	local words: { string } = {}
	for _, id in ids do
		table.insert(words, ItemInfo.refText(id))
	end
	return table.concat(words, ", ")
end

-- What a part is, what it fits, the slots it adds and what it changes.
function ItemInfo.partLines(mod: Types.ModDef): { string }
	local lines: { string } = {}
	table.insert(lines, `Slot type: {ItemInfo.slotText(mod.slot)}`)
	local fits = mod.fits
	local tags = mod.tags
	if fits ~= nil then
		table.insert(lines, `Fits: {joinRefs(fits)}`)
	elseif tags ~= nil then
		table.insert(lines, `Fits: any {string.lower(ItemInfo.slotText(mod.slot))} slot for {joinRefs(tags)}`)
	else
		table.insert(lines, `Fits: any {string.lower(ItemInfo.slotText(mod.slot))} slot`)
	end
	local slots = mod.slots
	if slots ~= nil and #slots > 0 then
		local names: { string } = {}
		for _, child in slots do
			local text = ItemInfo.slotText(child.name)
			if child.tags ~= nil then
				text ..= ` ({joinRefs(child.tags)})`
			end
			if child.required then
				text ..= " (required)"
			end
			table.insert(names, text)
		end
		table.insert(lines, `Adds slots: {table.concat(names, ", ")}`)
	end
	local conflicts = mod.conflicts
	if conflicts ~= nil and #conflicts > 0 then
		table.insert(lines, `Can't be used with: {joinRefs(conflicts)}`)
	end
	for _, line in ItemInfo.modEffectLines(mod) do
		table.insert(lines, line)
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
		-- Parts that differ from the factory build, and anything missing.
		local defaults = WeaponMods.defaultsOf(def.id)
		local modNames: { string } = {}
		for _, e in WeaponMods.walk(item) do
			if defaults[e.path] ~= e.part.defId then
				table.insert(modNames, `{ItemInfo.slotText(e.slot.name)}: {ItemInfo.refText(e.part.defId)}`)
			end
		end
		if #modNames > 0 then
			table.insert(lines, `Parts: {table.concat(modNames, ", ")}`)
		end
		local complete, missing = WeaponMods.isComplete(item)
		if not complete and missing ~= nil then
			local segments = string.split(missing, "/")
			table.insert(lines, `Can't fire: no {string.lower(ItemInfo.slotText(segments[#segments]))}`)
		end
		for _, r in ItemInfo.handlingRows(item) do
			local delta = if r.deltaText ~= "" then ` ({r.deltaText})` else ""
			table.insert(lines, `{r.label}: {r.text}{delta}`)
		end
	elseif def.category == "Mod" then
		local mod = WeaponMods.get(def.id)
		if mod ~= nil then
			for _, line in ItemInfo.partLines(mod) do
				table.insert(lines, line)
			end
			-- A loose part keeps whatever is mounted on it.
			local fitted: { string } = {}
			for _, e in WeaponMods.walk(item) do
				table.insert(fitted, `{ItemInfo.slotText(e.slot.name)}: {ItemInfo.refText(e.part.defId)}`)
			end
			if #fitted > 0 then
				table.insert(lines, `Mounted on it: {table.concat(fitted, ", ")}`)
			end
		end
	end
	if def.hearing ~= nil then
		local pct = math.floor((def.hearing - 1) * 100 + 0.5)
		table.insert(
			lines,
			if pct == 0 then "Hearing: unchanged" else `Hearing: {if pct > 0 then "+" else ""}{pct}%`
		)
	end
	if def.colorName ~= nil then
		table.insert(lines, `Colour: {def.colorName}`)
	end
	local melee = def.melee
	if melee ~= nil then
		table.insert(
			lines,
			`Damage {melee.damage}  ·  reach {melee.reach} studs  ·  {melee.swingTime} s swing`
		)
		table.insert(lines, "In raid: G draws it, LMB swings")
	end
	if def.blocksFaceCover then
		table.insert(lines, "Face piece: no face cover with this helmet")
	end
	if def.blocksEyewear then
		table.insert(lines, "Face piece: no eyewear with this helmet")
	end
	local armor = def.armor
	if armor ~= nil then
		local left, max = ItemInfo.durability(item)
		table.insert(lines, `Armor class {armor.class}`)
		if def.category == "Rig" then
			table.insert(lines, "Armored rig: also fills the body armor slot")
		end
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
