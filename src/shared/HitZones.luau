--!strict
-- Finer hit zones inside a body part, so armor protects only what it covers
-- (a vest without side panels leaves the sides open; a helmet without a visor
-- leaves the face open). Pure module.
--
-- Input is the hit point in the hitbox's own space, normalised so each axis
-- runs from -1 to 1 across the box. Roblox characters face -Z.

local Types = require("./Types")

export type Zone = Types.HitZone

local HitZones = {}

-- Every zone, grouped by body part. Arms and legs have one zone each.
HitZones.ALL = table.freeze({
	"head.top",
	"head.back",
	"head.ears",
	"head.face",
	"head.jaw",
	"thorax.front",
	"thorax.back",
	"thorax.side",
	"stomach.front",
	"stomach.back",
	"stomach.side",
} :: { Zone })

function HitZones.fromLocal(part: Types.BodyPart, nx: number, ny: number, nz: number): Zone?
	if part == "head" then
		if ny > 0.45 then
			return "head.top"
		elseif nz < -0.3 then
			return if ny < -0.35 then "head.jaw" else "head.face"
		elseif math.abs(nx) > 0.6 then
			return "head.ears"
		end
		return "head.back"
	elseif part == "thorax" or part == "stomach" then
		local facing = if nz < -0.3 then "front" elseif nz > 0.3 then "back" else "side"
		return (`{part}.{facing}` :: any) :: Zone
	end
	return nil
end

-- Whether armor covers a hit. Armor with no `coverage` list covers its whole zones.
function HitZones.covers(def: Types.ArmorDef, part: Types.BodyPart, zone: Zone?): boolean
	if table.find(def.zones, part) == nil then
		return false
	end
	local coverage = def.coverage
	if coverage == nil or zone == nil then
		return true
	end
	return table.find(coverage, zone) ~= nil
end

return table.freeze(HitZones)
