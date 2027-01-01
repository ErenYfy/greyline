--!strict
-- Roblox knows properties that only Studio may set. A script that tries stops
-- right there, and the fakes in the other specs can't tell. This checks what
-- the code sets against Roblox's own list.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

-- Names we use for something of our own.
local OURS = { State = true, Data = true }

local function files(folder: string, into: { string })
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			files(path, into)
		elseif string.match(name, "%.luau$") then
			table.insert(into, path)
		end
	end
end

return {
	["scripts load each other by paths that Roblox takes"] = function()
		local wrong = {}
		for _, folder in { "src/shared", "src/server", "src/client", "src/first" } do
			local found = {}
			files(folder, found)
			for _, path in found do
				for asked in string.gmatch(fs.readFile(path), 'require%("([^"]*)"%)') do
					-- Lune also takes "." and "..", Roblox stops the script there.
					if not string.match(asked, "^%.%.?/.") and not string.match(asked, "^@") then
						table.insert(wrong, `{path}: {asked}`)
					end
				end
			end
		end
		assert(#wrong == 0, table.concat(wrong, "\n"))
	end,
	["scripts only set properties that scripts may set"] = function()
		local db = roblox.getReflectionDatabase()
		local may: { [string]: boolean } = {}
		for _, class in db:GetClassNames() do
			for name, property in (db:GetClass(class) :: any).Properties do
				local free = property.Scriptability == "ReadWrite" or property.Scriptability == "Write"
				may[name] = may[name] or free
			end
		end
		assert(may.Transparency and may.Decoration == false, "the list isn't what it was")
		local paths, wrong = {}, {}
		files("src", paths)
		for _, path in paths do
			local number = 0
			for _, line in string.split(fs.readFile(path), "\n") do
				number += 1
				-- A type like { [Skills.Id]: string } sets nothing.
				local plain = string.gsub(line, "%[[%w%.]+%]:", "")
				local left = string.match(plain, "^([^=]*[^=~<>])=[^=]")
				for name in string.gmatch(left or "", "%.(%u%w+)") do
					if may[name] == false and not OURS[name] then
						table.insert(wrong, `{path}:{number} sets {name}`)
					end
				end
			end
		end
		assert(#wrong == 0, table.concat(wrong, "\n"))
	end,
	["nobody reads the pictures of a surface, a running game may not"] = function()
		local paths, wrong = {}, {}
		files("src", paths)
		for _, path in paths do
			for _, line in string.split(fs.readFile(path), "\n") do
				local code = string.gsub(line, "%-%-.*", "")
				if
					string.find(code, "%.ColorMap%f[%W]")
					or string.find(code, "%.NormalMap%f[%W]")
					or string.find(code, "%.MetalnessMap%f[%W]")
					or string.find(code, "%.RoughnessMap%f[%W]")
				then
					table.insert(wrong, `{path}: {line}`)
				end
			end
		end
		assert(#wrong == 0, table.concat(wrong, "\n"))
	end,
	["screens and rays of the player come from client/Own"] = function()
		local paths, wrong = {}, {}
		files("src/client", paths)
		for _, path in paths do
			local text = fs.readFile(path)
			local screen = string.find(text, 'Instance.new("ScreenGui")', 1, true)
			if
				path ~= "src/client/Own.luau" and (screen or string.find(text, "Character :: any", 1, true))
			then
				table.insert(wrong, path)
			end
		end
		assert(#wrong == 0, table.concat(wrong, ", "))
	end,
	["parts parked under the map lie above the height where Roblox removes them"] = function()
		local paths = {}
		files("src/client", paths)
		files("src/shared", paths)
		local lowest = 0
		for _, path in paths do
			for y in string.gmatch(fs.readFile(path), "CFrame%.new%(0, (%-%d+), 0%)") do
				lowest = math.min(lowest, tonumber(y) :: number)
			end
		end
		assert(lowest < -500, "nothing is parked any more")
		for _, place in { "raid", "hideout" } do
			local tree = serde.decode("json", fs.readFile(`{place}.project.json`)).tree
			local limit = tree.Workspace["$properties"].FallenPartsDestroyHeight
			assert(limit < lowest, `{place}: parts at {lowest} are removed at {limit}`)
		end
	end,
	["Studio doesn't turn the light back to the old kind"] = function()
		-- Without this property Studio takes the place for an old one and
		-- gives it the "Retro" colours when it opens.
		for _, place in { "raid", "hideout", "look" } do
			local tree = serde.decode("json", fs.readFile(`{place}.project.json`)).tree
			local light = tree.Lighting["$properties"]
			assert(light.Technology == "Unified", `{place}: Technology is {light.Technology}`)
		end
	end,
	["nothing kept in an object hides one of its functions"] = function()
		local paths, wrong = {}, {}
		files("src", paths)
		for _, path in paths do
			local source = fs.readFile(path)
			local class = string.match(source, "(%w+)%.__index = %w+")
			if class == nil then
				continue
			end
			local kept: { [string]: boolean } = {}
			for _, of in { "self", "new", "made" } do
				for name in string.gmatch(source, `%f[%w]{of}%.(%w+) = `) do
					kept[name] = true
				end
				for fields in string.gmatch(source, `local {of}[^\n=]* = (%b\{\})`) do
					for name in string.gmatch(fields, "\n%s*(%w+) = ") do
						kept[name] = true
					end
				end
			end
			for fields in string.gmatch(source, "setmetatable%(%s*(%b{})") do
				for name in string.gmatch(fields, "[\n{]%s*(%w+) = ") do
					kept[name] = true
				end
			end
			for name in string.gmatch(source, `function {class}[.:](%w+)%(`) do
				if kept[name] then
					table.insert(wrong, `{path}: {name}`)
				end
			end
		end
		assert(#wrong == 0, table.concat(wrong, "\n"))
	end,
}
