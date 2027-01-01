--!strict
-- How thirty raids go for three sorts of players, without quests:
--   lune run tools/thirty [lives] [seed]
-- Who gets out, after how long and with how many kills is in tests/career (sorts), as
-- measured with pretend players.
local process = require("@lune/process")
local career = require("../tests/career")
local count, from = tonumber(process.args[1]) or 60, tonumber(process.args[2]) or 1
local RAIDS = 30

for _, name in { "new", "usual", "good" } do
	local lives: { any } = {}
	for seed = from, from + count - 1 do
		table.insert(lives, career.play(career.sorts[name], 14, seed))
	end
	local function at(share: number, get: (life: any) -> number): number
		local all = {}
		for _, life in lives do
			table.insert(all, get(life))
		end
		table.sort(all)
		return all[math.clamp(math.ceil(#all * share), 1, #all)]
	end
	print(`\n{name}: out of {RAIDS} raids {at(0.5, function(life)
		local outs = 0
		for i = 1, RAIDS do
			outs += if life.each[i].out then 1 else 0
		end
		return outs
	end)} times out`)
	print("  after raid, level, own money and things (unlucky, middle, lucky), put into the hideout")
	for _, i in { 1, 5, 10, 15, 20, 25, 30 } do
		local function worth(life: any): number
			return life.each[i].worth // 1000
		end
		print(string.format(
			"  %4d  %3d  %6dk %6dk %6dk  %6dk",
			i,
			at(0.5, function(life)
				return life.each[i].level
			end),
			at(0.2, worth),
			at(0.5, worth),
			at(0.8, worth),
			at(0.5, function(life)
				return life.each[i].built // 1000
			end)
		))
	end
	local function all(key: string): number
		local sum = 0
		for _, life in lives do
			sum += life.food[key] / life.raids
		end
		return sum / #lives * RAIDS
	end
	print(
		string.format(
			"  in thirty raids: %.1f meals for %d Marks, %.1f inside, %.1f raids ended low, %.1f found",
			all("meals"),
			all("paid"),
			all("inside"),
			all("low"),
			all("found")
		)
	)
	local broke = 0
	for _, life in lives do
		broke += life.broke / life.raids * RAIDS
	end
	print(string.format("  free gear again: %.1f times", broke / #lives))
end
