--!strict
-- The first ten hours of a new player, played through many times. The bounds
-- are wide: they are there to notice when a new price, item or quest turns the
-- start into a wall or a gift. See what it looks like with tools/career.
local career = require("./career")
local harness = require("./harness")

local LIVES = 36 -- with 12 the middle still swings by ten minutes
local HOURS = 10

-- As the game is now, without quests.
local alone: { [string]: { career.Life } } = {}
for name, sort in career.sorts do
	alone[name] = {}
	for seed = 1, LIVES // 2 do
		table.insert(alone[name], career.play(sort, HOURS, seed))
	end
end

harness.shared("Features").quests = true
local lives: { [string]: { career.Life } } = {}
for name, sort in career.sorts do
	lives[name] = {}
	for seed = 1, LIVES do
		table.insert(lives[name], career.play(sort, HOURS, seed))
	end
end

local function middle(name: string, get: (life: career.Life) -> number): number
	return career.middle(lives[name], get)
end

local function within(what: string, value: number, low: number, high: number)
	assert(value >= low and value <= high, `{what}: {value}, wanted {low} to {high}`)
end

return {
	["without quests levels and traders come about as fast"] = function()
		for name, bounds in { new = { 11, 20 }, usual = { 14, 24 }, good = { 16, 27 } } do
			local function at(hour: number, get: (hour: career.Hour) -> number): number
				return career.middle(alone[name], function(life)
					return get(life.hours[hour])
				end)
			end
			local function level(hour: career.Hour): number
				return hour.level
			end
			within(`{name}, level after two hours`, at(2, level), 4, 11)
			within(`{name}, level after ten`, at(HOURS, level), bounds[1], bounds[2])
			within(
				`{name}, everything owned`,
				at(HOURS, function(hour)
					return hour.worth
				end),
				60000, -- a good evening more or less
				900000
			)
			within(
				`{name}, hideout`,
				at(HOURS, function(hour)
					return hour.rooms
				end),
				8,
				32 -- the good one; the blocked tunnel added levels to build
			)
			for _, trader in { "quartermaster", "ilse", "tinker", "broker" } do
				within(
					`{name}, {trader}`,
					at(HOURS, function(hour)
						return hour.trust[trader]
					end),
					2,
					4
				)
			end
		end
	end,
	["nobody is stuck, and nobody is through after ten hours"] = function()
		-- With what was measured in raids (sorts) people fight more than first thought.
		for name, bounds in { new = { 11, 22 }, usual = { 14, 25 }, good = { 16, 28 } } do
			within(
				`{name}, level`,
				middle(name, function(life)
					return life.hours[HOURS].level
				end),
				bounds[1],
				bounds[2]
			)
		end
		within(
			"quests of a new player",
			middle("new", function(life)
				return life.hours[HOURS].quests
			end),
			15,
			65 -- of nearly a hundred; slower again when quests come back (Features)
		)
	end,
	["the hideout grows from the first hours on, and is far from done after ten"] = function()
		for name, most in { new = 28, usual = 34, good = 40 } do
			local function rooms(hour: number): number
				return middle(name, function(life)
					return life.hours[hour].rooms
				end)
			end
			within(`{name}, levels after two hours`, rooms(2), 1, 12)
			within(`{name}, levels after ten hours`, rooms(HOURS), 12, most)
		end
	end,
	["the first two hours bring a new level and some quests"] = function()
		for name in career.sorts do
			within(
				`{name}, level`,
				middle(name, function(life)
					return life.hours[2].level
				end),
				4,
				11
			)
			within(
				`{name}, quests`,
				middle(name, function(life)
					return life.hours[2].quests
				end),
				3,
				20
			)
		end
	end,
	["it never takes much more than an hour until something new"] = function()
		for name in career.sorts do
			within(
				name,
				middle(name, function(life)
					return life.dry
				end),
				0,
				80
			)
		end
	end,
	["there is always a quest to do"] = function()
		for name in career.sorts do
			within(
				name,
				middle(name, function(life)
					return life.idle
				end),
				0,
				1
			)
		end
	end,
	["losing hurts but doesn't ruin, winning doesn't make rich at once"] = function()
		within(
			"new",
			middle("new", function(life)
				return life.hours[HOURS].worth
			end),
			100000,
			900000
		)
		within(
			"good",
			middle("good", function(life)
				return life.hours[HOURS].worth
			end),
			600000,
			3500000
		)
	end,
	["every trader warms up to you, and no one gives all at once"] = function()
		for name in career.sorts do
			for _, trader in { "quartermaster", "ilse", "tinker", "broker" } do
				within(
					`{name}, {trader}`,
					middle(name, function(life)
						return life.hours[HOURS].trust[trader]
					end),
					2,
					4
				)
				within(
					`{name}, {trader}, early`,
					middle(name, function(life)
						return life.hours[3].trust[trader]
					end),
					1,
					if name == "good" then 3 else 2
				)
			end
		end
	end,
}
