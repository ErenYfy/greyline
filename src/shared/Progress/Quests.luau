--!strict
-- The rules of quests: which are offered, what counts, handing things in.
-- Pure, so the server decides with them and the client shows the same.
local Daily = require("./Daily")
local Extracts = require("../Raid/Extracts")
local Features = require("../Features")
local Here = require("../Map/Here")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Kinds = require("../Ai/Kinds")
local Levels = require("./Levels")
local Orders = require("./Orders")
local Record = require("./Record")
local Skills = require("./Skills")
local Sorts = require("../Guns/Sorts")
local Spots = require("./Spots")
local Types = require("./QuestTypes")
local Zones = require("./Zones")
local list = require("./QuestList")

export type Quest = Types.Quest
export type Task = Types.Task
export type Trader = Types.Trader

type Item = Items.Item

-- Saved with the player.
export type Progress = {
	xp: number,
	-- Taken quests by id: how far each task is, whether it's all over, and the
	-- tasks whose thing they have on them in this raid.
	quests: { [string]: { counts: { number }, done: boolean?, held: { number }? } },
	skills: Skills.Saved,
	record: Record.State,
}

export type Status =
	"locked" -- the level or another quest is missing
	| "open" -- can be taken
	| "active"
	| "ready" -- everything is done, the reward waits
	| "done"

export type Event =
	{
		kind: "kill",
		who: string,
		head: boolean,
		with: string,
		at: Vector3?,
		from: Vector3?, -- where the one who did it was
		quiet: boolean?, -- the gun had a suppressor
		wearing: string?, -- its uniform
		gun: string?, -- id of the gun it was shot with
		far: number?, -- metres
		night: boolean?,
	}
	| { kind: "extract", exit: string }

local Quests = {}

local byId: { [string]: Quest } = {}
for _, quest in list do
	assert(byId[quest.id] == nil, `quest {quest.id} is listed twice`)
	byId[quest.id] = quest
end

Quests.list = list
Quests.CAMERA = "field_camera"
Quests.MINER = "^uniform_miner" -- a drifter in one of these is one

function Quests.new(): Progress
	return { xp = 0, quests = {}, skills = {}, record = Record.new() }
end

function Quests.get(id: string): Quest?
	return byId[id] or Daily.get(id)
end

function Quests.done(progress: Progress, id: string): boolean
	local taken = progress.quests[id]
	return taken ~= nil and taken.done == true
end

function Quests.level(progress: Progress): number
	return Levels.of(progress.xp).level
end

local ANYONE: { [string]: boolean } = { enemy = true, player = true }

-- Whether the game has what the quest needs: the place, the enemy, the thing.
local function doable(quest: Quest): boolean
	for _, task in quest.tasks do
		if task.kind == "kill" then
			local zone = task.zone and Zones.get(task.zone)
			local known = Kinds.all[task.who] ~= nil or task.who == "miner"
			local there = ANYONE[task.who] or (known and Zones.lives(task.who))
			local from = task.from and Zones.get(task.from)
			if not there or (zone and not Zones.here(zone)) or (from and not Zones.here(from)) then
				return false
			end
		elseif task.kind == "extract" then
			local exit = task.exit and Extracts.get(task.exit)
			if exit and not Here.has(exit.part or Here.OLD) then
				return false
			end
		elseif task.kind == "give" and Items.get(task.item) == nil then
			return false
		end
		if task.kind == "place" or task.kind == "photo" or task.kind == "fetch" then
			local spot = Spots.get(task.spot)
			if spot == nil or not Spots.here(spot) then
				return false
			end
		end
	end
	return true
end

-- A quest behind one that can't be done yet isn't shown either.
local hidden: { [string]: boolean } = {}
local version = -1 -- of the map `hidden` was worked out for
local function possible(quest: Quest): boolean
	if version ~= Here.version then
		version = Here.version
		table.clear(hidden)
	end
	if hidden[quest.id] == nil then
		local ok = doable(quest)
		for _, id in quest.also or {} do
			ok = ok and possible(byId[id])
		end
		if quest.after then
			ok = ok and possible(byId[quest.after])
		end
		hidden[quest.id] = not ok
	end
	return not hidden[quest.id]
end

-- Whether the map there is now has everything for this quest and those before it.
function Quests.possible(id: string): boolean
	return Features.quests and byId[id] ~= nil and possible(byId[id])
end

function Quests.offered(trader: Trader): { Quest }
	local offered = {}
	for _, quest in if Features.quests then list else {} do
		if quest.trader == trader and possible(quest) then
			table.insert(offered, quest)
		end
	end
	return offered
