--!strict
local Health = require("../src/shared/Health")
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

-- Gear, tool and med brands per category (strictly one per real-world maker;
-- several per category). Lumivane, Solveil and Strake also make helmet
-- lights and shrouds.
local GEAR_BRANDS: { [string]: { string } } = {
	Helmet = {
		"Varrow",
		"Calder",
		"Eldmark",
		"Ashby",
		"Kordava",
		"Bastel",
		"Cairnfield",
		"Lowmere",
		"Wrenfold",
		"Clearholt",
	},
	Headset = { "Quillmere", "Sorvik", "Varrow", "Kordava", "Tolvane", "Strake" },
	Armor = { "Bastel", "Kordava", "Wrenfold", "Lanholm", "Faircrest", "Corran", "Grimwald" },
	Rig = {
		"Oakhurne",
		"Whitlow",
		"Kordava",
		"Wrenfold",
		"Lanholm",
		"Faircrest",
		"Corran",
		"Bastel",
		"Hollowmere",
		"Strake",
		"Grimwald",
	},
	Backpack = { "Fellwright", "Tarnby", "Kordava", "Grimwald", "Strake" },
	Eyewear = { "Halcyne", "Brisa", "Clearholt", "Oswin", "Ostrin", "Lumivane" },
	FaceCover = {
		"Cairnfield",
		"Lowmere",
		"Wrenfold",
		"Bastel",
		"Varrow",
		"Hollowmere",
		"Strake",
		"Grimwald",
	},
	Melee = { "Ferrow", "Greystock", "Torvin" },
	Medical = { "Medrow", "Sanvel" },
	GearPart = {
		"Strake",
		"Velmor",
		"Pelyan",
		"Lumivane",
		"Solveil",
		"Varrow",
		"Quillmere",
		"Brisa",
		"Cairnfield",
		"Wrenfold",
		"Kordava",
	},
}

