--!strict
local Ammo = require("../src/shared/Ammo")
local ArmorSlots = require("../src/shared/ArmorSlots")
local Ballistics = require("../src/shared/Ballistics")
local EquipSlots = require("../src/shared/EquipSlots")
local GearArt = require("../src/shared/GearArt")
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

-- Gear art runs 7 (armour only) and 9 (plain chest rigs): name, slot and shape.
local ARMOR_ONLY = {
	armor_undercover = "Black Undercover Vest",
	armor_featherline = "Tan Featherline Plate Vest",
	armor_flak9 = "Olive Flak-9 Vest",
	armor_kiln = "Sand Kiln Ceramic Vest",
	armor_gatekeeper = "Grey Gatekeeper Wrap Vest",
}
local PLAIN_RIGS = {
	rig_strap = { "Olive Strap Chest Rig", 4, 1 },
	rig_minnow = { "Black Minnow Placard", 3, 1 },
	rig_recce = { "Tan Recce Chest Rig", 6, 1 },
	rig_fieldman = { "Woodland Fieldman Chest Rig", 5, 2 },
	rig_split6 = { "Ranger Green Split-6 Chest Rig", 6, 2 },
}

local function covers(def: Types.ItemDef, zone: string): boolean
	local armor = def.armor
	return armor ~= nil and armor.coverage ~= nil and table.find(armor.coverage, zone :: any) ~= nil
end

local function item(defId: string): Types.ItemInstance
	return { uid = `t-{defId}`, defId = defId, stack = 1, foundInRaid = false }
end

local function always(value: number): () -> number
	return function()
		return value
	end
end

local function count(pred: (Types.ItemDef) -> boolean): number
	local n = 0
	for _, def in Items.all() do
		if pred(def) then
			n += 1
		end
	end
	return n
end