end

function Quests.needed(task: Task): number
	return if task.kind == "kill" or task.kind == "extract" or task.kind == "give" then task.count else 1
end

-- Where a quest takes you: one place, several, or none in particular.
function Quests.where(quest: Quest): string
	local only: string? = nil
	for _, task in quest.tasks do
		local place: string? = nil
		if task.kind == "kill" then
			local zone = if task.zone then Zones.get(task.zone) else Zones.home(task.who)
			zone = zone or (task.from and Zones.get(task.from))
			place = zone and Here.name(zone.part)
		elseif task.kind == "extract" then
			local exit = task.exit and Extracts.get(task.exit)
			place = exit and exit.name
		elseif task.kind == "place" or task.kind == "photo" or task.kind == "fetch" then
			local spot = Spots.get(task.spot)
			place = spot and Here.name(spot.part)
		end
		if place and only and only ~= place then
			return "Several places"
		end
		only = only or place
	end
	return only or "Anywhere"
end

-- How much of a quest is done, 0 to 1: every task counts the same.
function Quests.share(progress: Progress, quest: Quest): number
	local taken = progress.quests[quest.id]
	if taken == nil then
		return 0
	elseif taken.done then
		return 1
	end
	local total = 0
	for i, task in quest.tasks do
		total += math.min(1, (taken.counts[i] or 0) / Quests.needed(task))
	end
	return total / #quest.tasks
end

-- The quests that still have to be finished before this one.
function Quests.before(progress: Progress, quest: Quest): { Quest }
	local needs: { Quest } = {}
	local ids = table.clone(quest.also or {})
	if quest.after then
		table.insert(ids, 1, quest.after)
	end
	for _, id in ids do
		local other = Quests.get(id)
		if other and not Quests.done(progress, id) then
			table.insert(needs, other)
		end
	end
	return needs
end

function Quests.status(progress: Progress, quest: Quest): Status
	local taken = progress.quests[quest.id]
	if taken == nil then
		local early = Quests.level(progress) < quest.level
		return if early
				or #Quests.before(progress, quest) > 0
				or not possible(quest)
			then "locked"
			else "open"
	elseif taken.done then
		return "done"
	end
	for i, task in quest.tasks do
		if (taken.counts[i] or 0) < Quests.needed(task) then
			return "active"
		end
	end
	return "ready"
end

-- Every taken quest that isn't over, in a fixed order.
function Quests.running(progress: Progress): { Quest }
	local running = {}
	for id, taken in if Features.quests then progress.quests else {} do
		local quest = Quests.get(id)
		if quest and not taken.done then
			table.insert(running, quest)
		end
	end
	table.sort(running, function(a: Quest, b: Quest): boolean
		return if a.level == b.level then a.id < b.id else a.level < b.level
	end)
	return running
end

