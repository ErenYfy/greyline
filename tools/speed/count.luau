--!strict
-- Counts what a full raid costs to draw, with the models of tools/upload:
--
--   lune run tools/speed/count.luau <out>/manifest.json
--
-- 16 players in good gear, the most enemies there can be, and every finished
-- area of the map, seen from its middle on a good computer. Soldiers are counted
-- twice: all of them close enough for their full gear, and all in light models
-- (Wear/Light; guns in other hands are always light). "full" as a second word
-- counts full guns. Roblox draws far things with less detail, so the real numbers are lower.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Kinds = harness.shared("Ai/Kinds")
local Items = harness.shared("Items")
local Kit = harness.shared("Ai/Kit")
local Light = harness.shared("Wear/Light")
local Map = harness.shared("Map")
local Pieces = harness.shared("Gunsmith/Build")
local Guns = harness.shared("Gunsmith/Data/Guns")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Raid = harness.shared("Raid/Rules")
local Rules = harness.shared("Wear/Rules")
local Speed = harness.shared("Speed")
local Uniforms = harness.shared("Wear/Uniforms")
local Waves = harness.shared("Ai/Waves")
local Worn = harness.shared("Wear/Worn")

assert(process.args[1], "usage: lune run tools/speed/count.luau <manifest.json>")
local manifest = serde.decode("json", fs.readFile(process.args[1]))

local BYTES = 1.33 -- of a pixel on the graphics card, with its smaller copies

type Cost = {
	meshes: number,
	triangles: number,
	kinds: { [string]: boolean }, -- the same mesh many times is drawn in one go
	pictures: { [string]: boolean },
}

local function new(): Cost
	return { meshes = 0, triangles = 0, kinds = {}, pictures = {} }
end

local function add(cost: Cost, shelf: string, id: string, skip: ((name: string) -> boolean)?): boolean
	local model = (manifest.models[shelf] or {})[id]
	for name, mesh in model or {} do
		if skip and skip(name) then
			continue
		end
		cost.meshes += 1
		cost.triangles += mesh.triangles
		cost.kinds[`{shelf}/{id}/{name}`] = true
		for _, mark in mesh.textures do
			cost.pictures[mark] = true
		end
	end
	return model ~= nil
end

local function total(set: { [string]: boolean }): number
	local n = 0
	for _ in set do
		n += 1
	end
	return n
end

local function thousands(n: number): string
	local text = string.format("%.0f", n)
	while true do
		local more, found = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
		if found == 0 then
			return more
		end
		text = more
	end
end

local function say(name: string, cost: Cost)
	local bytes = 0
	for mark in cost.pictures do
		local picture = manifest.pictures[mark]
		bytes += picture.pixels ^ 2 * BYTES
	end
	print(
		string.format(
			"%-32s %7s meshes %6s to draw %12s triangles %5d pictures %7.0f MB",
			name,
			thousands(cost.meshes),
			thousands(total(cost.kinds)),
			thousands(cost.triangles),
			total(cost.pictures),
			bytes / 1e6
		)
	)
end

local state, uid = 7, 0
local function random(): number
	state = (state * 16807) % 2147483647
	return state / 2147483647
end
local function newUid(): string
	uid += 1
	return tostring(uid)
end

