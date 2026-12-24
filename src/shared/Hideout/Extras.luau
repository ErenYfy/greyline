--!strict
-- The stations that do more than build and make: gym, runner, hatch, trophy
-- wall, gun wall and gear stands. Like Shared/Hideout, everything here changes
-- the state and the stash, or returns why it can't.
local Daily = require("../Progress/Daily")
local Deals = require("../Traders/Deals")
local Gifts = require("./Gifts")
local Hideout = require("../Hideout")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Skills = require("../Progress/Skills")
local Traders = require("../Traders")

type Item = Items.Item
type State = Hideout.State

local Extras = {}

local MINUTE, HOUR = 60, 3600

-- Gym

Extras.WORKOUTS = 3 -- a day
Extras.POINTS = 40 -- each, before what helps
local WORKOUT = 20 * MINUTE
Extras.trains = { "strength", "endurance" } :: { Skills.Id }

function Extras.workouts(state: State, now: number): number
	return if state.gym.day == Daily.day(now)
		then math.max(0, Extras.WORKOUTS - state.gym.count)
		else Extras.WORKOUTS
end

function Extras.workout(state: State, id: string, now: number): string?
	if Hideout.level(state, "gym") < 1 then
		return "Build the gym first"
	elseif table.find(Extras.trains, id :: Skills.Id) == nil then
		return "Nobody trains that here"
	elseif state.jobs.gym then
		return "One workout at a time"
	elseif Extras.workouts(state, now) < 1 then
		return "Enough for today"
	end
	local day = Daily.day(now)
	state.gym = { day = day, count = if state.gym.day == day then state.gym.count + 1 else 1 }
	state.jobs.gym = { recipe = id, ready = now + WORKOUT, took = WORKOUT }
	return nil
end

-- Runner

export type Errand = {
	id: string,
	name: string,
	needs: Gifts.Gift,
	worth: number, -- of what he brings, about
	time: number,
}

Extras.errands = {
	{
		id = "near",
		name = "Once around the block",
		needs = { id = "marks", count = 8000 },
		worth = 9000,
		time = 2 * HOUR,
	},
	{
		id = "town",
		name = "Through the town",
		needs = { id = "marks", count = 30000 },
		worth = 34000,
		time = 5 * HOUR,
	},
	{
		id = "border",
		name = "As far as the border",
		needs = { id = "marks", count = 90000 },
		worth = 104000,
		time = 10 * HOUR,
	},
	{
		id = "friends",
		name = "To his friends",
		needs = { id = "lamp_fuel", count = 2 },
		worth = 64000,
		time = 6 * HOUR,
	},
} :: { Errand }

function Extras.errand(id: string): Errand?
	for _, errand in Extras.errands do
		if errand.id == id then
			return errand
		end
	end
	return nil
end

-- He is back sooner when the drifters like you. `pause` is from Standing.wait,
-- as a share of a stranger's.
function Extras.away(errand: Errand, pause: number?): number
	return math.ceil(errand.time * (pause or 1))
end

function Extras.send(
	state: State,
	stash: Item,
	id: string,
	now: number,
	roll: () -> number,
	pause: number?
): string?
	local errand = Extras.errand(id)
	if Hideout.level(state, "runner") < 1 then
		return "Nobody to send"
	elseif errand == nil then
		return "He doesn't know the way"
	elseif state.jobs.runner then
		return "He is still out there"
	elseif Deals.has(stash, errand.needs.id) < errand.needs.count then
		return "Something is missing"
	end
	assert(Deals.pay(stash, errand.needs.id, errand.needs.count), errand.id)
	local time = Extras.away(errand, pause)
	state.jobs.runner = {
		recipe = id,
		ready = now + time,
		took = time,
		brings = Gifts.draw(errand.worth * (0.6 + 0.8 * roll()), roll),
	}
	return nil
end

-- Hatch

Extras.MOST_LEFT = 5
local NIGHT = 8 * HOUR
local DEAREST = 500000 -- it isn't interested in more than that

local function loose(stash: Item, uid: string): Item?
	for _, grid in stash.grids or {} do
		for _, placed in grid do
			if placed.item.uid == uid then
				return placed.item
			end
		end
	end
	return nil
end

-- What it is worth down there, or nil when it can't be left.
function Extras.worth(item: Item): number?
	local def = Items.get(item.id)
	if def == nil or def.money or item.issued or table.find(def.slots, "secure" :: Items.Slot) then
		return nil
	end
	for _, grid in item.grids or {} do
		if #grid > 0 then
			return nil -- nobody throws away a full bag by accident
		end
	end
	return Traders.value(item)
end

