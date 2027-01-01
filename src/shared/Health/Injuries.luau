--!strict
-- What stays after a raid: injuries, hunger and thirst. They heal by themselves while time passes,
-- also when the player is away, or at once for a few Marks in the lobby.
local Body = require("./Body")
local Zones = require("./Zones")

type Zone = Zones.Zone

-- The one switch: false, and everybody goes into every raid healthy again.
local ON = true

export type Injury = { share: number, broken: boolean? } -- `share` of its health it has left

-- Saved with the player. Only what is hurt is in it.
export type State = {
	at: number, -- Unix time it was like this
	parts: { [Zone]: Injury },
	energy: number?, -- 0 to 100, nil is full
	water: number?,
}

local Injuries = {}

Injuries.FREE = 5 -- up to this level nothing stays
local SCRATCH = 0.9 -- a part with this much left heals on the way home
local DEAD = 0.7 -- what every part has after dying
local LEAST = 0.3 -- nobody goes home with less
local VITAL = 0.6 -- and nobody into a raid with less in the head or the chest
local HEALS = 0.02 -- of a part's health in a minute
local BONE = 30 * 60 -- seconds until a broken bone holds again
local PER_HEALTH = 10 -- Marks for a point of health
local PER_BONE = 800
local PER_NEED = 40 -- for a point of energy or water; half of what food costs in the shop
local RESTS = 3 -- points of either in a minute at home
Injuries.LOW = 60 -- below this it is worth a word, and a meal
local FED = 50 -- nobody goes into a raid with less

function Injuries.new(): State
	return { at = 0, parts = {} }
end

-- What is left of a raid. `body` is nil when they died.
function Injuries.after(body: Body.Body?, level: number, now: number): State
	local state: State = { at = now, parts = {} }
	if not ON or level <= Injuries.FREE then
		return state
	end
	state.energy = if body then body.energy else DEAD * 100
	state.water = if body then body.water else DEAD * 100
	for _, zone in Zones.list do
		local part = body and body.parts[zone]
		local share = if part then part.hp / Body.MAX[zone] else DEAD
		local broken = part ~= nil and part.broken
		if share < SCRATCH or broken then
			state.parts[zone] = { share = math.clamp(share, LEAST, 1), broken = if broken then true else nil }
		end
	end
	return state
end

-- How they are by now. `speed` is 1 without a medical room.
function Injuries.now(state: State, now: number, speed: number): State
	local passed = math.max(0, now - state.at) * speed
	local left: State = { at = now, parts = {} }
	if not ON then
		return left
	end
	local function rested(need: number?): number?
		local filled = (need or 100) + passed / 60 * RESTS
		return if filled < 100 then filled else nil
	end
	left.energy, left.water = rested(state.energy), rested(state.water)
	for zone, injury in state.parts do
		local share = math.min(1, injury.share + passed / 60 * HEALS)
		local broken = injury.broken and passed < BONE
		if share < 1 or broken then
			left.parts[zone] = { share = share, broken = if broken then true else nil }
		end
	end
	return left
end

local function hungry(state: State): boolean
	return (state.energy or 100) < Injuries.LOW
end

local function thirsty(state: State): boolean
	return (state.water or 100) < Injuries.LOW
end

-- Seconds until all of it has healed, for a state from `now`. A bone keeps its
-- own time, so this needs the state as it was saved.
function Injuries.left(state: State, now: number, speed: number): number
	local longest = 0
	if ON then
		for _, injury in state.parts do
			longest = math.max(longest, (1 - injury.share) / HEALS * 60, if injury.broken then BONE else 0)
		end
		for _, need in { state.energy or 100, state.water or 100 } do
			longest = math.max(longest, (Injuries.LOW - need) / RESTS * 60)
		end
	end
	return math.max(0, longest / speed - math.max(0, now - state.at))
end

-- Marks to have one part treated at once, or everything. 0 when there is nothing.
function Injuries.price(state: State, only: Zone?): number
	local price = 0
	for zone, injury in state.parts do
		if only == nil or zone == only then
			local part = (1 - injury.share) * Body.MAX[zone] * PER_HEALTH
			part += if injury.broken then PER_BONE else 0
			price += math.ceil(part / 10) * 10 -- each by itself, so they add up
		end
	end
	-- A meal comes with all of it, but nobody pays for a little appetite alone.
	if only == nil and (price > 0 or hungry(state) or thirsty(state)) then
		local need = (200 - (state.energy or 100) - (state.water or 100)) * PER_NEED
		price += math.ceil(need / 10) * 10
	end
	return price
end

-- The body somebody starts a raid with.
function Injuries.body(state: State): Body.Body
	local body = Body.new()
	for zone, injury in state.parts do
		local part = body.parts[zone]
		part.hp = part.max * (if Zones.vital[zone] then math.max(injury.share, VITAL) else injury.share)
		part.broken = injury.broken == true
	end
	body.energy = math.max(FED, state.energy or 100)
	body.water = math.max(FED, state.water or 100)
	return body
end

-- In words, the worst first.
function Injuries.words(state: State): { string }
	local hurt: { Zone } = {}
	for _, zone in Zones.list do
		if state.parts[zone] then
			table.insert(hurt, zone)
		end
	end
	local function badness(zone: Zone): number
		local injury = state.parts[zone]
		return 1
			- injury.share
			+ (if injury.broken then 1 else 0)
			- table.find(Zones.list, zone) :: number * 0.001
	end
	table.sort(hurt, function(a, b)
		return badness(a) > badness(b)
	end)
	local lines = {}
	for _, zone in hurt do
		local injury = state.parts[zone]
		local health = `{math.floor(injury.share * 100)}%`
		table.insert(lines, `{Zones.name[zone]} {if injury.broken then `broken, {health}` else health}`)
	end
	if thirsty(state) then
		table.insert(lines, "Thirsty")
	end
	if hungry(state) then
		table.insert(lines, "Hungry")
	end
	return lines
end

return Injuries
