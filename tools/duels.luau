--!strict
-- Prints how much time a player has against one enemy: from being seen to the
-- first shot, and from the first shot to being dead when they never shoot back.
-- "Quick" is how many of them die within a second of the first shot.
--   lune run tools/duels [kind] [times]
local process = require("@lune/process")
local fights = require("../tests/fights")

local kind = process.args[1] or "drifter"
local times = tonumber(process.args[2]) or 60

local function middle(list: { number }, share: number): number
	table.sort(list)
	return list[math.clamp(math.ceil(#list * share), 1, #list)]
end

print(`{kind}, {times} duels each. Seconds: worst tenth / middle`)
print("danger  studs  walking   seen to shot   shot to hit   shot to dead   quick  still alive")
for _, danger in { 0.2, 0.5, 0.9 } do
	for _, away in { 30, 60, 120, 200 } do
		for _, pace in { 0, 10 } do
			local warned, missed, survived = {}, {}, {}
			local quick, alive = 0, 0
			for seed = 1, times do
				local duel = fights.duel(kind, danger, away, pace, seed)
				table.insert(warned, duel.warned)
				table.insert(missed, duel.missed)
				table.insert(survived, duel.survived)
				quick += if not duel.alive and duel.survived < 1 then 1 else 0
				alive += if duel.alive then 1 else 0
			end
			print(
				string.format(
					"%5.1f  %5d  %7d    %4.1f / %4.1f    %4.1f / %4.1f    %4.1f / %4.1f    %3d %%        %3d %%",
					danger,
					away,
					pace,
					middle(warned, 0.1),
					middle(warned, 0.5),
					middle(missed, 0.1),
					middle(missed, 0.5),
					middle(survived, 0.1),
					middle(survived, 0.5),
					quick / times * 100,
					alive / times * 100
				)
			)
		end
	end
end