local lost: { [string]: boolean } = {}
local level = Speed.LEVELS[#Speed.LEVELS]
local arsenal = {}
for id in Guns do
	table.insert(arsenal, id)
end
table.sort(arsenal)

-- Players wear anything there is, something in nearly every place, so hardly two are the same.
local function dressed(): any
	local person = Inventory.new("@person", newUid())
	person.parts = {}
	for _, slot in { "helmet", "headset", "eyes", "face", "armor", "rig", "backpack" } do
		local choices = {}
		for _, def in Items.list do
			if table.find(def.slots, slot) and Rules.clash(Worn.list(person), def.id) == nil then
				table.insert(choices, def.id)
			end
		end
		if #choices > 0 and random() < 0.85 then
			local id = choices[math.floor(random() * #choices) + 1]
			Inventory.put(person, Inventory.new(id, newUid()), { holder = person.uid, slot = slot })
		end
	end
	return person
end

local function soldier(costs: { [string]: Cost }, kind: string, danger: number, uniform: string)
	local player = kind == "player"
	local person, gun
	if player then
		person = dressed()
	else
		person, gun = Kit.make(Kinds.get(kind), danger, random, newUid)
	end
	if player then
		-- Players carry anything, with the parts it comes with.
		gun = Inventory.new(arsenal[math.floor(random() * #arsenal) + 1], newUid())
		Gunsmith.factory(gun, newUid)
	end
	local ids = Worn.list(person)
	table.insert(ids, uniform)
	for _, id in ids do
		local shelf = if id == uniform then "uniforms" else "gear"
		if not (add(costs[shelf], "Wear", id) and add(costs.soldiers, "Wear", id)) then
			lost[id] = true
		end
		local lite = Light[id]
		if not (lite and add(costs.light, "WearLite", lite)) then
			add(costs.light, "Wear", id)
		end
	end
	local layout = Pieces.layout(gun)
	for _, name in { "guns", "soldiers", "light" } do
		local lite = if (manifest.models.GunsLite or {})[gun.id] then "Lite" else ""
		for _, part in layout.parts do
			local light = if (manifest.models.GunPartsLite or {})[part.id] then "Lite" else ""
			if
				not add(costs[name], "GunParts" .. (if process.args[2] == "full" then "" else light), part.id)
			then
				lost[part.id] = true
			end
		end
		add(costs[name], "Guns" .. (if process.args[2] == "full" then "" else lite), gun.id, function(mesh)
			return layout.own[mesh] == false
		end)
	end
end

local GUARDS = 8 -- the men of two or three bosses
local costs = { uniforms = new(), gear = new(), guns = new(), soldiers = new(), light = new() }
for _ = 1, Raid.PLAYERS do
	soldier(costs, "player", 1, Uniforms.list[math.floor(random() * #Uniforms.list) + 1].id)
end
say("16 players, all close", costs.soldiers)
say("  all a few steps away", costs.light)
for i = 1, Waves.MOST + GUARDS + 1 do
	local kind = if i <= Waves.MOST then "drifter" elseif i <= Waves.MOST + GUARDS then "guard" else "foreman"
	local looks = Kinds.get(kind).uniforms
	soldier(costs, kind, random(), looks[math.floor(random() * #looks) + 1])
end
say(`{Raid.PLAYERS + Waves.MOST + GUARDS + 1} soldiers, all close`, costs.soldiers)
say("  all a few steps away", costs.light)
for _, name in { "uniforms", "gear", "guns" } do
	say(`  their {name}`, costs[name])
end

local everything = new()
local function area(name: string, sketch: any, middle: { number })
	local cost = new()
	local boxes, lights = 0, 0
	for _, piece in sketch.pieces do
		local away = math.sqrt((piece.at[1] - middle[1]) ^ 2 + (piece.at[3] - middle[2]) ^ 2)
		local far = if away > level.trees then manifest.props[`{piece.id}_far`] else nil
		local prop = if piece.kind == "prop" then far or manifest.props[piece.id] else nil
		if prop then
			for _, into in { cost, everything } do
				into.meshes += #prop.parts
				into.triangles += prop.triangles
				for _, part in prop.parts do
					into.kinds[`{piece.id}/{part.name}/{far ~= nil}`] = true
				end
			end
		elseif piece.kind == "box" then
			boxes += 1
		end
	end
	for _, light in sketch.lights do
		local away = math.sqrt((light.at[1] - middle[1]) ^ 2 + (light.at[3] - middle[2]) ^ 2)
		lights += if away < level.lamps then 1 else 0
	end
	say(name, cost)
	print(
		`{string.rep(" ", 33)}{thousands(boxes)} walls and floors, {lights} lamps on, {math.min(
			lights,
			level.shadows
		)} with shadows`
	)
end
for _, one in Map.areas do
	area(one.zone, one.build(), one.middle)
end
say("all of these", everything)
for _, one in Map.between do
	area(`{one.zone} (not built yet)`, one.build(), one.middle)
end

local names = {}
for id in lost do
	table.insert(names, id)
end
if #names > 0 then
	table.sort(names)
	print("no model for", table.concat(names, ", "))
end
