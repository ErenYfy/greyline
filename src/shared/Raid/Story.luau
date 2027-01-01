--!strict
-- How somebody died: who did it, with what, how far away, from where, and where
-- the two of them hit each other. The server writes down every blow between
-- people and tells only the one who died.
local Kinds = require("../Ai/Kinds")
local Zones = require("../Health/Zones")

export type Hits = { [Zones.Zone]: number }

export type Tale = {
	name: string,
	level: number?, -- of a player who goes in with their own soldier
	weapon: string?,
	metres: number,
	from: string, -- "Behind you, north-east"
	at: Vector3, -- and exactly there
	you: Hits, -- where they hit you
	them: Hits, -- where you hit them
	others: number, -- hits on you by anybody else
}

-- One blow. The positions are of the two bodies at that moment.
export type Blow = {
	name: string, -- who struck
	level: number?,
	weapon: string?,
	from: Vector3,
	at: Vector3,
	facing: Vector3, -- where the one who was hit looked
}

type Pair = { hits: Hits, times: { [Zones.Zone]: number }, last: Blow }
-- By who was hit, then by who did it. Both are characters.
export type Log = { [any]: { [any]: Pair } }

local Story = {}

Story.METRE = 3.57 -- studs

local ONE = 0.05 -- seconds: pellets and fragments landing together are one hit
local HIGHER = 9 -- studs up or down that are worth a word
local STEEP = 0.12 -- and how steep it has to be at least
local WINDS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

function Story.new(): Log
	return setmetatable({}, { __mode = "k" }) :: any
end

-- What their soldier is called, or they themselves until it has a name.
function Story.player(player: Player): string
	local name = player:GetAttribute("SoldierName")
	return if type(name) == "string" and name ~= "" then name else player.DisplayName
end

-- "drifter" is one of many, "the Foreman" and "Nils Brandt" there is only one of.
function Story.enemy(kind: unknown): string
	local def = if type(kind) == "string" then Kinds.get(kind) else nil
	local name = if def then def.name else "drifter"
	if string.match(name, "^%u") then
		return name
	elseif string.sub(name, 1, 4) == "the " then
		return `The {string.sub(name, 5)}`
	end
	return `{if string.match(name, "^[aeiou]") then "An" else "A"} {name}`
end

function Story.note(log: Log, victim: any, by: any, zone: Zones.Zone, blow: Blow, now: number)
	local pairs = log[victim] or setmetatable({}, { __mode = "k" }) :: any
	log[victim] = pairs
	local pair: Pair = pairs[by] or { hits = {}, times = {}, last = blow }
	pairs[by] = pair
	pair.last = blow
	if now - (pair.times[zone] or -math.huge) > ONE then
		pair.hits[zone] = (pair.hits[zone] or 0) + 1
	end
	pair.times[zone] = now
end

-- Where something is, seen by someone at `at` who looks along `facing`. North is -Z.
function Story.from(from: Vector3, at: Vector3, facing: Vector3): string
	local way = from - at
	local flat = math.sqrt(way.X * way.X + way.Z * way.Z)
	local words = {}
	if flat > 1 then
		local turn = math.atan2(way.X, -way.Z) - math.atan2(facing.X, -facing.Z)
		local side = math.floor(turn / (math.pi / 2) + 0.5) % 4
		table.insert(words, ({ "In front of you", "On your right", "Behind you", "On your left" })[side + 1])
		local wind = math.floor(math.atan2(way.X, -way.Z) / (math.pi / 4) + 0.5) % 8
		table.insert(words, WINDS[wind + 1])
	end
	if math.abs(way.Y) > HIGHER and math.abs(way.Y) > flat * STEEP then
		table.insert(words, if way.Y > 0 then "from above" else "from below")
	end
	return if #words == 0 then "Right next to you" else table.concat(words, ", ")
end

-- What `victim` gets to know about `by`, or nil when they never touched them.
function Story.tell(log: Log, victim: any, by: any): Tale?
	local mine = log[victim]
	local pair = mine and mine[by]
	if pair == nil or by == victim then
		return nil
	end
	local others = 0
	for who, other in mine do
		if who ~= by and who ~= victim then
			for _, count in other.hits do
				others += count
			end
		end
	end
	local back = log[by] and log[by][victim]
	local last = pair.last
	return {
		name = last.name,
		level = last.level,
		weapon = last.weapon,
		metres = math.floor((last.from - last.at).Magnitude / Story.METRE + 0.5),
		from = Story.from(last.from, last.at, last.facing),
		at = last.from,
		you = table.clone(pair.hits),
		them = if back then table.clone(back.hits) else {},
		others = others,
	}
end

return Story
