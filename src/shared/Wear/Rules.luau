--!strict
-- What can't be worn together, worked out from the models. That an armored rig
-- fills the armor slot is an inventory rule and lives there.
local Shapes = require("./Shapes")
local ItemTypes = require("../Items/Types")
local Types = require("./Types")

local Rules = {}

local function names(clashes: { string }?, id: string, shape: Types.Shape): boolean
	return clashes ~= nil and (table.find(clashes, id) ~= nil or table.find(clashes, shape.kind) ~= nil)
end

local function blocked(a: Types.Shape, b: Types.Shape): boolean
	return (a.ears == true and b.kind == "headset") or (a.face == true and b.sticksOut == true)
end

-- The worn item that is in the way of `id`, or nil. `worn` has the ids of
-- everything on the person, helmet parts too, without what `id` replaces.
function Rules.clash(worn: { string }, id: string): string?
	local new = Shapes.get(id)
	if new == nil then
		return nil
	end
	for _, other in worn do
		local shape = Shapes.get(other)
		if
			shape
			and (
				blocked(shape, new)
				or blocked(new, shape)
				or names(new.clashes, other, shape)
				or names(shape.clashes, id, new)
			)
		then
			return other
		end
	end
	return nil
end

-- The armor an item gives now. A visor that is up covers nothing; a helmet with
-- its own visor still covers the rest of the head.
function Rules.armor(def: ItemTypes.Def, visorDown: boolean): ItemTypes.Armor?
	local shape = Shapes.get(def.id)
	local armor = def.armor
	if armor == nil or visorDown or shape == nil or shape.window == nil then
		return armor
	elseif shape.kind ~= "helmet" then
		return nil
	end
	local open = table.clone(armor)
	local covers: { ItemTypes.Area } = {}
	for _, area in armor.covers or {} do
		if area ~= "face" and area ~= "jaw" then
			table.insert(covers, area)
		end
	end
	open.covers = covers
	return open
end

return Rules
