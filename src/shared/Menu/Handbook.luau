--!strict
-- What the handbook knows: every item on its shelf, where to get one and what it
-- is good for. All of it comes from the item itself, the traders, the quests and
-- the hideout, so a new item is in it by itself.
local Features = require("../Features")
local Guns = require("../Guns")
local Here = require("../Map/Here")
local Hideout = require("../Hideout")
local Items = require("../Items")
local Kinds = require("../Traders/Kinds")
local LootRoll = require("../Inventory/LootRoll")
local Quests = require("../Progress/Quests")
local Rooms = require("../Hideout/Rooms")
local Sheet = require("./Sheet")
local Sorts = require("../Guns/Sorts")
local There = require("../Items/There")
local Traders = require("../Traders")
local Types = require("../Items/Types")

export type Group = { name: string, items: { Types.Def } }
export type Shelf = { id: string, name: string, groups: { Group }, count: number }
export type Line = {
	face: string?, -- a trader's
	text: string,
	more: string?, -- at the right end
	shop: string?, -- "trader/offer", for client/TraderScreen
	offers: string?, -- an item of the market
	state: ("done" | "now")?, -- behind you, or wanted at the moment
}

local Handbook = {}

local SHELVES = {
	{ id = "gun", name = "Guns", kinds = { "gun" } },
	{ id = "part", name = "Gun parts", kinds = Kinds.parts },
	{ id = "magazine", name = "Magazines", kinds = { "magazine" } },
	{ id = "ammo", name = "Ammo", kinds = { "ammo", "box" } },
	{ id = "blade", name = "Grenades and melee", kinds = { "grenade", "melee" } },
	{ id = "armor", name = "Armor", kinds = { "armor" } },
	{ id = "worn", name = "Clothing", kinds = { "worn" } },
	{ id = "bag", name = "Rigs and bags", kinds = { "bag" } },
	{ id = "medical", name = "Medicine", kinds = { "medical" } },
	{ id = "food", name = "Food", kinds = { "food" } },
	{ id = "goods", name = "Goods", kinds = { "tool", "valuable", "money", "quest", "other" } },
	{ id = "key", name = "Keys and cases", kinds = { "key", "case" } },
}
local GUNS: { Sorts.Sort } = { "rifle", "smg", "marksman", "bolt", "machinegun", "shotgun", "pistol" }
-- By the first place a thing is worn in.
local WORN: { { slot: string, name: string } } = {
	{ slot = "armor", name = "Body armor" },
	{ slot = "rig", name = "Rigs" },
	{ slot = "backpack", name = "Backpacks" },
	{ slot = "secure", name = "Secure boxes" },
	{ slot = "helmet", name = "Helmets and hats" },
	{ slot = "headset", name = "Headsets" },
	{ slot = "eyes", name = "Eyewear" },
	{ slot = "face", name = "Masks" },
	{ slot = "armband", name = "Armbands" },
}
-- There are 21 calibers, too many for the list on the left: by the guns that fire them.
local PISTOL, RIFLE, LONG, SHELL = "Pistol calibers", "Rifle calibers", "Heavy calibers", "Shotgun shells"
local FIRED = { [PISTOL] = 1, [RIFLE] = 2, [LONG] = 3, [SHELL] = 4 }
local ADDED = "For helmets" -- mounts, night vision, extra plates

local function capital(text: string): string
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

local calibers: { [string]: string } = {}
do
	local by: { [string]: { [Sorts.Sort]: boolean } } = {}
	for _, def in Items.list do
		local gun = if def.gun then Guns.get(def.gun) else nil
		local sort = if def.gun then Sorts.of(def.gun) else nil
		if gun and sort then
			by[gun.caliber] = by[gun.caliber] or {}
			by[gun.caliber][sort] = true
		end
	end
	for caliber, sorts in by do
		-- .44 is fired by a rifle here, but it is a revolver's round.
		calibers[caliber] = if sorts.shotgun
			then SHELL
			elseif sorts.pistol or sorts.smg or caliber == "44" then PISTOL
			elseif sorts.rifle then RIFLE
			else LONG
	end
end

