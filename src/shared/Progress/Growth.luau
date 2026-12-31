--!strict
-- What a raid made somebody better at: how they were when it began against how
-- they are now. For the page after a raid (Raid/ResultLayout).
local Items = require("../Items")
local Mastery = require("./Mastery")
local Quests = require("./Quests")
local Skills = require("./Skills")

export type Mark = {
	skills: { [string]: number }, -- points
	guns: { [string]: number }, -- kills
	quests: { [string]: number }, -- how far each is, 0 to 1
}

-- One bar: `from` and `to` are 0 to 1, between two levels when there are any.
export type Gain = { name: string, value: string, from: number, to: number, up: boolean }
export type Growth = { skills: { Gain }, guns: { Gain }, quests: { Gain } }

local Growth = {}

function Growth.mark(progress: Quests.Progress): Mark
	local mark: Mark = { skills = {}, guns = table.clone(progress.record.guns or {}), quests = {} }
	for id, skill in progress.skills do
		mark.skills[id] = skill.points
	end
	for _, quest in Quests.running(progress) do
		mark.quests[quest.id] = Quests.share(progress, quest)
	end
	return mark
end

-- Where `value` is between two ends, and how far `before` was: nothing, if that
-- was before the first of them.
local function part(before: number, value: number, first: number, last: number?): (number, number)
	if last == nil or last <= first then
		return 1, 1
	end
	return math.clamp((before - first) / (last - first), 0, 1),
		math.clamp((value - first) / (last - first), 0, 1)
end

function Growth.since(mark: Mark, progress: Quests.Progress): Growth
	local growth: Growth = { skills = {}, guns = {}, quests = {} }
	local sizes: { [Gain]: number } = {}
	local function add(list: { Gain }, gain: Gain, size: number)
		sizes[gain] = size + if gain.up then 1e6 else 0
		table.insert(list, gain)
	end
	for _, def in Skills.list do
		local skill = progress.skills[def.id]
		local before = mark.skills[def.id] or 0
		if skill and skill.points > before then
			local level = Skills.levelOf(skill.points)
			local top = if level < Skills.MAX then Skills.start(level + 1) else nil
			local from, to = part(before, skill.points, Skills.start(level), top)
			add(growth.skills, {
				name = def.name,
				value = `Level {level}`,
				from = from,
				to = to,
				up = level > Skills.levelOf(before),
			}, skill.points - before)
		end
	end
	for id, kills in progress.record.guns or {} do
		local before, def = mark.guns[id] or 0, Items.get(id)
		if kills > before and def then
			local level = Mastery.levelOf(kills)
			local next = Mastery.LEVELS[level + 1]
			local from, to = part(before, kills, Mastery.LEVELS[level].kills, next and next.kills)
			local up = level > Mastery.levelOf(before)
			local more = kills - before
			add(growth.guns, {
				name = def.short,
				value = if up then `Level {level}` elseif more == 1 then "+1 kill" else `+{more} kills`,
				from = from,
				to = to,
				up = up,
			}, more)
		end
	end
	for _, quest in Quests.running(progress) do
		local before, now = mark.quests[quest.id] or 0, Quests.share(progress, quest)
		if now > before then
			local done = Quests.status(progress, quest) == "ready"
			add(growth.quests, {
				name = quest.name,
				value = if done then "Goals done" else `{math.floor(now * 100)} %`,
				from = before,
				to = now,
				up = done,
			}, now - before)
		end
	end
	for _, list in { growth.skills, growth.guns, growth.quests } do
		table.sort(list, function(a: Gain, b: Gain): boolean
			return if sizes[a] == sizes[b] then a.name < b.name else sizes[a] > sizes[b]
		end)
	end
	return growth
end

return Growth
