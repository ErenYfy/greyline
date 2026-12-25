--!strict
-- The texture packs in what make_packs.luau wrote into Studio's log. Reads a
-- JSON list of base64 texts from a file and prints { look = pack }.
--
--   lune run tools/upload/read_packs.luau <file>
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local value: { [number]: number } = {}
for i = 1, #LETTERS do
	value[string.byte(LETTERS, i)] = i - 1
end

local function decode(text: string): string
	local out: { string } = {}
	for at = 1, #text, 4 do
		local n, bytes = 0, 3
		for i = at, at + 3 do
			local digit = value[string.byte(text, i)]
			n = n * 64 + (digit or 0)
			bytes -= if digit then 0 else 1
		end
		table.insert(out, string.sub(string.char(n // 65536, n // 256 % 256, n % 256), 1, bytes))
	end
	return table.concat(out)
end

local packs: { [string]: string } = {}
for _, text in serde.decode("json", fs.readFile(process.args[1])) do
	local ok, looks = pcall(roblox.deserializeModel, decode(text))
	for _, look in if ok then looks else {} do
		local got, pack = pcall(function()
			return (look :: any).TexturePack
		end)
		if got and type(pack) == "string" and string.find(pack, "%d") then
			packs[look.Name] = pack
		end
	end
end
print(serde.encode("json", packs))