return {
	{
		name = "gear uses its category's brands, several per category",
		run = function()
			local used: { [string]: { [string]: boolean } } = {}
			for _, def in Items.all() do
				local allowed = GEAR_BRANDS[def.category]
				if allowed ~= nil and def.brand ~= nil then
					T.truthy(table.find(allowed, def.brand) ~= nil, `{def.id} brand {def.brand}`)
					used[def.category] = used[def.category] or {}
					used[def.category][def.brand] = true
				end
			end
			for category in GEAR_BRANDS do
				local n = 0
				for _ in used[category] or {} do
					n += 1
				end
				T.truthy(n >= 2, `{category} has {n} brand(s)`)
			end
		end,
	},
	{
		name = "every item has sane data",
		run = function()
			for _, def in Items.all() do
				T.truthy(def.width >= 1 and def.height >= 1, `{def.id} size`)
				T.truthy(def.basePrice >= 0, `{def.id} price`)
				if def.category == "Container" or def.category == "Backpack" or def.category == "Rig" then
					T.truthy(def.gridWidth and def.gridHeight, `{def.id} needs an inner grid`)
				end
			end
		end,
	},
	{
		name = "every item has the fields its category needs",
		run = function()
			for _, def in Items.all() do
				local id = def.id
				T.truthy(#def.name > 0, `{id} name`)
				T.truthy(#def.shortName >= 1 and #def.shortName <= 8, `{id} shortName "{def.shortName}"`)
				T.eq(Items.SHORT_NAME_MAX, 8)
				T.truthy(def.weight >= 0, `{id} weight`)
				T.truthy(def.maxStack >= 1 and def.maxStack == math.floor(def.maxStack), `{id} maxStack`)
				local usable = def.category == "Medical" or def.category == "Food" or def.category == "Drink"
				if usable then
					T.truthy(def.useTime ~= nil and (def.useTime :: number) > 0, `{id} useTime`)
				else
					T.eq(def.useTime, nil, `{id} has a useTime but can't be used`)
				end
				if def.category == "Medical" then
					local med = def.med :: Types.MedDef
					T.truthy(med ~= nil and med.resource >= 1, `{id} med resource`)
					T.eq(def.maxStack, 1, `{id} meds track resource per item`)
				else
					T.eq(def.med, nil, `{id} med stats outside Medical`)
				end
				if def.category == "Food" or def.category == "Drink" then
					T.truthy((def.energy or 0) > 0 or (def.hydration or 0) > 0, `{id} gives something`)
				else
					T.truthy(def.energy == nil and def.hydration == nil, `{id} energy/hydration outside food`)
				end
				if def.category == "Key" then
					T.truthy(def.keyUses ~= nil and (def.keyUses :: number) >= 1, `{id} keyUses`)
					T.eq(def.maxStack, 1, `{id} keys don't stack`)
				else
					T.eq(def.keyUses, nil, `{id} keyUses outside keys`)
				end
				if def.category == "Valuable" or def.category == "Barter" then
					T.truthy(def.basePrice > 0, `{id} is worth something`)
				end
			end
		end,
	},
	{
		name = "food and drink balance: salty food costs water, drinks give it",
		run = function()
			for _, id in { "ration_can", "stew_can", "sprats_tin", "crackers" } do
				T.truthy((Items.getOrError(id).hydration or 0) < 0, `{id} is salty`)
			end
			local sprats, stew = Items.getOrError("sprats_tin"), Items.getOrError("stew_can")
			T.truthy(
				(sprats.hydration :: number) < (stew.hydration :: number),
				"sprats are saltier than stew"
			)
			for _, def in Items.all() do
				if def.category == "Drink" then
					T.truthy((def.hydration or 0) >= 20, `{def.id} quenches thirst`)
				end
			end
			-- The ration pack is the biggest meal and doesn't dry you out.
			local frp = Items.getOrError("ration_frp2")
			for _, def in Items.all() do
				if def.category == "Food" and def.id ~= frp.id then
					T.truthy((def.energy or 0) < (frp.energy :: number), `{def.id} smaller than FRP-2`)
				end
			end
			T.truthy((frp.hydration or 0) >= 0, "FRP-2 hydration")
		end,
	},
	{
		name = "medkits scale: more HP costs more space, time and Marks",
		run = function()
			local order = { "medkit_pocket", "medkit_car", "medkit_field", "medkit_ward" }
			local last: Types.ItemDef? = nil
			for _, id in order do
				local def = Items.getOrError(id)
				local med = def.med :: Types.MedDef
				T.eq(med.kind, "medkit", id)
				if last ~= nil then
					local prev = last.med :: Types.MedDef
					T.truthy(med.resource > prev.resource, `{id} restores more`)
					T.truthy(def.basePrice > last.basePrice, `{id} costs more`)
					T.truthy(def.width * def.height >= last.width * last.height, `{id} at least as big`)
				end
				last = def
			end
			T.truthy(
				(Items.getOrError("medkit_ward").useTime :: number)
					> Items.getOrError("medkit_pocket").useTime :: number,
				"big bag is slower"
			)
		end,
	},
	{
		name = "every medical item treats the problem its kind is for",
		run = function()
			for _, def in Items.all() do
				local med = def.med
				if med == nil then
					continue
				end
				local state = Health.new()
				local leg = state.parts.leftLeg
				leg.lightBleed = true
				leg.heavyBleed = true
				leg.fracture = true
				leg.hp = 20
				state.parts.rightArm.hp = 0
				local used = Health.useMed(state, med, med.resource, 0, nil)
				T.truthy(used > 0, `{def.id} did nothing`)
				if med.kind == "bandage" then
					T.falsy(leg.lightBleed, `{def.id} stops light bleeding`)
				elseif med.kind == "tourniquet" then
					T.falsy(leg.heavyBleed, `{def.id} stops heavy bleeding`)
				elseif med.kind == "splint" then
					T.falsy(leg.fracture, `{def.id} fixes the fracture`)
				elseif med.kind == "painkiller" then
					T.eq(state.painkillerUntil, med.duration or 240, `{def.id} duration`)
					T.falsy(Health.inPain(state, 1), `{def.id} kills pain`)
				elseif med.kind == "medkit" then
					T.truthy(leg.hp > 20, `{def.id} heals`)
				else
					T.eq(state.parts.rightArm.hp, 1, `{def.id} restores the destroyed arm`)
				end
			end
		end,
	},
	{
		name = "lookups",
		run = function()
			T.eq(Items.get("nope"), nil)
			T.eq(Items.getOrError("bandage").name, "Field bandage")
		end,
	},
}
