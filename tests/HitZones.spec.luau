--!strict
local Ammo = require("../src/shared/Ammo")
local Ballistics = require("../src/shared/Ballistics")
local HitZones = require("../src/shared/HitZones")
local Items = require("../src/shared/Items")
local T = require("./TestKit")

local function always(value: number): () -> number
	return function()
		return value
	end
end

return {
	{
		name = "head zones from the hit point (characters face -Z)",
		run = function()
			T.eq(HitZones.fromLocal("head", 0, 0.8, 0), "head.top")
			T.eq(HitZones.fromLocal("head", 0, 0, -0.9), "head.face")
			T.eq(HitZones.fromLocal("head", 0, -0.6, -0.9), "head.jaw")
			T.eq(HitZones.fromLocal("head", 0.9, 0, 0), "head.ears")
			T.eq(HitZones.fromLocal("head", 0, 0, 0.9), "head.back")
		end,
	},
	{
		name = "torso zones and limbs",
		run = function()
			T.eq(HitZones.fromLocal("thorax", 0, 0, -0.9), "thorax.front")
			T.eq(HitZones.fromLocal("thorax", 0, 0, 0.9), "thorax.back")
			T.eq(HitZones.fromLocal("stomach", 1, 0, 0), "stomach.side")
			T.eq(HitZones.fromLocal("leftArm", 0, 0, 0), nil)
		end,
	},
	{
		name = "every armor item covers only zones of its own parts",
		run = function()
			for _, def in Items.all() do
				local armor = def.armor
				if armor ~= nil and armor.coverage ~= nil then
					for _, zone in armor.coverage do
						local part = string.split(zone, ".")[1]
						T.truthy(table.find(armor.zones, part :: any), `{def.id}: {zone} outside its parts`)
						T.truthy(table.find(HitZones.ALL, zone), `{def.id}: unknown zone {zone}`)
					end
				end
			end
		end,
	},
	{
		name = "a helmet without a visor leaves the face open",
		run = function()
			local helmet = assert(Items.get("helmet_ballistic")).armor :: any
			local round = assert(Ammo.get("ammo_9mm_fmj"))
			local state = { def = helmet, durability = helmet.durability }
			-- rng 0.99: would be blocked by class 4 if the face were covered.
			local face = Ballistics.resolve(round, "head", state, always(0.99), "head.face")
			T.truthy(face.penetrated, "face hit goes straight through")
			T.eq(face.armorLoss, 0)
			T.eq(face.bodyDamage, round.damage)
			local top = Ballistics.resolve(round, "head", state, always(0.99), "head.top")
			T.falsy(top.penetrated, "top of the helmet stops it")
			T.truthy(top.armorLoss > 0)
		end,
	},
	{
		name = "a soft vest leaves the sides open; a visor helmet covers the face",
		run = function()
			local vest = assert(Items.get("vest_soft")).armor :: any
			local round = assert(Ammo.get("ammo_9mm_hp"))
			local side = Ballistics.resolve(
				round,
				"thorax",
				{ def = vest, durability = 40 },
				always(0.99),
				"thorax.side"
			)
			T.truthy(side.penetrated)
			T.eq(side.armorLoss, 0)
			local visor = assert(Items.get("helmet_visor")).armor :: any
			local face =
				Ballistics.resolve(round, "head", { def = visor, durability = 48 }, always(0.99), "head.face")
			T.falsy(face.penetrated)
		end,
	},
	{
		name = "high-penetration rounds go through low-class helmets",
		run = function()
			local cap = assert(Items.get("helmet_cap")).armor :: any
			local ap = assert(Ammo.get("ammo_556_ap"))
			-- rng 0.9: no ricochet (chance is tiny for AP) and still penetrates (chance clamps to 0.97).
			local out = Ballistics.resolve(
				ap,
				"head",
				{ def = cap, durability = cap.durability },
				always(0.9),
				"head.top"
			)
			T.truthy(out.penetrated)
			T.truthy(out.bodyDamage > ap.damage * 0.85, "armor only shaves a little damage")
			T.truthy(out.armorLoss > 0, "armor still loses durability")
		end,
	},
}
