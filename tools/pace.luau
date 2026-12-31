--!strict
-- What opens when for three sorts of players, and how long nothing does:
--   lune run tools/pace [lives] [hours]
local process = require("@lune/process")
local career = require("../tests/career")
local count, hours = tonumber(process.args[1]) or 20, tonumber(process.args[2]) or 20
for _, name in { "new", "usual", "good" } do
	local lives, seen = {}, {}
	for seed = 1, count do
		local life = career.play(career.sorts[name], hours, seed)
		table.insert(lives, life)
		for _, n in life.news do
			if n.kind ~= "level" then
				local key = `{n.kind} {n.what} {n.level}`
				seen[key] = seen[key] or {}
				table.insert(seen[key], n.at / 60)
			end
		end
	end
	local rows = {}
	for key, at in seen do
		table.sort(at)
		if #at >= count / 2 then
			-- Those who never got there count as late.
			table.insert(rows, { key = key, at = at[count // 2 + 1] or hours })
		end
	end
	table.sort(rows, function(a, b)
		return a.at < b.at
	end)
	print(`\n{name}`)
	local line, hour = "", 0
	for _, r in rows do
		if r.at // 1 ~= hour then
			print(string.format("%3d h  ", hour) .. line)
			hour, line = r.at // 1, ""
		end
		line ..= `{r.key}, `
	end
	print(string.format("%3d h  ", hour) .. line)
	-- News in each two hours, and the longest quiet time, without plain levels.
	local quiet, per = {}, table.create(hours // 2, 0)
	for _, life in lives do
		local last, most, from = 0, 0, 0
		for _, n in life.news do
			if n.kind ~= "level" then
				if n.at - last > most then
					most, from = n.at - last, last
				end
				last = n.at
				local slot = math.min(#per, n.at // 120 + 1)
				per[slot] += 1 / count
			end
		end
		if hours * 60 - last > most then
			most, from = hours * 60 - last, last
		end
		table.insert(quiet, { most = most, from = from })
	end
	table.sort(quiet, function(a, b)
		return a.most < b.most
	end)
	local mid = quiet[count // 2 + 1]
	local words = {}
	for _, n in per do
		table.insert(words, string.format("%.1f", n))
	end
	print(`  news in each two hours: {table.concat(words, " ")}`)
	print(
		`  longest without: {mid.most // 1} min, from hour {string.format("%.1f", mid.from / 60)}; worst {quiet[count].most // 1}`
	)
end