-- The group on its shelf, and its place among the others.
local function groupOf(def: Types.Def, kind: string, place: number): (string, number)
	local rounds: { caliber: string }? = def.magazine or def.ammo
	if kind == "gun" and def.gun then
		local sort = Sorts.of(def.gun)
		local at = if sort then table.find(GUNS, sort) else nil
		if sort and at then
			return capital(Sorts.words[sort][2]), at
		end
	elseif rounds then
		local name = calibers[rounds.caliber] or LONG
		return name, FIRED[name]
	elseif kind == "armor" or kind == "worn" or kind == "bag" then
		for i, each in WORN do
			if table.find(def.slots, each.slot :: Types.Slot) then
				return each.name, i
			end
		end
		return ADDED, #WORN + 1
	end
	return Kinds.names[kind], place + 10
end

local shelves: { [string]: { Shelf } } = {} -- by what the game has now

local function caliberOf(def: Types.Def): string
	local rounds: { caliber: string }? = def.magazine or def.ammo
	return if rounds then rounds.caliber else ""
end

-- Cheap things first in every group, rounds of one caliber next to each other.
function Handbook.shelves(): { Shelf }
	local key = `{Here.version} {Features.quests}`
	local known = shelves[key]
	if known then
		return known
	end
	local made: { Shelf } = {}
	local home: { [string]: { at: number, place: number } } = {}
	for i, shelf in SHELVES do
		made[i] = { id = shelf.id, name = shelf.name, groups = {}, count = 0 }
		for place, kind in shelf.kinds do
			home[kind] = { at = i, place = place }
		end
	end
	local places: { [Group]: number } = {}
	for _, def in Items.list do
		if not There.is(def) then
			continue
		end
		local kind = Kinds.of(def.id)
		local spot = assert(home[kind], `{def.id} is on no shelf`)
		local shelf = made[spot.at]
		local name, place = groupOf(def, kind, spot.place)
		local group: Group? = nil
		for _, each in shelf.groups do
			if each.name == name then
				group = each
			end
		end
		if group == nil then
			local new: Group = { name = name, items = {} }
			places[new] = place
			table.insert(shelf.groups, new)
			group = new
		end
		table.insert((group :: Group).items, def)
		shelf.count += 1
	end
	for _, shelf in made do
		table.sort(shelf.groups, function(a: Group, b: Group): boolean
			if places[a] ~= places[b] then
				return places[a] < places[b]
			end
			return a.name < b.name
		end)
		for _, group in shelf.groups do
			table.sort(group.items, function(a: Types.Def, b: Types.Def): boolean
				local one, two = caliberOf(a), caliberOf(b)
				if one ~= two then
					return one < two
				end
				return if a.price == b.price then a.name < b.name else a.price < b.price
			end)
		end
	end
	shelves[key] = made
	return made
end

-- Where in the book a thing is.
function Handbook.find(id: string): (number, number)
	for i, shelf in Handbook.shelves() do
		for j, group in shelf.groups do
			for _, def in group.items do
				if def.id == id then
					return i, j
				end
			end
		end
	end
	return 1, 1
end

local fits: { [string]: { string } } = {}

-- What goes together with it: the guns for a part, a magazine or a round, the
-- magazines and rounds for a gun, and the same for helmets and what goes on them.
function Handbook.fits(id: string): { string }
	local def = Items.get(id)
	if def == nil then
		return {}
	elseif fits[id] then
		return fits[id]
	end
	local list: { string } = {}
	local gun = if def.gun then Guns.get(def.gun) else nil
	local own: { string } = def.guns or def.fits or {}
	local caliber = if def.ammo then def.ammo.caliber elseif gun then gun.caliber else nil
	for _, shelf in Handbook.shelves() do
		for _, group in shelf.groups do
			for _, other in group.items do
				local mags = other.magazine
				local fired = if other.gun then Guns.get(other.gun) else nil
				local together = table.find(own, other.id) ~= nil
					or (gun ~= nil and mags ~= nil and table.find(mags.fits, id) ~= nil)
					or (gun ~= nil and other.ammo ~= nil and other.ammo.caliber == caliber)
					or (def.ammo ~= nil and fired ~= nil and fired.caliber == caliber)
					or (gun == nil and other.fits ~= nil and table.find(other.fits, id) ~= nil)
				if together then
					table.insert(list, other.id)
				end
			end
		end
	end
	fits[id] = list
	return list
