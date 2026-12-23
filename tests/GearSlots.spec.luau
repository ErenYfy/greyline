--!strict
-- Worn-kit slots: headset, face cover, eyewear, armband, melee. Accept rules,
-- helmet block flags, death strip, body looks, face armor and AI wear.
local fs = require("@lune/fs")

local AILoadouts = require("../src/shared/AILoadouts")
local ArmorSlots = require("../src/shared/ArmorSlots")
local EquipSlots = require("../src/shared/EquipSlots")
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function item(defId: string): Types.ItemInstance
	return { uid = `t-{defId}`, defId = defId, stack = 1, foundInRaid = false }
end

local function def(defId: string): Types.ItemDef
	local d = Items.get(defId)
	assert(d ~= nil, `missing item def {defId}`)
	return d
end

local KIT: { [string]: Types.ItemCategory } = {
	headset = "Headset",
	faceCover = "FaceCover",
	eyewear = "Eyewear",
	armband = "Armband",
	melee = "Melee",
}

-- One sample item per new slot.
local SAMPLE: { [string]: string } = {
	headset = "headset_relay",
	faceCover = "face_balaclava_bk",
	eyewear = "eyes_shade2",
	armband = "armband_red",
	melee = "melee_k4",
}

return {
	{
		name = "each worn-kit slot takes exactly its own category",
		run = function()
			for slot, category in KIT do
				T.truthy(table.find(EquipSlots.LIST, slot :: any) ~= nil, `{slot} in LIST`)
				local count = 0
				for _, d in Items.all() do
					T.eq(EquipSlots.accepts(slot :: any, d), d.category == category, `{slot} / {d.id}`)
					if d.category == category then
						count += 1
					end
				end
				T.truthy(count >= 4, `{slot}: {count} items`)
			end
			-- And no old slot takes the new kinds.
			for _, slot in { "primary", "primary2", "holster", "helmet", "armor", "rig", "backpack" } do
				for _, id in SAMPLE do
					T.falsy(EquipSlots.accepts(slot :: any, def(id)), `{slot} refuses {id}`)
				end
			end
			-- Melee is its own category, never a gun the combat code would draw.
			T.eq(EquipSlots.weaponKind("melee"), nil, "melee is no gun slot")
		end,
	},
	{
		name = "roster sizes, looks and stats",
		run = function()
			local want = { Headset = 12, FaceCover = 18, Eyewear = 14, Armband = 4, Melee = 5 }
			local got: { [string]: number } = {}
			for _, d in Items.all() do
				if want[d.category] ~= nil then
					got[d.category] = (got[d.category] or 0) + 1
					T.truthy(d.look ~= nil, `{d.id} look`)
					T.eq(d.maxStack, 1, `{d.id} stack`)
					T.truthy(d.basePrice > 0 and d.weight > 0, `{d.id} price and weight`)
				end
				if d.category == "Headset" then
					T.truthy(d.hearing ~= nil and (d.hearing :: number) > 0, `{d.id} hearing`)
				end
				if d.category == "Melee" then
					local m = d.melee :: Types.MeleeDef
					T.truthy(
						m ~= nil and m.damage > 0 and m.reach > 0 and m.swingTime > 0,
						`{d.id} melee stats`
					)
				end
				if d.category == "Armband" then
					local c = d.color :: { number }
					T.truthy(c ~= nil and #c == 3, `{d.id} colour`)
				end
			end
			for category, n in want do
				T.eq(got[category], n, category)
			end
		end,
	},
	{
		name = "every worn-kit look and preset cosmetic exists in GearLook",
		run = function()
			-- GearLook builds Roblox instances, so read its source for the ids.
			local source = fs.readFile("src/shared/GearLook.luau")
			local function has(look: string): boolean
				return string.find(source, `\n\t{look} = `, 1, true) ~= nil
			end
			for _, d in Items.all() do
				if d.look ~= nil then
					T.truthy(has(d.look :: string), `{d.id} look {d.look}`)
				end
			end
			for _, look in { "balaclava", "shemagh", "glasses", "goggles", "headset_comms" } do
				T.truthy(has(look), `preset look {look}`)
			end
		end,
	},
	{
		name = "helmet face pieces block the face cover and eyewear slots",
		run = function()
			local anvil = def("helmet_anvil")
			local visor = def("helmet_visor")
			local plain = def("helmet_cap")
			T.truthy(anvil.blocksFaceCover and anvil.blocksEyewear, "anvil blocks both")
			T.truthy(visor.blocksEyewear and not visor.blocksFaceCover, "visor blocks eyes only")
			T.truthy(EquipSlots.blockedBy("faceCover", anvil), "anvil closes face")
			T.falsy(EquipSlots.blockedBy("faceCover", visor), "visor leaves face")
			T.truthy(EquipSlots.blockedBy("eyewear", visor), "visor closes eyes")
			T.falsy(EquipSlots.blockedBy("eyewear", plain), "cap leaves eyes")
			T.falsy(EquipSlots.blockedBy("headset", anvil), "headset never blocked")
			T.falsy(EquipSlots.blockedBy("eyewear", nil), "no helmet")

			-- Under a blocking helmet: refused, with a reason.
			local under: { [string]: any } = { helmet = item("helmet_anvil") }
			local ok, reason = EquipSlots.canEquip("faceCover", def("face_visage"), under, Items.get)
			T.falsy(ok, "mask under anvil")
			T.eq(reason, EquipSlots.FACE_BLOCKED_REASON)
			ok, reason = EquipSlots.canEquip("eyewear", def("eyes_gale"), under, Items.get)
			T.falsy(ok, "goggles under anvil")
			T.eq(reason, EquipSlots.EYES_BLOCKED_REASON)
			T.truthy((EquipSlots.canEquip("headset", def("headset_relay"), under, Items.get)), "headset ok")
			local visorOn: { [string]: any } = { helmet = item("helmet_visor") }
			T.truthy(
				(EquipSlots.canEquip("faceCover", def("face_fm3"), visorOn, Items.get)),
				"mask under visor"
			)
			T.falsy(
				(EquipSlots.canEquip("eyewear", def("eyes_shade2"), visorOn, Items.get)),
				"glasses under visor"
			)

			-- The other way round: the helmet can't go on over them.
			local faceOn: { [string]: any } = { faceCover = item("face_balaclava_bk") }
			ok, reason = EquipSlots.canEquip("helmet", anvil, faceOn, Items.get)
			T.falsy(ok, "anvil over balaclava")
			T.eq(reason, EquipSlots.FACE_WORN_REASON)
			T.truthy((EquipSlots.canEquip("helmet", visor, faceOn, Items.get)), "visor over balaclava")
			local eyesOn: { [string]: any } = { eyewear = item("eyes_shade2") }
			ok, reason = EquipSlots.canEquip("helmet", visor, eyesOn, Items.get)
			T.falsy(ok, "visor over glasses")
			T.eq(reason, EquipSlots.EYES_WORN_REASON)
			T.truthy((EquipSlots.canEquip("helmet", plain, eyesOn, Items.get)), "cap over glasses")

			-- Only helmets carry the flags; a full mask closes the eyewear slot.
			for _, d in Items.all() do
				if d.blocksFaceCover then
					T.eq(d.category, "Helmet", `{d.id} flag`)
				elseif d.blocksEyewear then
					T.truthy(d.category == "Helmet" or d.category == "FaceCover", `{d.id} flag`)
				end
			end
		end,
	},
	{
		name = "profile check evicts kit stuck under a blocking helmet, keeps the rest",
		run = function()
			local loadout: { [string]: any } = {
				helmet = item("helmet_anvil"),
				faceCover = item("face_balaclava_bk"),
				eyewear = item("eyes_shade2"),
				headset = item("headset_relay"),
				armband = item("armband_red"),
				melee = item("melee_k4"),
			}
			local evicted = EquipSlots.sanitize(loadout, Items.get)
			T.eq(#evicted, 2, "face and eyes evicted")
			T.eq(loadout.faceCover, nil, "face cover out")
			T.eq(loadout.eyewear, nil, "eyewear out")
			T.truthy(loadout.headset and loadout.armband and loadout.melee, "the rest kept")

			-- Wrong kinds in the new slots are evicted like anywhere else.
			local wrong: { [string]: any } = { melee = item("p9_warden"), armband = item("eyes_pilot") }
			T.eq(#EquipSlots.sanitize(wrong, Items.get), 2, "two misplaced")

			-- A profile from before these slots: nothing to do.
			local old: { [string]: any } = { primary = item("ar556_sentry"), helmet = item("helmet_visor") }
			T.eq(#EquipSlots.sanitize(old, Items.get), 0, "old profile untouched")
		end,
	},
	{
		name = "death strip takes every worn-kit slot too",
		run = function()
			local loadout: { [string]: any } = { holster = item("p9_warden"), helmet = item("helmet_cap") }
			for slot, id in SAMPLE do
				loadout[slot] = item(id)
			end
			local lost = EquipSlots.strip(loadout)
			T.eq(#lost, 7, "seven items lost")
			local ids: { [string]: boolean } = {}
			for _, it in lost do
				ids[it.defId] = true
			end
			for slot, id in SAMPLE do
				T.truthy(ids[id], `{slot} dropped`)
				T.eq(loadout[slot], nil, `{slot} emptied`)
			end
		end,
	},
	{
		name = "body looks: equipped item overrides the preset, empty slot keeps it",
		run = function()
			local preset = { faceCover = "balaclava", eyewear = "glasses", headset = "headset_comms" }
			local bare = EquipSlots.wornLooks({}, preset, Items.get)
			T.eq(bare.faceCover, "balaclava", "preset face")
			T.eq(bare.eyewear, "glasses", "preset eyes")
			T.eq(bare.headset, "headset_comms", "preset ears")
			T.eq(bare.armband, nil, "no armband by default")
			T.eq(bare.melee, nil, "no melee by default")

			local kitted = EquipSlots.wornLooks({
				faceCover = item("face_shemagh_od"),
				eyewear = item("eyes_dustguard"),
				armband = item("armband_yellow"),
				melee = item("melee_breach2"),
			}, preset, Items.get)
			T.eq(kitted.faceCover, "shemagh_olive", "item face")
			T.eq(kitted.eyewear, "goggles_tan", "item eyes")
			T.eq(kitted.headset, "headset_comms", "empty headset slot keeps preset")
			T.eq(kitted.armband, "armband_yellow", "armband")
			T.eq(kitted.melee, "melee_axe", "axe on the hip")

			-- A face-piece helmet hides what it blocks, preset stand-ins included.
			local anvil = EquipSlots.wornLooks({ helmet = item("helmet_anvil") }, preset, Items.get)
			T.eq(anvil.faceCover, nil, "no balaclava under the faceplate")
			T.eq(anvil.eyewear, nil, "no glasses under the faceplate")
			T.eq(anvil.headset, "headset_comms", "headset still shows")
		end,
	},
	{
		name = "armored face masks stop face hits the helmet leaves open",
		run = function()
			local worn: ArmorSlots.Worn = { helmet = item("helmet_hc1"), faceCover = item("face_visage") }
			local top = ArmorSlots.protector(worn, "head", "head.top")
			T.eq(top and top.defId, "helmet_hc1", "helmet takes the top")
			local face = ArmorSlots.protector(worn, "head", "head.face")
			T.eq(face and face.defId, "face_visage", "mask takes the face")
			local jaw = ArmorSlots.protector(worn, "head", "head.jaw")
			T.eq(jaw and jaw.defId, "face_visage", "mask takes the jaw")
			local unknown = ArmorSlots.protector(worn, "head", nil)
			T.eq(unknown and unknown.defId, "helmet_hc1", "no zone: helmet first, as before")
			-- A helmet that covers the face is checked first.
			local visor: ArmorSlots.Worn = { helmet = item("helmet_visor"), faceCover = item("face_fm3") }
			local vFace = ArmorSlots.protector(visor, "head", "head.face")
			T.eq(vFace and vFace.defId, "helmet_visor", "visor before mask")
			-- Mask alone.
			local maskOnly: ArmorSlots.Worn = { faceCover = item("face_fm3") }
			local m = ArmorSlots.protector(maskOnly, "head", "head.face")
			T.eq(m and m.defId, "face_fm3", "mask alone")
			local back = ArmorSlots.protector(maskOnly, "head", "head.back")
			T.eq(back and back.defId, "face_fm3", "uncovered zone still names the piece")
			T.eq(ArmorSlots.protector(maskOnly, "thorax", "thorax.front"), nil, "mask is no vest")
			-- Cloth covers carry no armor; masks count toward armored pieces.
			T.eq(def("face_balaclava_bk").armor, nil, "cloth")
			T.eq(#ArmorSlots.armoredPieces(maskOnly), 1, "mask is an armored piece")
		end,
	},
	{
		name = "drifter wear rolls real face, eye and ear items",
		run = function()
			local pool = AILoadouts.DRIFTER_WEAR_POOL
			for _, list in { pool.faceCover, pool.eyewear, pool.headset } do
				for _, id in list do
					if id ~= "" then
						T.truthy(Items.get(id) ~= nil, id)
					end
				end
			end
			local s = 7
			local rng = function(): number
				s = (s * 1103515245 + 12345) % 2147483648
				return s / 2147483648
			end
			local seen: { [string]: boolean } = {}
			for _ = 1, 400 do
				local w = AILoadouts.drifterWear(rng)
				for slot, id in { faceCover = w.faceCover, eyewear = w.eyewear, headset = w.headset } do
					if id ~= nil then
						T.truthy(EquipSlots.accepts(slot :: any, def(id)), `{slot} {id}`)
						seen[slot] = true
					end
				end
			end
			T.truthy(seen.faceCover and seen.eyewear and seen.headset, "all three rolled")
		end,
	},
}
