--!strict
-- Carried weight and its effect on movement. Pure module.
--
--   up to SOFT_LIMIT kg       no penalty
--   SOFT_LIMIT..SPRINT_LIMIT  speed drops to 0.75, stamina drains up to 2x faster
--   over SPRINT_LIMIT         no sprinting, speed drops to 0.55
--   over CRAWL_LIMIT          crawl speed (0.25)

local Items = require("./Items")
local Types = require("./Types")

type ItemInstance = Types.ItemInstance

local Weight = {}

Weight.SOFT_LIMIT = 25
Weight.SPRINT_LIMIT = 45
Weight.CRAWL_LIMIT = 60

local SPEED_AT_SPRINT_LIMIT = 0.75
local SPEED_AT_CRAWL_LIMIT = 0.55
local CRAWL_SPEED = 0.25
local MAX_DRAIN = 2

local function defWeight(defId: string): number
	local def = Items.get(defId)
	return if def then def.weight else 0
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * math.clamp(t, 0, 1)
end

-- Weight of one item instance including everything inside it: grid contents,
-- an inserted magazine, loaded rounds, the chambered round and installed mods.
function Weight.ofItem(item: ItemInstance): number
	local total = defWeight(item.defId) * math.max(item.stack, 1)
	local rounds = item.rounds
	if rounds ~= nil then
		for _, ammoId in rounds do
			total += defWeight(ammoId)
		end
	end
	local mag = item.mag
	if mag ~= nil then
		total += Weight.ofItem(mag)
	end
	local chambered = item.chambered
	if chambered ~= nil then
		total += defWeight(chambered)
	end
	local contents = item.contents
	if contents ~= nil then
		total += Weight.ofGrid(contents)
	end
	-- Installed parts, recursively: each part counts the parts mounted on it.
	local mods = item.mods
	if mods ~= nil then
		for _, mod in mods do
			total += Weight.ofItem(mod)
		end
	end
	return total
end

function Weight.ofGrid(grid: Types.GridState): number
	local total = 0
	for _, entry in grid.entries do
		total += Weight.ofItem(entry.item)
	end
	return total
end

function Weight.ofItems(items: { ItemInstance }): number
	local total = 0
	for _, item in items do
		total += Weight.ofItem(item)
	end
	return total
end

-- Multiplier on walk and sprint speed.
function Weight.speedFactor(kg: number): number
	if kg <= Weight.SOFT_LIMIT then
		return 1
	elseif kg <= Weight.SPRINT_LIMIT then
		return lerp(
			1,
			SPEED_AT_SPRINT_LIMIT,
			(kg - Weight.SOFT_LIMIT) / (Weight.SPRINT_LIMIT - Weight.SOFT_LIMIT)
		)
	elseif kg <= Weight.CRAWL_LIMIT then
		return lerp(
			SPEED_AT_SPRINT_LIMIT,
			SPEED_AT_CRAWL_LIMIT,
			(kg - Weight.SPRINT_LIMIT) / (Weight.CRAWL_LIMIT - Weight.SPRINT_LIMIT)
		)
	end
	return CRAWL_SPEED
end

function Weight.canSprint(kg: number): boolean
	return kg <= Weight.SPRINT_LIMIT
end

-- Multiplier on stamina drain while sprinting.
function Weight.staminaDrain(kg: number): number
	if kg <= Weight.SOFT_LIMIT then
		return 1
	end
	return lerp(1, MAX_DRAIN, (kg - Weight.SOFT_LIMIT) / (Weight.SPRINT_LIMIT - Weight.SOFT_LIMIT))
end

return table.freeze(Weight)
