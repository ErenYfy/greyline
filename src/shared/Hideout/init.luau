--!strict
-- The rules of the hideout: building rooms, making things, power. Pure, so the
-- page shows exactly what the server will do.
--
-- Nothing runs in the background. Everything is worked out from the clock when
-- somebody looks, so it goes on while the player is in a raid or away.
local Features = require("./Features")
local Deals = require("./Traders/Deals")
local Inventory = require("./Inventory")
local Items = require("./Items")
local Skills = require("./Progress/Skills")
local Rooms = require("@self/Rooms")
local There = require("./Items/There")
local Traders = require("./Traders")

type Item = Items.Item
export type Room = Rooms.Room
export type Step = Rooms.Step
export type Recipe = Rooms.Recipe

-- Saved with the player.
export type State = {
	rooms: { [string]: number }, -- level by room; missing is not built
	work: { [string]: number }, -- rooms being built: when they're ready, Unix time
	jobs: { [string]: Job }, -- by room
	power: { on: boolean, left: number, at: number }, -- seconds of fuel, true at this time
	made: { [string]: number }, -- by room, waiting there; whole ones can be taken
	-- For Extras:
	gym: { day: number, count: number }, -- workouts on that day
	shown: { string }, -- trophies on the wall
	guns: { Item }, -- on the gun wall
	stands: { { [string]: Item } }, -- a set of gear on each, by slot
}

export type Job = {
	recipe: string, -- or an errand, or a skill in the gym
	ready: number, -- as things are now: power that goes on or off changes it
	work: number?, -- seconds left without power, true at the time in `power`
	took: number?, -- seconds, when it is no recipe
	brings: { Rooms.Need }?, -- picked already; the player isn't told
}

-- The player, for upgrades that ask for more than things and money. Without
-- it those are not looked at.
export type Who = {
	skills: Skills.Saved,
	trust: (trader: string) -> number, -- 1 to 4
}

local Hideout = {}

Hideout.list = Rooms.list
Hideout.recipes = Rooms.recipes
Hideout.FUEL = "fuel_canister"
local HOUR = 3600
local LASTS = { 20 * HOUR, 30 * HOUR, 45 * HOUR } -- one canister, by generator level
local FASTER = { 0.85, 0.75, 0.65 } -- time a job takes while the power is on
local TANK = 3 -- canisters

local rooms: { [string]: Room } = {}
for _, room in Rooms.list do
	rooms[room.id] = room
end
local recipes: { [string]: Recipe } = {}
for _, recipe in Rooms.recipes do
	assert(recipes[recipe.id] == nil, `recipe {recipe.id} is listed twice`)
	recipes[recipe.id] = recipe
end

-- What can be made in this room, without what nobody needs now.
function Hideout.makes(room: string): { Recipe }
	local list: { Recipe } = {}
	for _, recipe in Rooms.recipes do
		local def = Items.get(recipe.gives.id)
		if recipe.room == room and def and There.is(def) then
			table.insert(list, recipe)
		end
	end
	return list
end

function Hideout.new(): State
	return {
		rooms = {},
		work = {},
		jobs = {},
		power = { on = false, left = 0, at = 0 },
		made = {},
		gym = { day = 0, count = 0 },
		shown = {},
		guns = {},
		stands = {},
	}
end

function Hideout.room(id: string): Room?
	return rooms[id]
end

function Hideout.recipe(id: string): Recipe?
	return recipes[id]
end

function Hideout.level(state: State, id: string): number
	return state.rooms[id] or (if id == "stash" then 1 else 0)
end

-- What it takes to get to the next level, or nil at the highest.
function Hideout.next(state: State, id: string): Step?
	local room = rooms[id]
	return if room then room.steps[Hideout.level(state, id) + 1] else nil
end

local TROPHY = 0.02 -- each kind on the wall, for the skills with guns

-- What the hideout does for its owner: a multiplier, 1 when it does nothing.
function Hideout.help(state: State, what: Rooms.Help): number
	local help = if what == "train_guns" then 1 + TROPHY * #state.shown else 1
	for _, room in Rooms.list do
		local steps = if room.helps then room.helps[what] else nil
		if steps then
			help *= steps[Hideout.level(state, room.id)] or 1
		end
	end
	return help
end

-- The same in words for one room at a level: "Drifter runs 5% sooner".
function Hideout.words(id: string, level: number): { string }
	local room, words = rooms[id], {}
	for help, steps in if room then room.helps or {} else {} do
		local by = steps[level]
		if by and by ~= 1 and (help ~= "reward" or Features.quests) then
			local share = if help == "fuel" then 1 / by - 1 else math.abs(by - 1)
			local percent = `{math.floor(share * 100 + 0.5)}%`
			table.insert(words, (string.gsub(Rooms.WORDS[help], "%%", (string.gsub(percent, "%%", "%%%%")))))
		end
	end
	if id == "generator" and FASTER[level] then
		table.insert(
			words,
			`With power things get made {math.floor((1 - FASTER[level]) * 100 + 0.5)}% faster`
		)
	end
	table.sort(words)
	return words