return {
	{
		name = "roster: plenty of helmets, armor, plain rigs and armored rigs",
		run = function()
			T.truthy(count(function(d)
				return d.category == "Helmet"
			end) >= 15, "helmets")
			T.truthy(count(function(d)
				return d.category == "Armor"
			end) >= 13, "body armor")
			T.truthy(count(function(d)
				return d.category == "Rig" and d.armor == nil
			end) >= 10, "plain rigs")
			T.truthy(count(function(d)
				return ArmorSlots.isArmoredRig(d)
			end) >= 8, "armored rigs")
		end,
	},
	{
		name = "roster: armor data is sane and branded",
		run = function()
			for _, def in Items.all() do
				local armor = def.armor
				if armor ~= nil then
					T.truthy(armor.class >= 1 and armor.class <= 6, `{def.id} class`)
					T.truthy(armor.durability > 0, `{def.id} durability`)
					T.truthy(
						armor.speedPenalty == nil or (armor.speedPenalty >= 0 and armor.speedPenalty < 0.5)
					)
					if def.category == "Helmet" or def.category == "FaceCover" then
						T.eq(armor.zones[1], "head", `{def.id} helmets and masks protect the head`)
					else
						T.truthy(table.find(armor.zones, "head") == nil, `{def.id} body piece on the head`)
					end
				end
				if def.category == "Rig" then
					T.truthy(def.gridWidth and def.gridHeight, `{def.id} rigs carry a grid`)
				end
				if string.sub(def.id, 1, 8) == "carrier_" then
					T.truthy(ArmorSlots.isArmoredRig(def), `{def.id} is an armored rig`)
				end
				-- Colourways are named "<colour> <product>" instead (ItemVariants).
				if
					def.brand ~= nil
					and def.product == nil
					and (def.category == "Helmet" or def.category == "Armor" or def.category == "Rig")
				then
					T.eq(
						string.sub(def.name, 1, #def.brand),
						def.brand,
						`{def.id} name starts with its brand`
					)
				end
			end
		end,
	},
	{
		name = "slot rule: a plain rig goes over body armor",
		run = function()
			local rig = Items.getOrError("rig_split6")
			local vest = Items.getOrError("armor_pi4")
			T.falsy(ArmorSlots.isArmoredRig(rig))
			T.truthy((ArmorSlots.canEquip("rig", rig, { armor = item("armor_pi4") })))
			T.truthy((ArmorSlots.canEquip("armor", vest, { rig = item("rig_split6") })))
			T.falsy(ArmorSlots.armorBlocked({ rig = item("rig_split6") }))
		end,
	},
	{
		name = "art runs 7 and 9: armour-only vests take ARMOR, plain rigs take RIG with no armour",
		run = function()
			for id, name in ARMOR_ONLY do
				local def = Items.getOrError(id)
				T.eq(def.name, name, id)
				T.eq(def.category, "Armor", `{id} category`)
				T.truthy(def.armor ~= nil, `{id} armor stats`)
				T.eq(def.gridWidth, nil, `{id} has no pouches`)
				T.truthy(EquipSlots.accepts("armor", def), `{id} armor slot`)
				T.falsy(EquipSlots.accepts("rig", def), `{id} not a rig`)
				T.truthy((ArmorSlots.canEquip("armor", def, { rig = item("rig_strap") })), `{id} under a rig`)
				T.truthy(covers(def, "thorax.front") and covers(def, "thorax.back"), `{id} front and back`)
				T.eq(table.concat(GearArt.artIds(id), ","), id, `{id} art id`)
			end
			local layouts: { [string]: string } = {}
			for id, want in PLAIN_RIGS do
				local def = Items.getOrError(id)
				T.eq(def.name, want[1], id)
				T.eq(def.category, "Rig", `{id} category`)
				T.eq(def.armor, nil, `{id} has no armour`)
				T.falsy(ArmorSlots.isArmoredRig(def), `{id} plain`)
				T.truthy(EquipSlots.accepts("rig", def), `{id} rig slot`)
				T.falsy(EquipSlots.accepts("armor", def), `{id} not armour`)
				T.eq(def.gridWidth, want[2], `{id} grid width`)
				T.eq(def.gridHeight, want[3], `{id} grid height`)
				local layout = `{def.gridWidth}x{def.gridHeight}`
				T.eq(layouts[layout], nil, `{id} grid repeats {layouts[layout]}`)
				layouts[layout] = id
				T.truthy(
					(ArmorSlots.canEquip("rig", def, { armor = item("armor_kiln") })),
					`{id} over armour`
				)
				T.falsy(ArmorSlots.armorBlocked({ rig = item(id) }), `{id} leaves the armor slot free`)
				T.eq(table.concat(GearArt.artIds(id), ","), id, `{id} art id`)
			end
			-- Shapes: featherline is plates only front and back, the flak and wrap vests reach the sides.
			local feather = Items.getOrError("armor_featherline")
			T.falsy(
				covers(feather, "thorax.side") or covers(feather, "stomach.front"),
				"featherline front/back only"
			)
			for _, id in { "armor_flak9", "armor_gatekeeper" } do
				T.truthy(covers(Items.getOrError(id), "thorax.side"), `{id} sides`)
			end
			T.falsy(covers(Items.getOrError("armor_undercover"), "thorax.side"), "undercover front/back")
			local kiln = Items.getOrError("armor_kiln")
			T.truthy((kiln.armor :: any).class > (feather.armor :: any).class, "kiln out-classes featherline")
			T.truthy(kiln.weight > 3 * feather.weight, "kiln is heavy, featherline light")
		end,
	},
	{
		name = "slot rule: an armored rig needs the armor slot empty and then blocks it",
		run = function()
			local carrier = Items.getOrError("carrier_phalanx")
			local vest = Items.getOrError("armor_beat2")
			T.truthy(ArmorSlots.isArmoredRig(carrier))
			local ok, reason = ArmorSlots.canEquip("rig", carrier, { armor = item("armor_beat2") })
			T.falsy(ok, "refused over body armor")
			T.eq(reason, ArmorSlots.ARMOR_WORN_REASON)
			T.truthy((ArmorSlots.canEquip("rig", carrier, {})), "fine with the armor slot empty")
			local worn = { rig = item("carrier_phalanx") }
			T.truthy(ArmorSlots.armorBlocked(worn))
			T.truthy(ArmorSlots.armorBlockedBy("carrier_phalanx"))
			T.falsy(ArmorSlots.armorBlockedBy("rig_tactical"))
			T.falsy(ArmorSlots.armorBlockedBy(nil))
			local ok2, reason2 = ArmorSlots.canEquip("armor", vest, worn)
			T.falsy(ok2, "armor slot blocked while the carrier is worn")
			T.eq(reason2, ArmorSlots.BLOCKED_REASON)
			-- Other slots don't care.
			T.truthy((ArmorSlots.canEquip("helmet", Items.getOrError("helmet_arc3"), worn)))
		end,
	},
	{
		name = "protection comes from body armor or the armored rig",
		run = function()
			-- Head: the helmet only.
			local helm = item("helmet_ridge6")
			local got, def = ArmorSlots.protector({ helmet = helm, rig = item("carrier_hold6") }, "head")
			T.eq(got, helm)
			T.eq(def, Items.getOrError("helmet_ridge6").armor)
			-- Torso with body armor under a plain rig: the armor.
			local vest = item("armor_pi5s")
			got = ArmorSlots.protector({ armor = vest, rig = item("rig_brigand") }, "thorax")
			T.eq(got, vest)
			-- Torso with an armored rig: the rig.
			local carrier = item("carrier_breacher")
			got, def = ArmorSlots.protector({ rig = carrier }, "stomach")
			T.eq(got, carrier)
			T.eq(def, Items.getOrError("carrier_breacher").armor)
			-- Plain rig alone protects nothing.
			got, def = ArmorSlots.protector({ rig = item("rig_brigand") }, "thorax")
			T.eq(got, nil)
			T.eq(def, nil)
			-- Pieces only protect the parts they list.
			T.eq(
				(ArmorSlots.protector({ rig = item("carrier_lpv2") }, "stomach")),
				nil,
				"LPV-2 is thorax only"
			)
			T.eq((ArmorSlots.protector({ armor = vest }, "leftArm")), nil)
			local citadel = item("armor_citadel")
			T.eq((ArmorSlots.protector({ armor = citadel }, "leftArm")), citadel, "shoulder guards")
		end,
	},
	{
		name = "an armored rig stops rounds like body armor does",
		run = function()
			local round = Ammo.get("ammo_9mm_fmj") :: Ammo.AmmoStats
			local _, def = ArmorSlots.protector({ rig = item("carrier_hold6") }, "thorax")
			T.truthy(def ~= nil)
			local out = Ballistics.resolve(
				round,
				"thorax",
				{ def = def :: Types.ArmorDef, durability = (def :: Types.ArmorDef).durability },
				always(0.99),
				"thorax.front"
			)
			T.falsy(out.penetrated, "class 6 carrier stops 9mm")
			T.truthy(out.armorLoss > 0)
		end,
	},
	{
		name = "speed: armored rig and helmet penalties stack, plain rigs are free",
		run = function()
			T.eq(ArmorSlots.speedFactor({}), 1)
			T.eq(ArmorSlots.speedFactor({ rig = item("rig_packmule") }), 1)
			local carrierPenalty = (Items.getOrError("carrier_hold6").armor :: Types.ArmorDef).speedPenalty :: number
			local helmPenalty = (Items.getOrError("helmet_anvil").armor :: Types.ArmorDef).speedPenalty :: number
			local f = ArmorSlots.speedFactor({ rig = item("carrier_hold6"), helmet = item("helmet_anvil") })
			T.truthy(math.abs(f - (1 - carrierPenalty) * (1 - helmPenalty)) < 1e-9)
		end,
	},
}
