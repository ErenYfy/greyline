--!strict
-- What sort of gun one is, as people would call it.
local Figures = require("./Figures")
local GunData = require("../Gunsmith/Data/Guns")

export type Sort = "pistol" | "smg" | "shotgun" | "rifle" | "marksman" | "bolt" | "machinegun"

-- One and many.
local WORDS: { [Sort]: { string } } = {
	pistol = { "pistol", "pistols" },
	smg = { "submachine gun", "submachine guns" },
	shotgun = { "shotgun", "shotguns" },
	rifle = { "rifle", "rifles" },
	marksman = { "marksman rifle", "marksman rifles" },
	bolt = { "bolt-action rifle", "bolt-action rifles" },
	machinegun = { "machine gun", "machine guns" },
}

local SMALL: { [string]: boolean } = {} -- rounds made for pistols
for _, caliber in { "9x18", "9x19", "9x21", "45", "46", "57" } do
	SMALL[caliber] = true
end

local Sorts = {}
Sorts.words = WORDS

local function find(id: string): Sort?
	local figures, data = Figures[id], GunData[id]
	if figures == nil or data == nil then
		return nil
	elseif data.class == "pistol" then
		return "pistol"
	elseif data.caliber == "12" then
		return "shotgun"
	elseif figures.feed == "belt" then
		return "machinegun"
	elseif figures.action == "bolt" then
		return "bolt"
	elseif data.class == "marksman" then
		return "marksman"
	end
	return if SMALL[data.caliber] then "smg" else "rifle"
end

local byId: { [string]: Sort } = {}
local byName: { [string]: string } = {}
for id, figures in Figures do
	byId[id] = find(id) :: Sort
	byName[figures.name] = id
end

function Sorts.of(id: string): Sort?
	return byId[id]
end

-- The gun a death was told with, which only knows its name.
function Sorts.named(name: string?): string?
	return if name then byName[name] else nil
end

return Sorts
