--!strict
-- How a gun looks on its picture. The pictures in Items/Pictures show guns as
-- they leave the factory, with their usual magazine in. Any other gun is drawn
-- from its real parts (client/GunPicture), and this says which.
local Gunsmith = require("../Gunsmith")
local Items = require("../Items")
local LootRoll = require("./LootRoll")
local Types = require("../Items/Types")
local Written = require("../Gunsmith/Written")

type Item = Types.Item

local Shown = {}

local usual: { [string]: string } = {}
local bare: { [string]: string | false } = {}

local function factory(id: string): Item
	local gun: Item = { uid = "factory", id = id }
	local count = 0
	Gunsmith.factory(gun, function()
		count += 1
		return `factory{count}`
	end)
	return gun
end

-- What goes in from below and comes out again. Tubes and cylinders have none.
local function takesMagazine(id: string): boolean
	for _, spot in Gunsmith.spots({ uid = "", id = id }) do
		if spot.path == "magazine" then
			return true
		end
	end
	return false
end

-- The gun that the still picture shows.
local function onPicture(id: string): string
	local known = usual[id]
	if known == nil then
		local gun = factory(id)
		local magazine = if takesMagazine(id) then LootRoll.magazineFor(id) else nil
		if magazine then
			local parts: { [string]: Item } = gun.parts or {}
			parts.magazine = { uid = "magazine", id = magazine.id }
			gun.parts = parts
		end
		known = Written.write(gun)
		usual[id] = known
	end
	return known
end

-- The gun with its parts (Gunsmith/Written), or nil when its still picture is
-- right, and for everything that isn't a gun.
function Shown.of(item: Item): string?
	local def = Items.get(item.id)
	if def == nil or not def.gun or not Gunsmith.moddable(item.id) then
		return nil
	end
	local text = Written.write(item)
	return if text == onPicture(item.id) then nil else text
end

-- The same for one that is written down already.
function Shown.text(id: string, text: string?): string?
	local def = Items.get(id)
	if text == nil or def == nil or not def.gun or not Gunsmith.moddable(id) then
		return nil
	end
	return if text == onPicture(id) then nil else text
end

-- For one from a trader: with its factory parts, but no magazine.
function Shown.new(id: string): string?
	local known = bare[id]
	if known == nil then
		local new: string | false = Shown.of(factory(id)) or false
		bare[id] = new
		known = new
	end
	return known or nil
end

-- Whether a magazine belongs into it and is missing. Its own model comes with
-- one, which is then left out.
function Shown.empty(gun: Item): boolean
	return not (gun.parts and gun.parts.magazine) and Gunsmith.moddable(gun.id) and takesMagazine(gun.id)
end

return Shown