function Extras.leave(state: State, stash: Item, uids: { string }, now: number, roll: () -> number): string?
	if Hideout.level(state, "hatch") < 1 then
		return "There is nothing to leave it on"
	elseif state.jobs.hatch then
		return "Something lies there already"
	elseif #uids < 1 or #uids > Extras.MOST_LEFT then
		return "One to five things"
	end
	local seen: { [string]: boolean }, total = {}, 0
	for _, uid in uids do
		local item = loose(stash, uid)
		local worth = if item then Extras.worth(item) else nil
		if worth == nil or seen[uid] then
			return "You can't leave that"
		end
		seen[uid] = true
		total += worth
	end
	for _, uid in uids do
		Inventory.remove(stash, uid)
	end
	state.jobs.hatch = {
		recipe = "night",
		ready = now + NIGHT,
		took = NIGHT,
		brings = Gifts.draw(math.min(total, DEAREST) * (0.5 + 0.9 * roll()), roll),
	}
	return nil
end

-- Trophy wall

local HANGS = { 4, 8, 12 }

-- What is worth a nail in the wall.
Extras.trophies = {
	"foreman_watch",
	"dispatcher_log",
	"burial_ledger",
	"ferry_token",
	"grey_star_medal",
	"lab_flask",
	"data_drive",
	"gold_chain",
	"old_watch",
	"pocket_compass",
	"silver_coin",
	"brass_lighter",
	"tea_tin",
}

function Extras.hangs(state: State): number
	return HANGS[Hideout.level(state, "trophies")] or 0
end

function Extras.hang(state: State, stash: Item, id: string): string?
	if table.find(Extras.trophies, id) == nil or Items.get(id) == nil then
		return "That is no trophy"
	elseif table.find(state.shown, id) then
		return "One of each is enough"
	elseif #state.shown >= Extras.hangs(state) then
		return "No room on the wall"
	elseif not Deals.pay(stash, id, 1) then
		return "You don't have one"
	end
	table.insert(state.shown, id)
	return nil
end

function Extras.unhang(state: State, stash: Item, id: string, newUid: Inventory.NewUid): string?
	local at = table.find(state.shown, id)
	if at == nil then
		return "Nothing hangs there"
	elseif Items.get(id) and not Deals.receive(stash, id, 1, newUid) then
		return "Make room in your stash first"
	end
	table.remove(state.shown, at)
	return nil
end

-- Gun wall

local RACK = { 4, 8, 12 }

function Extras.pegs(state: State): number
	return RACK[Hideout.level(state, "guns")] or 0
end

function Extras.isGun(item: Item): boolean
	local def = Items.get(item.id)
	return def ~= nil and def.gun ~= nil
end

function Extras.rack(state: State, stash: Item, uid: string): string?
	local item = loose(stash, uid)
	if item == nil or not Extras.isGun(item) then
		return "Only guns hang here"
	elseif #state.guns >= Extras.pegs(state) then
		return "No room on the wall"
	end
	table.insert(state.guns, assert(Inventory.remove(stash, uid)))
	return nil
end

function Extras.unrack(state: State, stash: Item, uid: string): string?
	for i, gun in state.guns do
		if gun.uid == uid then
			if Inventory.add(stash, gun) then
				return "Make room in your stash first"
			end
			table.remove(state.guns, i)
			return nil
		end
	end
	return "Nothing hangs there"
end

-- Gear stands

function Extras.stands(state: State): number
	return Hideout.level(state, "gear")
end

-- These stay on you: they are never part of a set.
local STAYS: { [string]: boolean } = { secure = true, special1 = true, special2 = true, special3 = true }

-- What you wear goes on the stand, and what was on it you wear.
function Extras.swap(state: State, person: Item, stand: number): string?
	if stand < 1 or stand % 1 ~= 0 or stand > Extras.stands(state) then
		return "There is no such stand"
	end
	local set = state.stands[stand] or {}
	local parts: { [string]: Item } = person.parts or {}
	local off: { [string]: Item } = {}
	for slot, item in parts do
		if not STAYS[slot] then
			off[slot] = item
		end
	end
	for slot in off do
		parts[slot] = nil
	end
	for slot, item in set do
		parts[slot] = item
	end
	person.parts = parts
	for i = 1, stand do
		state.stands[i] = state.stands[i] or {}
	end
	state.stands[stand] = off
	return nil
end

-- Everything kept in the hideout and not in the stash, to look at.
function Extras.kept(state: State): { Item }
	local all = table.clone(state.guns)
	for _, set in state.stands do
		for _, item in set do
			table.insert(all, item)
		end
	end
	return all
end

return Extras
