--!strict
-- After how many raids each level of the hideout stands, without quests:
--   lune run tools/rooms [sort] [hours] [lives]
-- The middle of all lives; "-" for what fewer than half of them had by then.
local process = require("@lune/process")
local career = require("../tests/career")
local name = process.args[1] or "usual"
local hours, count = tonumber(process.args[2]) or 75, tonumber(process.args[3]) or 5

local seen: { [string]: { number } } = {}
local raids, built, had = 0, {} :: { number }, {} :: { number }
local MARKS = { 10, 30, 60, 100, 150, 200, 300, 400 }
for seed = 1, count do
	local life = career.play(career.sorts[name], hours, seed)
	raids += life.raids / count
	for _, n in life.news do
		if n.kind == "room" then
			local key = `{n.what} {n.level}`
			seen[key] = seen[key] or {}
			table.insert(seen[key], n.at / (hours * 60) * life.raids)
		end
	end
	for i, at in MARKS do
		local each = life.each[at]
		if each then
			built[i] = (built[i] or 0) + each.built / count
			had[i] = (had[i] or 0) + each.worth / count
		end
	end
end
local rows = {}
for key, at in seen do
	table.sort(at)
	if #at > count / 2 then
		table.insert(rows, { key = key, at = at[count // 2 + 1] })
	end
end
table.sort(rows, function(a, b)
	return a.at < b.at
end)
print(`{name}: {math.floor(raids)} raids in {hours} hours, {#rows} levels built`)
for i, at in MARKS do
	if built[i] then
		local rooms = 0
		for _, row in rows do
			rooms += if row.at <= at then 1 else 0
		end
		print(
			string.format(
				"  after %3d raids: %2d levels, %5dk spent on it, %5dk in hand",
				at,
				rooms,
				built[i] // 1000,
				had[i] // 1000
			)
		)
	end
end
local line = ""
for _, row in rows do
	line ..= `{row.key} ({math.ceil(row.at)}), `
end
print(`  {line}`)
