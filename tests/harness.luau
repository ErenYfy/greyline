--!strict
-- Loads game modules under Lune with Roblox's maths types in place, following
-- the same string requires the game uses ("./x", "../x", "@self/x").
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local harness = {}

local cache: { [string]: any } = {}

local function resolve(base: string): (string, string)
	if fs.isFile(`{base}.luau`) then
		return `{base}.luau`, string.match(base, "^(.*)/[^/]+$") :: string
	end
	assert(fs.isFile(`{base}/init.luau`), `no module at {base}`)
	return `{base}/init.luau`, string.match(base, "^(.*)/[^/]+$") :: string
end

local function join(folder: string, path: string): string
	local parts = string.split(folder, "/")
	for _, piece in string.split(path, "/") do
		if piece == ".." then
			table.remove(parts)
		elseif piece ~= "." then
			table.insert(parts, piece)
		end
	end
	return table.concat(parts, "/")
end

local function load(base: string): any
	if cache[base] ~= nil then
		return cache[base]
	end
	local file, folder = resolve(base)
	local environment = setmetatable({
		CFrame = roblox.CFrame,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		Color3 = roblox.Color3,
		require = function(path: string)
			if string.sub(path, 1, 6) == "@self/" then
				return load(`{base}/{string.sub(path, 7)}`)
			end
			return load(join(folder, path))
		end,
	}, { __index = getfenv() })
	local chunk = luau.load(fs.readFile(file), { debugName = file, environment = environment :: any })
	local result = chunk()
	cache[base] = if result == nil then false else result
	return cache[base]
end

-- harness.shared("Guns/GunState") -> src/shared/Guns/GunState
function harness.shared(path: string): any
	return load(`src/shared/{path}`)
end

-- A test of quests: they are switched off until the story comes (Shared/Features).
function harness.story(test: () -> ()): () -> ()
	return function()
		local Features = harness.shared("Features")
		local before = Features.quests
		Features.quests = true
		local ok, problem = pcall(test)
		Features.quests = before
		if not ok then
			error(problem, 0)
		end
	end
end

harness.CFrame = roblox.CFrame
harness.Vector2 = roblox.Vector2
harness.Vector3 = roblox.Vector3

function harness.near(actual: number, expected: number, tolerance: number, what: string?)
	if not (math.abs(actual - expected) <= tolerance) then
		error(`{what or "value"}: got {actual}, expected {expected} ± {tolerance}`, 2)
	end
end

return harness