end

-- Seconds until the power goes out.
function Hideout.lasts(state: State): number
	return state.power.left / Hideout.help(state, "fuel")
end

-- Seconds until something is made that takes `work` seconds without power. When
-- the fuel runs out before, the rest goes at the usual speed.
local function takes(state: State, work: number): number
	local faster = FASTER[Hideout.level(state, "generator")]
	if not state.power.on or faster == nil then
		return math.ceil(work)
	end
	local lasts = Hideout.lasts(state)
	return math.ceil(if work * faster <= lasts then work * faster else work - lasts / faster + lasts)
end

-- After a change of the power: when everything will be ready now.
local function retime(state: State)
	for _, job in state.jobs do
		if job.work and job.work > 0 then
			job.ready = state.power.at + takes(state, job.work)
		end
	end
end

-- Burns the fuel, fills the rooms and goes on with the jobs up to now.
function Hideout.pass(state: State, now: number)
	local power = state.power
	local ran = if power.on then math.clamp(now - power.at, 0, Hideout.lasts(state)) else 0
	local done = math.max(0, now - power.at) - ran + ran / (FASTER[Hideout.level(state, "generator")] or 1)
	for _, job in state.jobs do
		if job.work then
			job.work = if now >= job.ready then 0 else math.max(0, job.work - done)
		end
	end
	power.at = now
	power.left = math.max(0, power.left - ran * Hideout.help(state, "fuel"))
	power.on = power.on and power.left > 0.5
	for _, room in Rooms.list do
		local makes, level = room.makes, Hideout.level(state, room.id)
		if makes and level > 0 then
			local had = state.made[room.id] or 0
			-- What was full stays full, also when the level went up.
			state.made[room.id] = math.max(had, math.min(makes.most[level], had + ran / makes.every[level]))
		end
	end
end

-- The same state at another time, for showing it.
function Hideout.at(state: State, now: number): State
	local copy = table.clone(state)
	copy.power, copy.made, copy.jobs = table.clone(state.power), table.clone(state.made), {}
	for id, job in state.jobs do
		copy.jobs[id] = table.clone(job)
	end
	Hideout.pass(copy, now)
	return copy
end

-- The rooms where finished things wait, not those that were built: each of these is
-- opened by itself, to see what is new.
function Hideout.finished(state: State, now: number): { string }
	local list: { string } = {}
	for _, room in Hideout.list do
		if state.work[room.id] == nil and Hideout.ready(state, room.id, now) then
			table.insert(list, room.id)
		end
	end
	return list
end

-- Whether a click would bring something: a new level, or things to take out.
function Hideout.ready(state: State, id: string, now: number): boolean
	local work, job = state.work[id], state.jobs[id]
	if work or job then
		return now >= (work or (job :: any).ready)
	end
	return rooms[id].makes ~= nil and (state.made[id] or 0) >= 1
end

-- Whether another canister goes into the tank.
function Hideout.fits(state: State): boolean
	local level = Hideout.level(state, "generator")
	return level > 0 and state.power.left <= LASTS[level] * (TANK - 1)
end

-- What the stash lacks comes from what `person` carries, if they are given.
local function pay(stash: Item, needs: { Rooms.Need }, person: Item?): boolean
	for _, need in needs do
		if Deals.has(stash, need.id) + Deals.carries(person, need.id) < need.count then
			return false
		end
	end
	for _, need in needs do
		local there = math.min(need.count, Deals.has(stash, need.id))
		assert(Deals.pay(stash, need.id, there), need.id)
		if person and there < need.count then
			assert(Deals.hand(person, need.id, need.count - there), need.id)
		end
	end
	return true
end

-- Everything below changes the state and the stash, or returns why it can't.

export type Ask = { text: string, met: boolean, room: string? }

-- What has to be there before the next level: other stations, skills, trust.
-- Always in the same order.
function Hideout.asks(state: State, id: string, who: Who?): { Ask }
	local asks: { Ask } = {}
	local step = Hideout.next(state, id)
	if step == nil then
		return asks
	end
	for _, room in Rooms.list do
		local level = if step.rooms then step.rooms[room.id] else nil
		if level then
			table.insert(asks, {
				text = `{room.name} level {level}`,
				met = Hideout.level(state, room.id) >= level,
				room = room.id,
			})
		end
	end
	for _, skill in Skills.list do
		local level = if step.skills then step.skills[skill.id] else nil
		if level then
			table.insert(asks, {
				text = `{skill.name} level {level}`,
				met = who == nil or Skills.level(who.skills, skill.id) >= level,
			})
		end
	end
	for _, trader in Traders.list do
		local level = if step.trust then step.trust[trader.id] else nil
		if level then
			table.insert(asks, {
				text = if Features.quests
					then `trust level {level} with {trader.name}`
					else `level {level} with {trader.name}`,
				met = who == nil or who.trust(trader.id) >= level,
			})
		end
	end
	return asks
end

