--!strict
-- Prints who wins which fight: players with cheap, middle and top gear against
-- the enemies of the game.
--   lune run tools/fights [times] [new|usual|good]
local process = require("@lune/process")
local fights = require("../tests/fights")

local times = tonumber(process.args[1]) or 40
local player = process.args[2] or "usual"
local only = process.args[3]

local AGAINST = {
	{ "drifter, quiet place", { "drifter" }, 0.2 },
	{ "drifter, bad place", { "drifter" }, 0.8 },
	{ "cutter", { "cutter" }, 0.5 },
	{ "2 drifters", { "drifter", "drifter" }, 0.5 },
	{ "3 drifters", { "drifter", "drifter", "drifter" }, 0.5 },
	{ "miner", { "miner" }, 0.5 },
	{ "3 miners", { "miner", "miner", "miner" }, 0.5 },
	{ "mole", { "mole" }, 0.5 },
	{ "2 moles", { "mole", "mole" }, 0.5 },
	{ "lookout", { "lookout" }, 0.5 },
	{ "guard", { "guard" }, 1 },
	{ "cordon", fights.party("cordon"), 1 },
	{ "foreman", fights.party("foreman"), 1 },
	{ "dispatcher", fights.party("dispatcher"), 1 },
	{ "brandt", fights.party("brandt"), 1 },
	{ "ferryman", fights.party("ferryman"), 1 },
	{ "undertaker", fights.party("undertaker"), 1 },
}

print(`{player} player, {times} fights each: won % (alive %)`)
print(string.format("%-22s", "") .. "  1 start   1 middle  1 top     3 start   3 middle  3 top")
for _, row in AGAINST do
	if only and only ~= row[1] then
		continue
	end
	local line = string.format("%-22s", row[1] :: string)
	for _, size in { 1, 3 } do
		for _, gear in { "start", "middle", "top" } do
			local odds = fights.odds(row[2] :: { string }, size, player, gear, row[3] :: number, times)
			line ..= string.format("  %3d (%3d)", odds.won * 100 + 0.5, odds.alive * 100 + 0.5)
		end
	end
	print(line)
end
