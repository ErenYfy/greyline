--!strict
-- Prints how the first hours go for three sorts of players:
--   lune run tools/career [lives] [hours]
local process = require("@lune/process")
local career = require("../tests/career")

local count = tonumber(process.args[1]) or 30
local hours = tonumber(process.args[2]) or 10

local function number(value: number): string
	return string.format("%9d", math.floor(value + 0.5))
end

for _, name in { "new", "usual", "good" } do
	local lives = {}
	for seed = 1, count do
		table.insert(lives, career.play(career.sorts[name], hours, seed))
	end
	local function middle(get: (life: career.Life) -> number): string
		return number(career.middle(lives, get))
	end
	print(
		`\n{name}: hour, level, everything owned, Marks, quests done, quests open, hideout levels, trust with the four`
	)
	for hour = 1, hours do
		local line = `{string.format("%4d", hour)}`
		for _, key in { "level", "worth", "marks", "quests", "open", "rooms" } do
			line ..= middle(function(life)
				return (life.hours[hour] :: any)[key]
			end)
		end
		for _, trader in { "quartermaster", "ilse", "tinker", "broker" } do
			line ..= middle(function(life)
				return life.hours[hour].trust[trader]
			end)
		end
		print(line)
	end
	local slow: { [string]: number } = {}
	for _, life in lives do
		for id in life.slow do
			slow[id] = (slow[id] or 0) + 1
		end
	end
	local words = {}
	for id, times in slow do
		if times >= count * 0.25 then
			table.insert(words, `{id} {times}`)
		end
	end
	table.sort(words)
	for _, line in
		{
			{
				"Marks for the hideout",
				function(l: any)
					return l.built
				end,
			},
			{
				"raids",
				function(l: any)
					return l.raids
				end,
			},
			{
				"got out",
				function(l: any)
					return l.outs
				end,
			},
			{
				"free gear again",
				function(l: any)
					return l.broke
				end,
			},
			{
				"minutes without anything new",
				function(l: any)
					return l.dry
				end,
			},
			{
				"raids without a quest",
				function(l: any)
					return l.idle
				end,
			},
			{
				"Marks from quests",
				function(l: any)
					return l.earned.quests
				end,
			},
			{
				"Marks from loot",
				function(l: any)
					return l.earned.loot
				end,
			},
			{
				"Marks spent",
				function(l: any)
					return l.spent
				end,
			},
			{
				"experience from quests",
				function(l: any)
					return l.xp.quests
				end,
			},
			{
				"experience from raids",
				function(l: any)
					return l.xp.raids
				end,
			},
		} :: { any }
	do
		print(`{middle(line[2])}  {line[1]}`)
	end
	print(`  quests that often take more than ten raids: {table.concat(words, ", ")}`)
end