-- Why the next level can't be built, not looking at what it costs.
function Hideout.blocked(state: State, id: string, who: Who?): string?
	local step = Hideout.next(state, id)
	if step == nil then
		return "This is the highest level"
	elseif state.work[id] then
		return "Already being built"
	elseif state.jobs[id] then
		return "Take out what is being made first"
	end
	for _, ask in Hideout.asks(state, id, who) do
		if not ask.met then
			return `Needs {ask.text}`
		end
	end
	return nil
end

-- Somebody just home can build with what is still in their bags (`person`).
function Hideout.build(state: State, stash: Item, id: string, now: number, who: Who?, person: Item?): string?
	local step, why = Hideout.next(state, id), Hideout.blocked(state, id, who)
	if step == nil or why then
		return why or "This is the highest level"
	end
	local needs = table.clone(step.goods)
	table.insert(needs, { id = "marks", count = step.marks })
	if not pay(stash, needs, person) then
		return "Something is missing"
	end
	state.work[id] = now + step.time
	return nil
end

function Hideout.finish(state: State, stash: Item, id: string, now: number): string?
	local ready = state.work[id]
	if ready == nil or now < ready then
		return "Not ready yet"
	end
	Hideout.pass(state, now) -- up to now it ran at the old level
	state.work[id] = nil
	local level = Hideout.level(state, id) + 1
	state.rooms[id] = level
	if id == "stash" then
		stash.id = Hideout.stash(level)
	end
	retime(state)
	return nil
end

-- The root (see Inventory/Roots) of a stash at this level.
function Hideout.stash(level: number): string
	return if level > 1 then `@stash_{level}` else "@stash"
end

-- How long it takes when it is started now and nobody touches the power.
function Hideout.time(state: State, recipe: Recipe): number
	return takes(state, recipe.time * Hideout.help(state, "work"))
end

-- How far a job is, 0 to 1.
function Hideout.share(state: State, job: Job, now: number): number
	local recipe = recipes[job.recipe]
	if now >= job.ready then
		return 1
	elseif recipe and job.work then
		return math.clamp(1 - job.work / (recipe.time * Hideout.help(state, "work")), 0, 1)
	end
	local took = job.took or (if recipe then recipe.time else 1)
	return math.clamp(1 - (job.ready - now) / math.max(1, took), 0, 1)
end

function Hideout.make(state: State, stash: Item, recipeId: string, now: number, person: Item?): string?
	local recipe = recipes[recipeId]
	if recipe == nil then
		return "Nobody knows how to make this"
	elseif Hideout.level(state, recipe.room) < recipe.level then
		return `Needs level {recipe.level}`
	elseif state.work[recipe.room] then
		return "This room is being built"
	elseif state.jobs[recipe.room] then
		return "Something is being made already"
	end
	Hideout.pass(state, now)
	if not pay(stash, recipe.needs, person) then
		return "Something is missing"
	end
	state.jobs[recipe.room] = {
		recipe = recipeId,
		ready = now + Hideout.time(state, recipe),
		work = recipe.time * Hideout.help(state, "work"),
	}
	return nil
end

-- Takes out what a room has made, by itself or as a job.
function Hideout.collect(
	state: State,
	stash: Item,
	id: string,
	now: number,
	newUid: Inventory.NewUid
): string?
	local room, job = rooms[id], state.jobs[id]
	if room == nil then
		return "Nothing here"
	elseif job then
		local recipe = recipes[job.recipe]
		if now < job.ready then
			return "Not ready yet"
		end
		local brings = job.brings or {}
		while #brings > 0 do -- one by one, what doesn't fit waits
			local exists = Items.get(brings[1].id) ~= nil -- may be gone from the game
			if exists and not Deals.receive(stash, brings[1].id, brings[1].count, newUid) then
				return "Make room in your stash for the rest"
			end
			table.remove(brings, 1)
		end
		if recipe and not Deals.receive(stash, recipe.gives.id, recipe.gives.count, newUid) then
			return "Make room in your stash first"
		end
		state.jobs[id] = nil
		return nil
	end
	Hideout.pass(state, now)
	local count = math.floor((state.made[id] or 0) + 1e-6)
	if room.makes == nil or count < 1 then
		return "Nothing here yet"
	elseif not Deals.receive(stash, room.makes.id, count, newUid) then
		return "Make room in your stash first"
	end
	state.made[id] = math.max(0, state.made[id] - count)
	return nil
end

function Hideout.fuel(state: State, stash: Item, now: number, person: Item?): string?
	local level = Hideout.level(state, "generator")
	if level == 0 then
		return "Build the generator first"
	end
	Hideout.pass(state, now)
	if not Hideout.fits(state) then
		return "The tank is full"
	elseif not pay(stash, { { id = Hideout.FUEL, count = 1 } }, person) then
		return "You have no fuel canister"
	end
	state.power.left += LASTS[level]
	retime(state)
	return nil
end

function Hideout.switch(state: State, now: number): string?
	Hideout.pass(state, now)
	if not state.power.on and state.power.left <= 0 then
		return "No fuel"
	end
	state.power.on = not state.power.on
	retime(state)
	return nil
end

return Hideout
