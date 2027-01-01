--!strict
-- Runs every spec: `lune run tests/run`, or one: `lune run tests/run view`,
-- or what has some words in its title: `lune run tests/run view "some words"`
local fs = require("@lune/fs")
local process = require("@lune/process")
local Features = require("./harness").shared("Features")
local Here = require("./harness").shared("Map/Here")

local only, words = process.args[1], process.args[2] or ""
local passed, failures = 0, {}
for _, file in fs.readDir("tests") do
	local name = string.match(file, "^(.+)%.spec%.luau$")
	if name and (only == nil or only == name) then
		Here.set(function() -- the old town, whatever the spec before this one was about
			return nil
		end)
		Features.quests = false -- as the game is now
		local tests = (require)(`./{name}.spec`) :: { [string]: () -> () }
		for title, run in tests do
			if not string.find(title, words, 1, true) then
				continue
			end
			local ok, problem = pcall(run)
			if ok then
				passed += 1
			else
				table.insert(failures, `{name}: {title}\n      {problem}`)
			end
		end
	end
end
for _, failure in failures do
	print(`FAIL  {failure}`)
end
print(`{passed} passed, {#failures} failed`)
if #failures > 0 or passed == 0 then
	process.exit(1)
end