end

local MONEY = { marks = "Marks", crowns = "Crowns" }

-- Who sells it for how much, the lowest level first.
function Handbook.sold(id: string, progress: Quests.Progress?): { Line }
	type Sold = { level: number, line: Line }
	local lines: { Sold } = {}
	for _, trader in Traders.list do
		for _, offer in Traders.offers(trader.id) do
			if offer.item ~= id then
				continue
			end
			local text = `{trader.name}, level {offer.level}`
			local price = offer.price
			local more: string
			if offer.wants then
				local words = {}
				for _, want in offer.wants do
					local def = Items.get(want.id)
					local name = if def then def.short else want.id
					table.insert(words, if want.count > 1 then `{want.count} {name}` else name)
				end
				more = "For " .. table.concat(words, ", ")
			else
				more = `{Sheet.number(price or 0)} {MONEY[offer.currency]}`
			end
			local open = offer.quests == nil
			for _, quest in offer.quests or {} do
				open = open or (progress ~= nil and Quests.done(progress, quest))
			end
			if not open then
				local quest = Quests.get((offer.quests :: { string })[1])
				text = if quest then `{trader.name}, after {quest.name}` else text
			end
			table.insert(lines, {
				level = offer.level,
				line = {
					face = `trader_{trader.id}`,
					text = text,
					more = more,
					shop = `{trader.id}/{offer.id}`,
				},
			})
		end
	end
	table.sort(lines, function(a: Sold, b: Sold): boolean
		return if a.level == b.level then a.line.text < b.line.text else a.level < b.level
	end)
	local list: { Line } = {}
	for _, each in lines do
		table.insert(list, each.line)
	end
	return list
end

-- How often it lies around in a raid.
function Handbook.lies(def: Types.Def): string
	if def.trophy then
		return "Only a boss carries one"
	elseif def.price <= 0 then
		return "Not lying around"
	end
	return capital(LootRoll.rarity(def))
end

-- What it is needed for: quests, stations, and what can be made of it.
function Handbook.needed(id: string, progress: Quests.Progress?, home: Hideout.State?): { Line }
	local lists: { [string]: { Line } } = { now = {}, later = {}, done = {} }
	local one = Traders.make(id, function()
		return "book"
	end)
	one.found = true
	for _, quest in if Features.quests then Quests.list else {} do
		for i, task in quest.tasks do
			if not Quests.wants(task, one) or not Quests.possible(quest.id) then
				continue
			end
			local mine = if progress then progress.quests[quest.id] else nil
			local need = Quests.needed(task)
			local done = mine ~= nil and (mine.done == true or (mine.counts[i] or 0) >= need)
			local state: ("done" | "now")? = if done then "done" elseif mine then "now" else nil
			local raid = if task.kind == "give" and task.found then ", found in a raid" else ""
			table.insert(lists[state or "later"], {
				face = `trader_{quest.trader}`,
				text = `Quest: {quest.name}`,
				more = `{need}{raid}`,
				state = state,
			})
		end
	end
	for _, room in Rooms.list do
		local level = if home then Hideout.level(home, room.id) else 0
		for i, step in room.steps do
			for _, need in step.goods do
				if need.id == id then
					local state: ("done" | "now")? = if i <= level
						then "done"
						elseif home and i == level + 1 then "now"
						else nil
					table.insert(lists[state or "later"], {
						text = `Hideout: {room.name}, level {i}`,
						more = tostring(need.count),
						state = state,
					})
				end
			end
		end
	end
	for _, recipe in Rooms.recipes do
		for _, need in recipe.needs do
			local gives = Items.get(recipe.gives.id)
			if need.id == id and gives and There.is(gives) then
				table.insert(lists.later, { text = `Makes {gives.name}`, more = tostring(need.count) })
			end
		end
	end
	local list = lists.now
	table.move(lists.later, 1, #lists.later, #list + 1, list)
	table.move(lists.done, 1, #lists.done, #list + 1, list)
	return list
end

return Handbook
