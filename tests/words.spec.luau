--!strict
-- The words a player reads: one word for one thing, no real brands, and nothing about
-- places the town doesn't have.
local fs = require("@lune/fs")
local harness = require("./harness")
local Features = harness.shared("Features")
local Handbook = harness.shared("Menu/Handbook")
local Here = harness.shared("Map/Here")
local Items = harness.shared("Items")
local There = harness.shared("Items/There")
local Traders = harness.shared("Traders")
local Uses = harness.shared("Items/Uses")

local TOWN = "station_street,miners_flats,station"

-- Left: what nobody should read. Right: what it is called here.
local WORDS: { [string]: string } = {
	ammunition = "ammo",
	["secure container"] = "secure box",
	["hits to the head"] = "headshots",
	["insurance and parcels"] = "insurance",
	["petrol"] = "gas",
	["lorry"] = "truck",
	["practise"] = "practice",
	["neighbour"] = "neighbor",
	["colour"] = "color",
	["armour"] = "armor",
	["metres"] = "meters",
	["aluminium"] = "aluminum",
	["analyser"] = "analyzer",
	["moustache"] = "mustache",
	-- Real names.
	["kevlar"] = "nothing",
	["caiman"] = "badger",
	["tarkov"] = "nothing",
}

local function town(run: () -> ())
	Here.set(function(name)
		return if name == "Places" then TOWN else nil
	end)
	local ok, problem = pcall(run)
	Here.set(function()
		return nil
	end)
	assert(ok, problem)
end

return {
	["every name stands for one thing"] = function()
		local seen: { [string]: string } = {}
		for _, def in Items.list do
			assert(seen[def.name] == nil, `{def.id} and {seen[def.name]} are both "{def.name}"`)
			seen[def.name] = def.id
			assert(not string.find(def.name, "  ") and not string.find(def.name, "_"), def.name)
		end
	end,
	["one word for one thing, and no real brands"] = function()
		for _, def in Items.list do
			-- The old town's keys are only there together with it.
			for wrong, right in if def.key then {} else WORDS do
				local text = string.lower(`{def.name} {def.short}`)
				assert(not string.find(text, wrong, 1, true), `{def.name}: say {right}`)
			end
		end
		local function read(folder: string)
			for _, name in fs.readDir(folder) do
				local path = `{folder}/{name}`
				if fs.isDir(path) then
					read(path)
				elseif string.match(name, "%.luau$") and name ~= "Keys.luau" then
					for line in string.gmatch(fs.readFile(path), "[^\n]+") do
						for _, quote in { '"', "`" } do
							for text in string.gmatch(line, `{quote}([^{quote}]+){quote}`) do
								-- Words with spaces between them are for people.
								local low = if string.find(text, " ")
										and not string.find(line, "^%s*%-%-")
									then string.gsub(string.lower(text), "%b{}", "")
									else ""
								for wrong, right in if low == "" then {} else WORDS do
									assert(
										not string.find(low, wrong, 1, true)
											or string.find(text, "garage key"),
										`{path}: "{text}", say {right}`
									)
								end
							end
						end
					end
				end
			end
		end
		read("src")
	end,
	["nothing is sold, shown or wanted for a door that isn't there"] = function()
		local function keys(): number
			local count = 0
			for _, trader in Traders.list do
				for _, offer in Traders.offers(trader.id) do
					local def = Items.get(offer.item)
					assert(There.is(def), `{trader.id} sells {offer.item}`)
					count += if def.key then 1 else 0
				end
			end
			for _, shelf in Handbook.shelves() do
				for _, group in shelf.groups do
					for _, def in group.items do
						assert(There.is(def), `{def.id} is in the handbook`)
					end
				end
			end
			return count
		end
		local before = keys()
		town(function()
			assert(keys() < before)
			assert(Traders.offer("broker", "key_sawmill_shed") == nil)
			assert(Traders.offer("broker", "key_n9_workroom"))
			for _, line in Uses.lines("cable_ties") do
				assert(Features.quests or not string.find(line, "Beacon"), line)
			end
		end)
		assert(keys() == before and Traders.offer("broker", "key_sawmill_shed"))
	end,
}
