--!strict
-- Two people change the same file, and when their work is joined a call goes missing:
-- everything still loads, and something in the game quietly doesn't happen any more.
-- What is written but never used is how that looks from outside.
local fs = require("@lune/fs")

-- Used by tests and tools only.
local FOR_TESTS = { speedAt = true }

local function files(folder: string, into: { [string]: string })
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			files(path, into)
		elseif string.match(name, "%.luau$") then
			into[path] = fs.readFile(path)
		end
	end
end

local function words(text: string): { [string]: number }
	local seen: { [string]: number } = {}
	for word in string.gmatch(text, "[%a_][%w_]*") do
		seen[word] = (seen[word] or 0) + 1
	end
	return seen
end

return {
	["nothing in the code is left without somebody who calls it"] = function()
		local all = {}
		files("src", all)
		local total: { [string]: number } = {}
		for _, text in all do
			for word, count in words(text) do
				total[word] = (total[word] or 0) + count
			end
		end
		local idle = {}
		for path, text in all do
			for name in string.gmatch(text, "\nfunction [%w_]+[.:]([%w_]+)") do
				if total[name] == 1 and not FOR_TESTS[name] then
					table.insert(idle, `{path}: {name}`)
				end
			end
			local here = words(text)
			for name in string.gmatch(text, "\nlocal function ([%w_]+)") do
				if here[name] == 1 then
					table.insert(idle, `{path}: {name}`)
				end
			end
		end
		assert(#idle == 0, `written but never used:\n{table.concat(idle, "\n")}`)
	end,
	["whatever has to be started is started"] = function()
		local all = {}
		files("src", all)
		local code = ""
		for _, text in all do
			code ..= string.gsub(text, "\nfunction [%w_]+%.start%(", "") -- the call, not the thing itself
		end
		local asleep = {}
		for path, text in all do
			local name = string.match(path, "([%w_]+)/init%.luau$")
				or string.match(path, "([%w_]+)%.luau$")
				or ""
			if
				string.find(text, "\nfunction [%w_]+%.start%(")
				and not string.find(text, "%.start%(self") -- a move of the arms, not the file
				and not string.find(code, `%f[%w_]{name}%)?%.start%(`)
			then
				table.insert(asleep, path)
			end
		end
		assert(#asleep == 0, `never started:\n{table.concat(asleep, "\n")}`)
	end,
}