-- Takes a quest on. Only today's daily quests can be taken.
function Quests.take(progress: Progress, id: string, unix: number): boolean
	local quest = byId[id]
	if not Features.quests then
		return false
	elseif quest == nil then
		for _, daily in Daily.offered(unix) do
			quest = if daily.id == id then daily else quest
		end
	end
	if quest == nil or Quests.status(progress, quest) ~= "open" then
		return false
	end
	progress.quests[id] = { counts = table.create(#quest.tasks, 0) }
	return true
end

local function counts(task: Task, event: Event): boolean
	if task.kind == "kill" and event.kind == "kill" then
		local who = task.who == event.who
			or (task.who == "enemy" and event.who ~= "player")
			or (
				task.who == "miner"
				and event.wearing ~= nil
				and string.find(event.wearing, Quests.MINER) ~= nil
			)
		local zone = task.zone and Zones.get(task.zone)
		local from = task.from and Zones.get(task.from)
		return who
			and (event.head or not task.head)
			and (task.with == nil or task.with == event.with)
			and (task.gun == nil or (event.gun ~= nil and Sorts.of(event.gun) == task.gun))
			and (task.far == nil or (event.far ~= nil and event.far >= task.far))
			and (task.near == nil or (event.far ~= nil and event.far <= task.near))
			and (not task.quiet or event.quiet == true)
			and (not task.night or event.night == true)
			and (zone == nil or Zones.holds(zone, event.at))
			and (from == nil or Zones.holds(from, event.from))
	elseif task.kind == "extract" and event.kind == "extract" then
		return task.exit == nil or task.exit == event.exit
	end
	return false
end

export type Step = { quest: Quest, task: number, count: number }

-- Something happened in a raid. Returns the tasks it moved on.
function Quests.count(progress: Progress, event: Event): { Step }
	local steps: { Step } = {}
	for _, quest in Quests.running(progress) do
		local taken = progress.quests[quest.id]
		for i, task in quest.tasks do
			local count = taken.counts[i] or 0
			if count < Quests.needed(task) and counts(task, event) then
				taken.counts[i] = count + 1
				table.insert(steps, { quest = quest, task = i, count = count + 1 })
			end
		end
	end
	return steps
end

-- Tasks that want something left or photographed at this spot.
function Quests.placing(progress: Progress, spot: string): { Step }
	local steps: { Step } = {}
	for _, quest in Quests.running(progress) do
		for i, task in quest.tasks do
			local count = progress.quests[quest.id].counts[i] or 0
			if (task.kind == "place" or task.kind == "photo") and task.spot == spot and count < 1 then
				table.insert(steps, { quest = quest, task = i, count = count })
			end
		end
	end
	return steps
end

-- Tasks whose thing lies at this spot and isn't picked up yet.
function Quests.finding(progress: Progress, spot: string): { Step }
	local steps: { Step } = {}
	for _, quest in Quests.running(progress) do
		for i, task in quest.tasks do
			local taken = progress.quests[quest.id]
			if
				task.kind == "fetch"
				and task.spot == spot
				and (taken.counts[i] or 0) < 1
				and not Quests.holds(progress, quest.id, i)
			then
				table.insert(steps, { quest = quest, task = i, count = 0 })
			end
		end
	end
	return steps
end

-- Whether they have the thing of this task on them.
function Quests.holds(progress: Progress, id: string, task: number): boolean
	local taken = progress.quests[id]
	return taken ~= nil and taken.held ~= nil and table.find(taken.held, task) ~= nil
end

function Quests.pick(progress: Progress, step: Step)
	local taken = progress.quests[step.quest.id]
	if taken and not Quests.holds(progress, step.quest.id, step.task) then
		taken.held = taken.held or {}
		table.insert(taken.held :: { number }, step.task)
	end
end

-- What has to be done in one raid starts again when it wasn't.
local function startOver(quest: Quest, counts: { number })
	for i, task in quest.tasks do
		if task.kind == "kill" and task.once and (counts[i] or 0) < task.count then
			counts[i] = 0
		end
	end
end

-- The raid is over: what they found counts once it is `out`, or is lost.
function Quests.home(progress: Progress, out: boolean): { Step }
	local steps: { Step } = {}
	for _, quest in Quests.running(progress) do
		local taken = progress.quests[quest.id]
		for _, i in if out then taken.held or {} else {} do
			local task = quest.tasks[i]
			if task and task.kind == "fetch" then
				taken.counts[i] = 1
				table.insert(steps, { quest = quest, task = i, count = 1 })
			end
		end
		taken.held = nil
		startOver(quest, taken.counts)
	end
	return steps
end

-- Half-used things don't count.
local function whole(item: Item): boolean
	return item.uses == nil or item.uses == Inventory.new(item.id, "").uses
end

local function special(slot: string): boolean
	return string.sub(slot, 1, 7) == "special"
end

local function sortOf(id: string): Types.Sort?
	local def = Items.get(id)
	if def == nil then
		return nil
	end
	return if def.goods
		then def.goods
		elseif def.medical then "medical"
		elseif def.food then "food"
		elseif def.key then "key"
		elseif def.melee then "melee"
		elseif def.magazine then "magazine"
		else nil
end

-- Whether this item would do for a task. What it was found in isn't looked at.
function Quests.wants(task: Task, item: Item): boolean
	if task.kind == "give" then
		local same = if task.any then sortOf(item.id) == task.any else item.id == task.item
		return same and whole(item)
	end
	return (task.kind == "place" and item.id == task.item)
		or (task.kind == "photo" and item.id == Quests.CAMERA)
end

-- What could be handed in for a task, things not found in a raid first. Only
-- loose things, also in a worn bag, and what is in the special slots: nothing
-- else is taken off a person or a gun.
local function fitting(root: Item, id: string, found: boolean, any: Types.Sort?): { Item }
	local fits: { Item } = {}
	local function right(item: Item): boolean
		local same = if any then sortOf(item.id) == any else item.id == id
		return same and whole(item) and (item.found or not found)
	end
	local function search(holder: Item)
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				local item = placed.item
				if right(item) then
					table.insert(fits, item)
				end
				search(item)
			end
		end
		local worn: { [string]: Item } = holder.parts or {}
		for slot, item in worn do
			if special(slot) and right(item) then
				table.insert(fits, item)
			end
			search(item)
		end
	end
	search(root)
	table.sort(fits, function(a: Item, b: Item): boolean
		local one, two = if a.found then 1 else 0, if b.found then 1 else 0
		if one ~= two then
			return one < two
		end
		-- Of many sorts of things the cheapest go first.
		one, two = (Items.get(a.id) :: Items.Def).price, (Items.get(b.id) :: Items.Def).price
		return if one == two then a.uid < b.uid else one < two
	end)
	return fits
end

-- Whether they can do this step now: carrying the thing to leave, or the
-- camera in a special slot, where a hand finds it.
function Quests.ready(person: Item, task: Task): boolean
	if task.kind == "place" then
		return Quests.has(person, task.item) > 0
	end
	for slot, item in person.parts or {} do
		if special(slot) and item.id == Quests.CAMERA then
			return true
		end
	end
	return false
end

-- Seconds it takes to leave something or to take a picture.
function Quests.takes(task: Task): number
	return if task.kind == "photo" then Spots.PHOTO else Spots.TIME
end

function Quests.has(root: Item, id: string, found: boolean?, any: Types.Sort?): number
	local total = 0
	for _, item in fitting(root, id, found == true, any) do
		total += Inventory.count(item)
	end
	return total
end

local function takeAway(root: Item, id: string, count: number, found: boolean, any: Types.Sort?): number
	local taken = 0
	for _, item in fitting(root, id, found, any) do
		local part = math.min(count - taken, Inventory.count(item))
		if part == Inventory.count(item) then
			Inventory.remove(root, item.uid)
		else
			item.count = Inventory.count(item) - part
		end
		taken += part
		if taken >= count then
			break
		end
	end
	return taken
end

-- Hands in whatever the stash has for this quest, also only a part of it.
-- Returns how many things went.
function Quests.give(progress: Progress, id: string, stash: Item, gunUid: string?): number
	local quest, taken = Quests.get(id), progress.quests[id]
	if not Features.quests or quest == nil or taken == nil or taken.done then
		return 0
	end
	local total = 0
	for i, task in quest.tasks do
		if task.kind == "give" then
			local count = taken.counts[i] or 0
			local part = 0
			if count < task.count then
				part = takeAway(stash, task.item, task.count - count, task.found == true, task.any)
			end
			taken.counts[i] = count + part
			total += part
		elseif task.kind == "build" and (taken.counts[i] or 0) < 1 then
			local gun = Orders.pick(task, stash, gunUid)
			if gun and Inventory.remove(stash, gun.uid) then
				taken.counts[i] = 1
				total += 1
			end
		end
	end
	return total
end

-- Leaves the item at the spot, or takes the picture. False when the person
-- doesn't have what it needs.
function Quests.place(progress: Progress, step: Step, person: Item): boolean
	local task = step.quest.tasks[step.task]
	local taken = progress.quests[step.quest.id]
	if taken == nil then
		return false
	elseif task.kind == "place" then
		if takeAway(person, task.item, 1, false) == 0 then
			return false
		end
	elseif task.kind ~= "photo" or not Quests.ready(person, task) then
		return false
	end
	taken.counts[step.task] = 1
	return true
end

-- The Marks for a quest. `more` is what the hideout adds.
function Quests.marks(quest: Quest, more: number?): number
	return math.floor(quest.reward.marks * (more or 1))
end

local function rewardItems(quest: Quest, newUid: () -> string, more: number?): { Item }
	local made: { Item } = {}
	local wanted = table.clone(quest.reward.items or {})
	if quest.reward.marks > 0 then
		table.insert(wanted, { id = "marks", count = Quests.marks(quest, more) })
	end
	for _, line in wanted do
		local def = Items.get(line.id)
		local stack = if def then def.stack else 1
		local left = line.count
		while left > 0 do
			local item = Inventory.new(line.id, newUid())
			if stack > 1 then
				item.count = math.min(left, stack)
			end
			left -= Inventory.count(item)
			table.insert(made, item)
		end
	end
	return made
end

-- Ends a quest and puts the reward in the stash. Everything or nothing.
function Quests.finish(
	progress: Progress,
	id: string,
	stash: Item,
	newUid: () -> string,
	more: number?
): ("not done" | "space")?
	local quest = Quests.get(id)
	if not Features.quests or quest == nil or Quests.status(progress, quest) ~= "ready" then
		return "not done"
	end
	-- Adding is worked out the same way each time, so what fits in a copy fits.
	local try = Inventory.copy(stash)
	for _, item in rewardItems(quest, newUid, more) do
		if Inventory.add(try, item) then
			return "space"
		end
	end
	for _, item in rewardItems(quest, newUid, more) do
		Inventory.add(stash, item)
	end
	progress.quests[id].done = true
	progress.xp += quest.reward.xp
	return nil
end

-- Forgets daily quests that are over, and quests that no longer exist. `raid`:
-- they are back in the middle of one, with what they picked up for a quest.
function Quests.tidy(progress: Progress, unix: number, raid: boolean?)
	for id, taken in table.clone(progress.quests) do
		local quest = Quests.get(id)
		if not raid then
			taken.held = nil -- from a raid that never ended
			if quest and not taken.done then
				startOver(quest, taken.counts)
			end
		end
		if quest == nil or Daily.expired(id, unix) then
			progress.quests[id] = nil
		end
	end
end

-- One and many. Those with a name of their own have only one word.
local WHO = {
	enemy = { "enemy", "enemies" },
	player = { "player", "players" },
	drifter = { "drifter", "drifters" },
	miner = { "miner", "miners" },
	guard = { "guard of the Foreman", "guards of the Foreman" },
	signalman = { "signalman", "signalmen" },
	deckhand = { "helper of the Ferryman", "helpers of the Ferryman" },
	cutter = { "cutter", "cutters" },
	lookout = { "lookout", "lookouts" },
	cordon = { "cordon soldier", "cordon soldiers" },
	foreman = { "the Foreman" },
	dispatcher = { "the Dispatcher" },
	nils = { "Nils Brandt" },
	arvid = { "Arvid Brandt" },
	ferryman = { "the Ferryman" },
	undertaker = { "the Undertaker" },
} :: { [string]: { string } }
Quests.who = WHO

local SORTS: { [Types.Sort]: string } = {
	medical = "any medicine",
	food = "anything to eat or drink",
	tool = "any tools or spare parts",
	valuable = "any valuables",
	key = "any key",
	melee = "any melee weapon",
	magazine = "any magazines",
}

-- A task in words, without how far it is.
function Quests.words(task: Task): string
	if task.kind == "kill" then
		local names = WHO[task.who]
		local text = if names[2]
			then `Kill {task.count} {names[if task.count == 1 then 1 else 2]}`
			elseif task.count == 1 then `Kill {names[1]}`
			else `Kill {names[1]} {task.count} times`
		if task.head then
			text ..= if task.count == 1 then " with a headshot" else " with headshots"
		end
		if task.with == "melee" then
			text ..= " with a melee weapon"
		elseif task.with == "blast" then
			text ..= " with grenades"
		end
		if task.gun then
			text ..= ` with a {Sorts.words[task.gun][1]}`
		end
		if task.far then
			text ..= ` from {task.far} meters or more`
		end
		if task.near then
			text ..= ` from {task.near} meters or less`
		end
		if task.quiet then
			text ..= " with a suppressor"
		end
		if task.night then
			text ..= " at night"
		end
		local zone = task.zone and Zones.get(task.zone)
		if zone then
			text ..= ` {zone.name}`
		end
		local from = task.from and Zones.get(task.from)
		if from then
			text ..= `, while you are {from.name}`
		end
		return if task.once then `{text}, all in one raid` else text
	elseif task.kind == "extract" then
		local exit = task.exit and Extracts.get(task.exit)
		local way = if exit then `Get out through the {exit.name}` else "Get out alive"
		return if task.count == 1
			then way
			elseif task.count == 2 then `{way} twice`
			else `{way} {task.count} times`
	end
	if task.kind == "photo" then
		local spot = Spots.get(task.spot)
		return `Take a picture {if spot then spot.name else ""}`
	elseif task.kind == "fetch" then
		local spot = Spots.get(task.spot)
		return `Find {task.name} {if spot then spot.name else ""}, and bring it back`
	elseif task.kind == "build" then
		return Orders.words(task)
	end
	local def = Items.get(task.item)
	local name = if def then def.name else task.item
	if task.kind == "place" then
		local spot = Spots.get(task.spot)
		return `{name}: leave it {if spot then spot.name else ""}`
	end
	if task.kind == "give" and task.any then
		name = SORTS[task.any]
	end
	return `Hand in: {name}{if task.found then ", found in a raid" else ""}`
end

return Quests
