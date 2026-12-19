--!strict
-- Text helpers for describing items on the client (inspect panel, tile badges,
-- weapon checks). Counts are turned into rough words on purpose: the player
-- judges a magazine by feel, not by a number.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Types = require(ReplicatedStorage.Shared.Types)

type ItemInstance = Types.ItemInstance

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
}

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

-- Armor and helmets: (left, max) or nil for anything else.
function ItemInfo.durability(item: ItemInstance): (number?, number?)
	local def = Items.get(item.defId)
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
