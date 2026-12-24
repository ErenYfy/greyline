--!strict
-- Which sound belongs to what: the ground under a boot, the wall a bullet
-- hits, the item a hand picks up. The names are files in sounds/world/parts.
local Items = require("./Items")
local Senses = require("./Ai/Senses")

local WorldSounds = {}

export type Ground =
	"concrete"
	| "wood"
	| "metal"
	| "grass"
	| "dirt"
	| "gravel"
	| "snow"
	| "mud"
	| "water"
	| "carpet"

-- By the name of the Roblox material. Anything else is as hard as concrete.
local GROUND: { [string]: Ground } = {
	Wood = "wood",
	WoodPlanks = "wood",
	Metal = "metal",
	DiamondPlate = "metal",
	CorrodedMetal = "metal",
	Foil = "metal",
	Grass = "grass",
	LeafyGrass = "grass",
	Ground = "dirt",
	Sand = "dirt",
	Sandstone = "dirt",
	Pebble = "gravel",
	Snow = "snow",
	Glacier = "snow",
	Mud = "mud",
	Water = "water",
	Fabric = "carpet",
	Carpet = "carpet",
}

function WorldSounds.ground(material: string): Ground
	return GROUND[material] or "concrete"
end

local HIT: { [Ground]: string } = {
	concrete = "concrete",
	wood = "wood",
	metal = "metal",
	grass = "dirt",
	dirt = "dirt",
	gravel = "dirt",
	snow = "dirt",
	mud = "dirt",
	water = "water",
	carpet = "cloth",
}

-- What a bullet sounds like landing in this material.
function WorldSounds.impact(material: string): string
	return `impacts/{if material == "Glass" then "glass" else HIT[WorldSounds.ground(material)]}`
end

-- An empty case dropping on it.
function WorldSounds.case(material: string): string
	local ground = WorldSounds.ground(material)
	local hard = ground == "concrete" or ground == "metal" or ground == "wood"
	return if hard then "impacts/case_hard" else "impacts/case_soft"
end

-- Studs from one footfall to the next at this speed.
function WorldSounds.stride(speed: number): number
	return 2 + 0.2 * speed
end

-- Volume of a footfall and how far it carries, or nil when it is silent.
-- Enemies hear the same steps over the same distance.
function WorldSounds.step(speed: number, crouched: boolean): (number?, number)
	local reach = Senses.steps(speed, crouched)
	if reach == nil then
		return nil, 0
	end
	return if crouched then 0.12 elseif speed > 13 then 0.6 else 0.32, reach * 2
end

-- What a hand does with an item: pick it up, or put it down.
function WorldSounds.item(id: string): string
	local def = Items.get(id)
	if def == nil then
		return "loot/take"
	elseif def.gun then
		return "loot/gun"
	elseif def.ammo then
		return "loot/ammo"
	elseif def.money then
		return "loot/money"
	elseif def.magazine or def.melee or def.grenade then
		return "loot/metal"
	end
	return "loot/take"
end

export type Loop = "day" | "night" | "gusty" | "indoors"
WorldSounds.LOOPS = { "day", "night", "gusty", "indoors" } :: { Loop }

-- How loud each outdoor loop should be. It gets dark between 19 and 21 and
-- light between 5 and 7; indoors the wind only comes through the walls.
function WorldSounds.ambience(clock: number, indoors: boolean): { [Loop]: number }
	local light = math.clamp((clock - 5) / 2, 0, 1) * math.clamp((21 - clock) / 2, 0, 1)
	local outside = if indoors then 0.12 else 0.6
	return {
		day = outside * light,
		night = outside * (1 - light),
		gusty = outside * 0.3,
		indoors = if indoors then 0.5 else 0,
	}
end

export type Held = { [string]: { id: string, place: string, count: number } } -- by uid

-- Everything someone carries, and where, to see what a move changed.
function WorldSounds.held(person: Items.Item): Held
	local held: Held = {}
	local function look(item: Items.Item, place: string)
		held[item.uid] = { id = item.id, place = place, count = item.count or 1 }
		for slot, worn in item.parts or {} do
			look(worn, `{item.uid} {slot}`)
		end
		for g, grid in item.grids or {} do
			for _, placed in grid do
				look(placed.item, `{item.uid} {g} {placed.x} {placed.y}`)
			end
		end
	end
	look(person, "")
	return held
end

-- The sound of something new, or nil when nothing was picked up.
function WorldSounds.gained(before: Held, after: Held): string?
	for uid, now in after do
		local was = before[uid]
		if was == nil or now.count > was.count then
			return WorldSounds.item(now.id)
		end
	end
	return nil
end

-- The sound of what changed, or nil when nothing moved.
function WorldSounds.change(before: Held, after: Held): string?
	local new = WorldSounds.gained(before, after)
	if new then
		return new
	end
	local moved: string? = nil
	for uid, now in after do
		if before[uid].place ~= now.place then
			moved = now.id
		end
	end
	for uid in before do
		if after[uid] == nil then
			return "loot/put"
		end
	end
	if moved then
		local sound = WorldSounds.item(moved)
		return if sound == "loot/take" then "loot/put" else sound
	end
	return nil
end

return WorldSounds
