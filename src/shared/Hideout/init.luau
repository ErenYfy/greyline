--!strict
-- The rules of the hideout: building rooms, making things, power. Pure, so the
-- page shows exactly what the server will do.
--
-- Nothing runs in the background. Everything is worked out from the clock when
-- somebody looks, so it goes on while the player is in a raid or away.
local Deals = require("./Traders/Deals")
local Inventory = require("./Inventory")
local Items = require("./Items")
local Rooms = require("@self/Rooms")

type Item = Items.Item
export type Room = Rooms.Room
export type Step = Rooms.Step
export type Recipe = Rooms.Recipe

-- Saved with the player.
export type State = {
	rooms: { [string]: number }, -- level by room; missing is not built
	work: { [string]: number }, -- rooms being built: when they're ready, Unix time
	jobs: { [string]: { recipe: string, ready: number } }, -- by room
	power: { on: boolean, left: number, at: number }, -- seconds of fuel, true at this time
	made: { [string]: number }, -- by room, waiting there; whole ones can be taken
}

local Hideout = {}

Hideout.list = Rooms.list
Hideout.recipes = Rooms.recipes
Hideout.FUEL = "fuel_canister"
local HOUR = 3600
local LASTS = { 20 * HOUR, 30 * HOUR, 45 * HOUR } -- one canister, by generator level
local FASTER = { 0.85, 0.75, 0.65 } -- time a job takes with the power on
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

function Hideout.new(): State
	return { rooms = {}, work = {}, jobs = {}, power = { on = false, left = 0, at = 0 }, made = {} }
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

-- Burns the fuel and fills the rooms up to now.
function Hideout.pass(state: State, now: number)
	local power = state.power
	local ran = if power.on then math.clamp(now - power.at, 0, power.left) else 0
	power.at = now
	power.left -= ran
	power.on = power.on and power.left > 0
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
	copy.power, copy.made = table.clone(state.power), table.clone(state.made)
	Hideout.pass(copy, now)
	return copy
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

local function pay(stash: Item, needs: { Rooms.Need }): boolean
	for _, need in needs do
		if Deals.has(stash, need.id) < need.count then
			return false
		end
	end
	for _, need in needs do
		assert(Deals.pay(stash, need.id, need.count), need.id)
	end
	return true
end

-- Everything below changes the state and the stash, or returns why it can't.

-- Why the next level can't be built, not looking at what it costs.
function Hideout.blocked(state: State, id: string): string?
	local step = Hideout.next(state, id)
	if step == nil then
		return "This is the highest level"
	elseif state.work[id] then
		return "Already being built"
	elseif state.jobs[id] then
		return "Take out what is being made first"
	end
	for _, room in Rooms.list do -- in this order, so the text is always the same
		local level = if step.rooms then step.rooms[room.id] else nil
		if level and Hideout.level(state, room.id) < level then
			return `Needs {room.name} level {level}`
		end
	end
	return nil
end

function Hideout.build(state: State, stash: Item, id: string, now: number): string?
	local step, why = Hideout.next(state, id), Hideout.blocked(state, id)
	if step == nil or why then
		return why or "This is the highest level"
	end
	local needs = table.clone(step.goods)
	table.insert(needs, { id = "marks", count = step.marks })
	if not pay(stash, needs) then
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
	return nil
end

-- The root (see Inventory/Roots) of a stash at this level.
function Hideout.stash(level: number): string
	return if level > 1 then `@stash_{level}` else "@stash"
end

function Hideout.time(state: State, recipe: Recipe): number
	local level = Hideout.level(state, "generator")
	return if state.power.on and level > 0 then math.ceil(recipe.time * FASTER[level]) else recipe.time
end

function Hideout.make(state: State, stash: Item, recipeId: string, now: number): string?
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
	if not pay(stash, recipe.needs) then
		return "Something is missing"
	end
	state.jobs[recipe.room] = { recipe = recipeId, ready = now + Hideout.time(state, recipe) }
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
		elseif recipe and not Deals.receive(stash, recipe.gives.id, recipe.gives.count, newUid) then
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

function Hideout.fuel(state: State, stash: Item, now: number): string?
	local level = Hideout.level(state, "generator")
	if level == 0 then
		return "Build the generator first"
	end
	Hideout.pass(state, now)
	if not Hideout.fits(state) then
		return "The tank is full"
	elseif not Deals.pay(stash, Hideout.FUEL, 1) then
		return "You have no fuel canister"
	end
	state.power.left += LASTS[level]
	return nil
end

function Hideout.switch(state: State, now: number): string?
	Hideout.pass(state, now)
	if not state.power.on and state.power.left <= 0 then
		return "No fuel"
	end
	state.power.on = not state.power.on
	return nil
end

return Hideout
