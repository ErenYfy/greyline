--!strict
-- Small quests that change: three every day and one every week, the same for
-- everyone. They are worked out from the date, so nothing has to be stored.
local Types = require("./QuestTypes")

type Quest = Types.Quest
type Make = (
	size: number
) -> { trader: Types.Trader, name: string, text: string, task: Types.Task, worth: number }

local Daily = {}

Daily.LEVEL = 3 -- player level it takes
local DAY = 86400
-- Days are counted from 1 January 1970, a Thursday, so weeks start on Monday.
local MONDAY = 3
local PER_DAY = 3

-- `size` is 1 for a day and 3 for a week.
local function hunt(size: number): any
	return {
		trader = "quartermaster",
		name = "Hunting Season",
		text = "Too many drifters about. Fewer would be better.",
		task = { kind = "kill", who = "enemy", count = 5 * size },
		worth = 1,
	}
end

local function heads(size: number): any
	return {
		trader = "quartermaster",
		name = "Above the Collar",
		text = "Vests are getting better. Heads aren't.",
		task = { kind = "kill", who = "enemy", count = 3 * size, head = true },
		worth = 1.1,
	}
end

local function rivals(size: number): any
	return {
		trader = "quartermaster",
		name = "Thin the Field",
		text = "Someone else is after the same crates as you.",
		task = { kind = "kill", who = "player", count = 1 * size },
		worth = 1.2,
	}
end

local function out(size: number): any
	return {
		trader = "broker",
		name = "Still Breathing",
		text = "I have money on you coming back.",
		task = { kind = "extract", count = 2 * size },
		worth = 1,
	}
end

local function goods(item: string, any: Types.Sort?, trader: Types.Trader, name: string, text: string): Make
	return function(size)
		return {
			trader = trader,
			name = name,
			text = text,
			task = {
				kind = "give",
				item = item,
				count = (if any then 3 else 2) * size,
				found = true,
				any = any,
			},
			worth = 1,
		}
	end
end

local fights: { Make } = { hunt, heads, rivals }
local supplies: { Make } = {
	goods("ration_can", "food", "ilse", "Kitchen Duty", "The pot is empty again."),
	goods("pliers", "tool", "tinker", "Odds and Ends", "Whatever you have. I'll find a use."),
	goods("bandage", "medical", "ilse", "Morning Rounds", "Full beds, empty cupboard."),
	goods("brass_lighter", "valuable", "broker", "Small Treasures", "My shelf looks poor today."),
}
local parts = goods("mag_ar556_30", nil, "tinker", "Spare Springs", "I ran out of parts. Again.")

-- Always the same answer for the same day, and different from the day before.
local function pick(from: { Make }, day: number): Make
	return from[day % #from + 1]
end

local function build(id: string, make: Make, size: number, about: string): Quest
	local made = make(size)
	return {
		id = id,
		trader = made.trader,
		name = made.name,
		text = { made.text, about },
		level = Daily.LEVEL,
		tasks = { made.task },
		reward = {
			xp = math.floor(500 * size * made.worth),
			marks = math.floor(14000 * size * made.worth),
			trust = 15 * size,
		},
	}
end

function Daily.day(unix: number): number
	return unix // DAY
end

local function week(day: number): number
	return (day + MONDAY) // 7
end

-- Seconds until the daily ones and the weekly one change.
function Daily.left(unix: number): (number, number)
	local day = Daily.day(unix)
	local nextWeek = (week(day) + 1) * 7 - MONDAY
	return (day + 1) * DAY - unix, nextWeek * DAY - unix
end

local function ofDay(day: number, index: number): Quest
	local make = if index == 1
		then pick(fights, day)
		elseif index == 2 then pick(supplies, day)
		else (if day % 3 == 0 then parts else out)
	return build(`day{day}_{index}`, make, 1, "Today only.")
end

-- The big ones have words of their own: the small one can be offered next to it.
local WEEKLY: { [string]: { name: string, text: string } } = {
	["Hunting Season"] = { name = "A Quiet Week", text = "I want to hear birds again. See to it." },
	["Above the Collar"] = { name = "Straight Through", text = "Aim higher. All week." },
	["Thin the Field"] = { name = "Bad Neighbours", text = "Others work this town too. Not for long." },
	["Still Breathing"] = { name = "Long Odds", text = "Nobody else bets on you for a whole week. I do." },
	["Kitchen Duty"] = { name = "The Big Pot", text = "A whole week of soup. I need more than one can." },
	["Odds and Ends"] = {
		name = "The Whole Toolbox",
		text = "I'm building something. Don't ask. Bring tools.",
	},
	["Morning Rounds"] = { name = "Restocking the Ward", text = "The cupboard has to last until Monday." },
	["Small Treasures"] = { name = "A Buyer in Town", text = "Someone rich is coming. Fill my shelf." },
	["Spare Springs"] = { name = "Crate of Magazines", text = "One big order, one tired man. Help me out." },
}

local function ofWeek(number: number): Quest
	local all: { Make } = { hunt, out, heads, pick(supplies, number * 5), rivals, parts }
	local quest = build(`week{number}`, pick(all, number), 3, "You have until Monday.")
	local words = WEEKLY[quest.name]
	quest.name, quest.text[1] = words.name, words.text
	return quest
end

function Daily.offered(unix: number): { Quest }
	local day = Daily.day(unix)
	local list = {}
	for index = 1, PER_DAY do
		table.insert(list, ofDay(day, index))
	end
	table.insert(list, ofWeek(week(day)))
	return list
end

local function read(id: string): (string?, number?, number?)
	local day, index = string.match(id, "^day(%d+)_(%d)$")
	if day then
		return "day", tonumber(day), tonumber(index)
	end
	local number = string.match(id, "^week(%d+)$")
	return if number then "week" else nil, tonumber(number or ""), nil
end

-- Any daily or weekly quest by its id, however old.
function Daily.get(id: string): Quest?
	local kind, number, index = read(id)
	if kind == "day" and number and index and index >= 1 and index <= PER_DAY then
		return ofDay(number, index)
	elseif kind == "week" and number then
		return ofWeek(number)
	end
	return nil
end

-- Yesterday's can still be finished, for raids that go past midnight.
function Daily.expired(id: string, unix: number): boolean
	local kind, number = read(id)
	local day = Daily.day(unix)
	if kind == "day" and number then
		return number < day - 1
	elseif kind == "week" and number then
		return number < week(day - 1)
	end
	return false
end

return Daily
