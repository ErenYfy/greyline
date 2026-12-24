--!strict
-- Roblox knows properties that only Studio may set. A script that tries stops
-- right there, and the fakes in the other specs can't tell. This checks what
-- the code sets against Roblox's own list.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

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
				local left = string.match(line, "^([^=]*[^=~<>])=[^=]")
				for name in string.gmatch(left or "", "%.(%u%w+)") do
					if may[name] == false and not OURS[name] then
						table.insert(wrong, `{path}:{number} sets {name}`)
					end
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
}
